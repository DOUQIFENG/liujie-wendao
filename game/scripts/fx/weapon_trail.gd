class_name WeaponTrail
extends MeshInstance3D
## 3D 实时动态剑光拖尾（Ribbon Trail）：绑定在兵器节点上，按武器剑根与剑尖实时采样拉出流光剑芒带。

var active := false
var color := Color(0.55, 0.92, 1.0, 0.85)
var base_offset := Vector3(0.0, 0.0, -0.15)
var tip_offset := Vector3(0.0, 0.0, -1.05)
var lifetime := 0.18
var max_points := 14

var _samples: Array = []  # [{base: Vector3, tip: Vector3, age: float}]
var _im: ImmediateMesh
var _mat: StandardMaterial3D


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_im = ImmediateMesh.new()
	mesh = _im
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.emission_enabled = true
	_mat.emission = color
	_mat.emission_energy_multiplier = 2.4
	material_override = _mat


func set_trail_color(c: Color) -> void:
	color = c
	if _mat:
		_mat.emission = Color(c.r, c.g, c.b, 1.0)


func clear_trail() -> void:
	_samples.clear()
	if _im:
		_im.clear_surfaces()


func _process(delta: float) -> void:
	var p := get_parent() as Node3D
	if p == null or not is_instance_valid(p):
		return
	var i := _samples.size() - 1
	while i >= 0:
		_samples[i]["age"] = float(_samples[i]["age"]) + delta
		if float(_samples[i]["age"]) >= lifetime:
			_samples.remove_at(i)
		i -= 1

	if active:
		var wb := p.to_global(base_offset)
		var wt := p.to_global(tip_offset)
		var need_add := _samples.is_empty()
		if not need_add:
			var last: Dictionary = _samples[_samples.size() - 1]
			need_add = (wt.distance_squared_to(last["tip"]) > 0.004)
		if need_add:
			_samples.append({"base": wb, "tip": wt, "age": 0.0})
			if _samples.size() > max_points:
				_samples.remove_at(0)

	_im.clear_surfaces()
	if _samples.size() < 2:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _samples.size()
	for idx in n:
		var s: Dictionary = _samples[idx]
		var life_t := 1.0 - clampf(float(s["age"]) / lifetime, 0.0, 1.0)
		var prog := float(idx) / float(n - 1)
		var alpha_tip := life_t * prog * color.a
		var alpha_base := alpha_tip * 0.22
		var col_tip := Color(minf(1.0, color.r + 0.2), minf(1.0, color.g + 0.2), minf(1.0, color.b + 0.2), alpha_tip)
		var col_base := Color(color.r, color.g, color.b, alpha_base)
		_im.surface_set_color(col_base)
		_im.surface_add_vertex(s["base"])
		_im.surface_set_color(col_tip)
		_im.surface_add_vertex(s["tip"])
	_im.surface_end()
