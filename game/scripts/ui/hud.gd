class_name Hud
extends CanvasLayer
## 战斗与修炼 HUD + 通用弹窗（对话 / 修炼面板 / 暂停菜单）。

var player: Fighter
var region_name := ""
var zone_name := ""

var _realm_lbl: Label
var _xiuwei_bar: ProgressBar
var _xiuwei_lbl: Label
var _status_lbl: Label
var _res_lbl: Label
var _region_lbl: Label
var _hp_bar: ProgressBar
var _qi_bar: ProgressBar
var _st_bar: ProgressBar
var _poise_bar: ProgressBar
var _hp_lbl: Label
var _skill_boxes: Array = []
var _target_box: Control
var _target_name: Label
var _target_hp: ProgressBar
var _target_poise: ProgressBar
var _prompt: Label
var _log: VBoxContainer
var _banner: Label
var _banner_sub: Label
var _modal: Control
var _modal_refresh: Callable
var _potion_lbl: Label
var _help: Label
var _radar: Control
var region_ref: Node3D


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	add_child(root)

	# ---- 左上：境界与修为 ----
	var tl := VBoxContainer.new()
	tl.position = Vector2(24, 18)
	tl.add_theme_constant_override("separation", 4)
	root.add_child(tl)
	_realm_lbl = UiKit.label("", 26, Color(1, 0.96, 0.86), true)
	_realm_lbl.add_theme_font_override("font", UiKit.TITLE_FONT)
	tl.add_child(_realm_lbl)
	_xiuwei_bar = UiKit.bar(Color(0.45, 0.8, 0.95), 320, 12)
	tl.add_child(_xiuwei_bar)
	_xiuwei_lbl = UiKit.label("", 15, Color(0.95, 0.95, 0.95), true)
	tl.add_child(_xiuwei_lbl)
	_status_lbl = UiKit.label("", 15, Color(1, 0.85, 0.7), true)
	tl.add_child(_status_lbl)

	# ---- 右上：区域与资源 ----
	var tr := VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_left = -460.0
	tr.offset_top = 18.0
	tr.offset_right = -24.0
	tr.offset_bottom = 78.0
	tr.custom_minimum_size = Vector2(436, 0)
	tr.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(tr)
	_region_lbl = UiKit.label("", 24, Color(1, 0.96, 0.86), true)
	_region_lbl.add_theme_font_override("font", UiKit.TITLE_FONT)
	_region_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(_region_lbl)
	_res_lbl = UiKit.label("", 15, Color(0.95, 0.95, 0.9), true)
	_res_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(_res_lbl)

	# ---- 底部中央：四资源条 ----
	var bc := VBoxContainer.new()
	bc.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bc.position = Vector2(-230, -110)
	bc.add_theme_constant_override("separation", 3)
	root.add_child(bc)
	_hp_lbl = UiKit.label("", 14, Color(1, 1, 1), true)
	bc.add_child(_hp_lbl)
	_hp_bar = UiKit.bar(Color(0.86, 0.25, 0.25), 460, 16)
	bc.add_child(_hp_bar)
	_qi_bar = UiKit.bar(Color(0.35, 0.6, 1.0), 460, 10)
	bc.add_child(_qi_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	bc.add_child(row)
	_st_bar = UiKit.bar(Color(0.95, 0.8, 0.35), 227, 7)
	_poise_bar = UiKit.bar(Color(0.92, 0.95, 1.0), 227, 7)
	row.add_child(_st_bar)
	row.add_child(_poise_bar)

	# ---- 右下：技能 ----
	var br := HBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.position = Vector2(-520, -120)
	br.add_theme_constant_override("separation", 10)
	root.add_child(br)
	for i in 3:
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(110, 86)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.07, 0.07, 0.11, 0.82)
		sb.border_color = Color(0.95, 0.88, 0.7)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		box.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(v)
		var key := UiKit.label(["Q", "E", "R"][i], 14, Color(1.0, 0.88, 0.48), false)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var nm := UiKit.label("", 17, Color(0.98, 0.98, 1.0), false)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var cd := UiKit.label("", 13, Color(0.75, 0.9, 1.0), false)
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
		br.add_child(box)
		_skill_boxes.append({"box": box, "name": nm, "cd": cd, "style": sb})
	_potion_lbl = UiKit.label("", 15, Color(1, 1, 1), true)
	_potion_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_potion_lbl.position = Vector2(-520, -150)
	root.add_child(_potion_lbl)

	# ---- 右上小雷达（大地图方位指引） ----
	_radar = _MiniRadar.new()
	(_radar as _MiniRadar).hud = self
	_radar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_radar.offset_left = -156.0
	_radar.offset_top = 82.0
	_radar.offset_right = -24.0
	_radar.offset_bottom = 214.0
	_radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_radar)

	# ---- 左下：操作提示（触控模式隐藏） ----
	_help = UiKit.label("WASD 移动  鼠标 视角  左键/J 普攻  右键/K 格挡(精准弹反)  Shift 闪避  Space 跳跃\nQ/E/R 功法  Tab 锁定  F 交互  H 回元丹  C 修炼面板  T 御剑升空  Esc 菜单", 13, Color(1, 1, 1, 0.85), true)
	_help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_help.position = Vector2(24, -64)
	root.add_child(_help)

	# ---- 顶部中央：锁定目标 ----
	_target_box = VBoxContainer.new()
	_target_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_target_box.position = Vector2(-180, 20)
	_target_box.custom_minimum_size = Vector2(360, 0)
	root.add_child(_target_box)
	_target_name = UiKit.label("", 18, Color(1, 0.8, 0.75), true)
	_target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_box.add_child(_target_name)
	_target_hp = UiKit.bar(Color(0.86, 0.25, 0.25), 360, 12)
	_target_box.add_child(_target_hp)
	_target_poise = UiKit.bar(Color(0.95, 0.9, 0.7), 360, 6)
	_target_box.add_child(_target_poise)
	_target_box.visible = false

	# ---- 交互提示 ----
	_prompt = UiKit.label("", 22, Color(1, 0.95, 0.75), true)
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.position = Vector2(-300, 120)
	_prompt.custom_minimum_size = Vector2(600, 0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_prompt)

	# ---- 消息 ----
	_log = VBoxContainer.new()
	_log.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_log.position = Vector2(24, -40)
	_log.custom_minimum_size = Vector2(520, 0)
	root.add_child(_log)
	GameState.message.connect(push_message)

	# ---- 横幅 ----
	_banner = UiKit.title_label("", 64, Color(1, 0.97, 0.9))
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.08, 0.8))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-400, 150)
	_banner.custom_minimum_size = Vector2(800, 0)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	_banner_sub = UiKit.label("", 22, Color(1, 0.95, 0.85), true)
	_banner_sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_sub.position = Vector2(-400, 240)
	_banner_sub.custom_minimum_size = Vector2(800, 0)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.modulate.a = 0.0
	root.add_child(_banner_sub)


func _process(_delta: float) -> void:
	_refresh()
	if _help:
		_help.visible = not TouchControls.enabled
	if _radar:
		_radar.queue_redraw()
	if _modal and _modal_refresh.is_valid():
		_modal_refresh.call()


func _refresh() -> void:
	var gs := GameState
	_realm_lbl.text = "%s · %s" % ["魔修" if gs.demonic else "正道", gs.display_realm()]
	_realm_lbl.add_theme_color_override("font_color", Color(0.95, 0.6, 1.0) if gs.demonic else Color(1, 0.96, 0.86))
	var req := gs.required()
	_xiuwei_bar.value = gs.xiuwei / req
	var tail := "  【瓶颈·可突破】" if gs.is_bottleneck() else ""
	_xiuwei_lbl.text = "修为 %d / %d   +%.1f/秒%s" % [int(gs.xiuwei), int(req), gs.cultivation_rate(), tail]
	var st := []
	st.append(gs.lingen_name())
	if gs.meditating:
		st.append("打坐中 ×3")
	if gs.is_soul_injured():
		st.append("魂伤 %d秒" % int(gs.soul_injury_left()))
	if gs.demonic:
		st.append("心魔 %d" % int(gs.heart_demon))
		var wl := gs.wanted_level()
		st.append("业力 %d %s" % [gs.karma, "★".repeat(wl) if wl > 0 else ""])
		if gs.concealed:
			st.append("敛息中")
	_status_lbl.text = "  ".join(st)
	_region_lbl.text = "%s · %s" % [region_name, zone_name]
	var res := "灵石 %d   灵草 %d   功德 %d" % [gs.lingshi, gs.herbs, gs.gongde]
	if gs.demonic or gs.soul_crystals > 0:
		res += "   魂晶 %d" % gs.soul_crystals
	_res_lbl.text = res
	if player == null or not is_instance_valid(player):
		return
	_hp_bar.value = player.hp / player.max_hp
	_qi_bar.value = player.qi / player.max_qi
	_st_bar.value = player.stamina / player.max_stamina
	_poise_bar.value = player.poise / player.max_poise
	_hp_lbl.text = "气血 %d/%d   真元 %d/%d" % [int(player.hp), int(player.max_hp), int(player.qi), int(player.max_qi)]
	var defs := SkillBook.skills_for(player.skill_set)
	for i in 3:
		var sb: Dictionary = _skill_boxes[i]
		sb["name"].text = defs[i]["name"]
		var cd: float = player.cooldowns[i]
		var cost := ""
		if defs[i].has("qi"):
			cost = "真元%d" % int(defs[i]["qi"])
		elif defs[i].has("hp_pct"):
			cost = "气血%d%%" % int(defs[i]["hp_pct"] * 100)
		sb["cd"].text = ("%.1f" % cd) if cd > 0.0 else cost
		sb["style"].border_color = Color(0.5, 0.5, 0.55) if cd > 0.0 else (Color(0.85, 0.5, 1.0) if player.skill_set == "demon" else Color(0.95, 0.88, 0.7))
	_potion_lbl.text = "H 回元丹 ×%d" % gs.pills.get("huiyuan", 0)
	var t := player.target
	_target_box.visible = t != null and is_instance_valid(t)
	if _target_box.visible:
		_target_name.text = "%s · %s" % [t.display_name, RealmData.full_name(t.realm_idx, t.stage, t.skill_set == "demon")]
		_target_hp.value = t.hp / t.max_hp
		_target_poise.value = t.poise / t.max_poise


func set_prompt(text: String) -> void:
	_prompt.text = text


func push_message(text: String, color := Color.WHITE) -> void:
	var l := UiKit.label(text, 17, color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	_log.add_child(l)
	while _log.get_child_count() > 7:
		_log.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)


func banner(title: String, sub := "") -> void:
	_banner.text = title
	_banner_sub.text = sub
	for n in [_banner, _banner_sub]:
		var tw: Tween = n.create_tween()
		tw.tween_property(n, "modulate:a", 1.0, 0.6)
		tw.tween_interval(2.2)
		tw.tween_property(n, "modulate:a", 0.0, 1.0)


# ============================================================
# 弹窗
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
	dim.color = Color(0, 0, 0, 0.35)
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
	p.custom_minimum_size = Vector2(620, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(UiKit.title_label(title, 36, UiKit.CINNABAR))
	var body := UiKit.label(text, 19)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(580, 0)
	v.add_child(body)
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
		var btn := UiKit.button(o[0], on_press)
		if o.size() > 2 and o[2] == false:
			btn.disabled = true
		h.add_child(btn)
	_open_modal(p)


func show_cultivation_panel(actions: Dictionary) -> void:
	var p := UiKit.paper_panel()
	p.custom_minimum_size = Vector2(700, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UiKit.title_label("修 炼", 40, UiKit.CINNABAR))
	var info := UiKit.label("", 19)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(660, 0)
	v.add_child(info)
	var bar := UiKit.bar(Color(0.3, 0.65, 0.85), 660, 18)
	v.add_child(bar)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 8)
	v.add_child(flow)
	var btns := {}
	for key in actions:
		var a: Dictionary = actions[key]
		var cb: Callable = a["cb"]
		var b := UiKit.button(a["label"], cb, 150)
		flow.add_child(b)
		btns[key] = b
	var close := UiKit.button("关闭 (C)", close_modal, 150)
	flow.add_child(close)
	var refresh := func():
		var gs := GameState
		var lines := []
		var style_name := "魔道·噬魂流" if gs.demonic else ("正道·剑修" if gs.school == "sword" else "正道·天雷诀")
		lines.append("境界：%s（%s）    灵根：%s ×%.1f" % [gs.display_realm(), style_name, gs.lingen_name(), GameState.LINGEN[gs.lingen]["mult"]])
		lines.append("修为：%d / %d    速度：%.1f / 秒（区域灵气 ×%.1f%s%s）" % [int(gs.xiuwei), int(gs.required()), gs.cultivation_rate(), gs.region_qi_mult, "，魔功 ×1.5" if gs.demonic else "", "，打坐 ×3" if gs.meditating else ""])
		if gs.stage >= 3:
			var req := gs.major_requirements()
			lines.append("大境界突破需前往【法台】接受心境试炼与天雷渡劫；材料：灵草 %d/%d%s" % [gs.herbs, req["herbs"], ("  或 魂晶 %d/%d" % [gs.soul_crystals, req["souls"]]) if gs.demonic else ""])
		if gs.demonic:
			lines.append("业力：%d（通缉：%s）  心魔：%d/100  已噬魂：%d" % [gs.karma, RealmData.WANTED_NAMES[gs.wanted_level()], int(gs.heart_demon), gs.souls_devoured])
		else:
			lines.append("功德：%d   论道积分：%d" % [gs.gongde, gs.lundao_points])
		if gs.is_soul_injured():
			lines.append("【魂伤】剩余 %d 秒，修炼速度 -30%%（可服用固魂丹或前往冥界摆渡人处治愈）" % int(gs.soul_injury_left()))
		lines.append("丹药：聚气丹 ×%d  回元丹 ×%d  固魂丹 ×%d" % [gs.pills.get("juqi", 0), gs.pills.get("huiyuan", 0), gs.pills.get("guhun", 0)])
		info.text = "\n".join(lines)
		bar.value = gs.xiuwei / gs.required()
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
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(UiKit.title_label("暂 歇", 40, UiKit.CINNABAR))
	v.add_child(UiKit.button("继续修行", close_modal, 240))
	var touch_btn: Button
	var toggle_touch := func():
		TouchControls.set_enabled(not TouchControls.enabled)
		touch_btn.text = "手机触控模式：%s" % ("开" if TouchControls.enabled else "关")
	touch_btn = UiKit.button("手机触控模式：%s" % ("开" if TouchControls.enabled else "关"), toggle_touch, 240)
	v.add_child(touch_btn)
	var do_save := func():
		GameState.save_game()
		GameState.say("已保存", Color(0.8, 1, 0.8))
	var do_title := func():
		close_modal()
		on_title.call()
	v.add_child(UiKit.button("保存", do_save, 240))
	v.add_child(UiKit.button("返回标题", do_title, 240))
	_open_modal(p)


class _MiniRadar extends Control:
	var hud: Hud

	func _draw() -> void:
		if hud == null or hud.player == null or not is_instance_valid(hud.player):
			return
		var c := size * 0.5
		var rad := minf(size.x, size.y) * 0.48
		draw_circle(c, rad, Color(0.06, 0.08, 0.12, 0.62))
		draw_arc(c, rad, 0.0, TAU, 48, Color(0.95, 0.88, 0.72, 0.75), 2.0, true)
		draw_line(c + Vector2(-rad * 0.8, 0), c + Vector2(rad * 0.8, 0), Color(1, 1, 1, 0.12), 1.0)
		draw_line(c + Vector2(0, -rad * 0.8), c + Vector2(0, rad * 0.8), Color(1, 1, 1, 0.12), 1.0)
		var pp := hud.player.global_position
		var scale_m := rad / 110.0  # 雷达半径显示 110m 范围
		var rnode := hud.region_ref
		if rnode and "altar_pos" in rnode:
			var ap: Vector3 = rnode.altar_pos
			if ap != Vector3.INF:
				var dp := Vector2(ap.x - pp.x, ap.z - pp.z) * scale_m
				if dp.length() > rad - 6.0:
					dp = dp.normalized() * (rad - 6.0)
				draw_circle(c + dp, 4.5, Color(1.0, 0.85, 0.3))
		for n in hud.get_tree().get_nodes_in_group("fighters"):
			var f := n as Fighter
			if f == null or f == hud.player or f.state == Fighter.S.DEAD:
				continue
			var dp := Vector2(f.global_position.x - pp.x, f.global_position.z - pp.z) * scale_m
			if dp.length() > rad - 5.0:
				continue
			var col := Color(0.45, 0.9, 1.0)
			if f.state == Fighter.S.SOUL_OUT:
				col = Color(0.85, 0.45, 1.0)
			elif hud.player.is_hostile(f):
				col = Color(1.0, 0.35, 0.32)
			draw_circle(c + dp, 3.8 if f.get_meta("boss", false) else 2.8, col)
		# 玩家中心朝向箭头
		var fwd := hud.player.forward()
		var dir2 := Vector2(fwd.x, fwd.z).normalized()
		var perp := Vector2(-dir2.y, dir2.x)
		var pts := PackedVector2Array([c + dir2 * 7.0, c - dir2 * 5.0 + perp * 4.5, c - dir2 * 5.0 - perp * 4.5])
		draw_colored_polygon(pts, Color(1.0, 0.98, 0.88))
