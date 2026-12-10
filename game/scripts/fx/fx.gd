class_name Fx
extends RefCounted
## 轻量战斗特效（基于 Tween，无需额外资源）：伤害数字、剑光弧、爆点、冲击环、魂魄流、飞剑落雨。

static var _mats := {}
static var _arc_mesh: ArrayMesh


static func _root() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.current_scene if tree.current_scene else tree.root


static func glow_mat(color: Color, vertex_alpha := false) -> StandardMaterial3D:
	var key := color.to_html() + str(vertex_alpha)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	m.vertex_color_use_as_albedo = vertex_alpha
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.0
	m.no_depth_test = false
	_mats[key] = m
	return m


static func damage_number(pos: Vector3, text: String, color := Color.WHITE, big := false) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 72 if big else 48
	l.pixel_size = 0.004
	l.outline_size = 14
	l.modulate = color
	l.outline_modulate = Color(0.1, 0.05, 0.08, 0.9)
	_root().add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.2, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.35)
	tw.chain().tween_callback(l.queue_free)


static func _get_arc() -> ArrayMesh:
	if _arc_mesh:
		return _arc_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 20
	var a0 := deg_to_rad(-80.0)
	var a1 := deg_to_rad(80.0)
	for i in seg:
		var t0 := float(i) / seg
		var t1 := float(i + 1) / seg
		var ang0 := lerpf(a0, a1, t0)
		var ang1 := lerpf(a0, a1, t1)
		var al0 := sin(t0 * PI)
		var al1 := sin(t1 * PI)
		var ri := 0.55
		var ro := 1.0
		var p := [
			Vector3(sin(ang0) * ri, 0, cos(ang0) * ri), Vector3(sin(ang0) * ro, 0, cos(ang0) * ro),
			Vector3(sin(ang1) * ri, 0, cos(ang1) * ri), Vector3(sin(ang1) * ro, 0, cos(ang1) * ro)]
		var c0 := Color(1, 1, 1, al0 * 0.2)
		var c0o := Color(1, 1, 1, al0)
		var c1 := Color(1, 1, 1, al1 * 0.2)
		var c1o := Color(1, 1, 1, al1)
		for v in [[p[0], c0], [p[1], c0o], [p[3], c1o], [p[0], c0], [p[3], c1o], [p[2], c1]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	_arc_mesh = st.commit()
	return _arc_mesh


## 剑光弧：roll 控制斜劈角度，radius 控制大小
static func slash_arc(origin: Node3D, color: Color, roll := 0.0, radius := 2.0, height := 1.1, duration := 0.22) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_arc()
	mi.material_override = glow_mat(color, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root().add_child(mi)
	var fwd := origin.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	mi.global_position = origin.global_position + Vector3(0, height, 0)
	mi.global_basis = Basis.looking_at(-fwd, Vector3.UP) * Basis(Vector3.FORWARD, roll)
	mi.scale = Vector3.ONE * radius * 0.6
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius, duration).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "transparency", 1.0, duration)
	tw.chain().tween_callback(mi.queue_free)


static func burst(pos: Vector3, color: Color, size := 0.5, duration := 0.25) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 12
	s.rings = 6
	mi.mesh = s
	mi.material_override = glow_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root().add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size * 0.3
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size, duration).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "transparency", 1.0, duration)
	tw.chain().tween_callback(mi.queue_free)
	# 星芒
	for i in 5:
		var q := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.04, 0.04, 0.5) * size * 2.0
		q.mesh = b
		q.material_override = glow_mat(color.lightened(0.3))
		_root().add_child(q)
		q.global_position = pos
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.4, 1), randf_range(-1, 1)).normalized()
		q.look_at(pos + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		var tw2 := q.create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(q, "global_position", pos + dir * size * 1.6, duration)
		tw2.tween_property(q, "transparency", 1.0, duration)
		tw2.chain().tween_callback(q.queue_free)


static func ring(pos: Vector3, color: Color, radius := 4.0, duration := 0.5) -> void:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	t.rings = 32
	t.ring_segments = 6
	mi.mesh = t
	mi.material_override = glow_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root().add_child(mi)
	mi.global_position = pos + Vector3(0, 0.15, 0)
	mi.scale = Vector3(0.2, 0.2, 0.2)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), duration).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "transparency", 1.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## 魂魄流：从 src 飞向 dst（摄魂 / 超度）
static func soul_stream(src: Vector3, dst_node: Node3D, color: Color, count := 6) -> void:
	for i in count:
		var w := ModelLib.spawn("soul_wisp")
		Toon.set_instance_param(w, "tint_color", color)
		_root().add_child(w)
		w.global_position = src + Vector3(randf_range(-0.5, 0.5), randf_range(0.6, 1.6), randf_range(-0.5, 0.5))
		var mid := (src + dst_node.global_position) * 0.5 + Vector3(randf_range(-1.5, 1.5), 2.0, randf_range(-1.5, 1.5))
		var tw := w.create_tween()
		var start := w.global_position
		tw.tween_interval(i * 0.12)
		var mover := func(t: float) -> void:
			if not is_instance_valid(dst_node) or not is_instance_valid(w):
				return
			var end := dst_node.global_position + Vector3(0, 1.2, 0)
			var a := start.lerp(mid, t)
			var b := mid.lerp(end, t)
			w.global_position = a.lerp(b, t)
			w.scale = Vector3.ONE * (1.0 - t * 0.6)
		tw.tween_method(mover, 0.0, 1.0, 0.7)
		tw.tween_callback(w.queue_free)


## 万剑归宗：飞剑自空中落下，返回落地所需时间
static func sword_drop(pos: Vector3, color: Color) -> float:
	var s := ModelLib.spawn("flying_sword")
	_root().add_child(s)
	s.global_position = pos + Vector3(randf_range(-0.3, 0.3), 9.0, randf_range(-0.3, 0.3))
	# 剑尖朝下（模型剑身沿 -Z）
	s.global_basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5)
	var fall := 0.28
	var tw := s.create_tween()
	tw.tween_property(s, "global_position", pos + Vector3(0, 0.6, 0), fall).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func(): burst(pos + Vector3(0, 0.3, 0), color, 0.8))
	tw.tween_interval(0.35)
	tw.tween_property(s, "scale", Vector3.ZERO, 0.2)
	tw.tween_callback(s.queue_free)
	return fall


## 天雷落柱（渡劫雷劫 / 雷法技能）
static func lightning_bolt(pos: Vector3, color := Color(0.75, 0.88, 1.0), radius := 0.35) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.65
	cyl.bottom_radius = radius
	cyl.height = 38.0
	cyl.radial_segments = 8
	mi.mesh = cyl
	mi.material_override = glow_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root().add_child(mi)
	mi.global_position = pos + Vector3(0, 19.0, 0)
	burst(pos + Vector3(0, 0.4, 0), color, 1.8, 0.35)
	ring(pos, color, 3.6, 0.45)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.05, 1.0, 0.05), 0.32).set_ease(Tween.EASE_IN)
	tw.tween_property(mi, "transparency", 1.0, 0.32)
	tw.chain().tween_callback(mi.queue_free)
