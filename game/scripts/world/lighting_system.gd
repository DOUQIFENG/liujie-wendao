class_name LightingSystem
extends Node3D
## 动态昼夜光影与天体系统：
## - 实时太阳/月亮轨道旋转，驱动 DirectionalLight3D 阴影角度与色温平滑过渡（晨曦→烈日→落霞→幽夜）
## - 夜晚与暗域自动点亮灯笼/灵菇/祭坛动态点光源（OmniLight3D），并在天穹呈现明月与繁星
## - 联动天气系统（雷雨闪电瞬时照亮全图、雨天柔和压暗、浓雾加剧）与修炼时辰加成

var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var weather: WeatherSystem
var def: Dictionary

var time_of_day := 10.5      # 0..24 小时制
var cycle_enabled := true
var day_length_sec := 240.0  # 现实 4 分钟 = 游戏一昼夜
var night_lights: Array = [] # [{"light": OmniLight3D, "base": float, "always": bool}]

var _celestial_orb: MeshInstance3D
var _stars_mmi: MultiMeshInstance3D
var _follow: Node3D
var _base_sun_color := Color.WHITE
var _base_sun_energy := 1.0
var _base_sky_top := Color(0.4, 0.62, 0.92)
var _base_sky_hor := Color(0.86, 0.92, 0.95)
var _base_fog_col := Color(0.82, 0.88, 0.93)
var _base_fog_den := 0.0024
var _preset_idx := 1  # 0 晨曦 1 烈日 2 落霞 3 幽夜
var _manual_time := false


func setup(region_def: Dictionary, world_env: Environment, sky: ProceduralSkyMaterial, sun_light: DirectionalLight3D, w: WeatherSystem, follow: Node3D) -> void:
	def = region_def
	env = world_env
	sky_mat = sky
	sun = sun_light
	weather = w
	_follow = follow
	_base_sun_color = def["sun_color"]
	_base_sun_energy = float(def["sun_energy"])
	_base_sky_top = def["sky_top"]
	_base_sky_hor = def["sky_horizon"]
	_base_fog_col = def["fog_color"]
	_base_fog_den = float(def["fog_density"])
	cycle_enabled = bool(def.get("day_cycle", true))
	_manual_time = false
	time_of_day = float(def.get("start_hour", 10.5))
	if _celestial_orb == null:
		_build_sky_celestials()
	apply_now()


func register_point_light(pos: Vector3, color: Color, energy := 1.4, range_m := 9.0, always_on := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy if always_on else 0.0
	l.omni_range = range_m
	l.omni_attenuation = 1.6
	l.position = pos
	add_child(l)
	night_lights.append({"light": l, "base": energy, "always": always_on})
	return l


func set_time_preset(preset: String) -> void:
	cycle_enabled = false
	_manual_time = true
	match preset:
		"dawn":
			time_of_day = 6.2
			_preset_idx = 0
		"noon":
			time_of_day = 12.0
			_preset_idx = 1
		"dusk":
			time_of_day = 17.8
			_preset_idx = 2
		"night":
			time_of_day = 22.5
			_preset_idx = 3
		_:
			time_of_day = clampf(float(preset), 0.0, 23.99)
	apply_now()


func cycle_next_time() -> void:
	var presets := ["dawn", "noon", "dusk", "night"]
	_preset_idx = (_preset_idx + 1) % presets.size()
	set_time_preset(presets[_preset_idx])
	GameState.say("时辰切换：%s" % period_name(), Color(1.0, 0.92, 0.65))


func period_name() -> String:
	if not bool(def.get("day_cycle", true)) and not _manual_time:
		return str(def.get("time_label", "永恒异象"))
	if time_of_day >= 5.0 and time_of_day < 8.5:
		return "晨曦"
	if time_of_day >= 8.5 and time_of_day < 16.0:
		return "烈日"
	if time_of_day >= 16.0 and time_of_day < 19.5:
		return "落霞"
	return "幽夜"


func is_night() -> bool:
	return time_of_day < 5.5 or time_of_day >= 19.2


## 时辰修炼加成（策划案 4.1 灵气潮汐）：晨曦正道 +15%，幽夜魔修 +15%
func cultivation_bonus() -> float:
	var p := period_name()
	if not GameState.demonic and p == "晨曦":
		return 1.15
	if GameState.demonic and p == "幽夜":
		return 1.15
	return 1.0


func _build_sky_celestials() -> void:
	# 太阳 / 明月光轮
	_celestial_orb = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 18.0
	sm.height = 36.0
	sm.radial_segments = 20
	sm.rings = 10
	_celestial_orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.96, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.94, 0.78)
	mat.emission_energy_multiplier = 2.0
	mat.disable_fog = true
	_celestial_orb.material_override = mat
	_celestial_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_celestial_orb)

	# 星空穹顶（夜晚与神界渐显）
	var star_count := 160
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.8, 1.8, 1.8)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(0.95, 0.95, 1.0, 1.0)
	smat.emission_enabled = true
	smat.emission = Color(0.9, 0.92, 1.0)
	smat.emission_energy_multiplier = 1.6
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.disable_fog = true
	mesh.material = smat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = star_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in star_count:
		var az := rng.randf() * TAU
		var el := rng.randf_range(0.18, 1.38)
		var r := 420.0
		var pos := Vector3(cos(az) * cos(el) * r, sin(el) * r, sin(az) * cos(el) * r)
		var sc := rng.randf_range(0.55, 1.45)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), pos))
	_stars_mmi = MultiMeshInstance3D.new()
	_stars_mmi.multimesh = mm
	_stars_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stars_mmi.extra_cull_margin = 500.0
	add_child(_stars_mmi)


func _process(delta: float) -> void:
	if cycle_enabled:
		time_of_day = fmod(time_of_day + (24.0 / day_length_sec) * delta, 24.0)
	apply_now()


func apply_now() -> void:
	if sun == null or env == null or sky_mat == null:
		return
	var flash := weather.lightning_flash if weather else 0.0
	var w_dim := weather.light_dim_mult if weather else 1.0
	var w_fog := weather.fog_density_mult if weather else 1.0

	var use_cycle := bool(def.get("day_cycle", true)) or _manual_time
	var night_factor := 0.0
	var sun_col := _base_sun_color
	var sun_e := _base_sun_energy
	var sky_t := _base_sky_top
	var sky_h := _base_sky_hor
	var fog_c := _base_fog_col

	if use_cycle:
		# 0..24 小时映射为太阳仰角与四段色温（晨曦/烈日/落霞/幽夜）
		var h := time_of_day
		var day_angle := (h - 6.0) / 12.0 * PI  # 6:00=0, 12:00=PI/2, 18:00=PI
		var elev := sin(day_angle)              # +1 正午, -1 午夜
		var pitch_deg := -clampf(absf(elev) * 58.0 + 14.0, 14.0, 72.0)
		var yaw_deg := -90.0 + (h / 24.0) * 360.0
		sun.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)

		night_factor = clampf(smoothstep(0.18, -0.22, elev), 0.0, 1.0)
		var twilight := clampf(1.0 - absf(elev) * 3.4, 0.0, 1.0)

		var dusk_sun := Color(1.0, 0.66, 0.42)
		var night_sun := Color(0.55, 0.72, 0.98)
		sun_col = _base_sun_color.lerp(dusk_sun, twilight * 0.85).lerp(night_sun, night_factor)
		sun_e = lerpf(_base_sun_energy, 0.56, night_factor)

		var dusk_top := Color(0.32, 0.34, 0.62)
		var dusk_hor := Color(1.0, 0.64, 0.44)
		var night_top := Color(0.05, 0.07, 0.16)
		var night_hor := Color(0.16, 0.22, 0.38)
		sky_t = _base_sky_top.lerp(dusk_top, twilight * 0.8).lerp(night_top, night_factor)
		sky_h = _base_sky_hor.lerp(dusk_hor, twilight * 0.85).lerp(night_hor, night_factor)
		fog_c = _base_fog_col.lerp(Color(0.95, 0.68, 0.56), twilight * 0.75).lerp(Color(0.14, 0.18, 0.3), night_factor)
	else:
		# 永恒异界天象（冥界/魔界/神界）保持独特角度并加入轻微光影呼吸
		var breath := sin(Time.get_ticks_msec() * 0.0006) * 0.06
		sun.rotation_degrees = def["sun_rot"] + Vector3(breath * 15.0, breath * 25.0, 0.0)
		sun_e = _base_sun_energy * (1.0 + breath)
		night_factor = float(def.get("night_glow", 0.65))

	# 叠加天气压暗 + 雷电瞬间照亮
	sun.light_color = sun_col.lerp(Color(0.92, 0.96, 1.0), flash * 0.8)
	sun.light_energy = sun_e * w_dim + flash * 1.45
	sky_mat.sky_top_color = sky_t.lerp(Color(0.65, 0.75, 0.9), flash * 0.6)
	sky_mat.sky_horizon_color = sky_h.lerp(Color(0.88, 0.92, 1.0), flash * 0.65)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = fog_c.darkened(0.28)
	env.fog_light_color = fog_c.lerp(Color(0.85, 0.9, 1.0), flash * 0.5)
	env.fog_density = _base_fog_den * w_fog

	# 天体光轮（随太阳/月亮方向定位）与星空渐显
	var anchor := _follow.global_position if _follow and is_instance_valid(_follow) else Vector3.ZERO
	if _celestial_orb:
		var light_dir := sun.global_transform.basis.z  # DirectionalLight 指向方向反向即光源方位
		_celestial_orb.global_position = anchor + light_dir * 420.0
		var om := _celestial_orb.material_override as StandardMaterial3D
		if om:
			var orb_col := Color(0.86, 0.92, 1.0) if night_factor > 0.5 else Color(1.0, 0.93, 0.72)
			om.albedo_color = orb_col
			om.emission = orb_col
	if _stars_mmi:
		_stars_mmi.global_position = anchor
		var star_vis := clampf(night_factor * 1.2 + (0.9 if def.get("realm", "") == "神界" else 0.0) - (0.5 if weather and weather.current_weather in ["rain", "storm"] else 0.0), 0.0, 1.0)
		_stars_mmi.visible = star_vis > 0.08
		if _stars_mmi.visible:
			var smat := _stars_mmi.multimesh.mesh.material as StandardMaterial3D
			if smat:
				smat.albedo_color.a = star_vis

	# 动态点光源：入夜或暗域亮起灯笼/祭坛/熔岩/灵菇暖光
	var t_flicker := Time.get_ticks_msec() * 0.004
	for idx in night_lights.size():
		var item: Dictionary = night_lights[idx]
		var l := item["light"] as OmniLight3D
		if l == null or not is_instance_valid(l):
			continue
		var factor := 1.0 if bool(item["always"]) else smoothstep(0.2, 0.7, night_factor)
		var flick := 1.0 + sin(t_flicker + float(idx) * 1.7) * 0.08
		l.light_energy = float(item["base"]) * factor * flick
		l.visible = l.light_energy > 0.05
