class_name TouchControls
extends CanvasLayer
## 移动端国风触控层（玄金罗盘摇杆 + 滑屏视角 + 战斗/御剑触控键 + 交互浮钮）。
## 手机/平板/触屏设备自动开启；PC 端亦可在 Esc 菜单或 --touch=1 中手动切换预览。

static var enabled := false
static var initialized := false
static var move_vec := Vector2.ZERO
static var _look_delta := Vector2.ZERO
static var _held := {}
static var _just_pressed := {}

var mode := "region"  # "region" | "cloud"
var _root: Control
var _joy_ring: Control
var _joy_finger := -1
var _joy_origin := Vector2.ZERO
var _joy_radius := 72.0
var _joy_offset := Vector2.ZERO
var _look_finger := -1
var _look_last := Vector2.ZERO
var _interact_btn: Button
var _fly_up_btn: Button
var _fly_down_btn: Button
var _jump_btn: Button
var _mouse_joy := false
var _mouse_look := false


static func ensure_initialized() -> void:
	if initialized:
		return
	initialized = true
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available():
		enabled = true


func _input(event: InputEvent) -> void:
	if not enabled and event is InputEventScreenTouch:
		set_enabled(true)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


static func set_enabled(v: bool) -> void:
	initialized = true
	enabled = v
	reset()


static func reset() -> void:
	move_vec = Vector2.ZERO
	_look_delta = Vector2.ZERO
	_held.clear()
	_just_pressed.clear()


static func trigger(action: String) -> void:
	_just_pressed[action] = true


static func set_held(action: String, down: bool) -> void:
	_held[action] = down


static func is_held(action: String) -> bool:
	return bool(_held.get(action, false))


static func consume_pressed(action: String) -> bool:
	if _just_pressed.get(action, false):
		_just_pressed.erase(action)
		return true
	return false


static func consume_look_delta() -> Vector2:
	var d := _look_delta
	_look_delta = Vector2.ZERO
	return d


static func action_just_pressed(action: String) -> bool:
	return Input.is_action_just_pressed(action) or consume_pressed(action)


static func action_pressed(action: String) -> bool:
	return Input.is_action_pressed(action) or is_held(action)


func _ready() -> void:
	ensure_initialized()
	layer = 15
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)
	_build_joystick()
	if mode == "cloud":
		_build_cloud_buttons()
	else:
		_build_region_buttons()
	_sync_visibility()


func _exit_tree() -> void:
	reset()


func _process(_delta: float) -> void:
	_sync_visibility()
	if _joy_ring:
		_joy_ring.queue_redraw()


func _sync_visibility() -> void:
	if _root:
		_root.visible = enabled


func set_flight_mode(flying: bool) -> void:
	if _fly_up_btn:
		_fly_up_btn.visible = flying
	if _fly_down_btn:
		_fly_down_btn.visible = flying
	if _jump_btn:
		_jump_btn.visible = not flying


func set_interact_prompt(text: String) -> void:
	if _interact_btn == null:
		return
	var show_it := enabled and text != ""
	_interact_btn.visible = show_it
	if show_it:
		_interact_btn.text = text.replace("F ", "").strip_edges()


func _build_joystick() -> void:
	_joy_ring = _JoyVisual.new()
	(_joy_ring as _JoyVisual).owner_ctrl = self
	_joy_ring.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_ring.offset_left = 44.0
	_joy_ring.offset_top = -232.0
	_joy_ring.offset_right = 224.0
	_joy_ring.offset_bottom = -52.0
	_joy_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_joy_ring)


func _round_btn(label_txt: String, diameter: float, accent: Color, on_down: Callable, on_up := Callable()) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.custom_minimum_size = Vector2(diameter, diameter)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", int(clampf(diameter * 0.3, 15.0, 26.0)))
	b.add_theme_color_override("font_color", UiKit.IVORY)
	b.add_theme_color_override("font_hover_color", UiKit.GOLD_BRIGHT)
	b.add_theme_color_override("font_pressed_color", UiKit.GOLD_BRIGHT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.82)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(diameter * 0.5))
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	var sbp := sb.duplicate()
	sbp.bg_color = accent.darkened(0.45)
	sbp.bg_color.a = 0.90
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.button_down.connect(on_down)
	if on_up.is_valid():
		b.button_up.connect(on_up)
	return b


func _pill_btn(label_txt: String, w: float, h: float, accent: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", UiKit.IVORY)
	b.add_theme_color_override("font_hover_color", UiKit.GOLD_BRIGHT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.84)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 5
	var sbp := sb.duplicate()
	sbp.bg_color = accent.darkened(0.48)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(on_press)
	return b


func _place_br(c: Control, ox: float, oy: float, w: float, h: float) -> void:
	c.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	c.offset_left = ox
	c.offset_top = oy
	c.offset_right = ox + w
	c.offset_bottom = oy + h
	_root.add_child(c)


func _build_region_buttons() -> void:
	var atk_btn := _round_btn("攻", 92.0, Color(0.95, 0.50, 0.30), func(): trigger("attack"))
	_place_br(atk_btn, -118.0, -116.0, 92.0, 92.0)

	var dodge_btn := _round_btn("闪", 68.0, Color(0.46, 0.88, 0.96), func(): set_held("dodge", true); trigger("dodge"), func(): set_held("dodge", false))
	_place_br(dodge_btn, -114.0, -204.0, 68.0, 68.0)

	var block_btn := _round_btn("挡", 68.0, UiKit.GOLD_BRIGHT, func(): set_held("block", true), func(): set_held("block", false))
	_place_br(block_btn, -196.0, -204.0, 68.0, 68.0)

	_jump_btn = _round_btn("跳", 62.0, Color(0.66, 0.94, 0.68), func(): trigger("jump"))
	_place_br(_jump_btn, -274.0, -198.0, 62.0, 62.0)

	# 界内自由御剑时自动显示的升/降浮空钮
	_fly_up_btn = _round_btn("升", 64.0, UiKit.JADE_GLOW, func(): set_held("jump", true), func(): set_held("jump", false))
	_fly_up_btn.visible = false
	_place_br(_fly_up_btn, -276.0, -264.0, 64.0, 64.0)

	_fly_down_btn = _round_btn("降", 64.0, Color(0.72, 0.80, 0.96), func(): set_held("descend", true), func(): set_held("descend", false))
	_fly_down_btn.visible = false
	_place_br(_fly_down_btn, -276.0, -192.0, 64.0, 64.0)

	var lock_btn := _pill_btn("锁定", 66.0, 42.0, UiKit.GOLD, func(): trigger("lock_on"))
	_place_br(lock_btn, -354.0, -188.0, 66.0, 42.0)

	# 顶部左侧快捷栏（置于修士玉牌下方，不重叠）：运功 / 御飞 / 舆图 / 洞府 / 藏经 / 云海 / 菜单
	var bar := HBoxContainer.new()
	bar.position = Vector2(18, 174)
	bar.add_theme_constant_override("separation", 5)
	_root.add_child(bar)
	bar.add_child(_pill_btn("运功", 54.0, 34.0, UiKit.JADE_GLOW, func(): trigger("meditate")))
	bar.add_child(_pill_btn("御飞", 54.0, 34.0, Color(0.46, 0.88, 1.0), func(): trigger("fly")))
	bar.add_child(_pill_btn("舆图", 54.0, 34.0, Color(0.98, 0.84, 0.44), func(): trigger("world_map")))
	bar.add_child(_pill_btn("洞府", 54.0, 34.0, Color(0.55, 0.96, 0.72), func(): trigger("cave")))
	bar.add_child(_pill_btn("藏经", 54.0, 34.0, UiKit.GOLD, func(): trigger("panel")))
	bar.add_child(_pill_btn("云海", 54.0, 34.0, Color(0.84, 0.70, 1.0), func(): trigger("ascend")))
	bar.add_child(_pill_btn("菜单", 54.0, 34.0, UiKit.GOLD_DIM, func(): trigger("menu")))

	# 中下交互/摄魂浮钮
	_interact_btn = _pill_btn("交互", 250.0, 46.0, UiKit.GOLD_BRIGHT, func(): trigger("interact"))
	_interact_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_interact_btn.offset_left = -125.0
	_interact_btn.offset_top = -164.0
	_interact_btn.offset_right = 125.0
	_interact_btn.offset_bottom = -118.0
	_interact_btn.visible = false
	_root.add_child(_interact_btn)


func _build_cloud_buttons() -> void:
	var up_btn := _round_btn("升", 74.0, UiKit.JADE_GLOW, func(): set_held("jump", true), func(): set_held("jump", false))
	_place_br(up_btn, -110.0, -208.0, 74.0, 74.0)

	var down_btn := _round_btn("降", 74.0, Color(0.72, 0.80, 0.96), func(): set_held("descend", true), func(): set_held("descend", false))
	_place_br(down_btn, -110.0, -120.0, 74.0, 74.0)

	var boost_btn := _round_btn("疾飞", 78.0, UiKit.GOLD_BRIGHT, func(): set_held("dodge", true), func(): set_held("dodge", false))
	_place_br(boost_btn, -204.0, -156.0, 78.0, 78.0)

	_interact_btn = _pill_btn("俯冲降落", 260.0, 50.0, UiKit.GOLD_BRIGHT, func(): trigger("interact"))
	_interact_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_interact_btn.offset_left = -130.0
	_interact_btn.offset_top = -118.0
	_interact_btn.offset_right = 130.0
	_interact_btn.offset_bottom = -68.0
	_interact_btn.visible = false
	_root.add_child(_interact_btn)


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	var vp_size := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed:
			if ev.position.x < vp_size.x * 0.42 and ev.position.y > vp_size.y * 0.35 and _joy_finger == -1:
				_joy_finger = ev.index
				_joy_origin = _joy_ring.get_global_rect().get_center()
				_update_joy(ev.position)
			elif _look_finger == -1:
				_look_finger = ev.index
				_look_last = ev.position
		else:
			if ev.index == _joy_finger:
				_joy_finger = -1
				_joy_offset = Vector2.ZERO
				move_vec = Vector2.ZERO
			elif ev.index == _look_finger:
				_look_finger = -1
	elif event is InputEventScreenDrag:
		var ev2 := event as InputEventScreenDrag
		if ev2.index == _joy_finger:
			_update_joy(ev2.position)
		elif ev2.index == _look_finger:
			_look_delta += ev2.position - _look_last
			_look_last = ev2.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if _joy_ring.get_global_rect().grow(24.0).has_point(mb.position):
				_mouse_joy = true
				_joy_origin = _joy_ring.get_global_rect().get_center()
				_update_joy(mb.position)
			elif mb.position.x > vp_size.x * 0.35:
				_mouse_look = true
				_look_last = mb.position
		else:
			if _mouse_joy:
				_mouse_joy = false
				_joy_offset = Vector2.ZERO
				move_vec = Vector2.ZERO
			_mouse_look = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mouse_joy:
			_update_joy(mm.position)
		elif _mouse_look:
			_look_delta += mm.position - _look_last
			_look_last = mm.position


func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_origin
	if delta.length() > _joy_radius:
		delta = delta.normalized() * _joy_radius
	_joy_offset = delta
	move_vec = delta / _joy_radius
	if move_vec.length() < 0.12:
		move_vec = Vector2.ZERO


class _JoyVisual extends Control:
	var owner_ctrl: TouchControls

	func _draw() -> void:
		var c := size * 0.5
		var r := owner_ctrl._joy_radius if owner_ctrl else 72.0
		draw_circle(c, r, Color(0.04, 0.06, 0.10, 0.56))
		draw_arc(c, r, 0.0, TAU, 56, UiKit.GOLD, 2.5, true)
		draw_arc(c, r - 8.0, 0.0, TAU, 44, Color(0.86, 0.72, 0.42, 0.32), 1.0, true)
		var off := owner_ctrl._joy_offset if owner_ctrl else Vector2.ZERO
		draw_circle(c + off, 27.0, Color(0.95, 0.88, 0.72, 0.85))
		draw_arc(c + off, 27.0, 0.0, TAU, 32, UiKit.BRONZE, 2.5, true)
		draw_circle(c + off, 10.0, Color(0.76, 0.18, 0.16, 0.55))
