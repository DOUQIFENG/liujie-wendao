class_name CodexData
extends RefCounted
## 品阶体系 + 心法 / 功法 / 宝器 / 开局身世数据库。
## 7 大品阶：凡品 → 黄阶 → 玄阶 → 地阶 → 天阶 → 仙品 → 神品。

const TIER_NAMES := ["凡品", "黄阶", "玄阶", "地阶", "天阶", "仙品", "神品"]

const TIER_COLORS := [
	Color(0.78, 0.8, 0.82),   # 0 凡品
	Color(0.95, 0.82, 0.45),  # 1 黄阶
	Color(0.38, 0.86, 0.78),  # 2 玄阶
	Color(0.76, 0.52, 1.0),   # 3 地阶
	Color(1.0, 0.72, 0.25),   # 4 天阶
	Color(1.0, 0.46, 0.34),   # 5 仙品
	Color(0.94, 0.72, 1.0),   # 6 神品
]

## 开局出身背景（影响初始属性、物品与机缘走向）
const ORIGINS := {
	"woodcutter": {
		"name": "山村樵夫",
		"desc": "常年跋山涉水，筋骨强健（气血 +25%，获【凡品·粗铁柴刀】，野外奇遇更容易逢凶化吉）",
		"hp_mult": 1.25, "atk_mult": 1.05, "cult_mult": 1.0,
		"lingshi": 35, "treasure": "iron_axe", "tag": "体魄强健",
	},
	"scholar": {
		"name": "落魄书生",
		"desc": "饱读古籍、悟性超群（运功效率 +20%，获【凡品·祖传古玉佩】，更容易参悟残碑与高人问答）",
		"hp_mult": 0.95, "atk_mult": 1.0, "cult_mult": 1.2,
		"lingshi": 40, "treasure": "old_jade", "tag": "悟性卓绝",
	},
	"urchin": {
		"name": "坊市孤儿",
		"desc": "在三教九流间讨生活，眼力毒辣（初始灵石 +90，黑市与货郎淘宝出高阶宝物概率提升）",
		"hp_mult": 1.0, "atk_mult": 1.0, "cult_mult": 1.0,
		"lingshi": 115, "treasure": "", "tag": "慧眼淘宝",
	},
	"exile": {
		"name": "世家遗孤",
		"desc": "身负灭门旧怨，杀伐果决（攻击 +12%，获【黄阶·聚灵玉坠】，更易触发隐秘魔道与古修机缘）",
		"hp_mult": 1.05, "atk_mult": 1.12, "cult_mult": 1.05,
		"lingshi": 60, "treasure": "spirit_pendant", "tag": "血海深仇",
	},
}

## 心法（必须装备并主动运功打坐，才能汲取灵气增长修为！）
const XINFAS := {
	"tuna_canpian": {
		"name": "吐纳残篇", "tier": 0, "rate": 1.0, "path": "neutral", "price": 30,
		"hp_bonus": 0.0, "qi_bonus": 0.0, "atk_bonus": 0.0,
		"desc": "凡间流传的粗浅导引术，虽效率平平，却能助凡人踏入引气门槛。",
	},
	"qingyun_yinqi": {
		"name": "青云引气诀", "tier": 1, "rate": 1.35, "path": "zheng", "price": 75,
		"hp_bonus": 15.0, "qi_bonus": 15.0, "atk_bonus": 0.0,
		"desc": "青云宗外门入门心法，中正平和，灵气运转绵长稳健。",
	},
	"yehu_tuxi": {
		"name": "野狐吐息法", "tier": 1, "rate": 1.4, "path": "neutral", "price": 80,
		"hp_bonus": 10.0, "qi_bonus": 20.0, "atk_bonus": 2.0,
		"desc": "散修观摩山中灵狐拜月所创，轻灵飘逸，夜色下尤为顺畅。",
	},
	"chixue_yangsha": {
		"name": "赤血养煞诀", "tier": 1, "rate": 1.65, "path": "demon", "price": 85,
		"hp_bonus": 25.0, "qi_bonus": 10.0, "atk_bonus": 4.0,
		"desc": "黑市流传的邪修入门卷，以气血引煞，进境迅猛却易染业力。",
	},
	"taiqing_tuna": {
		"name": "太清吐纳诀", "tier": 2, "rate": 1.85, "path": "zheng", "price": 180,
		"hp_bonus": 35.0, "qi_bonus": 35.0, "atk_bonus": 5.0,
		"desc": "世外高人珍藏的道家正统心法，涤荡心魔，周天运转圆融无碍。",
	},
	"liufeng_yuqi": {
		"name": "流风御气经", "tier": 2, "rate": 1.9, "path": "neutral", "price": 195,
		"hp_bonus": 25.0, "qi_bonus": 45.0, "atk_bonus": 6.0,
		"desc": "散修名宿游历落霞峡谷所悟，吐纳如长风贯谷，真元充沛。",
	},
	"youming_yinxi": {
		"name": "幽冥阴息诀", "tier": 2, "rate": 2.15, "path": "demon", "price": 210,
		"hp_bonus": 30.0, "qi_bonus": 40.0, "atk_bonus": 9.0,
		"desc": "借忘川阴气淬炼魂魄的诡秘心法，在冥界与黑夜威力倍增。",
	},
	"qinglian_jiandian": {
		"name": "青莲剑典", "tier": 3, "rate": 2.5, "path": "zheng", "price": 420,
		"hp_bonus": 60.0, "qi_bonus": 60.0, "atk_bonus": 16.0,
		"desc": "以剑养气、以气御剑的上乘剑修心经，丹田之内自生青莲剑意。",
	},
	"tianhu_huanyue": {
		"name": "天狐幻月心法", "tier": 3, "rate": 2.6, "path": "neutral", "price": 440,
		"hp_bonus": 55.0, "qi_bonus": 85.0, "atk_bonus": 14.0,
		"desc": "青丘九尾一脉镇族秘典，吐纳月华灵精，亦正亦邪皆可参修。",
	},
	"youming_zhenhun": {
		"name": "幽冥镇魂录", "tier": 3, "rate": 2.65, "path": "neutral", "price": 460,
		"hp_bonus": 80.0, "qi_bonus": 70.0, "atk_bonus": 13.0,
		"desc": "忘川千年残经，固守神魂、百邪不侵，大幅稳固心境与气血。",
	},
	"xuehai_xiuluo": {
		"name": "血海修罗经", "tier": 3, "rate": 3.0, "path": "demon", "price": 480,
		"hp_bonus": 110.0, "qi_bonus": 50.0, "atk_bonus": 22.0,
		"desc": "九幽魔域杀伐秘经，以战养修，修炼奇快无比。",
	},
	"shangqing_yuxu": {
		"name": "上清玉虚心经", "tier": 4, "rate": 3.6, "path": "zheng", "price": 950,
		"hp_bonus": 150.0, "qi_bonus": 140.0, "atk_bonus": 32.0,
		"desc": "上清仙宫秘传天阶大道，引九天清气入髓，进境一日千里。",
	},
	"jiuyou_shitian": {
		"name": "九幽噬天魔功", "tier": 4, "rate": 4.1, "path": "demon", "price": 980,
		"hp_bonus": 180.0, "qi_bonus": 120.0, "atk_bonus": 42.0,
		"desc": "血煞老祖压箱底魔道绝学，吞天噬灵，令正道闻风丧胆。",
	},
	"zixiao_wendao": {
		"name": "紫霄问道仙诀", "tier": 5, "rate": 5.0, "path": "zheng", "price": 2200,
		"hp_bonus": 260.0, "qi_bonus": 240.0, "atk_bonus": 58.0,
		"desc": "仙界罕见仙品心法，举手投足暗合天道韵律。",
	},
	"taichu_hongmeng": {
		"name": "太初鸿蒙经", "tier": 6, "rate": 6.8, "path": "neutral", "price": 5000,
		"hp_bonus": 420.0, "qi_bonus": 400.0, "atk_bonus": 95.0,
		"desc": "太初神墟遗留的无上神品经文，不拘正魔，直指大道本源！",
	},
}

## 功法（实战攻伐武技，决定战斗流派与伤害倍率）
const GONGFAS := {
	"mortal_sword": {
		"name": "基础剑式", "tier": 0, "set": "sword", "atk_mult": 0.9, "price": 20,
		"desc": "凡间武人都会的劈刺横扫，未引灵气前也能防身搏杀。",
	},
	"qingyun_sandie": {
		"name": "青云三叠剑", "tier": 1, "set": "sword", "atk_mult": 1.08, "price": 70,
		"desc": "青云宗基础剑诀，三剑连环如流云层叠。",
	},
	"yinlei_xiaoshu": {
		"name": "引雷小术", "tier": 1, "set": "thunder", "atk_mult": 1.1, "price": 75,
		"desc": "以符箓引动微末天雷的入门法诀，雷雨天威力更佳。",
	},
	"liegu_mozhao": {
		"name": "裂骨魔爪", "tier": 1, "set": "demon", "atk_mult": 1.16, "price": 80,
		"desc": "阴毒狠辣的魔道近身法门，以血换伤、摄魂夺元。",
	},
	"liufeng_yujian": {
		"name": "流风御剑诀", "tier": 2, "set": "sword", "atk_mult": 1.24, "price": 180,
		"desc": "散修绝技，御剑突进疾如流风，剑气凌厉。",
	},
	"jiuxiao_luolei": {
		"name": "九霄落雷法", "tier": 2, "set": "thunder", "atk_mult": 1.28, "price": 195,
		"desc": "正统雷法真传，召引九霄神雷破邪镇魔。",
	},
	"xuesha_shihun": {
		"name": "血煞噬魂功", "tier": 2, "set": "demon", "atk_mult": 1.32, "price": 205,
		"desc": "血煞殿核心功法，斩出猩红血芒并展开噬魂领域。",
	},
	"zuimeng_zhanxian": {
		"name": "醉梦斩仙剑意", "tier": 3, "set": "sword", "atk_mult": 1.48, "price": 420,
		"desc": "酒剑狂客独创地阶剑道，招式看似疏狂，实则剑剑致命。",
	},
	"tianlei_poxie": {
		"name": "天雷破邪真诀", "tier": 3, "set": "thunder", "atk_mult": 1.52, "price": 440,
		"desc": "雷光成狱，对妖邪魔修拥有极强震慑与破防之力。",
	},
	"huangquan_gouhun": {
		"name": "黄泉勾魂术", "tier": 3, "set": "demon", "atk_mult": 1.56, "price": 460,
		"desc": "冥魔融合禁法，勾魂摄魄，战中不断汲取敌手精气。",
	},
	"taibai_feixian": {
		"name": "太白飞仙剑诀", "tier": 4, "set": "sword", "atk_mult": 1.78, "price": 980,
		"desc": "太白剑仙成名天阶剑术，万剑归宗如天河倒卷。",
	},
	"jiuyou_miehun": {
		"name": "九幽灭魂魔典", "tier": 4, "set": "demon", "atk_mult": 1.85, "price": 1020,
		"desc": "九幽魔宫镇派杀伐魔典，一刀斩落鬼哭神嚎。",
	},
	"taichu_duanqiong": {
		"name": "太初断穹剑典", "tier": 6, "set": "sword", "atk_mult": 2.25, "price": 4800,
		"desc": "神界太初剑灵传承的无上神品攻伐剑道，一剑可裂星穹！",
	},
}

## 宝器 / 法宝（佩戴直接加成战力与修炼，可在炼器师处升阶强化 +1~+5）
const TREASURES := {
	"iron_axe": {
		"name": "粗铁柴刀", "tier": 0, "price": 18,
		"atk": 4.0, "def": 1.0, "hp": 10.0, "cult": 1.0,
		"desc": "沉手结实的山村铁柴刀，虽无灵韵，劈砍倒也颇有几分力道。",
	},
	"old_jade": {
		"name": "祖传古玉佩", "tier": 0, "price": 25,
		"atk": 1.0, "def": 2.0, "hp": 15.0, "cult": 1.1,
		"desc": "书生家传的温润古玉，贴身佩戴隐隐有清凉聚气之感。",
	},
	"qinggang_sword": {
		"name": "青钢法剑", "tier": 1, "price": 65,
		"atk": 10.0, "def": 2.0, "hp": 15.0, "cult": 1.05,
		"desc": "刻有基础聚灵阵纹的青钢长剑，低阶剑修最趁手的兵刃。",
	},
	"spirit_pendant": {
		"name": "聚灵玉坠", "tier": 1, "price": 75,
		"atk": 3.0, "def": 4.0, "hp": 30.0, "cult": 1.18,
		"desc": "黄阶聚灵法器，运功打坐时可汇聚周遭游离灵气。",
	},
	"iron_mirror": {
		"name": "黑铁护心镜", "tier": 1, "price": 70,
		"atk": 2.0, "def": 9.0, "hp": 55.0, "cult": 1.0,
		"desc": "刻满符文的护心宝镜，极大提升抗击打与容错能力。",
	},
	"fox_lantern": {
		"name": "青丘狐火灯", "tier": 2, "price": 185,
		"atk": 16.0, "def": 6.0, "hp": 45.0, "cult": 1.22,
		"desc": "青丘狐族炼制的玄阶灵宝，幽火护体并提升灵气亲和。",
	},
	"judge_brush": {
		"name": "幽冥判官笔", "tier": 2, "price": 195,
		"atk": 20.0, "def": 8.0, "hp": 50.0, "cult": 1.15,
		"desc": "冥界玄阶魂器，一笔勾魂，锋芒阴寒逼人。",
	},
	"blood_saber": {
		"name": "玄铁血刃", "tier": 2, "price": 200,
		"atk": 24.0, "def": 4.0, "hp": 40.0, "cult": 1.12,
		"desc": "饮血淬火而成的魔道利刃，攻势凶猛凌厉。",
	},
	"thunder_seal": {
		"name": "紫电雷鸣印", "tier": 3, "price": 430,
		"atk": 34.0, "def": 14.0, "hp": 90.0, "cult": 1.25,
		"desc": "地阶雷属性法印，内蕴狂暴紫电，攻防兼备。",
	},
	"soul_banner": {
		"name": "万魂聚煞幡", "tier": 3, "price": 460,
		"atk": 40.0, "def": 10.0, "hp": 110.0, "cult": 1.32,
		"desc": "魔道地阶凶宝，祭炼万魂助涨攻伐与修炼威能。",
	},
	"jade_orb": {
		"name": "定风琉璃珠", "tier": 3, "price": 440,
		"atk": 22.0, "def": 24.0, "hp": 150.0, "cult": 1.28,
		"desc": "仙家护身灵珠，稳固护体气血并大增灵气吸收。",
	},
	"taibai_sword": {
		"name": "太白流光剑", "tier": 4, "price": 960,
		"atk": 64.0, "def": 20.0, "hp": 140.0, "cult": 1.35,
		"desc": "天阶飞剑仙宝，出鞘流光万里，剑意凌绝。",
	},
	"demon_pagoda": {
		"name": "九幽镇魔塔", "tier": 4, "price": 980,
		"atk": 52.0, "def": 36.0, "hp": 220.0, "cult": 1.4,
		"desc": "天阶重宝，可镇压心魔反噬并赋予厚重如山的护身之力。",
	},
	"star_astrolabe": {
		"name": "星轨浑天仪", "tier": 6, "price": 4600,
		"atk": 110.0, "def": 60.0, "hp": 360.0, "cult": 1.75,
		"desc": "神界遗宝，掌周天星斗运转，令修炼与战力跃升至神明之境！",
	},
	"taichu_blade": {
		"name": "太初断穹剑", "tier": 6, "price": 5000,
		"atk": 145.0, "def": 45.0, "hp": 280.0, "cult": 1.6,
		"desc": "太初神墟沉睡的无上神兵，剑锋所指法则俱碎！",
	},
}


static func tier_name(tier: int) -> String:
	return TIER_NAMES[clampi(tier, 0, TIER_NAMES.size() - 1)]


static func tier_color(tier: int) -> Color:
	return TIER_COLORS[clampi(tier, 0, TIER_COLORS.size() - 1)]


static func format_item(d: Dictionary) -> String:
	return "【%s】%s" % [tier_name(int(d.get("tier", 0))), str(d.get("name", ""))]


static func xinfas_by_max_tier(max_tier: int, min_tier := 0) -> Array:
	var out := []
	for k in XINFAS:
		var t := int(XINFAS[k]["tier"])
		if t >= min_tier and t <= max_tier:
			out.append(k)
	return out


static func gongfas_by_max_tier(max_tier: int, min_tier := 0) -> Array:
	var out := []
	for k in GONGFAS:
		var t := int(GONGFAS[k]["tier"])
		if t >= min_tier and t <= max_tier:
			out.append(k)
	return out


static func treasures_by_max_tier(max_tier: int, min_tier := 0) -> Array:
	var out := []
	for k in TREASURES:
		var t := int(TREASURES[k]["tier"])
		if t >= min_tier and t <= max_tier:
			out.append(k)
	return out
