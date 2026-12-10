class_name UiKit
extends RefCounted
## 国风 UI 组件工具：宣纸底色、墨色描边、朱砂强调色。

const PAPER := Color(0.96, 0.93, 0.85, 0.94)
const INK := Color(0.16, 0.13, 0.12)
const CINNABAR := Color(0.72, 0.16, 0.14)
const JADE := Color(0.25, 0.55, 0.5)
const TITLE_FONT := preload("res://assets/fonts/MaShanZheng-Regular.ttf")
const BODY_FONT_BASE := preload("res://assets/fonts/NotoSansSC.ttf")

static var _theme: Theme
static var _body_font: FontVariation


static func body_font() -> FontVariation:
	if _body_font:
		return _body_font
	var fv := FontVariation.new()
	fv.base_font = BODY_FONT_BASE
	fv.variation_opentype = {2003265652: 600}  # 'wght' = 600 (SemiBold)
	_body_font = fv
	return _body_font


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 18
	var panel := StyleBoxFlat.new()
	panel.bg_color = PAPER
	panel.border_color = INK
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(6)
	panel.set_content_margin_all(16)
	panel.shadow_color = Color(0, 0, 0, 0.25)
	panel.shadow_size = 6
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.93, 0.88, 0.76)
	b.border_color = INK
	b.set_border_width_all(2)
	b.set_corner_radius_all(4)
	b.set_content_margin_all(8)
	b.content_margin_left = 16
	b.content_margin_right = 16
	var bh := b.duplicate()
	bh.bg_color = Color(0.98, 0.92, 0.75)
	bh.border_color = CINNABAR
	var bp := b.duplicate()
	bp.bg_color = Color(0.85, 0.78, 0.62)
	var bd := b.duplicate()
	bd.bg_color = Color(0.82, 0.8, 0.76, 0.7)
	bd.border_color = Color(0.5, 0.48, 0.45)
	t.set_stylebox("normal", "Button", b)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", CINNABAR)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.42, 0.4))
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	_theme = t
	return t


static func label(text: String, size := 18, color := INK, outline := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		var ow := clampi(int(round(size * 0.22)), 2, 5)
		l.add_theme_constant_override("outline_size", ow)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.06, 0.88))
	return l


static func title_label(text: String, size := 48, color := INK) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", TITLE_FONT)
	return l


static func button(text: String, cb: Callable, min_w := 160) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 40)
	b.pressed.connect(cb)
	return b


static func bar(fill: Color, w := 300.0, h := 14.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.custom_minimum_size = Vector2(w, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.07, 0.08, 0.65)
	bg.border_color = Color(0.95, 0.9, 0.78, 0.8)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(3)
	p.add_theme_stylebox_override("background", bg)
	p.add_theme_stylebox_override("fill", fg)
	p.max_value = 1.0
	p.step = 0.0
	return p


static func paper_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.theme = theme()
	return p
