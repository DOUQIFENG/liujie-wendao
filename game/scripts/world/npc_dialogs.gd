class_name NpcDialogs
extends RefCounted
## 非线性开局剧情 + 六界 29 位特色 NPC 交互剧情、收徒考验、黑市淘宝、炼器升阶、功法宝器交易。


## 开局互动剧情（非固定死走向！玩家从普通凡人起步，决定出身与初遇机缘）
static func start_opening_story(region: Node) -> void:
	var hud: Hud = region.hud
	var gs := GameState
	var opts := []
	for oid in ["woodcutter", "scholar", "urchin", "exile"]:
		var od: Dictionary = CodexData.ORIGINS[oid]
		var key: String = oid
		opts.append(["%s" % od["name"], func():
			gs.apply_origin(key)
			_opening_step2(region, od)])
	var intro := "太初神陨，六界分立。你是红尘中一名尚未引气的普通凡人。\n\n天地间并无不劳而获的自动修炼——若想踏入仙途（或堕入魔道），必须寻得一门【心法】，方能主动运功（按 Z 或点击「运功」）汲取天地灵气！\n\n首先，决定你的出身："
	for oid in ["woodcutter", "scholar", "urchin", "exile"]:
		var od: Dictionary = CodexData.ORIGINS[oid]
		intro += "\n· %s：%s" % [od["name"], od["desc"]]
	hud.show_dialog("红尘初启 · 凡人问仙", intro, opts)


static func _opening_step2(region: Node, od: Dictionary) -> void:
	var hud: Hud = region.hud
	var gs := GameState
	var txt := "【出身：%s】\n\n这日黄昏，你在青云山麓撞见两道流光厮杀坠落——一名白衣老者胸口染血，另一名黑衣魔修仓皇遁入落霞大峡谷，尘埃中散落着几件奇物。\n\n一念之差，万千走向由此分岔，你打算：" % od["name"]
	var opts := [
		["暗中搀扶白衣老者，助其脱险", func():
			gs.gongde += 15
			gs.add_destiny("扶危济困")
			gs.learn_xinfa("qingyun_yinqi", true)
			gs.learn_gongfa("qingyun_sandie", true)
			hud.show_dialog("奇缘初结 · 仙门玉简", "白衣老者目光赞许，将一枚温润青玉简按在你掌心：“你虽是凡躯，却有赤子之心。此卷【黄阶·青云引气诀】与【黄阶·青云三叠剑】且收好，按 Z 运功即可引气入体！”\n\n（后续你既可沿山路拜入青云宗，亦可云游六界另寻更高机缘。）", [["踏上仙途"]])],
		["趁乱摸走魔修遗落的血色锦囊", func():
			gs.add_karma(25)
			gs.add_destiny("窃取魔囊")
			gs.learn_xinfa("chixue_yangsha", true)
			gs.learn_gongfa("liegu_mozhao", true)
			gs.lingshi += 40
			hud.show_dialog("暗流涌动 · 血色秘卷", "你悄然拾起血色锦囊，内藏灵石 40 与一卷阴寒残帛——【黄阶·赤血养煞诀】与【黄阶·裂骨魔爪】！\n\n此法修炼迅猛，却隐隐滋生煞气。按 Z 运转心法即可引气；若想彻底入魔，可随时在修炼面板（C）抉择，或前往九幽黑市淘宝！", [["暗自收好"]])],
		["静候二人离去，细细搜刮战场残骸", func():
			gs.add_destiny("乱世拾荒")
			gs.lingshi += 55
			var msg := EncounterGen.grant_random_loot("qingyun", "xinfa", 0)
			var msg2 := EncounterGen.grant_random_loot("qingyun", "treasure", 0)
			hud.show_dialog("绝境淘宝 · 意外横财", "待风波平息，你小心翻找焦土，竟捡到灵石 55 与两件遗宝：\n· %s\n· %s\n\n（按 Z 运转心法开始修炼，也可在山脚找奇人/货郎继续寻缘！）" % [msg, msg2], [["大喜过望"]])],
		["不沾因果！转身做个纯自由凡人闯荡六界", func():
			gs.add_destiny("独行凡尘")
			gs.lingshi += 85
			hud.show_dialog("布衣独行 · 命运自掌", "你冷眼避开是非，凭借机警多攒下 85 灵石。\n\n此刻你仍是一介未修心法的普通凡人！眼前山脚就有【隐世老乞丐】【行脚货郎】【茶摊说书人】，广袤 1200m 野外更遍布闪烁光柱的【奇遇遗迹】。\n习得任意心法后即可按 V 在界内自由御剑飞行，按 T 冲破云海探访受结界镇守的六界！", [["自由闯荡"]])],
	]
	hud.show_dialog("乱世逢变 · 抉择初机", txt, opts)


## 分发全部新增 NPC 对话（并为任意命名 NPC 挂载自由沙盒交互：切磋论道 / 赠礼结缘 / 暗中劫杀）
static func open_npc(kind: String, npc: Fighter, region: Node) -> void:
	var hud: Hud = region.hud
	var gs := GameState
	match kind:
		"beggar_master":
			_beggar_master(hud, gs, npc, region)
		"peddler":
			_peddler_shop(hud, gs, region.region_id, npc, region)
		"storyteller":
			_storyteller(hud, gs, npc, region)
		"wounded_rogue":
			_wounded_rogue(hud, gs, npc, region)
		"canyon_black":
			_black_codex_dealer(hud, gs, "峡谷黑商·鬼手七", "luoxia", ["chixue_yangsha", "liufeng_yuqi"], ["liegu_mozhao", "liufeng_yujian"], ["blood_saber", "iron_mirror"], npc, region)
		"drunk_sword":
			_drunk_sword(hud, gs, npc, region)
		"hunter":
			_hunter(hud, gs, npc, region)
		"fox_immortal":
			_fox_immortal(hud, gs, npc, region)
		"tree_spirit":
			_tree_spirit(hud, gs, npc, region)
		"rebel_yaoxiu":
			_black_codex_dealer(hud, gs, "叛逃妖修·赤瞳", "yaojie", ["yehu_tuxi", "tianhu_huanyue"], ["jiuxiao_luolei", "xuesha_shihun"], ["fox_lantern", "blood_saber"], npc, region)
		"mengpo":
			_mengpo(hud, gs, npc, region)
		"ghost_scholar":
			_ghost_scholar(hud, gs, npc, region)
		"ghost_broker":
			_black_codex_dealer(hud, gs, "鬼市牙人", "mingjie", ["youming_yinxi", "youming_zhenhun"], ["huangquan_gouhun", "tianlei_poxie"], ["judge_brush", "soul_banner"], npc, region)
		"blacksmith":
			_blacksmith(hud, gs, npc, region)
		"demon_patriarch":
			_demon_patriarch(hud, gs, npc, region)
		"rogue_sword":
			_rogue_sword(hud, gs, npc, region)
		"yaochi_fairy":
			_yaochi_fairy(hud, gs, npc, region)
		"exiled_immortal":
			_black_codex_dealer(hud, gs, "贬谪散仙·白眉", "xianjie", ["qinglian_jiandian", "zixiao_wendao"], ["zuimeng_zhanxian", "tianlei_poxie"], ["jade_orb", "thunder_seal"], npc, region)
		"immortal_treasurer":
			_black_codex_dealer(hud, gs, "仙阁司库", "xianjie", ["shangqing_yuxu"], ["taibai_feixian"], ["taibai_sword", "jade_orb", "thunder_seal"], npc, region)
		"star_keeper":
			_star_keeper(hud, gs, npc, region)
		"time_traveler":
			_time_traveler(hud, gs, region.region_id, npc, region)
		"sword_spirit":
			_sword_spirit(hud, gs, npc, region)


## 自由沙盒 NPC 交互栏：任意人物皆可【切磋论道】【赠礼结缘】【暗中劫杀】
static func show_npc_dialog(region: Node, npc: Fighter, title: String, body: String, opts: Array) -> void:
	var hud: Hud = region.hud
	var gs := GameState
	var final_opts := opts.duplicate()
	var aff := gs.get_affinity(npc.display_name) if npc != null else 0
	var full_body := body
	if npc != null and is_instance_valid(npc):
		var rel_tag := "初识"
		if aff >= 45:
			rel_tag = "生死挚交"
		elif aff >= 30:
			rel_tag = "志同道合"
		elif aff >= 15:
			rel_tag = "颇有好感"
		elif aff < 0:
			rel_tag = "结仇"
		full_body += "\n\n【交情：%s（好感 %d）】" % [rel_tag, aff]
		var tail = null
		if not final_opts.is_empty() and (final_opts[-1] as Array).size() == 1:
			tail = final_opts.pop_back()
		final_opts.append(["⚔ 切磋论道", func(): region.challenge_npc_spar(npc)])
		final_opts.append(["🎁 赠礼结缘 (20灵石)", func(): _gift_npc(region, npc)])
		final_opts.append(["🗡 暗中劫杀 (业力+65)", func():
			hud.show_dialog("强行劫杀 · %s" % npc.display_name, "确定要对【%s】拔剑相向、强夺其随身秘宝吗？\n\n· 立即爆发真实生死搏杀（业力 +65，好感清零）；\n· 安全区行凶将立刻引来执法弟子围剿；\n· 击败后可掠夺高额灵石与珍稀掉落，并可趁魂离【摄魂】！" % npc.display_name,
				[["出手劫杀！", func(): region.attack_npc(npc)], ["暂且罢手"]])])
		if tail != null:
			final_opts.append(tail)
	hud.show_dialog(title, full_body, final_opts)


static func _gift_npc(region: Node, npc: Fighter) -> void:
	var gs := GameState
	var hud: Hud = region.hud
	if gs.lingshi < 20:
		gs.say("灵石不足 20", Color(1, 0.5, 0.4))
		return
	gs.lingshi -= 20
	var aff := gs.add_affinity(npc.display_name, 15)
	var gift_flag := "aff_gift_" + npc.display_name
	if aff >= 30 and not gs.flags.get(gift_flag, false):
		gs.flags[gift_flag] = true
		var rid := str(region.region_id)
		var pass_map := {
			"qingyun": "luoxia_pass",
			"luoxia": "yaojie_pass",
			"yaojie": "mingjie_pass",
			"mingjie": "mojie_pass",
			"mojie": "xianjie_pass",
			"xianjie": "shenjie_key",
		}
		var pid: String = str(pass_map.get(rid, ""))
		var bonus_txt := ""
		if pid != "" and not gs.has_pass(pid):
			gs.grant_pass(pid)
			bonus_txt = "破界秘令【%s】！" % gs.pass_name(pid)
		else:
			bonus_txt = EncounterGen.grant_random_loot(rid, "any", 1)
		hud.show_dialog("挚友赠礼 · %s" % npc.display_name, "【%s】收下灵石礼赠，拊掌大笑：“与道友一见如故（好感 %d）！此物便当作结缘之礼赠你！”\n\n获得：%s" % [npc.display_name, aff, bonus_txt], [["多谢道友！"]])
	else:
		hud.show_dialog("赠礼结缘", "你向【%s】奉上 20 灵石微薄之礼，对方微笑颔首（好感 +15，当前 %d；好感达 30 将获赠挚友秘宝或破界令牌！）。" % [npc.display_name, aff], [["告辞"]])


static func _beggar_master(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("beggar_disciple", false):
		show_npc_dialog(region, npc, "隐世老乞丐·风清子", "徒儿，莫要执着于宗门规矩。六界辽阔，野外残碑、黑市暗摊、诸界奇人皆藏大机缘！记得按 Z 主动运功修炼心法，按 V 御剑驰骋山川。", [["谨遵师训"]])
		return
	var opts := [
		["敬奉 20 灵石请前辈喝一壶好酒", func():
			if gs.lingshi < 20:
				gs.say("灵石不足 20", Color(1, 0.5, 0.4))
				return
			gs.lingshi -= 20
			gs.flags["beggar_disciple"] = true
			gs.add_destiny("世外高人弟子")
			gs.learn_xinfa("taiqing_tuna", true)
			gs.learn_gongfa("liufeng_yujian", true)
			hud.show_dialog("世外高人收徒！", "老乞丐接过灵石仰天大笑，浑身邋遢气息骤然一变，剑意冲霄！\n“好眼光！老夫游历百年难遇知音，今日便收你为记名弟子——传你【玄阶·太清吐纳诀】与【玄阶·流风御剑诀】！”", [["拜谢师尊！"]])],
		["敬献 1 株灵草并请教道心", func():
			if gs.herbs < 1:
				gs.say("身上没有灵草", Color(1, 0.5, 0.4))
				return
			gs.herbs -= 1
			gs.flags["beggar_disciple"] = true
			gs.add_destiny("青莲剑脉")
			gs.learn_xinfa("qinglian_jiandian", true)
			hud.show_dialog("意外大机缘！", "老乞丐摩挲灵草，眼中精光一闪：“竟肯舍珍草赠一乞儿，心性绝佳！老夫压箱底的【地阶·青莲剑典】传你了！”", [["多谢前辈！"]])],
		["只是个普通乞丐吧，离开"],
	]
	show_npc_dialog(region, npc, "隐世老乞丐·风清子", "这位小友留步……老叫花子三天没沾酒水了，可愿行个方便？\n（你隐约察觉此人气息深不可测，绝非凡俗乞丐……）", opts)


static func _peddler_shop(hud: Hud, gs: Node, region_id: String, npc: Fighter, region: Node) -> void:
	var opts := [
		["买【凡品·吐纳残篇】心法 (30灵石)", func():
			if gs.lingshi >= 30:
				gs.lingshi -= 30
				gs.learn_xinfa("tuna_canpian", true)
			else:
				gs.say("灵石不足", Color(1, 0.5, 0.4))],
		["买【黄阶·青钢法剑】宝器 (65灵石)", func():
			if gs.lingshi >= 65:
				gs.lingshi -= 65
				gs.obtain_treasure("qinggang_sword", true)
			else:
				gs.say("灵石不足", Color(1, 0.5, 0.4))],
		["买【黄阶·引雷小术】功法 (75灵石)", func():
			if gs.lingshi >= 75:
				gs.lingshi -= 75
				gs.learn_gongfa("yinlei_xiaoshu", true)
			else:
				gs.say("灵石不足", Color(1, 0.5, 0.4))],
	]
	if not gs.has_pass("luoxia_pass"):
		opts.append(["买破界令·【落霞通行令】 (50灵石)", func():
			if gs.lingshi >= 50:
				gs.lingshi -= 50
				gs.grant_pass("luoxia_pass")
			else:
				gs.say("灵石不足 50", Color(1, 0.5, 0.4))])
	if not gs.has_pass("yaojie_pass"):
		opts.append(["买破界令·【青丘妖界符】 (120灵石，提前破妖界结界)", func():
			if gs.lingshi >= 120:
				gs.lingshi -= 120
				gs.grant_pass("yaojie_pass")
			else:
				gs.say("灵石不足 120", Color(1, 0.5, 0.4))])
	opts.append(["🎲 盲盒淘宝·残旧秘匣 (35灵石，可出高阶！)", func():
		var r := EncounterGen.gamble_mystery_box(region_id, 35, 0)
		hud.show_dialog("货郎淘宝", r["msg"], [["再来一次", func(): _peddler_shop(hud, gs, region_id, npc, region)], ["收摊离开"]])])
	opts.append(["离开"])
	show_npc_dialog(region, npc, "行脚货郎·周游", "走南闯北收来的奇货！没心法的新人花 30 灵石就能买卷《吐纳残篇》入门，这里还能搞到六界通行符令，手气好 35 灵石赌盲盒淘出玄阶、地阶绝学！\n\n当前灵石：%d" % gs.lingshi, opts)


static func _storyteller(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	var rumors := [
		"听说【落霞大峡谷】深处藏着酒剑狂客，接下他三招便能领悟地阶剑意；山脚那老乞丐也来历惊人，绝非寻常人！",
		"六界各设天道结界——若不想苦修破境，可去峡谷黑商、鬼市牙人、九幽黑市或斩杀界域首领，弄到【青丘妖界符】【幽冥引魂牌】【九幽魔令】【飞升接引玉符】强行破界！",
		"【万妖青丘】的参天古木林深处矗立着三十四丈古妖神树，九尾狐仙苏璃就常在林间考察有缘人，无论正魔皆有机会得地阶心法。",
		"【幽冥渡口】忘川西岸有孟婆茶摊，喝一碗孟婆汤竟能洗净心魔，甚至勾起前世残存的高阶功法记忆！",
		"【九幽魔域】黑曜魔城里的炼器狂魔赤火子，能把凡品、黄阶宝器一路炼到 +5 强化，魔道老祖残魂更是藏着天阶噬天魔功！",
		"习得心法后按 V 键即可在 1200m 超大界域内随时御剑腾空！若想登临【太初神墟】，唯有化神期持【太初神匙】或大乘期大能方能破界！",
	]
	var pick: String = rumors[randi() % rumors.size()]
	var opts := [
		["再打听一条六界秘闻", func(): _storyteller(hud, gs, npc, region)],
		["赠茶钱 10 灵石求赐机缘线索", func():
			if gs.lingshi < 10:
				gs.say("灵石不足 10", Color(1, 0.5, 0.4))
				return
			gs.lingshi -= 10
			gs.gongde += 3
			var msg := EncounterGen.grant_random_loot("qingyun", "any", 0)
			hud.show_dialog("茶摊奇闻 · 顺手结缘", "墨先生折扇一收，压低声音递来一页夹在说书稿里的古纸：“这是昨日客官落下的，赠与小友！”\n\n%s" % msg, [["多谢先生"]])],
		["告辞"],
	]
	show_npc_dialog(region, npc, "茶摊说书人·墨先生", "惊堂木一拍！且听六界奇闻：\n\n“%s”\n\n（小地图上的青金色星点即为野外奇遇遗迹，御剑探索 1200m 大世界总有惊喜！）" % pick, opts)


static func _wounded_rogue(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("luoxia_rogue_done", false):
		show_npc_dialog(region, npc, "重伤散修·韩立风", "峡谷深处危机四伏，道友一路多加小心。", [["保重"]])
		return
	var opts := [
		["赠回元丹救治（消耗 1 回元丹，正道机缘）", func():
			if gs.pills.get("huiyuan", 0) < 1:
				gs.say("没有回元丹", Color(1, 0.5, 0.4))
				return
			gs.pills["huiyuan"] -= 1
			gs.flags["luoxia_rogue_done"] = true
			gs.gongde += 20
			gs.learn_xinfa("liufeng_yuqi", true)
			gs.learn_gongfa("liufeng_yujian", true)
			hud.show_dialog("救命之恩 · 散修传法", "韩立风服下丹药长舒一口气，抱拳深深一揖：“救命之恩无以为报，这卷【玄阶·流风御气经】与【玄阶·流风御剑诀】便赠与道友！”", [["道友保重"]])],
		["趁火打劫，夺其储物袋！（业力 +60，偏魔道）", func():
			gs.flags["luoxia_rogue_done"] = true
			gs.add_karma(60)
			gs.add_destiny("冷血夺宝")
			gs.lingshi += 120
			gs.obtain_treasure("blood_saber", true)
			gs.learn_xinfa("xuehai_xiuluo", false)
			hud.show_dialog("黑吃黑 · 满载而归", "你出手夺下他怀中储物袋，翻出灵石 120、【玄阶·玄铁血刃】与一卷染血的【地阶·血海修罗经】！\n（业力 +60，正道闻之必怒，魔道却暗自称快。）", [["弱肉强食"]])],
		["暂不插手"],
	]
	show_npc_dialog(region, npc, "重伤散修·韩立风", "咳咳……血煞殿那帮畜生伏击了我……这位道友，可否赐一枚回元丹救命？在下愿以毕生传承相报……", opts)


static func _drunk_sword(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("drunk_sword_done", false):
		show_npc_dialog(region, npc, "酒剑狂客·醉道人", "哈哈哈！剑意在心不在招，去把这六界搅个天翻地覆吧！", [["痛快！"]])
		return
	var opts := [
		["买酒共饮（35灵石），请教醉剑真意", func():
			if gs.lingshi < 35:
				gs.say("灵石不足 35", Color(1, 0.5, 0.4))
				return
			gs.lingshi -= 35
			gs.flags["drunk_sword_done"] = true
			gs.add_destiny("醉剑传人")
			gs.learn_gongfa("zuimeng_zhanxian", true)
			hud.show_dialog("醉梦斩仙！", "醉道人痛饮三碗，拔剑对着峡谷绝壁随手一挥，一道青光劈裂山岩！\n“看清楚没有？这门【地阶·醉梦斩仙剑意】送你了！”", [["拜谢剑客！"]])],
		["离开"],
	]
	show_npc_dialog(region, npc, "酒剑狂客·醉道人", "嗝——落霞谷的风配烈酒最痛快！小娃娃，想不想学老夫纵横江湖的醉剑绝学？拿酒钱来换！", opts)


static func _hunter(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	var opts := [
		["用 2 株灵草换取峡谷秘宝情报", func():
			if gs.herbs < 2:
				gs.say("灵草不足 2 株", Color(1, 0.5, 0.4))
				return
			gs.herbs -= 2
			var msg := EncounterGen.grant_random_loot("luoxia", "treasure", 1)
			hud.show_dialog("猎人分赃", "阿蛮接过灵草，从背篓底掏出件带泥的古器：“刚在赤壁裂缝挖出来的，归你了！”\n\n%s" % msg, [["爽快！"]])],
		["用 40 灵石买 2 株灵草", func():
			if gs.lingshi < 40:
				gs.say("灵石不足 40", Color(1, 0.5, 0.4))
				return
			gs.lingshi -= 40
			gs.herbs += 2
			gs.say("购得灵草 ×2", Color(0.6, 1.0, 0.7))],
		["离开"],
	]
	show_npc_dialog(region, npc, "寻宝猎人·阿蛮", "落霞谷虽然血煞殿横行，可古修遗骸和奇珍灵草也最多！想换灵草还是寻宝，找我就对了。", opts)


static func _fox_immortal(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("fox_gift", false):
		show_npc_dialog(region, npc, "九尾狐仙·苏璃", "青丘妖林烟雨长明，小友可去中央古树丘拜见树灵，或御剑巡游四方灵丘。", [["多谢仙子"]])
		return
	var opts := [
		["答：修仙本为逍遥天地，何分正魔拘束！", func():
			gs.flags["fox_gift"] = true
			gs.add_destiny("青丘狐缘")
			gs.learn_xinfa("tianhu_huanyue", true)
			gs.obtain_treasure("fox_lantern", true)
			hud.show_dialog("狐仙青睐 · 青丘秘传", "苏璃掩唇轻笑，九尾微扬：“好一个逍遥天地！这门【地阶·天狐幻月心法】与【玄阶·青丘狐火灯】便赐予有缘人吧。”", [["多谢狐仙！"]])],
		["答：斩妖除魔，卫道苍生！", func():
			gs.flags["fox_gift"] = true
			gs.gongde += 15
			gs.learn_gongfa("tianlei_poxie", true)
			hud.show_dialog("道心坚定", "苏璃微挑眉梢：“倒是个执拗的刚直修士。罢了，这卷【地阶·天雷破邪真诀】留在妖界也无用，且拿去吧。”", [["多谢"]])],
		["告辞"],
	]
	show_npc_dialog(region, npc, "九尾狐仙·苏璃", "咯咯……难得有外域修士踏足万妖青丘。小友且说，你苦苦问道，求的是什么？", opts)


static func _tree_spirit(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	var opts := [
		["沐浴古树生机（免费回满气血真元 + 治魂伤）", func():
			gs.cure_soul_injury()
			if region.player:
				region.player.hp = region.player.max_hp
				region.player.qi = region.player.max_qi
			gs.say("古树翠光拂过，气血真元与魂伤尽数复原！", Color(0.55, 1.0, 0.72))],
		["献上 3 株灵草换取古树灵宝", func():
			if gs.herbs < 3:
				gs.say("灵草不足 3 株", Color(1, 0.5, 0.4))
				return
			gs.herbs -= 3
			var msg := EncounterGen.grant_random_loot("yaojie", "any", 1)
			hud.show_dialog("古树馈赠", "参天枝叶沙沙作响，一枚翡翠灵果落入掌心化作秘宝：\n\n%s" % msg, [["拜谢古树"]])],
		["离开"],
	]
	show_npc_dialog(region, npc, "古树树灵", "万载青丘，灵根盘结……疲惫的旅人，可在我树荫下休憩疗伤，或以灵草交换根底沉睡的古物。", opts)


static func _mengpo(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	var opts := [
		["饮一碗忘川孟婆汤（25灵石，清心魔 + 随机唤醒前世功法！）", func():
			if gs.lingshi < 25:
				gs.say("灵石不足 25", Color(1, 0.5, 0.4))
				return
			gs.lingshi -= 25
			gs.heart_demon = 0.0
			var msg := EncounterGen.grant_random_loot("mingjie", "gongfa", 0)
			hud.show_dialog("前世回响 · 孟婆汤", "热汤入喉，识海瞬间清凉如洗，心魔尽散！恍惚间一段尘封前世记忆苏醒：\n\n%s" % msg, [["妙哉！"]])],
		["不喝，离开"],
	]
	show_npc_dialog(region, npc, "孟婆茶摊", "过奈何桥前，不妨先喝一碗热茶。既能荡清体内心魔，兴许还能让你记起前世修过的一招半式……", opts)


static func _ghost_scholar(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("scholar_helped", false):
		show_npc_dialog(region, npc, "游魂书生·宁采臣", "多谢恩公相助，小生已在忘川岸边安然静候轮回。", [["珍重"]])
		return
	var opts := [
		["以灵石 30 替他付清摆渡资费（功德 +25，得地阶心法）", func():
			if gs.lingshi < 30:
				gs.say("灵石不足 30", Color(1, 0.5, 0.4))
				return
			gs.lingshi -= 30
			gs.flags["scholar_helped"] = true
			gs.gongde += 25
			gs.learn_xinfa("youming_zhenhun", true)
			gs.obtain_treasure("judge_brush", true)
			hud.show_dialog("书生赠宝", "书生含泪长揖：“大恩大德！小生流落冥界千年整理出的【地阶·幽冥镇魂录】与【玄阶·幽冥判官笔】赠与恩公！”", [["助人为乐"]])],
		["告辞"],
	]
	show_npc_dialog(region, npc, "游魂书生·宁采臣", "这位道长，小生囊中羞涩付不起过桥船资，困守忘川西岸已数百年……若蒙慷慨解囊，小生愿以冥界孤本相赠。", opts)


static func _blacksmith(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	var cur: String = str(gs.equipped_treasure)
	var opts := []
	if cur != "" and CodexData.TREASURES.has(cur):
		var lv := int(gs.treasure_refine.get(cur, 0))
		var tr: Dictionary = CodexData.TREASURES[cur]
		var cost := 50 + int(tr["tier"]) * 45 + lv * 55
		opts.append(["🔥 强化当前宝器 %s (+%d→+%d，%d灵石)" % [CodexData.format_item(tr), lv, lv + 1, cost], func():
			var res: Dictionary = gs.refine_treasure(cur)
			hud.show_dialog("炼器炉火", res["msg"], [["继续炼器", func(): _blacksmith(hud, gs, npc, region)], ["离开"]]), lv < 5])
	opts.append(["🎲 锻造废铁堆淘宝（60灵石，必出宝器/秘籍）", func():
		var r := EncounterGen.gamble_mystery_box("mojie", 60, 1)
		hud.show_dialog("赤火子淘炉", r["msg"], [["继续", func(): _blacksmith(hud, gs, npc, region)], ["离开"]])])
	opts.append(["离开"])
	show_npc_dialog(region, npc, "炼器狂魔·赤火子", "哈哈哈哈！九幽火山地火最适合锻造宝器！把你身上那件法宝拿来，老子替你往死里锤炼升阶！\n\n当前佩戴：%s　灵石：%d" % [gs.treasure_label(), gs.lingshi], opts)


static func _demon_patriarch(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("patriarch_done", false):
		show_npc_dialog(region, npc, "血煞老祖残魂", "桀桀……去吞噬六界强者的魂魄，让天道颤抖吧！", [["领命"]])
		return
	var opts := [
		["拜入血煞老祖门下，继承天阶魔功！（立即觉醒魔道）", func():
			gs.flags["patriarch_done"] = true
			gs.add_destiny("血煞魔传")
			gs.learn_xinfa("jiuyou_shitian", true)
			gs.learn_gongfa("jiuyou_miehun", true)
			gs.obtain_treasure("demon_pagoda", true)
			if not gs.demonic:
				gs.enter_demonic()
			hud.show_dialog("魔祖传功！", "滔天血光灌入天灵！你承接了【天阶·九幽噬天魔功】【天阶·九幽灭魂魔典】与【天阶·九幽镇魔塔】！", [["吾道成矣！"]])],
		["我虽探魔域，却不愿屈居人下", func():
			gs.flags["patriarch_done"] = true
			gs.lingshi += 120
			gs.obtain_treasure("soul_banner", true)
			hud.show_dialog("狂傲不羁", "老祖残魂冷笑一声：“有骨气！这面【地阶·万魂聚煞幡】丢给你，别死在半路上！”", [["多谢"]])],
		["离开"],
	]
	show_npc_dialog(region, npc, "血煞老祖残魂", "一缕跨越万年的凶煞神念锁住了你：“小辈，既敢孤身踏足九幽火山要塞……可愿承老夫衣钵，以杀证道、横扫六界？”", opts)


static func _rogue_sword(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	var opts := [
		["切磋剑道心得（50灵石，习得玄阶/地阶剑法）", func():
			if gs.lingshi < 50:
				gs.say("灵石不足 50", Color(1, 0.5, 0.4))
				return
			gs.lingshi -= 50
			var msg := EncounterGen.grant_random_loot("mojie", "gongfa", 0)
			hud.show_dialog("孤剑论道", "冷锋与你拆解十余招：“魔域凶险，剑修唯有更快一步方能活命。”\n\n%s" % msg, [["受教"]])],
		["离开"],
	]
	show_npc_dialog(region, npc, "叛逃剑修·冷锋", "别误会，我不是魔修——只是看不惯正道伪君子的嘴脸，才来九幽魔域独自猎魔磨剑。", opts)


static func _yaochi_fairy(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("yaochi_done", false):
		show_npc_dialog(region, npc, "瑶池仙子·云霓", "瑶池花开不败，愿道友早日证得大罗金仙。", [["拜谢"]])
		return
	var opts := [
		["品饮瑶池仙酿，求问上清大道", func():
			gs.flags["yaochi_done"] = true
			gs.add_destiny("瑶池仙缘")
			gs.learn_xinfa("shangqing_yuxu", true)
			gs.obtain_treasure("jade_orb", true)
			hud.show_dialog("瑶池赐法", "仙酿清冽，丹田豁然开朗！云霓仙子轻挥衣袖，赐下【天阶·上清玉虚心经】与【地阶·定风琉璃珠】！", [["拜谢仙子！"]])],
		["告辞"],
	]
	show_npc_dialog(region, npc, "瑶池仙子·云霓", "贵客既登临上清仙宫，便是有缘人。可愿共饮一盏瑶池玉露？", opts)


static func _star_keeper(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("star_keeper_done", false):
		show_npc_dialog(region, npc, "星墟守碑灵", "太初法则不拘正魔，唯悟者得之。", [["谨记"]])
		return
	var opts := [
		["以神识呼应太初星碑，参悟鸿蒙大道", func():
			gs.flags["star_keeper_done"] = true
			gs.add_destiny("鸿蒙问道")
			gs.learn_xinfa("taichu_hongmeng", true)
			gs.obtain_treasure("star_astrolabe", true)
			hud.show_dialog("神品传承 · 太初鸿蒙！", "漫天星轨骤然齐鸣！神碑化作流光没入你眉心——你习得了无上【神品·太初鸿蒙经】并得获【神品·星轨浑天仪】！", [["大道已明！"]])],
		["离开"],
	]
	show_npc_dialog(region, npc, "星墟守碑灵", "穿越紫霄星渊的旅者……太初神陨之前，曾将宇宙运转真意刻入神碑，等待破界之人。", opts)


static func _time_traveler(hud: Hud, gs: Node, region_id: String, npc: Fighter, region: Node) -> void:
	var opts := [
		["🎲 开启时空秘匣（120灵石，必出高阶/仙神品机缘！）", func():
			var r := EncounterGen.gamble_mystery_box(region_id, 120, 2)
			hud.show_dialog("时空秘匣", r["msg"], [["再开一匣", func(): _time_traveler(hud, gs, region_id, npc, region)], ["离开"]])],
		["离开"],
	]
	show_npc_dialog(region, npc, "时光旅人·无名", "我从千百条不同的时间线走来……每个世界线的你，都有截然不同的出身、师承与宿命。要赌一赌你这条命轨的终极奇珍吗？\n\n灵石：%d" % gs.lingshi, opts)


static func _sword_spirit(hud: Hud, gs: Node, npc: Fighter, region: Node) -> void:
	if gs.flags.get("sword_spirit_done", false):
		show_npc_dialog(region, npc, "太初残剑灵", "剑已择主，去斩碎前方太初法则化身吧！", [["出鞘！"]])
		return
	var opts := [
		["以血肉之躯硬撼剑意，唤醒神兵认主！", func():
			gs.flags["sword_spirit_done"] = true
			gs.add_destiny("断穹剑主")
			gs.learn_gongfa("taichu_duanqiong", true)
			gs.obtain_treasure("taichu_blade", true)
			hud.show_dialog("神兵认主 · 太初断穹！", "清越剑鸣震彻星渊！沉睡万古的神兵化作流光落入你手——获得【神品·太初断穹剑典】与【神品·太初断穹剑】！", [["剑破星穹！"]])],
		["暂且退避"],
	]
	show_npc_dialog(region, npc, "太初残剑灵", "嗡——沉睡在碎裂神殿中的太古剑魂苏醒：“凡尘来客，你可敢承受吾之太初剑意？”", opts)


static func _black_codex_dealer(hud: Hud, gs: Node, title: String, region_id: String, xinfas: Array, gongfas: Array, treasures: Array, npc: Fighter, region: Node) -> void:
	var opts := []
	for xid in xinfas:
		if CodexData.XINFAS.has(xid) and not gs.owned_xinfas.has(xid):
			var d: Dictionary = CodexData.XINFAS[xid]
			var k: String = xid
			opts.append(["心法 %s (%d灵石)" % [CodexData.format_item(d), int(d["price"])], func():
				if gs.lingshi >= int(d["price"]):
					gs.lingshi -= int(d["price"])
					gs.learn_xinfa(k, true)
					_black_codex_dealer(hud, gs, title, region_id, xinfas, gongfas, treasures, npc, region)
				else:
					gs.say("灵石不足", Color(1, 0.5, 0.4))])
	for gid in gongfas:
		if CodexData.GONGFAS.has(gid) and not gs.owned_gongfas.has(gid):
			var d2: Dictionary = CodexData.GONGFAS[gid]
			var k2: String = gid
			opts.append(["功法 %s (%d灵石)" % [CodexData.format_item(d2), int(d2["price"])], func():
				if gs.lingshi >= int(d2["price"]):
					gs.lingshi -= int(d2["price"])
					gs.learn_gongfa(k2, true)
					_black_codex_dealer(hud, gs, title, region_id, xinfas, gongfas, treasures, npc, region)
				else:
					gs.say("灵石不足", Color(1, 0.5, 0.4))])
	for tid in treasures:
		if CodexData.TREASURES.has(tid) and not gs.owned_treasures.has(tid):
			var d3: Dictionary = CodexData.TREASURES[tid]
			var k3: String = tid
			opts.append(["宝器 %s (%d灵石)" % [CodexData.format_item(d3), int(d3["price"])], func():
				if gs.lingshi >= int(d3["price"]):
					gs.lingshi -= int(d3["price"])
					gs.obtain_treasure(k3, true)
					_black_codex_dealer(hud, gs, title, region_id, xinfas, gongfas, treasures, npc, region)
				else:
					gs.say("灵石不足", Color(1, 0.5, 0.4))])
	# 售卖对应阶层的破界令牌（让探索/商人路径也能破开六界结界！）
	var pass_offers := {
		"luoxia": [["yaojie_pass", 120], ["mingjie_pass", 120]],
		"yaojie": [["mojie_pass", 200]],
		"mingjie": [["mojie_pass", 200]],
		"xianjie": [["shenjie_key", 620]],
	}
	for po in pass_offers.get(region_id, []):
		var pid: String = str(po[0])
		var pcost: int = int(po[1])
		if not gs.has_pass(pid):
			opts.append(["破界令·【%s】 (%d灵石)" % [gs.pass_name(pid), pcost], func():
				if gs.lingshi >= pcost:
					gs.lingshi -= pcost
					gs.grant_pass(pid)
					_black_codex_dealer(hud, gs, title, region_id, xinfas, gongfas, treasures, npc, region)
				else:
					gs.say("灵石不足 %d" % pcost, Color(1, 0.5, 0.4))])
	opts.append(["🎲 神秘黑市盲盒 (55灵石，拼手气淘绝学！)", func():
		var r := EncounterGen.gamble_mystery_box(region_id, 55, 1)
		hud.show_dialog("%s · 淘宝" % title, r["msg"], [["再淘一件", func(): _black_codex_dealer(hud, gs, title, region_id, xinfas, gongfas, treasures, npc, region)], ["离开"]])])
	opts.append(["离开"])
	show_npc_dialog(region, npc, title, "只认灵石不问来路！此处专营各品阶心法、攻伐功法、镇派宝器与黑市破界令牌，亦可低价淘盲盒赌机缘！\n\n当前灵石：%d" % gs.lingshi, opts)
