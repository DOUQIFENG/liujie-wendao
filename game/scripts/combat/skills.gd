class_name SkillBook
extends RefCounted
## 功法技能表 + 执行逻辑。正道剑修（sword）与魔修噬魂流（demon）两套。
## 玩家与 AI 使用完全相同的技能实现——切磋是真实对打，不是数值比拼。

const COMBOS := {
	"sword": [
		{"anim": "slash1", "len": 0.42, "hit": 0.17, "range": 2.6, "angle": 130.0, "mult": 1.0, "poise": 18.0, "roll": -0.45},
		{"anim": "slash2", "len": 0.42, "hit": 0.16, "range": 2.6, "angle": 140.0, "mult": 1.1, "poise": 18.0, "roll": 0.25},
		{"anim": "slash3", "len": 0.62, "hit": 0.3, "range": 3.0, "angle": 90.0, "mult": 1.6, "poise": 40.0, "roll": 1.45, "lunge": 6.0},
	],
	"demon": [
		{"anim": "slash1", "len": 0.48, "hit": 0.2, "range": 2.8, "angle": 140.0, "mult": 1.1, "poise": 22.0, "roll": -0.6},
		{"anim": "blood_slash", "len": 0.55, "hit": 0.25, "range": 3.0, "angle": 160.0, "mult": 1.25, "poise": 26.0, "roll": 0.5},
		{"anim": "slash3", "len": 0.7, "hit": 0.34, "range": 3.2, "angle": 90.0, "mult": 1.8, "poise": 45.0, "roll": 1.45, "lunge": 6.5},
	],
	"thunder": [
		{"anim": "slash1", "len": 0.44, "hit": 0.18, "range": 2.8, "angle": 135.0, "mult": 0.95, "poise": 20.0, "roll": -0.35},
		{"anim": "slash2", "len": 0.44, "hit": 0.18, "range": 2.9, "angle": 145.0, "mult": 1.1, "poise": 22.0, "roll": 0.35},
		{"anim": "slash3", "len": 0.62, "hit": 0.28, "range": 3.2, "angle": 110.0, "mult": 1.55, "poise": 38.0, "roll": 1.2, "lunge": 5.0},
	],
}

const SKILLS := {
	"sword": [
		{"id": "jianqi", "name": "剑气斩", "qi": 15.0, "cd": 3.0, "desc": "挥出一道剑气，远程伤害"},
		{"id": "yujian", "name": "御剑突刺", "qi": 22.0, "cd": 6.0, "desc": "人剑合一向前突进，大幅削减护体"},
		{"id": "wanjian", "name": "万剑归宗", "qi": 50.0, "cd": 18.0, "desc": "召唤飞剑自天而降，范围连续打击"},
	],
	"thunder": [
		{"id": "leishu", "name": "落雷术", "qi": 16.0, "cd": 3.2, "desc": "召引九霄落雷，精准劈击目标"},
		{"id": "leidun", "name": "护身雷盾", "qi": 22.0, "cd": 7.0, "desc": "雷光震退周身敌人并瞬间恢复护体"},
		{"id": "leiyu", "name": "九天雷狱", "qi": 48.0, "cd": 16.0, "desc": "召唤连环天雷轰击范围敌人"},
	],
	"demon": [
		{"id": "xuesha", "name": "血煞斩", "hp_pct": 0.06, "cd": 3.0, "desc": "以血换伤：消耗自身气血，重斩并吸血"},
		{"id": "shehun", "name": "摄魂爪", "qi": 20.0, "cd": 7.0, "desc": "隔空抓取敌人拉至身前，夺取真元"},
		{"id": "shihun", "name": "噬魂域", "qi": 45.0, "cd": 18.0, "desc": "展开魂域持续吞噬周围敌人，并恢复自身"},
	],
}


static func combo_for(set_name: String) -> Array:
	return COMBOS.get(set_name, COMBOS["sword"])


static func skills_for(set_name: String) -> Array:
	return SKILLS.get(set_name, SKILLS["sword"])


static func color_for(set_name: String) -> Color:
	if set_name == "demon":
		return Color(0.75, 0.25, 0.95)
	if set_name == "thunder":
		return Color(0.72, 0.85, 1.0)
	return Color(0.55, 0.9, 1.0)


static func _thunder_mult(f: Fighter) -> float:
	var p := f.get_parent()
	if p and "weather" in p and p.weather and p.weather.current_weather == "storm":
		return 1.2
	return 1.0


static func _sfx(f: Fighter, id: String, jitter := 0.08, vol_db := 0.0) -> void:
	var am := f.get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx(id, jitter, vol_db)


static func execute(f: Fighter, id: String) -> void:
	match id:
		"jianqi":
			var fire := func():
				_sfx(f, "skill_sword", 0.08)
				Projectile.fire(f, f.forward(), {"speed": 26.0, "range": 20.0, "mult": 1.65, "poise": 26.0, "color": Color(0.55, 0.9, 1.0)})
				if f.is_player:
					Fx.camera_shake(0.14, 0.12)
			f.begin_action("skill", "slash2", 0.45, [[0.16, fire]])
		"yujian":
			var go := func():
				_sfx(f, "fly_start", 0.1)
				f.invuln = 0.18
				f.dash_attack(22.0, 0.32, {"mult": 2.25, "poise": 58.0, "color": Color(0.55, 0.9, 1.0)})
				Fx.slash_arc(f.visual, Color(0.6, 0.95, 1.0), 0.0, 2.4, 1.1, 0.35)
				if f.is_player:
					Fx.camera_shake(0.22, 0.18)
			f.begin_action("skill", "thrust", 0.6, [[0.1, go]])
		"wanjian":
			var center := f.global_position + f.forward() * 5.0
			if f.target and f.global_position.distance_to(f.target.global_position) < 16.0:
				center = f.target.global_position
			var rain := func():
				_sfx(f, "skill_sword", 0.05, 2.0)
				_sword_rain(f, center)
			var ringfx := func(): Fx.ring(center, Color(0.55, 0.9, 1.0), 4.8, 0.8)
			f.begin_action("skill", "cast_big", 1.2, [[0.3, ringfx], [0.6, rain]])
		"leishu":
			var tgt_pos := f.global_position + f.forward() * 6.0
			if f.target and is_instance_valid(f.target) and f.global_position.distance_to(f.target.global_position) < 16.0:
				tgt_pos = f.target.global_position
			var strike := func():
				var tm := _thunder_mult(f)
				_sfx(f, "skill_thunder", 0.08)
				Fx.lightning_bolt(tgt_pos, Color(0.7, 0.86, 1.0), 0.34)
				if f.is_player:
					Fx.camera_shake(0.24, 0.2)
				for o in f.hostiles_in_radius(tgt_pos, 3.0):
					o.take_hit(f, 1.85 * tm, 36.0, (o.global_position - tgt_pos).normalized(), 4.5)
			f.begin_action("skill", "cast_big", 0.55, [[0.22, strike]])
		"leidun":
			var burst_cb := func():
				var tm := _thunder_mult(f)
				_sfx(f, "skill_thunder", 0.1)
				f.poise = f.max_poise
				f.invuln = 0.28
				Fx.ring(f.global_position, Color(0.72, 0.88, 1.0), 4.8, 0.55)
				Fx.burst(f.global_position + Vector3(0, 1.1, 0), Color(0.72, 0.88, 1.0), 1.8, 0.35)
				if f.is_player:
					Fx.camera_shake(0.22, 0.18)
				for o in f.hostiles_in_radius(f.global_position, 4.6):
					o.take_hit(f, 1.25 * tm, 42.0, (o.global_position - f.global_position).normalized(), 9.0)
			f.begin_action("skill", "cast_big", 0.5, [[0.15, burst_cb]])
		"leiyu":
			var center2 := f.global_position + f.forward() * 5.0
			if f.target and is_instance_valid(f.target) and f.global_position.distance_to(f.target.global_position) < 16.0:
				center2 = f.target.global_position
			var storm := func(): _thunder_storm(f, center2)
			var warn := func(): Fx.ring(center2, Color(0.75, 0.88, 1.0), 5.2, 0.8)
			f.begin_action("skill", "cast_big", 1.1, [[0.25, warn], [0.5, storm]])
		"xuesha":
			var slash := func():
				_sfx(f, "skill_demon", 0.08)
				Fx.slash_arc(f.visual, Color(0.92, 0.12, 0.22), 0.4, 3.8, 1.0, 0.32)
				Fx.slash_arc(f.visual, Color(0.65, 0.1, 0.85), -0.3, 3.2, 1.2, 0.32)
				if f.is_player:
					Fx.camera_shake(0.24, 0.18)
				var hp_before := 0.0
				for o in f.hostiles_in_arc(3.5, 160.0):
					hp_before = o.hp
					if o.take_hit(f, 2.1, 40.0, (o.global_position - f.global_position).normalized(), 4.0):
						f.hp = minf(f.max_hp, f.hp + (hp_before - o.hp) * 0.3)
			f.begin_action("skill", "blood_slash", 0.6, [[0.28, slash]])
		"shehun":
			var grab := func():
				_sfx(f, "soul_devour", 0.08)
				var best: Fighter = null
				var bd := 99.0
				for o in f.hostiles_in_arc(9.5, 70.0):
					var d := f.global_position.distance_to(o.global_position)
					if d < bd:
						bd = d
						best = o
				if best == null and f.target and f.target.is_alive() and f.global_position.distance_to(f.target.global_position) < 9.5:
					best = f.target
				if best:
					Fx.soul_stream(best.global_position, f, Color(0.75, 0.4, 1.0), 5)
					if best.take_hit(f, 1.0, 30.0, (f.global_position - best.global_position).normalized(), 14.0):
						var drained := minf(best.qi, 25.0)
						best.qi -= drained
						f.qi = minf(f.max_qi, f.qi + drained)
			f.begin_action("skill", "claw", 0.6, [[0.25, grab]])
		"shihun":
			var events := []
			for i in 6:
				events.append([0.3 + i * 0.4, func(): _soul_domain_tick(f)])
			f.begin_action("skill", "cast_big", 2.7, events, false)


static func _sword_rain(f: Fighter, center: Vector3) -> void:
	var tree := f.get_tree()
	for i in 7:
		var p := center + Vector3(randf_range(-2.8, 2.8), 0, randf_range(-2.8, 2.8))
		if i == 0:
			p = center
		var fall := Fx.sword_drop(p, Color(0.55, 0.9, 1.0))
		var timer := tree.create_timer(fall)
		var land := func():
			if not is_instance_valid(f):
				return
			_sfx(f, "sword_3", 0.14, -3.0)
			for o in f.hostiles_in_radius(p, 1.9):
				o.take_hit(f, 0.75, 14.0, (o.global_position - p).normalized(), 3.0)
		timer.timeout.connect(land)
		if i < 6:
			await tree.create_timer(0.11).timeout
			if not is_instance_valid(f):
				return


static func _soul_domain_tick(f: Fighter) -> void:
	if not is_instance_valid(f):
		return
	_sfx(f, "skill_demon", 0.12, -3.0)
	Fx.ring(f.global_position, Color(0.65, 0.2, 0.9), 5.2, 0.45)
	var total := 0.0
	for o in f.hostiles_in_radius(f.global_position, 5.2):
		var before: float = o.hp
		if o.take_hit(f, 0.45, 10.0, (f.global_position - o.global_position).normalized(), 2.0):
			total += before - o.hp
			Fx.soul_stream(o.global_position, f, Color(0.7, 0.35, 1.0), 1)
	f.hp = minf(f.max_hp, f.hp + total * 0.4)


static func _thunder_storm(f: Fighter, center: Vector3) -> void:
	var tree := f.get_tree()
	var tm := _thunder_mult(f)
	for i in 5:
		if not is_instance_valid(f):
			return
		var p := center + Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0))
		if i == 0:
			p = center
		_sfx(f, "skill_thunder", 0.1, -1.0)
		Fx.lightning_bolt(p, Color(0.75, 0.88, 1.0), 0.38)
		if f.is_player:
			Fx.camera_shake(0.2, 0.15)
		for o in f.hostiles_in_radius(p, 2.6):
			o.take_hit(f, 0.9 * tm, 18.0, (o.global_position - p).normalized(), 3.5)
		if i < 4:
			await tree.create_timer(0.18).timeout
