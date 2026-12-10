class_name TerrainGen
extends RefCounted
## 六界超大箱庭差异化地形生成器（640m × 640m，7 种完全独立的宏观地理拓扑）：
## - mountain_sect    青云山门：南低北高 36m 三重登仙山岳 + 东侧山涧巨湖 + 西侧剑冢峭壁
## - winding_canyon   落霞大峡谷：45m 赤壁夹道 S 形蜿蜒大峡谷 + 谷底浅溪 + 峭壁高台起点
## - archipelago_lake 万妖青丘：460m 碧翠巨湖泽国 + 6 座苔藓灵岛（中岛 34m 古妖神树）
## - styx_divide      幽冥渡口：75m 宽忘川大江纵贯东西两岸 + 彼岸花高崖 + 奈何跨江石桥
## - lava_caldera     九幽魔域：全图沸腾火山熔岩海 + 6 座黑曜玄岩浮岛 + 火山顶魔尊王座
## - celestial_citadel上清仙宫：瑶池金碧天海 + 对称阶梯白玉天台 + 东西瑶池浮亭
## - shattered_void   太初神墟：无底紫霄星海虚空 + 5 块高低错落的碎裂星界浮陆

const SIZE := 720.0
const STEP := 4.5
const HALF := 320.0
const WATER_LEVEL := 0.2

var def: Dictionary
var style := "mountain_sect"
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var tint := FastNoiseLite.new()


func _init(d: Dictionary) -> void:
	def = d
	style = str(d.get("terrain_style", "mountain_sect"))
	noise.seed = int(d.get("seed", 1))
	noise.frequency = 0.0055
	noise.fractal_octaves = 3
	detail.seed = int(d.get("seed", 1)) + 11
	detail.frequency = 0.028
	tint.seed = int(d.get("seed", 1)) + 29
	tint.frequency = 0.015


func canyon_center_x(z: float) -> float:
	return sin(z * 0.0115) * 90.0


func river_center_x(z: float) -> float:
	var rv: Dictionary = def.get("river", {})
	var base_x: float = float(rv.get("x", 0.0))
	var amp: float = float(rv.get("amp", 36.0))
	return base_x + sin(z * 0.0085) * amp


func _island_mound(x: float, z: float, base_sea: float, extra_noise: float) -> float:
	var h := base_sea
	var p := Vector2(x, z)
	for isl in def.get("islands", []):
		var d := p.distance_to(isl["pos"])
		var r: float = float(isl["r"])
		var edge: float = float(isl.get("edge", 18.0))
		var ih: float = float(isl["h"])
		var w := 1.0 - smoothstep(r, r + edge, d)
		if w > 0.001:
			var dome := (1.0 - clampf(d / maxf(r, 1.0), 0.0, 1.0) * 0.22) * ih
			h = maxf(h, lerpf(base_sea, dome + extra_noise, w))
	return h


func height(x: float, z: float) -> float:
	var n1 := noise.get_noise_2d(x, z)
	var n2 := detail.get_noise_2d(x, z)
	var p := Vector2(x, z)
	var r_norm := p.length() / HALF
	var h := 3.0 + n1 * 7.0 + n2 * 1.0
	var add_rim := true

	match style:
		"mountain_sect":
			# 青云山门：南麓低谷(2m)向北三重阶梯攀升至绝顶云巅(36m)，东侧凹陷山涧湖，西侧耸立剑崖
			var climb := clampf((220.0 - z) / 440.0, 0.0, 1.0)
			var steps := floorf(climb * 3.0) * 10.5 + smoothstep(0.55, 0.98, fmod(climb * 3.0, 1.0)) * 10.5
			var west_ridge := smoothstep(-55.0, -180.0, x) * smoothstep(140.0, -40.0, z) * 14.0
			h = 2.4 + steps + west_ridge + n1 * 4.5 + n2 * 0.9
		"winding_canyon":
			# 落霞大峡谷：S 形蜿蜒深谷，两侧高达 46m 层叠红岩绝壁
			var cx := canyon_center_x(z)
			var dc := absf(x - cx)
			var wall_t := smoothstep(34.0, 112.0, dc)
			# 层状丹霞绝壁台阶
			var strata := floorf(wall_t * 3.0) / 3.0 * 0.35 + wall_t * 0.65
			var gorge_floor := 2.4 + sin(z * 0.02) * 1.2 + n1 * 3.2 + n2 * 0.9
			h = gorge_floor + strata * (44.0 + absf(n1) * 14.0)
			# 峡谷底窄溪
			var stream := 1.0 - smoothstep(4.5, 11.0, absf(x - (cx + 14.0)))
			h -= stream * 3.2 * (1.0 - wall_t)
		"archipelago_lake":
			# 万妖青丘：460m 碧翠灵湖泽国，6 座苔藓神树浮岛矗立水面，外围丘陵环抱
			var shore := smoothstep(0.68, 0.98, r_norm) * 32.0
			var seabed := -5.8 + shore + n1 * 2.5
			h = _island_mound(x, z, seabed, n1 * 2.8 + n2 * 0.8)
			add_rim = false
		"styx_divide":
			# 幽冥渡口：东西两岸地势截然不同（西岸低缓码头，东岸高耸彼岸花断崖），中央 75m 忘川大江劈开全图
			var rx := river_center_x(z)
			var dx := x - rx
			var east_cliff := smoothstep(32.0, 185.0, dx) * 17.5
			var west_plain := 3.5 + smoothstep(-110.0, -240.0, dx) * 14.0
			h = west_plain + east_cliff + n1 * 4.2 + n2 * 0.9
			var rv: Dictionary = def.get("river", {})
			var rw: float = float(rv.get("w", 40.0))
			var rd: float = float(rv.get("depth", 7.0))
			var wt := 1.0 - smoothstep(rw * 0.52, rw, absf(dx))
			h = lerpf(h, -rd, wt)
		"lava_caldera":
			# 九幽魔域：沸腾熔岩海火山口，6 座锯齿黑曜石浮岩矗立熔岩之上，外圈火山绝壁高达 62m
			var caldera_wall := pow(smoothstep(0.76, 1.02, r_norm), 1.5) * 64.0
			var magma_bed := -6.2 + caldera_wall + absf(n1) * 3.5
			h = _island_mound(x, z, magma_bed, absf(n1) * 3.6 + n2 * 1.4)
			add_rim = false
		"celestial_citadel":
			# 上清仙宫：辽阔金碧瑶池天海之上，规整洁白的多层汉白玉仙岛与阶梯广场
			var outer_cloud_rim := pow(smoothstep(0.84, 1.05, r_norm), 1.6) * 38.0
			var pool_bed := -5.5 + outer_cloud_rim
			h = _island_mound(x, z, pool_bed, n1 * 0.7 + n2 * 0.25)
			add_rim = false
		"shattered_void":
			# 太初神墟：无底星海虚空(-22m)，5 块高低错落的破碎神界浮陆悬空对峙
			var void_floor := -22.0 + n1 * 2.5
			h = _island_mound(x, z, void_floor, n1 * 2.0 + n2 * 0.85)
			add_rim = false

	if add_rim:
		var rim := pow(smoothstep(0.76, 1.02, r_norm), 1.65) * 58.0
		rim *= 0.78 + 0.44 * (noise.get_noise_2d(x * 1.8 + 100.0, z * 1.8) * 0.5 + 0.5)
		h += rim

	var lake: Dictionary = def.get("lake", {})
	if not lake.is_empty():
		var d := p.distance_to(lake["pos"])
		var w := 1.0 - smoothstep(float(lake["r"]) * 0.4, float(lake["r"]), d)
		h = lerpf(h, -float(lake["depth"]), w)

	for f in def.get("flats", []):
		var d := p.distance_to(f["pos"])
		var fr: float = float(f["r"])
		var blend: float = float(f.get("blend", 12.0))
		var w := 1.0 - smoothstep(fr, fr + blend, d)
		h = lerpf(h, float(f["h"]), w)
	return h


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _path_dist(p: Vector2) -> float:
	var best := INF
	for seg in def.get("paths", []):
		best = minf(best, _seg_dist(p, seg[0], seg[1]))
	return best


func _near_bridge(p: Vector2, pad := 6.0) -> bool:
	for br in def.get("bridges", []):
		if _seg_dist(p, br["a"], br["b"]) < float(br.get("w", 8.0)) * 0.5 + pad:
			return true
	return false


func zone_at(x: float, z: float) -> String:
	var p := Vector2(x, z)
	if height(x, z) < WATER_LEVEL + 0.6:
		return "lake"
	var rv: Dictionary = def.get("river", {})
	if not rv.is_empty() and absf(x - river_center_x(z)) < float(rv.get("w", 40.0)) * 1.05:
		return "lake"
	var lake: Dictionary = def.get("lake", {})
	if not lake.is_empty() and p.distance_to(lake["pos"]) < float(lake["r"]) * 1.1:
		return "lake"
	if _near_bridge(p, 5.0):
		return "path"
	for f in def.get("flats", []):
		if p.distance_to(f["pos"]) < float(f["r"]) + 2.5:
			return "flat"
	if _path_dist(p) < 4.2:
		return "path"
	return "wild"


func normal_at(x: float, z: float) -> Vector3:
	var e := 1.5
	var hx := height(x + e, z) - height(x - e, z)
	var hz := height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


## 适合摆放植被/岩石的位置（避开水面/熔岩/虚空、道路、广场、桥梁与峭壁）
func is_scatter_ok(x: float, z: float, max_r := 0.85) -> bool:
	if Vector2(x, z).length() > HALF * max_r:
		return false
	if height(x, z) < WATER_LEVEL + 1.1:
		return false
	if zone_at(x, z) != "wild":
		return false
	return normal_at(x, z).y > 0.78


func color_at(x: float, z: float, h: float, n: Vector3) -> Color:
	var p := Vector2(x, z)
	var grass: Array = def["grass"]
	var t := tint.get_noise_2d(x, z) * 0.5 + 0.5
	var c: Color = (grass[0] as Color).lerp(grass[1], t)
	if h < WATER_LEVEL + 1.6:
		c = def["sand"]
	for f in def.get("flats", []):
		if f.get("paved", false) and p.distance_to(f["pos"]) < float(f["r"]):
			var tile := (int(floorf(x / 3.2)) + int(floorf(z / 3.2))) % 2
			c = (def["path"] as Color).darkened(0.055 * tile)
	if _path_dist(p) < 3.6 and h > WATER_LEVEL + 0.4:
		c = (def["path"] as Color).darkened(0.05)
	if n.y < 0.72 or (style == "winding_canyon" and h > 16.0) or (style == "mountain_sect" and h > 42.0):
		var rk: Color = def["rock"]
		c = rk.lerp(rk.lightened(0.16), t)
		if style == "winding_canyon":
			# 丹霞地貌水平红岩条纹
			var band := sin(h * 0.85) * 0.5 + 0.5
			c = rk.lerp(Color(0.76, 0.44, 0.32), band * 0.45)
		elif style == "lava_caldera" and h < 3.5:
			c = Color(0.78, 0.24, 0.08)
		elif style == "shattered_void" and h < -2.0:
			c = Color(0.14, 0.1, 0.28)
		elif style == "celestial_citadel" and h > 1.2:
			c = Color(0.86, 0.85, 0.82)
	return c


func build() -> Dictionary:
	var n := int(SIZE / STEP) + 1
	var off := -SIZE * 0.5
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = height(off + i * STEP, off + j * STEP)
	for j in n:
		for i in n:
			var x := off + i * STEP
			var z := off + j * STEP
			var h := hs[j * n + i]
			var hl := hs[j * n + maxi(i - 1, 0)]
			var hr := hs[j * n + mini(i + 1, n - 1)]
			var hd := hs[maxi(j - 1, 0) * n + i]
			var hu := hs[mini(j + 1, n - 1) * n + i]
			var nm := Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			verts.append(Vector3(x, h, z))
			normals.append(nm)
			colors.append(color_at(x, z, h, nm))
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"mesh": mesh}
