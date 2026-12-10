class_name UiKit
extends RefCounted
## 国风仙侠 UI 组件库：玄墨半透玉牌、古铜描金边框、宣纸弹窗、朱砂道印与品阶配色。

const PAPER := Color(0.95, 0.91, 0.83, 0.96)
const PAPER_INNER := Color(0.90, 0.85, 0.75, 0.95)
const INK := Color(0.14, 0.11, 0.10)
const INK_MUTED := Color(0.36, 0.30, 0.25)
const INK_GLASS := Color(0.05, 0.07, 0.11, 0.82)
const INK_DARK := Color(0.03, 0.05, 0.08, 0.90)
const GOLD := Color(0.86, 0.72, 0.42, 0.94)
const GOLD_BRIGHT := Color(0.98, 0.88, 0.60, 1.0)
const GOLD_DIM := Color(0.66, 0.55, 0.35, 0.62)
const BRONZE := Color(0.54, 0.41, 0.23, 0.92)
const CINNABAR := Color(0.76, 0.18, 0.16)
const JADE := Color(0.24, 0.56, 0.50)
const JADE_GLOW := Color(0.38, 0.88, 0.80)
const DEMON_PURPLE := Color(0.76, 0.38, 0.96)
const IVORY := Color(0.98, 0.95, 0.88)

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
	t.default_font_size = 17

	var panel := StyleBoxFlat.new()
	panel.bg_color = PAPER
	panel.border_color = BRONZE
	panel.set_border_width_all(2)
	panel.border_width_top = 3
	panel.border_width_bottom = 3
	panel.set_corner_radius_all(8)
	panel.content_margin_left = 22
	panel.content_margin_right = 22
	panel.content_margin_top = 18
	panel.content_margin_bottom = 18
	panel.shadow_color = Color(0.02, 0.02, 0.05, 0.45)
	panel.shadow_size = 14
	panel.shadow_offset = Vector2(0, 4)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.92, 0.87, 0.76, 0.98)
	b.border_color = BRONZE
	b.set_border_width_all(2)
	b.set_corner_radius_all(6)
	b.content_margin_left = 16
	b.content_margin_right = 16
	b.content_margin_top = 8
	b.content_margin_bottom = 8
	b.shadow_color = Color(0.08, 0.05, 0.02, 0.16)
	b.shadow_size = 3
	b.shadow_offset = Vector2(0, 2)

	var bh := b.duplicate()
	bh.bg_color = Color(0.99, 0.94, 0.80, 1.0)
	bh.border_color = CINNABAR

	var bp := b.duplicate()
	bp.bg_color = Color(0.84, 0.77, 0.62, 1.0)
	bp.border_color = INK

	var bd := b.duplicate()
	bd.bg_color = Color(0.84, 0.81, 0.76, 0.68)
	bd.border_color = Color(0.58, 0.54, 0.48, 0.65)

	t.set_stylebox("normal", "Button", b)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", CINNABAR)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(0.46, 0.43, 0.40))
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	_theme = t
	return t


static func label(text: String, size := 17, color := INK, outline := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		var ow := clampi(int(round(size * 0.2)), 2, 4)
		l.add_theme_constant_override("outline_size", ow)
		l.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.05, 0.88))
	return l


static func title_label(text: String, size := 44, color := INK) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", TITLE_FONT)
	return l


static func button(text: String, cb: Callable, min_w := 156) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 40)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


static func hud_card(border_col := GOLD_DIM, radius := 10, pad_h := 12, pad_v := 9, bg_col := INK_GLASS) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.0, 0.0, 0.02, 0.42)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	p.add_theme_stylebox_override("panel", sb)
	return p


static func seal_badge(ch: String, bg := CINNABAR, sz := 44) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(sz, sz)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = GOLD_BRIGHT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 4
	p.add_theme_stylebox_override("panel", sb)
	var l := title_label(ch, int(sz * 0.62), IVORY)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.name = "SealText"
	p.add_child(l)
	return p


static func tag_pill(text: String, accent := GOLD) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.18, accent.g * 0.18, accent.b * 0.18, 0.85)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	var l := label(text, 12, accent.lightened(0.28), false)
	l.name = "PillText"
	p.add_child(l)
	return p


static func hud_btn(text: String, cb: Callable, accent := GOLD, min_w := 64, min_h := 28) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", IVORY)
	b.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	b.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.16, 0.84)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	var sbh := sb.duplicate()
	sbh.bg_color = Color(accent.r * 0.25, accent.g * 0.25, accent.b * 0.25, 0.92)
	sbh.border_color = accent
	var sbp := sb.duplicate()
	sbp.bg_color = Color(accent.r * 0.36, accent.g * 0.36, accent.b * 0.36, 0.95)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


static func bar(fill: Color, w := 300.0, h := 14.0, border := GOLD_DIM) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.custom_minimum_size = Vector2(w, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.05, 0.08, 0.82)
	bg.border_color = border
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(3)
	p.add_theme_stylebox_override("background", bg)
	p.add_theme_stylebox_override("fill", fg)
	p.max_value = 1.0
	p.step = 0.0
	return p


static func divider(color := GOLD_DIM, thickness := 1.0) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, thickness)
	return r


static func realm_color(realm: String) -> Color:
	match realm:
		"人界": return Color(0.55, 0.88, 0.72)
		"妖界": return Color(0.38, 0.92, 0.58)
		"冥界": return Color(0.45, 0.84, 0.98)
		"魔界": return Color(0.96, 0.40, 0.45)
		"仙界": return Color(1.0, 0.86, 0.42)
		"神界": return Color(0.84, 0.62, 1.0)
	return GOLD


static func paper_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.theme = theme()
	return p
