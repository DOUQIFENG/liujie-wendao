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
	pm.size = Vector2(2400, 2400)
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
	for i in 34:
		var a := rng.randf() * TAU
		var r := rng.randf_range(95.0, 760.0)
		var p := ModelLib.spawn("karst_peak")
		parent.add_child(p)
		var s := rng.randf_range(0.9, 2.3)
		p.scale = Vector3(s, s * rng.randf_range(0.85, 1.5), s)
		p.position = Vector3(cos(a) * r, -40.0, sin(a) * r)
		p.rotation.y = rng.randf() * TAU
	for i in 24:
		var c := ModelLib.spawn("cloud_puff")
		parent.add_child(c)
		c.scale = Vector3.ONE * rng.randf_range(2.4, 5.8)
		c.position = Vector3(rng.randf_range(-650, 650), rng.randf_range(12, 78), rng.randf_range(-650, 650))
	# 远方仙宫剪影（上界天庭远景）
	var palace := ModelLib.spawn("pavilion")
	parent.add_child(palace)
	palace.scale = Vector3.ONE * 16.0
	palace.position = Vector3(60, 115, -760)
	var base := ModelLib.spawn("floating_island")
	parent.add_child(base)
	base.scale = Vector3.ONE * 12.0
	base.position = Vector3(60, 102, -760)

	var islands := []
	for d in RegionDefs.ISLANDS:
		var root := Node3D.new()
		parent.add_child(root)
		root.position = d["pos"] + Vector3(0, 8, 0)
		var isl := ModelLib.spawn("floating_island")
		isl.scale = Vector3.ONE * d["scale"]
		root.add_child(isl)
		var itint: Color = d.get("tint", Color(1, 1, 1))
		if d["locked"] != "":
			itint = Color(0.75, 0.72, 0.85)
		if itint != Color(1, 1, 1):
			Toon.set_instance_param(isl, "tint_color", itint)
		var lm_map := {
			"qingyun": "paifang_gate",
			"luoxia": "blood_obelisk",
			"yaojie": "demon_giant_tree",
			"mingjie": "underworld_torii",
			"mojie": "demon_citadel_gate",
			"xianjie": "immortal_arch",
			"shenjie": "divine_monolith",
		}
		var lm_name: String = lm_map.get(str(d["id"]), "")
		if lm_name != "" and ModelLib.has_model(lm_name):
			var lm := ModelLib.spawn(lm_name)
			var sc := float(d["scale"])
			lm.scale = Vector3.ONE * (sc * 0.42)
			lm.position = Vector3(-sc * 0.5, sc * 0.26, -sc * 0.4)
			root.add_child(lm)
		var tw := root.create_tween().set_loops()
		tw.tween_property(root, "position:y", root.position.y + 2.2, 3.0 + rng.randf()).set_trans(Tween.TRANS_SINE)
		tw.tween_property(root, "position:y", root.position.y, 3.0 + rng.randf()).set_trans(Tween.TRANS_SINE)
		if with_labels:
			var l := Label3D.new()
			var rlm: String = d.get("realm", "")
			var hint: String = d.get("hint", "")
			if d["locked"] != "":
				l.text = "%s\n（%s）" % [d["name"], d["locked"]]
			else:
				l.text = "【%s】%s\n%s" % [rlm, d["name"], hint]
			l.font = UiKit.TITLE_FONT
			l.font_size = 148
			l.pixel_size = 0.02
			l.outline_size = 24
			l.modulate = Color(1, 0.97, 0.9) if d["locked"] == "" else Color(0.85, 0.85, 0.9)
			l.outline_modulate = Color(0.12, 0.09, 0.12, 0.85)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position.y = 12.0 * d["scale"] * 0.5 + 12.0
			l.no_depth_test = true
			root.add_child(l)
		islands.append({"def": d, "node": root})
	return {"islands": islands, "sun": sun}
