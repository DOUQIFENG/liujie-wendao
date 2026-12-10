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
}

const SKILLS := {
	"sword": [
		{"id": "jianqi", "name": "剑气斩", "qi": 15.0, "cd": 3.0, "desc": "挥出一道剑气，远程伤害"},
		{"id": "yujian", "name": "御剑突刺", "qi": 22.0, "cd": 6.0, "desc": "人剑合一向前突进，大幅削减护体"},
		{"id": "wanjian", "name": "万剑归宗", "qi": 50.0, "cd": 18.0, "desc": "召唤飞剑自天而降，范围连续打击"},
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
	return Color(0.55, 0.9, 1.0) if set_name == "sword" else Color(0.75, 0.25, 0.95)


static func execute(f: Fighter, id: String) -> void:
	match id:
		"jianqi":
			var fire := func():
				Projectile.fire(f, f.forward(), {"speed": 24.0, "range": 18.0, "mult": 1.6, "poise": 25.0, "color": Color(0.55, 0.9, 1.0)})
			f.begin_action("skill", "slash2", 0.45, [[0.16, fire]])
		"yujian":
			var go := func():
				f.invuln = 0.15
				f.dash_attack(20.0, 0.32, {"mult": 2.2, "poise": 55.0, "color": Color(0.55, 0.9, 1.0)})
				Fx.slash_arc(f.visual, Color(0.6, 0.95, 1.0), 0.0, 2.2, 1.1, 0.35)
			f.begin_action("skill", "thrust", 0.6, [[0.1, go]])
		"wanjian":
			var center := f.global_position + f.forward() * 5.0
			if f.target and f.global_position.distance_to(f.target.global_position) < 16.0:
				center = f.target.global_position
			var rain := func(): _sword_rain(f, center)
			var ringfx := func(): Fx.ring(center, Color(0.55, 0.9, 1.0), 4.5, 0.8)
			f.begin_action("skill", "cast_big", 1.2, [[0.3, ringfx], [0.6, rain]])
		"xuesha":
			var slash := func():
				Fx.slash_arc(f.visual, Color(0.9, 0.12, 0.2), 0.4, 3.6, 1.0, 0.3)
				Fx.slash_arc(f.visual, Color(0.6, 0.1, 0.8), -0.3, 3.0, 1.2, 0.3)
				var hp_before := 0.0
				for o in f.hostiles_in_arc(3.4, 160.0):
					hp_before = o.hp
					if o.take_hit(f, 2.1, 40.0, (o.global_position - f.global_position).normalized(), 4.0):
						f.hp = minf(f.max_hp, f.hp + (hp_before - o.hp) * 0.3)
			f.begin_action("skill", "blood_slash", 0.6, [[0.28, slash]])
		"shehun":
			var grab := func():
				var best: Fighter = null
				var bd := 99.0
				for o in f.hostiles_in_arc(9.0, 70.0):
					var d := f.global_position.distance_to(o.global_position)
					if d < bd:
						bd = d
						best = o
				if best == null and f.target and f.target.is_alive() and f.global_position.distance_to(f.target.global_position) < 9.0:
					best = f.target
				if best:
					Fx.soul_stream(best.global_position, f, Color(0.75, 0.4, 1.0), 4)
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
			for o in f.hostiles_in_radius(p, 1.8):
				o.take_hit(f, 0.75, 14.0, (o.global_position - p).normalized(), 3.0)
		timer.timeout.connect(land)
		if i < 6:
			await tree.create_timer(0.11).timeout
			if not is_instance_valid(f):
				return


static func _soul_domain_tick(f: Fighter) -> void:
	if not is_instance_valid(f):
		return
	Fx.ring(f.global_position, Color(0.65, 0.2, 0.9), 5.0, 0.45)
	var total := 0.0
	for o in f.hostiles_in_radius(f.global_position, 5.0):
		var before: float = o.hp
		if o.take_hit(f, 0.45, 10.0, (f.global_position - o.global_position).normalized(), 2.0):
			total += before - o.hp
			Fx.soul_stream(o.global_position, f, Color(0.7, 0.35, 1.0), 1)
	f.hp = minf(f.max_hp, f.hp + total * 0.4)
