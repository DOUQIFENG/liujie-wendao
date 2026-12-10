class_name RegionDefs
extends RefCounted
## 箱庭区域配置（策划案第七章）：每块区域内部无缝可探索，区域之间经“御剑云海”过渡。
## 坐标单位：米。高度由地形自动贴合，配置中只需给出 XZ。

const REGIONS := {
	"qingyun": {
		"name": "青云山门", "realm": "人界", "zone": "安全区", "safe": true, "qi_mult": 1.2, "seed": 7,
		"sun_color": Color(1.0, 0.96, 0.9), "sun_energy": 0.98, "sun_rot": Vector3(-48, -35, 0),
		"sky_top": Color(0.42, 0.62, 0.9), "sky_horizon": Color(0.86, 0.91, 0.93),
		"fog_color": Color(0.82, 0.88, 0.92), "fog_density": 0.0032,
		"ambient": Color(0.62, 0.68, 0.8), "ambient_energy": 0.35,
		"grass": [Color(0.48, 0.72, 0.42), Color(0.36, 0.58, 0.38)], "rock": Color(0.54, 0.58, 0.64),
		"path": Color(0.82, 0.77, 0.68), "sand": Color(0.84, 0.78, 0.62),
		"flats": [
			{"pos": Vector2(0, 0), "r": 22.0, "h": 4.0, "paved": true},
			{"pos": Vector2(0, -40), "r": 11.0, "h": 7.5, "paved": true},
			{"pos": Vector2(0, 30), "r": 9.0, "h": 3.2, "paved": true},
			{"pos": Vector2(34, 8), "r": 7.0, "h": 1.6, "paved": true},
			{"pos": Vector2(0, 50), "r": 9.0, "h": 2.5, "paved": false},
		],
		"paths": [[Vector2(0, 50), Vector2(0, 30)], [Vector2(0, 30), Vector2(0, 18)], [Vector2(0, -20), Vector2(0, -32)], [Vector2(18, 4), Vector2(30, 8)]],
		"lake": {"pos": Vector2(48, 36), "r": 19.0, "depth": 5.0},
		"spawn": Vector2(0, 44), "spawn_yaw": 180.0,
		"props": [
			{"model": "paifang_gate", "pos": Vector2(0, 32), "yaw": 0.0, "collide": true},
			{"model": "pavilion", "pos": Vector2(34, 8), "yaw": 15.0, "collide": true},
			{"model": "altar_breakthrough", "pos": Vector2(0, -40), "yaw": 0.0, "no_collide": true, "tag": "altar"},
			{"model": "stone_lantern", "pos": Vector2(-4.5, 24)}, {"model": "stone_lantern", "pos": Vector2(4.5, 24)},
			{"model": "stone_lantern", "pos": Vector2(-4.5, 38)}, {"model": "stone_lantern", "pos": Vector2(4.5, 38)},
			{"model": "stone_lantern", "pos": Vector2(-16, -14)}, {"model": "stone_lantern", "pos": Vector2(16, -14)},
			{"model": "stone_lantern", "pos": Vector2(-16, 14)}, {"model": "stone_lantern", "pos": Vector2(16, 14)},
			{"model": "stone_lantern", "pos": Vector2(-5, -31)}, {"model": "stone_lantern", "pos": Vector2(5, -31)},
			{"model": "rock_b", "pos": Vector2(-24, -24), "yaw": 30.0}, {"model": "rock_a", "pos": Vector2(22, -22)},
			{"model": "pine_tree", "pos": Vector2(-12, -30), "scale": 1.2}, {"model": "pine_tree", "pos": Vector2(12, -30), "scale": 1.1},
		],
		"tree_models": ["pine_tree", "pine_tree", "tree_round"], "tree_count": 95, "rock_count": 18, "grass_count": 2600,
		"npcs": [
			{"kind": "spar", "name": "林师兄", "pos": Vector2(9, -6), "yaw": -60.0, "realm": 0, "stage": 2},
			{"kind": "merchant", "name": "钱掌柜", "pos": Vector2(-11, 3), "yaw": 90.0},
			{"kind": "elder", "name": "传功长老", "pos": Vector2(0, -35), "yaw": 180.0, "realm": 2, "stage": 1},
		],
		"enemies": [],
		"patrols": [],
		"herbs": 6,
		"peaks": 14,
	},
	"luoxia": {
		"name": "落霞谷", "realm": "人界", "zone": "争斗区", "safe": false, "qi_mult": 1.0, "seed": 23,
		"sun_color": Color(1.0, 0.76, 0.55), "sun_energy": 1.05, "sun_rot": Vector3(-18, 60, 0),
		"sky_top": Color(0.36, 0.36, 0.62), "sky_horizon": Color(1.0, 0.68, 0.48),
		"fog_color": Color(0.94, 0.7, 0.58), "fog_density": 0.0042,
		"ambient": Color(0.62, 0.52, 0.66), "ambient_energy": 0.35,
		"grass": [Color(0.66, 0.68, 0.38), Color(0.5, 0.58, 0.34)], "rock": Color(0.6, 0.5, 0.5),
		"path": Color(0.72, 0.6, 0.5), "sand": Color(0.85, 0.72, 0.56),
		"flats": [
			{"pos": Vector2(0, 42), "r": 9.0, "h": 2.0, "paved": false},
			{"pos": Vector2(30, -18), "r": 11.0, "h": 2.5, "paved": false},
			{"pos": Vector2(-36, 22), "r": 10.0, "h": 1.5, "paved": false},
			{"pos": Vector2(-8, -56), "r": 15.0, "h": 4.0, "paved": true},
		],
		"paths": [[Vector2(0, 42), Vector2(10, 10)], [Vector2(10, 10), Vector2(30, -18)], [Vector2(10, 10), Vector2(-36, 22)], [Vector2(10, 10), Vector2(-8, -45)]],
		"lake": {"pos": Vector2(42, 40), "r": 15.0, "depth": 4.0},
		"spawn": Vector2(0, 42), "spawn_yaw": 180.0,
		"props": [
			{"model": "altar_breakthrough", "pos": Vector2(-8, -56), "yaw": 0.0, "no_collide": true, "scale": 1.6},
			{"model": "paifang_gate", "pos": Vector2(-8, -42), "yaw": 0.0, "collide": true},
			{"model": "stone_lantern", "pos": Vector2(-18, -60)}, {"model": "stone_lantern", "pos": Vector2(2, -60)},
			{"model": "rock_b", "pos": Vector2(26, -10), "yaw": 70.0}, {"model": "rock_b", "pos": Vector2(36, -24), "yaw": 10.0},
			{"model": "rock_a", "pos": Vector2(-30, 16)}, {"model": "rock_b", "pos": Vector2(-42, 28), "yaw": 140.0},
		],
		"tree_models": ["tree_round", "tree_round", "pine_tree"], "tree_count": 80, "rock_count": 34, "grass_count": 2400,
		"npcs": [],
		"enemies": [
			{"name": "血煞殿弟子", "pos": Vector2(28, -15), "realm": 0, "stage": 1},
			{"name": "血煞殿弟子", "pos": Vector2(33, -21), "realm": 0, "stage": 2},
			{"name": "噬魂散修", "pos": Vector2(25, -22), "realm": 0, "stage": 2},
			{"name": "血煞殿弟子", "pos": Vector2(-34, 20), "realm": 0, "stage": 3},
			{"name": "噬魂散修", "pos": Vector2(-39, 25), "realm": 0, "stage": 3},
			{"name": "血煞殿护法", "pos": Vector2(-36, 26), "realm": 1, "stage": 0},
			{"name": "屠魂使", "pos": Vector2(-8, -58), "realm": 1, "stage": 2, "boss": true},
		],
		"patrols": [
			{"name": "青云弟子", "pos": Vector2(6, 18), "realm": 0, "stage": 2},
			{"name": "青云弟子", "pos": Vector2(9, 21), "realm": 0, "stage": 3},
		],
		"herbs": 12,
		"peaks": 16,
	},
}

## 云海沙盘中各区域浮岛的位置（策划案 7.3）
const ISLANDS := [
	{"id": "qingyun", "name": "青云山门", "pos": Vector3(-110, 0, -40), "scale": 3.2, "locked": ""},
	{"id": "luoxia", "name": "落霞谷", "pos": Vector3(120, -6, 70), "scale": 2.8, "locked": ""},
	{"id": "yaojie", "name": "妖界裂隙", "pos": Vector3(20, 10, 260), "scale": 3.6, "locked": "元婴期开放"},
	{"id": "mojie", "name": "九幽魔域", "pos": Vector3(-240, -4, 210), "scale": 3.4, "locked": "后续版本开放"},
	{"id": "mingjie", "name": "幽冥渡口", "pos": Vector3(250, 4, -180), "scale": 3.0, "locked": "后续版本开放"},
]


static func get_def(id: String) -> Dictionary:
	return REGIONS.get(id, REGIONS["qingyun"])
