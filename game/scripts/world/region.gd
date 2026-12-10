extends Node3D
## 箱庭区域场景：地形/植被/建筑生成、玩家与 NPC、交互（切磋、坊市、法台突破、采集、摄魂/超度）、
## 正魔规则（安全区执法、敛息识破）、御剑升空进入云海。

const CLOUD_SEA := "res://scenes/cloud_sea.tscn"
const TITLE := "res://scenes/title.tscn"

var region_id := "qingyun"
var def: Dictionary
var terrain: TerrainGen
var player: Fighter
var rig: CameraRig
var hud: Hud
var touch: TouchControls
var sun: DirectionalLight3D
var interactables: Array = []
var altar_pos := Vector3.INF
var spar_partner: Fighter
var spar_reward := 10
var sparring := false
var trial_enemy: Fighter
var in_trial := false
var _trib_t := 0.0
var _ascending := false
var _detect_t := 0.0
var _guards_spawned := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	region_id = str(Router.payload.get("region", GameState.current_region))
	if Debug.region != "":
		region_id = Debug.region
	if not RegionDefs.REGIONS.has(region_id):
		region_id = "qingyun"
	GameState.current_region = region_id
	def = RegionDefs.get_def(region_id)
	GameState.region_qi_mult = def["qi_mult"]
	_rng.seed = def["seed"]
	terrain = TerrainGen.new(def)
	_build_environment()
	_build_terrain()
	_build_water()
	_build_props()
	_scatter()
	_build_peaks()
	rig = CameraRig.new()
	add_child(rig)
	_spawn_player(_spawn_point(), deg_to_rad(def["spawn_yaw"]))
	_spawn_npcs()
	for e in def["enemies"]:
		_spawn_enemy(e, "demon")
	for e in def["patrols"]:
		_spawn_enemy(e, "zheng")
	_spawn_herbs()
	hud = Hud.new()
	add_child(hud)
	hud.player = player
	hud.region_ref = self
	hud.region_name = def["name"]
	hud.zone_name = "%s · %s" % [def["realm"], def["zone"]]
	touch = TouchControls.new()
	touch.mode = "region"
	add_child(touch)
	GameState.path_changed.connect(_on_path_changed)
	GameState.realm_changed.connect(_on_realm_changed)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TouchControls.enabled else Input.MOUSE_MODE_CAPTURED
	PlayerBrain.input_enabled = true
	if Router.payload.get("arrive", false):
		_arrival()
	else:
		hud.banner(def["name"], "%s · %s" % [def["realm"], def["zone"]])
	if GameState.pending_offline > 1.0:
		var gained := int(GameState.pending_offline)
		GameState.pending_offline = 0.0
		hud.show_dialog("闭关归来", "你离开的这段时间里，体内真元自行运转周天。\n离线修炼获得修为 %d。" % gained, [["善"]])
	elif not GameState.flags.get("intro_done", false) and region_id == "qingyun":
		GameState.flags["intro_done"] = true
		hud.show_dialog("青云山门", "你被传功长老救回青云宗，测得%s。\n\n· 修为随时间自动增长（放置修炼），满后可在修炼面板（C）突破或切换剑修/雷法。\n· 大境界突破需前往山门北侧【法台】接受心魔试炼与天雷渡劫。\n· 林师兄可与你【论道切磋】——真实对战，靠闪避弹反取胜。\n· 按 T 御剑升空，进入六界云海自由飞渡人/妖/冥/魔/仙/神六界！" % GameState.lingen_name(), [["拜谢长老"]])
	Debug.on_region_ready(self)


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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = def["ambient"]
	env.ambient_light_energy = def["ambient_energy"]
	env.fog_enabled = true
	env.fog_light_color = def["fog_color"]
	env.fog_density = def["fog_density"]
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = def["sun_rot"]
	sun.light_color = def["sun_color"]
	sun.light_energy = def["sun_energy"]
	sun.shadow_enabled = true
	if OS.has_feature("web"):
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 65.0
		sun.shadow_bias = 0.08
	else:
		sun.directional_shadow_max_distance = 90.0
	add_child(sun)


func _build_terrain() -> void:
	var built := terrain.build()
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = built["mesh"]
	mi.material_override = Toon.make(Color.WHITE, {"vertex_color": true, "outline": false, "rim": 0.0})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	col.shape = (built["mesh"] as ArrayMesh).create_trimesh_shape()
	body.add_child(col)
	add_child(body)


func _build_water() -> void:
	var lake: Dictionary = def.get("lake", {})
	if lake.is_empty():
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * lake["r"] * 2.6
	pm.subdivide_width = 24
	pm.subdivide_depth = 24
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/water.gdshader")
	if def.has("water_shallow"):
		m.set_shader_parameter("shallow_color", def["water_shallow"])
	if def.has("water_deep"):
		m.set_shader_parameter("deep_color", def["water_deep"])
	if def.has("water_foam"):
		m.set_shader_parameter("foam_color", def["water_foam"])
	mi.material_override = m
	mi.position = Vector3(lake["pos"].x, TerrainGen.WATER_LEVEL, lake["pos"].y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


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
		var n := _place(p["model"], pos.x, pos.y, p.get("yaw", 0.0), p.get("scale", 1.0))
		if p.get("no_collide", false):
			pass
		elif p.get("collide", false):
			for mi in Toon._meshes(n):
				mi.create_trimesh_collision()
		else:
			for mi in Toon._meshes(n):
				mi.create_convex_collision()
		if p.get("tag", "") == "altar":
			altar_pos = n.global_position
			interactables.append({"pos": altar_pos, "r": 4.5, "prompt": func(): return "F 法台（打坐 / 突破）", "act": _altar_dialog})


func _rel_xform(n: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != root and n != null:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## MultiMesh 批量绘制（植被 / 岩石 / 远山），保持移动端性能
func _multimesh(model: String, xforms: Array, shadow := true) -> void:
	if xforms.is_empty():
		return
	var src := ModelLib.spawn(model)
	for mi in Toon._meshes(src):
		if mi.mesh == null:
			continue
		var rel := _rel_xform(mi, src)
		var mesh: Mesh = mi.mesh.duplicate()
		for j in mesh.get_surface_count():
			var mat := mi.get_surface_override_material(j)
			if mat == null:
				mat = mi.get_active_material(j)
			mesh.surface_set_material(j, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i] * rel)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	src.free()


func _scatter() -> void:
	var models: Array = def["tree_models"]
	var per_model := {}
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < def["tree_count"] and tries < def["tree_count"] * 12:
		tries += 1
		var x := _rng.randf_range(-TerrainGen.HALF, TerrainGen.HALF)
		var z := _rng.randf_range(-TerrainGen.HALF, TerrainGen.HALF)
		if not terrain.is_scatter_ok(x, z, 0.8):
			continue
		var p := Vector2(x, z)
		var close := false
		for q in placed:
			if q.distance_to(p) < 5.0:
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
		_add_cylinder_collider(Vector3(x, ground_y(x, z), z), 0.4 * s, 4.0)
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
			var key := "rock_a" if _rng.randf() < 0.6 else "rock_b"
			var s := _rng.randf_range(0.6, 1.4)
			rocks[key].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, ground_y(x, z) - 0.2, z)))
			var r := (0.7 if key == "rock_a" else 1.3) * s
			_add_cylinder_collider(Vector3(x, ground_y(x, z), z), r, 2.0 * s)
			break
	for k in rocks:
		_multimesh(k, rocks[k])
	# 草丛（网页版适当精简数量，保证手机浏览器流畅）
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
		var s := _rng.randf_range(0.7, 1.4)
		grass.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, ground_y(x, z) - 0.05, z)))
	_multimesh("grass_tuft", grass, false)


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
	var xf := []
	for i in def["peaks"]:
		var a := TAU * float(i) / float(def["peaks"]) + _rng.randf_range(-0.15, 0.15)
		var r := _rng.randf_range(192.0, 278.0)
		var s := _rng.randf_range(1.2, 2.6)
		var x := cos(a) * r
		var z := sin(a) * r
		xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(1.0, 1.6), s)), Vector3(x, ground_y(x, z) - 8.0, z)))
	_multimesh("karst_peak", xf)
	var clouds := []
	for i in 18:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(90.0, 290.0)
		clouds.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(2.5, 5.5)), Vector3(cos(a) * r, _rng.randf_range(65.0, 105.0), sin(a) * r)))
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
	if GameState.demonic:
		f.model_name = "demon_cultivator"
		f.weapon_name = "demon_blade"
		f.skill_set = "demon"
	else:
		f.skill_set = GameState.school
	f.rotation.y = yaw
	f.position = pos
	f.walk_speed = 7.4
	f.setup_stats(GameState.player_stats())
	add_child(f)
	f.brain = PlayerBrain.new(rig)
	f.defeated.connect(_on_player_defeated)
	player = f
	rig.follow = f
	rig.snap_behind(f)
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


func _spawn_npcs() -> void:
	for n in def["npcs"]:
		var pos: Vector2 = n["pos"]
		match n["kind"]:
			"spar":
				var f := _make_npc(n["name"], pos, n["yaw"], "neutral", "cultivator_sword", "flying_sword", "sword", n["realm"], n["stage"])
				f.tint = Color(0.9, 0.97, 1.0)
				f.brain = AIBrain.new({"passive": true, "aggression": 0.62, "dodge_chance": 0.32, "block_chance": 0.3, "skill_chance": 0.34})
				f.soul_out_on_defeat = false
				f.defeated.connect(_on_spar_defeated)
				spar_partner = f
				spar_reward = int(n.get("reward", 10))
				interactables.append({"node": f, "r": 3.4, "prompt": func(): return "" if sparring else "F 与%s交谈" % f.display_name, "act": _spar_dialog})
			"merchant":
				var f2 := _make_npc(n["name"], pos, n["yaw"], "neutral", "cultivator_sword", "", "sword", 0, 0)
				f2.brain = AIBrain.new({"passive": true})
				interactables.append({"node": f2, "r": 3.4, "prompt": func(): return "F 坊市·%s" % f2.display_name, "act": _shop_dialog})
			"elder":
				var f3 := _make_npc(n["name"], pos, n["yaw"], "neutral", "cultivator_sword", "flying_sword", "sword", n["realm"], n["stage"])
				f3.brain = AIBrain.new({"passive": true})
				interactables.append({"node": f3, "r": 3.4, "prompt": func(): return "F 拜见%s" % f3.display_name, "act": _elder_dialog})
			"ferryman":
				var f4 := _make_npc(n["name"], pos, n["yaw"], "neutral", "demon_cultivator", "", "sword", n["realm"], n["stage"])
				f4.tint = Color(0.65, 0.82, 1.0)
				f4.brain = AIBrain.new({"passive": true})
				interactables.append({"node": f4, "r": 3.8, "prompt": func(): return "F 忘川摆渡人（治伤 / 洗业）", "act": _ferryman_dialog})
			"blackmarket":
				var f5 := _make_npc(n["name"], pos, n["yaw"], "neutral", "demon_cultivator", "demon_blade", "demon", 2, 0)
				f5.brain = AIBrain.new({"passive": true})
				interactables.append({"node": f5, "r": 3.8, "prompt": func(): return "F 九幽黑市（魔修交易 / 魂晶兑换）", "act": _blackmarket_dialog})
			"herb_merchant":
				var f6 := _make_npc(n["name"], pos, n["yaw"], "neutral", "cultivator_sword", "", "sword", 1, 2)
				f6.tint = Color(0.82, 1.0, 0.85)
				f6.brain = AIBrain.new({"passive": true})
				interactables.append({"node": f6, "r": 3.8, "prompt": func(): return "F 青丘百草商（灵草 / 丹药）", "act": _herb_merchant_dialog})


func _spawn_enemy(e: Dictionary, team: String) -> Fighter:
	var pos: Vector2 = e["pos"]
	var demon := team == "demon"
	var f := _make_npc(e["name"], pos, _rng.randf_range(0, 360), team,
		"demon_cultivator" if demon else "cultivator_sword",
		"demon_blade" if demon else "flying_sword",
		"demon" if demon else "sword", e["realm"], e["stage"])
	var boss: bool = e.get("boss", false)
	var s := RealmData.stats_for(e["realm"], e["stage"])
	s["hp"] *= 2.2 if boss else 0.8
	s["atk"] *= 1.1 if boss else 0.85
	f.setup_stats(s)
	if boss:
		f.visual.scale = Vector3.ONE * 1.15
		f.max_poise = 160.0
		f.poise = 160.0
	f.brain = AIBrain.new({
		"aggression": 0.7 if boss else 0.55, "dodge_chance": 0.35 if boss else 0.2,
		"block_chance": 0.3 if boss else 0.18, "skill_chance": 0.35 if boss else 0.22,
		"aggro_radius": 15.0 if boss else 12.0,
	})
	f.set_meta("spawn_def", e)
	f.set_meta("spawn_team", team)
	f.set_meta("boss", boss)
	f.defeated.connect(_on_enemy_defeated)
	f.died.connect(_on_enemy_died)
	return f


func _spawn_herbs() -> void:
	var placed := 0
	var tries := 0
	while placed < def["herbs"] and tries < 400:
		tries += 1
		var x := _rng.randf_range(-TerrainGen.HALF * 0.75, TerrainGen.HALF * 0.75)
		var z := _rng.randf_range(-TerrainGen.HALF * 0.75, TerrainGen.HALF * 0.75)
		if not terrain.is_scatter_ok(x, z, 0.75):
			continue
		placed += 1
		var herb := _make_herb()
		add_child(herb)
		herb.position = Vector3(x, ground_y(x, z), z)
		var entry := {"node": herb, "r": 2.2}
		entry["prompt"] = func(): return "F 采集灵草" if herb.visible else ""
		entry["act"] = func(): _collect_herb(herb)
		interactables.append(entry)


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
	GameState.say("采得灵草一株（灵草 %d）" % GameState.herbs, Color(0.6, 1.0, 0.7))
	Fx.burst(herb.global_position + Vector3(0, 0.8, 0), Color(0.5, 1.0, 0.8), 0.8)
	get_tree().create_timer(90.0).timeout.connect(func(): if is_instance_valid(herb): herb.visible = true)


# ============================================================
# 主循环与输入
# ============================================================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not hud.is_modal_open() and not TouchControls.enabled:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if player == null:
		return
	if hud.is_modal_open():
		hud.set_prompt("")
		if touch:
			touch.set_interact_prompt("")
		if TouchControls.action_just_pressed("panel") or TouchControls.action_just_pressed("menu"):
			hud.close_modal()
		return
	# 法台打坐加成 + 魔界魔修主场加成
	var near_altar := altar_pos != Vector3.INF and player.global_position.distance_to(altar_pos) < 5.5
	var qi_m := float(def["qi_mult"]) * (1.5 if near_altar and player.state == Fighter.S.MEDITATE else 1.0)
	if GameState.demonic:
		qi_m *= float(def.get("demon_qi_bonus", 1.0))
	GameState.region_qi_mult = qi_m
	if player.state != Fighter.S.MEDITATE and GameState.meditating:
		GameState.meditating = false
	_update_interaction()
	if TouchControls.action_just_pressed("panel"):
		_open_cultivation_panel()
	elif TouchControls.action_just_pressed("menu"):
		hud.show_pause_menu(func(): Router.go(TITLE))
	elif TouchControls.action_just_pressed("potion"):
		_use_potion()
	elif TouchControls.action_just_pressed("ascend"):
		_ascend()
	_safe_zone_rules(delta)
	_tick_tribulation(delta)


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
		GameState.say("服下回元丹，气血真元恢复", Color(0.6, 1, 0.7))
	else:
		GameState.say("没有回元丹了（可在坊市购买）", Color(1, 0.7, 0.5))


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
# 切磋（策划案 5.3：论道切磋——公平模式，属性拉平，纯比技艺）
# ============================================================
func _spar_dialog() -> void:
	if sparring or spar_partner == null:
		return
	hud.show_dialog(spar_partner.display_name, "师弟，近来修行可有长进？\n要不要来一场【论道切磋】？双方属性拉平到同一境界，点到为止，只比身法与剑意。\n\n提示：右键在对方出招瞬间格挡可触发【弹反】；Shift 闪避有无敌帧。",
		[["论道切磋", start_spar], ["改日再说"]])


func start_spar() -> void:
	if spar_partner == null:
		return
	sparring = true
	var base := RealmData.stats_for(GameState.realm_idx, GameState.stage)
	for f in [player, spar_partner]:
		f.setup_stats(base)
		f.spar = true
	spar_partner.realm_idx = GameState.realm_idx
	spar_partner.stage = GameState.stage
	spar_partner.team = "rival"
	spar_partner.refresh_tag()
	(spar_partner.brain as AIBrain).passive = false
	spar_partner.target = player
	player.target = spar_partner
	hud.banner("论道切磋", "公平模式 · 点到为止")


func _on_spar_defeated(_f: Fighter, _killer: Fighter) -> void:
	if sparring:
		_end_spar(true)


func _end_spar(player_won: bool) -> void:
	if not sparring:
		return
	sparring = false
	spar_partner.team = "neutral"
	spar_partner.spar = false
	spar_partner.target = null
	(spar_partner.brain as AIBrain).passive = true
	spar_partner.setup_stats(RealmData.stats_for(spar_partner.realm_idx, spar_partner.stage))
	spar_partner.refresh_tag()
	player.spar = false
	player.target = null
	player.setup_stats(GameState.player_stats())
	if player_won:
		GameState.lundao_points += spar_reward
		GameState.add_xiuwei(GameState.required() * 0.15, "论道获胜")
		hud.banner("论道获胜", "论道积分 +%d" % spar_reward)
		hud.show_dialog(spar_partner.display_name, "好手段！道友的进境令人佩服。", [["承让"]])
	else:
		GameState.add_xiuwei(GameState.required() * 0.05, "虽败犹荣")
		hud.banner("论道落败", "胜败乃兵家常事")


# ============================================================
# 法台：打坐、大境界突破（心魔试炼 + 九天雷劫）
# ============================================================
func _altar_dialog() -> void:
	var gs := GameState
	if gs.stage < 3:
		hud.show_dialog("法台", "此处灵脉汇聚，于法台上打坐修炼速度额外 ×1.5。\n当前境界：%s。达到圆满后可在此接受心境试炼与天雷渡劫，突破大境界。" % gs.display_realm(),
			[["打坐", func(): player.start_meditate()], ["离开"]])
		return
	var chk := gs.can_major_breakthrough()
	if not chk["ok"]:
		hud.show_dialog("法台", "欲破%s之境，尚有所缺：\n%s\n\n可先在法台打坐积累修为。" % [RealmData.realm_name(gs.realm_idx, gs.demonic), chk["reason"]],
			[["打坐", func(): player.start_meditate()], ["离开"]])
		return
	var trib_tip := "\n\n【天道雷劫】魔修引雷加倍，闪避无敌帧可规避落雷！" if gs.demonic else "\n\n【天道雷劫】试炼中偶有天雷降下，注意红圈预警并及时闪避。"
	hud.show_dialog("心境试炼 · 渡劫", "你盘坐于法台之上，引动天地灵气冲击瓶颈……\n心魔将以你的模样现身，用你所会的一切功法与你搏杀。\n击败它即可晋升%s；落败则修为跌落两成。%s" % [RealmData.realm_name(gs.realm_idx + 1, gs.demonic), trib_tip],
		[["开始试炼", _start_trial], ["再做准备"]])


func _start_trial() -> void:
	in_trial = true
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
	# 策划案 2.1：天道视魔修为窃贼，雷劫更频更烈
	_trib_t = 3.6 if GameState.demonic else 5.2
	var strike_pos := player.global_position
	var col := Color(0.95, 0.35, 0.55) if GameState.demonic else Color(0.75, 0.9, 1.0)
	Fx.ring(strike_pos, col, 3.2, 1.05)
	var hit_cb := func():
		if not in_trial or player == null or not is_instance_valid(player):
			return
		Fx.lightning_bolt(strike_pos, col, 0.42)
		if player.global_position.distance_to(strike_pos) < 2.6 and player.invuln <= 0.0:
			var pct := 0.14 if GameState.demonic else 0.09
			player.hp = maxf(player.max_hp * 0.12, player.hp - player.max_hp * pct)
			Fx.damage_number(player.global_position + Vector3(0, 2.2, 0), "天雷！", col, true)
	get_tree().create_timer(1.05).timeout.connect(hit_cb)


func _end_trial(won: bool) -> void:
	if not in_trial:
		return
	in_trial = false
	player.spar = false
	player.target = null
	if won:
		GameState.complete_major_breakthrough()
		Fx.ring(player.global_position, Color(1.0, 0.85, 0.4), 10.0, 1.2)
		Fx.burst(player.global_position + Vector3(0, 1.2, 0), Color(1.0, 0.9, 0.5), 3.0, 0.8)
		hud.banner("渡劫成功 · 境界突破", GameState.display_realm())
	else:
		GameState.fail_major_breakthrough()
		if is_instance_valid(trial_enemy):
			trial_enemy.die()
		player.setup_stats(GameState.player_stats())
		hud.banner("试炼失败", "心魔未除")


# ============================================================
# 坊市 / 长老 / 六界特色 NPC
# ============================================================
func _shop_dialog() -> void:
	var gs := GameState
	if gs.demonic and gs.wanted_level() >= 2 and not gs.concealed:
		hud.show_dialog("坊市掌柜", "魔……魔头！小店不做你的生意！快走快走！\n\n（恶名在外的魔修无法在正道坊市交易。可尝试【敛息】伪装，或御剑前往魔界【九幽黑市】。）", [["离开"]])
		return
	var mark := ""
	if gs.demonic and gs.wanted_level() >= 1:
		mark = "\n（掌柜狐疑地打量着你……价格翻倍）"
	var opts := []
	for k in GameState.SHOP:
		var it: Dictionary = GameState.SHOP[k]
		var price: int = it["price"] * (2 if gs.demonic and gs.wanted_level() >= 1 else 1)
		var key: String = k
		opts.append(["%s %d灵石" % [it["name"], price], func():
			GameState.buy(key)
			_shop_dialog()])
	opts.append(["离开"])
	hud.show_dialog("坊市交易", "客官要点什么？\n聚气丹：立得修为　回元丹：恢复气血真元　固魂丹：治愈魂伤\n\n你的灵石：%d%s" % [gs.lingshi, mark], opts)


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
	opts.append(["魂晶换灵石（1魂晶→25灵石）", func():
		if gs.soul_crystals > 0:
			gs.soul_crystals -= 1
			gs.lingshi += 25
			gs.say("黑市成交：灵石 +25", Color(0.85, 0.55, 1.0))
		else:
			gs.say("魂晶不足", Color(1, 0.5, 0.5))
		_blackmarket_dialog()])
	opts.append(["离开"])
	hud.show_dialog("九幽黑市", "桀桀……不管是正道伪君子还是通缉魔头，九幽黑市一视同仁，从不加价！\n魔修在九幽魔域修炼还能额外享受魔气滋养（×1.3）。\n\n灵石：%d　魂晶：%d" % [gs.lingshi, gs.soul_crystals], opts)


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


func _elder_dialog() -> void:
	var gs := GameState
	var opts := []
	if not gs.flags.get("gift", false):
		opts.append(["领取入门资粮", func():
			gs.flags["gift"] = true
			gs.pills["huiyuan"] = gs.pills.get("huiyuan", 0) + 3
			gs.lingshi += 100
			gs.say("获得 回元丹×3、灵石×100", Color(1, 0.9, 0.5))])
	opts.append(["请教六界与魔修", func(): hud.show_dialog("传功长老", "太初神陨，化为六界：人界为根，妖、冥、魔三界为侧，仙、神二界居上。按 T 御剑升空，即可于云海飞渡六界。\n\n魔道之人以杀证道、吞噬魂魄，修行极快却遭天道雷劫加倍与正道围剿；唯魔界九幽黑市愿与魔修交易，冥界摆渡人可助洗业疗伤。一念成仙，一念成魔，好自为之。", [["弟子谨记"]])])
	opts.append(["告退"])
	var greet := "你如今是%s，修为进境%s。" % [gs.display_realm(), "已至瓶颈" if gs.is_bottleneck() else "尚可"]
	if gs.demonic:
		greet = "……你身上的魔气，瞒不过老夫。回头是岸，尚未为晚。"
	hud.show_dialog("传功长老", greet, opts)


# ============================================================
# 修炼面板
# ============================================================
func _open_cultivation_panel() -> void:
	var gs := GameState
	var actions := {}
	actions["meditate"] = {"label": "打坐修炼", "label_fn": func(): return "结束打坐" if player.state == Fighter.S.MEDITATE else "打坐修炼 ×3",
		"cb": func():
			hud.close_modal()
			if player.state == Fighter.S.MEDITATE:
				player.stop_meditate()
			else:
				player.start_meditate(),
		"enabled": func(): return player.state == Fighter.S.FREE or player.state == Fighter.S.MEDITATE}
	actions["minor"] = {"label": "突破小境界", "cb": func():
			var r := gs.try_minor_breakthrough()
			if r["ok"]:
				Fx.ring(player.global_position, Color(1.0, 0.85, 0.4), 6.0, 0.9),
		"enabled": func(): return gs.is_bottleneck() and gs.stage < 3}
	actions["juqi"] = {"label": "服用聚气丹", "cb": func(): gs.use_pill("juqi"), "enabled": func(): return gs.pills.get("juqi", 0) > 0 and not gs.is_bottleneck()}
	actions["guhun"] = {"label": "服用固魂丹", "cb": func(): gs.use_pill("guhun"), "enabled": func(): return gs.pills.get("guhun", 0) > 0 and gs.is_soul_injured()}
	if gs.demonic:
		actions["conceal"] = {"label": "敛息", "label_fn": func(): return "解除敛息" if gs.concealed else "敛息（伪装正道）",
			"cb": func():
				gs.concealed = not gs.concealed
				gs.say("你收敛魔气，伪装成正道修士。" if gs.concealed else "你不再掩饰身上的魔气。", Color(0.8, 0.6, 1.0))}
		actions["leave"] = {"label": "散去魔功", "cb": func():
			hud.show_dialog("回头是岸", "散去魔功将跌落一个大境界，清空全部魂晶与业力。\n确定要回头吗？", [["散功", func(): gs.leave_demonic()], ["再想想"]])}
	else:
		actions["school"] = {"label": "切换流派", "label_fn": func(): return "切换：法修·天雷诀" if gs.school == "sword" else "切换：正道·剑修",
			"cb": func():
				gs.set_school("thunder" if gs.school == "sword" else "sword")}
		actions["demon"] = {"label": "修习魔功", "cb": func():
			hud.show_dialog("魔功残卷", "残卷上的血字在你眼前蠕动……\n\n【所得】修炼速度 ×1.5；可在击败敌人后【摄魂】吞噬魂魄，化为修为与魂晶；功法变为噬魂流（血煞斩 / 摄魂爪 / 噬魂域）；魔界九幽黑市开放。\n【代价】业力累积会被通缉；正道 NPC 敌视你；正道坊市拒售；心魔滋生；渡劫天雷更烈。\n\n一念成仙，一念成魔。",
				[["修习魔功", func(): gs.enter_demonic()], ["抛下残卷"]]),
			"enabled": func(): return gs.can_enter_demonic()["ok"],
			"label_fn": func(): return "修习魔功" if gs.can_enter_demonic()["ok"] else "修习魔功（需筑基）"}
	hud.show_cultivation_panel(actions)


func _on_realm_changed() -> void:
	if player == null:
		return
	var ratio := player.hp / player.max_hp
	player.realm_idx = GameState.realm_idx
	player.stage = GameState.stage
	if not player.spar:
		player.setup_stats(GameState.player_stats())
		player.hp = player.max_hp * maxf(ratio, 0.5)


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
	var stones := 6 + 8 * f.realm_idx + 2 * f.stage
	if f.get_meta("boss", false):
		stones *= 4
		gs.herbs += 2
		gs.say("%s身上掉落灵草 ×2" % f.display_name, Color(0.6, 1.0, 0.7))
	gs.lingshi += stones
	gs.add_xiuwei(RealmData.required_xiuwei(f.realm_idx, f.stage) * 0.05, "击败%s" % f.display_name)
	gs.say("获得灵石 %d" % stones, Color(1, 0.9, 0.5))
	if f.team == "demon" and not gs.demonic:
		gs.gongde += 2
	if f.team == "zheng" and gs.demonic:
		gs.add_karma(40)


func _soul_quality(f: Fighter) -> int:
	var q := 0 if f.realm_idx == 0 else 1
	if f.get_meta("boss", false):
		q = 2
	if f.team == "zheng":
		q += 1
	return clampi(q, 0, 3)


func _devour(t: Fighter) -> void:
	var smult := float(def.get("soul_mult", 1.0))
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
	if f.get_meta("no_respawn", false):
		return
	var e: Dictionary = f.get_meta("spawn_def")
	var team: String = f.get_meta("spawn_team")
	get_tree().create_timer(60.0).timeout.connect(func():
		if is_inside_tree():
			_spawn_enemy(e, team))


func _on_player_defeated(_f: Fighter, killer: Fighter) -> void:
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
	if _ascending or player.state != Fighter.S.FREE or sparring or in_trial:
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
