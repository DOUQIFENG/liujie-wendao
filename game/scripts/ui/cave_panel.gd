class_name CavePanel
extends Control
## 专属洞府管理界面（B 键 / 快捷钮）：洞府开辟升阶、聚灵阵、四方灵田种植收获、丹炉炼丹与妖丹祭炼本命法宝！

signal closed

var region_ref: Node
var _body: VBoxContainer


func open_for(reg: Node) -> void:
	region_ref = reg
	_build_frame()
	_refresh()
	visible = true


func _build_frame() -> void:
	for c in get_children():
		c.queue_free()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.theme()

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.65)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := UiKit.paper_panel()
	panel.custom_minimum_size = Vector2(920, 688)
	center.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var top := HBoxContainer.new()
	top.add_child(UiKit.title_label("仙山洞府 · 聚灵炼丹与灵田", 30, UiKit.INK))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(UiKit.button("关闭(B)", func():
		closed.emit()
		queue_free()
	, 100))
	v.add_child(top)
	v.add_child(UiKit.divider(UiKit.BRONZE, 1.5))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_body)


func _refresh() -> void:
	for c in _body.get_children():
		c.queue_free()

	# 资源总览条
	var res_txt := "洞府品阶：【%s】  |  宗门职位：%s  |  灵石：%d   灵草：%d   妖丹：%d   魂晶：%d" % [
		GameState.cave_name(), GameState.sect_rank_name(),
		GameState.lingshi, GameState.herbs, GameState.beast_cores, GameState.soul_crystals,
	]
	_body.add_child(UiKit.label(res_txt, 15, UiKit.CINNABAR))

	# 1. 洞府开辟 / 聚灵阵 / 炼丹炉 三联卡
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	_body.add_child(row1)

	var cave_desc := "尚未开辟专属洞府。\n开辟后解锁聚灵阵、四方灵田与炼丹神炉！" if GameState.cave_level == 0 else (
		"当前：%s（%d/5 阶）\n修炼基底 +%d%% · 灵田加速 +%d%%" % [
			GameState.cave_name(), GameState.cave_level, GameState.cave_level * 10, GameState.cave_level * 15
		])
	var cave_btn_txt := ("开辟洞府 (%d灵石)" % GameState.cave_upgrade_cost()) if GameState.cave_level == 0 else (
		"已臻圆满" if GameState.cave_level >= 5 else ("升阶洞府 (%d灵石)" % GameState.cave_upgrade_cost()))
	row1.add_child(_facility_card("一、洞府品阶", cave_desc, cave_btn_txt, GameState.cave_level >= 5, func():
		var r := GameState.open_or_upgrade_cave()
		if not r["ok"]:
			GameState.say(str(r["msg"]), Color(1.0, 0.55, 0.42))
		_refresh()
	))

	var arr_cost := 55 + GameState.cave_array_lv * 65
	var arr_desc := "当前：%d / 5 阶聚灵阵\n心法运功修炼额外 +%d%%" % [GameState.cave_array_lv, GameState.cave_array_lv * 25]
	var arr_btn := "已达五阶" if GameState.cave_array_lv >= 5 else ("升级聚灵阵 (%d灵石)" % arr_cost)
	row1.add_child(_facility_card("二、聚灵大阵", arr_desc, arr_btn, GameState.cave_level == 0 or GameState.cave_array_lv >= 5, func():
		var r := GameState.upgrade_cave_array()
		if not r["ok"]:
			GameState.say(str(r["msg"]), Color(1.0, 0.55, 0.42))
		_refresh()
	))

	var fur_cost := 50 + GameState.cave_furnace_lv * 60
	var fur_desc := "当前：%d / 5 阶炼丹炉\n炼丹双倍成丹暴击率 +%d%%" % [GameState.cave_furnace_lv, GameState.cave_furnace_lv * 12]
	var fur_btn := "已达五阶" if GameState.cave_furnace_lv >= 5 else ("升阶丹炉 (%d灵石)" % fur_cost)
	row1.add_child(_facility_card("三、紫金丹炉", fur_desc, fur_btn, GameState.cave_level == 0 or GameState.cave_furnace_lv >= 5, func():
		var r := GameState.upgrade_cave_furnace()
		if not r["ok"]:
			GameState.say(str(r["msg"]), Color(1.0, 0.55, 0.42))
		_refresh()
	))

	# 2. 四方灵田种植区
	_body.add_child(UiKit.label("四方灵田（外出历练与离线皆自动生长，打坐运功 1.5 倍催熟）", 16, UiKit.INK))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	GameState._ensure_plots()
	for i in GameState.cave_plots.size():
		grid.add_child(_plot_card(i, GameState.cave_plots[i]))

	# 3. 丹炉炼丹与妖丹祭炼本命法宝
	_body.add_child(UiKit.label("洞府炼丹与本命法宝祭炼（渡劫护心丹可于雷劫减伤 55%，妖丹祭炼可升级武器光环！）", 16, UiKit.INK))
	var alch_row := HBoxContainer.new()
	alch_row.add_theme_constant_override("separation", 8)
	alch_row.add_child(UiKit.button("回元丹 (草×2)", func(): _craft("huiyuan"), 136))
	alch_row.add_child(UiKit.button("聚气丹 (草×3)", func(): _craft("juqi"), 136))
	alch_row.add_child(UiKit.button("固魂丹 (草×3+15石)", func(): _craft("guhun"), 160))
	alch_row.add_child(UiKit.button("渡劫护心丹 (草×4+1妖丹)", func(): _craft("dujie"), 198))
	alch_row.add_child(UiKit.button("噬魂血丹 (魂晶×2)", func(): _craft("blood_pill"), 154))
	_body.add_child(alch_row)

	# 本命法宝祭炼行
	var tr_id := GameState.equipped_treasure
	var tr_row := HBoxContainer.new()
	tr_row.add_theme_constant_override("separation", 12)
	if tr_id != "" and CodexData.TREASURES.has(tr_id):
		var lv := int(GameState.treasure_refine.get(tr_id, 0))
		var need_cores := 1 + int(lv / 2)
		tr_row.add_child(UiKit.label("当前本命法宝：%s（+%d / +5）" % [GameState.treasure_label(), lv], 15, UiKit.INK))
		var rbtn := UiKit.button("妖丹祭炼升阶（耗妖丹 ×%d）" % need_cores, func():
			var res := GameState.refine_treasure_with_core(tr_id)
			if not res["ok"]:
				GameState.say(str(res["msg"]), Color(1.0, 0.55, 0.42))
			elif region_ref and region_ref.player and region_ref.player.has_method("apply_treasure_visuals"):
				region_ref.player.apply_treasure_visuals()
			_refresh()
		, 220)
		rbtn.disabled = lv >= 5
		tr_row.add_child(rbtn)
	else:
		tr_row.add_child(UiKit.label("尚未佩戴宝器 —— 探索奇遇、击杀妖兽或坊市淘得宝器后可在此祭炼激活法宝光环！", 14, UiKit.INK_MUTED))
	_body.add_child(tr_row)


func _craft(recipe: String) -> void:
	var res := GameState.craft_pill(recipe)
	if not res["ok"]:
		GameState.say(str(res["msg"]), Color(1.0, 0.55, 0.42))
	_refresh()


func _facility_card(title: String, desc: String, btn_text: String, disabled: bool, cb: Callable) -> PanelContainer:
	var c := PanelContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiKit.PAPER_INNER
	sb.border_color = UiKit.BRONZE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	c.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	v.add_child(UiKit.label(title, 16, UiKit.INK))
	var d := UiKit.label(desc, 13, UiKit.INK_MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	var b := UiKit.button(btn_text, cb, 180)
	b.disabled = disabled
	v.add_child(b)
	return c


func _plot_card(idx: int, plot: Dictionary) -> PanelContainer:
	var c := PanelContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiKit.PAPER_INNER
	sb.border_color = UiKit.BRONZE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	c.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)

	var cid := str(plot.get("crop", ""))
	if GameState.cave_level == 0:
		v.add_child(UiKit.label("%d 号灵田（开辟洞府后解锁）" % (idx + 1), 14, UiKit.INK_MUTED))
		return c
	if cid == "" or not GameState.CROP_DEFS.has(cid):
		v.add_child(UiKit.label("%d 号灵田 · 空闲可播种" % (idx + 1), 14, UiKit.INK))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		for crop_id in ["spirit_herb", "jade_lotus", "blood_flower"]:
			var cd: Dictionary = GameState.CROP_DEFS[crop_id]
			var b := UiKit.button("%s(%d石)" % [str(cd["name"]).left(4), int(cd["cost"])], func():
				var r := GameState.plant_crop(idx, crop_id)
				if not r["ok"]:
					GameState.say(str(r["msg"]), Color(1.0, 0.55, 0.42))
				_refresh()
			, 118)
			b.custom_minimum_size.y = 32
			row.add_child(b)
		v.add_child(row)
	else:
		var cd: Dictionary = GameState.CROP_DEFS[cid]
		var prog := float(plot.get("progress", 0.0))
		var need := float(plot.get("grow_sec", 60.0))
		var pct := clampf(prog / maxf(1.0, need), 0.0, 1.0)
		var ready := pct >= 0.999
		v.add_child(UiKit.label("%d 号灵田 · %s（%s）" % [idx + 1, str(cd["name"]), "已成熟！" if ready else ("%d%%" % int(pct * 100))], 14, UiKit.JADE if ready else UiKit.INK))
		var pb := UiKit.bar(UiKit.JADE_GLOW if ready else UiKit.GOLD, 340, 10)
		pb.value = pct
		v.add_child(pb)
		var hb := UiKit.button("🌿 收获（%s）" % str(cd["desc"]), func():
			var r := GameState.harvest_plot(idx)
			if not r["ok"]:
				GameState.say(str(r["msg"]), Color(1.0, 0.55, 0.42))
			_refresh()
		, 240)
		hb.disabled = not ready
		hb.custom_minimum_size.y = 32
		v.add_child(hb)
	return c
