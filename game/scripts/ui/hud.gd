class_name Hud
extends CanvasLayer
## 国风仙侠 HUD + 通用宣纸弹窗（修真玉牌 / 界域罗盘 / 浑天雷达 / 演武招式槽 / 藏经修炼面板）。

var player: Fighter
var region_name := ""
var realm_name := ""
var zone_name := ""

var _seal_panel: PanelContainer
var _seal_lbl: Label
var _realm_lbl: Label
var _lingen_pill: PanelContainer
var _lingen_lbl: Label
var _xiuwei_bar: ProgressBar
var _xiuwei_lbl: Label
var _loadout_lbl: Label
var _status_lbl: Label

var _realm_pill: PanelContainer
var _realm_pill_lbl: Label
var _region_lbl: Label
var _env_lbl: Label
var _res_lbl: Label
var _med_btn: Button
var _fly_btn: Button

var _hp_bar: ProgressBar
var _hp_val_lbl: Label
var _qi_bar: ProgressBar
var _qi_val_lbl: Label
var _st_bar: ProgressBar
var _poise_bar: ProgressBar

var _br_wrap: HBoxContainer
var _potion_box: PanelContainer
var _potion_cnt: Label
var _skill_boxes: Array = []

var _target_card: PanelContainer
var _target_name: Label
var _target_hp: ProgressBar
var _target_poise: ProgressBar

var _prompt_card: PanelContainer
var _prompt_lbl: Label
var _quest_card: PanelContainer
var _quest_title: Label
var _quest_desc: Label
var _nav_cancel_btn: Button
var _claim_bounty_btn: Button
var _event_card: PanelContainer
var _event_title: Label
var _event_bar: ProgressBar
var _event_btn: Button
var _log: VBoxContainer
var _banner_box: VBoxContainer
var _banner: Label
var _banner_sub: Label
var _modal: Control
var _modal_refresh: Callable
var _help_card: PanelContainer
var _radar: Control

var region_ref: Node3D
var weather_ref: WeatherSystem
var lighting_ref: LightingSystem


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	add_child(root)

	_build_top_left(root)
	_build_quest_card(root)
	_build_top_right(root)
	_build_radar(root)
	_build_target_bar(root)
	_build_event_bar(root)
	_build_bottom_center(root)
	_build_bottom_right(root)
	_build_help_strip(root)
	_build_prompt_and_log(root)
	_build_banner(root)


func _build_top_left(root: Control) -> void:
	var card := UiKit.hud_card(UiKit.GOLD, 10, 12, 9)
	card.position = Vector2(18, 14)
	card.custom_minimum_size = Vector2(382, 0)
	root.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	card.add_child(vbox)

	# 顶部行：道印 + 境界与灵根
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vbox.add_child(head)

	_seal_panel = UiKit.seal_badge("凡", Color(0.45, 0.36, 0.24), 44)
	_seal_lbl = _seal_panel.get_node("SealText") as Label
	head.add_child(_seal_panel)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 2)
	head.add_child(hv)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	hv.add_child(title_row)

	_realm_lbl = UiKit.title_label("凡人 · 未入仙途", 24, UiKit.IVORY)
	_realm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_realm_lbl)

	_lingen_pill = UiKit.tag_pill("灵根未测", UiKit.GOLD)
	_lingen_lbl = _lingen_pill.get_node("PillText") as Label
	title_row.add_child(_lingen_pill)

	_xiuwei_lbl = UiKit.label("", 12, Color(0.84, 0.90, 0.94), false)
	hv.add_child(_xiuwei_lbl)

	# 修为进度条
	_xiuwei_bar = UiKit.bar(Color(0.32, 0.80, 0.92), 356, 9, UiKit.GOLD_DIM)
	vbox.add_child(_xiuwei_bar)

	# 心法 / 功法 / 宝器 摘要
	_loadout_lbl = UiKit.label("", 12, Color(0.92, 0.86, 0.72), false)
	_loadout_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_loadout_lbl.custom_minimum_size = Vector2(356, 0)
	vbox.add_child(_loadout_lbl)

	# 特殊状态（魂伤 / 心魔 / 业力 / 敛息，无状态时隐藏）
	_status_lbl = UiKit.label("", 12, Color(1.0, 0.76, 0.52), false)
	_status_lbl.visible = false
	vbox.add_child(_status_lbl)


func _build_quest_card(root: Control) -> void:
	_quest_card = UiKit.hud_card(Color(0.86, 0.72, 0.42, 0.55), 8, 10, 6, Color(0.04, 0.06, 0.10, 0.74))
	_quest_card.position = Vector2(18, 162)
	_quest_card.custom_minimum_size = Vector2(342, 0)
	root.add_child(_quest_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_quest_card.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	_quest_title = UiKit.label("✦ 凡尘问仙", 13, UiKit.GOLD_BRIGHT, false)
	_quest_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_quest_title)
	_claim_bounty_btn = UiKit.hud_btn("领奖", func():
		GameState.claim_bounty()
	, UiKit.GOLD_BRIGHT, 52, 22)
	_claim_bounty_btn.visible = false
	row.add_child(_claim_bounty_btn)
	_nav_cancel_btn = UiKit.hud_btn("取消导航", func():
		if player and is_instance_valid(player):
			player.cancel_auto_nav()
		if region_ref and region_ref.has_method("clear_waypoint"):
			region_ref.clear_waypoint()
	, Color(1.0, 0.58, 0.45), 68, 22)
	_nav_cancel_btn.visible = false
	row.add_child(_nav_cancel_btn)
	_quest_desc = UiKit.label("", 11, Color(0.84, 0.90, 0.94), false)
	_quest_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_desc.custom_minimum_size = Vector2(322, 0)
	v.add_child(_quest_desc)


func _build_top_right(root: Control) -> void:
	var card := UiKit.hud_card(UiKit.GOLD, 10, 12, 8)
	card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	card.offset_left = -596.0
	card.offset_top = 14.0
	card.offset_right = -18.0
	card.custom_minimum_size = Vector2(578, 0)
	root.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	# 第一行：界域徽章 + 地域名
	var r1 := HBoxContainer.new()
	r1.alignment = BoxContainer.ALIGNMENT_END
	r1.add_theme_constant_override("separation", 8)
	vbox.add_child(r1)

	_realm_pill = UiKit.tag_pill("人界", UiKit.JADE_GLOW)
	_realm_pill_lbl = _realm_pill.get_node("PillText") as Label
	r1.add_child(_realm_pill)

	_region_lbl = UiKit.title_label("", 23, UiKit.IVORY)
	_region_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r1.add_child(_region_lbl)

	# 第二行：安全区 + 时辰 + 天象
	_env_lbl = UiKit.label("", 12, Color(0.76, 0.92, 1.0), false)
	_env_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vbox.add_child(_env_lbl)

	# 第三行：灵石 / 灵草 / 妖丹 / 功德 / 魂晶
	_res_lbl = UiKit.label("", 13, Color(0.98, 0.92, 0.72), false)
	_res_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vbox.add_child(_res_lbl)

	vbox.add_child(UiKit.divider(Color(0.72, 0.60, 0.36, 0.35), 1.0))

	# 第四行：快捷玄玉按钮（运功 / 御剑 / 舆图 / 洞府 / 藏经 / 天象 / 时辰 / 云海）
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 5)
	vbox.add_child(btn_row)

	_med_btn = UiKit.hud_btn("运功(Z)", func():
		if region_ref and region_ref.has_method("toggle_meditate"):
			region_ref.toggle_meditate(), UiKit.JADE_GLOW, 62, 26)
	btn_row.add_child(_med_btn)

	_fly_btn = UiKit.hud_btn("御剑(V)", func():
		if region_ref and region_ref.has_method("toggle_flight"):
			region_ref.toggle_flight(), Color(0.46, 0.90, 1.0), 62, 26)
	btn_row.add_child(_fly_btn)

	btn_row.add_child(UiKit.hud_btn("舆图(M)", func():
		if region_ref and region_ref.has_method("open_world_map"):
			region_ref.open_world_map(), Color(0.98, 0.84, 0.44), 62, 26))

	btn_row.add_child(UiKit.hud_btn("洞府(B)", func():
		if region_ref and region_ref.has_method("open_cave_panel"):
			region_ref.open_cave_panel(), Color(0.55, 0.96, 0.72), 62, 26))

	btn_row.add_child(UiKit.hud_btn("藏经(C)", func():
		if region_ref and region_ref.has_method("open_cultivation_panel"):
			region_ref.open_cultivation_panel(), UiKit.GOLD, 62, 26))

	btn_row.add_child(UiKit.hud_btn("天象", func():
		if weather_ref and is_instance_valid(weather_ref):
			weather_ref.cycle_next_weather(), Color(0.58, 0.84, 1.0), 44, 26))

	btn_row.add_child(UiKit.hud_btn("时辰", func():
		if lighting_ref and is_instance_valid(lighting_ref):
			lighting_ref.cycle_next_time(), Color(1.0, 0.78, 0.45), 44, 26))

	btn_row.add_child(UiKit.hud_btn("云海(T)", func():
		if region_ref and region_ref.has_method("ascend_now"):
			region_ref.ascend_now(), Color(0.84, 0.70, 1.0), 62, 26))


func _build_radar(root: Control) -> void:
	_radar = _MiniRadar.new()
	(_radar as _MiniRadar).hud = self
	_radar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_radar.offset_left = -160.0
	_radar.offset_top = 154.0
	_radar.offset_right = -18.0
	_radar.offset_bottom = 296.0
	_radar.mouse_filter = Control.MOUSE_FILTER_STOP
	_radar.tooltip_text = "点击打开 2400m 交互大地图 (M)"
	_radar.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			if region_ref and region_ref.has_method("open_world_map"):
				region_ref.open_world_map()
	)
	root.add_child(_radar)


func _build_event_bar(root: Control) -> void:
	_event_card = UiKit.hud_card(Color(0.98, 0.76, 0.34, 0.92), 10, 14, 8, Color(0.08, 0.05, 0.14, 0.90))
	_event_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_event_card.offset_left = -220.0
	_event_card.offset_top = 92.0
	_event_card.offset_right = 220.0
	_event_card.visible = false
	root.add_child(_event_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	_event_card.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	_event_title = UiKit.label("", 15, UiKit.GOLD_BRIGHT, false)
	_event_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_event_title)
	_event_btn = UiKit.hud_btn("服护心丹", func():
		if region_ref and region_ref.has_method("use_dujie_pill"):
			region_ref.use_dujie_pill()
	, Color(1.0, 0.88, 0.42), 86, 24)
	_event_btn.visible = false
	top.add_child(_event_btn)
	_event_bar = UiKit.bar(Color(0.84, 0.56, 1.0), 410, 10, UiKit.GOLD)
	v.add_child(_event_bar)


func _build_target_bar(root: Control) -> void:
	_target_card = UiKit.hud_card(Color(0.92, 0.36, 0.34, 0.85), 8, 14, 7)
	_target_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_target_card.offset_left = -196.0
	_target_card.offset_top = 14.0
	_target_card.offset_right = 196.0
	_target_card.visible = false
	root.add_child(_target_card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_target_card.add_child(v)
	_target_name = UiKit.label("", 16, Color(1.0, 0.88, 0.82), false)
	_target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_target_name)
	_target_hp = UiKit.bar(Color(0.86, 0.22, 0.22), 364, 11, Color(0.95, 0.65, 0.55, 0.7))
	v.add_child(_target_hp)
	_target_poise = UiKit.bar(Color(0.96, 0.88, 0.62), 364, 5, Color(0.8, 0.74, 0.55, 0.5))
	v.add_child(_target_poise)


func _build_bottom_center(root: Control) -> void:
	var card := UiKit.hud_card(UiKit.GOLD, 10, 12, 8)
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -216.0
	card.offset_top = -98.0
	card.offset_right = 216.0
	card.offset_bottom = -14.0
	root.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	card.add_child(v)

	# 气血条（内置数值）
	var hp_wrap := Control.new()
	hp_wrap.custom_minimum_size = Vector2(408, 20)
	v.add_child(hp_wrap)
	_hp_bar = UiKit.bar(Color(0.84, 0.20, 0.22), 408, 20, Color(0.95, 0.72, 0.45, 0.68))
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_wrap.add_child(_hp_bar)
	_hp_val_lbl = UiKit.label("气血 100 / 100", 12, Color(1.0, 0.98, 0.95), true)
	_hp_val_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_wrap.add_child(_hp_val_lbl)

	# 真元条（内置数值）
	var qi_wrap := Control.new()
	qi_wrap.custom_minimum_size = Vector2(408, 16)
	v.add_child(qi_wrap)
	_qi_bar = UiKit.bar(Color(0.24, 0.58, 0.96), 408, 16, Color(0.60, 0.80, 0.98, 0.55))
	_qi_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	qi_wrap.add_child(_qi_bar)
	_qi_val_lbl = UiKit.label("真元 100 / 100", 11, Color(0.95, 0.98, 1.0), true)
	_qi_val_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_qi_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_qi_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	qi_wrap.add_child(_qi_val_lbl)

	# 精力与架势双条
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_st_bar = UiKit.bar(Color(0.94, 0.76, 0.28), 200, 7, Color(0.85, 0.72, 0.35, 0.5))
	_poise_bar = UiKit.bar(Color(0.84, 0.94, 0.98), 200, 7, Color(0.76, 0.86, 0.92, 0.5))
	row.add_child(_st_bar)
	row.add_child(_poise_bar)


func _build_bottom_right(root: Control) -> void:
	_br_wrap = HBoxContainer.new()
	_br_wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_br_wrap.offset_left = -426.0
	_br_wrap.offset_top = -102.0
	_br_wrap.offset_right = -18.0
	_br_wrap.offset_bottom = -14.0
	_br_wrap.add_theme_constant_override("separation", 8)
	root.add_child(_br_wrap)

	# 回元丹快捷槽
	_potion_box = UiKit.hud_card(Color(0.42, 0.88, 0.62, 0.84), 8, 6, 6, Color(0.05, 0.10, 0.09, 0.85))
	_potion_box.custom_minimum_size = Vector2(78, 86)
	_potion_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_potion_box.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventScreenTouch and ev.pressed) or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
			TouchControls.trigger("potion"))
	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 2)
	_potion_box.add_child(pv)
	var pk := UiKit.label("H", 12, Color(0.55, 0.96, 0.72), false)
	pk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pn := UiKit.label("回元丹", 14, UiKit.IVORY, false)
	pn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_cnt = UiKit.label("×1", 13, UiKit.GOLD_BRIGHT, false)
	_potion_cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(pk)
	pv.add_child(pn)
	pv.add_child(_potion_cnt)
	_br_wrap.add_child(_potion_box)

	# 三大功法演武槽
	for i in 3:
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(102, 86)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.07, 0.11, 0.86)
		sb.border_color = UiKit.GOLD
		sb.set_border_width_all(2)
		sb.border_width_top = 3
		sb.set_corner_radius_all(8)
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = 6
		box.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		box.add_child(v)
		var key := UiKit.label(["Q", "E", "R"][i], 12, UiKit.GOLD_BRIGHT, false)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var nm := UiKit.label("", 16, UiKit.IVORY, false)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var cd := UiKit.label("", 12, Color(0.72, 0.90, 1.0), false)
		cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(key)
		v.add_child(nm)
		v.add_child(cd)
		var idx := i + 1
		var on_skill_tap := func(ev: InputEvent) -> void:
			if (ev is InputEventScreenTouch and ev.pressed) or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
				TouchControls.trigger("skill_%d" % idx)
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		box.gui_input.connect(on_skill_tap)
		_br_wrap.add_child(box)
		_skill_boxes.append({"box": box, "name": nm, "cd": cd, "style": sb})


func _build_help_strip(root: Control) -> void:
	_help_card = UiKit.hud_card(Color(0.65, 0.56, 0.38, 0.35), 6, 10, 5, Color(0.04, 0.05, 0.09, 0.62))
	_help_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_help_card.offset_left = 18.0
	_help_card.offset_top = -54.0
	_help_card.offset_bottom = -14.0
	var lbl := UiKit.label("WASD 移动  左键/J 普攻  右键/K 弹反  Shift 闪避/疾飞  Q/E/R 功法\nZ 运功  V 界内御剑  M 2400m舆图  B 洞府灵田  C 藏经  F 交互  T 云海  Esc 菜单", 11, Color(0.90, 0.88, 0.82, 0.88), false)
	_help_card.add_child(lbl)
	root.add_child(_help_card)


func _build_prompt_and_log(root: Control) -> void:
	_prompt_card = UiKit.hud_card(UiKit.GOLD_BRIGHT, 20, 22, 8, Color(0.05, 0.06, 0.10, 0.88))
	_prompt_card.set_anchors_preset(Control.PRESET_CENTER)
	_prompt_card.offset_left = -220.0
	_prompt_card.offset_top = 132.0
	_prompt_card.offset_right = 220.0
	_prompt_card.visible = false
	_prompt_lbl = UiKit.label("", 19, UiKit.GOLD_BRIGHT, false)
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_card.add_child(_prompt_lbl)
	root.add_child(_prompt_card)

	_log = VBoxContainer.new()
	_log.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_log.position = Vector2(20, 12)
	_log.custom_minimum_size = Vector2(460, 0)
	_log.add_theme_constant_override("separation", 3)
	root.add_child(_log)
	GameState.message.connect(push_message)


func _build_banner(root: Control) -> void:
	_banner_box = VBoxContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_box.offset_left = -420.0
	_banner_box.offset_top = 132.0
	_banner_box.offset_right = 420.0
	_banner_box.add_theme_constant_override("separation", 4)
	_banner_box.modulate.a = 0.0
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_banner_box)

	_banner = UiKit.title_label("", 64, UiKit.IVORY)
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.06, 0.86))
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_box.add_child(_banner)

	var rule_wrap := CenterContainer.new()
	var rule := ColorRect.new()
	rule.color = UiKit.GOLD
	rule.custom_minimum_size = Vector2(280, 2)
	rule_wrap.add_child(rule)
	_banner_box.add_child(rule_wrap)

	_banner_sub = UiKit.label("", 20, UiKit.GOLD_BRIGHT, true)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_box.add_child(_banner_sub)


func _process(_delta: float) -> void:
	_refresh()
	if _help_card:
		_help_card.visible = not TouchControls.enabled
	if _quest_card:
		_quest_card.position.y = 216.0 if TouchControls.enabled else 160.0
	if _br_wrap:
		if TouchControls.enabled:
			_br_wrap.offset_left = -542.0
			_br_wrap.offset_right = -134.0
		else:
			_br_wrap.offset_left = -426.0
			_br_wrap.offset_right = -18.0
	if _radar:
		_radar.queue_redraw()
	if _modal and _modal_refresh.is_valid():
		_modal_refresh.call()


func set_event_bar(title_txt: String, progress := 0.0, show_dujie := false) -> void:
	if _event_card == null:
		return
	if title_txt == "":
		_event_card.visible = false
		return
	_event_card.visible = true
	_event_title.text = title_txt
	_event_bar.value = clampf(progress, 0.0, 1.0)
	if _event_btn:
		var cnt := int(GameState.pills.get("dujie", 0))
		_event_btn.visible = show_dujie
		_event_btn.text = "服护心丹(%d)" % cnt
		_event_btn.disabled = cnt <= 0


func _refresh() -> void:
	var gs := GameState
	# 道印与境界色
	var seal_sb := _seal_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if gs.is_mortal():
		_seal_lbl.text = "凡"
		seal_sb.bg_color = Color(0.42, 0.34, 0.24)
		_realm_lbl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	elif gs.demonic:
		_seal_lbl.text = "魔"
		seal_sb.bg_color = Color(0.46, 0.14, 0.56)
		_realm_lbl.add_theme_color_override("font_color", Color(0.94, 0.64, 1.0))
	else:
		_seal_lbl.text = "正"
		seal_sb.bg_color = UiKit.CINNABAR
		_realm_lbl.add_theme_color_override("font_color", UiKit.IVORY)

	_realm_lbl.text = gs.display_realm()
	_lingen_lbl.text = gs.lingen_name()

	var req := gs.required()
	_xiuwei_bar.value = 0.0 if gs.is_mortal() else (gs.xiuwei / req)
	var xw_fill := _xiuwei_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if gs.demonic:
		xw_fill.bg_color = Color(0.76, 0.34, 0.96)
	elif gs.meditating:
		xw_fill.bg_color = UiKit.JADE_GLOW
	else:
		xw_fill.bg_color = Color(0.32, 0.76, 0.92)

	if gs.equipped_xinfa == "":
		_xiuwei_lbl.text = "尚未习得心法 · 寻奇人拜师 / 货郎淘宝 / 探索野外奇遇"
		_xiuwei_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.48))
	elif gs.is_bottleneck():
		_xiuwei_lbl.text = "修为圆满 %d/%d · 【瓶颈可突破 · 按C或赴法台】" % [int(gs.xiuwei), int(req)]
		_xiuwei_lbl.add_theme_color_override("font_color", UiKit.GOLD_BRIGHT)
	elif gs.meditating:
		_xiuwei_lbl.text = "✦ 运功修炼中  %d/%d  (+%.1f/秒)" % [int(gs.xiuwei), int(req), gs.cultivation_rate()]
		_xiuwei_lbl.add_theme_color_override("font_color", UiKit.JADE_GLOW)
	else:
		_xiuwei_lbl.text = "修为 %d/%d · 静息未运功（按 Z 运转心法 +%.1f/秒）" % [int(gs.xiuwei), int(req), gs.xinfa_rate()]
		_xiuwei_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.92))

	# 装备摘要
	var xf_txt: String = str(CodexData.XINFAS[gs.equipped_xinfa]["name"]) if CodexData.XINFAS.has(gs.equipped_xinfa) else "无心法"
	var gf_txt: String = str(CodexData.GONGFAS[gs.equipped_gongfa]["name"]) if CodexData.GONGFAS.has(gs.equipped_gongfa) else "基础剑式"
	var tr_txt: String = str(CodexData.TREASURES[gs.equipped_treasure]["name"]) if CodexData.TREASURES.has(gs.equipped_treasure) else "未佩宝器"
	_loadout_lbl.text = "心法:%s  ·  功法:%s  ·  宝器:%s" % [xf_txt, gf_txt, tr_txt]

	var st := []
	if gs.is_soul_injured():
		st.append("魂伤 %d秒" % int(gs.soul_injury_left()))
	if gs.demonic:
		st.append("心魔 %d" % int(gs.heart_demon))
		var wl := gs.wanted_level()
		st.append("业力 %d%s" % [gs.karma, (" " + "★".repeat(wl)) if wl > 0 else ""])
		if gs.concealed:
			st.append("敛息中")
	_status_lbl.visible = not st.is_empty()
	_status_lbl.text = "  ·  ".join(st)

	# 问道指引 / 自动御剑导航追踪卡
	if _quest_card:
		var has_nav := (player != null and is_instance_valid(player) and player.auto_nav_active)
		var has_wp := (region_ref != null and "waypoint_active" in region_ref and bool(region_ref.waypoint_active))
		var q := gs.active_quest()
		if _claim_bounty_btn:
			_claim_bounty_btn.visible = bool(q.get("bounty_ready", false))
		if has_nav:
			var dist := int(Vector2(player.auto_nav_target.x - player.global_position.x, player.auto_nav_target.z - player.global_position.z).length())
			_quest_title.text = "⚡ 自动御剑巡航：%s" % player.auto_nav_label
			_quest_desc.text = "剩余距离 %d 米（按方向键可随时切回手动飞行）" % dist
			_nav_cancel_btn.visible = true
		elif has_wp and player and is_instance_valid(player):
			var wp: Vector3 = region_ref.waypoint_pos
			var dist2 := int(Vector2(wp.x - player.global_position.x, wp.z - player.global_position.z).length())
			_quest_title.text = "📍 信标：%s (%dm)" % [str(region_ref.waypoint_label), dist2]
			_quest_desc.text = str(q["desc"])
			_nav_cancel_btn.visible = true
		else:
			_quest_title.text = "✦ " + str(q["title"])
			_quest_desc.text = str(q["desc"])
			_nav_cancel_btn.visible = false

	# 右上：界域、天象、资源、运功钮高亮
	var r_txt := realm_name if realm_name != "" else "人界"
	_realm_pill_lbl.text = r_txt
	var rc := UiKit.realm_color(r_txt)
	var rpsb := _realm_pill.get_theme_stylebox("panel") as StyleBoxFlat
	rpsb.border_color = rc
	rpsb.bg_color = Color(rc.r * 0.2, rc.g * 0.2, rc.b * 0.2, 0.88)
	_realm_pill_lbl.add_theme_color_override("font_color", rc.lightened(0.28))

	_region_lbl.text = region_name
	var ep := []
	if zone_name != "":
		ep.append(zone_name)
	if region_ref and "region_id" in region_ref:
		var dc := gs.region_discovery_counts(str(region_ref.region_id))
		if dc.y > 0:
			ep.append("探索 %d/%d" % [dc.x, dc.y])
	if lighting_ref and is_instance_valid(lighting_ref):
		ep.append(lighting_ref.period_name())
	if weather_ref and is_instance_valid(weather_ref):
		ep.append(weather_ref.display_name())
	if lighting_ref and is_instance_valid(lighting_ref) and lighting_ref.cultivation_bonus() > 1.0:
		ep.append("灵气+15%")
	_env_lbl.text = " · ".join(ep)

	var res := "灵石 %d   灵草 %d   妖丹 %d   功德 %d" % [gs.lingshi, gs.herbs, gs.beast_cores, gs.gongde]
	if gs.demonic or gs.soul_crystals > 0:
		res += "   魂晶 %d" % gs.soul_crystals
	_res_lbl.text = res

	if _med_btn:
		_med_btn.text = "收功(Z)" if gs.meditating else "运功(Z)"
	if _fly_btn:
		_fly_btn.text = "落剑(V)" if (player and is_instance_valid(player) and player.is_flying()) else "御剑(V)"

	if player == null or not is_instance_valid(player):
		return
	_hp_bar.value = player.hp / player.max_hp
	_qi_bar.value = player.qi / player.max_qi
	_st_bar.value = player.stamina / player.max_stamina
	_poise_bar.value = player.poise / player.max_poise
	_hp_val_lbl.text = "气血 %d / %d" % [int(player.hp), int(player.max_hp)]
	_qi_val_lbl.text = "真元 %d / %d" % [int(player.qi), int(player.max_qi)]

	_potion_cnt.text = "×%d" % gs.pills.get("huiyuan", 0)

	var defs := SkillBook.skills_for(player.skill_set)
	var accent := UiKit.DEMON_PURPLE if player.skill_set == "demon" else (Color(0.55, 0.85, 1.0) if player.skill_set == "thunder" else UiKit.GOLD)
	for i in 3:
		var sb: Dictionary = _skill_boxes[i]
		sb["name"].text = defs[i]["name"]
		var cd: float = player.cooldowns[i]
		var cost := ""
		if defs[i].has("qi"):
			cost = "真元 %d" % int(defs[i]["qi"])
		elif defs[i].has("hp_pct"):
			cost = "气血 %d%%" % int(defs[i]["hp_pct"] * 100)
		sb["cd"].text = ("冷却 %.1fs" % cd) if cd > 0.0 else cost
		sb["style"].border_color = Color(0.40, 0.42, 0.48, 0.7) if cd > 0.0 else accent

	var t := player.target
	_target_card.visible = t != null and is_instance_valid(t)
	if _target_card.visible:
		_target_name.text = "%s · %s" % [t.display_name, RealmData.full_name(t.realm_idx, t.stage, t.skill_set == "demon")]
		_target_hp.value = t.hp / t.max_hp
		_target_poise.value = t.poise / t.max_poise


func set_prompt(text: String) -> void:
	_prompt_lbl.text = text
	_prompt_card.visible = text != ""


func push_message(text: String, color := Color.WHITE) -> void:
	var row := UiKit.hud_card(Color(color.r, color.g, color.b, 0.55), 6, 10, 4, Color(0.04, 0.05, 0.09, 0.74))
	var l := UiKit.label(text, 14, color, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(420, 0)
	row.add_child(l)
	_log.add_child(row)
	while _log.get_child_count() > 6:
		_log.get_child(0).free()
	var tw := row.create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(row, "modulate:a", 0.0, 1.0)
	tw.tween_callback(row.queue_free)


func banner(title: String, sub := "") -> void:
	_banner.text = title
	_banner_sub.text = sub
	var tw := _banner_box.create_tween()
	tw.tween_property(_banner_box, "modulate:a", 1.0, 0.55)
	tw.tween_interval(2.2)
	tw.tween_property(_banner_box, "modulate:a", 0.0, 0.9)


# ============================================================
# 宣纸弹窗（对话 / 藏经修炼 / 暂歇菜单）
# ============================================================
func is_modal_open() -> bool:
	return _modal != null


func close_modal() -> void:
	if _modal:
		_modal.queue_free()
	_modal = null
	_modal_refresh = Callable()
	PlayerBrain.input_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TouchControls.enabled else Input.MOUSE_MODE_CAPTURED


func _open_modal(c: Control, refresh := Callable()) -> void:
	close_modal()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.48)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	center.add_child(c)
	dim.theme = UiKit.theme()
	add_child(dim)
	_modal = dim
	_modal_refresh = refresh
	PlayerBrain.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## options: Array of [文本, Callable]；Callable 为空则仅关闭
func show_dialog(title: String, text: String, options: Array) -> void:
	var p := UiKit.paper_panel()
	p.custom_minimum_size = Vector2(680, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	v.add_child(hdr)
	var seal := UiKit.seal_badge("缘", UiKit.CINNABAR, 34)
	hdr.add_child(seal)
	hdr.add_child(UiKit.title_label(title, 34, UiKit.CINNABAR))

	v.add_child(UiKit.divider(UiKit.BRONZE, 2.0))

	var body := UiKit.label(text, 18, UiKit.INK)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(620, 0)
	if text.count("\n") > 10 or text.length() > 380:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(636, 260)
		sc.add_child(body)
		v.add_child(sc)
	else:
		v.add_child(body)

	v.add_child(UiKit.divider(Color(0.54, 0.41, 0.23, 0.45), 1.0))

	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 10)
	h.add_theme_constant_override("v_separation", 8)
	v.add_child(h)
	for o in options:
		var cb: Callable = o[1] if o.size() > 1 else Callable()
		var on_press := func():
			close_modal()
			if cb.is_valid():
				cb.call()
		var btn := UiKit.button(o[0], on_press, 148)
		if o.size() > 2 and o[2] == false:
			btn.disabled = true
		h.add_child(btn)
	_open_modal(p)


func show_cultivation_panel(actions: Dictionary) -> void:
	var p := UiKit.paper_panel()
	p.custom_minimum_size = Vector2(780, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	v.add_child(hdr)
	hdr.add_child(UiKit.seal_badge("道", UiKit.CINNABAR, 38))
	hdr.add_child(UiKit.title_label("修 行 · 藏 经 与 宝 器", 36, UiKit.CINNABAR))
	v.add_child(UiKit.divider(UiKit.BRONZE, 2.0))

	var info := UiKit.label("", 16, UiKit.INK)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(730, 0)
	v.add_child(info)

	var bar := UiKit.bar(Color(0.24, 0.62, 0.82), 730, 16, UiKit.BRONZE)
	v.add_child(bar)
	v.add_child(UiKit.divider(Color(0.54, 0.41, 0.23, 0.45), 1.0))

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 8)
	v.add_child(flow)
	var btns := {}
	for key in actions:
		var a: Dictionary = actions[key]
		var cb: Callable = a["cb"]
		var b := UiKit.button(a["label"], cb, 148)
		flow.add_child(b)
		btns[key] = b
	flow.add_child(UiKit.button("关闭 (C)", close_modal, 124))

	var refresh := func():
		var gs := GameState
		var lines := []
		var stats := gs.player_stats()
		var destiny := (" · 命格：" + " / ".join(gs.destiny_tags)) if not gs.destiny_tags.is_empty() else ""
		lines.append("身世：%s%s   |   宗门职位：%s" % [gs.origin_name(), destiny, gs.sect_rank_name()])
		lines.append("境界：%s（%s）   灵根：%s   洞府：%s（聚灵阵%d阶）" % [gs.display_realm(), gs.path_title(), gs.lingen_name(), gs.cave_name(), gs.cave_array_lv])
		lines.append("战力属性：气血 %d   真元 %d   攻击 %d   防御 %d" % [int(stats["hp"]), int(stats["qi"]), int(stats["atk"]), int(stats["def"])])
		lines.append("主修心法：%s（已藏 %d 卷）" % [gs.xinfa_label(), gs.owned_xinfas.size()])
		lines.append("攻伐功法：%s（已悟 %d 门）" % [gs.gongfa_label(), gs.owned_gongfas.size()])
		lines.append("本命宝器：%s（已藏 %d 件 · 妖丹 %d）" % [gs.treasure_label(), gs.owned_treasures.size(), gs.beast_cores])
		if gs.equipped_xinfa == "":
			lines.append("修炼状态：尚未习得心法（无法自动增长修为，请拜师奇人、黑市淘宝或探索野外奇遇）")
		elif gs.meditating:
			lines.append("修炼状态：✦ 正在运转心法  %d / %d  （+%.1f / 秒 · 区域灵气 ×%.1f%s）" % [int(gs.xiuwei), int(gs.required()), gs.cultivation_rate(), gs.region_qi_mult, "，魔功 ×1.5" if gs.demonic else ""])
		else:
			lines.append("修炼状态：静息未运功  %d / %d  （按 Z 盘坐运转心法可达 +%.1f / 秒）" % [int(gs.xiuwei), int(gs.required()), gs.xinfa_rate()])
		if gs.stage >= 3 and not gs.is_mortal():
			var req := gs.major_requirements()
			lines.append("大境界渡劫：前往【法台】迎战九霄实景天雷；材料 灵草 %d/%d%s" % [gs.herbs, req["herbs"], (" 或 魂晶 %d/%d" % [gs.soul_crystals, req["souls"]]) if gs.demonic else ""])
		if gs.demonic:
			lines.append("魔道业障：业力 %d（%s）  心魔 %d/100  已噬魂 %d" % [gs.karma, RealmData.WANTED_NAMES[gs.wanted_level()], int(gs.heart_demon), gs.souls_devoured])
		else:
			lines.append("仙途声望：功德 %d   论道积分 %d   斩妖 %d   秘境 %d" % [gs.gongde, gs.lundao_points, gs.beasts_slain, gs.secret_clears])
		if gs.is_soul_injured():
			lines.append("【魂伤】剩余 %d 秒，运功速度 -30%%（可服固魂丹或往冥界摆渡人处治愈）" % int(gs.soul_injury_left()))
		var pass_names := []
		for pid in gs.realm_passes:
			pass_names.append(gs.pass_name(str(pid)))
		var pass_txt := " / ".join(pass_names) if not pass_names.is_empty() else "无（可通过破境、黑市、首领或秘境奇遇获得）"
		lines.append("破界令牌：%s" % pass_txt)
		lines.append("随身丹药：聚气丹 ×%d   回元丹 ×%d   固魂丹 ×%d   渡劫护心丹 ×%d" % [gs.pills.get("juqi", 0), gs.pills.get("huiyuan", 0), gs.pills.get("guhun", 0), gs.pills.get("dujie", 0)])
		info.text = "\n".join(lines)
		bar.value = 0.0 if gs.is_mortal() else (gs.xiuwei / gs.required())
		for key in actions:
			var a: Dictionary = actions[key]
			if a.has("enabled"):
				btns[key].disabled = not a["enabled"].call()
			if a.has("label_fn"):
				btns[key].text = a["label_fn"].call()
	refresh.call()
	_open_modal(p, refresh)


func show_pause_menu(on_title: Callable) -> void:
	var p := UiKit.paper_panel()
	p.custom_minimum_size = Vector2(400, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	v.add_child(hdr)
	hdr.add_child(UiKit.seal_badge("歇", UiKit.CINNABAR, 34))
	hdr.add_child(UiKit.title_label("暂 歇 · 设 置", 34, UiKit.CINNABAR))
	v.add_child(UiKit.divider(UiKit.BRONZE, 2.0))

	v.add_child(UiKit.button("继续修行", close_modal, 340))
	if weather_ref and is_instance_valid(weather_ref):
		var w_btn: Button
		var cycle_w := func():
			weather_ref.cycle_next_weather()
			w_btn.text = "切换天象（%s）" % weather_ref.display_name()
		w_btn = UiKit.button("切换天象（%s）" % weather_ref.display_name(), cycle_w, 340)
		v.add_child(w_btn)
	if lighting_ref and is_instance_valid(lighting_ref):
		var t_btn: Button
		var cycle_t := func():
			lighting_ref.cycle_next_time()
			t_btn.text = "切换时辰（%s）" % lighting_ref.period_name()
		t_btn = UiKit.button("切换时辰（%s）" % lighting_ref.period_name(), cycle_t, 340)
		v.add_child(t_btn)

	# 画质/帧率档位（手机省电 / 均衡 / 极清）
	var q_names := ["省电流畅 (30帧)", "均衡推荐 (60帧)", "极清仙境 (无锁帧)"]
	var q_btn: Button
	var cycle_q := func():
		GameState.graphics_quality = (GameState.graphics_quality + 1) % 3
		GameState.apply_settings()
		GameState.save_game()
		q_btn.text = "画质档位：%s" % q_names[GameState.graphics_quality]
	q_btn = UiKit.button("画质档位：%s" % q_names[GameState.graphics_quality], cycle_q, 340)
	v.add_child(q_btn)

	# 古风配乐 / 战斗音效快捷音量档
	var bgm_btn: Button
	var cycle_bgm := func():
		GameState.audio_bgm = 0.0 if GameState.audio_bgm > 0.45 else (0.35 if GameState.audio_bgm <= 0.05 else 0.65)
		GameState.apply_settings()
		GameState.save_game()
		bgm_btn.text = "古风配乐：%s" % ("静音" if GameState.audio_bgm <= 0.05 else ("%d%%" % int(GameState.audio_bgm * 100)))
	bgm_btn = UiKit.button("古风配乐：%s" % ("静音" if GameState.audio_bgm <= 0.05 else ("%d%%" % int(GameState.audio_bgm * 100))), cycle_bgm, 340)
	v.add_child(bgm_btn)

	var sfx_btn: Button
	var cycle_sfx := func():
		GameState.audio_sfx = 0.0 if GameState.audio_sfx > 0.7 else (0.5 if GameState.audio_sfx <= 0.05 else 0.95)
		GameState.apply_settings()
		GameState.save_game()
		sfx_btn.text = "战斗音效：%s" % ("静音" if GameState.audio_sfx <= 0.05 else ("%d%%" % int(GameState.audio_sfx * 100)))
	sfx_btn = UiKit.button("战斗音效：%s" % ("静音" if GameState.audio_sfx <= 0.05 else ("%d%%" % int(GameState.audio_sfx * 100))), cycle_sfx, 340)
	v.add_child(sfx_btn)

	var touch_btn: Button
	var toggle_touch := func():
		TouchControls.set_enabled(not TouchControls.enabled)
		touch_btn.text = "手机触控模式：%s" % ("开" if TouchControls.enabled else "关")
	touch_btn = UiKit.button("手机触控模式：%s" % ("开" if TouchControls.enabled else "关"), toggle_touch, 340)
	v.add_child(touch_btn)
	var do_save := func():
		GameState.save_game()
		GameState.say("已保存", Color(0.8, 1, 0.8))
	var do_title := func():
		close_modal()
		on_title.call()
	v.add_child(UiKit.button("保存进度", do_save, 340))
	v.add_child(UiKit.button("返回标题", do_title, 340))
	_open_modal(p)


class _MiniRadar extends Control:
	var hud: Hud

	func _draw() -> void:
		if hud == null or hud.player == null or not is_instance_valid(hud.player):
			return
		var c := size * 0.5
		var rad := minf(size.x, size.y) * 0.46
		# 玄墨浑天盘底 + 双道古金描边
		draw_circle(c, rad + 2.0, Color(0.03, 0.04, 0.07, 0.78))
		draw_arc(c, rad + 1.5, 0.0, TAU, 56, UiKit.GOLD, 2.0, true)
		draw_arc(c, rad - 4.0, 0.0, TAU, 48, Color(0.75, 0.64, 0.40, 0.35), 1.0, true)
		draw_arc(c, rad * 0.5, 0.0, TAU, 36, Color(0.75, 0.64, 0.40, 0.22), 1.0, true)
		draw_line(c + Vector2(-rad + 6.0, 0), c + Vector2(rad - 6.0, 0), Color(0.86, 0.76, 0.52, 0.16), 1.0)
		draw_line(c + Vector2(0, -rad + 6.0), c + Vector2(0, rad - 6.0), Color(0.86, 0.76, 0.52, 0.16), 1.0)
		# 四向罗盘方位字
		var fnt := UiKit.body_font()
		draw_string(fnt, c + Vector2(-5.5, -rad + 14.0), "北", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, UiKit.GOLD_BRIGHT)
		draw_string(fnt, c + Vector2(-11.0, rad - 5.0), "舆图", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, UiKit.GOLD_BRIGHT)
		draw_string(fnt, c + Vector2(rad - 14.0, 4.0), "东", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(0.82, 0.76, 0.60, 0.75))
		draw_string(fnt, c + Vector2(-rad + 5.0, 4.0), "西", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(0.82, 0.76, 0.60, 0.75))

		var pp := hud.player.global_position
		var scale_m := (rad - 8.0) / 680.0  # 覆盖 2400m 超大世界 680m 探测半径
		var rnode := hud.region_ref

		# 野外 24 处微型景观聚点（淡玉小三角）与 28 处宝箱/矿脉/古碑（浅金小点）
		if rnode and "scenic_spots" in rnode:
			for sp_item in rnode.scenic_spots:
				var s3: Vector3 = sp_item["pos"]
				var dsp_s := Vector2(s3.x - pp.x, s3.z - pp.z) * scale_m
				if dsp_s.length() > rad - 7.0:
					continue
				var sc_c := c + dsp_s
				var tri := PackedVector2Array([sc_c + Vector2(0, -2.8), sc_c + Vector2(2.6, 2.2), sc_c + Vector2(-2.6, 2.2)])
				draw_colored_polygon(tri, Color(0.62, 0.90, 0.68, 0.78))
		if rnode and "world_treasures" in rnode:
			for wt in rnode.world_treasures:
				if wt.get("used", false):
					continue
				var w3: Vector3 = wt["pos"]
				var dwt := Vector2(w3.x - pp.x, w3.z - pp.z) * scale_m
				if dwt.length() > rad - 7.0:
					continue
				draw_rect(Rect2(c + dwt - Vector2(1.8, 1.8), Vector2(3.6, 3.6)), Color(1.0, 0.88, 0.42, 0.78))

		# 2400m 子区域地标（金色方块）
		if rnode and "pois" in rnode:
			for p in rnode.pois:
				var p3: Vector3 = p["pos"]
				var dp_poi := Vector2(p3.x - pp.x, p3.z - pp.z) * scale_m
				if dp_poi.length() > rad - 7.0:
					continue
				draw_rect(Rect2(c + dp_poi - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(1.0, 0.84, 0.36, 0.90))

		# 野外奇遇光点（青金菱星）
		if rnode and "opportunity_nodes" in rnode:
			for op in rnode.opportunity_nodes:
				if not is_instance_valid(op) or not (op as Node3D).visible:
					continue
				var op3 := (op as Node3D).global_position
				var dop := Vector2(op3.x - pp.x, op3.z - pp.z) * scale_m
				if dop.length() > rad - 7.0:
					continue
				var ctr := c + dop
				var dm := PackedVector2Array([ctr + Vector2(0, -3.2), ctr + Vector2(3.2, 0), ctr + Vector2(0, 3.2), ctr + Vector2(-3.2, 0)])
				draw_colored_polygon(dm, Color(0.45, 0.96, 0.84, 0.90))

		# 突发动态江湖事件信号（红金双环）
		if rnode and "active_event_title" in rnode and str(rnode.active_event_title) != "" and is_instance_valid(rnode.active_event_beam):
			var ep3: Vector3 = rnode.active_event_pos
			var dep := Vector2(ep3.x - pp.x, ep3.z - pp.z) * scale_m
			if dep.length() > rad - 8.0:
				dep = dep.normalized() * (rad - 8.0)
			draw_arc(c + dep, 6.0, 0.0, TAU, 16, Color(1.0, 0.42, 0.32), 2.0, true)
			draw_circle(c + dep, 2.5, UiKit.GOLD_BRIGHT)

		# 上古秘境（紫菱）
		if rnode and "secret_realm_pos" in rnode and rnode.secret_realm_pos is Vector3 and (rnode.secret_realm_pos as Vector3).length_squared() > 1.0:
			var sp3: Vector3 = rnode.secret_realm_pos
			var dsp := Vector2(sp3.x - pp.x, sp3.z - pp.z) * scale_m
			if dsp.length() > rad - 8.0:
				dsp = dsp.normalized() * (rad - 8.0)
			var ctr_s := c + dsp
			var dms := PackedVector2Array([ctr_s + Vector2(0, -5.0), ctr_s + Vector2(5.0, 0), ctr_s + Vector2(0, 5.0), ctr_s + Vector2(-5.0, 0)])
			draw_colored_polygon(dms, Color(0.86, 0.48, 1.0))

		# 法台金星
		if rnode and "altar_pos" in rnode:
			var ap: Vector3 = rnode.altar_pos
			if ap != Vector3.INF:
				var dp := Vector2(ap.x - pp.x, ap.z - pp.z) * scale_m
				if dp.length() > rad - 8.0:
					dp = dp.normalized() * (rad - 8.0)
				var ctr2 := c + dp
				var dm2 := PackedVector2Array([ctr2 + Vector2(0, -5.0), ctr2 + Vector2(5.0, 0), ctr2 + Vector2(0, 5.0), ctr2 + Vector2(-5.0, 0)])
				draw_colored_polygon(dm2, Color(1.0, 0.84, 0.28))

		# 当前导航信标 / 自动御剑目标（醒目亮金环 + 虚线）
		var nav_pt := Vector3.INF
		if hud.player.auto_nav_active:
			nav_pt = hud.player.auto_nav_target
		elif rnode and "waypoint_active" in rnode and bool(rnode.waypoint_active):
			nav_pt = rnode.waypoint_pos
		if nav_pt != Vector3.INF:
			var dnav := Vector2(nav_pt.x - pp.x, nav_pt.z - pp.z) * scale_m
			if dnav.length() > rad - 6.0:
				dnav = dnav.normalized() * (rad - 6.0)
			draw_line(c, c + dnav, Color(1.0, 0.88, 0.35, 0.55), 1.5, true)
			draw_arc(c + dnav, 5.5, 0.0, TAU, 16, UiKit.GOLD_BRIGHT, 2.0, true)

		# NPC 与敌修 / 妖兽
		for n in hud.get_tree().get_nodes_in_group("fighters"):
			var f := n as Fighter
			if f == null or f == hud.player or f.state == Fighter.S.DEAD:
				continue
			var dp := Vector2(f.global_position.x - pp.x, f.global_position.z - pp.z) * scale_m
			if dp.length() > rad - 7.0:
				continue
			var col := Color(0.42, 0.88, 1.0)
			if f.state == Fighter.S.SOUL_OUT:
				col = Color(0.86, 0.44, 1.0)
			elif bool(f.get_meta("is_beast", false)):
				col = Color(1.0, 0.68, 0.28)
			elif hud.player.is_hostile(f):
				col = Color(1.0, 0.34, 0.32)
			var is_b := bool(f.get_meta("boss", false)) or bool(f.get_meta("is_boss", false))
			draw_circle(c + dp, 3.8 if is_b else 2.5, col)

		# 玩家中心朝向箭头
		var fwd := hud.player.forward()
		var dir2 := Vector2(fwd.x, fwd.z).normalized()
		var perp := Vector2(-dir2.y, dir2.x)
		var pts := PackedVector2Array([c + dir2 * 7.5, c - dir2 * 5.0 + perp * 4.5, c - dir2 * 2.5, c - dir2 * 5.0 - perp * 4.5])
		draw_colored_polygon(pts, UiKit.IVORY)
