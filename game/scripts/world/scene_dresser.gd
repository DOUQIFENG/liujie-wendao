class_name SceneDresser
extends RefCounted
## 六界问道 v0.7 山河画境 · 场景丰满度与 2400m 大世界万象建造引擎：
## 1. 七大界域起点与核心中轴「手摆级」国风画卷造景（重檐主殿、青瓦院落、照壁石墙、仙尊古像、
##    商旅货车、演武兵器旗架、青铜丹炉、古剑碑、翠竹林、垂柳繁花、太湖奇石、白玉莲池）
## 2. 起点村镇 4 大真实可交互活态设施（演武练剑木桩 / 清风茶肆桌 / 灵泉莲池 / 青铜丹炉）
## 3. 全图 2400m 黄金螺旋 24 处野外微型聚落/亭台/剑冢/古像/营寨（七界共 168 处，走到哪都有景有物！）
## 4. 全路径 38m 间隔夹道造景 + 42 片群落式丛林/竹海/石林与近景繁茂花草 MultiMesh（带距离剔除，手机 60fps）


static func dress_region(reg: Node) -> void:
	reg.scenic_spots.clear()
	_dress_focal_realm(reg)
	_dress_roadsides(reg)
	_build_wilderness_micro_landmarks(reg)
	_scatter_dense_groves(reg)


# ============================================================
# 基础摆件辅助（支持自动贴地、可选碰撞、可选染色与暖光点光源）
# ============================================================
static func _spawn_prop(
	reg: Node,
	model: String,
	pos2: Vector2,
	yaw_deg := 0.0,
	sc := 1.0,
	collide_r := 0.0,
	tint := Color.WHITE,
	light_col := Color.TRANSPARENT,
	light_range := 16.0,
	tilt_deg := Vector3.ZERO
) -> Node3D:
	var y: float = reg.ground_y(pos2.x, pos2.y)
	var n: Node3D = ModelLib.spawn(model)
	n.position = Vector3(pos2.x, y - 0.08, pos2.y)
	n.rotation_degrees = Vector3(tilt_deg.x, yaw_deg, tilt_deg.z)
	n.scale = Vector3.ONE * sc
	if tint != Color.WHITE:
		Toon.set_instance_param(n, "tint_color", tint)
	reg.add_child(n)
	if collide_r > 0.1:
		reg._add_cylinder_collider(Vector3(pos2.x, y, pos2.y), collide_r * sc, 5.0 * sc)
	if light_col.a > 0.01 and reg.lighting:
		var always_on: bool = not bool(reg.def.get("day_cycle", true)) or reg.region_id in ["yaojie", "mingjie", "mojie", "shenjie"]
		reg.lighting.register_point_light(Vector3(pos2.x, y + 2.8 * sc, pos2.y), light_col, 1.9, light_range, always_on)
	return n


# ============================================================
# 1. 七大界域起点与核心中轴「手摆级」国风画卷造景
# ============================================================
static func _dress_focal_realm(reg: Node) -> void:
	match reg.region_id:
		"qingyun":
			_dress_qingyun(reg)
		"luoxia":
			_dress_luoxia(reg)
		"yaojie":
			_dress_yaojie(reg)
		"mingjie":
			_dress_mingjie(reg)
		"mojie":
			_dress_mojie(reg)
		"xianjie":
			_dress_xianjie(reg)
		"shenjie":
			_dress_shenjie(reg)


static func _dress_qingyun(reg: Node) -> void:
	# 起点清风山村：左右青瓦庭院客栈/铁铺 + 雕刻照壁 + 商旅货车 + 演武旗架 + 灵泉莲池 + 青铜丹炉
	_spawn_prop(reg, "courtyard_house", Vector2(-24, 150), 68.0, 1.08, 3.6, Color.WHITE, Color(1.0, 0.80, 0.42), 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(25, 150), -68.0, 1.08, 3.6, Color.WHITE, Color(1.0, 0.80, 0.42), 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(-28, 128), 48.0, 1.06, 3.4)
	_spawn_prop(reg, "courtyard_house", Vector2(28, 128), -48.0, 1.06, 3.4)
	_spawn_prop(reg, "stone_wall_arch", Vector2(-19, 174), 28.0, 1.05, 1.4)
	_spawn_prop(reg, "stone_wall_arch", Vector2(19, 174), -28.0, 1.05, 1.4)
	_spawn_prop(reg, "market_cart", Vector2(16, 146), -35.0, 1.08, 1.4)
	_spawn_prop(reg, "market_cart", Vector2(-16, 146), 40.0, 1.08, 1.4)
	_spawn_prop(reg, "weapons_rack", Vector2(-14, 136), 22.0, 1.15, 1.0)
	_spawn_prop(reg, "weapons_rack", Vector2(14, 136), -22.0, 1.15, 1.0)

	# 4 大可交互活态设施
	_add_lotus_spring(reg, Vector2(0, 150), 1.18, Color.WHITE, Color(0.42, 0.96, 0.86))
	_add_alchemy_furnace(reg, Vector2(11, 161), 1.05, Color.WHITE, Color(0.45, 1.0, 0.72))
	_add_training_dummy(reg, Vector2(-11, 140))
	_add_tea_table(reg, Vector2(-15, 162), "清风茶肆桌")

	# 近景夹道繁茂垂柳、翠竹与太湖奇石（构图饱满层次立体）
	for p: Array in [
		[Vector2(-21, 166), 15.0, 1.15], [Vector2(21, 166), -45.0, 1.18],
		[Vector2(-15, 126), 30.0, 1.28], [Vector2(15, 126), -30.0, 1.28],
		[Vector2(-24, 96), 80.0, 1.32], [Vector2(24, 96), -80.0, 1.32],
	]:
		_spawn_prop(reg, "willow_blossom", p[0], p[1], p[2], 0.9)
	for p: Array in [
		[Vector2(-18, 158), 10.0, 1.08], [Vector2(18, 158), 55.0, 1.08],
		[Vector2(-22, 118), 25.0, 1.22], [Vector2(22, 118), -35.0, 1.22],
		[Vector2(-13, 108), 65.0, 1.18], [Vector2(13, 108), -65.0, 1.18],
		[Vector2(-16, 74), 15.0, 1.25], [Vector2(16, 74), -15.0, 1.25],
	]:
		_spawn_prop(reg, "bamboo_cluster", p[0], p[1], p[2], 0.7)
	for p: Array in [
		[Vector2(-32, 138), 25.0, 1.25], [Vector2(32, 138), -25.0, 1.28],
		[Vector2(-19, 114), 50.0, 1.15], [Vector2(19, 114), -50.0, 1.15],
	]:
		_spawn_prop(reg, "cliff_arch_rock", p[0], p[1], p[2], 1.8)

	# 中层宗门广场：青云祖师巨像 + 两侧宗门厢房 + 翠竹园景
	_spawn_prop(reg, "ancient_statue", Vector2(0, 52), 0.0, 1.18, 1.8, Color.WHITE, Color(1.0, 0.88, 0.48), 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(-26, 56), 68.0, 1.10, 3.6)
	_spawn_prop(reg, "courtyard_house", Vector2(26, 56), -68.0, 1.10, 3.6)
	_spawn_prop(reg, "stone_wall_arch", Vector2(-20, 68), 0.0, 1.0, 1.2)
	_spawn_prop(reg, "stone_wall_arch", Vector2(20, 68), 0.0, 1.0, 1.2)

	# 山巅主殿：宏伟重檐【青云主殿】（起点远眺清晰耸立于翠峰之巅！）
	_spawn_prop(reg, "hall_grand", Vector2(0, -114), 0.0, 1.32, 6.2, Color.WHITE, Color(1.0, 0.85, 0.45), 28.0)
	_spawn_prop(reg, "lotus_pond_prop", Vector2(0, -68), 0.0, 1.25, 1.9)
	_spawn_prop(reg, "willow_blossom", Vector2(-20, -78), 20.0, 1.35, 1.0)
	_spawn_prop(reg, "willow_blossom", Vector2(20, -78), -20.0, 1.35, 1.0)
	_spawn_prop(reg, "bamboo_cluster", Vector2(-26, -96), 45.0, 1.30, 0.8)
	_spawn_prop(reg, "bamboo_cluster", Vector2(26, -96), -45.0, 1.30, 0.8)


static func _dress_luoxia(reg: Node) -> void:
	var red_tint := Color(1.0, 0.80, 0.66)
	var rock_tint := Color(0.95, 0.56, 0.38)
	# 峡口边塞哨所：客栈木楼 + 镖车商队 + 血色战旗 + 断崖古剑碑 + 丹霞奇岩
	_spawn_prop(reg, "courtyard_house", Vector2(68, 151), -105.0, 1.05, 3.5, red_tint, Color(1.0, 0.64, 0.30), 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(37, 153), 100.0, 1.02, 3.4, red_tint, Color(1.0, 0.64, 0.30), 18.0)
	_spawn_prop(reg, "market_cart", Vector2(61, 134), -40.0, 1.08, 1.5, red_tint)
	_spawn_prop(reg, "market_cart", Vector2(42, 136), 35.0, 1.08, 1.5, red_tint)
	_spawn_prop(reg, "weapons_rack", Vector2(44, 146), 30.0, 1.18, 1.0, Color(1.0, 0.72, 0.64))
	_spawn_prop(reg, "weapons_rack", Vector2(60, 147), -30.0, 1.18, 1.0, Color(1.0, 0.72, 0.64))
	_add_alchemy_furnace(reg, Vector2(56, 139), 1.0, Color(1.0, 0.76, 0.56), Color(1.0, 0.52, 0.22))
	_add_training_dummy(reg, Vector2(48, 134))
	_add_tea_table(reg, Vector2(63, 148), "峡口烈酒桌")

	# 峡谷口斜插上古巨剑碑 + 丹霞奇峰夹道
	_spawn_prop(reg, "giant_sword_monument", Vector2(34, 118), 35.0, 1.25, 1.5, Color(1.0, 0.85, 0.72), Color(1.0, 0.54, 0.26), 18.0, Vector3(8.0, 0.0, -10.0))
	_spawn_prop(reg, "giant_sword_monument", Vector2(63, 108), -40.0, 1.18, 1.4, Color(1.0, 0.85, 0.72), Color(1.0, 0.54, 0.26), 18.0, Vector3(-6.0, 0.0, 11.0))
	for p: Array in [
		[Vector2(35, 144), 25.0, 1.45], [Vector2(70, 138), -30.0, 1.50],
		[Vector2(26, 98), 45.0, 1.65], [Vector2(62, 92), -55.0, 1.65],
		[Vector2(8, 52), 20.0, 1.55], [Vector2(36, 46), -35.0, 1.55],
	]:
		_spawn_prop(reg, "cliff_arch_rock", p[0], p[1], p[2], 2.2, rock_tint)
	_spawn_prop(reg, "ancient_statue", Vector2(18, 22), 18.0, 1.25, 1.8, red_tint)
	_spawn_prop(reg, "hall_grand", Vector2(-52, -168), 0.0, 1.32, 6.2, Color(0.92, 0.54, 0.44), Color(1.0, 0.36, 0.22), 28.0)


static func _dress_yaojie(reg: Node) -> void:
	var jade_tint := Color(0.76, 1.0, 0.82)
	var moss_rock := Color(0.56, 0.82, 0.64)
	# 青丘狐族灵林入口：碧玉莲池 + 满目垂柳繁花 + 翠竹廊道 + 狐族花市木楼 + 古兽神像
	_add_lotus_spring(reg, Vector2(0, 136), 1.22, jade_tint, Color(0.36, 1.0, 0.78))
	_add_alchemy_furnace(reg, Vector2(14, 148), 1.05, jade_tint, Color(0.42, 1.0, 0.76))
	_add_tea_table(reg, Vector2(-12, 148), "青丘百花茶座")

	_spawn_prop(reg, "courtyard_house", Vector2(-24, 148), 66.0, 1.05, 3.4, jade_tint, Color(0.45, 1.0, 0.76), 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(25, 146), -66.0, 1.05, 3.4, jade_tint, Color(0.45, 1.0, 0.76), 18.0)
	_spawn_prop(reg, "market_cart", Vector2(15, 132), -45.0, 1.05, 1.4, jade_tint)
	_spawn_prop(reg, "market_cart", Vector2(-15, 128), 50.0, 1.05, 1.4, jade_tint)
	_spawn_prop(reg, "ancient_statue", Vector2(-15, 98), 32.0, 1.22, 1.8, jade_tint, Color(0.42, 1.0, 0.72), 16.0)
	_spawn_prop(reg, "ancient_statue", Vector2(15, 98), -32.0, 1.22, 1.8, jade_tint, Color(0.42, 1.0, 0.72), 16.0)

	# 繁茂近景垂柳、翠竹与苔藓奇石，彻底消除林间空旷感
	for p: Array in [
		[Vector2(-16, 148), 20.0, 1.25], [Vector2(18, 146), -35.0, 1.30],
		[Vector2(-22, 118), 70.0, 1.42], [Vector2(22, 118), -70.0, 1.38],
		[Vector2(-16, 86), 40.0, 1.35], [Vector2(17, 86), -40.0, 1.35],
		[Vector2(-20, 48), 10.0, 1.45], [Vector2(20, 48), -20.0, 1.45],
	]:
		_spawn_prop(reg, "willow_blossom", p[0], p[1], p[2], 0.9, Color(0.84, 1.0, 0.88))
	for p: Array in [
		[Vector2(-12, 152), 15.0, 1.15], [Vector2(13, 152), -25.0, 1.15],
		[Vector2(-19, 132), 45.0, 1.28], [Vector2(19, 132), -45.0, 1.28],
		[Vector2(-15, 106), 80.0, 1.22], [Vector2(16, 106), -80.0, 1.22],
		[Vector2(-26, 138), 110.0, 1.30], [Vector2(26, 138), -110.0, 1.30],
	]:
		_spawn_prop(reg, "bamboo_cluster", p[0], p[1], p[2], 0.7)
	for p: Array in [
		[Vector2(-27, 134), 30.0, 1.35], [Vector2(27, 134), -30.0, 1.35],
		[Vector2(-23, 104), 55.0, 1.45], [Vector2(23, 104), -55.0, 1.45],
	]:
		_spawn_prop(reg, "cliff_arch_rock", p[0], p[1], p[2], 2.0, moss_rock)

	# 万妖祖殿
	_spawn_prop(reg, "hall_grand", Vector2(0, -214), 0.0, 1.35, 6.4, Color(0.72, 0.96, 0.80), Color(0.45, 1.0, 0.74), 28.0)


static func _dress_mingjie(reg: Node) -> void:
	var ghost_tint := Color(0.58, 0.74, 0.96)
	var cyan_l := Color(0.36, 0.92, 1.0)
	# 西岸鬼市渡口街景：幽冥茶楼 + 鬼灯货车 + 判官巨像 + 幽魂莲池 + 冥河垂柳
	_spawn_prop(reg, "courtyard_house", Vector2(-118, 6), 12.0, 1.06, 3.5, ghost_tint, cyan_l, 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(-97, 5), -10.0, 1.05, 3.5, ghost_tint, cyan_l, 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(-114, 46), 174.0, 1.05, 3.5, ghost_tint, cyan_l, 18.0)
	_spawn_prop(reg, "stone_wall_arch", Vector2(-136, 14), 90.0, 1.05, 1.3, ghost_tint)
	_spawn_prop(reg, "stone_wall_arch", Vector2(-136, 34), 90.0, 1.05, 1.3, ghost_tint)
	_spawn_prop(reg, "market_cart", Vector2(-108, 35), -145.0, 1.06, 1.4, ghost_tint)
	_spawn_prop(reg, "market_cart", Vector2(-96, 12), 20.0, 1.06, 1.4, ghost_tint)
	_spawn_prop(reg, "weapons_rack", Vector2(-86, 13), 8.0, 1.15, 1.0, ghost_tint)
	_spawn_prop(reg, "weapons_rack", Vector2(-86, 35), 172.0, 1.15, 1.0, ghost_tint)

	_add_lotus_spring(reg, Vector2(-110, 24), 1.12, Color(0.58, 0.88, 1.0), cyan_l)
	_add_tea_table(reg, Vector2(-102, 18), "孟婆幽茗桌")

	# 奈何桥头双尊判官石像 + 冥江阴柳
	_spawn_prop(reg, "ancient_statue", Vector2(-76, 13), -85.0, 1.24, 1.8, ghost_tint, cyan_l, 18.0)
	_spawn_prop(reg, "ancient_statue", Vector2(-76, 35), -95.0, 1.24, 1.8, ghost_tint, cyan_l, 18.0)
	for p: Array in [
		[Vector2(-82, 2), 20.0, 1.30], [Vector2(-82, 46), -30.0, 1.30],
		[Vector2(-128, 45), 60.0, 1.25], [Vector2(-128, 3), -40.0, 1.25],
	]:
		_spawn_prop(reg, "willow_blossom", p[0], p[1], p[2], 0.9, Color(0.48, 0.68, 0.92))
	_spawn_prop(reg, "cliff_arch_rock", Vector2(-92, 48), 25.0, 1.35, 2.0, ghost_tint)
	_spawn_prop(reg, "cliff_arch_rock", Vector2(-92, -2), -25.0, 1.35, 2.0, ghost_tint)

	# 东岸森罗主殿
	_spawn_prop(reg, "hall_grand", Vector2(165, -164), 0.0, 1.38, 6.4, Color(0.50, 0.66, 0.94), cyan_l, 28.0)


static func _dress_mojie(reg: Node) -> void:
	var demon_tint := Color(0.58, 0.30, 0.34)
	var rock_tint := Color(0.38, 0.22, 0.26)
	var fire_l := Color(1.0, 0.38, 0.14)
	# 九幽魔城大道：黑市铁铺 + 血焰魔鼎 + 魔军战旗 + 诛仙巨魔剑 + 魔尊巨像 + 火山黑曜岩
	_spawn_prop(reg, "courtyard_house", Vector2(-24, 162), 70.0, 1.08, 3.6, demon_tint, fire_l, 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(24, 162), -70.0, 1.08, 3.6, demon_tint, fire_l, 18.0)
	_spawn_prop(reg, "market_cart", Vector2(-17, 168), 35.0, 1.06, 1.4, demon_tint)
	_spawn_prop(reg, "weapons_rack", Vector2(-14, 144), 18.0, 1.20, 1.0, Color(0.86, 0.32, 0.34))
	_spawn_prop(reg, "weapons_rack", Vector2(14, 144), -18.0, 1.20, 1.0, Color(0.86, 0.32, 0.34))
	_spawn_prop(reg, "weapons_rack", Vector2(-16, 112), 15.0, 1.25, 1.0, Color(0.86, 0.32, 0.34))
	_spawn_prop(reg, "weapons_rack", Vector2(16, 112), -15.0, 1.25, 1.0, Color(0.86, 0.32, 0.34))

	_add_alchemy_furnace(reg, Vector2(12, 152), 1.15, Color(0.95, 0.45, 0.34), fire_l)
	_add_training_dummy(reg, Vector2(11, 166))

	# 左右诛仙巨魔剑 + 魔尊巨像 + 黑曜尖岩
	_spawn_prop(reg, "giant_sword_monument", Vector2(-22, 142), 28.0, 1.28, 1.5, Color(0.84, 0.36, 0.42), fire_l, 18.0, Vector3(7.0, 0.0, 8.0))
	_spawn_prop(reg, "giant_sword_monument", Vector2(22, 142), -28.0, 1.28, 1.5, Color(0.84, 0.36, 0.42), fire_l, 18.0, Vector3(-7.0, 0.0, -8.0))
	_spawn_prop(reg, "ancient_statue", Vector2(-19, 102), 28.0, 1.28, 1.8, demon_tint, fire_l, 18.0)
	_spawn_prop(reg, "ancient_statue", Vector2(19, 102), -28.0, 1.28, 1.8, demon_tint, fire_l, 18.0)
	for p: Array in [
		[Vector2(-29, 148), 20.0, 1.45], [Vector2(29, 148), -20.0, 1.45],
		[Vector2(-26, 86), 45.0, 1.60], [Vector2(26, 86), -45.0, 1.60],
	]:
		_spawn_prop(reg, "cliff_arch_rock", p[0], p[1], p[2], 2.1, rock_tint)

	# 中央与北极魔宫大殿
	_spawn_prop(reg, "hall_grand", Vector2(0, -98), 0.0, 1.22, 5.8, demon_tint, fire_l, 26.0)
	_spawn_prop(reg, "hall_grand", Vector2(0, -224), 0.0, 1.48, 6.8, demon_tint, fire_l, 32.0)


static func _dress_xianjie(reg: Node) -> void:
	var jade_white := Color(1.0, 0.98, 0.91)
	var gold_l := Color(1.0, 0.92, 0.56)
	# 南天玉台华美近景：双瑶池白玉莲台 + 双金身仙尊像 + 汉白玉雕壁 + 绯樱垂柳 + 灵玉翠竹 + 仙丹炉！
	_add_lotus_spring(reg, Vector2(-11, 165), 1.15, jade_white, Color(0.55, 0.96, 1.0))
	_spawn_prop(reg, "lotus_pond_prop", Vector2(11, 165), 45.0, 1.15, 1.8, jade_white, Color(0.55, 0.96, 1.0), 16.0)
	_add_alchemy_furnace(reg, Vector2(15, 183), 1.10, Color(1.0, 0.92, 0.68), gold_l)
	_add_tea_table(reg, Vector2(-15, 183), "瑶池琼浆席")

	_spawn_prop(reg, "ancient_statue", Vector2(-16, 152), 24.0, 1.24, 1.8, Color(1.0, 0.95, 0.78), gold_l, 18.0)
	_spawn_prop(reg, "ancient_statue", Vector2(16, 152), -24.0, 1.24, 1.8, Color(1.0, 0.95, 0.78), gold_l, 18.0)
	_spawn_prop(reg, "stone_wall_arch", Vector2(-24, 185), 32.0, 1.10, 1.4, jade_white)
	_spawn_prop(reg, "stone_wall_arch", Vector2(24, 185), -32.0, 1.10, 1.4, jade_white)

	for p: Array in [
		[Vector2(-20, 174), 20.0, 1.28], [Vector2(20, 174), -20.0, 1.28],
		[Vector2(-26, 156), 55.0, 1.38], [Vector2(26, 156), -55.0, 1.38],
		[Vector2(-19, 102), 30.0, 1.32], [Vector2(19, 102), -30.0, 1.32],
	]:
		_spawn_prop(reg, "willow_blossom", p[0], p[1], p[2], 0.9, Color(1.0, 0.92, 0.96))
	for p: Array in [
		[Vector2(-28, 168), 15.0, 1.20], [Vector2(28, 168), -15.0, 1.20],
		[Vector2(-20, 146), 45.0, 1.18], [Vector2(20, 146), -45.0, 1.18],
		[Vector2(-23, 86), 70.0, 1.25], [Vector2(23, 86), -70.0, 1.25],
	]:
		_spawn_prop(reg, "bamboo_cluster", p[0], p[1], p[2], 0.7, Color(0.82, 1.0, 0.92))

	# 中层仙阁厢殿 + 上层与极顶宏伟【凌霄宝殿】
	_spawn_prop(reg, "courtyard_house", Vector2(-26, 62), 68.0, 1.12, 3.6, jade_white, gold_l, 18.0)
	_spawn_prop(reg, "courtyard_house", Vector2(26, 62), -68.0, 1.12, 3.6, jade_white, gold_l, 18.0)
	_spawn_prop(reg, "hall_grand", Vector2(0, -68), 0.0, 1.38, 6.4, Color(1.0, 0.96, 0.84), gold_l, 30.0)
	_spawn_prop(reg, "hall_grand", Vector2(0, -200), 0.0, 1.52, 7.0, Color(1.0, 0.95, 0.80), gold_l, 34.0)


static func _dress_shenjie(reg: Node) -> void:
	var star_tint := Color(0.76, 0.64, 1.0)
	var rock_tint := Color(0.56, 0.44, 0.88)
	var violet_l := Color(0.84, 0.62, 1.0)
	# 星穹登陆残台：双柄太初巨神剑 + 太古神尊像 + 星髓灵池 + 星岩断壁 + 太初神殿
	_add_lotus_spring(reg, Vector2(0, 126), 1.20, star_tint, violet_l)
	_add_alchemy_furnace(reg, Vector2(14, 140), 1.08, star_tint, violet_l)

	_spawn_prop(reg, "giant_sword_monument", Vector2(-16, 124), 32.0, 1.35, 1.6, Color(0.90, 0.78, 1.0), violet_l, 20.0, Vector3(9.0, 0.0, 8.0))
	_spawn_prop(reg, "giant_sword_monument", Vector2(16, 124), -32.0, 1.35, 1.6, Color(0.90, 0.78, 1.0), violet_l, 20.0, Vector3(-9.0, 0.0, -8.0))
	_spawn_prop(reg, "ancient_statue", Vector2(-22, 138), 40.0, 1.26, 1.8, star_tint, Color(1.0, 0.86, 0.48), 18.0)
	_spawn_prop(reg, "ancient_statue", Vector2(22, 138), -40.0, 1.26, 1.8, star_tint, Color(1.0, 0.86, 0.48), 18.0)
	_spawn_prop(reg, "stone_wall_arch", Vector2(-24, 149), 30.0, 1.08, 1.4, rock_tint)
	_spawn_prop(reg, "stone_wall_arch", Vector2(24, 149), -30.0, 1.08, 1.4, rock_tint)
	_spawn_prop(reg, "cliff_arch_rock", Vector2(-28, 128), 35.0, 1.45, 2.1, rock_tint)
	_spawn_prop(reg, "cliff_arch_rock", Vector2(28, 128), -35.0, 1.45, 2.1, rock_tint)

	# 中央与北极【太初神殿】
	_spawn_prop(reg, "hall_grand", Vector2(0, -24), 0.0, 1.22, 5.8, Color(0.68, 0.56, 0.96), violet_l, 28.0)
	_spawn_prop(reg, "hall_grand", Vector2(0, -172), 0.0, 1.56, 7.2, Color(0.72, 0.60, 1.0), Color(1.0, 0.86, 0.48), 34.0)


# ============================================================
# 2. 活态村镇交互设施（练剑木桩 / 茶肆桌 / 灵泉莲池 / 青铜丹炉）
# ============================================================
static func _add_lotus_spring(reg: Node, pos2: Vector2, sc: float, tint: Color, light_col: Color) -> void:
	var n := _spawn_prop(reg, "lotus_pond_prop", pos2, 0.0, sc, 1.8, tint, light_col, 16.0)
	var state := {"used": false}
	var p3 := n.position
	reg.interactables.append({
		"node": n, "r": 4.2,
		"prompt": func():
			return "F 汲取【灵泉莲池】（回满灵气 · 采灵露）" if not state["used"] else "F 临池洗心（回满灵气）",
		"act": func():
			if reg.player and is_instance_valid(reg.player):
				reg.player.qi = reg.player.max_qi
				reg.player.hp = minf(reg.player.max_hp, reg.player.hp + reg.player.max_hp * 0.35)
			Fx.burst(p3 + Vector3(0.0, 1.2, 0.0), light_col, 1.4, 0.5)
			var am: Node = reg.get_node_or_null("/root/AudioMgr")
			if am and am.has_method("play_sfx"):
				am.play_sfx("alchemy")
			if not state["used"]:
				state["used"] = true
				GameState.herbs += 2
				GameState.lingshi += 18
				GameState.say("🪷 汲取灵泉甘露！灵气全满，获灵草×2、灵石+18！", Color(0.46, 0.98, 0.88))
			else:
				GameState.say("🪷 灵泉清冽涤尘，你的灵气已然充盈！", Color(0.55, 0.96, 1.0))
			GameState.changed.emit(),
	})


static func _add_alchemy_furnace(reg: Node, pos2: Vector2, sc: float, tint: Color, light_col: Color) -> void:
	var n := _spawn_prop(reg, "alchemy_furnace_prop", pos2, 15.0, sc, 1.4, tint, light_col, 16.0)
	var p3 := n.position
	reg.interactables.append({
		"node": n, "r": 3.8,
		"prompt": func(): return "F 借炉炼丹【青铜八卦丹炉】",
		"act": func(): _open_furnace_dialog(reg, p3),
	})


static func _open_furnace_dialog(reg: Node, fpos: Vector3) -> void:
	var gs := GameState
	var body := "【宗门八卦青铜丹炉】炉火正旺！\n当前灵草：%d   妖丹：%d   灵石：%d\n\n可借宗门地火当场开炉炼丹：" % [gs.herbs, gs.beast_cores, gs.lingshi]
	var opts: Array = [
		["炼制【回元丹】（灵草×2 → 战斗回血）", func():
			if gs.herbs < 2:
				gs.say("灵草不足（需 2 株）！", Color(1.0, 0.55, 0.45))
				return
			gs.herbs -= 2
			gs.pills["huiyuan"] = int(gs.pills.get("huiyuan", 0)) + 1
			Fx.burst(fpos + Vector3(0, 2.2, 0), Color(0.42, 1.0, 0.72), 1.6, 0.5)
			gs.say("🔥 丹香四溢！炼成【回元丹】×1！", Color(0.52, 1.0, 0.76))
			gs.changed.emit()],
		["炼制【聚灵丹】（灵草×3 + 妖丹×1 → 修为大涨）", func():
			if gs.herbs < 3 or gs.beast_cores < 1:
				gs.say("材料不足（需灵草×3、妖丹×1）！", Color(1.0, 0.55, 0.45))
				return
			gs.herbs -= 3
			gs.beast_cores -= 1
			gs.pills["juling"] = int(gs.pills.get("juling", 0)) + 1
			Fx.burst(fpos + Vector3(0, 2.2, 0), Color(0.46, 0.94, 1.0), 1.8, 0.6)
			gs.say("✨ 金丹出炉！炼成【聚灵丹】×1！", Color(0.55, 0.96, 1.0))
			gs.changed.emit()],
		["打开随身洞府灵田（快捷键 G）", func(): reg.open_cave_panel()],
		["收火离开"],
	]
	reg.hud.show_dialog("青 铜 八 卦 丹 炉", body, opts)


static func _add_training_dummy(reg: Node, pos2: Vector2) -> void:
	var y: float = reg.ground_y(pos2.x, pos2.y)
	var root := Node3D.new()
	root.position = Vector3(pos2.x, y, pos2.y)
	reg.add_child(root)
	var wood := Toon.make(Color(0.54, 0.36, 0.20), {"outline": true})
	var rope := Toon.make(Color(0.84, 0.72, 0.42), {"outline": true})
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.24
	pm.bottom_radius = 0.28
	pm.height = 2.0
	post.mesh = pm
	post.material_override = wood
	post.position.y = 1.0
	root.add_child(post)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(1.25, 0.16, 0.16)
	arm.mesh = am
	arm.material_override = wood
	arm.position.y = 1.38
	root.add_child(arm)
	var wrap := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.27
	wm.bottom_radius = 0.27
	wm.height = 0.52
	wrap.mesh = wm
	wrap.material_override = rope
	wrap.position.y = 1.12
	root.add_child(wrap)
	reg._add_cylinder_collider(root.position, 0.45, 2.0)

	var hits := {"n": 0}
	var dpos := root.position
	reg.interactables.append({
		"node": root, "r": 3.4,
		"prompt": func(): return "F 挥剑试招【演武练剑木桩】",
		"act": func():
			hits["n"] = int(hits["n"]) + 1
			var st: Dictionary = GameState.player_stats()
			var dmg := int(float(st.get("atk", 18.0)) * reg._rng.randf_range(0.95, 1.25))
			var tw := root.create_tween()
			tw.tween_property(root, "rotation:z", deg_to_rad(14.0), 0.08)
			tw.tween_property(root, "rotation:z", deg_to_rad(-8.0), 0.10)
			tw.tween_property(root, "rotation:z", 0.0, 0.12)
			Fx.burst(dpos + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.88, 0.42), 1.1, 0.35)
			Fx.damage_number(dpos + Vector3(0.0, 2.2, 0.0), "试剑 %d!" % dmg, Color(1.0, 0.90, 0.42), true)
			var audio: Node = reg.get_node_or_null("/root/AudioMgr")
			if audio and audio.has_method("play_sfx"):
				audio.play_sfx("sword_slash")
			if int(hits["n"]) <= 5 and GameState.equipped_xinfa != "":
				GameState.add_xiuwei(8.0 + float(GameState.realm_idx) * 6.0, "演武试剑")
				GameState.say("⚔ 剑气贯桩！造成 %d 伤害，剑意精进！（%d/5）" % [dmg, int(hits["n"])], Color(1.0, 0.88, 0.46))
			else:
				GameState.say("⚔ 演武木桩实测伤害：%d（装备高阶宝器与功法可大幅提升）" % dmg, Color(0.88, 0.92, 0.98)),
	})


static func _add_tea_table(reg: Node, pos2: Vector2, title: String) -> void:
	var y: float = reg.ground_y(pos2.x, pos2.y)
	var root := Node3D.new()
	root.position = Vector3(pos2.x, y, pos2.y)
	reg.add_child(root)
	var wood := Toon.make(Color(0.46, 0.26, 0.14), {"outline": true})
	var jade := Toon.make(Color(0.62, 0.88, 0.82), {"outline": true, "spec": 0.45})
	var top := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.88
	tm.bottom_radius = 0.82
	tm.height = 0.14
	top.mesh = tm
	top.material_override = wood
	top.position.y = 0.84
	root.add_child(top)
	var leg := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.16
	lm.bottom_radius = 0.26
	lm.height = 0.82
	leg.mesh = lm
	leg.material_override = wood
	leg.position.y = 0.41
	root.add_child(leg)
	var pot := MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 0.16
	pm.height = 0.26
	pot.mesh = pm
	pot.material_override = jade
	pot.position = Vector3(0.0, 1.02, 0.0)
	root.add_child(pot)
	for i in 3:
		var ang := TAU * float(i) / 3.0
		var stool := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.24
		sm.bottom_radius = 0.22
		sm.height = 0.48
		stool.mesh = sm
		stool.material_override = wood
		stool.position = Vector3(cos(ang) * 1.15, 0.24, sin(ang) * 1.15)
		root.add_child(stool)

	var p3 := root.position
	reg.interactables.append({
		"node": root, "r": 3.4,
		"prompt": func(): return "F 歇脚品茗【%s】（气血灵气全满）" % title,
		"act": func():
			if reg.player and is_instance_valid(reg.player):
				reg.player.hp = reg.player.max_hp
				reg.player.qi = reg.player.max_qi
			Fx.ring(p3 + Vector3(0.0, 0.6, 0.0), Color(0.56, 0.96, 0.78), 2.6, 0.6)
			GameState.say("🍵 满饮一盏灵雾清茶，顿觉神清气爽，气血与灵气尽数恢复！", Color(0.62, 0.98, 0.78))
			GameState.changed.emit(),
	})


# ============================================================
# 3. 全路径夹道造景（告别光秃道路！）
# ============================================================
static func _dress_roadsides(reg: Node) -> void:
	var paths: Array = reg.def.get("paths", [])
	if paths.is_empty():
		return
	var rid: String = reg.region_id
	var sp2: Vector2 = reg.def["spawn"]
	var xf_map := {}
	var add_xf := func(mdl: String, x: float, z: float, yaw: float, sc: float):
		if not xf_map.has(mdl):
			xf_map[mdl] = []
		var gy: float = reg.ground_y(x, z)
		xf_map[mdl].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(x, gy - 0.12, z)))

	var pool := ["stone_lantern", "bamboo_cluster", "willow_blossom", "cliff_arch_rock"]
	match rid:
		"luoxia":
			pool = ["stone_lantern", "cliff_arch_rock", "weapons_rack", "rock_b"]
		"yaojie":
			pool = ["spirit_mushroom", "bamboo_cluster", "willow_blossom", "beast_totem"]
		"mingjie":
			pool = ["stone_lantern", "spider_lily", "willow_blossom", "cliff_arch_rock"]
		"mojie":
			pool = ["blood_obelisk", "lava_spire", "weapons_rack", "cliff_arch_rock"]
		"xianjie":
			pool = ["jade_pillar", "willow_blossom", "bamboo_cluster", "stone_lantern"]
		"shenjie":
			pool = ["divine_monolith", "cliff_arch_rock", "giant_sword_monument"]

	var step_idx := 0
	for seg in paths:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var span := b - a
		var slen := span.length()
		if slen < 20.0:
			continue
		var dir := span / slen
		var right := Vector2(-dir.y, dir.x)
		var count := int(slen / 36.0)
		for i in range(1, count):
			var t := float(i) / float(count)
			var base := a.lerp(b, t)
			for side: float in [-1.0, 1.0]:
				var off_d := 8.5 if (step_idx % 2 == 0) else 12.0
				var p := base + right * (side * off_d)
				if p.distance_to(sp2) < 22.0:
					continue
				if reg.terrain.zone_at(p.x, p.y) == "lake":
					continue
				var gy: float = reg.ground_y(p.x, p.y)
				if rid in ["xianjie", "shenjie"] and gy < 2.0:
					continue
				if reg.terrain.normal_at(p.x, p.y).y < 0.74:
					continue
				var mdl: String = pool[(step_idx + (1 if side > 0.0 else 0)) % pool.size()]
				var sc := 1.05
				if mdl == "cliff_arch_rock":
					sc = 0.85
				elif mdl == "giant_sword_monument":
					sc = 0.78
				elif mdl == "spider_lily":
					sc = 2.1
				add_xf.call(mdl, p.x, p.y, atan2(dir.x, dir.y) + side * 0.4, sc)
			step_idx += 1

	for mdl in xf_map:
		var arr: Array = xf_map[mdl]
		reg._multimesh(mdl, arr, mdl != "spider_lily")


# ============================================================
# 4. 2400m 全图 24 处野外微型聚落 / 剑冢 / 亭台 / 灵泉 / 营寨（彻底告别大地图空旷！）
# ============================================================
const MICRO_KINDS := ["roadside_pavilion", "sword_cairn", "mini_hamlet", "spirit_shrine", "statue_ruin", "wild_camp"]

const MICRO_NAMES := {
	"qingyun": ["青松歇脚亭", "断剑石坪", "山麓茶舍", "翠竹灵泉", "古道仙像", "云岭猎营"],
	"luoxia": ["赤壁望楼", "残剑红崖", "镖队驿站", "地火丹坑", "风蚀古像", "血煞哨寨"],
	"yaojie": ["青丘花亭", "狐林剑冢", "百妖木舍", "荧光灵池", "妖神石像", "群兽营地"],
	"mingjie": ["忘川渡亭", "黄泉剑丘", "鬼灯旧屋", "幽魂寒池", "阴司判像", "冥兵哨营"],
	"mojie": ["黑曜烽亭", "诛仙剑阵", "魔铁营屋", "血焰丹潭", "魔尊残像", "血卫前哨"],
	"xianjie": ["听云玉亭", "凌霄剑坪", "白玉仙阁", "瑶池莲台", "金身仙像", "巡天玉哨"],
	"shenjie": ["观星残台", "太初神剑", "星墟古亭", "星髓灵池", "上古神像", "法则遗营"],
}


static func _build_wilderness_micro_landmarks(reg: Node) -> void:
	var rid: String = reg.region_id
	var names: Array = MICRO_NAMES.get(rid, MICRO_NAMES["qingyun"])
	var sp2: Vector2 = reg.def["spawn"]
	var placed: Array[Vector2] = []
	var golden := 2.3999632  # 黄金角：2400m 全地图四面八方均匀覆盖，零大片空白！

	# 仙界与神界基于实心浮空岛与主陆坐标布点；其余五界全 2400m 黄金螺旋分布
	var candidates: Array[Vector2] = []
	if rid in ["xianjie", "shenjie"]:
		for isl in reg.def.get("islands", []):
			var ip: Vector2 = isl["pos"]
			var ir: float = float(isl["r"]) * 0.55
			candidates.append(ip + Vector2(ir * 0.7, ir * 0.5))
			candidates.append(ip + Vector2(-ir * 0.7, -ir * 0.45))
			candidates.append(ip + Vector2(0.0, ir * 0.78))
		for k in 14:
			var ang := float(k) * golden
			var rad := 95.0 + float(k) * 18.0
			candidates.append(Vector2(cos(ang) * rad, sin(ang) * rad - 20.0))
	else:
		for k in 44:
			var t := (float(k) + 0.5) / 44.0
			var rad := lerpf(155.0, TerrainGen.HALF * 0.87, sqrt(t))
			var ang := float(k) * golden + float(reg.def.get("seed", 1)) * 0.13
			candidates.append(Vector2(cos(ang) * rad, sin(ang) * rad))

	var is_web := OS.has_feature("web")
	var target_count := 14 if is_web else 24
	var idx := 0
	for c in candidates:
		if placed.size() >= target_count:
			break
		if absf(c.x) > TerrainGen.HALF * 0.88 or absf(c.y) > TerrainGen.HALF * 0.88:
			continue
		if c.distance_to(sp2) < 95.0:
			continue
		if reg.terrain.zone_at(c.x, c.y) != "wild":
			continue
		var gy: float = reg.ground_y(c.x, c.y)
		if rid in ["xianjie", "shenjie"] and gy < 3.5:
			continue
		if reg.terrain.normal_at(c.x, c.y).y < 0.78:
			continue
		# 避免重叠主 POI 或其他微地标
		var too_close := false
		for p in reg.pois:
			var pv: Vector3 = p["pos"]
			if c.distance_to(Vector2(pv.x, pv.z)) < 85.0:
				too_close = true
				break
		if too_close:
			continue
		for q in placed:
			if c.distance_to(q) < 125.0:
				too_close = true
				break
		if too_close:
			continue

		placed.append(c)
		var kind: String = MICRO_KINDS[idx % MICRO_KINDS.size()]
		var spot_name: String = "%s·%d" % [str(names[idx % names.size()]), (idx / MICRO_KINDS.size()) + 1]
		_construct_micro_spot(reg, c, kind, spot_name, idx)
		reg.scenic_spots.append({
			"name": spot_name,
			"kind": kind,
			"pos": Vector3(c.x, gy, c.y),
		})
		idx += 1


static func _realm_tint(rid: String) -> Color:
	match rid:
		"luoxia": return Color(1.0, 0.76, 0.62)
		"yaojie": return Color(0.76, 1.0, 0.82)
		"mingjie": return Color(0.56, 0.74, 0.96)
		"mojie": return Color(0.58, 0.30, 0.34)
		"xianjie": return Color(1.0, 0.97, 0.88)
		"shenjie": return Color(0.74, 0.62, 1.0)
	return Color.WHITE


static func _construct_micro_spot(reg: Node, c: Vector2, kind: String, spot_name: String, idx: int) -> void:
	var rid: String = reg.region_id
	var tint := _realm_tint(rid)
	var yaw := float((idx * 53) % 360)
	var gy: float = reg.ground_y(c.x, c.y)
	var accent := Color(1.0, 0.86, 0.44)
	if rid == "yaojie":
		accent = Color(0.42, 1.0, 0.76)
	elif rid == "mingjie":
		accent = Color(0.38, 0.92, 1.0)
	elif rid == "mojie":
		accent = Color(1.0, 0.40, 0.16)
	elif rid == "shenjie":
		accent = Color(0.84, 0.64, 1.0)

	match kind:
		"roadside_pavilion":
			_spawn_prop(reg, "pavilion", c, yaw, 1.18, 2.8, tint)
			_spawn_prop(reg, "willow_blossom", c + Vector2(8.0, 4.0), yaw + 40.0, 1.12, 0.8, tint)
			_spawn_prop(reg, "bamboo_cluster", c + Vector2(-7.5, -5.0), yaw - 30.0, 1.15, 0.6, tint)
			_spawn_prop(reg, "stone_lantern", c + Vector2(5.0, -5.5), 0.0, 1.0, 0.0, tint)
		"sword_cairn":
			_spawn_prop(reg, "giant_sword_monument", c, yaw, 1.12, 1.3, tint, Color.TRANSPARENT, 14.0, Vector3(6.0, 0.0, -8.0))
			_spawn_prop(reg, "giant_sword_monument", c + Vector2(5.2, -3.4), yaw + 115.0, 0.72, 0.0, tint, Color.TRANSPARENT, 12.0, Vector3(-12.0, 0.0, 14.0))
			_spawn_prop(reg, "cliff_arch_rock", c + Vector2(-7.0, 4.5), yaw + 60.0, 1.15, 1.6, tint)
			_spawn_prop(reg, "weapons_rack", c + Vector2(4.0, 5.5), yaw + 180.0, 1.0, 0.8, tint)
		"mini_hamlet":
			_spawn_prop(reg, "courtyard_house", c + Vector2(-6.0, -4.0), yaw + 25.0, 0.96, 3.0, tint)
			_spawn_prop(reg, "courtyard_house", c + Vector2(6.5, -2.5), yaw - 35.0, 0.92, 2.8, tint)
			_spawn_prop(reg, "stone_wall_arch", c + Vector2(0.0, -10.0), yaw, 0.95, 1.2, tint)
			_spawn_prop(reg, "market_cart", c + Vector2(1.5, 5.5), yaw + 80.0, 1.0, 1.2, tint)
			_spawn_prop(reg, "bamboo_cluster", c + Vector2(-11.0, 4.0), yaw, 1.1, 0.6, tint)
		"spirit_shrine":
			_spawn_prop(reg, "lotus_pond_prop", c, yaw, 1.15, 1.7, tint)
			_spawn_prop(reg, "alchemy_furnace_prop", c + Vector2(6.5, -3.0), yaw + 30.0, 0.96, 1.2, tint)
			_spawn_prop(reg, "willow_blossom", c + Vector2(-7.5, -4.5), yaw, 1.2, 0.8, tint)
			_spawn_prop(reg, "bamboo_cluster", c + Vector2(7.0, 6.0), yaw + 55.0, 1.18, 0.6, tint)
		"statue_ruin":
			_spawn_prop(reg, "ancient_statue", c, yaw, 1.22, 1.6, tint)
			_spawn_prop(reg, "stone_wall_arch", c + Vector2(0.0, -7.0), yaw, 1.05, 1.3, tint)
			_spawn_prop(reg, "cliff_arch_rock", c + Vector2(-8.0, 3.0), yaw + 40.0, 1.25, 1.7, tint)
			_spawn_prop(reg, "stone_lantern", c + Vector2(6.0, 4.5), 0.0, 1.05, 0.0, tint)
		_:
			# wild_camp 野外营寨 + 驻守妖兽或魔修（让 2400m 荒野探索处处有活态战斗！）
			_spawn_prop(reg, "weapons_rack", c + Vector2(-5.5, 3.5), yaw + 30.0, 1.12, 0.9, tint)
			_spawn_prop(reg, "market_cart", c + Vector2(5.5, -3.0), yaw - 45.0, 1.05, 1.3, tint)
			_spawn_prop(reg, "cliff_arch_rock", c + Vector2(-6.5, -6.0), yaw + 80.0, 1.22, 1.7, tint)
			_spawn_prop(reg, "courtyard_house", c + Vector2(2.0, -8.0), yaw, 0.88, 2.8, tint)
			if not bool(reg.def.get("safe", false)) or c.length() > 360.0:
				var base_r := 0
				match rid:
					"luoxia": base_r = 1
					"yaojie", "mingjie": base_r = 2
					"mojie": base_r = 3
					"xianjie": base_r = 4
					"shenjie": base_r = 5
				if idx % 2 == 0:
					reg._spawn_beast({"name": "荒野护营妖兽", "pos": c + Vector2(3.5, 6.0), "realm": base_r, "stage": 1, "tint": accent})
				else:
					reg._spawn_enemy({"name": "外环劫修头目", "pos": c + Vector2(3.5, 6.0), "realm": base_r, "stage": 1}, "demon")

	# 仅前 10 处加微弱暖光，保持手机端光源预算轻盈
	if idx < 10 and reg.lighting:
		reg.lighting.register_point_light(Vector3(c.x, gy + 3.5, c.y), accent, 1.8, 20.0, false)


# ============================================================
# 5. 群落式森林 / 竹海 / 垂柳 / 奇石 / 近景繁茂花草 MultiMesh 生态
# ============================================================
static func _scatter_dense_groves(reg: Node) -> void:
	var rid: String = reg.region_id
	var sp2: Vector2 = reg.def["spawn"]
	var rng: RandomNumberGenerator = reg._rng
	var buckets := {}

	var push := func(mdl: String, pos: Vector3, yaw: float, sc: float):
		if not buckets.has(mdl):
			buckets[mdl] = []
		buckets[mdl].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), pos))

	var grove_trees: Array = ["pine_tree", "tree_round", "bamboo_cluster", "willow_blossom"]
	var grove_rocks: Array = ["cliff_arch_rock", "rock_b", "rock_a"]
	var ground_mdl: String = str(reg.def.get("ground_model", "grass_tuft"))
	var gsc: Array = reg.def.get("ground_scale", [0.85, 1.65])
	var g_min := float(gsc[0])
	var g_max := float(gsc[1])

	match rid:
		"luoxia":
			grove_trees = ["pine_tree", "cliff_arch_rock", "rock_b"]
			grove_rocks = ["cliff_arch_rock", "rock_b", "rock_a"]
		"yaojie":
			grove_trees = ["demon_giant_tree", "willow_blossom", "bamboo_cluster", "spirit_mushroom", "tree_round"]
			grove_rocks = ["cliff_arch_rock", "spirit_mushroom", "rock_b"]
		"mingjie":
			grove_trees = ["willow_blossom", "pine_tree", "cliff_arch_rock"]
			grove_rocks = ["cliff_arch_rock", "rock_b", "spider_lily"]
		"mojie":
			grove_trees = ["lava_spire", "blood_obelisk", "cliff_arch_rock"]
			grove_rocks = ["cliff_arch_rock", "rock_b", "rock_a"]
		"xianjie":
			grove_trees = ["willow_blossom", "bamboo_cluster", "tree_round", "jade_pillar"]
			grove_rocks = ["cliff_arch_rock", "jade_pillar", "rock_a"]
		"shenjie":
			grove_trees = ["divine_monolith", "cliff_arch_rock", "giant_sword_monument"]
			grove_rocks = ["cliff_arch_rock", "rock_b", "rock_a"]

	# A. 近景环带繁茂生态（玩家周围 24m ~ 240m：立即在镜头前景与中景呈现葱郁层次！）
	var is_web := OS.has_feature("web")
	var near_flora := (200 if is_web else 480) if rid not in ["xianjie", "shenjie"] else (110 if is_web else 220)
	for _i in near_flora:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(20.0, 230.0)
		var x := sp2.x + cos(ang) * r
		var z := sp2.y + sin(ang) * r
		if absf(x) > TerrainGen.HALF * 0.9 or absf(z) > TerrainGen.HALF * 0.9:
			continue
		var zone: String = reg.terrain.zone_at(x, z)
		if zone == "lake" or zone == "path":
			continue
		if zone == "flat":
			var paved := false
			for f in reg.def["flats"]:
				if f.get("paved", false) and Vector2(x, z).distance_to(f["pos"]) < float(f["r"]) + 0.5:
					paved = true
					break
			if paved:
				continue
		var gy: float = reg.ground_y(x, z)
		if rid in ["xianjie", "shenjie"] and gy < 2.5:
			continue
		if reg.terrain.normal_at(x, z).y < 0.76:
			continue
		var sc := rng.randf_range(g_min * 1.05, g_max * 1.25)
		push.call(ground_mdl, Vector3(x, gy - 0.05, z), rng.randf() * TAU, sc)

	var near_trees := (48 if is_web else 95) if rid not in ["xianjie", "shenjie"] else (24 if is_web else 42)
	for _i in near_trees:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(34.0, 250.0)
		var x := sp2.x + cos(ang) * r
		var z := sp2.y + sin(ang) * r
		if not reg.terrain.is_scatter_ok(x, z, 0.88):
			continue
		var gy: float = reg.ground_y(x, z)
		if rid in ["xianjie", "shenjie"] and gy < 2.5:
			continue
		var mdl: String = grove_trees[rng.randi() % grove_trees.size()]
		var sc := rng.randf_range(0.88, 1.48)
		if mdl == "demon_giant_tree":
			sc = rng.randf_range(1.6, 2.7)
		elif mdl == "cliff_arch_rock":
			sc = rng.randf_range(0.75, 1.35)
		push.call(mdl, Vector3(x, gy - 0.14, z), rng.randf() * TAU, sc)

	# B. 全图 2400m 44 片有机林海 / 竹林 / 奇石群落（走到世界任何角落都郁郁葱葱、绝不荒芜！）
	var grove_centers: Array[Vector2] = []
	if rid in ["xianjie", "shenjie"]:
		for isl in reg.def.get("islands", []):
			var ip: Vector2 = isl["pos"]
			grove_centers.append(ip + Vector2(18.0, -14.0))
			grove_centers.append(ip + Vector2(-20.0, 16.0))
	else:
		var g_total := 22 if is_web else 44
		for g_i in g_total:
			var t := (float(g_i) + 0.5) / float(g_total)
			var rad := lerpf(110.0, TerrainGen.HALF * 0.89, sqrt(t))
			var ang := float(g_i) * 2.3999632 + 1.15
			var gx := cos(ang) * rad
			var gz := sin(ang) * rad
			if reg.terrain.zone_at(gx, gz) == "wild":
				grove_centers.append(Vector2(gx, gz))

	var per_grove_trees := 8 if is_web else 14
	for gc in grove_centers:
		# 每片群落种 14(Web 8) 棵树/竹/柳 + 4 块奇石 + 26 簇地表花草/灵菇/彼岸花
		for _t in per_grove_trees:
			var a := rng.randf() * TAU
			var d := rng.randf_range(4.0, 52.0)
			var x := gc.x + cos(a) * d
			var z := gc.y + sin(a) * d
			if not reg.terrain.is_scatter_ok(x, z, 0.90):
				continue
			if Vector2(x, z).distance_to(sp2) < 34.0:
				continue
			var gy: float = reg.ground_y(x, z)
			if rid in ["xianjie", "shenjie"] and gy < 2.5:
				continue
			var mdl: String = grove_trees[rng.randi() % grove_trees.size()]
			var sc := rng.randf_range(0.85, 1.55)
			if mdl == "demon_giant_tree":
				sc = rng.randf_range(1.7, 3.0)
			elif mdl == "giant_sword_monument":
				sc = rng.randf_range(0.65, 1.05)
			push.call(mdl, Vector3(x, gy - 0.14, z), rng.randf() * TAU, sc)

		for _r in 4:
			var a := rng.randf() * TAU
			var d := rng.randf_range(5.0, 44.0)
			var x := gc.x + cos(a) * d
			var z := gc.y + sin(a) * d
			if not reg.terrain.is_scatter_ok(x, z, 0.90):
				continue
			var gy: float = reg.ground_y(x, z)
			if rid in ["xianjie", "shenjie"] and gy < 2.5:
				continue
			var rmdl: String = grove_rocks[rng.randi() % grove_rocks.size()]
			var sc := rng.randf_range(0.75, 1.45)
			push.call(rmdl, Vector3(x, gy - 0.18, z), rng.randf() * TAU, sc)

		for _g in 26:
			var a := rng.randf() * TAU
			var d := rng.randf_range(2.0, 56.0)
			var x := gc.x + cos(a) * d
			var z := gc.y + sin(a) * d
			if absf(x) > TerrainGen.HALF * 0.92 or absf(z) > TerrainGen.HALF * 0.92:
				continue
			if reg.terrain.zone_at(x, z) != "wild":
				continue
			var gy: float = reg.ground_y(x, z)
			if rid in ["xianjie", "shenjie"] and gy < 2.5:
				continue
			if reg.terrain.normal_at(x, z).y < 0.78:
				continue
			push.call(ground_mdl, Vector3(x, gy - 0.05, z), rng.randf() * TAU, rng.randf_range(g_min, g_max * 1.2))

	# 批量提交至 MultiMesh（带距离剔除，极少 Draw Call，手机与桌面流畅丝滑！）
	for mdl in buckets:
		var arr: Array = buckets[mdl]
		var cast_s: bool = not (mdl in ["grass_tuft", "spider_lily", "spirit_mushroom"])
		reg._multimesh(mdl, arr, cast_s)
