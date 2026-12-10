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
