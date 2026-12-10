class_name AIBrain
extends RefCounted
## NPC 战斗 AI：索敌 / 拉扯走位 / 连招 / 读招闪避与格挡 / 技能释放 / 脱战回巢。
## 同一套 AI 也用于“道影”（离线玩家镜像）与“心魔”（玩家自身镜像）。

var aggro_radius := 13.0
var leash := 32.0
var attack_range := 2.3
var aggression := 0.6
var dodge_chance := 0.3
var block_chance := 0.25
var skill_chance := 0.3
var react_time := 0.3
var passive := false        # 不主动索敌（切磋对手、城中 NPC）

var _decide_t := 0.0
var _mode := "approach"
var _mode_t := 0.0
var _strafe := 1.0
var _combo_left := 0
var _block_t := 0.0
var _reacted_to := -1
var _pending_dodge := -1.0
var _pending_dir := Vector3.ZERO


func _init(p := {}) -> void:
	for k in p:
		set(k, p[k])


func think(f: Fighter, delta: float) -> Dictionary:
	if not f.is_alive():
		return {}
	var intent := {"move": Vector3.ZERO, "run": true, "skill": -1}
	_acquire(f)
	var t := f.target
	if t == null:
		var to_home := f.home - f.global_position
		to_home.y = 0
		if to_home.length() > 1.5:
			intent["move"] = to_home.normalized()
			intent["run"] = false
		return intent
	if f.global_position.distance_to(f.home) > leash:
		f.target = null
		return intent
	var to := t.global_position - f.global_position
	to.y = 0
	var dist := to.length()
	var dir := to.normalized() if dist > 0.01 else f.forward()
	intent["face"] = to

	# ---- 读招反应 ----
	if t.state == Fighter.S.ACTION and dist < 4.5:
		var id := t.action_serial
		if _reacted_to != id:
			_reacted_to = id
			var r := randf()
			if r < dodge_chance:
				_pending_dodge = react_time * randf_range(0.6, 1.2)
				_pending_dir = dir.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0) - dir * 0.4
			elif r < dodge_chance + block_chance:
				_block_t = 0.55
	if _pending_dodge >= 0.0:
		_pending_dodge -= delta
		if _pending_dodge < 0.0:
			intent["dodge"] = true
			intent["move"] = _pending_dir
			return intent
	if _block_t > 0.0:
		_block_t -= delta
		intent["block"] = true
		intent["move"] = dir.cross(Vector3.UP) * _strafe * 0.5
		return intent

	# ---- 决策 ----
	_decide_t -= delta
	_mode_t -= delta
	if _decide_t <= 0.0:
		_decide_t = randf_range(0.25, 0.5)
		_decide(f, dist)
	match _mode:
		"approach":
			intent["move"] = dir
		"strafe":
			intent["move"] = (dir.cross(Vector3.UP) * _strafe + dir * (0.3 if dist > attack_range + 1.0 else -0.2)).normalized()
			intent["run"] = false
		"retreat":
			intent["move"] = -dir
			intent["run"] = false
		"attack":
			if dist > attack_range:
				intent["move"] = dir
			elif f.state == Fighter.S.FREE and _combo_left > 0:
				intent["attack"] = true
				_combo_left -= 1
			if _combo_left <= 0 and f.state == Fighter.S.FREE:
				_mode = "strafe"
				_mode_t = randf_range(0.6, 1.4)
		"skill":
			_mode = "strafe"
			var s := _pick_skill(f, dist)
			if s >= 0:
				intent["skill"] = s
	return intent


func _decide(f: Fighter, dist: float) -> void:
	if _mode == "attack" and _combo_left > 0:
		return
	if _mode_t > 0.0 and _mode != "approach":
		return
	var hp_ratio := f.hp / f.max_hp
	if f.stamina < 25.0 and randf() < 0.5:
		_mode = "retreat"
		_mode_t = 0.8
		return
	if randf() < skill_chance and _pick_skill(f, dist) >= 0:
		_mode = "skill"
		return
	if dist > attack_range + 3.0:
		_mode = "approach"
	elif randf() < aggression + (0.15 if hp_ratio > 0.5 else -0.1):
		_mode = "attack"
		_combo_left = randi_range(1, 3)
	else:
		_mode = "strafe"
		_strafe = 1.0 if randf() < 0.5 else -1.0
		_mode_t = randf_range(0.5, 1.2)


func _pick_skill(f: Fighter, dist: float) -> int:
	var defs := SkillBook.skills_for(f.skill_set)
	var options := []
	for i in defs.size():
		if f.cooldowns[i] > 0.0 or f.qi < defs[i].get("qi", 0.0):
			continue
		var id: String = defs[i]["id"]
		match id:
			"jianqi":
				if dist > 4.0 and dist < 15.0: options.append(i)
			"yujian":
				if dist > 3.0 and dist < 7.0: options.append(i)
			"wanjian":
				if dist < 9.0: options.append(i)
			"leishu":
				if dist < 15.0: options.append(i)
			"leidun":
				if dist < 4.5: options.append(i)
			"leiyu":
				if dist < 10.0: options.append(i)
			"xuesha":
				if dist < 3.4 and f.hp > f.max_hp * 0.25: options.append(i)
			"shehun":
				if dist > 4.0 and dist < 9.0: options.append(i)
			"shihun":
				if dist < 4.5: options.append(i)
	if options.is_empty():
		return -1
	return options[randi() % options.size()]


func _acquire(f: Fighter) -> void:
	if f.target and f.target.is_alive():
		return
	f.target = null
	if passive:
		return
	var best: Fighter = null
	var bd := aggro_radius
	for n in f.get_tree().get_nodes_in_group("fighters"):
		var o := n as Fighter
		if o == null or not f.is_hostile(o) or not o.is_alive():
			continue
		var d := f.global_position.distance_to(o.global_position)
		if d < bd:
			bd = d
			best = o
	f.target = best


func on_hit(f: Fighter, attacker: Fighter) -> void:
	if f.target == null and attacker and attacker.is_alive():
		f.target = attacker
	if randf() < block_chance * 0.5:
		_block_t = 0.4
