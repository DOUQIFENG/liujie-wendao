class_name Fighter
extends CharacterBody3D
## 实时战斗角色基类（玩家 / NPC / 心魔镜像共用）。
## 由 brain（PlayerBrain / AIBrain）每帧给出意图，Fighter 负责执行：移动、连招、闪避、格挡/弹反、技能、受击/破防、魂离。
## 对应策划案第五章：气血 / 真元 / 身法 / 护体灵光 四资源；闪避无敌帧；精准格挡弹反；护体打空即破防硬直。

signal defeated(f: Fighter, killer: Fighter)
signal died(f: Fighter)
signal action_started(f: Fighter, kind: String)

enum S { FREE, ACTION, DODGE, BLOCK, STAGGER, SOUL_OUT, DEAD, MEDITATE, CHANNEL, SCRIPTED, FLYING }

const GRAVITY := 22.0
const SOUL_OUT_TIME := 5.0

# ---- 配置 ----
var display_name := "修士"
var team := "enemy"
var realm_idx := 0
var stage := 0
var model_name := "cultivator_sword"
var weapon_name := "flying_sword"
var skill_set := "sword"
var tint := Color(1, 1, 1, 1)
var is_player := false
var soul_out_on_defeat := true
var spar := false                 # 论道切磋：气血降到 10% 即认输
var show_tag := true
var walk_speed := 6.2
var brain: Object

# ---- 属性 ----
var max_hp := 200.0
var hp := 200.0
var max_qi := 100.0
var qi := 100.0
var max_stamina := 100.0
var stamina := 100.0
var max_poise := 100.0
var poise := 100.0
var atk := 20.0
var def := 10.0

# ---- 运行时 ----
var state := S.FREE
var target: Fighter
var cooldowns := [0.0, 0.0, 0.0]
var invuln := 0.0
var combo := 0
var combo_timer := 0.0
var buffered_attack := false
var block_time := 0.0
var cancelable := false
var action_serial := 0
var soul_timer := 0.0
var home := Vector3.ZERO
var last_attacker: Fighter
var model: Node3D
var visual: Node3D
var anim: ProcAnim
var weapon: Node3D
var tag: Label3D

var _timeline: Array = []
var _action_t := 0.0
var _action_len := 0.0
var _action_kind := ""
var _dash_vel := Vector3.ZERO
var _dash_time := 0.0
var _dash_hit := {}
var _dash_params := {}
var _knock := Vector3.ZERO
var _since_hit := 99.0
var _since_stamina := 99.0
var _flash := 0.0
var _stagger_t := 0.0
var _channel_t := 0.0
var _channel_len := 0.0
var _channel_target: Fighter
var _channel_cb: Callable
var _yaw := 0.0
var _intent := {}
var _hand_attach: BoneAttachment3D
var _flight_trail: MeshInstance3D
var _weapon_trail: WeaponTrail
var _treasure_halo: Node3D
var _fly_vel := Vector3.ZERO
var auto_nav_active := false
var auto_nav_target := Vector3.ZERO
var auto_nav_label := ""
var tribulation_shield_t := 0.0  # 渡劫护心丹减伤倒计时
var model_scale := 1.0


func _sfx(id: String, jitter := 0.08, vol_db := 0.0) -> void:
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx(id, jitter, vol_db)


func _ready() -> void:
	add_to_group("fighters")
	collision_layer = 2
	collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35 * maxf(1.0, model_scale * 0.9)
	cap.height = 1.75 * maxf(1.0, model_scale * 0.95)
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)
	visual = Node3D.new()
	visual.name = "Visual"
	if absf(model_scale - 1.0) > 0.01:
		visual.scale = Vector3.ONE * model_scale
	add_child(visual)
	model = ModelLib.spawn(model_name)
	visual.add_child(model)
	if tint != Color(1, 1, 1, 1):
		Toon.set_instance_param(model, "tint_color", tint)
	anim = ProcAnim.new()
	add_child(anim)
	anim.setup(model)
	attach_weapon_to_hand()
	if is_player:
		apply_treasure_visuals()
	if show_tag and not is_player:
		tag = Label3D.new()
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position.y = 2.25 * maxf(1.0, model_scale)
		tag.font_size = 40
		tag.pixel_size = 0.004
		tag.outline_size = 10
		tag.no_depth_test = false
		add_child(tag)
	home = global_position
	_yaw = rotation.y
	rotation.y = 0.0
	visual.rotation.y = _yaw
	refresh_tag()


func attach_weapon_to_hand() -> void:
	if _flight_trail and is_instance_valid(_flight_trail):
		_flight_trail.queue_free()
		_flight_trail = null
	if weapon_name == "":
		return
	if weapon == null:
		weapon = ModelLib.spawn(weapon_name)
	if weapon.get_parent():
		weapon.get_parent().remove_child(weapon)
	# 挂接动态剑光拖尾 Ribbon Trail
	if _weapon_trail == null or not is_instance_valid(_weapon_trail):
		_weapon_trail = WeaponTrail.new()
		_weapon_trail.set_trail_color(SkillBook.color_for(skill_set))
		weapon.add_child(_weapon_trail)
	else:
		_weapon_trail.set_trail_color(SkillBook.color_for(skill_set))
	# 优先通过 Skeleton3D 的 BoneAttachment3D 实时绑定到 HandR 骨骼！
	if anim and anim.skeleton and anim.skeleton.find_bone("HandR") >= 0:
		if _hand_attach == null or not is_instance_valid(_hand_attach):
			_hand_attach = BoneAttachment3D.new()
			_hand_attach.name = "HandRAttach"
			_hand_attach.bone_name = "HandR"
			anim.skeleton.add_child(_hand_attach)
		_hand_attach.add_child(weapon)
		weapon.transform = Transform3D(Basis(Vector3.BACK, PI), Vector3(0.0, 0.075, 0.0))
		if is_player:
			apply_treasure_visuals()
		return
	var hand := model.find_child("HandR", true, false) as Node3D
	if hand:
		hand.add_child(weapon)
		weapon.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	else:
		visual.add_child(weapon)
	if is_player:
		apply_treasure_visuals()


## 本命法宝外观与灵环变化：随佩戴宝器品阶 (0..6) 与祭炼等级 (+0..+5) 改变武器光华与身后悬浮法环！
func apply_treasure_visuals() -> void:
	if _treasure_halo and is_instance_valid(_treasure_halo):
		_treasure_halo.queue_free()
		_treasure_halo = null
	var tid := GameState.equipped_treasure
	if tid == "" or not CodexData.TREASURES.has(tid):
		if weapon and is_instance_valid(weapon):
			Toon.set_instance_param(weapon, "tint_color", Color(1, 1, 1, 1))
		if _weapon_trail and is_instance_valid(_weapon_trail):
			_weapon_trail.set_trail_color(SkillBook.color_for(skill_set))
		return
	var tr: Dictionary = CodexData.TREASURES[tid]
	var tier := int(tr.get("tier", 0))
	var ref_lv := int(GameState.treasure_refine.get(tid, 0))
	var col := CodexData.tier_color(tier)
	if weapon and is_instance_valid(weapon):
		var blend := Color(1, 1, 1).lerp(col, clampf(0.22 + tier * 0.08 + ref_lv * 0.06, 0.0, 0.78))
		Toon.set_instance_param(weapon, "tint_color", blend)
		var sc := 1.0 + ref_lv * 0.045 + tier * 0.02
		if state != S.FLYING:
			weapon.scale = Vector3.ONE * sc
	if _weapon_trail and is_instance_valid(_weapon_trail):
		_weapon_trail.set_trail_color(Color(col.r, col.g, col.b, 0.90))
	# 高品阶(玄阶及以上)或祭炼 ≥ +2 在背后生成旋转本命法宝灵环
	if tier >= 2 or ref_lv >= 2:
		var halo := Node3D.new()
		halo.name = "TreasureHalo"
		halo.position = Vector3(0.0, 1.32, -0.34)
		var ring_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		var rad := 0.36 + minf(0.28, tier * 0.04 + ref_lv * 0.025)
		torus.inner_radius = rad - 0.024
		torus.outer_radius = rad
		torus.rings = 24
		torus.ring_segments = 6
		ring_mi.mesh = torus
		ring_mi.rotation.x = PI * 0.5
		ring_mi.material_override = Fx.glow_mat(Color(col.r, col.g, col.b, 0.72))
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.add_child(ring_mi)
		# 灵珠伴飞（按品阶/强化增加数量，最多 4 颗）
		var orbs := mini(4, 1 + int((tier + ref_lv) / 2))
		for k in orbs:
			var ang := TAU * float(k) / float(orbs)
			var orb := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.055
			sm.height = 0.11
			orb.mesh = sm
			orb.material_override = Fx.glow_mat(col.lightened(0.2))
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.position = Vector3(cos(ang) * rad, sin(ang) * rad, 0.0)
			halo.add_child(orb)
		visual.add_child(halo)
		_treasure_halo = halo


func setup_stats(s: Dictionary) -> void:
	max_hp = s.get("hp", max_hp)
	max_qi = s.get("qi", max_qi)
	atk = s.get("atk", atk)
	def = s.get("def", def)
	hp = max_hp
	qi = max_qi
	stamina = max_stamina
	poise = max_poise


func refresh_tag() -> void:
	if tag == null:
		return
	var demonic_title := skill_set == "demon"
	tag.text = "%s\n%s" % [display_name, RealmData.full_name(realm_idx, stage, demonic_title)]
	tag.modulate = Color(1.0, 0.55, 0.55) if Fighter.teams_hostile(team, "player") else Color(0.85, 0.95, 1.0)


func is_alive() -> bool:
	return state != S.DEAD and state != S.SOUL_OUT


func is_hostile(o: Fighter) -> bool:
	return o != self and Fighter.teams_hostile(team, o.team)


## 阵营关系：player（玩家）/ demon（魔修 NPC）/ zheng（正道 NPC）/ rival（切磋对手、心魔）/ neutral（不可攻击）
static func teams_hostile(a: String, b: String) -> bool:
	if a == b or a == "neutral" or b == "neutral":
		return false
	var pair := [a, b]
	pair.sort()
	var key := "%s|%s" % pair
	match key:
		"demon|player", "demon|zheng", "player|rival":
			return true
		"player|zheng":
			return GameState.demonic  # 正道只追杀魔修玩家
		"demon|rival", "rival|zheng":
			return false
	return false


func forward() -> Vector3:
	return Vector3(sin(_yaw), 0, cos(_yaw))


func face_dir(dir: Vector3, instant := false) -> void:
	dir.y = 0
	if dir.length() < 0.01:
		return
	var y := atan2(dir.x, dir.z)
	if instant:
		_yaw = y
	else:
		_yaw = lerp_angle(_yaw, y, 0.35)
	visual.rotation.y = _yaw


func face_target_instant() -> void:
	if target and is_instance_valid(target):
		face_dir(target.global_position - global_position, true)


# ============================================================
# 主循环
# ============================================================
func _physics_process(delta: float) -> void:
	for i in 3:
		cooldowns[i] = maxf(0.0, cooldowns[i] - delta)
	invuln = maxf(0.0, invuln - delta)
	combo_timer = maxf(0.0, combo_timer - delta)
	tribulation_shield_t = maxf(0.0, tribulation_shield_t - delta)
	_since_hit += delta
	_since_stamina += delta
	if _treasure_halo and is_instance_valid(_treasure_halo):
		_treasure_halo.rotate_z(1.4 * delta)
	if _weapon_trail and is_instance_valid(_weapon_trail):
		_weapon_trail.active = (state == S.ACTION or state == S.FLYING)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		Toon.set_instance_param(model, "hit_flash", _flash)
	_regen(delta)
	if target and (not is_instance_valid(target) or target.state == S.DEAD):
		target = null

	_intent = {}
	if brain and state != S.DEAD and state != S.SCRIPTED:
		_intent = brain.think(self, delta)

	var move := Vector3.ZERO
	match state:
		S.FREE:
			move = _state_free(delta)
		S.ACTION:
			_state_action(delta)
		S.DODGE:
			_action_t += delta
			if _action_t >= _action_len:
				state = S.FREE
		S.BLOCK:
			block_time += delta
			anim.pose = "block"
			var m: Vector3 = _intent.get("move", Vector3.ZERO)
			move = m * 1.8
			if target:
				face_dir(target.global_position - global_position)
			if not _intent.get("block", false):
				anim.pose = "idle"
				state = S.FREE
		S.STAGGER:
			_stagger_t -= delta
			if _stagger_t <= 0.0:
				state = S.FREE
				poise = max_poise
		S.SOUL_OUT:
			soul_timer -= delta
			if soul_timer <= 0.0:
				die()
		S.MEDITATE:
			anim.pose = "meditate"
			var mv: Vector3 = _intent.get("move", Vector3.ZERO)
			if mv.length() > 0.1 or _intent.get("attack", false):
				stop_meditate()
		S.CHANNEL:
			_state_channel(delta)
		S.FLYING:
			_state_flying(delta)
			return

	# 冲刺 / 击退
	var horiz := move
	if _dash_time > 0.0:
		_dash_time -= delta
		horiz += _dash_vel
		if not _dash_params.is_empty():
			_dash_sweep()
	_knock = _knock.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
	horiz += _knock
	velocity.x = horiz.x
	velocity.z = horiz.z
	if state != S.SCRIPTED:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		elif velocity.y < 0.0:
			velocity.y = -0.5
		move_and_slide()
	if global_position.y < -60.0:
		global_position = home + Vector3(0, 2, 0)
		velocity = Vector3.ZERO

	anim.speed = clampf(Vector2(move.x, move.z).length() / walk_speed, 0.0, 1.0)
	anim.airborne = not is_on_floor() and state != S.SCRIPTED and state != S.MEDITATE


func is_flying() -> bool:
	return state == S.FLYING


func set_auto_nav(target_pos: Vector3, label := "") -> void:
	auto_nav_target = target_pos
	auto_nav_label = label
	auto_nav_active = true


func cancel_auto_nav() -> void:
	auto_nav_active = false
	auto_nav_label = ""


func start_flight() -> bool:
	if state != S.FREE:
		return false
	state = S.FLYING
	target = null
	_fly_vel = Vector3(0.0, 6.0, 0.0)
	anim.stop_action()
	anim.pose = "fly"
	_sfx("fly_start", 0.06)
	if weapon:
		if weapon.get_parent():
			weapon.get_parent().remove_child(weapon)
		visual.add_child(weapon)
		weapon.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.85), Vector3(0, 0.06, -0.25))
	if _flight_trail == null or not is_instance_valid(_flight_trail):
		var tr := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.10, 0.025, 3.6)
		tr.mesh = tm
		tr.material_override = Fx.glow_mat(Color(0.55, 0.92, 1.0, 0.65) if skill_set != "demon" else Color(0.84, 0.35, 1.0, 0.65))
		tr.position = Vector3(0.0, 0.06, -2.5)
		visual.add_child(tr)
		_flight_trail = tr
	global_position.y += 1.8
	Fx.ring(global_position, Color(0.55, 0.92, 1.0) if skill_set != "demon" else Color(0.84, 0.35, 1.0), 4.2, 0.55)
	return true


func stop_flight() -> void:
	if state != S.FLYING:
		return
	cancel_auto_nav()
	state = S.FREE
	_fly_vel = Vector3.ZERO
	velocity = Vector3.ZERO
	anim.pose = "idle"
	if model:
		model.rotation.z = 0.0
	attach_weapon_to_hand()


func _state_flying(delta: float) -> void:
	anim.pose = "fly"
	anim.airborne = false
	anim.speed = 0.0
	var mv: Vector3 = _intent.get("move", Vector3.ZERO)
	var vy := 0.0
	if _intent.get("jump_hold", false):
		vy += 1.0
	if _intent.get("descend_hold", false):
		vy -= 1.0
	# 玩家手动输入立刻接管自动导航
	if auto_nav_active and (mv.length() > 0.15 or absf(vy) > 0.1):
		cancel_auto_nav()
		if is_player:
			GameState.say("已切换手动御剑控制", Color(0.75, 0.88, 0.96))
	var boost := bool(_intent.get("boost_hold", false))
	var spd := 84.0 if boost else 42.0
	var dir := Vector3(mv.x, vy * 0.85, mv.z)
	if auto_nav_active:
		var flat_to := Vector3(auto_nav_target.x - global_position.x, 0.0, auto_nav_target.z - global_position.z)
		var dist := flat_to.length()
		if dist < 12.0:
			var label_copy := auto_nav_label
			cancel_auto_nav()
			global_position.x = auto_nav_target.x
			global_position.z = auto_nav_target.z
			global_position.y = maxf(auto_nav_target.y + 1.2, global_position.y - 6.0)
			stop_flight()
			if is_player and label_copy != "":
				GameState.say("御剑抵达【%s】！" % label_copy, Color(0.58, 0.96, 0.72))
			return
		var cruise_y := maxf(auto_nav_target.y + 28.0, 34.0)
		var dy := clampf((cruise_y - global_position.y) * 0.14, -0.7, 0.9)
		dir = Vector3(flat_to.x / dist, dy, flat_to.z / dist)
		spd = 76.0
	var goal_vel := dir.normalized() * spd if dir.length() > 0.08 else Vector3.ZERO
	_fly_vel = _fly_vel.lerp(goal_vel, 1.0 - exp(-4.8 * delta))
	velocity = _fly_vel
	move_and_slide()
	var lim := TerrainGen.HALF - 10.0
	global_position.x = clampf(global_position.x, -lim, lim)
	global_position.z = clampf(global_position.z, -lim, lim)
	global_position.y = clampf(global_position.y, -40.0, 260.0)
	var flat := Vector3(_fly_vel.x, 0.0, _fly_vel.z)
	if flat.length() > 1.2:
		face_dir(flat)
	if model:
		var bank := clampf(-mv.cross(forward()).y * 0.35, -0.32, 0.32) if mv.length() > 0.1 else 0.0
		model.rotation.z = lerpf(model.rotation.z, bank, 1.0 - exp(-5.0 * delta))
	# 俯冲触地时自动丝滑降落
	if is_on_floor() and vy < -0.1:
		stop_flight()


func _regen(delta: float) -> void:
	if state == S.DEAD or state == S.SOUL_OUT:
		return
	var in_combat := _since_hit < 5.0
	qi = minf(max_qi, qi + (3.0 if in_combat else 10.0) * delta)
	if _since_stamina > 0.6 and state != S.BLOCK:
		stamina = minf(max_stamina, stamina + 35.0 * delta)
	if _since_hit > 2.5 and state != S.STAGGER:
		poise = minf(max_poise, poise + 40.0 * delta)
	if not in_combat and not is_player:
		hp = minf(max_hp, hp + max_hp * 0.05 * delta)


func _state_free(_delta: float) -> Vector3:
	if anim.pose != "idle" and anim.pose != "fly":
		anim.pose = "idle"
	var move: Vector3 = _intent.get("move", Vector3.ZERO)
	if auto_nav_active and move.length() > 0.15:
		cancel_auto_nav()
	var speed := walk_speed * (1.0 if _intent.get("run", true) else 0.45)
	var mv := move * speed
	var face = _intent.get("face", null)
	if face is Vector3:
		face_dir(face)
	elif move.length() > 0.1:
		face_dir(move)
	if _intent.get("jump", false) and is_on_floor():
		velocity.y = 8.0
		anim.play("jump", 0.5)
	if _intent.get("dodge", false):
		start_dodge(move if move.length() > 0.1 else -forward())
	elif _intent.get("block", false):
		state = S.BLOCK
		block_time = 0.0
	elif _intent.get("attack", false):
		start_attack()
	elif int(_intent.get("skill", -1)) >= 0:
		use_skill(int(_intent["skill"]))
	return mv


func _state_action(delta: float) -> void:
	_action_t += delta
	for ev in _timeline:
		if not ev[2] and _action_t >= ev[0]:
			ev[2] = true
			ev[1].call()
	var all_done := true
	for ev in _timeline:
		if not ev[2]:
			all_done = false
	cancelable = all_done and _action_t > _action_len * 0.6
	if _intent.get("attack", false) and _action_kind == "attack" and _action_t > _action_len * 0.35:
		buffered_attack = true
	if cancelable and _intent.get("dodge", false):
		var mv: Vector3 = _intent.get("move", Vector3.ZERO)
		start_dodge(mv if mv.length() > 0.1 else -forward())
		return
	if _action_t >= _action_len:
		state = S.FREE
		_timeline.clear()
		if _action_kind == "attack":
			combo_timer = 0.5
			if buffered_attack:
				buffered_attack = false
				start_attack()


func _state_channel(delta: float) -> void:
	anim.pose = "channel"
	_channel_t += delta
	if _channel_target == null or not is_instance_valid(_channel_target) or _channel_target.state != S.SOUL_OUT:
		cancel_channel()
		return
	face_dir(_channel_target.global_position - global_position)
	if fmod(_channel_t, 0.25) < delta:
		Fx.soul_stream(_channel_target.global_position, self, Color(0.75, 0.45, 1.0), 1)
	if _channel_t >= _channel_len:
		state = S.FREE
		anim.pose = "idle"
		var cb := _channel_cb
		var tgt := _channel_target
		_channel_target = null
		if cb.is_valid():
			cb.call(tgt)


# ============================================================
# 动作
# ============================================================
func begin_action(kind: String, anim_name: String, length: float, events: Array, lock_face := true) -> void:
	state = S.ACTION
	action_serial += 1
	_action_kind = kind
	_action_t = 0.0
	_action_len = length
	_timeline = []
	for e in events:
		_timeline.append([e[0], e[1], false])
	cancelable = false
	anim.pose = "idle"
	anim.play(anim_name, length)
	if lock_face and target and global_position.distance_to(target.global_position) < 12.0:
		face_target_instant()
	else:
		var mv: Vector3 = _intent.get("move", Vector3.ZERO)
		if mv.length() > 0.1:
			face_dir(mv, true)
	action_started.emit(self, kind)


func start_attack() -> void:
	if combo_timer <= 0.0:
		combo = 0
	var defs := SkillBook.combo_for(skill_set)
	var step := combo % defs.size()
	var d: Dictionary = defs[step]
	combo = (combo + 1) % defs.size()
	var color := SkillBook.color_for(skill_set)
	var sfx_id := "sword_%d" % (step + 1)
	var do_lunge := func():
		_sfx(sfx_id, 0.1)
		lunge(d.get("lunge", 3.5), 0.14)
	var do_hit := func():
		Fx.slash_arc(visual, color, d["roll"], d["range"] * 0.95)
		hit_arc(d["range"], d["angle"], d["mult"], d["poise"], 2.5)
	begin_action("attack", d["anim"], d["len"], [[0.02, do_lunge], [d["hit"], do_hit]])


func lunge(speed: float, time: float) -> void:
	_dash_vel = forward() * speed
	_dash_time = time
	_dash_params = {}


func start_dodge(dir: Vector3) -> void:
	if stamina < 22.0:
		if is_player:
			GameState.say("身法不足", Color(1, 0.7, 0.5))
		return
	stamina -= 22.0
	_since_stamina = 0.0
	dir.y = 0
	dir = dir.normalized()
	state = S.DODGE
	_action_t = 0.0
	_action_len = 0.34
	invuln = 0.32
	_dash_vel = dir * 15.5
	_dash_time = 0.26
	_dash_params = {}
	face_dir(dir, true)
	anim.play("dodge", 0.4)
	_sfx("dodge_wind", 0.1)
	Fx.burst(global_position + Vector3(0, 0.3, 0), Color(0.85, 0.95, 1.0, 0.5), 0.6, 0.2)


func dash_attack(speed: float, time: float, params: Dictionary) -> void:
	_dash_vel = forward() * speed
	_dash_time = time
	_dash_hit = {}
	_dash_params = params


func _dash_sweep() -> void:
	for f in get_tree().get_nodes_in_group("fighters"):
		var o := f as Fighter
		if o == null or _dash_hit.has(o) or not is_hostile(o) or not o.is_alive():
			continue
		if o.global_position.distance_to(global_position) < 1.8:
			_dash_hit[o] = true
			o.take_hit(self, _dash_params["mult"], _dash_params["poise"], forward(), 6.0)
			Fx.burst(o.global_position + Vector3(0, 1.1, 0), _dash_params.get("color", Color.WHITE), 0.9)


func use_skill(i: int) -> bool:
	var defs := SkillBook.skills_for(skill_set)
	if i < 0 or i >= defs.size():
		return false
	var d: Dictionary = defs[i]
	if cooldowns[i] > 0.0:
		return false
	var qi_cost: float = d.get("qi", 0.0)
	var hp_cost: float = d.get("hp_pct", 0.0) * max_hp
	if qi < qi_cost:
		if is_player:
			GameState.say("真元不足", Color(0.6, 0.8, 1.0))
		return false
	if hp_cost > 0.0 and hp <= hp_cost + 1.0:
		return false
	qi -= qi_cost
	hp -= hp_cost
	cooldowns[i] = d["cd"]
	SkillBook.execute(self, d["id"])
	return true


func start_meditate() -> void:
	if state != S.FREE:
		return
	state = S.MEDITATE
	anim.pose = "meditate"
	if is_player:
		GameState.meditating = true


func stop_meditate() -> void:
	if state == S.MEDITATE:
		state = S.FREE
	anim.pose = "idle"
	if is_player:
		GameState.meditating = false


func start_channel(tgt: Fighter, length: float, cb: Callable) -> void:
	state = S.CHANNEL
	_channel_t = 0.0
	_channel_len = length
	_channel_target = tgt
	if tgt and tgt.state == S.SOUL_OUT:
		tgt.soul_timer = maxf(tgt.soul_timer, length + 0.6)
	_channel_cb = cb
	anim.pose = "channel"


func cancel_channel() -> void:
	if state == S.CHANNEL:
		state = S.FREE
	_channel_target = null
	anim.pose = "idle"


# ============================================================
# 命中与受击
# ============================================================
func hostiles_in_arc(range_m: float, angle_deg: float) -> Array:
	var out := []
	var fwd := forward()
	for f in get_tree().get_nodes_in_group("fighters"):
		var o := f as Fighter
		if o == null or not is_hostile(o) or not o.is_alive():
			continue
		var to := o.global_position - global_position
		to.y = 0
		var dist := to.length()
		if dist > range_m + 0.35:
			continue
		if dist > 0.5 and rad_to_deg(fwd.angle_to(to.normalized())) > angle_deg * 0.5:
			continue
		if absf(o.global_position.y - global_position.y) > 2.5:
			continue
		out.append(o)
	return out


func hostiles_in_radius(center: Vector3, radius: float) -> Array:
	var out := []
	for f in get_tree().get_nodes_in_group("fighters"):
		var o := f as Fighter
		if o and is_hostile(o) and o.is_alive() and o.global_position.distance_to(center) <= radius:
			out.append(o)
	return out


func hit_arc(range_m: float, angle_deg: float, mult: float, poise_dmg: float, kb: float) -> int:
	var n := 0
	for o in hostiles_in_arc(range_m, angle_deg):
		if o.take_hit(self, mult, poise_dmg, (o.global_position - global_position).normalized(), kb):
			n += 1
	return n


func calc_damage(attacker: Fighter, mult: float) -> float:
	var base := attacker.atk * mult
	var reduction := def / (def + attacker.atk * 3.0)
	var supp := RealmData.suppression(attacker.realm_idx, realm_idx)
	return maxf(1.0, base * (1.0 - reduction) * supp * randf_range(0.92, 1.08))


## 实景天雷渡劫受击（支持闪避无敌帧躲雷、格挡运功抗雷、渡劫护心丹减伤 55%）
func take_tribulation_hit(raw_dmg: float) -> String:
	if not is_alive():
		return "dead"
	if invuln > 0.0:
		Fx.damage_number(global_position + Vector3(0, 2.3, 0), "完美闪雷！", Color(0.55, 0.96, 1.0), true)
		_sfx("dodge_wind", 0.05)
		return "dodged"
	var dmg := raw_dmg
	var tag_txt := "天雷轰顶！"
	if state == S.BLOCK:
		dmg *= 0.42
		tag_txt = "运功抗雷"
		_sfx("parry_clang", 0.06)
	if tribulation_shield_t > 0.0:
		dmg *= 0.45
		tag_txt = "护心丹挡雷"
	hp = maxf(0.0, hp - dmg)
	_flash = 1.0
	_since_hit = 0.0
	Fx.damage_number(global_position + Vector3(0, 2.2, 0), "%s -%d" % [tag_txt, int(dmg)], Color(1.0, 0.72, 0.35), true)
	Fx.camera_shake(0.45, 0.35)
	Fx.hitstop(0.06, 0.15)
	if hp <= 0.0:
		_on_zero_hp(self)
		return "failed"
	return "survived"


func take_hit(attacker: Fighter, mult: float, poise_dmg: float, kb_dir: Vector3, kb_force: float) -> bool:
	if not is_alive():
		return false
	if invuln > 0.0:
		Fx.damage_number(global_position + Vector3(0, 2.0, 0), "闪", Color(0.8, 0.95, 1.0))
		return false
	last_attacker = attacker
	if brain and brain.has_method("on_hit"):
		brain.on_hit(self, attacker)
	var dmg := calc_damage(attacker, mult)
	var to_att := attacker.global_position - global_position
	to_att.y = 0
	var facing := forward().dot(to_att.normalized()) > 0.25
	if state == S.BLOCK and facing:
		if block_time < 0.24:
			# 精准格挡 → 弹反！强化火花 + 顿帧 + 震屏 + 金铁交鸣
			Fx.parry_spark(global_position + Vector3(0, 1.25, 0) + forward() * 0.65)
			Fx.damage_number(global_position + Vector3(0, 2.2, 0), "弹反！", Color(1.0, 0.88, 0.32), true)
			_sfx("parry_clang", 0.06, 2.0)
			if is_player or attacker.is_player:
				Fx.hitstop(0.07, 0.10)
				Fx.camera_shake(0.32, 0.22)
			attacker.get_parried()
			return false
		dmg *= 0.25
		stamina -= 10.0 + poise_dmg * 0.4
		_since_stamina = 0.0
		_sfx("parry_clang", 0.15, -4.0)
		Fx.burst(global_position + Vector3(0, 1.2, 0) + forward() * 0.5, Color(0.8, 0.9, 1.0), 0.7)
		if stamina <= 0.0:
			stamina = 0.0
			stagger(1.3, "架势崩溃")
	else:
		poise -= poise_dmg
		if state == S.MEDITATE:
			stop_meditate()
		if state == S.CHANNEL:
			cancel_channel()
		if state == S.FLYING:
			stop_flight()
	hp -= dmg
	_since_hit = 0.0
	attacker._since_hit = 0.0
	_flash = 1.0
	_knock = kb_dir.normalized() * kb_force
	_knock.y = 0
	var is_heavy := mult >= 1.5
	_sfx("hit_heavy" if is_heavy else "hit_light", 0.1)
	if is_player or attacker.is_player:
		if is_heavy:
			Fx.hitstop(0.05, 0.14)
			Fx.camera_shake(0.24, 0.18)
		else:
			Fx.camera_shake(0.10, 0.10)
	var col := Color(1, 1, 1) if not is_player else Color(1.0, 0.45, 0.4)
	Fx.damage_number(global_position + Vector3(0, 2.0, 0), str(int(dmg)), col, is_heavy)
	if spar and hp <= max_hp * 0.1:
		hp = max_hp * 0.1
		state = S.STAGGER
		_stagger_t = 2.5
		anim.play("stagger", 0.8)
		defeated.emit(self, attacker)
		return true
	if hp <= 0.0:
		hp = 0.0
		_on_zero_hp(attacker)
		return true
	if poise <= 0.0 and state != S.STAGGER:
		stagger(1.2, "破防")
		if is_player or attacker.is_player:
			Fx.hitstop(0.06, 0.12)
			Fx.camera_shake(0.28, 0.2)
	elif state == S.FREE or state == S.BLOCK:
		anim.play("flinch", 0.25)
	return true


func get_parried() -> void:
	stagger(1.4, "")
	anim.play("parried", 0.7)


func stagger(time: float, label: String) -> void:
	state = S.STAGGER
	_stagger_t = time
	_timeline.clear()
	_dash_time = 0.0
	anim.pose = "idle"
	anim.play("stagger", minf(time, 0.9))
	if label != "":
		Fx.damage_number(global_position + Vector3(0, 2.5, 0), label, Color(1.0, 0.75, 0.3), true)


func _on_zero_hp(killer: Fighter) -> void:
	_timeline.clear()
	_dash_time = 0.0
	defeated.emit(self, killer)
	if soul_out_on_defeat:
		enter_soul_out()
	else:
		die()


func enter_soul_out() -> void:
	state = S.SOUL_OUT
	soul_timer = SOUL_OUT_TIME
	anim.stop_action()
	anim.pose = "kneel"
	velocity = Vector3.ZERO


func die() -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	anim.stop_action()
	anim.pose = "dead"
	collision_layer = 0
	died.emit(self)
	if not is_player:
		var tw := create_tween()
		tw.tween_interval(2.5)
		tw.tween_property(visual, "scale", Vector3(1, 0.01, 1), 0.5)
		tw.tween_callback(queue_free)


func revive(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	hp = max_hp
	qi = max_qi
	stamina = max_stamina
	poise = max_poise
	state = S.FREE
	collision_layer = 2
	anim.pose = "idle"
	visual.scale = Vector3.ONE
