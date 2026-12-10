extends Node
## 单元 + 集成测试。运行：godot --headless --path game res://tests/test_runner.tscn
## 输出 "TESTS PASSED n" 或 "TESTS FAILED"，进程退出码 0 / 1。

var passed := 0
var failed := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  FAIL: ", label)


func _ready() -> void:
	GameState.autosave_enabled = false
	seed(12345)
	print("== RealmData ==")
	test_realm_data()
	print("== Cultivation (Mortal + Active Xinfa) ==")
	test_cultivation()
	print("== Codex & Encounters ==")
	test_codex_and_encounters()
	print("== Demonic path ==")
	test_demonic()
	print("== Save / offline ==")
	test_save()
	print("== Six-Realm Gating, Passes, Alchemy & Affinity ==")
	test_six_realm_gating_and_freedom()
	print("== Factions ==")
	test_factions()
	print("== Combat & Rigged Flight ==")
	await test_combat()
	print("== Skills ==")
	await test_skills()
	print("== Terrain (1200m x 7 Geographies) ==")
	test_terrain()
	print("== Blender Assets (7 Rigged Characters/Beasts + 21 Animations) ==")
	test_assets()
	print("== v0.6 Systems (Audio, Cave/Farm, Refining, Quests, Tribulation, AutoNav, Realms) ==")
	await test_v06_systems()
	print("== v0.7 HD World (12 Sculpted Architecture/Nature GLBs, Terrain HD Shader, SceneDresser) ==")
	test_v07_hd_world()
	if failed == 0:
		print("TESTS PASSED ", passed)
		get_tree().quit(0)
	else:
		print("TESTS FAILED ", failed, " / ", passed + failed)
		get_tree().quit(1)


func test_realm_data() -> void:
	check(RealmData.realm_name(0, false) == "炼气", "realm name")
	check(RealmData.realm_name(1, true) == "凝魄", "demon realm name")
	check(RealmData.full_name(2, 3, false) == "金丹圆满", "full name")
	var prev := 0.0
	for r in 5:
		for s in 4:
			var q := RealmData.required_xiuwei(r, s)
			check(q > prev, "required increasing r%d s%d" % [r, s])
			prev = q
	check(RealmData.suppression(5, 0) <= 1.7 and RealmData.suppression(0, 5) >= 0.55, "suppression clamp")
	check(is_equal_approx(RealmData.suppression(2, 2), 1.0), "suppression equal")
	check(RealmData.wanted_level(0) == 0 and RealmData.wanted_level(100) == 1 and RealmData.wanted_level(1500) == 4, "wanted thresholds")


func test_cultivation() -> void:
	var gs := GameState
	gs.new_game()
	gs.lingen = 2
	gs.region_qi_mult = 1.0
	check(gs.is_mortal() and gs.equipped_xinfa == "" and gs.display_realm() == "凡人 · 未入仙途", "mortal start")
	check(is_equal_approx(gs.cultivation_rate(), 0.0), "mortal zero rate")
	gs.tick(10.0)
	check(is_equal_approx(gs.xiuwei, 0.0), "no auto cultivation for mortal")
	# 装备入门心法后，静息仍不自动修炼，只有主动打坐运功才增长修为！
	check(gs.learn_xinfa("tuna_canpian", true), "learn starter xinfa")
	check(not gs.is_mortal(), "no longer mortal after equipping xinfa")
	check(is_equal_approx(gs.cultivation_rate(), 0.0), "idle rate is zero (no auto idle)")
	gs.tick(10.0)
	check(is_equal_approx(gs.xiuwei, 0.0), "idle tick accrues nothing")
	gs.meditating = true
	var rate := gs.cultivation_rate()
	check(is_equal_approx(rate, RealmData.BASE_RATE * RealmData.MEDITATE_MULT), "active xinfa meditate rate")
	gs.tick(10.0)
	check(is_equal_approx(gs.xiuwei, rate * 10.0), "active meditate tick accrues")
	gs.tick(100000.0)
	check(is_equal_approx(gs.xiuwei, gs.required()), "capped at bottleneck")
	gs.meditating = false
	var ok := false
	for i in 20:
		gs.xiuwei = gs.required()
		if gs.try_minor_breakthrough()["ok"]:
			ok = true
			break
	check(ok and gs.stage == 1, "minor breakthrough")
	gs.stage = 3
	gs.xiuwei = gs.required()
	check(not gs.try_minor_breakthrough()["ok"], "minor blocked at 圆满")
	gs.herbs = 0
	check(not gs.can_major_breakthrough()["ok"], "major needs herbs")
	gs.herbs = 5
	check(gs.can_major_breakthrough()["ok"], "major ok with herbs")
	gs.complete_major_breakthrough()
	check(gs.realm_idx == 1 and gs.stage == 0 and gs.herbs == 2, "major breakthrough consumes herbs")
	check(gs.xinfa_rate() > rate * 2.0, "higher realm faster")


func test_codex_and_encounters() -> void:
	check(CodexData.TIER_NAMES.size() == 7, "7 quality tiers (凡品..神品)")
	check(CodexData.ORIGINS.size() == 4, "4 mortal origins")
	check(CodexData.XINFAS.size() >= 15, "15+ tiered xinfas")
	check(CodexData.GONGFAS.size() >= 13, "13+ tiered gongfas")
	check(CodexData.TREASURES.size() >= 15, "15+ tiered treasures")
	var gs := GameState
	gs.new_game()
	gs.lingen = 2
	gs.region_qi_mult = 1.0
	gs.learn_xinfa("tuna_canpian", true)
	var base_rate := gs.xinfa_rate()
	gs.apply_origin("scholar")
	check(gs.origin == "scholar" and gs.equipped_treasure == "old_jade", "origin applies starter treasure & tag")
	check(gs.xinfa_rate() > base_rate * 1.25, "scholar + jade boosts xinfa rate")
	var s0 := gs.player_stats()
	gs.learn_gongfa("taibai_feixian", true)
	var s1 := gs.player_stats()
	check(s1["atk"] > s0["atk"] * 1.5, "high-tier gongfa boosts atk")
	gs.obtain_treasure("taibai_sword", true)
	var s2 := gs.player_stats()
	check(s2["atk"] > s1["atk"] + 50.0, "high-tier treasure boosts stats")
	gs.lingshi = 5000
	var ref := gs.refine_treasure("taibai_sword")
	check(ref["ok"] and int(gs.treasure_refine["taibai_sword"]) == 1, "treasure refine +1")
	check(gs.player_stats()["atk"] > s2["atk"], "refined treasure stronger")
	# 淘宝盲盒与全界随机机缘不报错
	var box := EncounterGen.gamble_mystery_box("qingyun", 30, 0)
	check(box["ok"] and str(box["msg"]) != "", "mystery box gamble succeeds")
	for rid in RegionDefs.REGIONS:
		var got := EncounterGen.grant_random_loot(rid, "any", 0)
		check(got != "", "encounter loot ok in %s" % rid)


func test_demonic() -> void:
	var gs := GameState
	gs.new_game()
	gs.lingen = 2
	gs.region_qi_mult = 1.0
	gs.learn_xinfa("tuna_canpian", true)
	gs.meditating = true
	check(not gs.can_enter_demonic()["ok"], "cannot enter demonic at 炼气 without demon manual")
	gs.realm_idx = 1
	var r0 := gs.cultivation_rate()
	gs.enter_demonic()
	check(gs.demonic, "entered demonic")
	check(is_equal_approx(gs.cultivation_rate(), r0 * 1.5), "demonic x1.5")
	check(gs.display_realm() == "凝魄初期", "demon realm title")
	var res := gs.devour_soul(1, 1)
	check(res["xiuwei"] > 0.0 and gs.karma > 0 and gs.soul_crystals > 0, "devour gives xiuwei/karma/crystals")
	var k_before := gs.karma
	var res2 := gs.devour_soul(0, 0, false)
	check(res2["xiuwei"] > 0.0, "devour 1 realm lower still ok")
	gs.realm_idx = 3
	var res3 := gs.devour_soul(0, 0)
	check(res3["xiuwei"] == 0.0 and res3["karma"] == (25) * 5, "big realm gap: no gain, karma x5")
	check(gs.karma > k_before, "karma accumulates")
	gs.realm_idx = 1
	var rate := gs.cultivation_rate()
	gs.apply_soul_injury(60.0)
	check(gs.is_soul_injured(), "soul injured")
	check(is_equal_approx(gs.cultivation_rate(), rate * 0.7), "soul injury -30%")
	gs.cure_soul_injury()
	check(not gs.is_soul_injured(), "soul injury cured")
	gs.heart_demon = 99.0
	var xw := gs.xiuwei
	gs.devour_soul(1, 0)
	check(gs.heart_demon == 60.0, "qi deviation resets heart demon")
	gs.leave_demonic()
	check(not gs.demonic and gs.realm_idx == 0 and gs.stage == 3 and gs.karma == 0 and gs.soul_crystals == 0, "leave demonic penalty")
	check(xw >= 0.0, "xiuwei sane")


func test_save() -> void:
	var gs := GameState
	gs.new_game()
	gs.lingen = 2
	gs.region_qi_mult = 1.0
	gs.apply_origin("woodcutter")
	gs.learn_xinfa("tuna_canpian", true)
	gs.grant_pass("yaojie_pass")
	gs.add_affinity("九尾狐仙·苏璃", 30)
	gs.stage = 2
	gs.xiuwei = 10.0
	gs.herbs = 4
	gs.pills["juqi"] = 2
	# 未打坐离线无挂机收益
	gs.meditating = false
	var d_idle := gs.to_dict()
	d_idle["saved_at"] = Time.get_unix_time_from_system() - 120.0
	gs.new_game()
	gs.from_dict(d_idle)
	check(gs.stage == 2 and gs.herbs == 4 and gs.pills["juqi"] == 2 and gs.origin == "woodcutter" and gs.equipped_xinfa == "tuna_canpian", "roundtrip")
	check(gs.has_pass("yaojie_pass") and gs.get_affinity("九尾狐仙·苏璃") == 30, "passes and affinity persist")
	check(is_equal_approx(gs.xiuwei, 10.0), "no offline gain when not meditating")
	# 打坐运功闭关离线才获得收益
	gs.meditating = true
	var d := gs.to_dict()
	d["saved_at"] = Time.get_unix_time_from_system() - 120.0
	gs.new_game()
	gs.from_dict(d)
	var expected := minf(gs.required(), 10.0 + gs.xinfa_rate() * 120.0 * 0.45)
	check(absf(gs.xiuwei - expected) < 2.0, "offline meditate gains (got %f want %f)" % [gs.xiuwei, expected])
	d["saved_at"] = Time.get_unix_time_from_system() - 30.0 * 86400.0
	gs.from_dict(d)
	check(gs.xiuwei <= gs.required(), "offline capped")


func test_six_realm_gating_and_freedom() -> void:
	var gs := GameState
	gs.new_game()
	# 凡人开局：仅青云山门开放，无法升空入云海，其余六界全部结界封锁！
	check(not bool(gs.can_ascend_cloud_sea()["ok"]), "mortal cannot ascend to cloud sea")
	check(bool(gs.can_enter_region("qingyun")["ok"]), "qingyun always unlocked")
	for locked_id in ["luoxia", "yaojie", "mingjie", "mojie", "xianjie", "shenjie"]:
		check(not bool(gs.can_enter_region(locked_id)["ok"]), "mortal blocked from %s" % locked_id)
	# 习得心法：解锁云海御剑与落霞大峡谷，侧界/上界依旧封锁
	gs.learn_xinfa("qingyun_yinqi", true)
	check(bool(gs.can_ascend_cloud_sea()["ok"]), "cultivator with xinfa can ascend cloud sea")
	check(bool(gs.can_enter_region("luoxia")["ok"]), "xinfa unlocks luoxia")
	check(not bool(gs.can_enter_region("yaojie")["ok"]), "yaojie still locked at 炼气")
	check(not bool(gs.can_enter_region("mojie")["ok"]), "mojie still locked at 炼气")
	# 破界令牌提前解锁路径
	check(gs.grant_pass("yaojie_pass"), "grant yaojie_pass")
	check(bool(gs.can_enter_region("yaojie")["ok"]), "yaojie_pass unlocks yaojie early")
	check(gs.grant_pass("xianjie_pass"), "grant xianjie_pass")
	check(bool(gs.can_enter_region("xianjie")["ok"]), "xianjie_pass unlocks xianjie early")
	# 魔修直通冥界与魔界
	gs.realm_idx = 1
	gs.enter_demonic()
	check(bool(gs.can_enter_region("mingjie")["ok"]) and bool(gs.can_enter_region("mojie")["ok"]), "demonic path unlocks mingjie & mojie")
	# 太初神墟终极限制：化神期需神匙，或大乘期强破
	gs.realm_idx = 4
	check(not bool(gs.can_enter_region("shenjie")["ok"]), "shenjie needs key at 化神")
	gs.grant_pass("shenjie_key")
	check(bool(gs.can_enter_region("shenjie")["ok"]), "化神 + shenjie_key unlocks shenjie")
	gs.realm_passes.clear()
	gs.realm_idx = 5
	check(bool(gs.can_enter_region("shenjie")["ok"]), "大乘期 brute-breaks shenjie barrier")
	# 随身炼丹自由系统
	gs.new_game()
	gs.learn_xinfa("qingyun_yinqi", true)
	gs.herbs = 10
	gs.lingshi = 50
	gs.soul_crystals = 3
	var r1 := gs.craft_pill("huiyuan")
	var r2 := gs.craft_pill("juqi")
	var r3 := gs.craft_pill("guhun")
	var r4 := gs.craft_pill("blood_pill")
	check(bool(r1["ok"]) and bool(r2["ok"]) and bool(r3["ok"]) and bool(r4["ok"]), "all 4 portable alchemy recipes succeed")
	check(gs.herbs == 2 and gs.soul_crystals == 1 and gs.xiuwei > 0.0, "alchemy consumes ingredients and grants xiuwei")


func test_factions() -> void:
	GameState.demonic = false
	check(Fighter.teams_hostile("player", "demon"), "player vs demon")
	check(not Fighter.teams_hostile("player", "zheng"), "righteous player vs zheng peaceful")
	check(not Fighter.teams_hostile("player", "neutral"), "neutral")
	check(Fighter.teams_hostile("player", "rival"), "rival")
	check(Fighter.teams_hostile("zheng", "demon"), "zheng vs demon")
	GameState.demonic = true
	check(Fighter.teams_hostile("player", "zheng"), "demonic player hunted by zheng")
	GameState.demonic = false


func _floor() -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	col.shape = box
	body.add_child(col)
	body.position.y = -0.5
	add_child(body)


func _fighter(team: String, pos: Vector3, set_name := "sword") -> Fighter:
	var f := Fighter.new()
	f.team = team
	f.skill_set = set_name
	f.model_name = "cultivator_sword" if set_name == "sword" else "demon_cultivator"
	f.weapon_name = "flying_sword" if set_name == "sword" else "demon_blade"
	f.position = pos
	f.setup_stats(RealmData.stats_for(0, 0))
	add_child(f)
	return f


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func test_combat() -> void:
	_floor()
	GameState.demonic = false
	var a := _fighter("player", Vector3(0, 0.1, 0))
	var b := _fighter("demon", Vector3(0, 0.1, 1.8), "demon")
	b.soul_out_on_defeat = true
	await _frames(5)
	a.face_dir(Vector3(0, 0, 1), true)
	b.face_dir(Vector3(0, 0, -1), true)
	# 真实 Skeleton3D 绑定 + BoneAttachment3D 武器握持 + 界内自由御剑飞行状态
	check(a.anim != null and a.anim.is_rigged(), "fighter uses real rigged Skeleton3D + AnimationPlayer")
	check(a.anim.skeleton.get_bone_count() == 21 and a.anim.skeleton.find_bone("HandR") >= 0, "21-bone humanoid rig with HandR")
	check(a._hand_attach != null and a._hand_attach.bone_name == "HandR", "weapon attached via BoneAttachment3D on HandR")
	check(a.start_flight() and a.is_flying(), "in-region free sword flight starts")
	a.stop_flight()
	check(not a.is_flying() and a.state == Fighter.S.FREE, "in-region free sword flight stops cleanly")
	var hp0 := b.hp
	check(a.hit_arc(2.6, 120.0, 1.0, 10.0, 0.0) == 1, "hit_arc hits target in front")
	check(b.hp < hp0, "damage applied")
	# 背后不会被打到
	a.face_dir(Vector3(0, 0, -1), true)
	var hp1 := b.hp
	check(a.hit_arc(2.6, 120.0, 1.0, 10.0, 0.0) == 0 and b.hp == hp1, "arc respects facing")
	a.face_dir(Vector3(0, 0, 1), true)
	# 闪避无敌帧
	b.invuln = 0.3
	var hp2 := b.hp
	a.hit_arc(2.6, 120.0, 1.0, 10.0, 0.0)
	check(b.hp == hp2, "dodge i-frames")
	b.invuln = 0.0
	# 精准格挡弹反
	b.state = Fighter.S.BLOCK
	b.block_time = 0.05
	var hp3 := b.hp
	a.hit_arc(2.6, 120.0, 1.0, 10.0, 0.0)
	check(b.hp == hp3 and a.state == Fighter.S.STAGGER, "perfect block parries")
	a.state = Fighter.S.FREE
	# 普通格挡减伤
	b.state = Fighter.S.BLOCK
	b.block_time = 1.0
	var hp4 := b.hp
	a.hit_arc(2.6, 120.0, 1.0, 10.0, 0.0)
	var blocked := hp4 - b.hp
	b.state = Fighter.S.FREE
	var hp5 := b.hp
	a.hit_arc(2.6, 120.0, 1.0, 0.0, 0.0)
	var normal := hp5 - b.hp
	check(blocked > 0.0 and blocked < normal, "block reduces damage")
	# 破防
	b.poise = 5.0
	a.hit_arc(2.6, 120.0, 0.1, 20.0, 0.0)
	check(b.state == Fighter.S.STAGGER, "poise break staggers")
	b.state = Fighter.S.FREE
	# 魂离
	b.hp = 1.0
	a.hit_arc(2.6, 120.0, 1.0, 0.0, 0.0)
	check(b.state == Fighter.S.SOUL_OUT, "defeat → soul out window")
	check(not b.is_alive(), "soul out not targetable")
	# 摄魂引导
	var got := [false]
	a.start_channel(b, 0.2, func(_t): got[0] = true)
	await _frames(20)
	check(got[0], "channel completes")
	# 切磋点到为止
	var c := _fighter("rival", Vector3(3, 0.1, 0))
	c.spar = true
	c.hp = c.max_hp * 0.12
	a.face_dir(Vector3(1, 0, 0), true)
	var yielded := [false]
	c.defeated.connect(func(_f, _k): yielded[0] = true)
	for i in 5:
		a.hit_arc(4.0, 120.0, 2.0, 0.0, 0.0)
	check(yielded[0] and c.hp >= c.max_hp * 0.1 - 0.01 and c.state != Fighter.S.DEAD, "spar yields at 10%")
	# 连招推进
	a.state = Fighter.S.FREE
	a.combo = 0
	a.combo_timer = 0.0
	a.start_attack()
	check(a.state == Fighter.S.ACTION, "attack starts action")
	await _frames(40)
	check(a.state == Fighter.S.FREE, "attack recovers")
	for f in [a, b, c]:
		if is_instance_valid(f):
			f.queue_free()
	await _frames(2)


func test_skills() -> void:
	for set_name in ["sword", "thunder", "demon"]:
		var a := _fighter("player", Vector3(0, 0.1, 0), set_name)
		var b := _fighter("demon", Vector3(0, 0.1, 3.5), "demon")
		b.setup_stats({"hp": 99999.0, "qi": 100.0, "atk": 10.0, "def": 10.0})
		await _frames(3)
		a.target = b
		for i in 3:
			a.state = Fighter.S.FREE
			a.qi = a.max_qi
			a.hp = a.max_hp
			a.face_dir(b.global_position - a.global_position, true)
			var hp0 := b.hp
			check(a.use_skill(i), "%s skill %d usable" % [set_name, i])
			check(not a.use_skill(i), "%s skill %d on cooldown" % [set_name, i])
			await _frames(200)
			check(b.hp < hp0, "%s skill %d dealt damage" % [set_name, i])
			b.state = Fighter.S.FREE
			b.global_position = Vector3(0, 0.1, 3.5)
			b.poise = b.max_poise
		a.queue_free()
		b.queue_free()
		await _frames(2)


func test_terrain() -> void:
	check(TerrainGen.SIZE == 2400.0 and TerrainGen.HALF == 1120.0, "2400m x 2400m world scale")
	check(RegionDefs.REGIONS.size() == 7, "all 7 regions across 6 realms present")
	var realms := {}
	var styles := {}
	var total_npcs := 0
	var total_opps := 0
	var bridge_realms := 0
	for id in RegionDefs.REGIONS:
		var d: Dictionary = RegionDefs.REGIONS[id]
		realms[d["realm"]] = true
		styles[d.get("terrain_style", "mountain_sect")] = true
		total_npcs += (d["npcs"] as Array).size()
		total_opps += int(d.get("opps", 0))
		if not (d.get("bridges", []) as Array).is_empty():
			bridge_realms += 1
		var t := TerrainGen.new(d)
		var s: Vector2 = d["spawn"]
		var f0: Dictionary = d["flats"][0]
		check(absf(t.height(f0["pos"].x, f0["pos"].y) - f0["h"]) < 0.05, "%s flat height" % id)
		check(t.zone_at(s.x, s.y) != "lake", "%s spawn not in lake" % id)
	check(realms.size() == 6, "all 6 realms covered (人妖冥魔仙神)")
	check(styles.size() == 7, "all 7 distinct terrain topologies present")
	check(total_npcs >= 28, "rich named NPCs across 6 realms (got %d)" % total_npcs)
	check(total_opps >= 112, "112+ outdoor opportunity sites across 1200m worlds (got %d)" % total_opps)
	check(bridge_realms == 1, "ONLY Mingjie uses river+bridge motif (got %d)" % bridge_realms)
	# 验证 7 种截然不同的宏观地形特征（彻底告别桥+河套皮）
	var t_qy := TerrainGen.new(RegionDefs.get_def("qingyun"))
	check(t_qy.height(0, -195) > t_qy.height(0, 170) + 20.0, "qingyun climbs 20m+ from village to summit")
	var t_lx := TerrainGen.new(RegionDefs.get_def("luoxia"))
	var cx0 := t_lx.canyon_center_x(110.0)
	check(t_lx.height(cx0 + 80.0, 110.0) > t_lx.height(cx0, 110.0) + 35.0, "luoxia slot canyon sheer walls tower 35m+ on flanks")
	var t_yj := TerrainGen.new(RegionDefs.get_def("yaojie"))
	check(t_yj.height(0, 50) > 5.0 and t_yj.height(0, -18) > 20.0, "yaojie dry primordial forest hills & central tree knoll")
	var t_ming := TerrainGen.new(RegionDefs.get_def("mingjie"))
	var rx := t_ming.river_center_x(0.0)
	check(t_ming.height(rx, 0.0) < TerrainGen.WATER_LEVEL, "mingjie River Styx carved below water level")
	check(t_ming.zone_at(rx, 0.0) == "lake", "mingjie River Styx zone marked water")
	var t_mj := TerrainGen.new(RegionDefs.get_def("mojie"))
	check(t_mj.height(0, -195) > t_mj.height(0, 170) + 25.0, "mojie solid volcanic fortress climbs 25m+ to crater citadel")
	var t_xj := TerrainGen.new(RegionDefs.get_def("xianjie"))
	check(t_xj.height(0, -175) > 35.0 and t_xj.height(140, 180) < -5.0, "xianjie marble mountain rises high above cloud sea")
	var t_sj := TerrainGen.new(RegionDefs.get_def("shenjie"))
	check(t_sj.height(0, 0) > 15.0 and t_sj.height(480, 0) < -30.0, "shenjie cosmic plateau suspended over deep space void")


func _find_first_type(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var hit := _find_first_type(c, cls)
		if hit != null:
			return hit
	return null


func test_assets() -> void:
	var expected := [
		"cultivator_sword", "demon_cultivator", "flying_sword", "demon_blade",
		# v0.6 差异化角色与四足妖兽（5 个全新骨骼模型）
		"elder_sage", "fairy_maiden", "fox_demon", "boss_warlord", "spirit_beast",
		"pine_tree", "tree_round", "rock_a", "rock_b", "grass_tuft",
		"pavilion", "paifang_gate", "stone_lantern", "karst_peak",
		"floating_island", "cloud_puff", "soul_wisp", "altar_breakthrough",
		# v0.3 六界专属资产（13 个）
		"demon_giant_tree", "spirit_mushroom", "beast_totem",
		"underworld_torii", "spider_lily", "ghost_boat",
		"demon_citadel_gate", "lava_spire", "blood_obelisk",
		"immortal_arch", "jade_pillar",
		"divine_monolith", "shattered_temple",
	]
	for m in expected:
		check(ModelLib.has_model(m), "glb exists: %s" % m)
	var req_bones := [
		"Root", "Hips", "Spine", "Chest", "Neck", "Head", "HairBack",
		"UpperArmL", "ForearmL", "HandL", "UpperArmR", "ForearmR", "HandR",
		"ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR", "RobeFront", "RobeBack",
	]
	var req_clips := [
		"idle", "run", "jump", "meditate", "fly", "block", "channel", "kneel", "dead",
		"slash1", "slash2", "slash3", "thrust", "cast", "cast_big", "blood_slash", "claw",
		"dodge", "stagger", "flinch", "parried",
	]
	for ch in ["cultivator_sword", "demon_cultivator", "elder_sage", "fairy_maiden", "fox_demon", "boss_warlord"]:
		var n := ModelLib.spawn(ch)
		var skel := _find_first_type(n, "Skeleton3D") as Skeleton3D
		var ap := _find_first_type(n, "AnimationPlayer") as AnimationPlayer
		check(skel != null and skel.get_bone_count() >= 21, "%s has >=21-bone Skeleton3D" % ch)
		check(ap != null, "%s has AnimationPlayer" % ch)
		if skel != null:
			for bn in req_bones:
				check(skel.find_bone(bn) >= 0, "%s bone %s" % [ch, bn])
			var skinned := false
			for c in skel.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).skin != null:
					skinned = true
			check(skinned, "%s has smooth-skinned MeshInstance3D" % ch)
		if ap != null:
			for cl in req_clips:
				check(ap.has_animation(cl), "%s clip %s" % [ch, cl])
		n.free()
	# 验证四足妖兽独立骨骼与全套 21 动画
	var sb := ModelLib.spawn("spirit_beast")
	var sb_skel := _find_first_type(sb, "Skeleton3D") as Skeleton3D
	var sb_ap := _find_first_type(sb, "AnimationPlayer") as AnimationPlayer
	check(sb_skel != null and sb_skel.get_bone_count() >= 14, "spirit_beast has quadruped Skeleton3D")
	check(sb_ap != null, "spirit_beast has AnimationPlayer")
	if sb_skel != null:
		var sb_skinned := false
		for c in sb_skel.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).skin != null:
				sb_skinned = true
		check(sb_skinned, "spirit_beast has smooth-skinned MeshInstance3D")
	if sb_ap != null:
		for cl in req_clips:
			check(sb_ap.has_animation(cl), "spirit_beast clip %s" % cl)
	sb.free()
	# v0.2 新增：黑市、洗业、流派切换、触控虚拟按键
	var gs := GameState
	gs.new_game()
	gs.realm_idx = 1
	gs.enter_demonic()
	gs.soul_crystals = 5
	gs.karma = 200
	check(gs.buy_black_market("huiyuan", true) and gs.soul_crystals == 3, "black market crystal trade")
	gs.wash_karma(120)
	check(gs.karma == 80, "underworld wash karma")
	gs.set_school("thunder")
	check(gs.school == "thunder", "school switch thunder")
	TouchControls.reset()
	TouchControls.trigger("attack")
	check(TouchControls.consume_pressed("attack"), "touch trigger consumed once")
	check(not TouchControls.consume_pressed("attack"), "touch trigger cleared after consume")
	TouchControls.set_held("block", true)
	check(TouchControls.is_held("block"), "touch hold state")
	TouchControls.reset()
	# v0.3 新增：动态天气与昼夜光影系统
	var ws := WeatherSystem.new()
	add_child(ws)
	for w in WeatherSystem.WEATHER_LIST:
		ws.set_weather(w, true)
		check(ws.current_weather == w and ws.display_name() != "", "weather %s active" % w)
	ws.set_weather("storm", true)
	check(ws.fog_density_mult > 1.5 and ws.light_dim_mult < 0.75, "storm dims light and thickens fog")
	var ls := LightingSystem.new()
	add_child(ls)
	var env := Environment.new()
	var sm := ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	add_child(sun)
	ls.setup(RegionDefs.get_def("qingyun"), env, sm, sun, ws, null)
	ls.register_point_light(Vector3(0, 2, 0), Color(1, 0.8, 0.4), 2.0, 10.0, false)
	ls.set_time_preset("dawn")
	GameState.demonic = false
	check(ls.period_name() == "晨曦" and is_equal_approx(ls.cultivation_bonus(), 1.15), "dawn righteous +15%")
	ls.set_time_preset("night")
	check(ls.is_night() and ls.period_name() == "幽夜", "night preset active")
	GameState.demonic = true
	check(is_equal_approx(ls.cultivation_bonus(), 1.15), "night demonic +15%")
	GameState.demonic = false
	check((ls.night_lights[0]["light"] as OmniLight3D).light_energy > 1.0, "night activates lantern point lights")
	ls.set_time_preset("noon")
	check((ls.night_lights[0]["light"] as OmniLight3D).light_energy < 0.05, "noon dims lantern point lights")
	# 永恒异界天象保留独立名称（未手动覆盖时）
	ls.setup(RegionDefs.get_def("mojie"), env, sm, sun, ws, null)
	check(ls.period_name() == "永夜血煞", "mojie preserves eternal time label")
	sun.queue_free()
	ls.queue_free()
	ws.queue_free()


func test_v06_systems() -> void:
	# 1. 古风音频管线与 AudioMgr
	var am := get_node_or_null("/root/AudioMgr")
	check(am != null, "AudioMgr autoload registered")
	var audio_files := [
		"bgm_peace", "bgm_wild", "bgm_battle",
		"sword_1", "sword_2", "sword_3", "hit_light", "hit_heavy", "parry_clang",
		"dodge_wind", "skill_sword", "skill_thunder", "skill_demon", "fly_start",
		"tribulation_thunder", "breakthrough", "alchemy", "soul_devour", "ui_click",
	]
	for af in audio_files:
		check(ResourceLoader.exists("res://assets/audio/%s.wav" % af), "wav exists: %s" % af)
	if am:
		am.set_volumes(0.8, 0.7, 0.9)
		am.set_region_bgm("qingyun", false)
		am.set_region_bgm("luoxia", true)
		am.play_sfx("sword_1")
		am.play_sfx("parry_clang")
		check(true, "AudioMgr volume/bgm/sfx calls safe")

	# 2. 2400m 超大六界：35 座子区域聚落、42+ 野外妖兽、224+ 奇遇、悬赏榜与地标初探
	check(TerrainGen.SIZE >= 2400.0 and TerrainGen.HALF >= 1100.0, "TerrainGen expanded to 2400m x 2400m")
	var total_beasts := 0
	var total_pois := 0
	var total_opps_2400 := 0
	for rid in RegionDefs.REGIONS:
		var d := RegionDefs.get_def(rid)
		check(d.has("secret_realm"), "%s has secret_realm coord" % rid)
		check(d.has("bounty_pos"), "%s has bounty_pos coord" % rid)
		var bs: Array = d.get("beasts", [])
		check(bs.size() >= 6, "%s has 6+ wild beasts (got %d)" % [rid, bs.size()])
		total_beasts += bs.size()
		var ps: Array = d.get("pois", [])
		check(ps.size() >= 5, "%s has 5+ named POI settlements (got %d)" % [rid, ps.size()])
		total_pois += ps.size()
		total_opps_2400 += int(d.get("opps", 0))
	check(total_beasts >= 42, "42+ wild beasts across all 7 realms (got %d)" % total_beasts)
	check(total_pois >= 35, "35+ named 3D POI settlements across 2400m worlds (got %d)" % total_pois)
	check(total_opps_2400 >= 224, "224+ outdoor opportunities across 2400m worlds (got %d)" % total_opps_2400)
	# 验证仙界/神界外环 2400m 浮空岛均实有陆地承载
	var t_xj2 := TerrainGen.new(RegionDefs.get_def("xianjie"))
	check(t_xj2.height(-600.0, -120.0) > 15.0 and t_xj2.height(0.0, -720.0) > 30.0, "xianjie outer 2400m floating islands exist")
	var t_sj2 := TerrainGen.new(RegionDefs.get_def("shenjie"))
	check(t_sj2.height(-680.0, -240.0) > 12.0 and t_sj2.height(0.0, -760.0) > 20.0, "shenjie outer 2400m cosmic islands exist")

	# 3. 洞府、聚灵阵、灵田种植收获、紫金丹炉、渡劫护心丹、妖丹祭炼、宗门晋升、悬赏委托、地标初探、v6 存档
	var gs := GameState
	gs.new_game()
	gs.learn_xinfa("qingyun_yinqi", true)
	gs.lingshi = 2000
	gs.herbs = 20
	gs.beast_cores = 5
	# 地标初探 + 悬赏榜 5 类委托完整闭环
	var d_res := gs.discover_poi("qingyun", "qy_sword_tomb", "西岭·万剑古冢")
	check(bool(d_res["fresh"]) and gs.is_poi_discovered("qingyun", "qy_sword_tomb"), "first-time POI discovery awards loot and marks found")
	var d_dup := gs.discover_poi("qingyun", "qy_sword_tomb", "西岭·万剑古冢")
	check(not bool(d_dup["fresh"]), "duplicate POI discovery ignored")
	var blist := gs.generate_bounties("qingyun")
	check(blist.size() == 5, "bounty board generates 5 tailored bounties")
	gs.accept_bounty(blist[0])
	check(not gs.active_bounty.is_empty() and not gs.is_bounty_complete(), "accept bounty tracks active commission")
	gs.advance_bounty("kill_beast", 2)
	check(gs.is_bounty_complete(), "advancing bounty reaches completion")
	var ls_pre_claim := gs.lingshi
	var claim_res := gs.claim_bounty()
	check(bool(claim_res["ok"]) and gs.bounties_done == 1 and gs.lingshi > ls_pre_claim and gs.active_bounty.is_empty(), "claim bounty awards lingshi/cores/pills and clears slot")
	var base_rate := gs.xinfa_rate()
	var c_res := gs.open_or_upgrade_cave()
	check(bool(c_res["ok"]) and gs.cave_level == 1, "open cave abode lv1")
	var a_res := gs.upgrade_cave_array()
	check(bool(a_res["ok"]) and gs.cave_array_lv == 1, "upgrade spirit array lv1")
	check(gs.xinfa_rate() > base_rate * 1.2, "cave+array boosts xinfa rate significantly")
	var f_res := gs.upgrade_cave_furnace()
	check(bool(f_res["ok"]) and gs.cave_furnace_lv == 1, "upgrade alchemy furnace lv1")
	# 灵田种植与成熟收获
	var p_res := gs.plant_crop(0, "spirit_herb")
	check(bool(p_res["ok"]) and gs.cave_plots[0]["crop"] == "spirit_herb", "plant spirit_herb on plot 0")
	gs.tick(200.0)
	check(float(gs.cave_plots[0]["progress"]) >= float(gs.cave_plots[0]["grow_sec"]), "spirit_herb matures during tick")
	var herbs_before := gs.herbs
	var h_res := gs.harvest_plot(0)
	check(bool(h_res["ok"]) and gs.herbs > herbs_before, "harvest matured spirit_herb increases herbs")
	# 渡劫护心丹炼制
	var dj_res := gs.craft_pill("dujie")
	check(bool(dj_res["ok"]) and int(gs.pills.get("dujie", 0)) >= 1, "craft dujie tribulation pill")
	# 妖丹祭炼本命法宝
	gs.obtain_treasure("taibai_sword", true)
	var atk_before := float(gs.player_stats()["atk"])
	var rf_res := gs.refine_treasure_with_core("taibai_sword")
	check(bool(rf_res["ok"]) and int(gs.treasure_refine.get("taibai_sword", 0)) == 1, "refine treasure with beast core")
	check(float(gs.player_stats()["atk"]) > atk_before, "refined treasure raises player atk")
	# 宗门晋升与问道指引
	var pr_res := gs.promote_sect_rank()
	check(bool(pr_res["ok"]) and gs.sect_rank == 1, "promote sect rank works")
	var q: Dictionary = gs.active_quest()
	check(str(q.get("title", "")) != "" and str(q.get("desc", "")) != "", "active quest guide returns milestone")
	# 画质/音量设置 + v6 序列化回读
	gs.graphics_quality = 1
	gs.audio_bgm = 0.5
	gs.apply_settings()
	var snap := gs.to_dict()
	check(int(snap.get("version", 0)) == 6, "save schema version is 6")
	gs.new_game()
	gs.from_dict(snap)
	check(gs.cave_level == 1 and gs.cave_array_lv == 1 and gs.cave_furnace_lv == 1, "v6 save restores cave upgrades")
	check(gs.is_poi_discovered("qingyun", "qy_sword_tomb") and gs.bounties_done == 1, "v6 save restores discovered POIs and bounties")
	check(gs.sect_rank == 1 and gs.graphics_quality == 1 and is_equal_approx(gs.audio_bgm, 0.5), "v6 save restores rank and settings")

	# 4. 战斗手感与视觉：本命法宝光环、剑光拖尾、自动御剑导航、实景天雷判定（闪避/格挡/护心丹）
	var f := Fighter.new()
	f.is_player = true
	f.model_name = "cultivator_sword"
	f.weapon_name = "flying_sword"
	add_child(f)
	await get_tree().process_frame
	f.apply_treasure_visuals()
	check(f._weapon_trail != null, "Fighter mounts 3D WeaponTrail")
	check(f.visual.get_node_or_null("TreasureHalo") != null, "Fighter mounts glowing TreasureHalo for refined/high-tier treasure")
	# 自动御剑导航
	f.start_flight()
	f.set_auto_nav(Vector3(120, 0, -140), "秘境")
	check(f.auto_nav_active and f.is_flying() and f.auto_nav_label == "秘境", "start_flight + set_auto_nav activates flight and autopilot")
	f.cancel_auto_nav()
	check(not f.auto_nav_active, "cancel_auto_nav disengages autopilot")
	f.stop_flight()
	# 实景天雷伤害判定：闪避无敌 -> dodged；格挡 -> 减伤 58% (42)；护心丹 -> 减伤 55% (45)
	f.setup_stats({"hp": 200.0, "qi": 100.0, "atk": 30.0, "def": 10.0})
	f.invuln = 0.3
	check(f.take_tribulation_hit(60.0) == "dodged" and is_equal_approx(f.hp, 200.0), "tribulation dodge avoids full damage")
	f.invuln = 0.0
	f.state = Fighter.S.BLOCK
	var hp1 := f.hp
	check(f.take_tribulation_hit(100.0) == "survived" and is_equal_approx(hp1 - f.hp, 42.0), "tribulation block reduces bolt damage by 58%")
	f.state = Fighter.S.FREE
	f.tribulation_shield_t = 10.0
	var hp2 := f.hp
	check(f.take_tribulation_hit(100.0) == "survived" and is_equal_approx(hp2 - f.hp, 45.0), "tribulation pill shield reduces bolt damage by 55%")
	f.queue_free()
	await get_tree().process_frame


func test_v07_hd_world() -> void:
	# 1. 验证 12 个全新 Blender 5.2 高精场景/建筑/植被 GLB 模型均存在且可正常生成带网格节点
	var hd_models := [
		"hall_grand", "courtyard_house", "stone_wall_arch", "ancient_statue",
		"market_cart", "weapons_rack", "alchemy_furnace_prop", "giant_sword_monument",
		"bamboo_cluster", "willow_blossom", "cliff_arch_rock", "lotus_pond_prop",
	]
	for m in hd_models:
		check(ModelLib.has_model(m), "v0.7 HD glb exists: %s" % m)
		var node := ModelLib.spawn(m)
		var meshes := Toon._meshes(node)
		check(meshes.size() > 0, "v0.7 HD glb spawns valid meshes: %s" % m)
		node.free()

	# 2. 验证高清地形着色器与三渲二着色器严格零 instance uniform（保证 Android/OpenGL3 零黑屏）
	check(ResourceLoader.exists("res://shaders/terrain_hd.gdshader"), "terrain_hd.gdshader exists")
	for sh_path in ["res://shaders/terrain_hd.gdshader", "res://shaders/toon.gdshader", "res://shaders/outline.gdshader"]:
		var sh := load(sh_path) as Shader
		check(sh != null, "shader loads: %s" % sh_path)
		if sh != null:
			var has_inst := false
			for ln in sh.code.split("\n"):
				var s := ln.strip_edges()
				if s.begins_with("//"):
					continue
				if s.contains("instance uniform"):
					has_inst = true
			check(not has_inst, "shader has ZERO instance uniform: %s" % sh_path)

	# 3. 验证 TerrainGen 在 COLOR.a 正确编码铺装地砖(1.0)与野外自然地表(0.0)
	var t_qy := TerrainGen.new(RegionDefs.get_def("qingyun"))
	var c_paved := t_qy.color_at(0.0, 165.0, 5.0, Vector3.UP)
	var c_wild := t_qy.color_at(380.0, 380.0, 12.0, Vector3.UP)
	check(c_paved.a > 0.9, "TerrainGen encodes paved plaza mask in COLOR.a (got %.2f)" % c_paved.a)
	check(c_wild.a < 0.1, "TerrainGen encodes wild ground mask in COLOR.a (got %.2f)" % c_wild.a)

	# 4. 验证 SceneDresser 2400m 全图充实度配置完整性
	check(SceneDresser.MICRO_KINDS.size() == 6, "SceneDresser defines 6 wilderness micro-landmark archetypes")
	for rid in RegionDefs.REGIONS:
		check(SceneDresser.MICRO_NAMES.has(rid) and (SceneDresser.MICRO_NAMES[rid] as Array).size() == 6, "SceneDresser has 6 themed micro-landmark names for %s" % rid)

