class_name WeatherSystem
extends Node3D
## 动态天气系统：支持 7 种仙侠风格化天气（晴空/落英/烟雨/雷雨/幽冥魂雾/魔界烬火/太初星尘）。
## 使用轻量级 MultiMesh 粒子跟随玩家（兼容手机/Vulkan/GLES3，极低 DrawCall），
## 雷雨天气附带真实天空闪电闪光与远处雷柱，并与战斗/修炼系统联动。

const WEATHER_NAMES := {
	"clear": "晴空万里",
	"petals": "落英缤纷",
	"rain": "烟雨濛濛",
	"storm": "雷雨交加",
	"spirit_mist": "幽冥魂雾",
	"ash": "九幽烬火",
	"stardust": "太初星尘",
}

const WEATHER_LIST := ["clear", "petals", "rain", "storm", "spirit_mist", "ash", "stardust"]

var current_weather := "clear"
var pool: Array = ["clear", "petals", "rain"]
var auto_cycle := true
var follow_target: Node3D
var lightning_flash := 0.0  # 0..1，供 LightingSystem 实时叠加雷电光照
var fog_density_mult := 1.0
var light_dim_mult := 1.0
var wind_vec := Vector3(1.5, 0.0, 0.8)

var _mmi: MultiMeshInstance3D
var _mm: MultiMesh
var _count := 0
var _pos: PackedVector3Array
var _vel: PackedVector3Array
var _spin: PackedVector3Array
var _scale: PackedFloat32Array
var _cycle_t := 0.0
var _bolt_t := 5.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_mmi = MultiMeshInstance3D.new()
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.extra_cull_margin = 60.0
	add_child(_mmi)


func configure(weather_pool: Array, initial_weather := "") -> void:
	pool = weather_pool if not weather_pool.is_empty() else ["clear"]
	var w := initial_weather if initial_weather != "" and WEATHER_NAMES.has(initial_weather) else str(pool[0])
	set_weather(w, true)


func set_weather(w: String, silent := false) -> void:
	if not WEATHER_NAMES.has(w):
		w = "clear"
	current_weather = w
	_cycle_t = _rng.randf_range(75.0, 125.0)
	_bolt_t = _rng.randf_range(3.5, 8.0)
	match w:
		"clear":
			fog_density_mult = 1.0
			light_dim_mult = 1.0
			wind_vec = Vector3(0.6, 0.0, 0.4)
			_setup_particles(65, Color(1.0, 0.98, 0.86, 0.7), Vector3(0.08, 0.08, 0.08), true)
		"petals":
			fog_density_mult = 1.05
			light_dim_mult = 0.98
			wind_vec = Vector3(2.4, 0.0, 1.4)
			_setup_particles(150, Color(1.0, 0.74, 0.84, 0.92), Vector3(0.18, 0.02, 0.12), false)
		"rain":
			fog_density_mult = 1.55
			light_dim_mult = 0.78
			wind_vec = Vector3(2.8, 0.0, 1.2)
			_setup_particles(260, Color(0.76, 0.88, 1.0, 0.6), Vector3(0.014, 1.25, 0.014), true)
		"storm":
			fog_density_mult = 1.95
			light_dim_mult = 0.62
			wind_vec = Vector3(5.2, 0.0, 2.6)
			_setup_particles(340, Color(0.72, 0.86, 1.0, 0.72), Vector3(0.018, 1.5, 0.018), true)
		"spirit_mist":
			fog_density_mult = 1.35
			light_dim_mult = 0.88
			wind_vec = Vector3(0.8, 0.0, 0.6)
			_setup_particles(140, Color(0.45, 0.95, 1.0, 0.85), Vector3(0.14, 0.14, 0.14), true)
		"ash":
			fog_density_mult = 1.35
			light_dim_mult = 0.9
			wind_vec = Vector3(1.8, 0.0, 1.1)
			_setup_particles(180, Color(1.0, 0.42, 0.18, 0.92), Vector3(0.12, 0.08, 0.12), true)
		"stardust":
			fog_density_mult = 0.95
			light_dim_mult = 1.02
			wind_vec = Vector3(0.9, 0.0, 0.7)
			_setup_particles(160, Color(0.88, 0.8, 1.0, 0.92), Vector3(0.13, 0.13, 0.13), true)
	if not silent:
		GameState.say("天象变化：%s" % WEATHER_NAMES[w], Color(0.75, 0.92, 1.0))


func cycle_next_weather() -> void:
	auto_cycle = false
	var idx := WEATHER_LIST.find(current_weather)
	set_weather(WEATHER_LIST[(idx + 1) % WEATHER_LIST.size()])


func display_name() -> String:
	return WEATHER_NAMES.get(current_weather, "晴空万里")


func _setup_particles(n: int, col: Color, box_sz: Vector3, emissive: bool) -> void:
	var scale_n := int(n * 0.5) if OS.has_feature("web") else n
	_count = maxi(scale_n, 24)
	var mesh := BoxMesh.new()
	mesh.size = box_sz
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emissive:
		mat.emission_enabled = true
		mat.emission = Color(col.r, col.g, col.b)
		mat.emission_energy_multiplier = 1.6 if current_weather in ["ash", "spirit_mist", "stardust"] else 0.9
	mesh.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = mesh
	_mm.instance_count = _count
	_mmi.multimesh = _mm

	_pos.resize(_count)
	_vel.resize(_count)
	_spin.resize(_count)
	_scale.resize(_count)
	var center := follow_target.global_position if follow_target and is_instance_valid(follow_target) else Vector3.ZERO
	for i in _count:
		_respawn(i, center, true)


func _respawn(i: int, center: Vector3, random_y: bool) -> void:
	var spread := 28.0 if current_weather in ["rain", "storm"] else 32.0
	var dx := _rng.randf_range(-spread, spread)
	var dz := _rng.randf_range(-spread, spread)
	if current_weather in ["rain", "storm"] and Vector2(dx, dz).length() < 6.0:
		var ang := _rng.randf() * TAU
		var rad := _rng.randf_range(6.5, spread)
		dx = cos(ang) * rad
		dz = sin(ang) * rad
	var x := center.x + dx
	var z := center.z + dz
	var y := center.y
	if current_weather in ["rain", "storm"]:
		y += _rng.randf_range(0.0, 24.0) if random_y else _rng.randf_range(18.0, 25.0)
		var fall := -24.0 if current_weather == "rain" else -32.0
		_vel[i] = Vector3(wind_vec.x, fall, wind_vec.z)
		_spin[i] = Vector3.ZERO
	elif current_weather == "petals":
		y += _rng.randf_range(0.5, 18.0) if random_y else _rng.randf_range(14.0, 20.0)
		_vel[i] = Vector3(wind_vec.x + _rng.randf_range(-0.8, 0.8), _rng.randf_range(-2.2, -1.1), wind_vec.z + _rng.randf_range(-0.8, 0.8))
		_spin[i] = Vector3(_rng.randf_range(1.0, 3.0), _rng.randf_range(1.0, 3.0), _rng.randf_range(1.0, 3.0))
	elif current_weather in ["ash", "spirit_mist", "stardust"]:
		y += _rng.randf_range(0.2, 16.0) if random_y else _rng.randf_range(-1.0, 2.5)
		var rise := _rng.randf_range(1.0, 2.8) if current_weather == "ash" else _rng.randf_range(0.45, 1.35)
		_vel[i] = Vector3(wind_vec.x * 0.5 + _rng.randf_range(-0.6, 0.6), rise, wind_vec.z * 0.5 + _rng.randf_range(-0.6, 0.6))
		_spin[i] = Vector3(_rng.randf_range(0.5, 2.0), _rng.randf_range(0.5, 2.0), 0.0)
	else:
		# clear: 灵气微尘
		y += _rng.randf_range(0.5, 14.0)
		_vel[i] = Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.15, 0.55), _rng.randf_range(-0.4, 0.4))
		_spin[i] = Vector3(0.5, 0.8, 0.3)
	_pos[i] = Vector3(x, y, z)
	_scale[i] = _rng.randf_range(0.65, 1.45)


func _process(delta: float) -> void:
	if lightning_flash > 0.0:
		lightning_flash = maxf(0.0, lightning_flash - delta * 3.8)

	if auto_cycle and pool.size() > 1:
		_cycle_t -= delta
		if _cycle_t <= 0.0:
			var next_w := str(pool[_rng.randi() % pool.size()])
			if next_w == current_weather:
				next_w = str(pool[(pool.find(current_weather) + 1) % pool.size()])
			set_weather(next_w)

	var center := follow_target.global_position if follow_target and is_instance_valid(follow_target) else Vector3.ZERO
	if current_weather == "storm":
		_bolt_t -= delta
		if _bolt_t <= 0.0:
			_bolt_t = _rng.randf_range(4.5, 10.5)
			lightning_flash = 1.0
			var a := _rng.randf() * TAU
			var dist := _rng.randf_range(28.0, 68.0)
			var bpos := center + Vector3(cos(a) * dist, -2.0, sin(a) * dist)
			Fx.lightning_bolt(bpos, Color(0.82, 0.92, 1.0), 0.55)

	if _mm == null or _count == 0:
		return
	var t_now := Time.get_ticks_msec() * 0.001
	var is_rain := current_weather in ["rain", "storm"]
	var is_rising := current_weather in ["ash", "spirit_mist", "stardust", "clear"]
	var rain_basis := Basis.IDENTITY
	if is_rain:
		var tilt := Vector3(wind_vec.x, -26.0, wind_vec.z).normalized()
		rain_basis = Basis(Quaternion(Vector3.DOWN, tilt))
	var spread := 30.0 if is_rain else 36.0
	for i in _count:
		var p := _pos[i]
		var v := _vel[i]
		if current_weather == "petals":
			p += (v + Vector3(sin(t_now * 2.2 + i) * 1.1, cos(t_now * 1.7 + i) * 0.35, cos(t_now * 2.0 + i) * 0.9)) * delta
		elif is_rising:
			p += (v + Vector3(sin(t_now * 1.3 + i) * 0.45, 0.0, cos(t_now * 1.1 + i) * 0.45)) * delta
		else:
			p += v * delta

		var out_xz := absf(p.x - center.x) > spread or absf(p.z - center.z) > spread
		var out_y := (p.y < center.y - 2.0) if not is_rising else (p.y > center.y + 18.0)
		if out_xz or out_y:
			_respawn(i, center, out_xz)
			p = _pos[i]
		else:
			_pos[i] = p

		var s := _scale[i]
		var b: Basis
		if is_rain:
			b = rain_basis.scaled(Vector3(s, s, s))
		else:
			var sp := _spin[i]
			b = Basis.from_euler(Vector3(t_now * sp.x + i, t_now * sp.y + i * 0.5, t_now * sp.z)).scaled(Vector3.ONE * s)
		_mm.set_instance_transform(i, Transform3D(b, p))
