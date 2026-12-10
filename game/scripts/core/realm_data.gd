class_name RealmData
extends RefCounted
## 境界与数值配置（数据驱动，便于策划调整）。
## 境界数值正魔通用，仅称谓不同。每个大境界分 4 个小阶段。

const STAGES := ["初期", "中期", "后期", "圆满"]

const REALMS := [
	{"id": "lianqi",  "name": "炼气", "demon": "炼煞", "base_req": 120.0,   "hp": 220.0,  "qi": 100.0, "atk": 22.0,  "def": 10.0,  "break_herbs": 3,  "break_souls": 4},
	{"id": "zhuji",   "name": "筑基", "demon": "凝魄", "base_req": 480.0,   "hp": 420.0,  "qi": 150.0, "atk": 40.0,  "def": 22.0,  "break_herbs": 6,  "break_souls": 8},
	{"id": "jindan",  "name": "金丹", "demon": "魔丹", "base_req": 1800.0,  "hp": 780.0,  "qi": 220.0, "atk": 72.0,  "def": 40.0,  "break_herbs": 10, "break_souls": 14},
	{"id": "yuanying","name": "元婴", "demon": "魔婴", "base_req": 6000.0,  "hp": 1400.0, "qi": 320.0, "atk": 125.0, "def": 70.0,  "break_herbs": 16, "break_souls": 22},
	{"id": "huashen", "name": "化神", "demon": "化魔", "base_req": 18000.0, "hp": 2500.0, "qi": 460.0, "atk": 210.0, "def": 120.0, "break_herbs": 24, "break_souls": 32},
	{"id": "lianxu",  "name": "炼虚", "demon": "炼狱", "base_req": 50000.0, "hp": 4300.0, "qi": 650.0, "atk": 350.0, "def": 200.0, "break_herbs": 32, "break_souls": 44},
	{"id": "heti",    "name": "合体", "demon": "合魔", "base_req": 130000.0,"hp": 7200.0, "qi": 900.0, "atk": 570.0, "def": 320.0, "break_herbs": 40, "break_souls": 56},
	{"id": "dacheng", "name": "大乘", "demon": "魔尊", "base_req": 320000.0,  "hp": 12000.0,"qi": 1250.0,"atk": 920.0,  "def": 520.0,  "break_herbs": 50, "break_souls": 70},
	{"id": "dujie",   "name": "渡劫", "demon": "逆劫", "base_req": 800000.0,  "hp": 20000.0,"qi": 1700.0,"atk": 1500.0, "def": 850.0,  "break_herbs": 60, "break_souls": 85},
	{"id": "zhenxian","name": "真仙", "demon": "天魔", "base_req": 2000000.0, "hp": 34000.0,"qi": 2400.0,"atk": 2400.0, "def": 1350.0, "break_herbs": 80, "break_souls": 110},
	{"id": "taiyi",   "name": "太乙", "demon": "太初", "base_req": 5000000.0, "hp": 58000.0,"qi": 3400.0,"atk": 3800.0, "def": 2100.0, "break_herbs": 0,  "break_souls": 0},
]

## 各阶段所需修为倍率
const STAGE_MULT := [1.0, 1.35, 1.8, 2.4]

## 基础修炼速度（修为/秒）——原型期为便于体验已大幅加速
const BASE_RATE := 2.0
const DEMON_RATE_MULT := 1.5
const MEDITATE_MULT := 3.0
const SOUL_INJURY_MULT := 0.7
const OFFLINE_CAP_SEC := 12.0 * 3600.0

## 业力 → 通缉等级阈值（见策划案 6.5）
const WANTED_THRESHOLDS := [100, 300, 700, 1500]
const WANTED_NAMES := ["无", "可疑", "恶名", "魔头", "魔尊"]


static func realm(idx: int) -> Dictionary:
	return REALMS[clampi(idx, 0, REALMS.size() - 1)]


static func realm_name(idx: int, demonic: bool) -> String:
	var r := realm(idx)
	return r["demon"] if demonic else r["name"]


static func full_name(realm_idx: int, stage: int, demonic: bool) -> String:
	return "%s%s" % [realm_name(realm_idx, demonic), STAGES[clampi(stage, 0, 3)]]


static func required_xiuwei(realm_idx: int, stage: int) -> float:
	return realm(realm_idx)["base_req"] * STAGE_MULT[clampi(stage, 0, 3)]


## 战斗属性：基于大境界插值到下一境界，小阶段提供线性成长
static func stats_for(realm_idx: int, stage: int) -> Dictionary:
	var a := realm(realm_idx)
	var b := realm(realm_idx + 1)
	var t := float(stage) / 4.0
	return {
		"hp": lerpf(a["hp"], b["hp"], t * 0.5),
		"qi": lerpf(a["qi"], b["qi"], t * 0.5),
		"atk": lerpf(a["atk"], b["atk"], t * 0.5),
		"def": lerpf(a["def"], b["def"], t * 0.5),
	}


static func wanted_level(karma: int) -> int:
	var lv := 0
	for th in WANTED_THRESHOLDS:
		if karma >= th:
			lv += 1
	return lv


## 境界压制系数（策划案 5.4）：同大境界内差距小，跨大境界明显
static func suppression(attacker_realm: int, defender_realm: int) -> float:
	var diff := attacker_realm - defender_realm
	return clampf(1.0 + 0.18 * diff, 0.55, 1.7)
