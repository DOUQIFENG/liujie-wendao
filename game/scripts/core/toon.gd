class_name Toon
extends RefCounted
## 将导入模型（Blender → glTF）的材质统一替换为三渲二卡通材质 + 描边。
## 规则：读取原材质 albedo 颜色；名称以 glow_ 开头的材质自发光、不描边；cloud 材质柔和无描边。

const TOON_SHADER := preload("res://shaders/toon.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")

static var _cache := {}


static func make(color: Color, opts := {}) -> ShaderMaterial:
	var key := "%s|%s" % [color.to_html(), str(opts)]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = TOON_SHADER
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("use_vertex_color", opts.get("vertex_color", false))
	m.set_shader_parameter("emission_strength", opts.get("emission", 0.0))
	m.set_shader_parameter("rim_strength", opts.get("rim", 0.3))
	m.set_shader_parameter("spec_strength", opts.get("spec", 0.0))
	m.set_shader_parameter("shadow_receive", opts.get("shadow_receive", 1.0))
	m.set_shader_parameter("tint_color", opts.get("tint", Color(1.0, 1.0, 1.0, 1.0)))
	m.set_shader_parameter("hit_flash", 0.0)
	if opts.has("shade"):
		m.set_shader_parameter("shade_color", opts["shade"])
	if opts.get("outline", true):
		var o := ShaderMaterial.new()
		o.shader = OUTLINE_SHADER
		var oc: Color = opts.get("outline_color", Color(color.r * 0.32, color.g * 0.28, color.b * 0.34))
		o.set_shader_parameter("outline_color", oc)
		o.set_shader_parameter("outline_width", opts.get("outline_width", 0.009))
		o.set_shader_parameter("max_width", opts.get("outline_max", 0.04))
		m.next_pass = o
	_cache[key] = m
	return m


static func material_opts(mat_name: String, base := {}) -> Dictionary:
	var o := base.duplicate()
	var n := mat_name.to_lower()
	if n.begins_with("glow_"):
		o["emission"] = 2.2
		o["outline"] = false
		o["rim"] = 0.0
	elif n.begins_with("cloud"):
		o["outline"] = false
		o["shade"] = Color(0.8, 0.85, 0.96)
		o["rim"] = 0.15
	elif n.contains("hair") or n.contains("silk") or n.contains("roof") or n.contains("tile") or n.contains("lacquer"):
		o["spec"] = 0.32
	elif n.contains("gold") or n.contains("bronze") or n.contains("jade") or n.contains("water") or n.contains("steel") or n.contains("blade") or n.contains("metal"):
		o["spec"] = 0.62
	elif n.contains("leaf") or n.contains("foliage") or n.contains("blossom") or n.contains("bamboo") or n.contains("grass") or n.contains("petal"):
		o["rim"] = 0.44
		o["outline_width"] = 0.006
	return o


## 遍历节点树并替换所有表面材质
static func apply(root: Node, base_opts := {}) -> void:
	for mi in _meshes(root):
		var mesh := mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var src := mi.get_active_material(i)
			var color := Color(0.8, 0.8, 0.8)
			var mname := ""
			if src is BaseMaterial3D:
				color = (src as BaseMaterial3D).albedo_color
				mname = src.resource_name
			elif src:
				mname = src.resource_name
			if src is ShaderMaterial and (src as ShaderMaterial).shader == TOON_SHADER:
				continue
			mi.set_surface_override_material(i, make(color, material_opts(mname, base_opts)))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root)
	for c in root.get_children():
		out.append_array(_meshes(c))
	return out


## 设置单物体着色参数（受击闪白、心魔染色等），使用标准 uniform 避免 WebGL2/移动端 instance uniform 变黑问题
static func set_instance_param(root: Node, param: String, value) -> void:
	for mi in _meshes(root):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(i)
			if mat == null:
				mat = mi.get_active_material(i)
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				if not sm.has_meta("_unique"):
					sm = sm.duplicate()
					sm.set_meta("_unique", true)
					mi.set_surface_override_material(i, sm)
				sm.set_shader_parameter(param, value)
