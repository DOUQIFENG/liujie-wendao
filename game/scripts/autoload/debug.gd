extends Node
## 调试 / 自动化测试入口。命令行用户参数（写在 `--` 之后）：
##   --scene=title|region|cloud     直接进入场景
##   --region=qingyun|luoxia        指定区域
##   --newgame                      新存档
##   --scenario=spar|fight|trial|demon|meditate   自动场景（玩家由 AI 托管，用于冒烟测试）
##   --shot=/path/out.png --shot-delay=4   截图后退出
##   --cam=x,y,z,tx,ty,tz          截图机位
##   --quit-after=20                N 秒后退出
##   --realm=1 --stage=2            设定境界

var region := ""
var scenario := ""
var shot_path := ""
var shot_delay := 4.0
var quit_after := -1.0
var cam_spec := ""
var weather_override := ""
var time_override := ""
var args := {}
var _mon_t := 0.0
var _region_node: Node
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var s: String = a.trim_prefix("--")
		var kv := s.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.is_empty():
		return
	region = args.get("region", "")
	scenario = args.get("scenario", "")
	shot_path = args.get("shot", "")
	shot_delay = float(args.get("shot-delay", "4"))
	quit_after = float(args.get("quit-after", "-1"))
	cam_spec = args.get("cam", "")
	weather_override = args.get("weather", "")
	time_override = args.get("time", "")
	if args.has("touch"):
		TouchControls.set_enabled(args["touch"] != "0")
	if args.has("newgame"):
		GameState.new_game()
		if not args.has("story"):
			GameState.flags["intro_done"] = true
	if args.has("realm"):
		GameState.realm_idx = int(args["realm"])
	if args.has("stage"):
		GameState.stage = int(args["stage"])
	if args.has("lingshi"):
		GameState.lingshi = int(args["lingshi"])
	if args.has("xinfa"):
		GameState.learn_xinfa(str(args["xinfa"]), true)
	if args.has("treasure"):
		GameState.obtain_treasure(str(args["treasure"]), true)
		if args.has("refine"):
			GameState.treasure_refine[str(args["treasure"])] = clampi(int(args["refine"]), 0, 5)
	if args.has("scene"):
		var map := {"title": "res://scenes/title.tscn", "region": "res://scenes/region.tscn", "cloud": "res://scenes/cloud_sea.tscn"}
		var path: String = map.get(args["scene"], "")
		if path != "":
			Router.payload = {"region": region if region != "" else "qingyun", "from": region}
			get_tree().call_deferred("change_scene_to_file", path)
	if shot_path != "":
		_take_shot_later()
	if quit_after > 0.0:
		get_tree().create_timer(quit_after).timeout.connect(_finish)


func _take_shot_later() -> void:
	await get_tree().create_timer(shot_delay).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_path)
	print("SHOT_SAVED ", shot_path)
	if quit_after <= 0.0:
		_finish()


func _finish() -> void:
	_summary()
	print("DEBUG_QUIT")
	get_tree().quit()


func _bot() -> AIBrain:
	return AIBrain.new({"aggro_radius": 60.0, "leash": 999.0, "aggression": 0.7, "dodge_chance": 0.3, "block_chance": 0.25, "skill_chance": 0.35})


func _apply_cam(parent: Node) -> void:
	if cam_spec == "":
		return
	var v := cam_spec.split(",")
	if v.size() < 6:
		return
	var c := Camera3D.new()
	c.fov = 55.0
	c.far = 2600.0
	parent.add_child(c)
	c.global_position = Vector3(float(v[0]), float(v[1]), float(v[2]))
	c.look_at(Vector3(float(v[3]), float(v[4]), float(v[5])), Vector3.UP)
	c.current = true


func on_title_ready(t: Node) -> void:
	_apply_cam(t)


func on_cloud_sea_ready(c: Node) -> void:
	_apply_cam(c)


func on_region_ready(r: Node) -> void:
	_region_node = r
	if args.has("panel"):
		r.open_cultivation_panel()
	if scenario == "":
		_apply_cam(r)
		return
	print("SCENARIO_START ", scenario, " region=", r.region_id)
	var hud: Hud = r.hud
	if hud.is_modal_open():
		hud.close_modal()
	match scenario:
		"spar":
			var p: Fighter = r.player
			var s: Fighter = r.spar_partner
			p.global_position = s.global_position + Vector3(0, 0.3, 5)
			r.start_spar()
			p.brain = _bot()
			p.target = s
		"fight", "demon":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qingyun_yinqi", true)
			if scenario == "demon":
				GameState.realm_idx = max(GameState.realm_idx, 1)
				GameState.enter_demonic()
				await get_tree().process_frame
				await get_tree().process_frame
			var p2: Fighter = r.player
			var e: Dictionary = r.def["enemies"][0] if r.def["enemies"].size() > 0 else {}
			if not e.is_empty():
				var pos: Vector2 = e["pos"]
				p2.global_position = Vector3(pos.x + 8, r.ground_y(pos.x + 8, pos.y) + 0.5, pos.y)
			p2.brain = _bot()
			p2.setup_stats({"hp": p2.max_hp * 4.0, "qi": p2.max_qi, "atk": p2.atk * 1.5, "def": p2.def})
		"trial":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qingyun_yinqi", true)
			GameState.stage = 3
			GameState.xiuwei = GameState.required()
			GameState.herbs = 10
			var p3: Fighter = r.player
			p3.stage = 3
			p3.setup_stats(GameState.player_stats())
			if r.altar_pos != Vector3.INF:
				p3.global_position = r.altar_pos + Vector3(0, 0.5, 6)
			r._start_trial()
			p3.brain = _bot()
		"tribulation":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qinglian_jiandian", true)
			if GameState.equipped_treasure == "":
				GameState.obtain_treasure("taibai_sword", true)
				GameState.treasure_refine["taibai_sword"] = 4
			GameState.stage = 3
			GameState.xiuwei = GameState.required()
			GameState.herbs = 12
			GameState.pills["dujie"] = 3
			var pt: Fighter = r.player
			pt.stage = 3
			pt.setup_stats(GameState.player_stats())
			pt.apply_treasure_visuals()
			if r.altar_pos != Vector3.INF:
				pt.global_position = r.altar_pos + Vector3(0, 0.4, 3.2)
			pt.face_dir(Vector3(0, 0, 1), true)
			r.rig.snap_behind(pt)
			r._start_lightning_tribulation()
			r._trib_t = 0.25
			# 在截图瞬间追加一道天雷和红圈预警，确保实景渡劫画面震撼饱满
			get_tree().create_timer(maxf(0.5, shot_delay - 0.18)).timeout.connect(func():
				if is_instance_valid(r) and is_instance_valid(pt):
					Fx.warning_circle(pt.global_position, 3.4, 1.0, Color(0.68, 0.90, 1.0))
					Fx.lightning_bolt(pt.global_position + Vector3(0.4, 0, -0.3), Color(0.75, 0.92, 1.0), 0.7))
		"world_map":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qingyun_yinqi", true)
			if r.secret_realm_pos.length_squared() > 1.0:
				r.set_waypoint(r.secret_realm_pos, "上古秘境")
			r.open_world_map()
		"cave":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qinglian_jiandian", true)
			if GameState.equipped_treasure == "":
				GameState.obtain_treasure("taibai_sword", true)
				GameState.treasure_refine["taibai_sword"] = 3
			GameState.lingshi = max(GameState.lingshi, 860)
			GameState.herbs = max(GameState.herbs, 14)
			GameState.beast_cores = max(GameState.beast_cores, 6)
			GameState.pills["dujie"] = max(int(GameState.pills.get("dujie", 0)), 2)
			GameState.cave_level = 2
			GameState.cave_array_lv = 2
			GameState.cave_furnace_lv = 2
			GameState.plant_crop(0, "spirit_herb")
			GameState.plant_crop(1, "jade_lotus")
			GameState.plant_crop(2, "blood_flower")
			GameState.cave_plots[0]["progress"] = float(GameState.cave_plots[0]["grow_sec"])
			GameState.cave_plots[1]["progress"] = float(GameState.cave_plots[1]["grow_sec"]) * 0.68
			GameState.cave_plots[2]["progress"] = float(GameState.cave_plots[2]["grow_sec"]) * 0.35
			r.open_cave_panel()
		"beast":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qinglian_jiandian", true)
			if GameState.equipped_treasure == "":
				GameState.obtain_treasure("taibai_sword", true)
				GameState.treasure_refine["taibai_sword"] = 4
			var pb: Fighter = r.player
			pb.setup_stats(GameState.player_stats())
			pb.setup_stats({"hp": pb.max_hp * 4.0, "qi": pb.max_qi, "atk": pb.atk * 1.4, "def": pb.def})
			pb.apply_treasure_visuals()
			var target_beast: Fighter = null
			for e_node in r.enemies:
				if is_instance_valid(e_node) and bool(e_node.get_meta("is_beast", false)):
					target_beast = e_node
					break
			if target_beast != null:
				var bp := target_beast.global_position
				pb.global_position = Vector3(bp.x - 4.5, r.ground_y(bp.x - 4.5, bp.z + 4.5) + 0.4, bp.z + 4.5)
				pb.face_dir(bp - pb.global_position, true)
				target_beast.face_dir(pb.global_position - bp, true)
				pb.target = target_beast
				pb.brain = _bot()
				r.rig.snap_behind(pb)
		"sword_tomb":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qinglian_jiandian", true)
			if GameState.equipped_treasure == "":
				GameState.obtain_treasure("taibai_sword", true)
				GameState.treasure_refine["taibai_sword"] = 4
			var pst: Fighter = r.player
			pst.apply_treasure_visuals()
			var tomb_pos := Vector3(-580.0, r.ground_y(-580.0, -210.0), -210.0)
			pst.global_position = Vector3(tomb_pos.x, maxf(r.ground_y(tomb_pos.x, tomb_pos.z + 16.5), tomb_pos.y + 0.18) + 0.3, tomb_pos.z + 16.5)
			pst.face_dir(Vector3(0, 0, -1), true)
			r.rig.snap_behind(pst)
			WorldContent.tick_poi_discovery(r)
		"bounty":
			r.open_bounty_board()
		"meditate":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("tuna_canpian", true)
			r.player.start_meditate()
		"fly":
			if GameState.equipped_xinfa == "":
				GameState.learn_xinfa("qingyun_yinqi", true)
			var pf: Fighter = r.player
			pf.start_flight()
			pf.global_position = Vector3(0.0, r.ground_y(0.0, 128.0) + 22.0, 128.0)
			pf.face_dir(Vector3(0.0, 0.0, -1.0), true)
			r.rig.snap_behind(pf)
	_apply_cam(r)


func _process(delta: float) -> void:
	if scenario == "" or _region_node == null or not is_instance_valid(_region_node):
		return
	_elapsed += delta
	# 魔修自动摄魂 / 正道自动超度测试（每帧检测，避免错过 5 秒魂离窗口）
	var r := _region_node
	var p: Fighter = r.player
	if p and p.state == Fighter.S.FREE and (scenario == "demon" or scenario == "fight"):
		var danger := false
		for n in get_tree().get_nodes_in_group("fighters"):
			var h := n as Fighter
			if h and h != p and p.is_hostile(h) and h.is_alive() and h.global_position.distance_to(p.global_position) < 5.0:
				danger = true
				break
		if not danger:
			for n in get_tree().get_nodes_in_group("fighters"):
				var f := n as Fighter
				if f and f != p and f.state == Fighter.S.SOUL_OUT and f.global_position.distance_to(p.global_position) < 6.0:
					if GameState.demonic:
						r._devour(f)
					else:
						r._purify(f)
					break
	_mon_t += delta
	if _mon_t >= 2.0:
		_mon_t = 0.0
		_summary()


func _summary() -> void:
	if _region_node == null or not is_instance_valid(_region_node):
		return
	var parts := []
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f and (f.team != "neutral" or f == _region_node.player):
			parts.append("%s[%s]%d/%d:%s" % [f.display_name, f.team, int(f.hp), int(f.max_hp), Fighter.S.keys()[f.state]])
	print("T=%.1f %s | realm=%s xiuwei=%d karma=%d souls=%d kills=%d lundao=%d" % [_elapsed, " ".join(parts), GameState.display_realm(), int(GameState.xiuwei), GameState.karma, GameState.souls_devoured, GameState.kills, GameState.lundao_points])
