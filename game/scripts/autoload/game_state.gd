extends Node
## 全局游戏状态：凡人开局、心法主动运功修炼（绝非自动挂机）、品阶功法与宝器、
## 出身命格、正魔路线、业力/通缉、魂伤、心魔、存档。

signal changed
signal message(text: String, color: Color)
signal realm_changed
signal path_changed

const SAVE_PATH := "user://save_slot0.json"
const LINGEN := [
	{"name": "天灵根", "mult": 1.5, "weight": 5},
	{"name": "双灵根", "mult": 1.2, "weight": 25},
	{"name": "三灵根", "mult": 1.0, "weight": 50},
	{"name": "伪灵根", "mult": 0.8, "weight": 20},
]

# ---- 修炼（必须装备心法并主动运功） ----
var realm_idx := 0
var stage := 0
var xiuwei := 0.0
var lingen := 2
var meditating := false
var region_qi_mult := 1.0

# ---- 身世、心法、功法、宝器（带品阶） ----
var origin := ""
var destiny_tags: Array = []
var equipped_xinfa := ""
var owned_xinfas: Array = []
var equipped_gongfa := "mortal_sword"
var owned_gongfas: Array = ["mortal_sword"]
var equipped_treasure := ""
var owned_treasures: Array = []
var treasure_refine := {}  # id -> int (0..5)
var encounters_done := 0

# ---- 正魔与流派 ----
var demonic := false
var school := "sword"  # "sword" 剑修 | "thunder" 雷法修 | "demon" 噬魂流
var karma := 0
var gongde := 0
var heart_demon := 0.0
var soul_injury_until := 0.0
var concealed := false  # 敛息

# ---- 资源 ----
var lingshi := 40
var herbs := 0
var soul_crystals := 0
var pills := {"juqi": 0, "huiyuan": 1, "guhun": 0}
var lundao_points := 0

# ---- 统计 / 进度 / 六界破界令 / NPC 好感 ----
const PASS_NAMES := {
	"luoxia_pass": "落霞通行令",
	"yaojie_pass": "青丘妖界符",
	"mingjie_pass": "幽冥引魂牌",
	"mojie_pass": "九幽魔令",
	"xianjie_pass": "飞升接引玉符",
	"shenjie_key": "太初神匙",
}
var realm_passes: Array = []
var npc_affinity: Dictionary = {}
var kills := 0
var souls_devoured := 0
var flags := {}
var current_region := "qingyun"
var pending_offline := 0.0
var has_save := false

var _karma_decay_acc := 0.0
var _heart_decay_acc := 0.0
var _autosave_acc := 0.0
var autosave_enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_inputs()
	has_save = FileAccess.file_exists(SAVE_PATH)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	tick(delta)
	_autosave_acc += delta
	if autosave_enabled and _autosave_acc > 30.0:
		_autosave_acc = 0.0
		save_game()


## 修炼推进：只有装配心法并处于主动运功状态才会增长修为（取消无脑自动挂机）
func tick(delta: float) -> void:
	var req := required()
	var rate := cultivation_rate()
	if rate > 0.0 and xiuwei < req:
		xiuwei = minf(req, xiuwei + rate * delta)
	_karma_decay_acc += delta
	if _karma_decay_acc >= 20.0:
		_karma_decay_acc = 0.0
		if karma > 0:
			karma -= 1
	_heart_decay_acc += delta
	if _heart_decay_acc >= 30.0:
		_heart_decay_acc = 0.0
		heart_demon = maxf(0.0, heart_demon - 1.0)
	changed.emit()


# ============================================================
# 凡人身份 & 心法修炼
# ============================================================
func is_mortal() -> bool:
	return equipped_xinfa == "" and realm_idx == 0 and stage == 0 and xiuwei <= 0.01


func required() -> float:
	return RealmData.required_xiuwei(realm_idx, stage)


func is_bottleneck() -> bool:
	return not is_mortal() and xiuwei >= required() - 0.001


func is_soul_injured() -> bool:
	return Time.get_unix_time_from_system() < soul_injury_until


func soul_injury_left() -> float:
	return maxf(0.0, soul_injury_until - Time.get_unix_time_from_system())


## 当前已装备心法的运功修炼速率（未装心法为 0）
func xinfa_rate() -> float:
	if equipped_xinfa == "" or not CodexData.XINFAS.has(equipped_xinfa):
		return 0.0
	var xf: Dictionary = CodexData.XINFAS[equipped_xinfa]
	var r := RealmData.BASE_RATE * pow(2.6, realm_idx) * (1.0 + 0.15 * stage)
	r *= float(xf["rate"])
	r *= float(LINGEN[lingen]["mult"])
	r *= region_qi_mult
	if origin != "" and CodexData.ORIGINS.has(origin):
		r *= float(CodexData.ORIGINS[origin]["cult_mult"])
	if equipped_treasure != "" and CodexData.TREASURES.has(equipped_treasure):
		var tr: Dictionary = CodexData.TREASURES[equipped_treasure]
		var ref_lv := int(treasure_refine.get(equipped_treasure, 0))
		r *= float(tr.get("cult", 1.0)) * (1.0 + 0.05 * ref_lv)
	if demonic:
		r *= RealmData.DEMON_RATE_MULT
	if is_soul_injured():
		r *= RealmData.SOUL_INJURY_MULT
	return r * RealmData.MEDITATE_MULT


## 实际每秒修为增长：仅当装备心法且主动打坐运功时生效（不自动挂机！）
func cultivation_rate() -> float:
	if not meditating or equipped_xinfa == "":
		return 0.0
	return xinfa_rate()


func add_xiuwei(amount: float, source := "") -> void:
	var before := xiuwei
	xiuwei = minf(required(), xiuwei + amount)
	if source != "" and xiuwei > before:
		say("%s：修为 +%d" % [source, int(xiuwei - before)], Color(0.6, 0.9, 1.0))
	changed.emit()


func display_realm() -> String:
	if is_mortal():
		return "凡人 · 未入仙途"
	return RealmData.full_name(realm_idx, stage, demonic)


func path_title() -> String:
	if is_mortal():
		return "凡尘"
	return "魔道" if demonic else "仙途"


func lingen_name() -> String:
	if is_mortal() and not flags.get("lingen_tested", false):
		return "灵根未测"
	return LINGEN[lingen]["name"]


func origin_name() -> String:
	if origin != "" and CodexData.ORIGINS.has(origin):
		return str(CodexData.ORIGINS[origin]["name"])
	return "布衣凡人"


func add_destiny(tag: String) -> void:
	if tag != "" and not destiny_tags.has(tag):
		destiny_tags.append(tag)
		changed.emit()


func apply_origin(orig_id: String) -> void:
	if not CodexData.ORIGINS.has(orig_id):
		return
	origin = orig_id
	var od: Dictionary = CodexData.ORIGINS[orig_id]
	lingshi = int(od["lingshi"])
	add_destiny(str(od["tag"]))
	var tr: String = str(od.get("treasure", ""))
	if tr != "":
		obtain_treasure(tr, true)
	changed.emit()
	realm_changed.emit()
	save_game()


# ============================================================
# 心法 / 功法 / 宝器（品阶装备与炼器强化）
# ============================================================
func learn_xinfa(id: String, auto_equip := false) -> bool:
	if not CodexData.XINFAS.has(id):
		return false
	if owned_xinfas.has(id):
		lingshi += 45
		say("重复获得 %s，化作灵石 +45" % CodexData.format_item(CodexData.XINFAS[id]), Color(0.95, 0.85, 0.5))
		changed.emit()
		return false
	owned_xinfas.append(id)
	var xf: Dictionary = CodexData.XINFAS[id]
	say("习得心法 %s！" % CodexData.format_item(xf), CodexData.tier_color(int(xf["tier"])))
	if auto_equip or equipped_xinfa == "":
		equip_xinfa(id)
	changed.emit()
	save_game()
	return true


func equip_xinfa(id: String) -> bool:
	if not owned_xinfas.has(id) or not CodexData.XINFAS.has(id):
		return false
	var was_mortal := is_mortal()
	equipped_xinfa = id
	var xf: Dictionary = CodexData.XINFAS[id]
	if was_mortal:
		say("运转 %s，引气入体！你正式踏入【%s】！" % [CodexData.format_item(xf), display_realm()], Color(0.55, 0.95, 1.0))
	else:
		say("切换主修心法：%s（运功效率 ×%.2f）" % [CodexData.format_item(xf), float(xf["rate"])], CodexData.tier_color(int(xf["tier"])))
	if str(xf.get("path", "")) == "demon" and not demonic:
		add_karma(15)
		say("此乃魔道心法，运转之际隐隐滋生煞气（业力 +15，可在修炼面板入魔）。", Color(0.92, 0.45, 0.85))
	realm_changed.emit()
	changed.emit()
	save_game()
	return true


func learn_gongfa(id: String, auto_equip := false) -> bool:
	if not CodexData.GONGFAS.has(id):
		return false
	if owned_gongfas.has(id):
		lingshi += 45
		say("重复领悟 %s，化作灵石 +45" % CodexData.format_item(CodexData.GONGFAS[id]), Color(0.95, 0.85, 0.5))
		changed.emit()
		return false
	owned_gongfas.append(id)
	var gf: Dictionary = CodexData.GONGFAS[id]
	say("习得功法 %s！" % CodexData.format_item(gf), CodexData.tier_color(int(gf["tier"])))
	var cur_tier := int(CodexData.GONGFAS[equipped_gongfa]["tier"]) if CodexData.GONGFAS.has(equipped_gongfa) else -1
	if auto_equip or int(gf["tier"]) > cur_tier:
		equip_gongfa(id)
	changed.emit()
	save_game()
	return true


func equip_gongfa(id: String) -> bool:
	if not owned_gongfas.has(id) or not CodexData.GONGFAS.has(id):
		return false
	equipped_gongfa = id
	var gf: Dictionary = CodexData.GONGFAS[id]
	var new_set := str(gf["set"])
	if new_set == "demon" and not demonic:
		school = "demon"
		add_karma(10)
	else:
		school = new_set
	say("装配攻伐功法：%s（攻击倍率 ×%.2f）" % [CodexData.format_item(gf), float(gf["atk_mult"])], CodexData.tier_color(int(gf["tier"])))
	path_changed.emit()
	realm_changed.emit()
	changed.emit()
	save_game()
	return true


func obtain_treasure(id: String, auto_equip := false) -> bool:
	if not CodexData.TREASURES.has(id):
		return false
	if owned_treasures.has(id):
		lingshi += 55
		say("重复得获 %s，折换灵石 +55" % CodexData.format_item(CodexData.TREASURES[id]), Color(0.95, 0.85, 0.5))
		changed.emit()
		return false
	owned_treasures.append(id)
	var tr: Dictionary = CodexData.TREASURES[id]
	say("得获宝器 %s！" % CodexData.format_item(tr), CodexData.tier_color(int(tr["tier"])))
	var cur_tier := int(CodexData.TREASURES[equipped_treasure]["tier"]) if CodexData.TREASURES.has(equipped_treasure) else -1
	if auto_equip or equipped_treasure == "" or int(tr["tier"]) > cur_tier:
		equip_treasure(id)
	changed.emit()
	save_game()
	return true


func equip_treasure(id: String) -> bool:
	if not owned_treasures.has(id) or not CodexData.TREASURES.has(id):
		return false
	equipped_treasure = id
	var tr: Dictionary = CodexData.TREASURES[id]
	var lv := int(treasure_refine.get(id, 0))
	var tag := (" +%d" % lv) if lv > 0 else ""
	say("祭炼佩戴宝器：%s%s" % [CodexData.format_item(tr), tag], CodexData.tier_color(int(tr["tier"])))
	realm_changed.emit()
	changed.emit()
	save_game()
	return true


func refine_treasure(id: String) -> Dictionary:
	if not owned_treasures.has(id) or not CodexData.TREASURES.has(id):
		return {"ok": false, "msg": "未拥有该宝器"}
	var lv := int(treasure_refine.get(id, 0))
	if lv >= 5:
		return {"ok": false, "msg": "该宝器已祭炼至圆满（+5）"}
	var tr: Dictionary = CodexData.TREASURES[id]
	var cost := 50 + int(tr["tier"]) * 45 + lv * 55
	if lingshi < cost:
		return {"ok": false, "msg": "灵石不足（需要 %d 灵石）" % cost}
	lingshi -= cost
	treasure_refine[id] = lv + 1
	realm_changed.emit()
	changed.emit()
	save_game()
	return {"ok": true, "msg": "%s 炼器升阶成功！当前强化 +%d（属性全面提升 +15%%）" % [CodexData.format_item(tr), lv + 1]}


func xinfa_label() -> String:
	if equipped_xinfa == "" or not CodexData.XINFAS.has(equipped_xinfa):
		return "无心法（需寻机缘获得）"
	return CodexData.format_item(CodexData.XINFAS[equipped_xinfa])


func gongfa_label() -> String:
	if equipped_gongfa == "" or not CodexData.GONGFAS.has(equipped_gongfa):
		return "凡人拳脚"
	return CodexData.format_item(CodexData.GONGFAS[equipped_gongfa])


func treasure_label() -> String:
	if equipped_treasure == "" or not CodexData.TREASURES.has(equipped_treasure):
		return "未佩戴宝器"
	var lv := int(treasure_refine.get(equipped_treasure, 0))
	return CodexData.format_item(CodexData.TREASURES[equipped_treasure]) + ((" +%d" % lv) if lv > 0 else "")


func _has_demonic_manual() -> bool:
	for x in owned_xinfas:
		if CodexData.XINFAS.has(x) and str(CodexData.XINFAS[x].get("path", "")) == "demon":
			return true
	for g in owned_gongfas:
		if CodexData.GONGFAS.has(g) and str(CodexData.GONGFAS[g].get("set", "")) == "demon":
			return true
	return false


# ============================================================
# 突破
# ============================================================
func try_minor_breakthrough() -> Dictionary:
	if is_mortal():
		return {"ok": false, "reason": "凡躯尚未习得心法，无法引气突破"}
	if not is_bottleneck():
		return {"ok": false, "reason": "修为尚未圆满"}
	if stage >= 3:
		return {"ok": false, "reason": "需前往法台进行大境界突破（心境试炼）"}
	var chance := 0.9 if not demonic else 0.82
	if randf() < chance:
		stage += 1
		xiuwei = 0.0
		say("突破成功！当前境界：%s" % display_realm(), Color(1.0, 0.85, 0.3))
		realm_changed.emit()
		changed.emit()
		save_game()
		return {"ok": true}
	xiuwei *= 0.9
	if demonic:
		heart_demon += 8.0
	say("突破失败，真元逆流，修为受损。", Color(1.0, 0.4, 0.4))
	changed.emit()
	return {"ok": false, "reason": "突破失败"}


func major_requirements() -> Dictionary:
	var r := RealmData.realm(realm_idx)
	return {"herbs": r["break_herbs"], "souls": r["break_souls"]}


func can_major_breakthrough() -> Dictionary:
	if is_mortal():
		return {"ok": false, "reason": "需先习得心法并修炼至炼气圆满"}
	if stage < 3 or not is_bottleneck():
		return {"ok": false, "reason": "需达到%s圆满且修为已满" % RealmData.realm_name(realm_idx, demonic)}
	if realm_idx >= RealmData.REALMS.size() - 1:
		return {"ok": false, "reason": "已登临太初绝巅"}
	var req := major_requirements()
	if herbs >= req["herbs"]:
		return {"ok": true, "cost": "herbs"}
	if demonic and soul_crystals >= req["souls"]:
		return {"ok": true, "cost": "souls"}
	var t := "需要灵草 ×%d" % req["herbs"]
	if demonic:
		t += " 或 魂晶 ×%d" % req["souls"]
	return {"ok": false, "reason": t}


func complete_major_breakthrough() -> void:
	var chk := can_major_breakthrough()
	if not chk["ok"]:
		return
	var req := major_requirements()
	if chk["cost"] == "herbs":
		herbs -= req["herbs"]
	else:
		soul_crystals -= req["souls"]
	realm_idx += 1
	stage = 0
	xiuwei = 0.0
	say("心魔已破，境界大成！晋升 %s" % display_realm(), Color(1.0, 0.85, 0.3))
	realm_changed.emit()
	changed.emit()
	save_game()


func fail_major_breakthrough() -> void:
	xiuwei *= 0.8
	heart_demon += 10.0
	say("心境试炼失败，修为跌落两成。", Color(1.0, 0.4, 0.4))
	changed.emit()


# ============================================================
# 正魔抉择
# ============================================================
func can_enter_demonic() -> Dictionary:
	if demonic:
		return {"ok": false, "reason": "已是魔修"}
	if realm_idx < 1 and not _has_demonic_manual() and not flags.get("debug_unlock_demon", false):
		return {"ok": false, "reason": "需筑基期，或通过奇遇/黑市获得魔道心法功法方可入魔"}
	return {"ok": true}


func enter_demonic() -> void:
	if not can_enter_demonic()["ok"]:
		return
	demonic = true
	concealed = false
	heart_demon = 20.0
	flags["ever_demonic"] = true
	if owned_xinfas.is_empty():
		owned_xinfas.append("chixue_yangsha")
		equipped_xinfa = "chixue_yangsha"
	if not owned_gongfas.has("xuesha_shihun"):
		owned_gongfas.append("xuesha_shihun")
	equipped_gongfa = "xuesha_shihun"
	school = "demon"
	say("你踏入魔道……血气翻涌，噬魂夺元速度倍增，但正道天地已不容你。", Color(0.85, 0.3, 0.9))
	path_changed.emit()
	realm_changed.emit()
	changed.emit()
	save_game()


func leave_demonic() -> void:
	if not demonic:
		return
	demonic = false
	concealed = false
	if realm_idx > 0:
		realm_idx -= 1
		stage = 3
	xiuwei = 0.0
	soul_crystals = 0
	karma = 0
	heart_demon = 0.0
	school = "sword"
	equipped_gongfa = "mortal_sword"
	say("你散去魔功，回头是岸。境界跌落至 %s。" % display_realm(), Color(0.7, 0.9, 1.0))
	path_changed.emit()
	realm_changed.emit()
	changed.emit()
	save_game()


func wanted_level() -> int:
	return RealmData.wanted_level(karma)


func add_karma(n: int) -> void:
	var before := wanted_level()
	karma = maxi(0, karma + n)
	var after := wanted_level()
	if after > before:
		say("业力加深，通缉等级：%s" % RealmData.WANTED_NAMES[after], Color(1.0, 0.3, 0.3))
	changed.emit()


func devour_soul(target_realm: int, soul_quality: int, is_mortal_tgt := false, realm_mult := 1.0) -> Dictionary:
	var diff := realm_idx - target_realm
	var gain := RealmData.required_xiuwei(target_realm, 1) * (0.18 + 0.08 * soul_quality) * realm_mult
	var karma_gain := 25 + 15 * soul_quality
	if is_mortal_tgt:
		karma_gain *= 4
	if diff >= 2:
		gain = 0.0
		karma_gain *= 5
	var crystals := int(round((1 + soul_quality) * realm_mult))
	add_xiuwei(gain)
	soul_crystals += crystals if gain > 0.0 else 0
	souls_devoured += 1
	heart_demon += 6.0
	add_karma(karma_gain)
	if heart_demon >= 100.0:
		_qi_deviation()
	changed.emit()
	return {"xiuwei": gain, "crystals": crystals, "karma": karma_gain}


func purify_soul(target_realm: int, realm_mult := 1.0) -> void:
	gongde += int(round((5 + 3 * target_realm) * realm_mult))
	add_xiuwei(RealmData.required_xiuwei(target_realm, 0) * 0.06 * realm_mult, "超度亡魂")


func set_school(s: String) -> void:
	if s != "sword" and s != "thunder":
		return
	school = s
	say("招式流派切换为：%s" % ("正道剑修" if s == "sword" else "法修·天雷诀"), Color(0.7, 0.9, 1.0))
	path_changed.emit()
	changed.emit()
	save_game()


func wash_karma(amount: int) -> void:
	karma = maxi(0, karma - amount)
	heart_demon = maxf(0.0, heart_demon - 20.0)
	say("忘川涤魂，业力减轻（当前业力 %d）" % karma, Color(0.65, 0.9, 1.0))
	changed.emit()


func _qi_deviation() -> void:
	heart_demon = 60.0
	xiuwei *= 0.85
	say("心魔反噬，走火入魔！修为折损一成半。", Color(1.0, 0.2, 0.3))


func apply_soul_injury(seconds: float) -> void:
	var now := Time.get_unix_time_from_system()
	soul_injury_until = maxf(soul_injury_until, now) + seconds
	xiuwei *= 0.95
	say("你被摄去一缕魂魄，陷入【魂伤】：修炼速度 -30%", Color(0.75, 0.55, 1.0))
	changed.emit()


func cure_soul_injury() -> void:
	soul_injury_until = 0.0
	changed.emit()


# ============================================================
# 战斗属性（叠加 境界 + 出身 + 心法 + 功法品阶 + 宝器及炼器强化）
# ============================================================
func player_stats() -> Dictionary:
	var s := RealmData.stats_for(realm_idx, stage)
	if is_mortal():
		s["hp"] *= 0.72
		s["qi"] *= 0.5
		s["atk"] *= 0.75
	if origin != "" and CodexData.ORIGINS.has(origin):
		var od: Dictionary = CodexData.ORIGINS[origin]
		s["hp"] *= float(od["hp_mult"])
		s["atk"] *= float(od["atk_mult"])
	if equipped_xinfa != "" and CodexData.XINFAS.has(equipped_xinfa):
		var xf: Dictionary = CodexData.XINFAS[equipped_xinfa]
		s["hp"] += float(xf["hp_bonus"])
		s["qi"] += float(xf["qi_bonus"])
		s["atk"] += float(xf["atk_bonus"])
	if equipped_gongfa != "" and CodexData.GONGFAS.has(equipped_gongfa):
		var gf: Dictionary = CodexData.GONGFAS[equipped_gongfa]
		s["atk"] *= float(gf["atk_mult"])
	if equipped_treasure != "" and CodexData.TREASURES.has(equipped_treasure):
		var tr: Dictionary = CodexData.TREASURES[equipped_treasure]
		var mult := 1.0 + 0.15 * float(treasure_refine.get(equipped_treasure, 0))
		s["atk"] += float(tr["atk"]) * mult
		s["def"] += float(tr["def"]) * mult
		s["hp"] += float(tr["hp"]) * mult
	if demonic:
		s["atk"] *= 1.12
		s["def"] *= 0.95
	return s


# ============================================================
# 物品
# ============================================================
const SHOP := {
	"juqi": {"name": "聚气丹", "price": 30, "desc": "服用后立即获得修为（需已习得心法）"},
	"huiyuan": {"name": "回元丹", "price": 20, "desc": "战斗中恢复气血与真元"},
	"guhun": {"name": "固魂丹", "price": 60, "desc": "治愈魂伤"},
}


func buy(item: String) -> bool:
	var price: int = SHOP[item]["price"]
	if demonic and wanted_level() >= 1:
		price *= 2
	if lingshi < price:
		say("灵石不足", Color(1, 0.5, 0.4))
		return false
	lingshi -= price
	pills[item] = pills.get(item, 0) + 1
	say("购得 %s" % SHOP[item]["name"], Color(0.9, 0.9, 0.6))
	changed.emit()
	return true


func buy_black_market(item: String, use_crystal := false) -> bool:
	if use_crystal:
		var cost := 2 if item == "huiyuan" else (3 if item == "juqi" else 4)
		if soul_crystals < cost:
			say("魂晶不足", Color(0.9, 0.5, 0.8))
			return false
		soul_crystals -= cost
		pills[item] = pills.get(item, 0) + 1
		say("以 %d 魂晶换得 %s" % [cost, SHOP[item]["name"]], Color(0.85, 0.55, 1.0))
		changed.emit()
		return true
	var price: int = SHOP[item]["price"]
	if lingshi < price:
		say("灵石不足", Color(1, 0.5, 0.4))
		return false
	lingshi -= price
	pills[item] = pills.get(item, 0) + 1
	say("在黑市购得 %s" % SHOP[item]["name"], Color(0.9, 0.75, 0.95))
	changed.emit()
	return true


func use_pill(item: String) -> bool:
	if pills.get(item, 0) <= 0:
		return false
	if item == "juqi" and equipped_xinfa == "":
		say("凡躯未习心法，无法炼化聚气丹灵力！请先获取心法。", Color(1, 0.65, 0.4))
		return false
	pills[item] -= 1
	match item:
		"juqi":
			add_xiuwei(required() * 0.25, "聚气丹")
		"guhun":
			cure_soul_injury()
			say("魂魄归位，魂伤痊愈。", Color(0.7, 0.9, 1.0))
	changed.emit()
	return true


func say(text: String, color := Color.WHITE) -> void:
	message.emit(text, color)


# ============================================================
# 六界破界限制 / 通行令牌 / NPC 羁绊 / 随身炼丹
# ============================================================
func has_pass(pass_id: String) -> bool:
	return realm_passes.has(pass_id)


func pass_name(pass_id: String) -> String:
	return str(PASS_NAMES.get(pass_id, pass_id))


func grant_pass(pass_id: String) -> bool:
	if not PASS_NAMES.has(pass_id):
		return false
	if realm_passes.has(pass_id):
		lingshi += 40
		say("重复得获【%s】，折换灵石 +40" % pass_name(pass_id), Color(0.96, 0.86, 0.50))
		changed.emit()
		return false
	realm_passes.append(pass_id)
	say("获得破界令牌：【%s】！对应界域结界已为你敞开！" % pass_name(pass_id), Color(1.0, 0.88, 0.42))
	changed.emit()
	save_game()
	return true


func get_affinity(npc_name: String) -> int:
	return int(npc_affinity.get(npc_name, 0))


func add_affinity(npc_name: String, pts: int) -> int:
	var cur := get_affinity(npc_name) + pts
	npc_affinity[npc_name] = cur
	changed.emit()
	return cur


## 凡人未习心法无法催动御剑术冲破云层
func can_ascend_cloud_sea() -> Dictionary:
	if equipped_xinfa == "":
		return {
			"ok": false,
			"reason": "你仍是一介未修心法的凡人，无法御剑冲破云海！请先在青云山麓拜师、淘货或探索奇遇习得【心法】。",
		}
	return {"ok": true, "reason": ""}


## 六界进入门槛：既可通过提升修为境界强破界壁，也可凭探索/交易/首领掉落的破界令牌或特殊身份提前破界！
func can_enter_region(region_id: String) -> Dictionary:
	match region_id:
		"qingyun":
			return {"ok": true, "reason": "", "short": "已开放"}
		"luoxia":
			if equipped_xinfa != "" or has_pass("luoxia_pass"):
				return {"ok": true, "reason": "", "short": "已开放"}
			return {
				"ok": false,
				"reason": "凡躯尚未引气，落霞峡谷血煞横行！需先习得任意【心法】或购得【落霞通行令】。",
				"short": "需习心法 / 落霞通行令",
			}
		"yaojie":
			if realm_idx >= 1 or has_pass("yaojie_pass"):
				return {"ok": true, "reason": "", "short": "已开放"}
			return {
				"ok": false,
				"reason": "青丘妖障笼罩界门！需修为达【筑基/凝魄期】或持有【青丘妖界符】方可破界进入。",
				"short": "需筑基期 / 青丘妖界符",
			}
		"mingjie":
			if realm_idx >= 1 or demonic or is_soul_injured() or has_pass("mingjie_pass"):
				return {"ok": true, "reason": "", "short": "已开放"}
			return {
				"ok": false,
				"reason": "幽冥鬼门关生人勿近！需【筑基/凝魄期】、踏入魔道、身负魂伤或持有【幽冥引魂牌】。",
				"short": "需筑基/入魔 / 引魂牌",
			}
		"mojie":
			if realm_idx >= 2 or demonic or has_pass("mojie_pass"):
				return {"ok": true, "reason": "", "short": "已开放"}
			return {
				"ok": false,
				"reason": "九幽魔域血煞界壁暴烈异常！需【金丹/结煞期】、踏入魔道或持有【九幽魔令】。",
				"short": "需金丹/魔修 / 九幽魔令",
			}
		"xianjie":
			if realm_idx >= 3 or has_pass("xianjie_pass"):
				return {"ok": true, "reason": "", "short": "已开放"}
			return {
				"ok": false,
				"reason": "南天云海罡风凛冽！需修为达【元婴/化魔期】或持有【飞升接引玉符】方可登仙。",
				"short": "需元婴期 / 接引玉符",
			}
		"shenjie":
			if (realm_idx >= 4 and has_pass("shenjie_key")) or realm_idx >= 5:
				return {"ok": true, "reason": "", "short": "已开放"}
			return {
				"ok": false,
				"reason": "太初神墟为神界终焉之地！需【化神期 + 太初神匙】或登临【大乘期】强破星渊界壁。",
				"short": "需化神+神匙 / 大乘期",
			}
	return {"ok": true, "reason": "", "short": "已开放"}


## 随身炼丹（自由度扩展：随时随地利用灵草与魂晶炼制丹药）
func craft_pill(recipe: String) -> Dictionary:
	match recipe:
		"huiyuan":
			if herbs < 2:
				return {"ok": false, "msg": "灵草不足（炼制回元丹需要 灵草 ×2）"}
			herbs -= 2
			pills["huiyuan"] = pills.get("huiyuan", 0) + 1
			say("丹成香溢！随身炼得【回元丹 ×1】", Color(0.55, 0.96, 0.70))
			changed.emit()
			save_game()
			return {"ok": true, "msg": "成功炼制【回元丹 ×1】（消耗 灵草 ×2）"}
		"juqi":
			if herbs < 3:
				return {"ok": false, "msg": "灵草不足（炼制聚气丹需要 灵草 ×3）"}
			herbs -= 3
			pills["juqi"] = pills.get("juqi", 0) + 1
			say("丹成光华！随身炼得【聚气丹 ×1】", Color(0.58, 0.90, 1.0))
			changed.emit()
			save_game()
			return {"ok": true, "msg": "成功炼制【聚气丹 ×1】（消耗 灵草 ×3）"}
		"guhun":
			if herbs < 3 or lingshi < 15:
				return {"ok": false, "msg": "材料不足（炼制固魂丹需要 灵草 ×3 + 灵石 15）"}
			herbs -= 3
			lingshi -= 15
			pills["guhun"] = pills.get("guhun", 0) + 1
			say("温魂丹成！随身炼得【固魂丹 ×1】", Color(0.75, 0.85, 1.0))
			changed.emit()
			save_game()
			return {"ok": true, "msg": "成功炼制【固魂丹 ×1】（消耗 灵草 ×3 + 灵石 15）"}
		"blood_pill":
			if equipped_xinfa == "":
				return {"ok": false, "msg": "尚未习得心法，贸然吞服噬魂血丹恐爆体而亡！"}
			if soul_crystals < 2:
				return {"ok": false, "msg": "魂晶不足（炼制噬魂血丹需要 魂晶 ×2）"}
			soul_crystals -= 2
			var gain := required() * 0.35
			add_xiuwei(gain, "噬魂血丹")
			add_karma(15)
			heart_demon += 6.0
			if heart_demon >= 100.0:
				_qi_deviation()
			changed.emit()
			save_game()
			return {"ok": true, "msg": "血焰炼丹立服！修为暴涨 +%d（业力 +15，心魔 +6）" % int(gain)}
	return {"ok": false, "msg": "未知丹方"}


# ============================================================
# 存档
# ============================================================
func new_game() -> void:
	realm_idx = 0
	stage = 0
	xiuwei = 0.0
	lingen = _roll_lingen()
	origin = ""
	destiny_tags = []
	equipped_xinfa = ""
	owned_xinfas = []
	equipped_gongfa = "mortal_sword"
	owned_gongfas = ["mortal_sword"]
	equipped_treasure = ""
	owned_treasures = []
	treasure_refine = {}
	encounters_done = 0
	realm_passes = []
	npc_affinity = {}
	demonic = false
	school = "sword"
	karma = 0
	gongde = 0
	heart_demon = 0.0
	soul_injury_until = 0.0
	concealed = false
	lingshi = 40
	herbs = 0
	soul_crystals = 0
	pills = {"juqi": 0, "huiyuan": 1, "guhun": 0}
	lundao_points = 0
	kills = 0
	souls_devoured = 0
	flags = {}
	current_region = "qingyun"
	meditating = false
	pending_offline = 0.0
	save_game()


func _roll_lingen() -> int:
	var total := 0
	for l in LINGEN:
		total += l["weight"]
	var r := randi() % total
	for i in LINGEN.size():
		r -= LINGEN[i]["weight"]
		if r < 0:
			return i
	return 2


func to_dict() -> Dictionary:
	return {
		"version": 5, "realm_idx": realm_idx, "stage": stage, "xiuwei": xiuwei, "lingen": lingen,
		"origin": origin, "destiny_tags": destiny_tags,
		"equipped_xinfa": equipped_xinfa, "owned_xinfas": owned_xinfas,
		"equipped_gongfa": equipped_gongfa, "owned_gongfas": owned_gongfas,
		"equipped_treasure": equipped_treasure, "owned_treasures": owned_treasures,
		"treasure_refine": treasure_refine, "encounters_done": encounters_done,
		"realm_passes": realm_passes, "npc_affinity": npc_affinity,
		"demonic": demonic, "school": school, "karma": karma, "gongde": gongde, "heart_demon": heart_demon,
		"soul_injury_until": soul_injury_until, "lingshi": lingshi, "herbs": herbs,
		"soul_crystals": soul_crystals, "pills": pills, "lundao_points": lundao_points,
		"kills": kills, "souls_devoured": souls_devoured, "flags": flags,
		"current_region": current_region, "meditating": meditating,
		"saved_at": Time.get_unix_time_from_system(),
	}


func from_dict(d: Dictionary) -> void:
	realm_idx = int(d.get("realm_idx", 0))
	stage = int(d.get("stage", 0))
	xiuwei = float(d.get("xiuwei", 0.0))
	lingen = int(d.get("lingen", 2))
	origin = str(d.get("origin", ""))
	destiny_tags = Array(d.get("destiny_tags", []))
	equipped_xinfa = str(d.get("equipped_xinfa", ""))
	owned_xinfas = Array(d.get("owned_xinfas", []))
	equipped_gongfa = str(d.get("equipped_gongfa", "mortal_sword"))
	owned_gongfas = Array(d.get("owned_gongfas", ["mortal_sword"]))
	if not owned_gongfas.has("mortal_sword"):
		owned_gongfas.insert(0, "mortal_sword")
	equipped_treasure = str(d.get("equipped_treasure", ""))
	owned_treasures = Array(d.get("owned_treasures", []))
	treasure_refine = d.get("treasure_refine", {})
	encounters_done = int(d.get("encounters_done", 0))
	realm_passes = Array(d.get("realm_passes", []))
	npc_affinity = d.get("npc_affinity", {})
	demonic = bool(d.get("demonic", false))
	school = str(d.get("school", "sword"))
	karma = int(d.get("karma", 0))
	gongde = int(d.get("gongde", 0))
	heart_demon = float(d.get("heart_demon", 0.0))
	soul_injury_until = float(d.get("soul_injury_until", 0.0))
	lingshi = int(d.get("lingshi", 40))
	herbs = int(d.get("herbs", 0))
	soul_crystals = int(d.get("soul_crystals", 0))
	pills = d.get("pills", pills)
	for k in pills.keys():
		pills[k] = int(pills[k])
	lundao_points = int(d.get("lundao_points", 0))
	kills = int(d.get("kills", 0))
	souls_devoured = int(d.get("souls_devoured", 0))
	flags = d.get("flags", {})
	current_region = str(d.get("current_region", "qingyun"))
	var was_med := bool(d.get("meditating", false))
	meditating = false
	# 离线闭关收益：仅当离线前正在运功打坐且装备了心法才生效！
	var saved_at := float(d.get("saved_at", Time.get_unix_time_from_system()))
	var elapsed := clampf(Time.get_unix_time_from_system() - saved_at, 0.0, RealmData.OFFLINE_CAP_SEC)
	pending_offline = 0.0
	if was_med and equipped_xinfa != "" and elapsed > 60.0:
		var before := xiuwei
		xiuwei = minf(required(), xiuwei + xinfa_rate() * elapsed * 0.45)
		pending_offline = xiuwei - before


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict(), "\t"))
		has_save = true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return false
	from_dict(d)
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and autosave_enabled:
		save_game()


# ============================================================
# 输入映射
# ============================================================
func _setup_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "dodge": [KEY_SHIFT], "descend": [KEY_CTRL],
		"attack": [KEY_J], "block": [KEY_K],
		"skill_1": [KEY_Q, KEY_1], "skill_2": [KEY_E, KEY_2], "skill_3": [KEY_R, KEY_3],
		"interact": [KEY_F], "lock_on": [KEY_TAB], "ascend": [KEY_T], "fly": [KEY_V],
		"panel": [KEY_C], "potion": [KEY_H], "meditate": [KEY_Z], "menu": [KEY_ESCAPE],
	}
	var mouse := {"attack": MOUSE_BUTTON_LEFT, "block": MOUSE_BUTTON_RIGHT, "lock_on": MOUSE_BUTTON_MIDDLE}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	for action in mouse:
		var mb := InputEventMouseButton.new()
		mb.button_index = mouse[action]
		InputMap.action_add_event(action, mb)
