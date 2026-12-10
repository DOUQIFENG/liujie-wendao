extends Node3D
## 箱庭区域场景：地形/植被/建筑生成、玩家与 NPC、交互（切磋、坊市、法台突破、采集、摄魂/超度）、
## 正魔规则（安全区执法、敛息识破）、御剑升空进入云海。

const CLOUD_SEA := "res://scenes/cloud_sea.tscn"
const TITLE := "res://scenes/title.tscn"

var region_id := "qingyun"
var def: Dictionary
var region_def: Dictionary
var terrain: TerrainGen
var player: Fighter
var rig: CameraRig
var hud: Hud
var touch: TouchControls
var sun: DirectionalLight3D
var weather: WeatherSystem
var lighting: LightingSystem
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var interactables: Array = []
var opportunity_nodes: Array = []
var opportunities: Array = []
var npcs: Array = []
var enemies: Array = []
var pois: Array = []
var scenic_spots: Array = []
var world_treasures: Array = []
var roamers: Array = []
var altar_pos := Vector3.INF
var secret_realm_pos := Vector3.ZERO
var bounty_board_pos := Vector3.ZERO
var active_event_pos := Vector3.ZERO
var active_event_title := ""
var active_event_beam: Node3D
var waypoint_active := false
var waypoint_pos := Vector3.ZERO
var waypoint_label := ""
var _waypoint_beam: Node3D
var _overlay_panel: Control
var spar_partner: Fighter
var spar_reward := 10
var sparring := false
var _sect_trial_active := false
var _active_spar_npc: Fighter
var _active_spar_orig_realm := 0
var _active_spar_orig_stage := 0
var trial_enemy: Fighter
var in_trial := false
var _trib_pure := false
var _trib_total := 0
var _trib_done := 0
var _trib_t := 0.0
var _in_secret_trial := false
var _secret_wave := 0
var _secret_enemies: Array = []
var _ascending := false
var _detect_t := 0.0
var _bounty_t := 45.0
var _npc_chat_t := 7.0
var _poi_check_t := 0.5
var _event_t := 48.0
var _bgm_combat := false
var _guards_spawned := false
var _rng := RandomNumberGenerator.new()
var _cosmic_rings: Array = []
var _portal_ring: Node3D
var _motes_mmi: MultiMeshInstance3D
var _mote_seeds: Array = []
var _mote_t := 0.0


func _ready() -> void:
	region_id = str(Router.payload.get("region", GameState.current_region))
	if Debug.region != "":
		region_id = Debug.region
	if not RegionDefs.REGIONS.has(region_id):
		region_id = "qingyun"
	GameState.current_region = region_id
	def = RegionDefs.get_def(region_id)
	region_def = def
	GameState.region_qi_mult = def["qi_mult"]
	_rng.seed = def["seed"]
	terrain = TerrainGen.new(def)
	_build_environment()
	weather = WeatherSystem.new()
	add_child(weather)
	lighting = LightingSystem.new()
	add_child(lighting)
	_build_terrain()
	_build_water()
	_build_bridges()
	_build_realm_landmarks()
	_build_props()
	_build_secret_realm_portal()
	_scatter()
	_build_peaks()
	rig = CameraRig.new()
	add_child(rig)
	_spawn_player(_spawn_point(), deg_to_rad(def["spawn_yaw"]))
	weather.follow_target = player
	var init_w := Debug.weather_override if Debug.weather_override != "" else str(def.get("initial_weather", ""))
	weather.configure(def.get("weather_pool", ["clear"]), init_w)
	if Debug.weather_override != "":
		weather.auto_cycle = false
	lighting.setup(def, _env, _sky_mat, sun, weather, player)
	if Debug.time_override != "":
		lighting.set_time_preset(Debug.time_override)
	_spawn_npcs()
	for e in def["enemies"]:
		_spawn_enemy(e, "demon")
	for e in def["patrols"]:
		_spawn_enemy(e, "zheng")
	for b in def.get("beasts", []):
		_spawn_beast(b)
	_spawn_herbs()
	_spawn_opportunities()
	WorldContent.build_all(self)
	SceneDresser.dress_region(self)
	_build_ambient_motes()
	hud = Hud.new()
	add_child(hud)
	hud.player = player
	hud.region_ref = self
	hud.weather_ref = weather
	hud.lighting_ref = lighting
	hud.region_name = def["name"]
	hud.realm_name = str(def["realm"])
	hud.zone_name = "%s" % def["zone"]
	touch = TouchControls.new()
	touch.mode = "region"
	add_child(touch)
	GameState.path_changed.connect(_on_path_changed)
	GameState.realm_changed.connect(_on_realm_changed)
	GameState.settings_changed.connect(_apply_quality)
	_apply_quality()
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("set_region_bgm"):
		am.set_region_bgm(region_id, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TouchControls.enabled else Input.MOUSE_MODE_CAPTURED
	PlayerBrain.input_enabled = true
	if Router.payload.get("arrive", false):
		_arrival()
	else:
		hud.banner(def["name"], "%s · %s" % [def["realm"], def["zone"]])
	if GameState.pending_offline > 1.0:
		var gained := int(GameState.pending_offline)
		GameState.pending_offline = 0.0
		hud.show_dialog("闭关归来", "你离开前正盘坐运转 %s，期间闭关吐纳获得修为 %d。" % [GameState.xinfa_label(), gained], [["收功"]])
	elif not GameState.flags.get("intro_done", false) and region_id == "qingyun":
		GameState.flags["intro_done"] = true
		NpcDialogs.start_opening_story(self)
	Debug.on_region_ready(self)


func _apply_quality() -> void:
	var q := GameState.graphics_quality
	var is_web := OS.has_feature("web")
	if sun:
		sun.shadow_enabled = q >= 1
		sun.directional_shadow_max_distance = 75.0 if is_web else (110.0 if q == 1 else 165.0)
	if _env:
		_env.glow_enabled = (q >= 1) and not is_web
		_env.adjustment_enabled = q >= 1


## 上古秘境试炼传送阵（每界外环一座发光紫金古阵，开启 3 波妖兽+守将连战试炼！）
func _build_secret_realm_portal() -> void:
	if not def.has("secret_realm"):
		return
	var p2: Vector2 = def["secret_realm"]
	var py := ground_y(p2.x, p2.y)
	secret_realm_pos = Vector3(p2.x, py, p2.y)
	var holder := Node3D.new()
	holder.position = secret_realm_pos
	add_child(holder)

	var base := ModelLib.spawn("altar_breakthrough")
	base.scale = Vector3.ONE * 1.15
	Toon.set_instance_param(base, "tint_color", Color(0.84, 0.62, 1.0))
	holder.add_child(base)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.6
	tm.outer_radius = 2.95
	tm.rings = 32
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = Fx.glow_mat(Color(0.84, 0.48, 1.0))
	ring.position.y = 3.4
	ring.rotation.x = deg_to_rad(18.0)
	holder.add_child(ring)
	_portal_ring = ring

	var lbl := Label3D.new()
	lbl.text = "◆ 上古秘境试炼阵 ◆\n三波妖兽与守将 · 爆破界令与妖丹"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position.y = 5.4
	lbl.font_size = 42
	lbl.pixel_size = 0.005
	lbl.outline_size = 10
	lbl.modulate = Color(0.92, 0.72, 1.0)
	holder.add_child(lbl)

	if lighting:
		lighting.register_point_light(secret_realm_pos + Vector3(0, 3.6, 0), Color(0.82, 0.45, 1.0), 2.2, 22.0, true)

	interactables.append({
		"pos": secret_realm_pos, "r": 5.0,
		"prompt": func(): return "F 开启【上古秘境三波试炼】" if not _in_secret_trial else "",
		"act": _secret_realm_dialog,
	})


# ============================================================
# 构建
# ============================================================
func ground_y(x: float, z: float) -> float:
	return terrain.height(x, z)


func _spawn_point() -> Vector3:
	var s: Vector2 = def["spawn"]
	return Vector3(s.x, ground_y(s.x, s.y) + 0.2, s.y)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = def["sky_top"]
	sm.sky_horizon_color = def["sky_horizon"]
	sm.ground_horizon_color = def["sky_horizon"]
	sm.ground_bottom_color = (def["fog_color"] as Color).darkened(0.25)
	sm.sky_curve = 0.12
	sm.sun_angle_max = 18.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = def["ambient"]
	env.ambient_light_energy = def["ambient_energy"]
	env.ambient_light_sky_contribution = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = def["fog_color"]
	env.fog_density = def["fog_density"]
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.56
	env.glow_bloom = 0.11
	env.glow_hdr_threshold = 1.04
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.98
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.16
	_env = env
	_sky_mat = sm
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = def["sun_rot"]
	sun.light_color = def["sun_color"]
	sun.light_energy = def["sun_energy"]
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	if OS.has_feature("web"):
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 75.0
		sun.shadow_bias = 0.08
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 145.0
	add_child(sun)


func _terrain_realm_mode() -> int:
	match str(def.get("terrain_style", "mountain_sect")):
		"slot_canyon": return 1
		"primordial_forest": return 2
		"styx_divide": return 3
		"volcanic_fortress": return 4
		"cloud_palace": return 5
		"cosmic_sanctuary": return 6
	return 0


func _build_terrain() -> void:
	var built := terrain.build()
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = built["mesh"]
	var tmat := ShaderMaterial.new()
	tmat.shader = preload("res://shaders/terrain_hd.gdshader")
	var rmode := _terrain_realm_mode()
	tmat.set_shader_parameter("realm_mode", rmode)
	tmat.set_shader_parameter("tile_scale", 2.8 if rmode in [5, 6] else 2.4)
	tmat.set_shader_parameter("rock_scale", 0.22 if rmode == 1 else 0.26)
	tmat.set_shader_parameter("shade_color", (def["ambient"] as Color).lerp(Color(0.52, 0.58, 0.78), 0.55))
	mi.material_override = tmat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	col.shape = (built["mesh"] as ArrayMesh).create_trimesh_shape()
	body.add_child(col)
	add_child(body)


## 环绕玩家的 3D 浮游灵气微尘 / 萤火 / 金瓣 / 魔烬 / 星屑（单 MultiMesh 零卡顿，画质氛围倍增！）
func _build_ambient_motes() -> void:
	var count := 68
	var col := Color(0.88, 0.98, 0.80)
	match region_id:
		"luoxia": col = Color(1.0, 0.78, 0.44)
		"yaojie": col = Color(0.45, 1.0, 0.78)
		"mingjie": col = Color(0.44, 0.92, 1.0)
		"mojie": col = Color(1.0, 0.42, 0.16)
		"xianjie": col = Color(1.0, 0.94, 0.62)
		"shenjie": col = Color(0.86, 0.68, 1.0)

	var sm := SphereMesh.new()
	sm.radius = 0.095
	sm.height = 0.19
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.2
	sm.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sm
	mm.instance_count = count
	_mote_seeds.clear()
	for i in count:
		_mote_seeds.append({
			"ang": _rng.randf() * TAU,
			"rad": _rng.randf_range(4.0, 42.0),
			"h": _rng.randf_range(0.8, 11.5),
			"spd": _rng.randf_range(0.18, 0.55) * (1.0 if i % 2 == 0 else -1.0),
			"bob": _rng.randf_range(0.5, 1.6),
			"ph": _rng.randf() * TAU,
			"sc": _rng.randf_range(0.65, 1.55),
		})
	_motes_mmi = MultiMeshInstance3D.new()
	_motes_mmi.name = "AmbientSpiritMotes"
	_motes_mmi.multimesh = mm
	_motes_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes_mmi.extra_cull_margin = 60.0
	add_child(_motes_mmi)
	_tick_ambient_motes(0.016)


func _tick_ambient_motes(delta: float) -> void:
	if _motes_mmi == null or player == null or not is_instance_valid(player):
		return
	_mote_t += delta
	var mm := _motes_mmi.multimesh
	var base := player.global_position
	for i in _mote_seeds.size():
		var s: Dictionary = _mote_seeds[i]
		var a: float = float(s["ang"]) + _mote_t * float(s["spd"]) * 0.28
		var r: float = float(s["rad"])
		var y: float = base.y + float(s["h"]) + sin(_mote_t * float(s["bob"]) + float(s["ph"])) * 1.15
		var p := Vector3(base.x + cos(a) * r, y, base.z + sin(a) * r)
		var pulse := float(s["sc"]) * (0.75 + 0.35 * sin(_mote_t * 2.2 + float(s["ph"])))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * pulse), p))


func _water_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/water.gdshader")
	if def.has("water_shallow"):
		m.set_shader_parameter("shallow_color", def["water_shallow"])
	if def.has("water_deep"):
		m.set_shader_parameter("deep_color", def["water_deep"])
	if def.has("water_foam"):
		m.set_shader_parameter("foam_color", def["water_foam"])
	return m


func _build_water() -> void:
	var wl := float(def.get("water_level", TerrainGen.WATER_LEVEL))
	if def.get("sea_plane", false):
		var smi := MeshInstance3D.new()
		var spm := PlaneMesh.new()
		spm.size = Vector2(TerrainGen.SIZE * 1.15, TerrainGen.SIZE * 1.15)
		spm.subdivide_width = 64
		spm.subdivide_depth = 64
		smi.mesh = spm
		smi.material_override = _water_material()
		smi.position = Vector3(0.0, wl, 0.0)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(smi)
		return
	var lake: Dictionary = def.get("lake", {})
	if not lake.is_empty():
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2.ONE * float(lake["r"]) * 2.6
		pm.subdivide_width = 24
		pm.subdivide_depth = 24
		mi.mesh = pm
		mi.material_override = _water_material()
		mi.position = Vector3(lake["pos"].x, wl, lake["pos"].y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var river: Dictionary = def.get("river", {})
	if not river.is_empty():
		var rmi := MeshInstance3D.new()
		var rpm := PlaneMesh.new()
		var rw := float(river.get("w", 40.0))
		var ramp := float(river.get("amp", 32.0))
		rpm.size = Vector2(rw * 2.8 + ramp * 2.6, TerrainGen.SIZE * 1.04)
		rpm.subdivide_width = 28
		rpm.subdivide_depth = 72
		rmi.mesh = rpm
		rmi.material_override = _water_material()
		rmi.position = Vector3(float(river.get("x", 0.0)), wl, 0.0)
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rmi)


## 真实可通行 3D 风格化拱桥（木桥/奈何石桥/黑曜熔岩桥/白玉飞桥/太初星轨光桥）
func _build_bridges() -> void:
	var bridges: Array = def.get("bridges", [])
	if bridges.is_empty():
		return
	var wl := float(def.get("water_level", TerrainGen.WATER_LEVEL))
	for br in bridges:
		var a2: Vector2 = br["a"]
		var b2: Vector2 = br["b"]
		var w := float(br.get("w", 8.0))
		var arch := float(br.get("arch", 3.2))
		var style := str(br.get("style", "stone"))
		var ya := maxf(ground_y(a2.x, a2.y), wl + 0.8)
		var yb := maxf(ground_y(b2.x, b2.y), wl + 0.8)
		var p_a := Vector3(a2.x, ya, a2.y)
		var p_b := Vector3(b2.x, yb, b2.y)
		var span := p_b - p_a
		var horiz := Vector3(span.x, 0.0, span.z)
		var length := horiz.length()
		if length < 2.0:
			continue
		var dir := horiz / length
		var right := Vector3(-dir.z, 0.0, dir.x)

		var deck_col := Color(0.45, 0.48, 0.54)
		var rail_col := Color(0.32, 0.35, 0.42)
		var glow_col := Color(0.42, 0.92, 1.0)
		var is_starlight := style == "starlight"
		match style:
			"wood":
				deck_col = Color(0.52, 0.35, 0.2)
				rail_col = Color(0.38, 0.24, 0.14)
				glow_col = Color(1.0, 0.82, 0.38)
			"obsidian":
				deck_col = Color(0.18, 0.13, 0.16)
				rail_col = Color(0.28, 0.14, 0.14)
				glow_col = Color(1.0, 0.42, 0.14)
			"jade":
				deck_col = Color(0.88, 0.87, 0.82)
				rail_col = Color(0.95, 0.78, 0.34)
				glow_col = Color(1.0, 0.92, 0.56)
			"starlight":
				deck_col = Color(0.56, 0.44, 0.92)
				rail_col = Color(0.96, 0.82, 0.46)
				glow_col = Color(0.82, 0.7, 1.0)

		var deck_mat: Material
		if is_starlight:
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.albedo_color = Color(0.62, 0.48, 1.0, 0.84)
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.emission_enabled = true
			sm.emission = Color(0.72, 0.58, 1.0)
			sm.emission_energy_multiplier = 1.35
			deck_mat = sm
		else:
			deck_mat = Toon.make(deck_col, {"outline": true})
		var rail_mat := Toon.make(rail_col, {"outline": true})
		var lamp_mat := Fx.glow_mat(glow_col)

		var root := Node3D.new()
		add_child(root)
		var segs := 12
		var seg_len := length / float(segs)
		for i in segs:
			var t0 := float(i) / float(segs)
			var t1 := float(i + 1) / float(segs)
			var tm := (t0 + t1) * 0.5
			var y0 := lerpf(ya, yb, t0) + sin(t0 * PI) * arch
			var y1 := lerpf(ya, yb, t1) + sin(t1 * PI) * arch
			var c0 := Vector3(lerpf(a2.x, b2.x, t0), y0, lerpf(a2.y, b2.y, t0))
			var c1 := Vector3(lerpf(a2.x, b2.x, t1), y1, lerpf(a2.y, b2.y, t1))
			var mid := (c0 + c1) * 0.5
			var seg_vec := c1 - c0
			var slen := seg_vec.length()
			var fwd := seg_vec.normalized()
			var up_v := right.cross(fwd).normalized()
			var basis := Basis(right, up_v, -fwd)

			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w, 0.55 if not is_starlight else 0.24, slen + 0.25)
			mi.mesh = bm
			mi.material_override = deck_mat
			mi.transform = Transform3D(basis, mid - up_v * 0.22)
			mi.create_trimesh_collision()
			root.add_child(mi)

			# 两侧护栏与发光桥柱
			for side in [-1.0, 1.0]:
				var rmi := MeshInstance3D.new()
				var rbm := BoxMesh.new()
				rbm.size = Vector3(0.32, 0.72 if not is_starlight else 0.18, slen + 0.15)
				rmi.mesh = rbm
				rmi.material_override = lamp_mat if (style == "obsidian" or is_starlight) else rail_mat
				rmi.transform = Transform3D(basis, mid + right * (side * (w * 0.5 - 0.22)) + up_v * (0.42 if not is_starlight else 0.12))
				root.add_child(rmi)

			if i == 2 or i == 6 or i == 10:
				for side: float in [-1.0, 1.0]:
					var ppos: Vector3 = mid + right * (side * (w * 0.5 - 0.15))
					if not is_starlight:
						# 桥墩入水
						var pier := MeshInstance3D.new()
						var pbm := BoxMesh.new()
						var ph := maxf(mid.y - wl + 6.0, 4.0)
						pbm.size = Vector3(0.9, ph, 0.9)
						pier.mesh = pbm
						pier.material_override = rail_mat
						pier.position = Vector3(ppos.x, mid.y - ph * 0.5 - 0.2, ppos.z)
						root.add_child(pier)
					# 桥头灵灯柱
					var post := MeshInstance3D.new()
					var post_m := BoxMesh.new()
					post_m.size = Vector3(0.36, 1.75, 0.36)
					post.mesh = post_m
					post.material_override = rail_mat
					post.position = ppos + Vector3(0, 0.9, 0)
					root.add_child(post)
					var orb := MeshInstance3D.new()
					var om := SphereMesh.new()
					om.radius = 0.24
					om.height = 0.48
					orb.mesh = om
					orb.material_override = lamp_mat
					orb.position = ppos + Vector3(0, 1.95, 0)
					root.add_child(orb)
				if i == 6 and lighting:
					lighting.register_point_light(mid + Vector3(0, 3.0, 0), glow_col, 1.6, 18.0, style in ["stone", "obsidian", "starlight"])


# ============================================================
# 六界专属大型地标建筑与异域奇观（让每个界域彻底独一无二！）
# ============================================================
func _build_realm_landmarks() -> void:
	if def.get("cloud_sea", false):
		_build_cloud_sea()
	if not (def.get("stairs", []) as Array).is_empty():
		_build_stairs()
	if not (def.get("village_stalls", []) as Array).is_empty():
		_build_village_stalls()
	if not (def.get("canyon_arches", []) as Array).is_empty():
		_build_canyon_arches()
	if not (def.get("forest_roots", []) as Array).is_empty():
		_build_forest_roots()
	if not (def.get("fortress_walls", []) as Array).is_empty() or not (def.get("lava_fissures", []) as Array).is_empty():
		_build_demon_fortress()
	if def.get("cosmic_ruins", false):
		_build_cosmic_ruins()


## 仙界专属：翻涌白金云海 + 环绕山崖的立体云涛 + 浮空仙亭云岛
func _build_cloud_sea() -> void:
	var cy := float(def.get("cloud_sea_y", -10.0))
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4400.0, 4400.0)
	pm.subdivide_width = 64
	pm.subdivide_depth = 64
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/cloud_sea.gdshader")
	sm.set_shader_parameter("cloud_light", Color(1.0, 0.98, 0.94, 1.0))
	sm.set_shader_parameter("cloud_shade", Color(0.58, 0.76, 0.96, 1.0))
	sm.set_shader_parameter("cloud_deep", Color(0.36, 0.58, 0.88, 1.0))
	sm.set_shader_parameter("height", 14.0)
	mi.material_override = sm
	mi.position = Vector3(0.0, cy + 8.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# 紧贴白玉云台左右两侧翻涌的 3D 立体云涛
	var puffs := []
	for i in 48:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := _rng.randf_range(-340.0, 280.0)
		var x := side * _rng.randf_range(42.0, 175.0)
		var base_asc := clampf((220.0 - z) / 440.0, 0.0, 1.0) * 28.0
		var y := _rng.randf_range(base_asc + 1.0, base_asc + 12.0)
		var s := _rng.randf_range(3.8, 7.6)
		puffs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.35, s * 0.72, s)), Vector3(x, y, z)))
	_multimesh("cloud_puff", puffs, false)
	# 远侧凌空悬浮的仙界云岛（衬托身处九重云霄之巅，御剑可自由环飞）
	var sky_isls := []
	for pos_v: Vector3 in [Vector3(-82, 24, 110), Vector3(84, 28, 105), Vector3(-96, 36, 15), Vector3(96, 38, 10), Vector3(-88, 48, -90), Vector3(88, 50, -95)]:
		sky_isls.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * 1.9), pos_v))
	_multimesh("floating_island", sky_isls, false)


## 人界青云 & 仙界上清专属：可真实行走的宏伟登仙青石阶 / 汉白玉天梯（含护栏与灯柱）
func _build_stairs() -> void:
	var stairs: Array = def.get("stairs", [])
	for st in stairs:
		var a2: Vector2 = st["a"]
		var b2: Vector2 = st["b"]
		var w := float(st.get("w", 11.0))
		var is_jade := str(st.get("style", "stone")) == "jade"
		var ya := ground_y(a2.x, a2.y)
		var yb := ground_y(b2.x, b2.y)
		var p_a := Vector3(a2.x, ya, a2.y)
		var p_b := Vector3(b2.x, yb, b2.y)
		var horiz := Vector3(b2.x - a2.x, 0.0, b2.y - a2.y)
		var hlen := horiz.length()
		if hlen < 2.0:
			continue
		var dir := horiz / hlen
		var right := Vector3(-dir.z, 0.0, dir.x)
		var span := p_b - p_a
		var fwd := span.normalized()
		var up_v := right.cross(fwd).normalized()
		var basis := Basis(right, up_v, -fwd)

		var step_mat := Toon.make(Color(0.92, 0.91, 0.86) if is_jade else Color(0.68, 0.66, 0.60), {"outline": true})
		var rail_mat := Toon.make(Color(0.96, 0.78, 0.34) if is_jade else Color(0.42, 0.40, 0.38), {"outline": true})
		var lamp_mat := Fx.glow_mat(Color(1.0, 0.92, 0.56) if is_jade else Color(1.0, 0.80, 0.42))

		var root := Node3D.new()
		add_child(root)
		# 光滑可步行斜坡基底（保证角色上阶梯丝滑不卡脚）
		var ramp := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(w, 0.8, span.length() + 1.5)
		ramp.mesh = rbm
		ramp.material_override = step_mat
		ramp.transform = Transform3D(basis, (p_a + p_b) * 0.5 - up_v * 0.35)
		ramp.create_trimesh_collision()
		root.add_child(ramp)

		# 清晰可见的阶梯台阶踏面
		var steps := 18
		for i in steps:
			var t := (float(i) + 0.5) / float(steps)
			var pos := p_a.lerp(p_b, t)
			var smi := MeshInstance3D.new()
			var sbm := BoxMesh.new()
			sbm.size = Vector3(w - 0.6, 0.42, hlen / float(steps) + 0.4)
			smi.mesh = sbm
			smi.material_override = step_mat
			smi.position = pos + Vector3(0.0, 0.06, 0.0)
			smi.rotation.y = atan2(dir.x, dir.z)
			root.add_child(smi)

		# 两侧雕花扶手与灯柱
		for side: float in [-1.0, 1.0]:
			var rmi := MeshInstance3D.new()
			var rail_bm := BoxMesh.new()
			rail_bm.size = Vector3(0.55, 1.15, span.length() + 1.0)
			rmi.mesh = rail_bm
			rmi.material_override = rail_mat
			rmi.transform = Transform3D(basis, (p_a + p_b) * 0.5 + right * (side * (w * 0.5 + 0.1)) + up_v * 0.65)
			root.add_child(rmi)
			for k in [0, 1, 2, 3]:
				var pt := float(k) / 3.0
				var ppos: Vector3 = p_a.lerp(p_b, pt) + right * (side * (w * 0.5 + 0.1))
				var pillar := MeshInstance3D.new()
				var pbm := BoxMesh.new()
				pbm.size = Vector3(0.75, 2.5, 0.75)
				pillar.mesh = pbm
				pillar.material_override = rail_mat
				pillar.position = ppos + Vector3(0.0, 1.25, 0.0)
				root.add_child(pillar)
				var orb := MeshInstance3D.new()
				var om := SphereMesh.new()
				om.radius = 0.28
				om.height = 0.56
				orb.mesh = om
				orb.material_override = lamp_mat
				orb.position = ppos + Vector3(0.0, 2.75, 0.0)
				root.add_child(orb)


## 山村坊市 / 冥界茶棚木构摊位（让起点广场充满烟火气，告别光秃空地！）
func _build_village_stalls() -> void:
	var wood_mat := Toon.make(Color(0.46, 0.28, 0.16), {"outline": true})
	var lamp_col := Color(0.42, 0.92, 1.0) if region_id == "mingjie" else Color(1.0, 0.80, 0.38)
	var lamp_mat := Fx.glow_mat(lamp_col)
	for st in def.get("village_stalls", []):
		var pos2: Vector2 = st["pos"]
		var yaw := deg_to_rad(float(st.get("yaw", 0.0)))
		var roof_col: Color = st.get("color", Color(0.76, 0.24, 0.2))
		var roof_mat := Toon.make(roof_col, {"outline": true})
		var root := Node3D.new()
		root.position = Vector3(pos2.x, ground_y(pos2.x, pos2.y), pos2.y)
		root.rotation.y = yaw
		add_child(root)
		# 四根立柱
		for cx: float in [-2.2, 2.2]:
			for cz: float in [-1.3, 1.3]:
				var post := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.24, 3.3, 0.24)
				post.mesh = bm
				post.material_override = wood_mat
				post.position = Vector3(cx, 1.65, cz)
				root.add_child(post)
		# 斜坡布篷屋顶
		var roof := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(5.4, 0.24, 3.6)
		roof.mesh = rbm
		roof.material_override = roof_mat
		roof.position = Vector3(0.0, 3.45, 0.0)
		roof.rotation.x = deg_to_rad(10.0)
		root.add_child(roof)
		# 货柜长案
		var counter := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = Vector3(4.2, 1.0, 1.1)
		counter.mesh = cbm
		counter.material_override = wood_mat
		counter.position = Vector3(0.0, 0.5, 0.6)
		counter.create_convex_collision()
		root.add_child(counter)
		# 檐下挂灯
		for lx: float in [-1.8, 1.8]:
			var lorb := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.24
			sm.height = 0.48
			lorb.mesh = sm
			lorb.material_override = lamp_mat
			lorb.position = Vector3(lx, 2.9, 1.35)
			root.add_child(lorb)


## 落霞大峡谷专属：凌空横跨 56m 赤壁绝崖之上的天然丹霞巨石拱门！
func _build_canyon_arches() -> void:
	var arch_mat := Toon.make(Color(0.72, 0.34, 0.20), {"outline": true})
	var arch_mat2 := Toon.make(Color(0.58, 0.25, 0.16), {"outline": true})
	for ar in def.get("canyon_arches", []):
		var p2: Vector2 = ar["pos"]
		var span := float(ar.get("span", 66.0))
		var ah := float(ar.get("height", 26.0))
		var thick := float(ar.get("thick", 5.5))
		var yaw := deg_to_rad(float(ar.get("yaw", 0.0)))
		var base_y := ground_y(p2.x, p2.y)
		var root := Node3D.new()
		root.position = Vector3(p2.x, base_y, p2.y)
		root.rotation.y = yaw
		add_child(root)
		var segs := 13
		for i in segs:
			var t := float(i) / float(segs - 1)  # 0..1
			var x := lerpf(-span * 0.5, span * 0.5, t)
			var y := sin(t * PI) * ah + 4.0
			var slope := cos(t * PI) * PI * ah / span
			var angle := atan(slope)
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var seg_w := (span / float(segs - 1)) * 1.35
			var seg_t := thick * (1.28 - 0.38 * sin(t * PI))
			bm.size = Vector3(seg_w, seg_t, thick * 1.45)
			seg.mesh = bm
			seg.material_override = arch_mat if i % 2 == 0 else arch_mat2
			seg.position = Vector3(x, y, 0.0)
			seg.rotation.z = angle
			root.add_child(seg)


## 万妖青丘专属：横跨苔藓林道上空的巨型盘绕古树根拱门 + 浮游翠绿妖灵光点！
func _build_forest_roots() -> void:
	var bark_mat := Toon.make(Color(0.32, 0.22, 0.15), {"outline": true})
	var moss_mat := Toon.make(Color(0.22, 0.58, 0.30), {"outline": true})
	var glow_mat := Fx.glow_mat(Color(0.40, 1.0, 0.72))
	for rt in def.get("forest_roots", []):
		var p2: Vector2 = rt["pos"]
		var span := float(rt.get("span", 36.0))
		var ah := float(rt.get("height", 15.0))
		var yaw := deg_to_rad(float(rt.get("yaw", 0.0)))
		var base_y := ground_y(p2.x, p2.y)
		var root := Node3D.new()
		root.position = Vector3(p2.x, base_y, p2.y)
		root.rotation.y = yaw
		add_child(root)
		var segs := 14
		for i in segs:
			var t := float(i) / float(segs - 1)
			var x := lerpf(-span * 0.5, span * 0.5, t)
			var y := sin(t * PI) * ah
			var z := sin(t * TAU) * 2.2
			var slope := cos(t * PI) * PI * ah / span
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			var rad := lerpf(1.7, 0.9, sin(t * PI))
			cm.top_radius = rad * 0.9
			cm.bottom_radius = rad
			cm.height = (span / float(segs - 1)) * 1.45
			mi.mesh = cm
			mi.material_override = bark_mat if i % 3 != 0 else moss_mat
			mi.position = Vector3(x, y, z)
			mi.rotation.z = atan(slope) - PI * 0.5
			root.add_child(mi)
			if i in [4, 7, 10]:
				var orb := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.34
				sm.height = 0.68
				orb.mesh = sm
				orb.material_override = glow_mat
				orb.position = Vector3(x, y - 1.6, z)
				root.add_child(orb)


## 九幽魔域专属：尖刺黑曜石魔城城墙、烈焰烽火堡垒 + 地表龟裂炽红熔岩火缝！
func _build_demon_fortress() -> void:
	var wall_mat := Toon.make(Color(0.14, 0.09, 0.12), {"outline": true})
	var trim_mat := Toon.make(Color(0.28, 0.11, 0.14), {"outline": true})
	var lava_mat := Fx.glow_mat(Color(1.0, 0.36, 0.08))
	var fire_mat := Fx.glow_mat(Color(1.0, 0.52, 0.12))

	# 1. 黑曜魔城城墙与烽火堡垒
	for wl_def in def.get("fortress_walls", []):
		var a2: Vector2 = wl_def["a"]
		var b2: Vector2 = wl_def["b"]
		var wh := float(wl_def.get("h", 14.0))
		var span2 := b2 - a2
		var wlen := span2.length()
		if wlen < 2.0:
			continue
		var mid2 := (a2 + b2) * 0.5
		var my := (ground_y(a2.x, a2.y) + ground_y(b2.x, b2.y)) * 0.5
		var yaw := atan2(span2.x, span2.y)

		var wall := MeshInstance3D.new()
		var wbm := BoxMesh.new()
		wbm.size = Vector3(3.4, wh, wlen)
		wall.mesh = wbm
		wall.material_override = wall_mat
		wall.position = Vector3(mid2.x, my + wh * 0.38, mid2.y)
		wall.rotation.y = yaw
		wall.create_convex_collision()
		add_child(wall)

		# 城墙中段发光血魔符纹条
		var stripe := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(3.65, 0.65, wlen * 0.94)
		stripe.mesh = sbm
		stripe.material_override = lava_mat
		stripe.position = Vector3(mid2.x, my + wh * 0.58, mid2.y)
		stripe.rotation.y = yaw
		add_child(stripe)

		# 城墙两端尖刺黑曜箭塔 + 熊熊烈焰烽火台
		for ep: Vector2 in [a2, b2]:
			var ey := ground_y(ep.x, ep.y)
			var tower := MeshInstance3D.new()
			var tbm := BoxMesh.new()
			tbm.size = Vector3(6.2, wh + 6.5, 6.2)
			tower.mesh = tbm
			tower.material_override = trim_mat
			tower.position = Vector3(ep.x, ey + (wh + 6.5) * 0.42, ep.y)
			tower.create_convex_collision()
			add_child(tower)
			var flame := MeshInstance3D.new()
			var fsm := SphereMesh.new()
			fsm.radius = 1.65
			fsm.height = 3.2
			flame.mesh = fsm
			flame.material_override = fire_mat
			flame.position = Vector3(ep.x, ey + wh + 4.4, ep.y)
			add_child(flame)
			if lighting:
				lighting.register_point_light(flame.position + Vector3(0, 1.5, 0), Color(1.0, 0.36, 0.12), 2.4, 28.0, true)

	# 2. 地表龟裂发光熔岩火缝（紧贴实心焦黑火山地面，绝非整片海面！）
	for lf in def.get("lava_fissures", []):
		var a2: Vector2 = lf["a"]
		var b2: Vector2 = lf["b"]
		var fw := float(lf.get("w", 2.4))
		var segs := 10
		for i in segs:
			var t0 := float(i) / float(segs)
			var t1 := float(i + 1) / float(segs)
			var p0 := a2.lerp(b2, t0) + Vector2(sin(t0 * PI * 3.0) * 3.2, 0.0)
			var p1 := a2.lerp(b2, t1) + Vector2(sin(t1 * PI * 3.0) * 3.2, 0.0)
			var c0 := Vector3(p0.x, ground_y(p0.x, p0.y) + 0.14, p0.y)
			var c1 := Vector3(p1.x, ground_y(p1.x, p1.y) + 0.14, p1.y)
			var seg_v := c1 - c0
			var slen := seg_v.length()
			if slen < 0.2:
				continue
			var fwd := seg_v / slen
			var r_v := Vector3(-fwd.z, 0.0, fwd.x).normalized()
			var u_v := r_v.cross(fwd).normalized()
			var crack := MeshInstance3D.new()
			var cbm := BoxMesh.new()
			cbm.size = Vector3(fw * (0.7 + 0.4 * sin(t0 * PI)), 0.16, slen + 0.35)
			crack.mesh = cbm
			crack.material_override = lava_mat
			crack.transform = Transform3D(Basis(r_v, u_v, -fwd), (c0 + c1) * 0.5)
			add_child(crack)


## 太初神墟专属：深空反重力悬浮巨石阵列 + 苍穹三重巨型旋转太初星环！
func _build_cosmic_ruins() -> void:
	var slab_mat := Toon.make(Color(0.28, 0.22, 0.48), {"outline": true})
	var gold_ring_mat := Fx.glow_mat(Color(1.0, 0.84, 0.42))
	var violet_ring_mat := Fx.glow_mat(Color(0.74, 0.48, 1.0))

	# 1. 苍穹三重巨型倾斜发光星环（在 _process 中缓缓旋转，视觉震撼度拉满！）
	var ring_specs := [
		{"r": 54.0, "thick": 1.15, "pos": Vector3(0.0, 56.0, -35.0), "rot": Vector3(22.0, 10.0, 18.0), "mat": gold_ring_mat, "spd": 0.14},
		{"r": 86.0, "thick": 1.45, "pos": Vector3(0.0, 62.0, -55.0), "rot": Vector3(-30.0, 25.0, -24.0), "mat": violet_ring_mat, "spd": -0.09},
		{"r": 124.0, "thick": 1.75, "pos": Vector3(0.0, 68.0, -70.0), "rot": Vector3(14.0, -18.0, 35.0), "mat": gold_ring_mat, "spd": 0.06},
	]
	for rs in ring_specs:
		var rmi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = float(rs["r"]) - float(rs["thick"])
		tm.outer_radius = float(rs["r"]) + float(rs["thick"])
		tm.rings = 48
		tm.ring_segments = 12
		rmi.mesh = tm
		rmi.material_override = rs["mat"]
		rmi.position = rs["pos"]
		var rot_d: Vector3 = rs["rot"]
		rmi.rotation_degrees = rot_d
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rmi)
		_cosmic_rings.append({"node": rmi, "spd": float(rs["spd"])})

	# 2. 满天悬浮倾斜的反重力巨石与破碎浮空神庙断壁（围绕玩家视野与四周星渊高低错落悬空！）
	var isl_xforms := []
	for i in 56:
		var ang := TAU * float(i) / 56.0 + _rng.randf_range(-0.1, 0.1)
		var dist := _rng.randf_range(40.0, 385.0)
		var x := cos(ang) * dist
		var z := sin(ang) * dist - 10.0
		var base_y := maxf(ground_y(x, z), 10.0)
		var h_off := _rng.randf_range(12.0, 68.0)
		if i % 3 == 0:
			var sc := _rng.randf_range(0.9, 2.4)
			isl_xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(x, base_y + h_off, z)))
		else:
			var slab := MeshInstance3D.new()
			var sbm := BoxMesh.new()
			var sx := _rng.randf_range(3.5, 12.0)
			var sy := _rng.randf_range(1.6, 5.5)
			var sz := _rng.randf_range(3.5, 11.0)
			sbm.size = Vector3(sx, sy, sz)
			slab.mesh = sbm
			slab.material_override = slab_mat
			slab.position = Vector3(x, base_y + h_off, z)
			slab.rotation_degrees = Vector3(_rng.randf_range(-28.0, 28.0), _rng.randf_range(0.0, 360.0), _rng.randf_range(-28.0, 28.0))
			add_child(slab)
			# 浮石底部紫色反重力法阵光条
			var glow := MeshInstance3D.new()
			var gbm := BoxMesh.new()
			gbm.size = Vector3(sx * 0.72, 0.35, sz * 0.72)
			glow.mesh = gbm
			glow.material_override = violet_ring_mat
			glow.position = Vector3(0.0, -sy * 0.52, 0.0)
			slab.add_child(glow)
	_multimesh("floating_island", isl_xforms, false)


func _place(model: String, x: float, z: float, yaw_deg := 0.0, scale := 1.0) -> Node3D:
	var n := ModelLib.spawn(model)
	add_child(n)
	n.position = Vector3(x, ground_y(x, z), z)
	n.rotation.y = deg_to_rad(yaw_deg)
	n.scale = Vector3.ONE * scale
	return n


func _build_props() -> void:
	for p in def["props"]:
		var pos: Vector2 = p["pos"]
		var sc := float(p.get("scale", 1.0))
		var n := _place(p["model"], pos.x, pos.y, float(p.get("yaw", 0.0)), sc)
		if p.get("on_water", false):
			n.position.y = maxf(n.position.y, TerrainGen.WATER_LEVEL - 0.12)
		if p.get("no_collide", false):
			pass
		elif p.get("collide", false):
			for mi in Toon._meshes(n):
				mi.create_trimesh_collision()
		else:
			for mi in Toon._meshes(n):
				mi.create_convex_collision()
		if p.has("light") and lighting:
			var always_on := bool(p.get("always_light", false))
			var def_energy := 1.45 if always_on and bool(def.get("day_cycle", true)) else 2.4
			lighting.register_point_light(
				n.position + Vector3(0.0, 2.5 * sc, 0.0),
				p["light"],
				float(p.get("light_energy", def_energy)),
				float(p.get("light_range", 15.0)),
				always_on
			)
		if p.get("tag", "") == "altar":
			altar_pos = n.global_position
			interactables.append({"pos": altar_pos, "r": 4.5, "prompt": func(): return "F 法台（打坐 / 突破）", "act": _altar_dialog})


func _rel_xform(n: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != root and n != null:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## MultiMesh 空间分块批量绘制（植被 / 竹林 / 垂柳 / 奇石 / 远山），精确视锥+距离剔除，2400m 满密景致依旧移动端 60fps！
func _multimesh(model: String, xforms: Array, shadow := true) -> void:
	if xforms.is_empty():
		return
	var vis_end := 0.0
	var cell_size := 0.0
	if model in ["grass_tuft", "spider_lily"]:
		vis_end = 165.0
		cell_size = 200.0
	elif model in ["stone_lantern", "weapons_rack", "market_cart"]:
		vis_end = 360.0
		cell_size = 320.0
	elif model in ["rock_a", "rock_b", "cliff_arch_rock", "spirit_mushroom"]:
		vis_end = 480.0
		cell_size = 380.0
	elif model in ["pine_tree", "tree_round", "bamboo_cluster", "willow_blossom", "giant_sword_monument", "beast_totem", "jade_pillar", "blood_obelisk", "lava_spire", "demon_giant_tree"]:
		vis_end = 760.0
		cell_size = 440.0

	var groups := {}
	if cell_size > 1.0 and xforms.size() > 64:
		for xf: Transform3D in xforms:
			var gx := int(floorf(xf.origin.x / cell_size))
			var gz := int(floorf(xf.origin.z / cell_size))
			var key := Vector2i(gx, gz)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(xf)
	else:
		groups[Vector2i.ZERO] = xforms

	var src := ModelLib.spawn(model)
	var src_meshes := Toon._meshes(src)
	var prepared := []
	for mi in src_meshes:
		if mi.mesh == null:
			continue
		var rel := _rel_xform(mi, src)
		var mesh: Mesh = mi.mesh.duplicate()
		for j in mesh.get_surface_count():
			var mat := mi.get_surface_override_material(j)
			if mat == null:
				mat = mi.get_active_material(j)
			mesh.surface_set_material(j, mat)
		prepared.append({"mesh": mesh, "rel": rel})
	src.free()

	for gkey in groups:
		var chunk: Array = groups[gkey]
		for item in prepared:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = item["mesh"]
			mm.instance_count = chunk.size()
			var rel: Transform3D = item["rel"]
			for i in chunk.size():
				mm.set_instance_transform(i, (chunk[i] as Transform3D) * rel)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end > 0.0:
				mmi.visibility_range_end = vis_end
			add_child(mmi)


func _scatter() -> void:
	var models: Array = def["tree_models"]
	var min_dist := 5.0
	for m in models:
		if m in ["shattered_temple", "divine_monolith", "demon_giant_tree"]:
			min_dist = maxf(min_dist, 12.0)
		elif m in ["lava_spire", "blood_obelisk", "jade_pillar"]:
			min_dist = maxf(min_dist, 7.5)
	var sp2: Vector2 = def["spawn"]
	var per_model := {}
	var placed: Array[Vector2] = []
	var tries := 0
	var t_count := int(def["tree_count"])
	while placed.size() < t_count and tries < t_count * 14:
		tries += 1
		var x := _rng.randf_range(-TerrainGen.HALF, TerrainGen.HALF)
		var z := _rng.randf_range(-TerrainGen.HALF, TerrainGen.HALF)
		if not terrain.is_scatter_ok(x, z, 0.8):
			continue
		var p := Vector2(x, z)
		if p.distance_to(sp2) < 24.0:
			continue
		var close := false
		for pr in def["props"]:
			if p.distance_to(pr["pos"]) < 9.5:
				close = true
				break
		if close:
			continue
		for np in def["npcs"]:
			if p.distance_to(np["pos"]) < 7.0:
				close = true
				break
		if close:
			continue
		for q in placed:
			if q.distance_to(p) < min_dist:
				close = true
				break
		if close:
			continue
		placed.append(p)
		var m: String = models[_rng.randi() % models.size()]
		var s := _rng.randf_range(0.8, 1.35)
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, ground_y(x, z) - 0.1, z))
		if not per_model.has(m):
			per_model[m] = []
		per_model[m].append(t)
		var col_r := 1.1 if m in ["demon_giant_tree", "shattered_temple", "lava_spire"] else 0.45
		_add_cylinder_collider(Vector3(x, ground_y(x, z), z), col_r * s, 4.0)
	for m in per_model:
		_multimesh(m, per_model[m])
	# 岩石
	var rocks := {"rock_a": [], "rock_b": []}
	for i in def["rock_count"]:
		for _k in 10:
			var x := _rng.randf_range(-TerrainGen.HALF, TerrainGen.HALF)
			var z := _rng.randf_range(-TerrainGen.HALF, TerrainGen.HALF)
			if not terrain.is_scatter_ok(x, z, 0.86):
				continue
			var rp := Vector2(x, z)
			if rp.distance_to(sp2) < 26.0:
				continue
			var rclose := false
			for pr in def["props"]:
				if rp.distance_to(pr["pos"]) < 8.0:
					rclose = true
					break
			if rclose:
				continue
			for np in def["npcs"]:
				if rp.distance_to(np["pos"]) < 7.0:
					rclose = true
					break
			if rclose:
				continue
			var key := "rock_a" if _rng.randf() < 0.6 else "rock_b"
			var s := _rng.randf_range(0.6, 1.4)
			rocks[key].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, ground_y(x, z) - 0.2, z)))
			var r := (0.7 if key == "rock_a" else 1.3) * s
			_add_cylinder_collider(Vector3(x, ground_y(x, z), z), r, 2.0 * s)
			break
	for k in rocks:
		_multimesh(k, rocks[k])
	# 界域地表植被（人界草丛 / 妖界荧光灵菇 / 冥界彼岸花 / 魔神界碎石）
	var gm: String = str(def.get("ground_model", "grass_tuft"))
	var gsc: Array = def.get("ground_scale", [0.7, 1.4])
	var g_min := float(gsc[0])
	var g_max := float(gsc[1])
	var grass := []
	var gcount: int = int(def["grass_count"] * 0.35) if OS.has_feature("web") else int(def["grass_count"])
	for i in gcount:
		var x := _rng.randf_range(-TerrainGen.HALF * 0.9, TerrainGen.HALF * 0.9)
		var z := _rng.randf_range(-TerrainGen.HALF * 0.9, TerrainGen.HALF * 0.9)
		var zone := terrain.zone_at(x, z)
		if zone == "lake" or zone == "path":
			continue
		if zone == "flat":
			var paved := false
			for f in def["flats"]:
				if f.get("paved", false) and Vector2(x, z).distance_to(f["pos"]) < f["r"] + 1.0:
					paved = true
			if paved:
				continue
		if terrain.normal_at(x, z).y < 0.8:
			continue
		var s := _rng.randf_range(g_min, g_max)
		grass.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, ground_y(x, z) - 0.05, z)))
	_multimesh(gm, grass, false)


func _add_cylinder_collider(pos: Vector3, r: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h
	col.shape = cyl
	body.add_child(col)
	body.position = pos + Vector3(0, h * 0.5, 0)
	add_child(body)


func _build_peaks() -> void:
	var n_peaks := int(def["peaks"])
	if n_peaks > 0:
		var xf := []
		for i in n_peaks:
			var a := TAU * float(i) / float(n_peaks) + _rng.randf_range(-0.15, 0.15)
			var r := _rng.randf_range(TerrainGen.HALF + 20.0, TerrainGen.HALF + 280.0)
			var s := _rng.randf_range(3.2, 6.4)
			var x := cos(a) * r
			var z := sin(a) * r
			xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(1.2, 1.9), s)), Vector3(x, ground_y(x, z) - 18.0, z)))
		_multimesh("karst_peak", xf)
	if not def.get("cosmic_ruins", false):
		var clouds := []
		for i in 48:
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(200.0, TerrainGen.HALF * 1.05)
			clouds.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(4.2, 8.6)), Vector3(cos(a) * r, _rng.randf_range(105.0, 175.0), sin(a) * r)))
		_multimesh("cloud_puff", clouds, false)


# ============================================================
# 角色
# ============================================================
func _spawn_player(pos: Vector3, yaw: float) -> void:
	var f := Fighter.new()
	f.is_player = true
	f.team = "player"
	f.display_name = "你"
	f.realm_idx = GameState.realm_idx
	f.stage = GameState.stage
	if GameState.demonic or GameState.school == "demon":
		f.model_name = "demon_cultivator" if GameState.demonic else "cultivator_sword"
		f.weapon_name = "demon_blade"
		f.skill_set = "demon"
	else:
		f.skill_set = GameState.school
	f.rotation.y = yaw
	f.position = pos
	f.walk_speed = 8.4
	f.setup_stats(GameState.player_stats())
	add_child(f)
	f.brain = PlayerBrain.new(rig)
	f.defeated.connect(_on_player_defeated)
	player = f
	rig.follow = f
	rig.snap_behind(f)
	if weather:
		weather.follow_target = f
	if lighting:
		lighting._follow = f
	if hud:
		hud.player = f


func _make_npc(name_: String, pos2: Vector2, yaw_deg: float, team: String, model: String, weapon: String, set_name: String, realm: int, stage: int) -> Fighter:
	var f := Fighter.new()
	f.display_name = name_
	f.team = team
	f.model_name = model
	f.weapon_name = weapon
	f.skill_set = set_name
	f.realm_idx = realm
	f.stage = stage
	f.position = Vector3(pos2.x, ground_y(pos2.x, pos2.y) + 0.2, pos2.y)
	f.rotation.y = deg_to_rad(yaw_deg)
	f.setup_stats(RealmData.stats_for(realm, stage))
	add_child(f)
	return f


func _npc_talkable(f: Fighter) -> bool:
	return is_instance_valid(f) and f.is_alive() and f.team == "neutral" and not sparring


func _model_for_npc(kind: String) -> String:
	match kind:
		"elder", "beggar_master", "storyteller", "ferryman", "drunk_sword", "exiled_immortal", "star_keeper", "blacksmith", "tree_spirit":
			return "elder_sage"
		"yaochi_fairy", "mengpo", "herb_merchant":
			return "fairy_maiden"
		"fox_immortal", "rebel_yaoxiu":
			return "fox_demon"
		"blackmarket", "canyon_black", "ghost_broker", "demon_patriarch":
			return "demon_cultivator"
	return "cultivator_sword"


func _register_npc(f: Fighter, kind: String) -> void:
	npcs.append({"name": f.display_name, "node": f, "kind": kind, "home": f.position})


func _spawn_npcs() -> void:
	for n in def["npcs"]:
		_spawn_single_npc(n)


func _spawn_single_npc(n: Dictionary) -> Fighter:
	var pos: Vector2 = n["pos"]
	var kind: String = str(n.get("kind", "storyteller"))
	var custom_mdl := str(n.get("model", ""))
	var mdl := custom_mdl if custom_mdl != "" else _model_for_npc(kind)
	var yaw := float(n.get("yaw", 0.0))
	var realm_v := int(n.get("realm", 1))
	var stage_v := int(n.get("stage", 0))
	match kind:
		"spar":
			var f := _make_npc(str(n["name"]), pos, yaw, "neutral", mdl, "flying_sword", "sword", realm_v, stage_v)
			f.tint = Color(0.9, 0.97, 1.0)
			f.brain = AIBrain.new({"passive": true, "aggression": 0.62, "dodge_chance": 0.32, "block_chance": 0.3, "skill_chance": 0.34})
			f.soul_out_on_defeat = false
			f.defeated.connect(_on_spar_defeated)
			if spar_partner == null:
				spar_partner = f
				spar_reward = int(n.get("reward", 10))
			_register_npc(f, kind)
			var f_ref := f
			interactables.append({"node": f, "r": 3.8, "prompt": func(): return ("F 与%s交谈/切磋" % f_ref.display_name) if _npc_talkable(f_ref) else "", "act": func():
				if f_ref == spar_partner:
					_spar_dialog()
				else:
					NpcDialogs.open_npc("drunk_sword", f_ref, self)})
			return f
		"merchant":
			var f2 := _make_npc(str(n["name"]), pos, yaw, "neutral", mdl, "", "sword", 0, 0)
			f2.brain = AIBrain.new({"passive": true})
			_register_npc(f2, kind)
			interactables.append({"node": f2, "r": 3.8, "prompt": func(): return ("F 坊市·%s" % f2.display_name) if _npc_talkable(f2) else "", "act": _shop_dialog})
			return f2
		"elder":
			var f3 := _make_npc(str(n["name"]), pos, yaw, "neutral", mdl, "flying_sword", "sword", realm_v, stage_v)
			f3.brain = AIBrain.new({"passive": true})
			_register_npc(f3, kind)
			interactables.append({"node": f3, "r": 3.8, "prompt": func(): return ("F 拜见%s" % f3.display_name) if _npc_talkable(f3) else "", "act": func(): _elder_dialog(f3)})
			return f3
		"ferryman":
			var f4 := _make_npc(str(n["name"]), pos, yaw, "neutral", mdl, "", "sword", realm_v, stage_v)
			f4.tint = Color(0.75, 0.88, 1.0)
			f4.brain = AIBrain.new({"passive": true})
			_register_npc(f4, kind)
			interactables.append({"node": f4, "r": 4.0, "prompt": func(): return ("F %s（治伤 / 洗业 / 引魂）" % f4.display_name) if _npc_talkable(f4) else "", "act": _ferryman_dialog})
			return f4
		"blackmarket":
			var f5 := _make_npc(str(n["name"]), pos, yaw, "neutral", mdl, "demon_blade", "demon", 2, 0)
			f5.brain = AIBrain.new({"passive": true})
			_register_npc(f5, kind)
			interactables.append({"node": f5, "r": 4.0, "prompt": func(): return "F 九幽黑市（丹药 / 破界令 / 淘宝）" if _npc_talkable(f5) else "", "act": _blackmarket_dialog})
			return f5
		"herb_merchant":
			var f6 := _make_npc(str(n["name"]), pos, yaw, "neutral", mdl, "", "sword", realm_v, stage_v)
			f6.tint = Color(0.86, 1.0, 0.90)
			f6.brain = AIBrain.new({"passive": true})
			_register_npc(f6, kind)
			interactables.append({"node": f6, "r": 4.0, "prompt": func(): return ("F %s（灵草 / 丹药）" % f6.display_name) if _npc_talkable(f6) else "", "act": _herb_merchant_dialog})
			return f6
		_:
			var dark_kinds := ["canyon_black", "rebel_yaoxiu", "mengpo", "ghost_broker", "blacksmith", "demon_patriarch"]
			var is_dark := kind in dark_kinds
			var weapon := "flying_sword" if kind in ["drunk_sword", "rogue_sword", "sword_spirit", "beggar_master"] else ("demon_blade" if kind in ["demon_patriarch", "blacksmith"] else "")
			var fn := _make_npc(str(n["name"]), pos, yaw, "neutral",
				mdl, weapon, "demon" if is_dark else "sword",
				realm_v, stage_v)
			match kind:
				"beggar_master": fn.tint = Color(0.92, 0.88, 0.82)
				"peddler", "storyteller", "hunter": fn.tint = Color(0.96, 0.90, 0.78)
				"fox_immortal": fn.tint = Color(1.0, 0.88, 0.96)
				"tree_spirit": fn.tint = Color(0.74, 1.0, 0.80)
				"mengpo", "ghost_scholar": fn.tint = Color(0.78, 0.90, 1.0)
				"yaochi_fairy", "exiled_immortal": fn.tint = Color(1.0, 0.97, 0.86)
				"star_keeper", "time_traveler", "sword_spirit": fn.tint = Color(0.88, 0.82, 1.0)
				"blacksmith": fn.tint = Color(1.0, 0.70, 0.52)
			fn.brain = AIBrain.new({"passive": true})
			_register_npc(fn, kind)
			var k_copy := kind
			var n_ref := fn
			interactables.append({
				"node": fn, "r": 4.0,
				"prompt": func(): return ("F 与【%s】交谈" % n_ref.display_name) if _npc_talkable(n_ref) else "",
				"act": func(): NpcDialogs.open_npc(k_copy, n_ref, self),
			})
			return fn


func _spawn_enemy(e: Dictionary, team: String) -> Fighter:
	var pos: Vector2 = e["pos"]
	var demon := team == "demon"
	var boss: bool = bool(e.get("boss", false))
	var nm := str(e["name"])
	var mdl := "boss_warlord" if boss else ("fox_demon" if (nm.contains("狐") or nm.contains("青丘")) else ("demon_cultivator" if demon else "cultivator_sword"))
	var wpn := "demon_blade" if (demon or boss) else "flying_sword"
	var f := Fighter.new()
	f.display_name = nm
	f.team = team
	f.model_name = mdl
	f.weapon_name = wpn
	f.skill_set = "demon" if demon else "sword"
	f.realm_idx = int(e["realm"])
	f.stage = int(e["stage"])
	f.model_scale = 1.12 if boss else 1.0
	f.position = Vector3(pos.x, ground_y(pos.x, pos.y) + 0.2, pos.y)
	f.rotation.y = deg_to_rad(_rng.randf_range(0, 360))
	var s := RealmData.stats_for(f.realm_idx, f.stage)
	s["hp"] *= 2.2 if boss else 0.8
	s["atk"] *= 1.1 if boss else 0.85
	f.setup_stats(s)
	add_child(f)
	if boss:
		f.max_poise = 165.0
		f.poise = 165.0
	f.brain = AIBrain.new({
		"aggression": 0.72 if boss else 0.55, "dodge_chance": 0.35 if boss else 0.2,
		"block_chance": 0.32 if boss else 0.18, "skill_chance": 0.38 if boss else 0.22,
		"aggro_radius": 16.0 if boss else 12.0,
	})
	f.set_meta("spawn_def", e)
	f.set_meta("spawn_team", team)
	f.set_meta("boss", boss)
	f.set_meta("is_boss", boss)
	f.defeated.connect(_on_enemy_defeated)
	f.died.connect(_on_enemy_died)
	enemies.append(f)
	return f


## 生成野外四足妖兽（spirit_beast 独立骨骼模型，击杀必掉妖丹 beast_cores！）
func _spawn_beast(b: Dictionary) -> Fighter:
	var pos: Vector2 = b["pos"]
	var f := Fighter.new()
	f.display_name = str(b["name"])
	f.team = "demon"
	f.model_name = "spirit_beast"
	f.weapon_name = ""
	f.skill_set = "demon"
	f.realm_idx = int(b.get("realm", 0))
	f.stage = int(b.get("stage", 1))
	f.walk_speed = 7.4
	if b.has("tint"):
		f.tint = b["tint"]
	f.position = Vector3(pos.x, ground_y(pos.x, pos.y) + 0.2, pos.y)
	f.rotation.y = deg_to_rad(_rng.randf_range(0, 360))
	var s := RealmData.stats_for(f.realm_idx, f.stage)
	s["hp"] *= 0.95
	s["atk"] *= 0.92
	f.setup_stats(s)
	add_child(f)
	f.brain = AIBrain.new({
		"aggression": 0.68, "dodge_chance": 0.22, "block_chance": 0.08,
		"skill_chance": 0.26, "aggro_radius": 15.0,
	})
	f.set_meta("spawn_def", b)
	f.set_meta("spawn_team", "beast")
	f.set_meta("is_beast", true)
	f.set_meta("boss", false)
	f.set_meta("is_boss", false)
	f.defeated.connect(_on_enemy_defeated)
	f.died.connect(_on_enemy_died)
	enemies.append(f)
	return f


func _spawn_herbs() -> void:
	var placed := 0
	var tries := 0
	while placed < int(def["herbs"]) and tries < 2800:
		tries += 1
		var x := _rng.randf_range(-TerrainGen.HALF * 0.86, TerrainGen.HALF * 0.86)
		var z := _rng.randf_range(-TerrainGen.HALF * 0.86, TerrainGen.HALF * 0.86)
		if not terrain.is_scatter_ok(x, z, 0.86):
			continue
		placed += 1
		var herb := _make_herb()
		add_child(herb)
		herb.position = Vector3(x, ground_y(x, z), z)
		var entry := {"node": herb, "r": 2.4}
		entry["prompt"] = func(): return "F 采集灵草" if herb.visible else ""
		entry["act"] = func(): _collect_herb(herb)
		interactables.append(entry)


## 野外机缘奇遇遗迹（每界 32 处，2400m 广袤世界共 224 处野外奇遇！）
func _spawn_opportunities() -> void:
	var target_n := int(def.get("opps", 32))
	var placed := 0
	var tries := 0
	var sp2: Vector2 = def["spawn"]
	while placed < target_n and tries < 2800:
		tries += 1
		var x := _rng.randf_range(-TerrainGen.HALF * 0.84, TerrainGen.HALF * 0.84)
		var z := _rng.randf_range(-TerrainGen.HALF * 0.84, TerrainGen.HALF * 0.84)
		if Vector2(x, z).distance_to(sp2) < 28.0:
			continue
		if not terrain.is_scatter_ok(x, z, 0.86):
			continue
		placed += 1
		var site := EncounterGen.pick_site(_rng)
		var marker := _make_opportunity_marker(site)
		add_child(marker)
		marker.position = Vector3(x, ground_y(x, z), z)
		opportunity_nodes.append(marker)
		var opp_rec := {"node": marker, "used": false}
		opportunities.append(opp_rec)
		var m_ref := marker
		var s_copy := site
		interactables.append({
			"node": marker, "r": 3.8,
			"prompt": func(): return str(s_copy["prompt"]) if m_ref.visible else "",
			"act": func():
				EncounterGen.build_site_dialog(s_copy, region_id, hud, func():
					if is_instance_valid(m_ref):
						m_ref.visible = false
						opp_rec["used"] = true
						GameState.advance_bounty("explore", 1)
						Fx.burst(m_ref.global_position + Vector3(0, 1.2, 0), Color(1.0, 0.88, 0.45), 1.6, 0.6)),
		})


func _make_opportunity_marker(site: Dictionary) -> Node3D:
	var n := Node3D.new()
	var base := ModelLib.spawn("rock_a")
	base.scale = Vector3.ONE * 0.65
	n.add_child(base)
	var col := Color(1.0, 0.84, 0.38) if str(site["id"]) != "whisper" else Color(0.84, 0.35, 1.0)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.24
	cyl.height = 5.5
	beam.mesh = cyl
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(col.r, col.g, col.b, 0.34)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.emission_enabled = true
	bm.emission = col
	bm.emission_energy_multiplier = 1.6
	beam.material_override = bm
	beam.position.y = 2.8
	n.add_child(beam)
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	orb.mesh = sm
	orb.material_override = Fx.glow_mat(col)
	orb.position.y = 1.5
	n.add_child(orb)
	var tw := orb.create_tween().set_loops()
	tw.tween_property(orb, "position:y", 2.0, 1.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(orb, "position:y", 1.5, 1.4).set_trans(Tween.TRANS_SINE)
	return n


func _make_herb() -> Node3D:
	var n := Node3D.new()
	var g := ModelLib.spawn("grass_tuft")
	Toon.set_instance_param(g, "tint_color", Color(0.6, 1.3, 1.1))
	n.add_child(g)
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	orb.mesh = sm
	orb.material_override = Fx.glow_mat(Color(0.5, 1.0, 0.8))
	orb.position.y = 0.7
	n.add_child(orb)
	var tw := orb.create_tween().set_loops()
	tw.tween_property(orb, "position:y", 0.95, 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(orb, "position:y", 0.7, 1.2).set_trans(Tween.TRANS_SINE)
	var light := OmniLight3D.new()
	light.light_color = Color(0.5, 1.0, 0.8)
	light.light_energy = 0.8
	light.omni_range = 3.0
	light.position.y = 0.8
	n.add_child(light)
	return n


func _collect_herb(herb: Node3D) -> void:
	if not herb.visible:
		return
	herb.visible = false
	GameState.herbs += 1
	GameState.advance_bounty("gather", 1)
	GameState.say("采得灵草一株（灵草 %d）" % GameState.herbs, Color(0.6, 1.0, 0.7))
	Fx.burst(herb.global_position + Vector3(0, 0.8, 0), Color(0.5, 1.0, 0.8), 0.8)
	get_tree().create_timer(90.0).timeout.connect(func(): if is_instance_valid(herb): herb.visible = true)


# ============================================================
# 大地图 / 洞府界面 / 3D 导航信标 / 一键自动御剑巡航
# ============================================================
func _close_overlay() -> void:
	if _overlay_panel and is_instance_valid(_overlay_panel):
		_overlay_panel.queue_free()
	_overlay_panel = null
	PlayerBrain.input_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TouchControls.enabled else Input.MOUSE_MODE_CAPTURED


func open_world_map() -> void:
	if hud.is_modal_open():
		hud.close_modal()
	if _overlay_panel and is_instance_valid(_overlay_panel):
		var was_map := _overlay_panel is WorldMapPanel
		_close_overlay()
		if was_map:
			return
	var mp := WorldMapPanel.new()
	var host: Node = hud.get_child(0) if hud.get_child_count() > 0 else hud
	host.add_child(mp)
	mp.open_for(self)
	mp.closed.connect(_close_overlay)
	_overlay_panel = mp
	PlayerBrain.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_cave_panel() -> void:
	if hud.is_modal_open():
		hud.close_modal()
	if _overlay_panel and is_instance_valid(_overlay_panel):
		var was_cave := _overlay_panel is CavePanel
		_close_overlay()
		if was_cave:
			return
	var cp := CavePanel.new()
	var host: Node = hud.get_child(0) if hud.get_child_count() > 0 else hud
	host.add_child(cp)
	cp.open_for(self)
	cp.closed.connect(_close_overlay)
	_overlay_panel = cp
	PlayerBrain.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_waypoint(world_pos: Vector3, label := "目标点") -> void:
	waypoint_pos = world_pos
	waypoint_label = label
	waypoint_active = true
	if _waypoint_beam and is_instance_valid(_waypoint_beam):
		_waypoint_beam.queue_free()
	var n := Node3D.new()
	n.position = Vector3(world_pos.x, ground_y(world_pos.x, world_pos.z), world_pos.z)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 1.0
	cyl.height = 140.0
	mi.mesh = cyl
	mi.material_override = Fx.glow_mat(Color(1.0, 0.86, 0.36, 0.38))
	mi.position.y = 70.0
	n.add_child(mi)
	add_child(n)
	_waypoint_beam = n
	GameState.say("已设导航信标：【%s】（抬头可见金色指引光柱）" % label, Color(1.0, 0.88, 0.42))


func clear_waypoint() -> void:
	waypoint_active = false
	waypoint_label = ""
	if _waypoint_beam and is_instance_valid(_waypoint_beam):
		_waypoint_beam.queue_free()
	_waypoint_beam = null


func start_auto_flight_to(world_pos: Vector3, label := "目的地") -> void:
	set_waypoint(world_pos, label)
	if GameState.equipped_xinfa == "":
		GameState.say("尚未习得心法，无法自动御剑！已为你标出金色光柱指引，请徒步前往。", Color(1.0, 0.78, 0.42))
		return
	if player == null or sparring or in_trial or _ascending:
		return
	if player.state == Fighter.S.MEDITATE:
		player.stop_meditate()
	if not player.is_flying():
		if not player.start_flight():
			return
	player.set_auto_nav(world_pos, label)
	GameState.say("⚡ 自动御剑巡航启动 → 【%s】（按方向键可随时切回手动）" % label, Color(0.55, 0.96, 1.0))


# ============================================================
# 主循环与输入
# ============================================================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not hud.is_modal_open() and _overlay_panel == null and not TouchControls.enabled:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_meditate() -> void:
	if player == null:
		return
	if player.state == Fighter.S.MEDITATE:
		player.stop_meditate()
		GameState.say("收功起身，停止运转心法。", Color(0.85, 0.9, 0.95))
		return
	if GameState.equipped_xinfa == "":
		GameState.say("你尚未习得任何心法！请向奇人拜师、货郎淘宝或探索野外奇遇获取心法。", Color(1.0, 0.78, 0.42))
		return
	if player.state == Fighter.S.FREE:
		player.start_meditate()
		GameState.say("盘坐运功：正在运转 %s（+%.1f修为/秒）" % [GameState.xinfa_label(), GameState.cultivation_rate()], Color(0.55, 0.96, 1.0))


func toggle_flight() -> void:
	if player == null or sparring or in_trial or _ascending or _in_secret_trial:
		return
	if player.is_flying():
		player.stop_flight()
		GameState.say("收剑落地，回归地面。", Color(0.84, 0.92, 0.98))
		return
	if GameState.equipped_xinfa == "":
		GameState.say("凡躯尚未习得心法，无法御剑飞行！请先拜师、淘货或寻奇遇习得心法。", Color(1.0, 0.72, 0.42))
		return
	if player._since_hit < 3.0:
		GameState.say("刚经历交战，暂无法起剑升空！", Color(1.0, 0.62, 0.48))
		return
	if player.state == Fighter.S.MEDITATE:
		player.stop_meditate()
	if player.state == Fighter.S.FREE:
		if player.start_flight():
			Fx.ring(player.global_position, Color(0.85, 0.42, 1.0) if GameState.demonic else Color(0.55, 0.95, 1.0), 4.5, 0.55)
			GameState.say("御剑腾空！WASD 翱翔 · Space 上升 · Ctrl 下降 · Shift 疾飞 · V 收剑", Color(0.58, 0.96, 1.0))


func open_cultivation_panel() -> void:
	_open_cultivation_panel()


func ascend_now() -> void:
	_ascend()


func _process(delta: float) -> void:
	for cr in _cosmic_rings:
		var rn: Node3D = cr["node"]
		if is_instance_valid(rn):
			rn.rotate_y(float(cr["spd"]) * delta)
	if _portal_ring and is_instance_valid(_portal_ring):
		_portal_ring.rotate_y(0.75 * delta)
	_tick_ambient_motes(delta)
	if player == null:
		return
	if touch:
		touch.set_flight_mode(player.is_flying())
	if _overlay_panel and is_instance_valid(_overlay_panel):
		hud.set_prompt("")
		if touch:
			touch.set_interact_prompt("")
		if TouchControls.action_just_pressed("world_map") or TouchControls.action_just_pressed("cave") or TouchControls.action_just_pressed("menu"):
			_close_overlay()
		return
	if hud.is_modal_open():
		hud.set_prompt("")
		if touch:
			touch.set_interact_prompt("")
		if TouchControls.action_just_pressed("panel") or TouchControls.action_just_pressed("menu"):
			hud.close_modal()
		return
	# 抵达自设导航信标时自动清除光柱
	if waypoint_active and not player.auto_nav_active:
		if Vector2(player.global_position.x - waypoint_pos.x, player.global_position.z - waypoint_pos.z).length() < 12.0:
			GameState.say("已抵达信标【%s】！" % waypoint_label, Color(0.58, 0.96, 0.72))
			clear_waypoint()
	# 法台打坐加成 + 魔界魔修主场加成 + 时辰灵气潮汐加成
	var near_altar := altar_pos != Vector3.INF and player.global_position.distance_to(altar_pos) < 5.5
	var qi_m := float(def["qi_mult"]) * (1.5 if near_altar and player.state == Fighter.S.MEDITATE else 1.0)
	if GameState.demonic:
		qi_m *= float(def.get("demon_qi_bonus", 1.0))
	if lighting:
		qi_m *= lighting.cultivation_bonus()
	GameState.region_qi_mult = qi_m
	if player.state != Fighter.S.MEDITATE and GameState.meditating:
		GameState.meditating = false
	# 界域内御剑飞行边界保护（防止飞出 1200m 地形边缘）
	if player.is_flying():
		var lim := TerrainGen.HALF - 18.0
		player.global_position.x = clampf(player.global_position.x, -lim, lim)
		player.global_position.z = clampf(player.global_position.z, -lim, lim)
		player.global_position.y = clampf(player.global_position.y, ground_y(player.global_position.x, player.global_position.z) + 0.6, 175.0)
	# 熔岩海 / 星界虚空跌落保护
	if def.has("hazard_sea") and not player.is_flying():
		var sea_y := float(def.get("water_level", TerrainGen.WATER_LEVEL))
		if player.global_position.y < sea_y + 0.3:
			player.global_position = _spawn_point()
			player.velocity = Vector3.ZERO
			GameState.say(str(def["hazard_sea"]), Color(1.0, 0.55, 0.35))
	_update_interaction()
	if TouchControls.action_just_pressed("world_map"):
		open_world_map()
	elif TouchControls.action_just_pressed("cave"):
		open_cave_panel()
	elif TouchControls.action_just_pressed("panel"):
		_open_cultivation_panel()
	elif TouchControls.action_just_pressed("meditate"):
		toggle_meditate()
	elif TouchControls.action_just_pressed("fly"):
		toggle_flight()
	elif TouchControls.action_just_pressed("menu"):
		hud.show_pause_menu(func(): Router.go(TITLE))
	elif TouchControls.action_just_pressed("potion"):
		_use_potion()
	elif TouchControls.action_just_pressed("ascend"):
		_ascend()
	_safe_zone_rules(delta)
	_tick_tribulation(delta)
	_tick_world_life(delta)


## 动态世界生态：NPC 鲜活修仙闲聊气泡 + 动态战歌切换 + 高业力野外正道执法追杀
const NPC_CHATTERS := [
	"听闻外环古秘境灵气异动，似有破界令出世！",
	"按 M 展舆图，御剑千里亦不过瞬息之事。",
	"近日山林妖兽频现，斩妖取丹可祭炼本命法宝！",
	"修行之道切忌急躁，开辟洞府布下聚灵阵方为长久。",
	"听闻渡劫天雷威势惊人，备几颗渡劫护心丹方妥。",
	"魔修虽修炼神速，但业力缠身必引正道执法追剿。",
]

func open_bounty_board() -> void:
	WorldContent.open_bounty_board(self)


func _tick_world_life(delta: float) -> void:
	# 1. 动态战歌切换（战斗 / 切磋 / 秘境 / 渡劫 自动切换紧张战歌）
	var now_combat := sparring or in_trial or _in_secret_trial or (player._since_hit < 7.0)
	if now_combat != _bgm_combat:
		_bgm_combat = now_combat
		var am := get_node_or_null("/root/AudioMgr")
		if am and am.has_method("set_region_bgm"):
			am.set_region_bgm(region_id, _bgm_combat)
	# 2. 巡游漫步生灵行走与闲聊生态
	WorldContent.tick_roamers(self, delta)
	# 3. 2400m 地标子区域初探解锁检测
	_poi_check_t -= delta
	if _poi_check_t <= 0.0:
		_poi_check_t = 0.5
		WorldContent.tick_poi_discovery(self)
	# 4. 野外动态江湖遭遇事件（正魔截杀 / 异宝天降 / 游方秘商）
	_event_t -= delta
	if _event_t <= 0.0:
		_event_t = _rng.randf_range(55.0, 85.0)
		WorldContent.trigger_dynamic_event(self)
	# 5. 附近友善 NPC 偶尔飘出修仙闲聊气泡并微微转向玩家
	_npc_chat_t -= delta
	if _npc_chat_t <= 0.0:
		_npc_chat_t = _rng.randf_range(9.0, 16.0)
		for rec in npcs:
			var f: Fighter = rec.get("node")
			if f and is_instance_valid(f) and f.team == "neutral" and f.is_alive():
				var d := f.global_position.distance_to(player.global_position)
				if d < 24.0 and d > 2.5:
					f.face_dir(player.global_position - f.global_position)
					var line: String = NPC_CHATTERS[_rng.randi() % NPC_CHATTERS.size()]
					Fx.damage_number(f.global_position + Vector3(0, 2.7, 0), line, Color(0.95, 0.92, 0.76), false)
					break
	# 6. 野外高业力通缉事件（魔修/劫杀业力 ≥ 80 时，正道执法小队追袭）
	if not def["safe"] and GameState.karma >= 80 and not _in_secret_trial and not in_trial and not sparring:
		_bounty_t -= delta
		if _bounty_t <= 0.0:
			_bounty_t = 95.0
			hud.banner("天道缉拿令！", "正道执法队循魔气杀至")
			GameState.say("因你业力高达 %d，正道执法队现身围剿！击败可获重赏灵石！" % GameState.karma, Color(1.0, 0.45, 0.35))
			for i in 2:
				var ang := float(i) * PI + 0.6
				var ep := Vector2(player.global_position.x + cos(ang) * 14.0, player.global_position.z + sin(ang) * 14.0)
				var g := _spawn_enemy({"name": "正道执法使", "pos": ep, "realm": maxi(GameState.realm_idx, 1), "stage": GameState.stage}, "zheng")
				g.set_meta("no_respawn", true)
				g.target = player


func _update_interaction() -> void:
	if player.state != Fighter.S.FREE and player.state != Fighter.S.MEDITATE:
		hud.set_prompt("")
		if touch:
			touch.set_interact_prompt("")
		return
	var best = null
	var best_d := INF
	var best_prompt := ""
	for it in interactables:
		var pos: Vector3
		if it.has("node"):
			if not is_instance_valid(it["node"]):
				continue
			pos = it["node"].global_position
		else:
			pos = it["pos"]
		var d := player.global_position.distance_to(pos)
		if d < it["r"] and d < best_d:
			var pr: String = it["prompt"].call()
			if pr != "":
				best = it
				best_d = d
				best_prompt = pr
	# 魂离状态的敌人：摄魂 / 超度
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f == null or f == player or f.state != Fighter.S.SOUL_OUT:
			continue
		var d := player.global_position.distance_to(f.global_position)
		if d < 3.8 and d < best_d:
			best_d = d
			var tgt := f
			if GameState.demonic:
				best_prompt = "F 摄魂 —— 吞噬%s的魂魄（%.1f秒）" % [f.display_name, f.soul_timer]
				best = {"act": func(): _devour(tgt)}
			else:
				best_prompt = "F 超度 —— 送%s的亡魂往生（%.1f秒）" % [f.display_name, f.soul_timer]
				best = {"act": func(): _purify(tgt)}
	hud.set_prompt("" if TouchControls.enabled else best_prompt)
	if touch:
		touch.set_interact_prompt(best_prompt)
	if best != null and TouchControls.action_just_pressed("interact"):
		if player.state == Fighter.S.MEDITATE:
			player.stop_meditate()
		best["act"].call()


func _use_potion() -> void:
	if GameState.use_pill("huiyuan"):
		player.hp = minf(player.max_hp, player.hp + player.max_hp * 0.4)
		player.qi = minf(player.max_qi, player.qi + player.max_qi * 0.4)
		Fx.burst(player.global_position + Vector3(0, 1, 0), Color(0.5, 1.0, 0.6), 1.2, 0.4)
		GameState.say("服下回元丹，气血真元恢复", Color(0.6, 1.0, 0.7))
	else:
		GameState.say("没有回元丹了（可在坊市购买或随身炼丹）", Color(1, 0.7, 0.5))


# ============================================================
# 正魔规则（策划案 6.5 / 6.6）
# ============================================================
func _safe_zone_rules(delta: float) -> void:
	if not def["safe"] or not GameState.demonic or _guards_spawned:
		return
	_detect_t += delta
	if _detect_t < 8.0:
		return
	_detect_t = 0.0
	var wl := GameState.wanted_level()
	if wl <= 0:
		return
	if not GameState.concealed and wl >= 2:
		_spawn_guards("城中执法弟子察觉到你身上的滔天魔气！")
	elif GameState.concealed and randf() < 0.08 * wl:
		GameState.concealed = false
		_spawn_guards("执法弟子以神识识破了你的敛息术！")


func _spawn_guards(msg: String) -> void:
	_guards_spawned = true
	GameState.say(msg, Color(1, 0.35, 0.3))
	hud.banner("魔修现身！", "执法弟子前来围剿")
	for i in 2:
		var off := Vector2(randf_range(-6, 6), randf_range(-6, 6))
		var p := Vector2(player.global_position.x, player.global_position.z) + Vector2(8, 0).rotated(i * PI) + off
		var e := {"name": "执法弟子", "pos": p, "realm": maxi(GameState.realm_idx, 1), "stage": 1}
		var g := _spawn_enemy(e, "zheng")
		g.set_meta("no_respawn", true)
		g.target = player


# ============================================================
# 切磋与自由沙盒劫杀（任意命名 NPC 皆可论道切磋或强行劫杀！）
# ============================================================
func _spar_dialog() -> void:
	if sparring or spar_partner == null:
		return
	hud.show_dialog(spar_partner.display_name, "师弟，近来修行可有长进？\n要不要来一场【论道切磋】？双方属性拉平到同一境界，点到为止，只比身法与剑意。\n\n提示：右键在对方出招瞬间格挡可触发【弹反】；Shift 闪避有无敌帧。",
		[["论道切磋", start_spar], ["改日再说"]])


func start_spar() -> void:
	challenge_npc_spar(spar_partner)


func challenge_npc_spar(npc: Fighter) -> void:
	if npc == null or not is_instance_valid(npc) or sparring or in_trial:
		return
	if player.is_flying():
		player.stop_flight()
	sparring = true
	_active_spar_npc = npc
	_active_spar_orig_realm = npc.realm_idx
	_active_spar_orig_stage = npc.stage
	var base := RealmData.stats_for(GameState.realm_idx, GameState.stage)
	for f in [player, npc]:
		f.setup_stats(base)
		f.spar = true
	npc.realm_idx = GameState.realm_idx
	npc.stage = GameState.stage
	npc.team = "rival"
	npc.soul_out_on_defeat = false
	if npc.weapon_name == "":
		npc.weapon_name = "demon_blade" if npc.skill_set == "demon" else "flying_sword"
		npc.attach_weapon_to_hand()
	npc.refresh_tag()
	if not npc.defeated.is_connected(_on_spar_defeated):
		npc.defeated.connect(_on_spar_defeated)
	if npc.brain is AIBrain:
		var ai := npc.brain as AIBrain
		ai.passive = false
		ai.aggression = 0.65
		ai.dodge_chance = 0.30
		ai.block_chance = 0.28
		ai.skill_chance = 0.34
	npc.target = player
	player.target = npc
	hud.banner("论道切磋 · %s" % npc.display_name, "公平模式 · 点到为止")


func attack_npc(npc: Fighter) -> void:
	if npc == null or not is_instance_valid(npc) or sparring or in_trial:
		return
	if player.is_flying():
		player.stop_flight()
	GameState.add_karma(65)
	GameState.add_destiny("肆意劫道")
	GameState.add_affinity(npc.display_name, -100)
	npc.team = "rival"
	npc.spar = false
	npc.soul_out_on_defeat = true
	if npc.weapon_name == "":
		npc.weapon_name = "demon_blade" if npc.skill_set == "demon" else "flying_sword"
		npc.attach_weapon_to_hand()
	npc.set_meta("robbed_npc", true)
	npc.refresh_tag()
	if not npc.defeated.is_connected(_on_robbed_npc_defeated):
		npc.defeated.connect(_on_robbed_npc_defeated)
	if npc.brain is AIBrain:
		var ai := npc.brain as AIBrain
		ai.passive = false
		ai.aggression = 0.78
		ai.dodge_chance = 0.32
		ai.block_chance = 0.30
		ai.skill_chance = 0.40
		ai.aggro_radius = 50.0
	npc.target = player
	player.target = npc
	hud.banner("暗中劫杀！", "%s 暴怒迎战（业力 +65）" % npc.display_name)
	if def["safe"] and not _guards_spawned:
		_spawn_guards("光天化日竟敢在安全区行凶劫道！执法弟子前来缉拿！")


func _on_robbed_npc_defeated(f: Fighter, killer: Fighter) -> void:
	if killer != player or not bool(f.get_meta("robbed_npc", false)):
		return
	f.set_meta("robbed_npc", false)
	var loot_ls := 90 + f.realm_idx * 65
	GameState.lingshi += loot_ls
	var drop := EncounterGen.grant_random_loot(region_id, "any", 1)
	GameState.say("劫杀【%s】得手！掠夺灵石 +%d · %s（可趁魂离摄魂/超度！）" % [f.display_name, loot_ls, drop], Color(1.0, 0.52, 0.45))


func _on_spar_defeated(f: Fighter, _killer: Fighter) -> void:
	if sparring and f == _active_spar_npc:
		_end_spar(true)


func _end_spar(player_won: bool) -> void:
	if not sparring:
		return
	sparring = false
	var partner := _active_spar_npc if is_instance_valid(_active_spar_npc) else spar_partner
	_active_spar_npc = null
	if partner and is_instance_valid(partner):
		partner.team = "neutral"
		partner.spar = false
		partner.target = null
		partner.realm_idx = _active_spar_orig_realm
		partner.stage = _active_spar_orig_stage
		if partner.brain is AIBrain:
			(partner.brain as AIBrain).passive = true
		partner.setup_stats(RealmData.stats_for(partner.realm_idx, partner.stage))
		partner.refresh_tag()
	player.spar = false
	player.target = null
	player.setup_stats(GameState.player_stats())
	if player_won:
		if _sect_trial_active:
			_sect_trial_active = false
			var res := GameState.promote_sect_rank()
			hud.banner("宗门大比胜出！", "晋升 · %s" % GameState.sect_rank_name())
			hud.show_dialog("传功长老", str(res["msg"]) + "\n\n望你勤修苦练，早日登临仙途绝巅！", [["拜谢长老"]])
			return
		GameState.lundao_points += spar_reward
		if partner and is_instance_valid(partner):
			GameState.add_affinity(partner.display_name, 12)
		if GameState.equipped_xinfa != "":
			GameState.add_xiuwei(GameState.required() * 0.15, "论道获胜")
		hud.banner("论道获胜", "论道积分 +%d · 好感 +12" % spar_reward)
		if partner and is_instance_valid(partner):
			hud.show_dialog(partner.display_name, "好手段！道友的身法与道意令人佩服。", [["承让"]])
	else:
		_sect_trial_active = false
		if GameState.equipped_xinfa != "":
			GameState.add_xiuwei(GameState.required() * 0.05, "虽败犹荣")
		hud.banner("论道落败", "胜败乃兵家常事")


# ============================================================
# 上古秘境三波试炼（妖兽 → 秘境护法 → 秘境守将 Boss，爆妖丹与破界令！）
# ============================================================
func _secret_realm_dialog() -> void:
	if _in_secret_trial or sparring or in_trial:
		return
	var txt := "古阵嗡鸣，似有远古妖兽与秘境守将镇守其中！\n\n【三波连战试炼】\n· 第一波：两只秘境妖兽（spirit_beast）\n· 第二波：两位秘境护法\n· 第三波：秘境镇殿守将（Boss 巨铠战将）\n\n通关奖励：妖丹 ×3、大量灵石、高品阶心法/功法/宝器，并必得对应界域破界令牌！"
	hud.show_dialog("上古秘境试炼阵", txt, [["⚔ 开启秘境三波试炼", _start_secret_realm], ["暂且退去"]])


func _start_secret_realm() -> void:
	if _in_secret_trial or sparring or in_trial:
		return
	if player.is_flying():
		player.stop_flight()
	_in_secret_trial = true
	_secret_wave = 0
	_secret_enemies.clear()
	Fx.ring(secret_realm_pos, Color(0.84, 0.45, 1.0), 10.0, 1.0)
	_spawn_secret_wave()


func _spawn_secret_wave() -> void:
	_secret_wave += 1
	_secret_enemies.clear()
	var base_r := maxi(GameState.realm_idx, int(def.get("enemies", [{"realm": 0}])[0].get("realm", 0)) if not (def.get("enemies", []) as Array).is_empty() else 0)
	var center := secret_realm_pos if secret_realm_pos.length_squared() > 1.0 else player.global_position
	hud.set_event_bar("◆ 上古秘境试炼 · 第 %d / 3 波" % _secret_wave, float(_secret_wave - 1) / 3.0, false)
	hud.banner("秘境试炼 · 第 %d 波" % _secret_wave, ["妖兽奔袭", "护法围攻", "镇殿守将降临"][_secret_wave - 1])
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("skill_demon")
	if _secret_wave == 1:
		for i in 2:
			var ang := float(i) * PI + 0.4
			var p2 := Vector2(center.x + cos(ang) * 11.0, center.z + sin(ang) * 11.0)
			var b := _spawn_beast({"name": "秘境玄狼", "pos": p2, "realm": base_r, "stage": 1, "tint": Color(0.82, 0.56, 1.0)})
			b.set_meta("no_respawn", true)
			b.set_meta("secret_trial", true)
			b.target = player
			_secret_enemies.append(b)
	elif _secret_wave == 2:
		for i in 2:
			var ang := float(i) * PI + 1.0
			var p2 := Vector2(center.x + cos(ang) * 12.0, center.z + sin(ang) * 12.0)
			var g := _spawn_enemy({"name": "秘境妖修护法" if region_id == "yaojie" else "秘境禁卫", "pos": p2, "realm": base_r, "stage": 2}, "demon")
			g.set_meta("no_respawn", true)
			g.set_meta("secret_trial", true)
			g.target = player
			_secret_enemies.append(g)
	else:
		var p2 := Vector2(center.x, center.z - 12.0)
		var boss := _spawn_enemy({"name": "秘境镇殿守将", "pos": p2, "realm": base_r, "stage": 3, "boss": true}, "demon")
		boss.set_meta("no_respawn", true)
		boss.set_meta("secret_trial", true)
		boss.target = player
		_secret_enemies.append(boss)


func _check_secret_wave_clear() -> void:
	if not _in_secret_trial:
		return
	var alive := 0
	for e in _secret_enemies:
		if is_instance_valid(e) and e.is_alive():
			alive += 1
	if alive > 0:
		return
	if _secret_wave < 3:
		hud.set_event_bar("◆ 上古秘境试炼 · 第 %d 波已破！" % _secret_wave, float(_secret_wave) / 3.0, false)
		get_tree().create_timer(1.6).timeout.connect(func():
			if _in_secret_trial and is_inside_tree():
				_spawn_secret_wave()
		)
	else:
		_in_secret_trial = false
		_secret_enemies.clear()
		hud.set_event_bar("")
		GameState.secret_clears += 1
		GameState.beast_cores += 3
		GameState.advance_bounty("clear_boss", 1)
		var ls := 140 + GameState.realm_idx * 90
		GameState.lingshi += ls
		var loot := EncounterGen.grant_random_loot(region_id, "any", 1)
		var pass_pool := ["luoxia_pass", "yaojie_pass", "mingjie_pass", "mojie_pass", "xianjie_pass", "shenjie_key"]
		for pid in pass_pool:
			if not GameState.has_pass(pid):
				GameState.grant_pass(pid)
				break
		var am := get_node_or_null("/root/AudioMgr")
		if am and am.has_method("play_sfx"):
			am.play_sfx("breakthrough")
		Fx.ring(player.global_position, Color(1.0, 0.88, 0.42), 11.0, 1.2)
		hud.banner("秘境通关！", "妖丹 +3 · 灵石 +%d" % ls)
		GameState.say("【上古秘境大捷】妖丹 +3 · 灵石 +%d · %s" % [ls, loot], Color(1.0, 0.88, 0.42))


# ============================================================
# 法台：打坐、大境界突破（九霄实景天雷渡劫 + 心魔试炼）
# ============================================================
func _altar_dialog() -> void:
	var gs := GameState
	if gs.stage < 3:
		hud.show_dialog("法台", "此处灵脉汇聚，于法台上运转心法打坐速度额外 ×1.5。\n当前境界：%s。达到圆满后可在此引动【九霄实景天雷渡劫】或【心魔试炼】突破大境界。" % gs.display_realm(),
			[["运功打坐", func(): toggle_meditate()], ["离开"]])
		return
	var chk := gs.can_major_breakthrough()
	if not chk["ok"]:
		hud.show_dialog("法台", "欲破%s之境，尚有所缺：\n%s\n\n可先在法台运转心法打坐积累修为。" % [RealmData.realm_name(gs.realm_idx, gs.demonic), chk["reason"]],
			[["运功打坐", func(): toggle_meditate()], ["离开"]])
		return
	var bolts := mini(9, 3 + gs.realm_idx + (1 if gs.demonic else 0))
	var dj := int(gs.pills.get("dujie", 0))
	var desc := "你登临法台，天穹乌云骤聚！即将晋升【%s】！\n\n可任选渡劫方式：\n1. 【九霄天雷实景渡劫（推荐）】：真实扛过 %d 道九霄天雷！红圈预警时按 Shift 闪避可完美躲雷，按右键/K 格挡可运功抗雷减伤 58%%；随时可服【渡劫护心丹】（当前 ×%d，减伤 55%%）！\n2. 【心魔镜像试炼】：与自身镜像实战死斗斩却心魔。" % [
		RealmData.realm_name(gs.realm_idx + 1, gs.demonic), bolts, dj]
	hud.show_dialog("登台渡劫 · 突破大境界", desc, [
		["⚡ 九霄天雷渡劫（%d道）" % bolts, _start_lightning_tribulation],
		["⚔ 心魔镜像试炼", _start_trial],
		["再做准备"],
	])


func use_dujie_pill() -> void:
	if int(GameState.pills.get("dujie", 0)) <= 0:
		GameState.say("没有渡劫护心丹（可在洞府 B 炼制）", Color(1.0, 0.65, 0.45))
		return
	GameState.pills["dujie"] = int(GameState.pills["dujie"]) - 1
	player.tribulation_shield_t = 18.0
	player.hp = minf(player.max_hp, player.hp + player.max_hp * 0.45)
	Fx.ring(player.global_position, Color(1.0, 0.88, 0.42), 4.2, 0.6)
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("alchemy")
	GameState.say("服下【渡劫护心丹】！气血瞬回 45%%，18 秒内天雷伤害降低 55%%！", Color(1.0, 0.90, 0.42))
	GameState.changed.emit()


func _start_lightning_tribulation() -> void:
	if in_trial or sparring or _in_secret_trial:
		return
	if player.is_flying():
		player.stop_flight()
	in_trial = true
	_trib_pure = true
	_trib_total = mini(9, 3 + GameState.realm_idx + (1 if GameState.demonic else 0))
	_trib_done = 0
	_trib_t = 1.6
	if weather:
		weather.set_weather("storm")
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("tribulation_thunder")
	hud.set_event_bar("⚡ 九霄天雷渡劫 · 第 0 / %d 道天雷（Shift 闪雷 / 右键抗雷）" % _trib_total, 0.0, true)
	hud.banner("九霄天劫降临！", "扛过 %d 道天雷即可飞升破境" % _trib_total)


func _start_trial() -> void:
	in_trial = true
	_trib_pure = false
	_trib_t = 3.2
	player.spar = true
	var f := Fighter.new()
	f.display_name = "心魔"
	f.team = "rival"
	f.model_name = player.model_name
	f.weapon_name = player.weapon_name
	f.skill_set = player.skill_set
	f.realm_idx = GameState.realm_idx
	f.stage = GameState.stage
	f.tint = Color(0.32, 0.2, 0.42)
	f.soul_out_on_defeat = false
	var p := player.global_position + player.forward() * 6.0
	f.position = Vector3(p.x, ground_y(p.x, p.z) + 0.5, p.z)
	var s := GameState.player_stats()
	s["hp"] *= 0.9
	s["atk"] *= 0.85
	f.setup_stats(s)
	add_child(f)
	f.brain = AIBrain.new({"aggression": 0.75, "dodge_chance": 0.32, "block_chance": 0.28, "skill_chance": 0.35, "aggro_radius": 40.0})
	f.target = player
	f.defeated.connect(func(_a, _b): _end_trial(true))
	trial_enemy = f
	player.target = f
	Fx.ring(f.global_position, Color(0.6, 0.2, 0.9), 6.0, 1.0)
	hud.banner("心境试炼 · 天雷渡劫", "斩却心魔")


func _tick_tribulation(delta: float) -> void:
	if not in_trial or player == null or not is_instance_valid(player):
		return
	_trib_t -= delta
	if _trib_t > 0.0:
		return
	if _trib_pure:
		if _trib_done >= _trib_total:
			return
		_trib_t = 2.5 if GameState.demonic else 2.85
		var bolt_idx := _trib_done + 1
		var strike_pos := player.global_position
		var col := Color(0.95, 0.32, 0.60) if GameState.demonic else Color(0.75, 0.90, 1.0)
		Fx.warning_circle(strike_pos, 3.3, 1.15, col)
		hud.set_event_bar("⚡ 九霄天雷渡劫 · 第 %d / %d 道蓄势！" % [bolt_idx, _trib_total], float(_trib_done) / float(_trib_total), true)
		var hit_cb := func():
			if not in_trial or not _trib_pure or player == null or not is_instance_valid(player):
				return
			var am := get_node_or_null("/root/AudioMgr")
			if am and am.has_method("play_sfx"):
				am.play_sfx("tribulation_thunder", 0.08)
			Fx.lightning_bolt(strike_pos, col, 0.48 + 0.04 * bolt_idx)
			var res := "dodged"
			if player.global_position.distance_to(strike_pos) < 3.4:
				var raw_dmg := player.max_hp * (0.28 if GameState.demonic else 0.22) * (1.0 + 0.08 * bolt_idx)
				res = player.take_tribulation_hit(raw_dmg)
			else:
				Fx.damage_number(player.global_position + Vector3(0, 2.3, 0), "身法避雷！", Color(0.55, 0.96, 1.0), true)
			if res == "failed" or res == "dead":
				_end_trial(false)
				return
			_trib_done += 1
			hud.set_event_bar("⚡ 九霄天雷渡劫 · 已扛过 %d / %d 道天雷！" % [_trib_done, _trib_total], float(_trib_done) / float(_trib_total), true)
			if _trib_done >= _trib_total:
				GameState.tribulations_cleared += 1
				_end_trial(true)
		get_tree().create_timer(1.15).timeout.connect(hit_cb)
		return
	# 心魔试炼模式下的伴生雷劫
	_trib_t = 3.6 if GameState.demonic else 5.2
	var strike_pos2 := player.global_position
	var col2 := Color(0.95, 0.35, 0.55) if GameState.demonic else Color(0.75, 0.9, 1.0)
	Fx.warning_circle(strike_pos2, 2.8, 1.05, col2)
	var hit_cb2 := func():
		if not in_trial or player == null or not is_instance_valid(player):
			return
		var am := get_node_or_null("/root/AudioMgr")
		if am and am.has_method("play_sfx"):
			am.play_sfx("skill_thunder", 0.08)
		Fx.lightning_bolt(strike_pos2, col2, 0.42)
		if player.global_position.distance_to(strike_pos2) < 2.7 and player.invuln <= 0.0:
			var pct := 0.14 if GameState.demonic else 0.09
			player.hp = maxf(player.max_hp * 0.12, player.hp - player.max_hp * pct)
			Fx.damage_number(player.global_position + Vector3(0, 2.2, 0), "天雷！", col2, true)
	get_tree().create_timer(1.05).timeout.connect(hit_cb2)


func _end_trial(won: bool) -> void:
	if not in_trial:
		return
	in_trial = false
	_trib_pure = false
	hud.set_event_bar("")
	player.spar = false
	player.target = null
	if won:
		GameState.complete_major_breakthrough()
		var am := get_node_or_null("/root/AudioMgr")
		if am and am.has_method("play_sfx"):
			am.play_sfx("breakthrough")
		Fx.ring(player.global_position, Color(1.0, 0.85, 0.4), 10.0, 1.2)
		Fx.burst(player.global_position + Vector3(0, 1.2, 0), Color(1.0, 0.9, 0.5), 3.0, 0.8)
		hud.banner("渡劫成功 · 境界突破", GameState.display_realm())
	else:
		GameState.fail_major_breakthrough()
		if is_instance_valid(trial_enemy):
			trial_enemy.die()
		if player.state in [Fighter.S.SOUL_OUT, Fighter.S.DEAD]:
			player.revive(altar_pos + Vector3(0, 0.5, 3.0) if altar_pos != Vector3.INF else _spawn_point())
		player.setup_stats(GameState.player_stats())
		hud.banner("渡劫失败", "天威难测，修为受损")


# ============================================================
# 坊市 / 长老 / 六界特色 NPC
# ============================================================
func _shop_dialog() -> void:
	var gs := GameState
	if gs.demonic and gs.wanted_level() >= 2 and not gs.concealed:
		hud.show_dialog("坊市掌柜", "魔……魔头！小店不做你的生意！快走快走！\n\n（恶名在外的魔修无法在正道坊市交易。可尝试【敛息】伪装，或御剑前往魔界【九幽黑市】。）", [["离开"]])
		return
	var mult := 2 if gs.demonic and gs.wanted_level() >= 1 else 1
	var mark := "\n（掌柜狐疑地打量着你……价格翻倍）" if mult > 1 else ""
	var opts := []
	for k in GameState.SHOP:
		var it: Dictionary = GameState.SHOP[k]
		var price: int = it["price"] * mult
		var key: String = k
		opts.append(["%s %d灵石" % [it["name"], price], func():
			GameState.buy(key)
			_shop_dialog()])
	if not gs.owned_xinfas.has("tuna_canpian"):
		var tp := 30 * mult
		opts.append(["【凡品】吐纳残篇心法 %d灵石" % tp, func():
			if gs.lingshi >= tp:
				gs.lingshi -= tp
				gs.learn_xinfa("tuna_canpian", true)
			else:
				gs.say("灵石不足", Color(1, 0.5, 0.4))
			_shop_dialog()])
	if not gs.owned_treasures.has("qinggang_sword"):
		var sp := 65 * mult
		opts.append(["【黄阶】青钢法剑宝器 %d灵石" % sp, func():
			if gs.lingshi >= sp:
				gs.lingshi -= sp
				gs.obtain_treasure("qinggang_sword", true)
			else:
				gs.say("灵石不足", Color(1, 0.5, 0.4))
			_shop_dialog()])
	if not gs.has_pass("luoxia_pass"):
		var lp := 50 * mult
		opts.append(["破界令·落霞通行令 %d灵石" % lp, func():
			if gs.lingshi >= lp:
				gs.lingshi -= lp
				gs.grant_pass("luoxia_pass")
			else:
				gs.say("灵石不足", Color(1, 0.5, 0.4))
			_shop_dialog()])
	opts.append(["离开"])
	hud.show_dialog("坊市交易", "客官要点什么？\n丹药、入门吐纳心法、法剑与落霞通行令皆有售卖！\n聚气丹：立得修为　回元丹：恢复气血真元　固魂丹：治愈魂伤\n\n你的灵石：%d%s" % [gs.lingshi, mark], opts)


func _blackmarket_dialog() -> void:
	var gs := GameState
	var opts := []
	for k in GameState.SHOP:
		var it: Dictionary = GameState.SHOP[k]
		var key: String = k
		opts.append(["%s %d灵石" % [it["name"], it["price"]], func():
			GameState.buy_black_market(key, false)
			_blackmarket_dialog()])
	opts.append(["聚气丹（3魂晶）", func():
		GameState.buy_black_market("juqi", true)
		_blackmarket_dialog()])
	opts.append(["回元丹（2魂晶）", func():
		GameState.buy_black_market("huiyuan", true)
		_blackmarket_dialog()])
	if not gs.has_pass("xianjie_pass"):
		opts.append(["黑市走私·飞升接引玉符（420灵石，提前破开仙界结界！）", func():
			if gs.lingshi >= 420:
				gs.lingshi -= 420
				gs.grant_pass("xianjie_pass")
			else:
				gs.say("灵石不足 420", Color(1, 0.5, 0.4))
			_blackmarket_dialog()])
	opts.append(["神秘黑市盲盒（60灵石·可淘高阶心法/功法/宝器）", func():
		var res := EncounterGen.gamble_mystery_box(region_id, 60, 1)
		hud.show_dialog("九幽黑市 · 淘宝", res["msg"], [["再来一次", _blackmarket_dialog], ["收手离开"]])])
	opts.append(["魂晶换灵石（1魂晶→25灵石）", func():
		if gs.soul_crystals > 0:
			gs.soul_crystals -= 1
			gs.lingshi += 25
			gs.say("黑市成交：灵石 +25", Color(0.85, 0.55, 1.0))
		else:
			gs.say("魂晶不足", Color(1, 0.5, 0.5))
		_blackmarket_dialog()])
	opts.append(["离开"])
	hud.show_dialog("九幽黑市", "桀桀……不管是正道伪君子还是通缉魔头，九幽黑市一视同仁，从不加价！\n更有来路不明的古修遗匣与走私破界玉符供你淘宝，魔修在九幽魔域修炼还能额外享受魔气滋养（×1.3）。\n\n灵石：%d　魂晶：%d" % [gs.lingshi, gs.soul_crystals], opts)


func _ferryman_dialog() -> void:
	var gs := GameState
	var opts := []
	opts.append(["渡魂治伤（15灵石）", func():
		if not gs.is_soul_injured():
			gs.say("你魂魄完好，无需疗伤。", Color(0.7, 0.9, 1.0))
		elif gs.lingshi >= 15:
			gs.lingshi -= 15
			gs.cure_soul_injury()
			gs.say("忘川引魂，魂伤已愈。", Color(0.65, 0.95, 1.0))
		else:
			gs.say("灵石不足", Color(1, 0.5, 0.4))
		_ferryman_dialog()])
	opts.append(["忘川洗业（30灵石，业力 -120）", func():
		if gs.karma <= 0:
			gs.say("你身无业障。", Color(0.7, 0.9, 1.0))
		elif gs.lingshi >= 30:
			gs.lingshi -= 30
			gs.wash_karma(120)
		else:
			gs.say("灵石不足", Color(1, 0.5, 0.4))
		_ferryman_dialog()])
	if not gs.has_pass("mojie_pass"):
		opts.append(["暗购【九幽魔令】（200灵石，可破魔界血煞界壁）", func():
			if gs.lingshi >= 200:
				gs.lingshi -= 200
				gs.grant_pass("mojie_pass")
			else:
				gs.say("灵石不足 200", Color(1, 0.5, 0.4))
			_ferryman_dialog()])
	opts.append(["离开"])
	hud.show_dialog("忘川摆渡人", "冥界乃六界魂魄归宿。在此摄魂或超度，收益均额外 ×1.5。\n若身负魂伤或业力过重，老夫可渡你一程。\n\n当前业力：%d　灵石：%d" % [gs.karma, gs.lingshi], opts)


func _herb_merchant_dialog() -> void:
	var gs := GameState
	var opts := []
	opts.append(["购买灵草 ×1（25灵石）", func():
		if gs.lingshi >= 25:
			gs.lingshi -= 25
			gs.herbs += 1
			gs.say("购得灵草 ×1（共 %d）" % gs.herbs, Color(0.6, 1.0, 0.7))
		else:
			gs.say("灵石不足", Color(1, 0.5, 0.4))
		_herb_merchant_dialog()])
	opts.append(["出售灵草 ×1（+18灵石）", func():
		if gs.herbs > 0:
			gs.herbs -= 1
			gs.lingshi += 18
			gs.say("售出灵草，获得灵石 18", Color(1.0, 0.9, 0.5))
		else:
			gs.say("灵草不足", Color(1, 0.5, 0.4))
		_herb_merchant_dialog()])
	opts.append(["回元丹 20灵石", func():
		GameState.buy_black_market("huiyuan", false)
		_herb_merchant_dialog()])
	opts.append(["离开"])
	hud.show_dialog("青丘百草商", "万妖青丘灵气丰沛，满山皆是奇珍灵草！突破缺药的话，尽管来找我。\n\n灵石：%d　灵草：%d" % [gs.lingshi, gs.herbs], opts)


func _elder_dialog(elder_npc: Fighter = null) -> void:
	var gs := GameState
	var opts := []
	if not gs.flags.get("lingen_tested", false):
		opts.append(["测灵根并拜入外门（获黄阶心法）", func():
			gs.flags["lingen_tested"] = true
			gs.learn_xinfa("qingyun_yinqi", true)
			gs.learn_gongfa("qingyun_sandie", true)
			gs.pills["huiyuan"] = gs.pills.get("huiyuan", 0) + 2
			gs.lingshi += 60
			if gs.sect_rank == 0:
				gs.sect_rank = 1
			hud.show_dialog("青云测灵 · 拜入宗门", "测灵石大放异彩——你身具【%s】！\n长老赐下外门身份、【黄阶·青云引气诀】、【黄阶·青云三叠剑】、回元丹×2 与灵石 60。\n按 Z 运转心法、按 V 自由御剑、按 M 开大地图、按 B 开辟专属洞府！" % gs.lingen_name(), [["拜谢长老"]])])
	if elder_npc != null and is_instance_valid(elder_npc) and gs.sect_rank < GameState.SECT_RANKS.size() - 1 and not gs.is_mortal():
		var next_rank: String = GameState.SECT_RANKS[gs.sect_rank + 1]
		opts.append(["🏆 宗门职位晋升大比（晋升【%s】）" % next_rank, func():
			_sect_trial_active = true
			challenge_npc_spar(elder_npc)])
	opts.append(["请教六界破界法则与修炼之道", func(): hud.show_dialog("传功长老", "太初神陨，六界各设天道结界，绝非随意可入：\n· 习得心法方可御剑升空（V 界内自由御剑 / T 登临云海），并踏入【落霞大峡谷】；\n· 【万妖青丘】需筑基期或【青丘妖界符】；【幽冥渡口】需筑基/入魔/魂伤或【幽冥引魂牌】；\n· 【九幽魔域】需金丹/魔修或【九幽魔令】；【上清仙宫】需元婴期或【飞升接引玉符】；\n· 【太初神墟】唯有化神期携【太初神匙】或大乘期大能方可强破星渊！\n\n破界令牌可从黑市密商、上古秘境试炼、野外遗迹、挚友结缘或斩杀首领处获得。", [["弟子谨记"]])])
	if elder_npc != null and is_instance_valid(elder_npc):
		opts.append(["⚔ 向长老请教切磋", func():
			_sect_trial_active = false
			challenge_npc_spar(elder_npc)])
	opts.append(["告退"])
	var greet := "你如今是%s（%s），修为进境%s。" % [gs.display_realm(), gs.sect_rank_name(), "已至瓶颈" if gs.is_bottleneck() else "尚可"]
	if gs.is_mortal():
		greet = "嗯？一介凡人竟能徒步登临青云山巅！可愿在此测一测灵根，或继续云游六界另寻机缘？"
	elif gs.demonic:
		greet = "……你身上的魔气，瞒不过老夫。回头是岸，尚未为晚。"
	hud.show_dialog("传功长老", greet, opts)


# ============================================================
# 修炼 / 心法 / 功法 / 宝器 / 洞府 / 随身炼丹 综合面板
# ============================================================
func _open_cultivation_panel() -> void:
	var gs := GameState
	var actions := {}
	actions["meditate"] = {"label": "运功修炼 (Z)",
		"label_fn": func(): return "停止运功" if player.state == Fighter.S.MEDITATE else ("运功修炼 (Z)" if gs.equipped_xinfa != "" else "需先获取心法"),
		"cb": func():
			hud.close_modal()
			toggle_meditate(),
		"enabled": func(): return gs.equipped_xinfa != "" and (player.state == Fighter.S.FREE or player.state == Fighter.S.MEDITATE)}
	actions["minor"] = {"label": "突破小境界", "cb": func():
			var r := gs.try_minor_breakthrough()
			if r["ok"]:
				var am := get_node_or_null("/root/AudioMgr")
				if am and am.has_method("play_sfx"):
					am.play_sfx("breakthrough")
				Fx.ring(player.global_position, Color(1.0, 0.85, 0.4), 6.0, 0.9),
		"enabled": func(): return gs.is_bottleneck() and gs.stage < 3}
	actions["cave"] = {"label": "仙山洞府 (B)", "cb": func():
			hud.close_modal()
			open_cave_panel()}
	actions["swap_xinfa"] = {"label": "切换心法", "cb": _choose_xinfa_dialog,
		"label_fn": func(): return "装配心法 (%d)" % gs.owned_xinfas.size(),
		"enabled": func(): return gs.owned_xinfas.size() > 0}
	actions["swap_gongfa"] = {"label": "切换功法", "cb": _choose_gongfa_dialog,
		"label_fn": func(): return "装配功法 (%d)" % gs.owned_gongfas.size(),
		"enabled": func(): return gs.owned_gongfas.size() > 0}
	actions["swap_treasure"] = {"label": "佩戴宝器", "cb": _choose_treasure_dialog,
		"label_fn": func(): return "佩戴宝器 (%d)" % gs.owned_treasures.size(),
		"enabled": func(): return gs.owned_treasures.size() > 0}
	actions["alchemy"] = {"label": "随身炼丹", "cb": _alchemy_dialog}
	actions["juqi"] = {"label": "服用聚气丹", "cb": func(): gs.use_pill("juqi"),
		"enabled": func(): return gs.pills.get("juqi", 0) > 0 and not gs.is_bottleneck() and gs.equipped_xinfa != ""}
	actions["guhun"] = {"label": "服用固魂丹", "cb": func(): gs.use_pill("guhun"),
		"enabled": func(): return gs.pills.get("guhun", 0) > 0 and gs.is_soul_injured()}
	if gs.demonic:
		actions["conceal"] = {"label": "敛息", "label_fn": func(): return "解除敛息" if gs.concealed else "敛息（伪装正道）",
			"cb": func():
				gs.concealed = not gs.concealed
				gs.say("你收敛魔气，伪装成正道修士。" if gs.concealed else "你不再掩饰身上的魔气。", Color(0.8, 0.6, 1.0))}
		actions["leave"] = {"label": "散去魔功", "cb": func():
			hud.show_dialog("回头是岸", "散去魔功将跌落一个大境界，清空全部魂晶与业力。\n确定要回头吗？", [["散功", func(): gs.leave_demonic()], ["再想想"]])}
	else:
		actions["demon"] = {"label": "踏入魔道", "cb": func():
			hud.show_dialog("魔功残卷", "血色魔纹在你识海翻涌……\n\n【所得】运功修炼速度 ×1.5；击败敌人后可【摄魂】吞噬魂魄化为修为与魂晶；解锁噬魂流魔功；九幽黑市开放，并可直接踏入冥界/魔界。\n【代价】业力累积会遭正道通缉围剿；正道坊市拒售；心魔滋生；渡劫天雷更烈。\n\n一念成仙，一念成魔。",
				[["踏入魔道", func(): gs.enter_demonic()], ["坚守本心"]]),
			"enabled": func(): return gs.can_enter_demonic()["ok"],
			"label_fn": func(): return "踏入魔道" if gs.can_enter_demonic()["ok"] else "入魔（需筑基或魔功）"}
	hud.show_cultivation_panel(actions)


func _alchemy_dialog() -> void:
	var gs := GameState
	var opts := [
		["炼制【回元丹】（灵草×2）", func():
			var r := gs.craft_pill("huiyuan")
			hud.show_dialog("随身丹炉", r["msg"], [["继续炼丹", _alchemy_dialog], ["返回", _open_cultivation_panel]])],
		["炼制【聚气丹】（灵草×3）", func():
			var r := gs.craft_pill("juqi")
			hud.show_dialog("随身丹炉", r["msg"], [["继续炼丹", _alchemy_dialog], ["返回", _open_cultivation_panel]])],
		["炼制【固魂丹】（灵草×3 + 15灵石）", func():
			var r := gs.craft_pill("guhun")
			hud.show_dialog("随身丹炉", r["msg"], [["继续炼丹", _alchemy_dialog], ["返回", _open_cultivation_panel]])],
		["炼制【渡劫护心丹】（灵草×4 + 妖丹×1/60灵石）", func():
			var r := gs.craft_pill("dujie")
			hud.show_dialog("随身丹炉", r["msg"], [["继续炼丹", _alchemy_dialog], ["返回", _open_cultivation_panel]])],
		["血焰炼丹【噬魂血丹】（魂晶×2 → 立得35%修为，业力+15）", func():
			var r := gs.craft_pill("blood_pill")
			hud.show_dialog("血焰丹炉", r["msg"], [["继续炼丹", _alchemy_dialog], ["返回", _open_cultivation_panel]])],
		["返回", _open_cultivation_panel],
	]
	var txt := "随时随地祭出随身灵火炼丹！（洞府丹炉 %d 阶，双倍成丹暴击 +%d%%）\n\n当前材料：灵草 ×%d   妖丹 ×%d   灵石 %d   魂晶 ×%d\n当前存丹：回元丹 ×%d   聚气丹 ×%d   固魂丹 ×%d   渡劫护心丹 ×%d" % [
		gs.cave_furnace_lv, gs.cave_furnace_lv * 12,
		gs.herbs, gs.beast_cores, gs.lingshi, gs.soul_crystals,
		gs.pills.get("huiyuan", 0), gs.pills.get("juqi", 0), gs.pills.get("guhun", 0), gs.pills.get("dujie", 0)]
	hud.show_dialog("随 身 丹 炉 · 自由炼丹", txt, opts)


func _choose_xinfa_dialog() -> void:
	var gs := GameState
	var opts := []
	var lines := ["【已藏心法一览】运转心法后按 Z 盘坐修炼（品阶越高，吐纳效率与属性加成越强）："]
	for id in gs.owned_xinfas:
		if not CodexData.XINFAS.has(id):
			continue
		var xf: Dictionary = CodexData.XINFAS[id]
		var eq := " ★运转中" if id == gs.equipped_xinfa else ""
		lines.append("· %s（效率 ×%.2f，血+%d 蓝+%d 攻+%d）%s — %s" % [
			CodexData.format_item(xf), float(xf["rate"]), int(xf["hp_bonus"]), int(xf["qi_bonus"]), int(xf["atk_bonus"]), eq, str(xf["desc"])])
		var k: String = id
		opts.append(["运转 %s" % CodexData.format_item(xf), func():
			gs.equip_xinfa(k)
			_open_cultivation_panel()])
	opts.append(["返回", _open_cultivation_panel])
	hud.show_dialog("心 法 藏 经 阁", "\n".join(lines), opts)


func _choose_gongfa_dialog() -> void:
	var gs := GameState
	var opts := []
	var lines := ["【已悟攻伐功法一览】不同功法对应不同招式流派（剑修/雷法/魔道）与攻伐伤害倍率："]
	for id in gs.owned_gongfas:
		if not CodexData.GONGFAS.has(id):
			continue
		var gf: Dictionary = CodexData.GONGFAS[id]
		var eq := " ★出战中" if id == gs.equipped_gongfa else ""
		var set_cn := "剑道" if gf["set"] == "sword" else ("雷法" if gf["set"] == "thunder" else "魔道")
		lines.append("· %s（%s，攻击 ×%.2f）%s — %s" % [
			CodexData.format_item(gf), set_cn, float(gf["atk_mult"]), eq, str(gf["desc"])])
		var k: String = id
		opts.append(["装配 %s" % CodexData.format_item(gf), func():
			gs.equip_gongfa(k)
			_open_cultivation_panel()])
	opts.append(["返回", _open_cultivation_panel])
	hud.show_dialog("功 法 武 技 录", "\n".join(lines), opts)


func _choose_treasure_dialog() -> void:
	var gs := GameState
	var opts := []
	var lines := ["【已获宝器法宝一览】佩戴与祭炼将直接改变兵器流光与身后本命法宝灵环（可在洞府用妖丹强化至 +5）："]
	for id in gs.owned_treasures:
		if not CodexData.TREASURES.has(id):
			continue
		var tr: Dictionary = CodexData.TREASURES[id]
		var lv := int(gs.treasure_refine.get(id, 0))
		var eq := " ★佩戴中" if id == gs.equipped_treasure else ""
		var tag := (" +%d" % lv) if lv > 0 else ""
		lines.append("· %s%s（攻+%d 防+%d 血+%d 修炼×%.2f）%s — %s" % [
			CodexData.format_item(tr), tag, int(tr["atk"]), int(tr["def"]), int(tr["hp"]), float(tr["cult"]), eq, str(tr["desc"])])
		var k: String = id
		opts.append(["佩戴 %s%s" % [CodexData.format_item(tr), tag], func():
			gs.equip_treasure(k)
			_open_cultivation_panel()])
	opts.append(["返回", _open_cultivation_panel])
	hud.show_dialog("宝 器 乾 坤 袋", "\n".join(lines), opts)


func _on_realm_changed() -> void:
	if player == null:
		return
	var ratio := player.hp / player.max_hp
	player.realm_idx = GameState.realm_idx
	player.stage = GameState.stage
	if not player.spar:
		player.setup_stats(GameState.player_stats())
		player.hp = player.max_hp * maxf(ratio, 0.5)
	if player.has_method("apply_treasure_visuals"):
		player.apply_treasure_visuals()


func _on_path_changed() -> void:
	# 正魔 / 流派转换：替换外观与功法
	var pos := player.global_position
	var yaw := player._yaw
	player.queue_free()
	player = null
	await get_tree().process_frame
	_spawn_player(pos, yaw)
	Fx.ring(pos, Color(0.7, 0.2, 0.9) if GameState.demonic else Color(0.6, 0.9, 1.0), 8.0, 1.0)
	for n in get_tree().get_nodes_in_group("fighters"):
		(n as Fighter).refresh_tag()


# ============================================================
# 战斗结果
# ============================================================
func _on_enemy_defeated(f: Fighter, killer: Fighter) -> void:
	if killer != player:
		return
	var gs := GameState
	gs.kills += 1
	var stones := 8 + 10 * f.realm_idx + 3 * f.stage
	var is_boss := bool(f.get_meta("boss", false))
	var is_beast := bool(f.get_meta("is_beast", false))
	if is_beast:
		gs.beasts_slain += 1
		var cores := 1 + int(f.realm_idx >= 3)
		gs.beast_cores += cores
		gs.herbs += 1
		gs.advance_bounty("kill_beast", 1)
		gs.say("斩杀妖兽【%s】！获妖丹 ×%d · 灵草 ×1" % [f.display_name, cores], Color(1.0, 0.80, 0.36))
	else:
		gs.advance_bounty("kill_enemy", 1)
	if is_boss:
		stones *= 4
		gs.herbs += 2
		gs.beast_cores += 2
		gs.advance_bounty("clear_boss", 1)
		gs.say("%s身上掉落灵草 ×2、妖丹 ×2" % f.display_name, Color(0.6, 1.0, 0.7))
		var drop := EncounterGen.grant_random_loot(region_id, "any", 1)
		gs.say("【首领掉落】%s" % drop, Color(1.0, 0.84, 0.4))
		# 首领必掉下一阶破界令牌！
		var pass_drop := ""
		match region_id:
			"luoxia":
				pass_drop = "yaojie_pass" if not gs.has_pass("yaojie_pass") else "mingjie_pass"
			"yaojie", "mingjie":
				pass_drop = "mojie_pass" if not gs.has_pass("mojie_pass") else "xianjie_pass"
			"mojie":
				pass_drop = "xianjie_pass" if not gs.has_pass("xianjie_pass") else "shenjie_key"
			"xianjie":
				pass_drop = "shenjie_key"
		if pass_drop != "":
			gs.grant_pass(pass_drop)
	elif randf() < 0.28:
		var drop2 := EncounterGen.grant_random_loot(region_id, "any", 0)
		gs.say("【战利奇遇】%s" % drop2, Color(0.72, 0.95, 1.0))
	gs.lingshi += stones
	if gs.equipped_xinfa != "":
		gs.add_xiuwei(RealmData.required_xiuwei(f.realm_idx, f.stage) * 0.05, "击败%s" % f.display_name)
	gs.say("获得灵石 %d" % stones, Color(1, 0.9, 0.5))
	if f.team == "demon" and not gs.demonic:
		gs.gongde += 2
	if f.team == "zheng" and gs.demonic:
		gs.add_karma(40)
	if bool(f.get_meta("secret_trial", false)):
		_check_secret_wave_clear()


func _soul_quality(f: Fighter) -> int:
	var q := 0 if f.realm_idx == 0 else 1
	if f.get_meta("boss", false):
		q = 2
	if f.team == "zheng":
		q += 1
	return clampi(q, 0, 3)


func _devour(t: Fighter) -> void:
	var smult := float(def.get("soul_mult", 1.0))
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("soul_devour")
	player.start_channel(t, 1.6, func(tgt: Fighter):
		var res := GameState.devour_soul(tgt.realm_idx, _soul_quality(tgt), false, smult)
		Fx.burst(player.global_position + Vector3(0, 1.2, 0), Color(0.75, 0.3, 1.0), 1.6, 0.5)
		if res["xiuwei"] > 0.0:
			GameState.say("吞噬魂魄：修为 +%d，魂晶 +%d，业力 +%d" % [int(res["xiuwei"]), res["crystals"], res["karma"]], Color(0.85, 0.5, 1.0))
		else:
			GameState.say("此魂魄过于孱弱，毫无裨益，徒增业力 +%d" % res["karma"], Color(1, 0.5, 0.5))
		tgt.die())


func _purify(t: Fighter) -> void:
	var smult := float(def.get("soul_mult", 1.0))
	player.start_channel(t, 1.0, func(tgt: Fighter):
		GameState.purify_soul(tgt.realm_idx, smult)
		Fx.burst(tgt.global_position + Vector3(0, 1.2, 0), Color(1.0, 0.9, 0.55), 1.4, 0.6)
		tgt.die())


func _on_enemy_died(f: Fighter) -> void:
	if bool(f.get_meta("secret_trial", false)):
		_check_secret_wave_clear()
	if f.get_meta("no_respawn", false):
		return
	var e: Dictionary = f.get_meta("spawn_def")
	var team: String = f.get_meta("spawn_team")
	get_tree().create_timer(60.0).timeout.connect(func():
		if is_inside_tree():
			if team == "beast":
				_spawn_beast(e)
			else:
				_spawn_enemy(e, team))


func _on_player_defeated(_f: Fighter, killer: Fighter) -> void:
	if _in_secret_trial:
		_in_secret_trial = false
		hud.set_event_bar("")
		for se in _secret_enemies:
			if is_instance_valid(se):
				se.queue_free()
		_secret_enemies.clear()
		hud.banner("秘境试炼落败", "被古阵传送回入口")
		_respawn_player()
		return
	if in_trial:
		_end_trial(false)
		return
	if sparring:
		_end_spar(false)
		return
	hud.banner("身受重伤", "魂魄离体……")
	if killer and is_instance_valid(killer) and killer.team == "demon":
		killer.start_channel(player, 2.0, func(_t):
			GameState.apply_soul_injury(600.0)
			_respawn_player())
	get_tree().create_timer(5.5).timeout.connect(func():
		if player and player.state in [Fighter.S.SOUL_OUT, Fighter.S.DEAD]:
			_respawn_player())


func _respawn_player() -> void:
	if player.state not in [Fighter.S.SOUL_OUT, Fighter.S.DEAD]:
		return
	Router.flash(Color(1, 1, 1), 0.8)
	player.revive(_spawn_point())
	player.target = null
	rig.snap_behind(player)
	GameState.lingshi = int(GameState.lingshi * 0.9)
	GameState.say("你在%s醒来，损失了一成灵石。" % def["name"], Color(1, 0.8, 0.6))


# ============================================================
# 御剑升空 ↔ 云海（策划案 7.3）
# ============================================================
func _mount_sword(f: Fighter) -> void:
	if f.weapon == null:
		return
	f.weapon.get_parent().remove_child(f.weapon)
	f.visual.add_child(f.weapon)
	f.weapon.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.8), Vector3(0, 0.05, -0.3))
	f.anim.pose = "fly"


func _ascend() -> void:
	if _ascending or sparring or in_trial:
		return
	if player.state != Fighter.S.FREE and player.state != Fighter.S.FLYING:
		return
	var gate := GameState.can_ascend_cloud_sea()
	if not bool(gate["ok"]):
		GameState.say(str(gate["reason"]), Color(1.0, 0.72, 0.42))
		return
	if player._since_hit < 4.0:
		GameState.say("战斗中无法御剑", Color(1, 0.6, 0.5))
		return
	_ascending = true
	player.state = Fighter.S.SCRIPTED
	player.target = null
	_mount_sword(player)
	Fx.ring(player.global_position, Color(0.6, 0.9, 1.0), 4.0, 0.6)
	var tw := create_tween()
	tw.tween_property(player, "global_position", player.global_position + Vector3(0, 6, 0), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(player, "global_position", player.global_position + Vector3(0, 70, 0) + player.forward() * 30.0, 1.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	get_tree().create_timer(1.3).timeout.connect(func(): Router.go(CLOUD_SEA, {"from": region_id}))


func _arrival() -> void:
	var land := _spawn_point()
	player.state = Fighter.S.SCRIPTED
	_mount_sword(player)
	player.global_position = land + Vector3(0, 60, 25)
	rig.snap_behind(player)
	var tw := create_tween()
	tw.tween_property(player, "global_position", land + Vector3(0, 1.5, 0), 2.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(player, "global_position", land, 0.3)
	tw.tween_callback(func():
		player.attach_weapon_to_hand()
		player.anim.pose = "idle"
		player.state = Fighter.S.FREE
		Fx.ring(land, Color(0.6, 0.9, 1.0), 5.0, 0.6)
		hud.banner(def["name"], "%s · %s" % [def["realm"], def["zone"]]))
