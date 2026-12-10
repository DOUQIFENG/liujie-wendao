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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.7, 0.75, 0.88)
	env.ambient_light_energy = 0.40
	env.ambient_light_sky_contribution = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.91, 0.97)
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	env.glow_enabled = not OS.has_feature("web")
	env.glow_intensity = 0.65
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 0.98
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -150, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.96
	sun.shadow_enabled = not OS.has_feature("web")
	sun.directional_shadow_max_distance = 300.0
	parent.add_child(sun)

	# 云海（WebGL2 使用 56x56 轻量化网格，手机浏览器丝滑不卡顿）
	var cloud := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	var csub := 56 if OS.has_feature("web") else 120
	pm.subdivide_width = csub
	pm.subdivide_depth = csub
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
	# 远方凌霄仙宫主殿剪影（上界天庭远景）
	var palace := ModelLib.spawn("hall_grand")
	parent.add_child(palace)
	palace.scale = Vector3.ONE * 9.5
	palace.position = Vector3(60, 114, -760)
	var base := ModelLib.spawn("floating_island")
	parent.add_child(base)
	base.scale = Vector3.ONE * 13.5
	base.position = Vector3(60, 102, -760)

	var islands := []
	for d in RegionDefs.ISLANDS:
		var root := Node3D.new()
		parent.add_child(root)
		root.position = d["pos"] + Vector3(0, 8, 0)
		var isl := ModelLib.spawn("floating_island")
		var sc := float(d["scale"])
		isl.scale = Vector3.ONE * sc
		root.add_child(isl)
		var rid := str(d["id"])
		var gate: Dictionary = GameState.can_enter_region(rid) if with_labels else {"ok": true, "reason": "", "short": ""}
		var is_locked: bool = (str(d["locked"]) != "") or (with_labels and not bool(gate["ok"]))
		var itint: Color = d.get("tint", Color(1, 1, 1))
		if is_locked:
			itint = itint.lerp(Color(0.56, 0.50, 0.68), 0.45)
		if itint != Color(1, 1, 1):
			Toon.set_instance_param(isl, "tint_color", itint)
		var lm_map := {
			"qingyun": "hall_grand",
			"luoxia": "giant_sword_monument",
			"yaojie": "demon_giant_tree",
			"mingjie": "underworld_torii",
			"mojie": "demon_citadel_gate",
			"xianjie": "hall_grand",
			"shenjie": "divine_monolith",
		}
		var lm_name: String = lm_map.get(rid, "")
		if lm_name != "" and ModelLib.has_model(lm_name):
			var lm := ModelLib.spawn(lm_name)
			var lm_scale := sc * (0.28 if lm_name == "hall_grand" else 0.42)
			lm.scale = Vector3.ONE * lm_scale
			lm.position = Vector3(-sc * 0.4, sc * 0.26, -sc * 0.3)
			root.add_child(lm)
		if rid in ["qingyun", "xianjie", "yaojie"] and ModelLib.has_model("willow_blossom"):
			var wb := ModelLib.spawn("willow_blossom")
			wb.scale = Vector3.ONE * (sc * 0.32)
			wb.position = Vector3(sc * 1.1, sc * 0.25, sc * 0.6)
			root.add_child(wb)

		# 界域结界光罩（未满足境界/破界令条件的浮岛自动升起封印光罩与旋转符环！）
		var dome: Node3D = null
		var ring: MeshInstance3D = null
		if with_labels:
			var d_root := Node3D.new()
			d_root.name = "BarrierDome"
			d_root.visible = is_locked
			root.add_child(d_root)
			var dome_col := Color(0.95, 0.42, 0.32) if rid in ["mojie", "mingjie", "luoxia"] else Color(0.96, 0.78, 0.36)
			if rid == "shenjie":
				dome_col = Color(0.76, 0.46, 1.0)
			var d_mi := MeshInstance3D.new()
			var sp := SphereMesh.new()
			var dr := sc * 7.8
			sp.radius = dr
			sp.height = dr * 1.85
			sp.radial_segments = 28
			sp.rings = 16
			d_mi.mesh = sp
			var dm := StandardMaterial3D.new()
			dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dm.cull_mode = BaseMaterial3D.CULL_DISABLED
			dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			dm.albedo_color = Color(dome_col.r, dome_col.g, dome_col.b, 0.17)
			dm.emission_enabled = true
			dm.emission = dome_col
			dm.emission_energy_multiplier = 0.85
			d_mi.material_override = dm
			d_mi.position.y = sc * 1.4
			d_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			d_root.add_child(d_mi)

			ring = MeshInstance3D.new()
			ring.name = "BarrierRing"
			var tm := TorusMesh.new()
			tm.inner_radius = dr * 0.96
			tm.outer_radius = dr * 1.03
			tm.rings = 40
			tm.ring_segments = 10
			ring.mesh = tm
			ring.material_override = Fx.glow_mat(dome_col)
			ring.position.y = sc * 1.6
			ring.rotation_degrees = Vector3(18.0, 0.0, -14.0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			d_root.add_child(ring)
			dome = d_root

		var tw := root.create_tween().set_loops()
		tw.tween_property(root, "position:y", root.position.y + 2.2, 3.0 + rng.randf()).set_trans(Tween.TRANS_SINE)
		tw.tween_property(root, "position:y", root.position.y, 3.0 + rng.randf()).set_trans(Tween.TRANS_SINE)
		var lbl: Label3D = null
		if with_labels:
			var l := Label3D.new()
			var rlm: String = str(d.get("realm", ""))
			var hint: String = str(d.get("hint", ""))
			if is_locked:
				var req_txt: String = str(d["locked"]) if d["locked"] != "" else str(gate.get("short", "结界封锁"))
				l.text = "🔒【%s】%s\n%s" % [rlm, d["name"], req_txt]
			else:
				l.text = "【%s】%s\n%s" % [rlm, d["name"], hint]
			l.font = UiKit.TITLE_FONT
			l.font_size = 148
			l.pixel_size = 0.02
			l.outline_size = 24
			l.modulate = Color(1.0, 0.76, 0.56) if is_locked else Color(1, 0.97, 0.9)
			l.outline_modulate = Color(0.12, 0.09, 0.12, 0.88)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position.y = 12.0 * sc * 0.5 + 14.0
			l.no_depth_test = true
			root.add_child(l)
			lbl = l
		islands.append({"def": d, "node": root, "dome": dome, "ring": ring, "label": lbl})
	return {"islands": islands, "sun": sun}
