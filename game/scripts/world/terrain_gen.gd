class_name TerrainGen
extends RefCounted
## 六界超大箱庭 7 大完全独立宏观地貌生成器（1200m × 1200m，拒绝任何「桥+河」套皮！）：
## 1. mountain_sect      青云山门：南麓山村广场 → 三重登仙青石山岳（+38m）+ 东侧幽潭 + 西侧剑崖 + 远山秘谷
## 2. slot_canyon        落霞大峡谷：纯干涸丹霞一线天红岩峡谷（左右 56m 垂直赤壁夹道，贯通南北 1200m，零水零桥）
## 3. primordial_forest  万妖青丘：幽深连绵苔藓丘陵原始巨木森林与荧光菌谷（100% 陆地林海，零湖零桥）
## 4. styx_divide        幽冥渡口：全游戏唯一「大江+奈何桥」地貌（75m 忘川大江纵贯 1200m 东西两岸）
## 5. volcanic_fortress  九幽魔域：焦黑龟裂火山玄岩荒原 → 攀升黑曜魔城堡垒与群峰火山口（零熔岩海，零桥）
## 6. cloud_palace       上清仙宫：九重云海之上的多层汉白玉仙山云台与环绕浮空仙岛（脚下纯白金云海，零水零桥）
## 7. cosmic_sanctuary   太初神墟：深空星海中的宏伟碎裂星辰神殿高原（无水面、无桥，反重力浮石环绕）

const SIZE := 1280.0
const STEP := 8.0
const HALF := 580.0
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
	noise.frequency = 0.0038
	noise.fractal_octaves = 3
	detail.seed = int(d.get("seed", 1)) + 11
	detail.frequency = 0.022
	tint.seed = int(d.get("seed", 1)) + 29
	tint.frequency = 0.012


func canyon_center_x(z: float) -> float:
	return sin(z * 0.0095) * 58.0


func river_center_x(z: float) -> float:
	var rv: Dictionary = def.get("river", {})
	var base_x: float = float(rv.get("x", 0.0))
	var amp: float = float(rv.get("amp", 36.0))
	return base_x + sin(z * 0.0075) * amp


func _island_mound(x: float, z: float, base_floor: float, extra_noise: float) -> float:
	var h := base_floor
	var p := Vector2(x, z)
	for isl in def.get("islands", []):
		var d := p.distance_to(isl["pos"])
		var r: float = float(isl["r"])
		var edge: float = float(isl.get("edge", 20.0))
		var ih: float = float(isl["h"])
		var w := 1.0 - smoothstep(r, r + edge, d)
		if w > 0.001:
			var dome := (1.0 - clampf(d / maxf(r, 1.0), 0.0, 1.0) * 0.18) * ih
			h = maxf(h, lerpf(base_floor, dome + extra_noise, w))
	return h


func height(x: float, z: float) -> float:
	var n1 := noise.get_noise_2d(x, z)
	var n2 := detail.get_noise_2d(x, z)
	var p := Vector2(x, z)
	var r_norm := p.length() / HALF
	var h := 4.0 + n1 * 9.0 + n2 * 1.1
	var add_rim := true

	match style:
		"mountain_sect":
			# 青云山门：南麓山村(3m) → 三重阶梯登仙山岳(38m) → 北麓更高远峰，西侧耸立剑崖
			var climb := clampf((210.0 - z) / 420.0, 0.0, 1.0)
			var steps := floorf(climb * 3.0) * 11.0 + smoothstep(0.58, 0.96, fmod(climb * 3.0, 1.0)) * 11.0
			var outer_north := smoothstep(-240.0, -480.0, z) * 26.0
			var west_ridge := smoothstep(-60.0, -240.0, x) * smoothstep(180.0, -80.0, z) * 18.0
			h = 3.0 + steps + outer_north + west_ridge + n1 * 6.5 + n2 * 1.0
		"slot_canyon":
			# 落霞大峡谷：纯干涸丹霞一线天！左右 ±32m 立刻拔地而起 56m 垂直层状红岩绝壁，零水零桥
			var cx := canyon_center_x(z)
			var dc := absf(x - cx)
			var amphitheater := 1.0 - smoothstep(35.0, 95.0, Vector2(x, z + 130.0).length())
			var outer_basin := 1.0 - smoothstep(45.0, 120.0, Vector2(x - 10.0, z + 340.0).length())
			var eff_dc := maxf(0.0, dc - maxf(amphitheater * 38.0, outer_basin * 48.0))
			var wall_t := smoothstep(26.0, 72.0, eff_dc)
			var strata := floorf(wall_t * 4.0) / 4.0 * 0.36 + wall_t * 0.64
			var gorge_floor := 4.2 + clampf((220.0 - z) / 560.0, 0.0, 1.0) * 12.0 + n1 * 2.8 + n2 * 0.95
			h = gorge_floor + strata * (56.0 + absf(n1) * 22.0)
		"primordial_forest":
			# 万妖青丘：100% 陆地幽深原始森林！广袤苔藓丘陵 + 菌林浅谷 + 中央古树灵丘（零湖零桥）
			var hills := 9.0 + sin(x * 0.011) * cos(z * 0.010) * 11.5 + n1 * 15.0 + n2 * 1.8
			var center_knoll := (1.0 - smoothstep(28.0, 125.0, Vector2(x, z + 20.0).length())) * 18.0
			var north_ridge := smoothstep(-100.0, -380.0, z) * 24.0
			h = maxf(3.2, hills + center_knoll + north_ridge)
		"styx_divide":
			# 幽冥渡口（唯一大江+奈何桥地貌）：西岸低缓码头，东岸高耸彼岸花断崖，中央 75m 忘川大江纵贯 1200m
			var rx := river_center_x(z)
			var dx := x - rx
			var east_cliff := smoothstep(32.0, 220.0, dx) * 22.0
			var west_plain := 3.8 + smoothstep(-130.0, -360.0, dx) * 18.0
			h = west_plain + east_cliff + n1 * 5.2 + n2 * 0.95
			var rv: Dictionary = def.get("river", {})
			var rw: float = float(rv.get("w", 40.0))
			var rd: float = float(rv.get("depth", 7.0))
			var wt := 1.0 - smoothstep(rw * 0.52, rw, absf(dx))
			h = lerpf(h, -rd, wt)
		"volcanic_fortress":
			# 九幽魔域：100% 实心焦黑火山玄岩地貌！三级黑曜要塞高台一路攀升至火山魔殿与外围火山群（零熔岩海、零桥）
			var climb_m := clampf((220.0 - z) / 440.0, 0.0, 1.0)
			var tier_h := floorf(climb_m * 3.0) * 11.5 + smoothstep(0.62, 0.96, fmod(climb_m * 3.0, 1.0)) * 11.5
			var outer_volc := smoothstep(-250.0, -480.0, z) * 24.0
			var crags := absf(n1) * 18.0 + absf(n2) * 2.4
			# 左右两侧锯齿火山脊夹峙中路魔城大道
			var flank_ridge := smoothstep(56.0, 220.0, absf(x)) * 28.0
			h = 5.5 + tier_h + outer_volc + crags + flank_ridge
			# 火山口洼坑（局部凹陷火山坑，绝非整张海平面）
			for cr in def.get("craters", []):
				var cd := p.distance_to(cr["pos"])
				var cr_r: float = float(cr["r"])
				var rim_w := exp(-pow((cd - cr_r) / 11.0, 2.0)) * 7.5
				var pit_w := 1.0 - smoothstep(cr_r * 0.35, cr_r * 0.95, cd)
				h += rim_w - pit_w * 9.5
		"cloud_palace":
			# 上清仙宫：窄峻白玉仙山云脊耸立于 2400m 白金云海之上，四周环绕多座可御剑飞临的浮空仙岛！
			var cloud_floor := -22.0
			var spine_dx := absf(x)
			var spine_w := 1.0 - smoothstep(32.0, 58.0, spine_dx)
			var spine_z := 1.0 - smoothstep(280.0, 360.0, absf(z))
			var asc := clampf((220.0 - z) / 440.0, 0.0, 1.0)
			var terrace_h := 10.0 + floorf(asc * 4.0) * 9.0 + smoothstep(0.66, 0.96, fmod(asc * 4.0, 1.0)) * 9.0
			var main_mountain := lerpf(cloud_floor, terrace_h + n1 * 1.4, spine_w * spine_z)
			h = maxf(main_mountain, _island_mound(x, z, cloud_floor, n1 * 1.4 + n2 * 0.4))
			add_rim = false
		"cosmic_sanctuary":
			# 太初神墟：深空星海(-48m无底虚空)中的宏伟破碎神界大陆高原（零水零桥，四周悬崖直落星渊，空中悬浮巨石环绕）
			var void_abyss := -48.0
			var cont_r := Vector2(x * 0.92, z * 0.88).length()
			var jagged_edge := 340.0 + n1 * 56.0 + sin(atan2(z, x) * 5.0) * 34.0
			var on_cont := 1.0 - smoothstep(jagged_edge - 34.0, jagged_edge + 14.0, cont_r)
			var spiral_climb := clampf((220.0 - z) / 480.0, 0.0, 1.0) * 28.0
			var plateau := 10.0 + spiral_climb + n1 * 7.0 + n2 * 1.5
			h = lerpf(void_abyss, plateau, on_cont)
			add_rim = false

	if add_rim:
		var rim := pow(smoothstep(0.78, 1.02, r_norm), 1.65) * 76.0
		rim *= 0.78 + 0.44 * (noise.get_noise_2d(x * 1.5 + 100.0, z * 1.5) * 0.5 + 0.5)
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


func _near_stair(p: Vector2, pad := 5.0) -> bool:
	for st in def.get("stairs", []):
		if _seg_dist(p, st["a"], st["b"]) < float(st.get("w", 10.0)) * 0.5 + pad:
			return true
	return false


func zone_at(x: float, z: float) -> String:
	var p := Vector2(x, z)
	var wl := float(def.get("water_level", WATER_LEVEL))
	var has_water := bool(def.get("sea_plane", false)) or not (def.get("river", {}) as Dictionary).is_empty() or not (def.get("lake", {}) as Dictionary).is_empty()
	if has_water and height(x, z) < wl + 0.6:
		return "lake"
	if style in ["cloud_palace", "cosmic_sanctuary"] and height(x, z) < 0.0:
		return "lake"
	var rv: Dictionary = def.get("river", {})
	if not rv.is_empty() and absf(x - river_center_x(z)) < float(rv.get("w", 40.0)) * 1.05:
		return "lake"
	var lake: Dictionary = def.get("lake", {})
	if not lake.is_empty() and p.distance_to(lake["pos"]) < float(lake["r"]) * 1.1:
		return "lake"
	if _near_bridge(p, 5.0) or _near_stair(p, 5.0):
		return "path"
	for f in def.get("flats", []):
		if p.distance_to(f["pos"]) < float(f["r"]) + 2.5:
			return "flat"
	if _path_dist(p) < 4.5:
		return "path"
	return "wild"


func normal_at(x: float, z: float) -> Vector3:
	var e := 1.5
	var hx := height(x + e, z) - height(x - e, z)
	var hz := height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


## 适合摆放植被/岩石的位置
func is_scatter_ok(x: float, z: float, max_r := 0.85) -> bool:
	if Vector2(x, z).length() > HALF * max_r:
		return false
	if zone_at(x, z) != "wild":
		return false
	var min_ny := 0.72 if style == "primordial_forest" else 0.78
	return normal_at(x, z).y > min_ny


func color_at(x: float, z: float, h: float, n: Vector3) -> Color:
	var p := Vector2(x, z)
	var grass: Array = def["grass"]
	var t := tint.get_noise_2d(x, z) * 0.5 + 0.5
	var c: Color = (grass[0] as Color).lerp(grass[1], t)
	var has_water := bool(def.get("sea_plane", false)) or not (def.get("river", {}) as Dictionary).is_empty() or not (def.get("lake", {}) as Dictionary).is_empty()
	if has_water and h < WATER_LEVEL + 1.6:
		c = def["sand"]
	for f in def.get("flats", []):
		if f.get("paved", false) and p.distance_to(f["pos"]) < float(f["r"]):
			var tile := (int(floorf(x / 3.4)) + int(floorf(z / 3.4))) % 2
			c = (def["path"] as Color).darkened(0.055 * tile)
	if _path_dist(p) < 4.0 and (not has_water or h > WATER_LEVEL + 0.4):
		c = (def["path"] as Color).darkened(0.05)

	# 界域专属地表质感着色
	if style == "volcanic_fortress":
		# 火山焦黑岩地 + 龟裂炽红熔岩纹路
		var crack := absf(detail.get_noise_2d(x * 1.4, z * 1.4))
		if crack < 0.055 and n.y > 0.75:
			c = Color(0.95, 0.34, 0.08)
		for cr in def.get("craters", []):
			var cd := p.distance_to(cr["pos"])
			if cd < float(cr["r"]) * 0.65:
				c = Color(0.98, 0.42, 0.10)
	elif style == "cosmic_sanctuary":
		# 星界神殿紫金脉络
		var vein := absf(detail.get_noise_2d(x * 1.2, z * 1.2))
		if vein < 0.045 and h > 4.0:
			c = Color(0.58, 0.42, 0.92)
		elif h < 0.0:
			c = Color(0.06, 0.04, 0.14)

	if n.y < 0.72 or (style == "slot_canyon" and h > 14.0) or (style == "mountain_sect" and h > 42.0):
		var rk: Color = def["rock"]
		c = rk.lerp(rk.lightened(0.16), t)
		if style == "slot_canyon":
			# 丹霞层状红岩绝壁纹理
			var band := sin(h * 0.75) * 0.5 + 0.5
			c = rk.lerp(Color(0.84, 0.44, 0.28), band * 0.52)
		elif style == "volcanic_fortress":
			c = rk.lerp(Color(0.32, 0.10, 0.10), t * 0.45)
		elif style == "cloud_palace":
			c = Color(0.88, 0.87, 0.83).lerp(Color(0.96, 0.94, 0.88), t * 0.5)
		elif style == "cosmic_sanctuary" and h < 4.0:
			c = Color(0.10, 0.07, 0.22)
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
