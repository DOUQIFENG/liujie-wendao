class_name TerrainGen
extends RefCounted
## 箱庭地形生成：盆地形（四周山壁自然围合区域边界）+ 平台 + 湖泊 + 小径，顶点色着色配合卡通 shader。

const SIZE := 420.0
const STEP := 3.0
const HALF := 180.0
const WATER_LEVEL := 0.2

var def: Dictionary
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var tint := FastNoiseLite.new()


func _init(d: Dictionary) -> void:
	def = d
	noise.seed = d.get("seed", 1)
	noise.frequency = 0.0085
	noise.fractal_octaves = 3
	detail.seed = d.get("seed", 1) + 11
	detail.frequency = 0.045
	tint.seed = d.get("seed", 1) + 29
	tint.frequency = 0.022


func height(x: float, z: float) -> float:
	var h := 3.0 + noise.get_noise_2d(x, z) * 6.5 + detail.get_noise_2d(x, z) * 0.85
	var r := Vector2(x, z).length() / HALF
	var rim := pow(smoothstep(0.68, 1.0, r), 1.65) * 54.0
	rim *= 0.75 + 0.5 * (noise.get_noise_2d(x * 2.0 + 100.0, z * 2.0) * 0.5 + 0.5)
	h += rim
	var lake: Dictionary = def.get("lake", {})
	if not lake.is_empty():
		var d := Vector2(x, z).distance_to(lake["pos"])
		var w := 1.0 - smoothstep(lake["r"] * 0.35, lake["r"], d)
		h = lerpf(h, -lake["depth"], w)
	for f in def.get("flats", []):
		var d := Vector2(x, z).distance_to(f["pos"])
		var w := 1.0 - smoothstep(f["r"], f["r"] + 10.0, d)
		h = lerpf(h, f["h"], w)
	return h


func _path_dist(p: Vector2) -> float:
	var best := INF
	for seg in def.get("paths", []):
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func zone_at(x: float, z: float) -> String:
	var p := Vector2(x, z)
	var lake: Dictionary = def.get("lake", {})
	if not lake.is_empty() and p.distance_to(lake["pos"]) < lake["r"] * 1.15:
		return "lake"
	for f in def.get("flats", []):
		if p.distance_to(f["pos"]) < f["r"] + 2.0:
			return "flat"
	if _path_dist(p) < 3.0:
		return "path"
	return "wild"


func normal_at(x: float, z: float) -> Vector3:
	var e := 1.0
	var hx := height(x + e, z) - height(x - e, z)
	var hz := height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


## 适合摆放植被/岩石的位置
func is_scatter_ok(x: float, z: float, max_r := 0.82) -> bool:
	if Vector2(x, z).length() > HALF * max_r:
		return false
	if zone_at(x, z) != "wild":
		return false
	return normal_at(x, z).y > 0.82


func color_at(x: float, z: float, h: float, n: Vector3) -> Color:
	var p := Vector2(x, z)
	var grass: Array = def["grass"]
	var t := tint.get_noise_2d(x, z) * 0.5 + 0.5
	var c: Color = (grass[0] as Color).lerp(grass[1], t)
	var lake: Dictionary = def.get("lake", {})
	if not lake.is_empty():
		var d := p.distance_to(lake["pos"])
		if d < lake["r"] * 1.12 and h < 1.6:
			c = def["sand"]
	for f in def.get("flats", []):
		if f.get("paved", false) and p.distance_to(f["pos"]) < f["r"]:
			var tile := (int(floor(x / 2.0)) + int(floor(z / 2.0))) % 2
			c = (def["path"] as Color).darkened(0.04 * tile)
	if _path_dist(p) < 2.2:
		c = (def["path"] as Color).darkened(0.05)
	if n.y < 0.74 or h > 24.0:
		var rk: Color = def["rock"]
		c = rk.lerp(rk.lightened(0.15), t)
		if h > 34.0 and n.y > 0.6:
			c = (grass[1] as Color).darkened(0.1)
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
