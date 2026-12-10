extends Node3D
## 标题界面：六界云海实时 3D 渲染 + 左侧水墨玄金竖幕 + 朱砂道印与古金按钮。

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
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("set_region_bgm"):
		am.set_region_bgm("title", false)
	Debug.on_title_ready(self)


func _process(delta: float) -> void:
	_t += delta * 0.03
	cam.position = Vector3(sin(_t) * 60.0 - 40.0, 34.0, cos(_t) * 60.0 + 80.0)
	cam.look_at(Vector3(-60, 12, -40), Vector3.UP)


func _title_btn(text: String, cb: Callable, accent := UiKit.GOLD) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_color_override("font_color", UiKit.IVORY)
	b.add_theme_color_override("font_hover_color", UiKit.GOLD_BRIGHT)
	b.add_theme_color_override("font_pressed_color", UiKit.GOLD_BRIGHT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.84)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.border_width_left = 4
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 8
	var sbh := sb.duplicate()
	sbh.bg_color = Color(0.16, 0.12, 0.08, 0.94)
	sbh.border_color = UiKit.GOLD_BRIGHT
	var sbp := sb.duplicate()
	sbp.bg_color = Color(0.24, 0.14, 0.10, 0.96)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiKit.theme()
	layer.add_child(root)

	# 左侧半透明玄墨竖幕（配细金竖边）
	var curtain := PanelContainer.new()
	curtain.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	curtain.offset_right = 610.0
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.03, 0.04, 0.08, 0.68)
	csb.border_color = Color(0.86, 0.72, 0.42, 0.58)
	csb.border_width_right = 2
	csb.content_margin_left = 72
	csb.content_margin_right = 56
	csb.content_margin_top = 40
	csb.content_margin_bottom = 40
	curtain.add_theme_stylebox_override("panel", csb)
	root.add_child(curtain)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	curtain.add_child(v)

	# 顶部小金徽
	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 8)
	badge_row.add_child(UiKit.tag_pill("三渲二 · 国风仙侠", UiKit.GOLD))
	badge_row.add_child(UiKit.tag_pill("六界自由沙盒", UiKit.JADE_GLOW))
	v.add_child(badge_row)

	# 书法大标题 + 朱砂道印
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 16)
	v.add_child(title_row)

	var title := UiKit.title_label("六界问道", 118, UiKit.IVORY)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.04, 0.92))
	title_row.add_child(title)

	var seal_wrap := VBoxContainer.new()
	seal_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	var seal := UiKit.seal_badge("道", UiKit.CINNABAR, 52)
	seal_wrap.add_child(seal)
	title_row.add_child(seal_wrap)

	var sub := UiKit.title_label("凡尘起道 · 一念成仙 · 一念成魔", 32, UiKit.GOLD_BRIGHT)
	sub.add_theme_constant_override("outline_size", 5)
	sub.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.04, 0.85))
	v.add_child(sub)

	v.add_child(UiKit.divider(UiKit.GOLD, 2.0))

	var intro := UiKit.label("开局皆为布衣凡人 · 拜奇人、淘黑市、探古窟\n觅品阶心法主动运功 · 携宝器功法纵横六界", 15, Color(0.86, 0.88, 0.92, 0.92), false)
	v.add_child(intro)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	v.add_child(gap)

	if GameState.has_save:
		v.add_child(_title_btn("✦  继续修行", _continue, UiKit.JADE_GLOW))
	v.add_child(_title_btn("✦  踏入凡尘（新的修行）", _new_game, UiKit.GOLD))
	v.add_child(_title_btn("    暂别仙途（退出）", func(): get_tree().quit(), UiKit.GOLD_DIM))

	# 右下版本玉牌
	var ver_card := UiKit.hud_card(UiKit.GOLD_DIM, 8, 14, 7, Color(0.04, 0.06, 0.10, 0.78))
	ver_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver_card.offset_left = -940.0
	ver_card.offset_top = -52.0
	ver_card.offset_right = -20.0
	ver_card.offset_bottom = -16.0
	var ver := UiKit.label("v0.7 山河画境高清版 · 47套Blender高清国风建筑植被骨骼模型 · 高清地砖岩层与ACES光影 · 168处野外微景与35座地标聚落", 13, Color(0.94, 0.91, 0.84), false)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_card.add_child(ver)
	root.add_child(ver_card)


func _continue() -> void:
	if GameState.load_game():
		Router.go(REGION, {"region": GameState.current_region})
	else:
		_new_game()


func _new_game() -> void:
	GameState.new_game()
	Router.go(REGION, {"region": "qingyun"})
