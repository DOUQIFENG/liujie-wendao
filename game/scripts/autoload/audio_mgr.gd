extends Node
## 全局古风音频管理器（Autoload 单例 `AudioMgr`）。
## - 双通道 BGM 平滑等功率淡入淡出，代码级开启 AudioStreamWAV 无缝循环（无需手改 .import）
## - 8 通道 SFX 对象池，支持连招/招架/天雷并发叠加不互掐
## - 优雅兼容 headless / Dummy 音频驱动及缺省音频文件，不依赖其它 Autoload 加载顺序

const AUDIO_DIR := "res://assets/audio"
const SFX_POOL_SIZE := 8
const SILENT_DB := -80.0
const MIN_LINEAR := 0.0001

const BGM_KEYS: PackedStringArray = [
	"bgm_peace",
	"bgm_wild",
	"bgm_battle",
]

const SFX_KEYS: PackedStringArray = [
	"sword_1",
	"sword_2",
	"sword_3",
	"hit_light",
	"hit_heavy",
	"parry_clang",
	"dodge_wind",
	"skill_sword",
	"skill_thunder",
	"skill_demon",
	"fly_start",
	"tribulation_thunder",
	"breakthrough",
	"alchemy",
	"soul_devour",
	"ui_click",
]

const PEACE_REGIONS: PackedStringArray = [
	"",
	"title",
	"qingyun",
	"xianjie",
	"cloud_sea",
	"cloud",
	"cave",
	"dongfu",
	"village",
]

const WILD_REGIONS: PackedStringArray = [
	"luoxia",
	"yaojie",
	"mingjie",
	"mojie",
	"shenjie",
]

var master_vol: float = 0.85
var bgm_vol: float = 0.70
var sfx_vol: float = 0.85
var current_bgm: String = ""

var _audio_dummy: bool = false
var _bgm_cache: Dictionary = {}
var _sfx_cache: Dictionary = {}

var _bgm_players: Array[AudioStreamPlayer] = []
var _bgm_gains: Array[float] = [0.0, 0.0]
var _active_bgm_idx: int = 0
var _bgm_tween: Tween = null

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_base_db: Array[float] = []
var _sfx_next_steal: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_audio_dummy = _detect_dummy_driver()
	_build_players()
	_preload_all()
	apply_volumes()


func _detect_dummy_driver() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var driver := AudioServer.get_driver_name()
	return driver == "" or driver == "Dummy"


func _build_players() -> void:
	_bgm_players.clear()
	_bgm_gains = [0.0, 0.0]
	for i in range(2):
		var p := AudioStreamPlayer.new()
		p.name = "BGMPlayer_%d" % i
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.volume_db = SILENT_DB
		add_child(p)
		_bgm_players.append(p)

	_sfx_players.clear()
	_sfx_base_db.clear()
	for i in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SFXPlayer_%d" % i
		sp.process_mode = Node.PROCESS_MODE_ALWAYS
		sp.volume_db = SILENT_DB
		add_child(sp)
		_sfx_players.append(sp)
		_sfx_base_db.append(0.0)


func _preload_all() -> void:
	for k in BGM_KEYS:
		_get_or_load_bgm(k)
	for k in SFX_KEYS:
		_get_or_load_sfx(k)


func _normalize_key(raw_name: String) -> String:
	var key := raw_name.strip_edges()
	if key.begins_with(AUDIO_DIR + "/"):
		key = key.substr((AUDIO_DIR + "/").length())
	if key.ends_with(".wav"):
		key = key.substr(0, key.length() - 4)
	return key


func _normalize_bgm_key(raw_name: String) -> String:
	var key := _normalize_key(raw_name)
	if key == "":
		return ""
	if not key.begins_with("bgm_") and not _stream_file_exists(key) and _stream_file_exists("bgm_" + key):
		return "bgm_" + key
	return key


func _stream_path(key: String) -> String:
	return "%s/%s.wav" % [AUDIO_DIR, key]


func _stream_file_exists(key: String) -> bool:
	var path := _stream_path(key)
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)


func _load_raw_stream(key: String) -> AudioStream:
	if key == "":
		return null
	var path := _stream_path(key)
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is AudioStream:
			return res as AudioStream
	if FileAccess.file_exists(path):
		var wav: AudioStreamWAV = AudioStreamWAV.load_from_file(path)
		if wav != null:
			return wav
	return null


func _get_wav_frame_count(wav: AudioStreamWAV) -> int:
	var raw_size: int = wav.data.size()
	if raw_size <= 0:
		return 0
	match wav.format:
		AudioStreamWAV.FORMAT_8_BITS:
			return raw_size >> (1 if wav.stereo else 0)
		AudioStreamWAV.FORMAT_16_BITS:
			return raw_size >> (2 if wav.stereo else 1)
		_:
			var length_sec: float = wav.get_length()
			if length_sec > 0.0 and wav.mix_rate > 0:
				return int(round(length_sec * float(wav.mix_rate)))
			return 0


func _configure_bgm_loop(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamWAV:
		var base_wav := stream as AudioStreamWAV
		var wav: AudioStreamWAV = base_wav.duplicate() as AudioStreamWAV
		if wav == null:
			wav = base_wav
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var frames := _get_wav_frame_count(wav)
		if frames > 0:
			wav.loop_end = frames
		return wav
	return stream


func _get_or_load_bgm(key: String) -> AudioStream:
	if key == "":
		return null
	if _bgm_cache.has(key):
		return _bgm_cache[key] as AudioStream
	var raw := _load_raw_stream(key)
	if raw == null:
		return null
	var looped := _configure_bgm_loop(raw)
	_bgm_cache[key] = looped
	return looped


func _get_or_load_sfx(key: String) -> AudioStream:
	if key == "":
		return null
	if _sfx_cache.has(key):
		return _sfx_cache[key] as AudioStream
	var raw := _load_raw_stream(key)
	if raw == null:
		return null
	_sfx_cache[key] = raw
	return raw


func _bgm_effective_linear() -> float:
	return clampf(master_vol, 0.0, 1.0) * clampf(bgm_vol, 0.0, 1.0)


func _sfx_effective_linear() -> float:
	return clampf(master_vol, 0.0, 1.0) * clampf(sfx_vol, 0.0, 1.0)


func _linear_to_safe_db(lin: float) -> float:
	if lin <= MIN_LINEAR:
		return SILENT_DB
	return linear_to_db(lin)


func _refresh_bgm_volumes() -> void:
	var base_lin := _bgm_effective_linear()
	for i in range(_bgm_players.size()):
		var p := _bgm_players[i]
		p.volume_db = _linear_to_safe_db(base_lin * _bgm_gains[i])


func _refresh_sfx_volumes() -> void:
	var base_lin := _sfx_effective_linear()
	var base_db := _linear_to_safe_db(base_lin)
	for i in range(_sfx_players.size()):
		var p := _sfx_players[i]
		if base_lin <= MIN_LINEAR:
			p.volume_db = SILENT_DB
		else:
			p.volume_db = clampf(base_db + _sfx_base_db[i], SILENT_DB, 6.0)


## 立即应用主音量 / BGM / SFX 音量（0.0..1.0）。
func apply_volumes() -> void:
	master_vol = clampf(master_vol, 0.0, 1.0)
	bgm_vol = clampf(bgm_vol, 0.0, 1.0)
	sfx_vol = clampf(sfx_vol, 0.0, 1.0)
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, master_vol <= MIN_LINEAR)
	_refresh_bgm_volumes()
	_refresh_sfx_volumes()


func set_volumes(m: float, b: float, s: float) -> void:
	master_vol = clampf(m, 0.0, 1.0)
	bgm_vol = clampf(b, 0.0, 1.0)
	sfx_vol = clampf(s, 0.0, 1.0)
	apply_volumes()


## 播放背景音乐并在双通道之间平滑交叉淡入淡出。
func play_bgm(track_name: String, fade: float = 1.0) -> void:
	var key := _normalize_bgm_key(track_name)
	if key == "":
		stop_bgm(fade)
		return

	if _bgm_players.size() < 2:
		current_bgm = key
		return

	var cur_player := _bgm_players[_active_bgm_idx]
	if current_bgm == key and (cur_player.playing or _audio_dummy):
		return

	var stream := _get_or_load_bgm(key)
	if stream == null:
		return

	current_bgm = key
	if _audio_dummy:
		return

	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
		_bgm_tween = null

	var old_idx := _active_bgm_idx
	var new_idx := 1 - _active_bgm_idx
	_active_bgm_idx = new_idx

	var old_player := _bgm_players[old_idx]
	var new_player := _bgm_players[new_idx]

	new_player.stop()
	new_player.stream = stream

	if fade <= 0.01 or not old_player.playing:
		old_player.stop()
		_bgm_gains[old_idx] = 0.0
		_bgm_gains[new_idx] = 1.0
		_refresh_bgm_volumes()
		new_player.play()
		return

	var old_start_gain := _bgm_gains[old_idx]
	_bgm_gains[new_idx] = 0.0
	_refresh_bgm_volumes()
	new_player.play()

	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bgm_tween = tw
	tw.tween_method(
		func(t: float) -> void:
			var clamped := clampf(t, 0.0, 1.0)
			_bgm_gains[new_idx] = sin(clamped * PI * 0.5)
			_bgm_gains[old_idx] = old_start_gain * cos(clamped * PI * 0.5)
			_refresh_bgm_volumes(),
		0.0,
		1.0,
		fade
	)
	tw.finished.connect(
		func() -> void:
			if _active_bgm_idx != old_idx:
				old_player.stop()
				_bgm_gains[old_idx] = 0.0
				_bgm_gains[new_idx] = 1.0
				_refresh_bgm_volumes()
	)


## 淡出并停止当前背景音乐。
func stop_bgm(fade: float = 0.8) -> void:
	current_bgm = ""
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
		_bgm_tween = null
	if _bgm_players.is_empty():
		return
	if _audio_dummy or fade <= 0.01:
		for i in range(_bgm_players.size()):
			_bgm_players[i].stop()
			_bgm_gains[i] = 0.0
		_refresh_bgm_volumes()
		return

	var start_gains: Array[float] = [_bgm_gains[0], _bgm_gains[1]]
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bgm_tween = tw
	tw.tween_method(
		func(t: float) -> void:
			var remain := 1.0 - clampf(t, 0.0, 1.0)
			for i in range(_bgm_players.size()):
				_bgm_gains[i] = start_gains[i] * remain
			_refresh_bgm_volumes(),
		0.0,
		1.0,
		fade
	)
	tw.finished.connect(
		func() -> void:
			for i in range(_bgm_players.size()):
				_bgm_players[i].stop()
				_bgm_gains[i] = 0.0
			_refresh_bgm_volumes()
	)


## 通过 8 通道对象池播放音效（支持轻微音高随机抖动与独立音量偏置）。
func play_sfx(sfx_name: String, pitch_jitter: float = 0.08, vol_db: float = 0.0) -> void:
	if _audio_dummy or _sfx_players.is_empty():
		return
	var base_lin := _sfx_effective_linear()
	if base_lin <= MIN_LINEAR:
		return

	var key := _normalize_key(sfx_name)
	var stream := _get_or_load_sfx(key)
	if stream == null:
		return

	var idx := _pick_sfx_channel()
	var player := _sfx_players[idx]
	_sfx_base_db[idx] = vol_db
	player.stop()
	player.stream = stream
	if pitch_jitter > 0.0:
		var j := clampf(pitch_jitter, 0.0, 0.5)
		player.pitch_scale = maxf(0.25, 1.0 + _rng.randf_range(-j, j))
	else:
		player.pitch_scale = 1.0
	player.volume_db = clampf(_linear_to_safe_db(base_lin) + vol_db, SILENT_DB, 6.0)
	player.play()


func _pick_sfx_channel() -> int:
	for i in range(_sfx_players.size()):
		if not _sfx_players[i].playing:
			return i
	var chosen := _sfx_next_steal % _sfx_players.size()
	_sfx_next_steal = (chosen + 1) % _sfx_players.size()
	return chosen


## 根据区域 ID 与战斗状态自动切换古风主题配乐。
func set_region_bgm(region_id: String, in_combat: bool = false) -> void:
	if in_combat:
		play_bgm("bgm_battle", 0.6)
		return
	var rid := region_id.strip_edges().to_lower()
	if rid == "battle" or rid == "boss" or rid == "tribulation":
		play_bgm("bgm_battle", 0.6)
	elif PEACE_REGIONS.has(rid):
		play_bgm("bgm_peace", 1.2)
	elif WILD_REGIONS.has(rid):
		play_bgm("bgm_wild", 1.2)
	else:
		play_bgm("bgm_wild", 1.2)


func has_stream(stream_name: String) -> bool:
	var key := _normalize_key(stream_name)
	if _bgm_cache.has(key) or _sfx_cache.has(key):
		return true
	return _stream_file_exists(key)


func is_audio_available() -> bool:
	return not _audio_dummy
