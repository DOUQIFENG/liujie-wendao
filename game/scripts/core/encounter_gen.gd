class_name EncounterGen
extends RefCounted
## 非线性动态机缘与奇遇引擎（数百种组合走向）：
## 结合界域、出身命格、玩家抉择与随机权重，动态生成野外奇遇、古修遗骸、高人指点、
## 黑市淘宝、残碑参悟与魔道诱惑——彻底告别固定死剧情！

const SITE_TYPES := [
	{"id": "corpse",  "title": "古修遗骸", "prompt": "F 探查古修遗骸",
	 "intro": "荒野乱石间斜倚着一具早已风化的修士骸骨，枯指间仍紧攥着一枚黯淡储物戒与半卷残帛……"},
	{"id": "stele",   "title": "太古残碑", "prompt": "F 参悟太古残碑",
	 "intro": "半截断碑深埋土中，碑面剑痕与篆文隐隐流转着微弱灵光，仿佛在等待有缘人驻足。"},
	{"id": "grotto",  "title": "隐秘灵窟", "prompt": "F 探入隐秘灵窟",
	 "intro": "藤蔓掩映的岩壁裂开一道窄缝，隐约可见深处石台供奉着一件被尘封的器物，四周似有残阵守护。"},
	{"id": "meteor",  "title": "天外星匣", "prompt": "F 查探天外星匣",
	 "intro": "一枚炽热未消的玄铁残匣坠落于此，匣身刻满六界古篆，正发出阵阵奇异鸣响。"},
	{"id": "whisper", "title": "幽暗魔隙", "prompt": "F 倾听裂缝低语",
	 "intro": "大地裂开一道幽紫细缝，一缕沙哑低语钻入识海：“凡躯苦短……若愿以一念换通天速成之法，可敢一试？”"},
	{"id": "hermit",  "title": "偶遇奇人", "prompt": "F 与奇人攀谈",
	 "intro": "一位衣衫褴褛、腰悬酒葫芦的怪客正闭目独坐，忽睁开双眸上下打量着你：“小子，你我倒是有几分缘法。”"},
	{"id": "shrine",  "title": "荒废古龛", "prompt": "F 拜谒荒废古龛",
	 "intro": "一座不知何年遗留的残破石龛，香炉早已冰冷，龛座暗格却透出一丝若有若无的灵韵。"},
	{"id": "peddler", "title": "云游奇货客", "prompt": "F 看看奇货地摊",
	 "intro": "一名戴着斗笠的神秘游商在荒野摆开几枚灰扑扑的玉简与锈迹斑斑的古器：“只卖有缘人，30灵石淘一件，生死由命。”"},
]

const REALM_TIER_CAP := {
	"qingyun": [0, 2],
	"luoxia":  [1, 3],
	"yaojie":  [1, 3],
	"mingjie": [2, 4],
	"mojie":   [2, 4],
	"xianjie": [3, 5],
	"shenjie": [4, 6],
}


static func pick_site(rng: RandomNumberGenerator) -> Dictionary:
	return SITE_TYPES[rng.randi() % SITE_TYPES.size()]


static func grant_random_loot(region_id: String, prefer := "any", bonus_tier := 0) -> String:
	var cap: Array = REALM_TIER_CAP.get(region_id, [0, 2])
	var min_t := clampi(int(cap[0]), 0, 6)
	var max_t := clampi(int(cap[1]) + bonus_tier, min_t, 6)
	var gs := GameState
	if gs.origin == "urchin" and randf() < 0.3:
		max_t = mini(6, max_t + 1)

	var kind := prefer
	if kind == "any":
		var roll := randf()
		if gs.equipped_xinfa == "" and roll < 0.58:
			kind = "xinfa"
		elif roll < 0.36:
			kind = "xinfa"
		elif roll < 0.68:
			kind = "gongfa"
		else:
			kind = "treasure"

	if kind == "xinfa":
		var pool := CodexData.xinfas_by_max_tier(max_t, min_t)
		var unseen := []
		for id in pool:
			if not gs.owned_xinfas.has(id):
				unseen.append(id)
		var chosen: String = unseen[randi() % unseen.size()] if not unseen.is_empty() else pool[randi() % pool.size()]
		var is_new := gs.learn_xinfa(chosen)
		var label := CodexData.format_item(CodexData.XINFAS[chosen])
		return ("获得心法 %s！（已在修炼面板可随时装配运功）" % label) if is_new else ("再次得见 %s 残页，化作灵石 +45！" % label)
	elif kind == "gongfa":
		var pool2 := CodexData.gongfas_by_max_tier(max_t, min_t)
		var unseen2 := []
		for id in pool2:
			if not gs.owned_gongfas.has(id):
				unseen2.append(id)
		var chosen2: String = unseen2[randi() % unseen2.size()] if not unseen2.is_empty() else pool2[randi() % pool2.size()]
		var is_new2 := gs.learn_gongfa(chosen2)
		var label2 := CodexData.format_item(CodexData.GONGFAS[chosen2])
		return ("领悟功法 %s！（可在修炼面板装配出战）" % label2) if is_new2 else ("印证旧学 %s，灵石 +45！" % label2)
	else:
		var pool3 := CodexData.treasures_by_max_tier(max_t, min_t)
		var unseen3 := []
		for id in pool3:
			if not gs.owned_treasures.has(id):
				unseen3.append(id)
		var chosen3: String = unseen3[randi() % unseen3.size()] if not unseen3.is_empty() else pool3[randi() % pool3.size()]
		var is_new3 := gs.obtain_treasure(chosen3)
		var label3 := CodexData.format_item(CodexData.TREASURES[chosen3])
		var out3 := ("得获宝器 %s！（可在修炼面板佩戴祭炼）" % label3) if is_new3 else ("寻得同源宝器 %s，化作灵石 +55！" % label3)
		return out3 + _maybe_bonus_pass(region_id)


static func _maybe_bonus_pass(region_id: String) -> String:
	var gs := GameState
	if randf() > 0.22:
		return ""
	var pool := {
		"qingyun": ["luoxia_pass"],
		"luoxia": ["yaojie_pass", "mingjie_pass"],
		"yaojie": ["mojie_pass", "mingjie_pass"],
		"mingjie": ["mojie_pass", "yaojie_pass"],
		"mojie": ["xianjie_pass"],
		"xianjie": ["shenjie_key"],
	}
	if not pool.has(region_id):
		return ""
	for pid in pool[region_id]:
		if not gs.has_pass(str(pid)):
			gs.grant_pass(str(pid))
			return "\n✦ 额外惊奇发现破界令牌：【%s】！" % gs.pass_name(str(pid))
	return ""


## 淘宝盲盒（货郎 / 鬼市 / 九幽黑市通用，支持不同价位与极品爆率）
static func gamble_mystery_box(region_id: String, cost: int, tier_boost := 0) -> Dictionary:
	var gs := GameState
	if gs.lingshi < cost:
		return {"ok": false, "msg": "灵石不足（需要 %d 灵石）。" % cost}
	gs.lingshi -= cost
	var luck := randf()
	if gs.origin == "urchin":
		luck += 0.14  # 坊市孤儿慧眼加成
	if luck < 0.22:
		var back := int(cost * 0.4)
		gs.lingshi += back
		gs.herbs += 1
		return {"ok": true, "msg": "拆开尘封木匣，里面只是些残碎灵砂与一株灵草（聊胜于无，折现 %d 灵石、灵草 +1）。" % back}
	elif luck < 0.72:
		var got := grant_random_loot(region_id, "any", tier_boost)
		return {"ok": true, "msg": "眼光不错！在杂物堆中竟淘到真货——\n%s" % got}
	else:
		var jackpot := grant_random_loot(region_id, "any", tier_boost + 1)
		gs.add_destiny("慧眼识珠")
		return {"ok": true, "msg": "【鸿运当头·大捡漏！】灰扑扑的外壳碎裂，璀璨灵光冲天而起！\n%s" % jackpot}


## 构建多分支奇遇对话选项（返回 {title, body, options}）
static func build_site_dialog(site: Dictionary, region_id: String, hud: Hud, on_consumed: Callable) -> void:
	var gs := GameState
	var sid: String = str(site["id"])
	var title: String = "【奇遇】%s" % str(site["title"])
	var body: String = str(site["intro"])
	var opts := []

	match sid:
		"corpse", "grotto", "meteor":
			opts.append(["谨慎破禁探查", func():
				on_consumed.call()
				var bonus := 1 if (gs.origin == "woodcutter" or gs.origin == "scholar") and randf() < 0.5 else 0
				var msg := grant_random_loot(region_id, "any", bonus)
				gs.lingshi += randi_range(20, 55)
				gs.encounters_done += 1
				hud.show_dialog(title, "你小心避开残余禁制，细细搜寻一番：\n\n%s\n另获灵石若干！" % msg, [["收好机缘"]])])
			opts.append(["暴力强行破开（高回报/可能受伤）", func():
				on_consumed.call()
				gs.encounters_done += 1
				if randf() < 0.62:
					var msg := grant_random_loot(region_id, "any", 1)
					hud.show_dialog(title, "轰然一声禁制崩裂，最深处的珍藏显露出来！\n\n%s" % msg, [["大喜收下"]])
				else:
					gs.apply_soul_injury(90.0)
					var msg := grant_random_loot(region_id, "treasure", 0)
					hud.show_dialog(title, "禁制反噬震伤了你的神魂（魂伤 90 秒），但你仍强行夺出其中宝物：\n\n%s" % msg, [["咬牙撤离"]])])
			opts.append(["恭敬行礼后安葬/祭拜", func():
				on_consumed.call()
				gs.gongde += 8
				gs.encounters_done += 1
				if randf() < 0.65:
					var msg := grant_random_loot(region_id, "xinfa", 0)
					hud.show_dialog(title, "冥冥之中似有一道感激神念涌入识海，功德 +8！\n\n%s" % msg, [["多谢前辈"]])
				else:
					gs.herbs += 2
					gs.lingshi += 35
					hud.show_dialog(title, "你收敛遗骨，暗格自动开启：功德 +8，灵草 +2，灵石 +35。", [["善哉"]])])
		"stele", "shrine":
			opts.append(["凝神静心参悟", func():
				on_consumed.call()
				gs.encounters_done += 1
				var bonus := 1 if gs.origin == "scholar" else 0
				var msg := grant_random_loot(region_id, "xinfa" if randf() < 0.55 else "gongfa", bonus)
				hud.show_dialog(title, "你盘坐良久，碑上古篆仿佛活了过来，在识海化作大道真意：\n\n%s" % msg, [["豁然开朗"]])])
			opts.append(["以灵石供奉求缘（25灵石）", func():
				if gs.lingshi < 25:
					gs.say("灵石不足 25", Color(1, 0.5, 0.4))
					return
				gs.lingshi -= 25
				on_consumed.call()
				gs.encounters_done += 1
				var msg := grant_random_loot(region_id, "any", 1)
				hud.show_dialog(title, "灵石没入石龛，神光大盛，一件尘封传承落入你手：\n\n%s" % msg, [["拜谢机缘"]])])
		"whisper":
			opts.append(["倾听魔念，接纳禁忌传承（业力 +40）", func():
				on_consumed.call()
				gs.encounters_done += 1
				gs.add_karma(40)
				gs.add_destiny("聆听魔音")
				var pool := ["chixue_yangsha", "youming_yinxi", "xuehai_xiuluo", "jiuyou_shitian"]
				var cap: Array = REALM_TIER_CAP.get(region_id, [0, 2])
				var pick: String = str(pool[clampi(int(cap[1]) - 1, 0, pool.size() - 1)])
				gs.learn_xinfa(pick)
				var d: Dictionary = CodexData.XINFAS[pick]
				hud.show_dialog(title, "血色魔纹烙入识海！你获得了魔道心法 %s！\n（若在修炼面板装备运功，进境极快，亦可走上魔修之路。）" % CodexData.format_item(d), [["力量至上"]])])
			opts.append(["紧守道心，斥退魔音", func():
				on_consumed.call()
				gs.encounters_done += 1
				gs.gongde += 10
				gs.heart_demon = maxf(0.0, gs.heart_demon - 15.0)
				gs.lingshi += 30
				hud.show_dialog(title, "你一声清喝震散魔念，道心愈发通透！功德 +10，心魔减轻，灵石 +30。", [["心如明镜"]])])
		"hermit":
			opts.append(["虚心请教大道（有机会拜入世外高人门下！）", func():
				on_consumed.call()
				gs.encounters_done += 1
				if randf() < 0.72:
					gs.add_destiny("奇人指点")
					var msg := grant_random_loot(region_id, "xinfa" if gs.equipped_xinfa == "" else "gongfa", 1)
					hud.show_dialog(title, "怪客抚须大笑：“好一块璞玉！这卷秘法便赠与你了，切莫辱没老夫名声！”\n\n%s" % msg, [["拜谢前辈！"]])
				else:
					gs.lingshi += 45
					gs.pills["juqi"] = gs.pills.get("juqi", 0) + 1
					hud.show_dialog(title, "怪客摇摇头：“你我师徒缘分未到，且拿这枚聚气丹与灵石上路吧。”\n获得 聚气丹×1、灵石 +45。", [["谢过前辈"]])])
			opts.append(["赠与灵草结善缘（消耗 1 灵草）", func():
				if gs.herbs < 1:
					gs.say("身上没有灵草", Color(1, 0.5, 0.4))
					return
				gs.herbs -= 1
				on_consumed.call()
				gs.encounters_done += 1
				var msg := grant_random_loot(region_id, "treasure", 1)
				hud.show_dialog(title, "怪客眼中一亮，顺手解下腰间宝器抛给你：“礼尚往来！”\n\n%s" % msg, [["多谢前辈"]])])
		"peddler":
			opts.append(["花 30 灵石淘宝一件", func():
				var res := gamble_mystery_box(region_id, 30, 0)
				if res["ok"]:
					on_consumed.call()
					gs.encounters_done += 1
				hud.show_dialog(title, res["msg"], [["知道了"]])])
			opts.append(["花 90 灵石赌压箱底秘匣", func():
				var res := gamble_mystery_box(region_id, 90, 1)
				if res["ok"]:
					on_consumed.call()
					gs.encounters_done += 1
				hud.show_dialog(title, res["msg"], [["知道了"]])])

	opts.append(["暂不惊动，离开"])
	hud.show_dialog(title, body, opts)
