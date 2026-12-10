extends Node
## 全局游戏状态：修炼（放置）、正魔路线、业力/通缉、魂伤、心魔、背包、存档。
## 设计对应策划案第四章（修炼）与第六章（魔修系统）。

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

# ---- 修炼 ----
var realm_idx := 0
var stage := 0
var xiuwei := 0.0
var lingen := 2
var meditating := false
var region_qi_mult := 1.0

# ---- 正魔与流派 ----
var demonic := false
var school := "sword"  # "sword" 剑修 | "thunder" 雷法修
var karma := 0
var gongde := 0
var heart_demon := 0.0
var soul_injury_until := 0.0
var concealed := false  # 敛息

# ---- 资源 ----
var lingshi := 50
var herbs := 0
var soul_crystals := 0
var pills := {"juqi": 0, "huiyuan": 1, "guhun": 0}
var lundao_points := 0

# ---- 统计 / 进度 ----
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


## 修炼推进（可在测试中直接调用）
func tick(delta: float) -> void:
	var req := required()
	if xiuwei < req:
		xiuwei = minf(req, xiuwei + cultivation_rate() * delta)
	# 业力缓慢衰减
	_karma_decay_acc += delta
	if _karma_decay_acc >= 20.0:
		_karma_decay_acc = 0.0
		if karma > 0:
			karma -= 1
	# 心魔
	_heart_decay_acc += delta
	if _heart_decay_acc >= 30.0:
		_heart_decay_acc = 0.0
		heart_demon = maxf(0.0, heart_demon - 1.0)
	changed.emit()


# ============================================================
# 修炼
# ============================================================
func required() -> float:
	return RealmData.required_xiuwei(realm_idx, stage)


func is_bottleneck() -> bool:
	return xiuwei >= required() - 0.001


func is_soul_injured() -> bool:
	return Time.get_unix_time_from_system() < soul_injury_until


func soul_injury_left() -> float:
	return maxf(0.0, soul_injury_until - Time.get_unix_time_from_system())


func cultivation_rate() -> float:
	var r := RealmData.BASE_RATE * pow(2.6, realm_idx) * (1.0 + 0.15 * stage)
	r *= LINGEN[lingen]["mult"]
	r *= region_qi_mult
	if demonic:
		r *= RealmData.DEMON_RATE_MULT
	if meditating:
		r *= RealmData.MEDITATE_MULT
	if is_soul_injured():
		r *= RealmData.SOUL_INJURY_MULT
	return r


func add_xiuwei(amount: float, source := "") -> void:
	var before := xiuwei
	xiuwei = minf(required(), xiuwei + amount)
	if source != "" and xiuwei > before:
		say("%s：修为 +%d" % [source, int(xiuwei - before)], Color(0.6, 0.9, 1.0))
	changed.emit()


func display_realm() -> String:
	return RealmData.full_name(realm_idx, stage, demonic)


func lingen_name() -> String:
	return LINGEN[lingen]["name"]


## 小境界突破：修为满即可，有失败率
func try_minor_breakthrough() -> Dictionary:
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


## 大境界突破前置检查：修为圆满 + 灵草（正道）或 魂晶（魔修亦可用灵草）
func can_major_breakthrough() -> Dictionary:
	if stage < 3 or not is_bottleneck():
		return {"ok": false, "reason": "需达到%s圆满且修为已满" % RealmData.realm_name(realm_idx, demonic)}
	if realm_idx >= RealmData.REALMS.size() - 1:
		return {"ok": false, "reason": "渡劫飞升尚未开放"}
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
	if realm_idx < 1 and not flags.get("debug_unlock_demon", false):
		return {"ok": false, "reason": "需筑基期方可修习魔功"}
	return {"ok": true}


func enter_demonic() -> void:
	if not can_enter_demonic()["ok"]:
		return
	demonic = true
	concealed = false
	heart_demon = 20.0
	flags["ever_demonic"] = true
	say("你翻开了魔功残卷……血气翻涌，修炼速度大增，但天地已不容你。", Color(0.85, 0.3, 0.9))
	path_changed.emit()
	changed.emit()
	save_game()


## 回头是岸：跌落一个大境界，清空魂晶与业力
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


## 摄魂收益（策划案 6.4）。soul_quality: 0 残魂 1 生魂 2 元魂 3 真灵
func devour_soul(target_realm: int, soul_quality: int, is_mortal := false, realm_mult := 1.0) -> Dictionary:
	var diff := realm_idx - target_realm
	var gain := RealmData.required_xiuwei(target_realm, 1) * (0.18 + 0.08 * soul_quality) * realm_mult
	var karma_gain := 25 + 15 * soul_quality
	if is_mortal:
		karma_gain *= 4
	if diff >= 2:  # 境界差过大：无收益，业力×5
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


## 正道超度魂魄
func purify_soul(target_realm: int, realm_mult := 1.0) -> void:
	gongde += int(round((5 + 3 * target_realm) * realm_mult))
	add_xiuwei(RealmData.required_xiuwei(target_realm, 0) * 0.06 * realm_mult, "超度亡魂")


func set_school(s: String) -> void:
	if s != "sword" and s != "thunder":
		return
	school = s
	say("功法切换为：%s" % ("正道剑修" if s == "sword" else "法修·天雷诀"), Color(0.7, 0.9, 1.0))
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
# 战斗属性
# ============================================================
func player_stats() -> Dictionary:
	var s := RealmData.stats_for(realm_idx, stage)
	if demonic:
		s["atk"] *= 1.12
		s["def"] *= 0.95
	return s


# ============================================================
# 物品
# ============================================================
const SHOP := {
	"juqi": {"name": "聚气丹", "price": 30, "desc": "服用后立即获得修为"},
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


## 魔界黑市：对魔修不拒售、不加价，亦可用魂晶直接换购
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
# 存档
# ============================================================
func new_game() -> void:
	realm_idx = 0
	stage = 0
	xiuwei = 0.0
	lingen = _roll_lingen()
	demonic = false
	school = "sword"
	karma = 0
	gongde = 0
	heart_demon = 0.0
	soul_injury_until = 0.0
	lingshi = 50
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
		"version": 2, "realm_idx": realm_idx, "stage": stage, "xiuwei": xiuwei, "lingen": lingen,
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
	demonic = bool(d.get("demonic", false))
	school = str(d.get("school", "sword"))
	karma = int(d.get("karma", 0))
	gongde = int(d.get("gongde", 0))
	heart_demon = float(d.get("heart_demon", 0.0))
	soul_injury_until = float(d.get("soul_injury_until", 0.0))
	lingshi = int(d.get("lingshi", 50))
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
	meditating = false
	# 离线收益（策划案 4.1）：上限 12 小时，效率 60%
	var saved_at := float(d.get("saved_at", Time.get_unix_time_from_system()))
	var elapsed := clampf(Time.get_unix_time_from_system() - saved_at, 0.0, RealmData.OFFLINE_CAP_SEC)
	pending_offline = 0.0
	if elapsed > 60.0:
		var before := xiuwei
		xiuwei = minf(required(), xiuwei + cultivation_rate() * elapsed * 0.6)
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
# 输入映射（代码注册，避免手写 project.godot 中冗长的 InputEvent）
# ============================================================
func _setup_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "dodge": [KEY_SHIFT], "descend": [KEY_CTRL],
		"attack": [KEY_J], "block": [KEY_K],
		"skill_1": [KEY_Q, KEY_1], "skill_2": [KEY_E, KEY_2], "skill_3": [KEY_R, KEY_3],
		"interact": [KEY_F], "lock_on": [KEY_TAB], "ascend": [KEY_T],
		"panel": [KEY_C], "potion": [KEY_H], "menu": [KEY_ESCAPE],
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
