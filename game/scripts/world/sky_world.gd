class_name SkyWorld
extends RefCounted
## 云海层构建（标题界面与云海过渡共用）：天空、云海、浮岛（各箱庭区域的缩影）、穿云远山、远方仙宫剪影。


static func build(parent: Node3D, with_labels := true) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.58, 0.9)
	sm.sky_horizon_color = Color(0.9, 0.93, 0.96)
	sm.ground_horizon_color = Color(0.9, 0.93, 0.96)
	sm.ground_bottom_color = Color(0.75, 0.8, 0.9)
	sm.sun_angle_max = 25.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.88)
	env.ambient_light_energy = 0.35
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.91, 0.97)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_hdr_threshold = 1.25
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -150, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.92
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 300.0
	parent.add_child(sun)

	# 云海
	var cloud := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1600, 1600)
	pm.subdivide_width = 180
	pm.subdivide_depth = 180
	cloud.mesh = pm
	var cm := ShaderMaterial.new()
	cm.shader = preload("res://shaders/cloud_sea.gdshader")
	cloud.material_override = cm
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.position.y = -12.0
	parent.add_child(cloud)

	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	# 穿云而出的峰林
	for i in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(80.0, 520.0)
		var p := ModelLib.spawn("karst_peak")
		parent.add_child(p)
		var s := rng.randf_range(0.8, 2.0)
		p.scale = Vector3(s, s * rng.randf_range(0.8, 1.4), s)
		p.position = Vector3(cos(a) * r, -40.0, sin(a) * r)
		p.rotation.y = rng.randf() * TAU
	for i in 18:
		var c := ModelLib.spawn("cloud_puff")
		parent.add_child(c)
		c.scale = Vector3.ONE * rng.randf_range(2.0, 5.0)
		c.position = Vector3(rng.randf_range(-450, 450), rng.randf_range(10, 60), rng.randf_range(-450, 450))
	# 远方仙宫剪影（仙界的远景暗示）
	var palace := ModelLib.spawn("pavilion")
	parent.add_child(palace)
	palace.scale = Vector3.ONE * 14.0
	palace.position = Vector3(60, 90, -640)
	var base := ModelLib.spawn("floating_island")
	parent.add_child(base)
	base.scale = Vector3.ONE * 11.0
	base.position = Vector3(60, 80, -640)

	var islands := []
	for d in RegionDefs.ISLANDS:
		var root := Node3D.new()
		parent.add_child(root)
		root.position = d["pos"] + Vector3(0, 8, 0)
		var isl := ModelLib.spawn("floating_island")
		isl.scale = Vector3.ONE * d["scale"]
		root.add_child(isl)
		if d["locked"] != "":
			Toon.set_instance_param(isl, "tint_color", Color(0.75, 0.72, 0.85))
		var tw := root.create_tween().set_loops()
		tw.tween_property(root, "position:y", root.position.y + 2.0, 3.0 + rng.randf()).set_trans(Tween.TRANS_SINE)
		tw.tween_property(root, "position:y", root.position.y, 3.0 + rng.randf()).set_trans(Tween.TRANS_SINE)
		if with_labels:
			var l := Label3D.new()
			l.text = d["name"] + ("\n（%s）" % d["locked"] if d["locked"] != "" else "")
			l.font = UiKit.TITLE_FONT
			l.font_size = 160
			l.pixel_size = 0.02
			l.outline_size = 24
			l.modulate = Color(1, 0.97, 0.9) if d["locked"] == "" else Color(0.85, 0.85, 0.9)
			l.outline_modulate = Color(0.15, 0.1, 0.1, 0.8)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position.y = 12.0 * d["scale"] * 0.5 + 10.0
			l.no_depth_test = true
			root.add_child(l)
		islands.append({"def": d, "node": root})
	return {"islands": islands, "sun": sun}
