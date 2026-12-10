extends Node
## 全局游戏状态：凡人开局、心法主动运功修炼（绝非自动挂机）、品阶功法与宝器、
## 出身命格、正魔路线、业力/通缉、魂伤、心魔、存档。

signal changed
signal message(text: String, color: Color)
signal realm_changed
signal path_changed
signal settings_changed

const SAVE_PATH := "user://save_slot0.json"
const LINGEN := [
	{"name": "天灵根", "mult": 1.5, "weight": 5},
	{"name": "双灵根", "mult": 1.2, "weight": 25},
	{"name": "三灵根", "mult": 1.0, "weight": 50},
	{"name": "伪灵根", "mult": 0.8, "weight": 20},
]

const CAVE_NAMES := ["未开辟", "青石灵窟", "灵泉洞府", "聚灵仙府", "洞天福地", "太初神府"]
const SECT_RANKS := ["红尘散修", "外门弟子", "内门精英", "真传弟子", "护法长老"]
const CROP_DEFS := {
	"spirit_herb": {"name": "青灵草种", "cost": 8, "grow_sec": 55.0, "herbs": 4, "cores": 0, "souls": 0, "desc": "成熟收获 灵草×4"},
	"jade_lotus": {"name": "冰心雪莲", "cost": 22, "grow_sec": 85.0, "herbs": 8, "cores": 1, "souls": 0, "desc": "成熟收获 灵草×8 + 妖丹×1"},
	"blood_flower": {"name": "彼岸血昙", "cost": 18, "grow_sec": 70.0, "herbs": 3, "cores": 0, "souls": 2, "desc": "成熟收获 灵草×3 + 魂晶×2"},
}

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

# ---- 洞府 / 灵田 / 宗门职位 / 世界进度 ----
var cave_level := 0          # 0..5
var cave_array_lv := 0       # 聚灵阵 0..5
var cave_furnace_lv := 0     # 炼丹炉 0..5
var cave_plots: Array = []   # 4 块灵田
var sect_rank := 0           # 0..4
var beast_cores := 0         # 妖丹
var beasts_slain := 0
var secret_clears := 0
var tribulations_cleared := 0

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
var pills := {"juqi": 0, "huiyuan": 1, "guhun": 0, "dujie": 0}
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
var discovered_pois: Dictionary = {}
var active_bounty: Dictionary = {}
var bounties_done := 0
var chests_opened := 0
var veins_mined := 0
var events_cleared := 0
var kills := 0
var souls_devoured := 0
var flags := {}
var current_region := "qingyun"
var pending_offline := 0.0
var has_save := false

# ---- 画面/音频设置（持久化） ----
var graphics_quality := 1    # 0 省电流畅 | 1 均衡推荐 | 2 极清仙境
var audio_master := 0.85
var audio_bgm := 0.55
var audio_sfx := 0.90

var _karma_decay_acc := 0.0
var _heart_decay_acc := 0.0
var _autosave_acc := 0.0
var autosave_enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_inputs()
	_ensure_plots()
	has_save = FileAccess.file_exists(SAVE_PATH)


func _ensure_plots() -> void:
	while cave_plots.size() < 4:
		cave_plots.append({"crop": "", "progress": 0.0, "grow_sec": 60.0})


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
	# 洞府灵田自然生长（运功/探索皆推进，打坐运功 1.5x 催熟）
	if cave_level > 0:
		var grow_mult := (1.5 if meditating else 1.0) * (1.0 + 0.15 * cave_level)
		for p in cave_plots:
			if str(p.get("crop", "")) != "":
				p["progress"] = minf(float(p.get("grow_sec", 60.0)), float(p.get("progress", 0.0)) + delta * grow_mult)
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
	if cave_level > 0:
		r *= 1.0 + 0.10 * cave_level + 0.25 * cave_array_lv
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


## 随身炼丹（自由度扩展：支持洞府丹炉双倍成丹暴击 + 渡劫护心丹）
func craft_pill(recipe: String) -> Dictionary:
	var double_chance := 0.12 * float(cave_furnace_lv)
	var bonus := 1 if (double_chance > 0.0 and randf() < double_chance) else 0
	var amt := 1 + bonus
	var crit_txt := "【丹炉极品双成！】" if bonus > 0 else ""
	var am := get_node_or_null("/root/AudioMgr")
	match recipe:
		"huiyuan":
			if herbs < 2:
				return {"ok": false, "msg": "灵草不足（炼制回元丹需要 灵草 ×2）"}
			herbs -= 2
			pills["huiyuan"] = pills.get("huiyuan", 0) + amt
			if am and am.has_method("play_sfx"):
				am.play_sfx("alchemy")
			say("%s丹成香溢！炼得【回元丹 ×%d】" % [crit_txt, amt], Color(0.55, 0.96, 0.70))
			changed.emit()
			save_game()
			return {"ok": true, "msg": "%s成功炼制【回元丹 ×%d】（消耗 灵草 ×2）" % [crit_txt, amt]}
		"juqi":
			if herbs < 3:
				return {"ok": false, "msg": "灵草不足（炼制聚气丹需要 灵草 ×3）"}
			herbs -= 3
			pills["juqi"] = pills.get("juqi", 0) + amt
			if am and am.has_method("play_sfx"):
				am.play_sfx("alchemy")
			say("%s丹成光华！炼得【聚气丹 ×%d】" % [crit_txt, amt], Color(0.58, 0.90, 1.0))
			changed.emit()
			save_game()
			return {"ok": true, "msg": "%s成功炼制【聚气丹 ×%d】（消耗 灵草 ×3）" % [crit_txt, amt]}
		"guhun":
			if herbs < 3 or lingshi < 15:
				return {"ok": false, "msg": "材料不足（炼制固魂丹需要 灵草 ×3 + 灵石 15）"}
			herbs -= 3
			lingshi -= 15
			pills["guhun"] = pills.get("guhun", 0) + amt
			if am and am.has_method("play_sfx"):
				am.play_sfx("alchemy")
			say("%s温魂丹成！炼得【固魂丹 ×%d】" % [crit_txt, amt], Color(0.75, 0.85, 1.0))
			changed.emit()
			save_game()
			return {"ok": true, "msg": "%s成功炼制【固魂丹 ×%d】（消耗 灵草 ×3 + 灵石 15）" % [crit_txt, amt]}
		"dujie":
			if herbs < 4 or (beast_cores < 1 and lingshi < 60):
				return {"ok": false, "msg": "材料不足（炼制渡劫护心丹需 灵草 ×4 + 妖丹 ×1 或 灵石 60）"}
			herbs -= 4
			if beast_cores >= 1:
				beast_cores -= 1
			else:
				lingshi -= 60
			pills["dujie"] = pills.get("dujie", 0) + amt
			if am and am.has_method("play_sfx"):
				am.play_sfx("alchemy")
			say("%s九霄护心丹成！炼得【渡劫护心丹 ×%d】（渡劫抗雷减伤 55%%）" % [crit_txt, amt], Color(1.0, 0.88, 0.42))
			changed.emit()
			save_game()
			return {"ok": true, "msg": "%s成功炼制【渡劫护心丹 ×%d】" % [crit_txt, amt]}
		"blood_pill":
			if equipped_xinfa == "":
				return {"ok": false, "msg": "尚未习得心法，贸然吞服噬魂血丹恐爆体而亡！"}
			if soul_crystals < 2:
				return {"ok": false, "msg": "魂晶不足（炼制噬魂血丹需要 魂晶 ×2）"}
			soul_crystals -= 2
			var gain := required() * (0.35 + 0.04 * cave_furnace_lv)
			if am and am.has_method("play_sfx"):
				am.play_sfx("soul_devour")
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
# 洞府开辟 / 聚灵阵 / 灵田种植 / 丹炉 / 妖丹祭炼 / 宗门职位
# ============================================================
func cave_name() -> String:
	return CAVE_NAMES[clampi(cave_level, 0, CAVE_NAMES.size() - 1)]


func sect_rank_name() -> String:
	return SECT_RANKS[clampi(sect_rank, 0, SECT_RANKS.size() - 1)]


func cave_upgrade_cost() -> int:
	return 60 if cave_level == 0 else (90 + cave_level * 95)


func open_or_upgrade_cave() -> Dictionary:
	if cave_level >= 5:
		return {"ok": false, "msg": "洞府已臻【太初神府】圆满之境！"}
	var cost := cave_upgrade_cost()
	if lingshi < cost:
		return {"ok": false, "msg": "灵石不足（需要 %d 灵石）" % cost}
	lingshi -= cost
	cave_level += 1
	_ensure_plots()
	var msg := "洞府开辟成功！【%s】落成，解锁聚灵阵、四方灵田与专属丹炉！" % cave_name() if cave_level == 1 else "洞府升阶为【%s】！修炼效率与灵田生长大幅加快！" % cave_name()
	say(msg, Color(1.0, 0.88, 0.42))
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("breakthrough")
	changed.emit()
	save_game()
	return {"ok": true, "msg": msg}


func upgrade_cave_array() -> Dictionary:
	if cave_level <= 0:
		return {"ok": false, "msg": "请先开辟洞府"}
	if cave_array_lv >= 5:
		return {"ok": false, "msg": "聚灵阵已达五阶极境（+125% 运功效率）"}
	if cave_array_lv >= cave_level:
		return {"ok": false, "msg": "聚灵阵阶位不能高于洞府品阶（需先升级洞府）"}
	var cost := 55 + cave_array_lv * 65
	if lingshi < cost:
		return {"ok": false, "msg": "灵石不足（需要 %d 灵石）" % cost}
	lingshi -= cost
	cave_array_lv += 1
	var msg := "聚灵阵升级至 %d 阶！当前心法运功效率额外 +%d%%！" % [cave_array_lv, cave_array_lv * 25]
	say(msg, Color(0.55, 0.94, 1.0))
	changed.emit()
	save_game()
	return {"ok": true, "msg": msg}


func upgrade_cave_furnace() -> Dictionary:
	if cave_level <= 0:
		return {"ok": false, "msg": "请先开辟洞府"}
	if cave_furnace_lv >= 5:
		return {"ok": false, "msg": "炼丹炉已达五阶神鼎（60% 双倍成丹）"}
	if cave_furnace_lv >= cave_level:
		return {"ok": false, "msg": "丹炉阶位不能高于洞府品阶（需先升级洞府）"}
	var cost := 50 + cave_furnace_lv * 60
	if lingshi < cost:
		return {"ok": false, "msg": "灵石不足（需要 %d 灵石）" % cost}
	lingshi -= cost
	cave_furnace_lv += 1
	var msg := "炼丹炉升阶至 %d 阶！炼丹双倍成丹暴击率提升至 %d%%！" % [cave_furnace_lv, cave_furnace_lv * 12]
	say(msg, Color(1.0, 0.78, 0.42))
	changed.emit()
	save_game()
	return {"ok": true, "msg": msg}


func plant_crop(idx: int, crop_id: String) -> Dictionary:
	_ensure_plots()
	if cave_level <= 0:
		return {"ok": false, "msg": "请先开辟洞府再开垦灵田"}
	if idx < 0 or idx >= cave_plots.size():
		return {"ok": false, "msg": "灵田编号无效"}
	if not CROP_DEFS.has(crop_id):
		return {"ok": false, "msg": "未知灵种"}
	var plot: Dictionary = cave_plots[idx]
	if str(plot.get("crop", "")) != "":
		return {"ok": false, "msg": "该灵田已有灵植生长中"}
	var cd: Dictionary = CROP_DEFS[crop_id]
	var cost := int(cd["cost"])
	if lingshi < cost:
		return {"ok": false, "msg": "灵石不足（购买灵种需要 %d 灵石）" % cost}
	lingshi -= cost
	cave_plots[idx] = {"crop": crop_id, "progress": 0.0, "grow_sec": float(cd["grow_sec"])}
	say("在 %d 号灵田播下【%s】，静待灵气滋养成熟。" % [idx + 1, str(cd["name"])], Color(0.58, 0.94, 0.62))
	changed.emit()
	save_game()
	return {"ok": true, "msg": "已播种【%s】" % str(cd["name"])}


func harvest_plot(idx: int) -> Dictionary:
	_ensure_plots()
	if idx < 0 or idx >= cave_plots.size():
		return {"ok": false, "msg": "灵田编号无效"}
	var plot: Dictionary = cave_plots[idx]
	var cid := str(plot.get("crop", ""))
	if cid == "" or not CROP_DEFS.has(cid):
		return {"ok": false, "msg": "该灵田尚为空地"}
	var need := float(plot.get("grow_sec", 60.0))
	if float(plot.get("progress", 0.0)) < need - 0.1:
		return {"ok": false, "msg": "尚未成熟（还需约 %d 秒，打坐运功可加速催熟）" % int(ceil(need - float(plot.get("progress", 0.0))))}
	var cd: Dictionary = CROP_DEFS[cid]
	var h := int(cd["herbs"]) + int(cave_level >= 3)
	var c := int(cd["cores"])
	var s := int(cd["souls"])
	herbs += h
	beast_cores += c
	soul_crystals += s
	cave_plots[idx] = {"crop": "", "progress": 0.0, "grow_sec": 60.0}
	var parts := ["灵草 +%d" % h]
	if c > 0:
		parts.append("妖丹 +%d" % c)
	if s > 0:
		parts.append("魂晶 +%d" % s)
	var msg := "灵田丰收！获得 %s" % "、".join(parts)
	say(msg, Color(0.55, 0.98, 0.68))
	changed.emit()
	save_game()
	return {"ok": true, "msg": msg}


## 用妖丹祭炼本命法宝（免除高额灵石消耗）
func refine_treasure_with_core(id: String) -> Dictionary:
	if not owned_treasures.has(id) or not CodexData.TREASURES.has(id):
		return {"ok": false, "msg": "未拥有该宝器"}
	var lv := int(treasure_refine.get(id, 0))
	if lv >= 5:
		return {"ok": false, "msg": "该宝器已祭炼至圆满（+5）"}
	var need_cores := 1 + int(lv / 2)
	if beast_cores < need_cores:
		return {"ok": false, "msg": "妖丹不足（需妖丹 ×%d，击杀野外妖兽或种植冰心雪莲可得）" % need_cores}
	beast_cores -= need_cores
	treasure_refine[id] = lv + 1
	var tr: Dictionary = CodexData.TREASURES[id]
	var msg := "以妖丹精元祭炼 %s 升阶成功！当前 +%d，法宝灵环更加璀璨！" % [CodexData.format_item(tr), lv + 1]
	say(msg, CodexData.tier_color(int(tr["tier"])))
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("breakthrough")
	realm_changed.emit()
	changed.emit()
	save_game()
	return {"ok": true, "msg": msg}


func promote_sect_rank() -> Dictionary:
	if sect_rank >= SECT_RANKS.size() - 1:
		return {"ok": false, "msg": "你已是宗门【护法长老】，位极人臣！"}
	sect_rank += 1
	var reward_ls := 60 + sect_rank * 55
	lingshi += reward_ls
	var msg := "宗门大比胜出！晋升【%s】，赐予俸禄灵石 +%d！" % [sect_rank_name(), reward_ls]
	say(msg, Color(1.0, 0.88, 0.42))
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("breakthrough")
	changed.emit()
	save_game()
	return {"ok": true, "msg": msg}


## 2400m 大世界子区域地标初探解锁（探索度 + 灵石 + 修为）
func discover_poi(region_id: String, poi_id: String, poi_name: String) -> Dictionary:
	var key := "%s:%s" % [region_id, poi_id]
	if discovered_pois.has(key):
		return {"fresh": false, "ls": 0}
	discovered_pois[key] = true
	var ls := 45 + realm_idx * 18
	lingshi += ls
	if equipped_xinfa != "":
		add_xiuwei(required() * 0.10, "初探" + poi_name)
	advance_bounty("explore", 1)
	say("✦ 初探地标【%s】！灵石 +%d" % [poi_name, ls], Color(1.0, 0.88, 0.42))
	changed.emit()
	save_game()
	return {"fresh": true, "ls": ls}


func is_poi_discovered(region_id: String, poi_id: String) -> bool:
	return discovered_pois.has("%s:%s" % [region_id, poi_id])


func region_discovery_counts(region_id: String) -> Vector2i:
	var d := RegionDefs.get_def(region_id)
	var pois: Array = d.get("pois", [])
	var found := 0
	for p in pois:
		if is_poi_discovered(region_id, str(p["id"])):
			found += 1
	return Vector2i(found, pois.size())


## 六界悬赏榜委托系统（5 类循环任务，随时接取、跨场景进度追踪与一键领奖）
func generate_bounties(region_id: String) -> Array:
	var mult := 1 + realm_idx
	var rname := str(RegionDefs.get_def(region_id).get("name", "本界"))
	return [
		{
			"id": "b_beast_" + region_id, "title": "剿兽令 · 荡平妖兽", "type": "kill_beast", "region": region_id,
			"target": 2, "progress": 0, "reward_ls": 110 * mult, "reward_cores": 2, "reward_pills": "huiyuan", "reward_gongde": 5,
			"desc": "斩杀任意 2 只野外四足妖兽（%s及六界皆可计数）" % rname,
		},
		{
			"id": "b_enemy_" + region_id, "title": "除魔令 · 荡清群邪", "type": "kill_enemy", "region": region_id,
			"target": 3, "progress": 0, "reward_ls": 150 * mult, "reward_cores": 1, "reward_pills": "juqi", "reward_gongde": 8,
			"desc": "击败任意 3 名野外敌对修士/魔修/妖将",
		},
		{
			"id": "b_gather_" + region_id, "title": "采宝令 · 搜寻灵物", "type": "gather", "region": region_id,
			"target": 4, "progress": 0, "reward_ls": 100 * mult, "reward_cores": 1, "reward_pills": "huiyuan", "reward_gongde": 3,
			"desc": "采集灵草、开采灵石矿脉或开启上古宝箱共 4 次",
		},
		{
			"id": "b_explore_" + region_id, "title": "探秘令 · 踏遍仙山", "type": "explore", "region": region_id,
			"target": 2, "progress": 0, "reward_ls": 140 * mult, "reward_cores": 2, "reward_pills": "dujie", "reward_gongde": 6,
			"desc": "初探 2400m 地标子区域、触发奇遇或参悟悟道古碑共 2 次",
		},
		{
			"id": "b_boss_" + region_id, "title": "镇界令 · 讨伐巨擘", "type": "clear_boss", "region": region_id,
			"target": 1, "progress": 0, "reward_ls": 320 * mult, "reward_cores": 3, "reward_pills": "dujie", "reward_gongde": 15,
			"desc": "斩杀任意 1 位界域首领 Boss 或通关 1 次上古秘境试炼",
		},
	]


func accept_bounty(b: Dictionary) -> Dictionary:
	active_bounty = b.duplicate(true)
	active_bounty["progress"] = 0
	say("📜 已揭榜【%s】：%s" % [str(active_bounty["title"]), str(active_bounty["desc"])], Color(1.0, 0.88, 0.45))
	changed.emit()
	save_game()
	return {"ok": true, "msg": "已接取悬赏【%s】！" % str(active_bounty["title"])}


func is_bounty_complete() -> bool:
	if active_bounty.is_empty():
		return false
	return int(active_bounty.get("progress", 0)) >= int(active_bounty.get("target", 1))


func advance_bounty(btype: String, amount := 1) -> void:
	if active_bounty.is_empty():
		return
	if str(active_bounty.get("type", "")) != btype:
		return
	var tgt := int(active_bounty.get("target", 1))
	var cur := int(active_bounty.get("progress", 0))
	if cur >= tgt:
		return
	var nxt := mini(tgt, cur + amount)
	active_bounty["progress"] = nxt
	if nxt >= tgt:
		var am := get_node_or_null("/root/AudioMgr")
		if am and am.has_method("play_sfx"):
			am.play_sfx("breakthrough")
		say("🎉 悬赏【%s】已达成（%d/%d）！可点击左上角【领奖】或回悬赏榜交差！" % [str(active_bounty["title"]), nxt, tgt], Color(1.0, 0.90, 0.42))
	changed.emit()


func claim_bounty() -> Dictionary:
	if not is_bounty_complete():
		return {"ok": false, "msg": "悬赏尚未达成"}
	var title := str(active_bounty.get("title", "悬赏"))
	var rls := int(active_bounty.get("reward_ls", 100))
	var rco := int(active_bounty.get("reward_cores", 1))
	var rpill := str(active_bounty.get("reward_pills", "huiyuan"))
	var rgd := int(active_bounty.get("reward_gongde", 5))
	var btype := str(active_bounty.get("type", ""))
	lingshi += rls
	beast_cores += rco
	pills[rpill] = int(pills.get(rpill, 0)) + 2
	gongde += rgd
	bounties_done += 1
	if equipped_xinfa != "":
		add_xiuwei(required() * 0.16, "完成悬赏")
	var extra_loot := ""
	if btype == "clear_boss" or btype == "explore" or bounties_done % 3 == 0:
		extra_loot = " · 额外秘宝：" + EncounterGen.grant_random_loot(current_region, "any", 1 if btype == "clear_boss" else 0)
	active_bounty = {}
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("play_sfx"):
		am.play_sfx("breakthrough")
	var msg := "悬赏【%s】圆满交差！灵石 +%d · 妖丹 +%d · 丹药 ×2%s" % [title, rls, rco, extra_loot]
	say(msg, Color(1.0, 0.88, 0.42))
	changed.emit()
	save_game()
	return {"ok": true, "msg": msg}


## 动态问道指引：若已接悬赏则优先实时追踪悬赏进度，否则给出当前阶段最优自由目标
func active_quest() -> Dictionary:
	if not active_bounty.is_empty():
		var cur := int(active_bounty.get("progress", 0))
		var tgt := int(active_bounty.get("target", 1))
		if cur >= tgt:
			return {
				"title": "📜 %s（已完成 %d/%d）" % [str(active_bounty["title"]), cur, tgt],
				"desc": "点击右侧【领奖】按钮或返回入口悬赏榜领取丰厚赏格！",
				"hint": "完成后可继续接取新的悬赏委托",
				"bounty_ready": true,
			}
		return {
			"title": "📜 %s（%d/%d）" % [str(active_bounty["title"]), cur, tgt],
			"desc": str(active_bounty.get("desc", "")),
			"hint": "按 M 开 2400m 大地图可一键自动御剑飞往目标",
		}
	if equipped_xinfa == "":
		return {
			"title": "凡尘问仙 · 寻觅心法",
			"desc": "向老乞丐拜师、货郎淘宝、接悬赏榜或探索发光奇遇习得第一门心法",
			"hint": "按 M 开 2400m 大地图可一键标点导航",
		}
	if realm_idx == 0 and stage < 3 and not is_bottleneck():
		return {
			"title": "引气入体 · 运功修行",
			"desc": "按 Z 运功修炼心法，或按 V 御剑探索 2400m 五大子区域、灵矿与妖兽",
			"hint": "入口悬赏榜可领委托 · 按 B 开辟专属洞府",
		}
	if is_bottleneck() and stage < 3:
		return {
			"title": "修为圆满 · 小境突破",
			"desc": "按 C 打开藏经面板点击【突破】迈入下一小境",
			"hint": "小境突破提升全属性",
		}
	if is_bottleneck() and stage >= 3:
		return {
			"title": "天劫将至 · 登台渡劫",
			"desc": "前往法台开启【九霄天雷实景渡劫】冲破大境界！",
			"hint": "建议在洞府炼制渡劫护心丹备用",
		}
	if cave_level == 0:
		return {
			"title": "开辟洞府 · 聚灵种药",
			"desc": "按 B 开辟专属洞府，布置聚灵阵与四方灵田",
			"hint": "洞府可大幅提高运功效率与成丹率",
		}
	if secret_clears == 0:
		return {
			"title": "上古秘境 · 三波试炼",
			"desc": "按 M 打开 2400m 大地图寻觅【上古秘境阵】与五大子区域，赢取破界令",
			"hint": "也可挑战宗门长老参与宗门晋升大比",
		}
	if not has_pass("yaojie_pass") and realm_idx < 1:
		return {
			"title": "破界远游 · 登临云海",
			"desc": "按 T 升空进入六界云海，凭境界或破界令牌闯荡妖/冥/魔/仙/神界",
			"hint": "击杀 Boss / 秘境试炼 / 悬赏 / NPC 结缘可得破界令牌",
		}
	return {
		"title": "问道六界 · 证道太初",
		"desc": "已探地标 %d · 悬赏 %d · 秘境 %d · 斩妖 %d" % [discovered_pois.size(), bounties_done, secret_clears, beasts_slain],
		"hint": "按 M 打开 2400m 大地图一键自动御剑飞往任意子区域",
	}


func apply_settings() -> void:
	match graphics_quality:
		0:
			Engine.max_fps = 30
		1:
			Engine.max_fps = 60
		_:
			Engine.max_fps = 0
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("set_volumes"):
		am.set_volumes(audio_master, audio_bgm, audio_sfx)
	settings_changed.emit()
	changed.emit()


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
	cave_level = 0
	cave_array_lv = 0
	cave_furnace_lv = 0
	cave_plots = []
	_ensure_plots()
	sect_rank = 0
	beast_cores = 0
	beasts_slain = 0
	secret_clears = 0
	tribulations_cleared = 0
	realm_passes = []
	npc_affinity = {}
	discovered_pois = {}
	active_bounty = {}
	bounties_done = 0
	chests_opened = 0
	veins_mined = 0
	events_cleared = 0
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
	pills = {"juqi": 0, "huiyuan": 1, "guhun": 0, "dujie": 0}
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
		"version": 6, "realm_idx": realm_idx, "stage": stage, "xiuwei": xiuwei, "lingen": lingen,
		"origin": origin, "destiny_tags": destiny_tags,
		"equipped_xinfa": equipped_xinfa, "owned_xinfas": owned_xinfas,
		"equipped_gongfa": equipped_gongfa, "owned_gongfas": owned_gongfas,
		"equipped_treasure": equipped_treasure, "owned_treasures": owned_treasures,
		"treasure_refine": treasure_refine, "encounters_done": encounters_done,
		"cave_level": cave_level, "cave_array_lv": cave_array_lv, "cave_furnace_lv": cave_furnace_lv,
		"cave_plots": cave_plots, "sect_rank": sect_rank, "beast_cores": beast_cores,
		"beasts_slain": beasts_slain, "secret_clears": secret_clears, "tribulations_cleared": tribulations_cleared,
		"realm_passes": realm_passes, "npc_affinity": npc_affinity,
		"discovered_pois": discovered_pois, "active_bounty": active_bounty,
		"bounties_done": bounties_done, "chests_opened": chests_opened,
		"veins_mined": veins_mined, "events_cleared": events_cleared,
		"demonic": demonic, "school": school, "karma": karma, "gongde": gongde, "heart_demon": heart_demon,
		"soul_injury_until": soul_injury_until, "lingshi": lingshi, "herbs": herbs,
		"soul_crystals": soul_crystals, "pills": pills, "lundao_points": lundao_points,
		"kills": kills, "souls_devoured": souls_devoured, "flags": flags,
		"current_region": current_region, "meditating": meditating,
		"graphics_quality": graphics_quality, "audio_master": audio_master,
		"audio_bgm": audio_bgm, "audio_sfx": audio_sfx,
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
	cave_level = int(d.get("cave_level", 0))
	cave_array_lv = int(d.get("cave_array_lv", 0))
	cave_furnace_lv = int(d.get("cave_furnace_lv", 0))
	cave_plots = Array(d.get("cave_plots", []))
	_ensure_plots()
	sect_rank = int(d.get("sect_rank", 0))
	beast_cores = int(d.get("beast_cores", 0))
	beasts_slain = int(d.get("beasts_slain", 0))
	secret_clears = int(d.get("secret_clears", 0))
	tribulations_cleared = int(d.get("tribulations_cleared", 0))
	realm_passes = Array(d.get("realm_passes", []))
	npc_affinity = d.get("npc_affinity", {})
	discovered_pois = d.get("discovered_pois", {})
	active_bounty = d.get("active_bounty", {})
	bounties_done = int(d.get("bounties_done", 0))
	chests_opened = int(d.get("chests_opened", 0))
	veins_mined = int(d.get("veins_mined", 0))
	events_cleared = int(d.get("events_cleared", 0))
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
	for k in ["juqi", "huiyuan", "guhun", "dujie"]:
		pills[k] = int(pills.get(k, 0))
	lundao_points = int(d.get("lundao_points", 0))
	kills = int(d.get("kills", 0))
	souls_devoured = int(d.get("souls_devoured", 0))
	flags = d.get("flags", {})
	current_region = str(d.get("current_region", "qingyun"))
	graphics_quality = clampi(int(d.get("graphics_quality", 1)), 0, 2)
	audio_master = clampf(float(d.get("audio_master", 0.85)), 0.0, 1.0)
	audio_bgm = clampf(float(d.get("audio_bgm", 0.55)), 0.0, 1.0)
	audio_sfx = clampf(float(d.get("audio_sfx", 0.90)), 0.0, 1.0)
	var was_med := bool(d.get("meditating", false))
	meditating = false
	# 离线闭关收益：仅当离线前正在运功打坐且装备了心法才生效！灵田同步离线推进
	var saved_at := float(d.get("saved_at", Time.get_unix_time_from_system()))
	var elapsed := clampf(Time.get_unix_time_from_system() - saved_at, 0.0, RealmData.OFFLINE_CAP_SEC)
	if cave_level > 0 and elapsed > 1.0:
		for p in cave_plots:
			if str(p.get("crop", "")) != "":
				p["progress"] = minf(float(p.get("grow_sec", 60.0)), float(p.get("progress", 0.0)) + elapsed)
	pending_offline = 0.0
	if was_med and equipped_xinfa != "" and elapsed > 60.0:
		var before := xiuwei
		xiuwei = minf(required(), xiuwei + xinfa_rate() * elapsed * 0.45)
		pending_offline = xiuwei - before
	apply_settings()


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
		"world_map": [KEY_M], "cave": [KEY_B],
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
