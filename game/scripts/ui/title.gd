extends Node3D
## 标题界面：云海背景 + 书法标题。

const REGION := "res://scenes/region.tscn"

var cam: Camera3D
var _t := 0.0


func _ready() -> void:
	SkyWorld.build(self, false)
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 2000.0
	add_child(cam)
	cam.current = true
	_build_ui()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Debug.on_title_ready(self)


func _process(delta: float) -> void:
	_t += delta * 0.03
	cam.position = Vector3(sin(_t) * 60.0 - 40.0, 34.0, cos(_t) * 60.0 + 80.0)
	cam.look_at(Vector3(-60, 12, -40), Vector3.UP)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiKit.theme()
	layer.add_child(root)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	v.position = Vector2(120, -260)
	v.add_theme_constant_override("separation", 14)
	root.add_child(v)
	var title := UiKit.title_label("六界问道", 132, Color(0.12, 0.1, 0.12))
	title.add_theme_constant_override("outline_size", 18)
	title.add_theme_color_override("font_outline_color", Color(1, 0.98, 0.94, 0.85))
	v.add_child(title)
	var sub := UiKit.title_label("一念成仙 · 一念成魔", 36, UiKit.CINNABAR)
	sub.add_theme_constant_override("outline_size", 10)
	sub.add_theme_color_override("font_outline_color", Color(1, 0.98, 0.94, 0.85))
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	v.add_child(gap)
	var btns := []
	if GameState.has_save:
		btns.append(UiKit.button("继续修行", _continue, 260))
	btns.append(UiKit.button("新的修行", _new_game, 260))
	btns.append(UiKit.button("退出", func(): get_tree().quit(), 260))
	for b in btns:
		(b as Button).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		(b as Button).custom_minimum_size = Vector2(260, 48)
		v.add_child(b)
	var ver := UiKit.label("v0.2 六界全开版 · Godot 4.7 · Blender 程序化建模 · 支持手机触控", 14, Color(0.95, 0.96, 0.98), true)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position = Vector2(-620, -36)
	root.add_child(ver)


func _continue() -> void:
	if GameState.load_game():
		Router.go(REGION, {"region": GameState.current_region})
	else:
		_new_game()


func _new_game() -> void:
	GameState.new_game()
	Router.go(REGION, {"region": "qingyun"})
