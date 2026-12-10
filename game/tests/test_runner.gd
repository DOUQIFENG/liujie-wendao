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
	print("== Cultivation ==")
	test_cultivation()
	print("== Demonic path ==")
	test_demonic()
	print("== Save / offline ==")
	test_save()
	print("== Factions ==")
	test_factions()
	print("== Combat ==")
	await test_combat()
	print("== Skills ==")
	await test_skills()
	print("== Terrain ==")
	test_terrain()
	print("== Blender Assets ==")
	test_assets()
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
	check(gs.realm_idx == 0 and gs.stage == 0 and gs.xiuwei == 0.0, "new game reset")
	var rate := gs.cultivation_rate()
	check(is_equal_approx(rate, RealmData.BASE_RATE), "base rate")
	gs.tick(10.0)
	check(is_equal_approx(gs.xiuwei, rate * 10.0), "tick accrues")
	gs.tick(100000.0)
	check(is_equal_approx(gs.xiuwei, gs.required()), "capped at bottleneck")
	gs.meditating = true
	check(is_equal_approx(gs.cultivation_rate(), rate * 3.0), "meditate x3")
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
	check(gs.cultivation_rate() > rate * 2.0, "higher realm faster")


func test_demonic() -> void:
	var gs := GameState
	gs.new_game()
	gs.lingen = 2
	gs.region_qi_mult = 1.0
	check(not gs.can_enter_demonic()["ok"], "cannot enter demonic at 炼气")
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
	gs.stage = 2
	gs.xiuwei = 10.0
	gs.herbs = 4
	gs.pills["juqi"] = 2
	var d := gs.to_dict()
	d["saved_at"] = Time.get_unix_time_from_system() - 120.0
	gs.new_game()
	gs.from_dict(d)
	check(gs.stage == 2 and gs.herbs == 4 and gs.pills["juqi"] == 2, "roundtrip")
	var expected := minf(gs.required(), 10.0 + gs.cultivation_rate() * 120.0 * 0.6)
	check(absf(gs.xiuwei - expected) < 2.0, "offline gains (got %f want %f)" % [gs.xiuwei, expected])
	d["saved_at"] = Time.get_unix_time_from_system() - 30.0 * 86400.0
	gs.from_dict(d)
	check(gs.xiuwei <= gs.required(), "offline capped")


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
	check(a.model.find_child("ArmR", true, false) != null, "model has ArmR")
	check(a.model.find_child("HandR", true, false) != null, "model has HandR")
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
	check(RegionDefs.REGIONS.size() == 7, "all 7 regions across 6 realms present")
	var realms := {}
	for id in RegionDefs.REGIONS:
		var d: Dictionary = RegionDefs.REGIONS[id]
		realms[d["realm"]] = true
		var t := TerrainGen.new(d)
		var s: Vector2 = d["spawn"]
		var f0: Dictionary = d["flats"][0]
		check(absf(t.height(f0["pos"].x, f0["pos"].y) - f0["h"]) < 0.01, "%s flat height" % id)
		check(t.height(0, TerrainGen.HALF * 0.98) > 25.0, "%s rim walls" % id)
		check(t.zone_at(s.x, s.y) != "lake", "%s spawn not in lake" % id)
	check(realms.size() == 6, "all 6 realms covered (人妖冥魔仙神)")


func test_assets() -> void:
	var expected := [
		"cultivator_sword", "demon_cultivator", "flying_sword", "demon_blade",
		"pine_tree", "tree_round", "rock_a", "rock_b", "grass_tuft",
		"pavilion", "paifang_gate", "stone_lantern", "karst_peak",
		"floating_island", "cloud_puff", "soul_wisp", "altar_breakthrough",
	]
	for m in expected:
		check(ModelLib.has_model(m), "glb exists: %s" % m)
	for ch in ["cultivator_sword", "demon_cultivator"]:
		var n := ModelLib.spawn(ch)
		for bone in ["Root", "Hips", "Torso", "Head", "Hair", "ArmL", "HandL", "ArmR", "HandR", "Robe", "LegL", "LegR"]:
			check(n.find_child(bone, true, false) != null, "%s has %s" % [ch, bone])
		n.free()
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
