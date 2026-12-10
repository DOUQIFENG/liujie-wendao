class_name WorldMapPanel
extends Control
## 1200m × 1200m 交互式国风水墨大地图：实时地形渲染、NPC/Boss/妖兽/秘境/法台/奇遇标点、点击设标与一键自动御剑导航！

signal closed

var region_ref: Node
var _canvas: _MapCanvas
var _info_lbl: Label
var _list_box: VBoxContainer
var _selected_pos := Vector3.ZERO
var _selected_name := ""
var _has_selection := false
var _fly_btn: Button
var _pin_btn: Button
var _tp_btn: Button


func open_for(reg: Node) -> void:
	region_ref = reg
	_build_ui()
	visible = true


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.theme()

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.68)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := UiKit.hud_card(UiKit.GOLD, 12, 20, 16, Color(0.06, 0.08, 0.12, 0.96))
	panel.custom_minimum_size = Vector2(1060, 680)
	center.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	panel.add_child(root_v)

	# 顶部标题栏
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var rdef: Dictionary = region_ref.region_def if region_ref and "region_def" in region_ref else {}
	var rname := str(rdef.get("name", "界域全图"))
	var rrealm := str(rdef.get("realm", "六界"))
	var rid := str(region_ref.region_id) if (region_ref and "region_id" in region_ref) else GameState.current_region
	var disc := GameState.region_discovery_counts(rid)
	top.add_child(UiKit.tag_pill(rrealm, UiKit.realm_color(rrealm)))
	top.add_child(UiKit.title_label("%s · 2400m 舆图（探索 %d/%d）" % [rname, disc.x, disc.y], 28, UiKit.GOLD_BRIGHT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(UiKit.label("点击地图任意处可落点导航（支持一键自动御剑飞往）", 13, Color(0.76, 0.84, 0.90)))
	top.add_child(UiKit.hud_btn("关闭(M)", func():
		closed.emit()
		queue_free()
	, UiKit.GOLD, 84, 32))
	root_v.add_child(top)
	root_v.add_child(UiKit.divider(UiKit.GOLD_DIM, 1.0))

	# 主体：左侧 560x560 大地图 + 右侧快速目的地/操作面板
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(body)

	var map_frame := UiKit.hud_card(UiKit.GOLD_DIM, 8, 6, 6, Color(0.03, 0.05, 0.08, 0.95))
	map_frame.custom_minimum_size = Vector2(560, 560)
	body.add_child(map_frame)

	_canvas = _MapCanvas.new()
	_canvas.region_ref = region_ref
	_canvas.custom_minimum_size = Vector2(548, 548)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.point_picked.connect(_on_point_picked)
	map_frame.add_child(_canvas)

	# 右侧边栏
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	body.add_child(side)

	# 图例
	var leg := UiKit.label("图例：▲你  ⚑大型聚落(金)  △野外微景(玉)  ★法台  ◆秘境(紫)  ●NPC(青)  ●首领/妖兽(红/橙)  ◇奇遇/宝箱", 12, Color(0.84, 0.88, 0.92))
	leg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(leg)

	# 选中目标卡片
	var sel_card := UiKit.hud_card(UiKit.GOLD_DIM, 8, 12, 10, Color(0.09, 0.11, 0.16, 0.92))
	side.add_child(sel_card)
	var sel_v := VBoxContainer.new()
	sel_v.add_theme_constant_override("separation", 8)
	sel_card.add_child(sel_v)

	_info_lbl = UiKit.label("未选择目标 —— 请点击左侧地图或下方地标", 14, UiKit.GOLD_BRIGHT)
	_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sel_v.add_child(_info_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	_fly_btn = UiKit.hud_btn("⚡ 自动御剑飞往", _on_auto_fly, Color(0.46, 0.92, 1.0), 134, 34)
	_fly_btn.disabled = true
	btn_row.add_child(_fly_btn)
	_pin_btn = UiKit.hud_btn("📍 设为信标", _on_pin_only, UiKit.GOLD, 102, 34)
	_pin_btn.disabled = true
	btn_row.add_child(_pin_btn)
	_tp_btn = UiKit.hud_btn("✨ 瞬回起点", _on_return_spawn, Color(0.55, 0.96, 0.72), 102, 34)
	btn_row.add_child(_tp_btn)
	sel_v.add_child(btn_row)

	side.add_child(UiKit.label("2400m 子区域 · 悬赏 · 秘境 · 首领 快速导引", 14, UiKit.GOLD_BRIGHT))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_list_box)

	_populate_landmarks()
	if region_ref and "waypoint_active" in region_ref and bool(region_ref.waypoint_active):
		_on_point_picked(region_ref.waypoint_pos, str(region_ref.waypoint_label))


func _populate_landmarks() -> void:
	if region_ref == null:
		return
	var entries: Array = []
	var rid := str(region_ref.region_id) if "region_id" in region_ref else GameState.current_region
	# 突发动态事件
	if "active_event_title" in region_ref and str(region_ref.active_event_title) != "" and is_instance_valid(region_ref.active_event_beam):
		entries.append({"name": "⚡ " + str(region_ref.active_event_title), "pos": region_ref.active_event_pos, "col": Color(1.0, 0.56, 0.36)})
	# 2400m 五大子区域地标
	if "pois" in region_ref:
		for p in region_ref.pois:
			var found := GameState.is_poi_discovered(rid, str(p["id"]))
			var tag := "⚑ " if found else "⚑ [未探] "
			entries.append({"name": tag + str(p["name"]), "pos": p["pos"], "col": UiKit.GOLD_BRIGHT if found else Color(0.95, 0.78, 0.45)})
	# 悬赏榜
	if "bounty_board_pos" in region_ref and (region_ref.bounty_board_pos as Vector3).length_squared() > 1.0:
		entries.append({"name": "📜 六界悬赏榜（接取委托）", "pos": region_ref.bounty_board_pos, "col": Color(1.0, 0.90, 0.48)})
	# 法台
	if "altar_pos" in region_ref:
		var ap: Vector3 = region_ref.altar_pos
		entries.append({"name": "★ 突破渡劫法台", "pos": ap, "col": Color(1.0, 0.88, 0.42)})
	# 秘境入口
	if "secret_realm_pos" in region_ref and region_ref.secret_realm_pos is Vector3 and (region_ref.secret_realm_pos as Vector3).length_squared() > 1.0:
		entries.append({"name": "◆ 上古秘境试炼阵", "pos": region_ref.secret_realm_pos, "col": Color(0.84, 0.56, 1.0)})
	# Bosses & Beasts
	if "enemies" in region_ref:
		for e in region_ref.enemies:
			if is_instance_valid(e) and e.is_alive():
				var is_boss := bool(e.get_meta("boss", false)) or bool(e.get_meta("is_boss", false))
				var is_beast := bool(e.get_meta("is_beast", false))
				if is_boss:
					entries.append({"name": "☠ 首领 · " + e.display_name, "pos": e.global_position, "col": Color(1.0, 0.42, 0.42)})
				elif is_beast:
					entries.append({"name": "🐺 妖兽 · " + e.display_name, "pos": e.global_position, "col": Color(1.0, 0.72, 0.36)})
	# NPCs
	if "npcs" in region_ref:
		for n in region_ref.npcs:
			if is_instance_valid(n.get("node")):
				entries.append({"name": "● " + str(n["name"]), "pos": (n["node"] as Node3D).global_position, "col": Color(0.48, 0.92, 0.95)})

	var ppos: Vector3 = region_ref.player.global_position if (region_ref.player and is_instance_valid(region_ref.player)) else Vector3.ZERO
	for item in entries:
		var ipos: Vector3 = item["pos"]
		var dist := int(Vector2(ipos.x - ppos.x, ipos.z - ppos.z).length())
		var txt := "%s  (%dm)" % [str(item["name"]), dist]
		var b := UiKit.hud_btn(txt, func():
			_on_point_picked(ipos, str(item["name"]))
		, item["col"], 360, 32)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list_box.add_child(b)


func _on_point_picked(world_pos: Vector3, label: String) -> void:
	_selected_pos = world_pos
	_selected_name = label
	_has_selection = true
	var ppos: Vector3 = region_ref.player.global_position if (region_ref and region_ref.player) else Vector3.ZERO
	var dist := int(Vector2(world_pos.x - ppos.x, world_pos.z - ppos.z).length())
	_info_lbl.text = "目标：%s\n坐标 (%d, %d) · 直线距离 %d 米" % [label, int(world_pos.x), int(world_pos.z), dist]
	_fly_btn.disabled = false
	_pin_btn.disabled = false
	if _canvas:
		_canvas.selected_pos = world_pos
		_canvas.has_selected = true
		_canvas.queue_redraw()


func _on_auto_fly() -> void:
	if not _has_selection or region_ref == null:
		return
	if region_ref.has_method("start_auto_flight_to"):
		region_ref.start_auto_flight_to(_selected_pos, _selected_name)
	closed.emit()
	queue_free()


func _on_pin_only() -> void:
	if not _has_selection or region_ref == null:
		return
	if region_ref.has_method("set_waypoint"):
		region_ref.set_waypoint(_selected_pos, _selected_name)
	closed.emit()
	queue_free()


func _on_return_spawn() -> void:
	if region_ref == null or region_ref.player == null:
		return
	var sp: Vector2 = region_ref.region_def["spawn"]
	var y: float = region_ref.ground_y(sp.x, sp.y)
	region_ref.player.stop_flight()
	region_ref.player.global_position = Vector3(sp.x, y + 0.5, sp.y)
	region_ref.player.velocity = Vector3.ZERO
	GameState.say("缩地成寸，已瞬间返回【%s】入口！" % str(region_ref.region_def["name"]), Color(0.58, 0.96, 0.72))
	closed.emit()
	queue_free()


class _MapCanvas extends Control:
	signal point_picked(world_pos: Vector3, label: String)

	var region_ref: Node
	var _tex: ImageTexture
	var selected_pos := Vector3.ZERO
	var has_selected := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_build_terrain_texture()

	func _build_terrain_texture() -> void:
		if region_ref == null or not ("region_def" in region_ref):
			return
		var rdef: Dictionary = region_ref.region_def
		var n := 120
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		var g_arr: Array = rdef.get("grass", [Color(0.3, 0.55, 0.3), Color(0.25, 0.48, 0.28)])
		var grass_c: Color = g_arr[0]
		var rock_c: Color = rdef.get("rock", Color(0.45, 0.45, 0.5))
		var water_c: Color = rdef.get("water_deep", Color(0.14, 0.36, 0.52))
		var style := str(rdef.get("terrain_style", "mountain_sect"))
		var half := TerrainGen.HALF
		for py in n:
			var wz := lerpf(-half, half, float(py) / float(n - 1))
			for px in n:
				var wx := lerpf(-half, half, float(px) / float(n - 1))
				var h: float = region_ref.ground_y(wx, wz)
				var c := grass_c
				if style == "styx_divide" and h < 0.0:
					c = water_c
				elif style == "volcanic_fortress" and h < 1.2:
					c = Color(0.86, 0.28, 0.12)
				elif style == "cloud_palace" and h < -2.0:
					c = Color(0.82, 0.86, 0.92)
				elif style == "cosmic_sanctuary" and h < -2.0:
					c = Color(0.10, 0.08, 0.22)
				else:
					var t := clampf((h + 5.0) / 48.0, 0.0, 1.0)
					c = grass_c.lerp(rock_c, t * 0.72)
					if h > 28.0:
						c = c.lightened(0.18)
				# 等高微纹理
				if int(floor(h / 7.0)) % 2 == 0:
					c = c.darkened(0.06)
				# 略微宣纸暗调以突显发光标点
				c = c.lerp(Color(0.10, 0.12, 0.16), 0.34)
				img.set_pixel(px, py, c)
		_tex = ImageTexture.create_from_image(img)

	func _world_to_px(w: Vector3) -> Vector2:
		var half := TerrainGen.HALF
		var u := (w.x + half) / (half * 2.0)
		var v := (w.z + half) / (half * 2.0)
		return Vector2(clampf(u, 0.02, 0.98) * size.x, clampf(v, 0.02, 0.98) * size.y)

	func _px_to_world(p: Vector2) -> Vector3:
		var half := TerrainGen.HALF
		var wx := lerpf(-half, half, clampf(p.x / maxf(1.0, size.x), 0.0, 1.0))
		var wz := lerpf(-half, half, clampf(p.y / maxf(1.0, size.y), 0.0, 1.0))
		var wy: float = region_ref.ground_y(wx, wz) if (region_ref and region_ref.has_method("ground_y")) else 0.0
		return Vector3(wx, wy, wz)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if region_ref:
				if "pois" in region_ref:
					for p in region_ref.pois:
						var pt := _world_to_px(p["pos"])
						if pt.distance_to(event.position) <= 13.0:
							point_picked.emit(p["pos"], "⚑ " + str(p["name"]))
							return
				if "scenic_spots" in region_ref:
					for sp in region_ref.scenic_spots:
						var pt := _world_to_px(sp["pos"])
						if pt.distance_to(event.position) <= 12.0:
							point_picked.emit(sp["pos"], "△ " + str(sp["name"]))
							return
			var wp := _px_to_world(event.position)
			point_picked.emit(wp, "自选落点 (%d, %d)" % [int(wp.x), int(wp.z)])

	func _draw() -> void:
		if _tex:
			draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
		# 网格线与东南西北标识
		var gc := Color(0.86, 0.72, 0.42, 0.18)
		for i in range(1, 4):
			var f := float(i) / 4.0
			draw_line(Vector2(size.x * f, 0), Vector2(size.x * f, size.y), gc, 1.0)
			draw_line(Vector2(0, size.y * f), Vector2(size.x, size.y * f), gc, 1.0)
		var font := UiKit.body_font()
		draw_string(font, Vector2(size.x * 0.5 - 7, 18), "北", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.GOLD_BRIGHT)
		draw_string(font, Vector2(size.x * 0.5 - 7, size.y - 6), "南", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.GOLD_DIM)
		draw_string(font, Vector2(6, size.y * 0.5 + 5), "西", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.GOLD_DIM)
		draw_string(font, Vector2(size.x - 20, size.y * 0.5 + 5), "东", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.GOLD_DIM)

		if region_ref == null:
			return
		# 24 处野外微型景观聚点（亭台/古像/剑冢/农舍/灵泉/营寨，淡玉三角标）
		if "scenic_spots" in region_ref:
			for sp in region_ref.scenic_spots:
				var pt := _world_to_px(sp["pos"])
				var tri := PackedVector2Array([pt + Vector2(0, -4.0), pt + Vector2(3.6, 3.0), pt + Vector2(-3.6, 3.0)])
				draw_colored_polygon(tri, Color(0.66, 0.90, 0.68, 0.82))
		# 奇遇点（翠金小菱形）
		if "opportunities" in region_ref:
			for op in region_ref.opportunities:
				if not op.get("used", false) and is_instance_valid(op.get("node")):
					var pt := _world_to_px((op["node"] as Node3D).global_position)
					var dm := PackedVector2Array([pt + Vector2(0, -3.5), pt + Vector2(3.5, 0), pt + Vector2(0, 3.5), pt + Vector2(-3.5, 0)])
					draw_colored_polygon(dm, Color(0.44, 0.96, 0.84, 0.90))
		# 野外宝箱 / 灵矿 / 悟道碑（浅金小点）
		if "world_treasures" in region_ref:
			for wt in region_ref.world_treasures:
				if not wt.get("used", false):
					var pt := _world_to_px(wt["pos"])
					var wc := Color(0.38, 0.94, 0.90) if str(wt["kind"]) == "vein" else (Color(1.0, 0.86, 0.35) if str(wt["kind"]) == "chest" else Color(0.88, 0.78, 1.0))
					draw_rect(Rect2(pt - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), wc)
		# 敌人 / 妖兽 / Boss
		if "enemies" in region_ref:
			for e in region_ref.enemies:
				if is_instance_valid(e) and e.is_alive():
					var pt := _world_to_px(e.global_position)
					if bool(e.get_meta("boss", false)) or bool(e.get_meta("is_boss", false)):
						draw_circle(pt, 6.5, Color(1.0, 0.25, 0.25))
						draw_arc(pt, 8.5, 0, TAU, 16, Color(1.0, 0.7, 0.3), 1.5)
					elif bool(e.get_meta("is_beast", false)):
						draw_circle(pt, 4.0, Color(1.0, 0.68, 0.28))
					else:
						draw_circle(pt, 3.0, Color(0.95, 0.42, 0.42, 0.8))
		# NPCs
		if "npcs" in region_ref:
			for n in region_ref.npcs:
				if is_instance_valid(n.get("node")):
					var pt := _world_to_px((n["node"] as Node3D).global_position)
					draw_circle(pt, 4.2, Color(0.36, 0.90, 0.98))
		# 2400m 五大子区域地标（醒目金旗与聚落名）
		if "pois" in region_ref:
			var rid := str(region_ref.region_id) if "region_id" in region_ref else GameState.current_region
			for p in region_ref.pois:
				var pt := _world_to_px(p["pos"])
				var found := GameState.is_poi_discovered(rid, str(p["id"]))
				var col := UiKit.GOLD_BRIGHT if found else Color(0.96, 0.76, 0.44, 0.85)
				draw_rect(Rect2(pt - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), col)
				draw_rect(Rect2(pt - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), Color(0.08, 0.06, 0.04), false, 1.5)
				var short_name := str(p["name"]).split("·")[-1]
				draw_string(font, pt + Vector2(8, 4), short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		# 突破法台
		if "altar_pos" in region_ref:
			var ap := _world_to_px(region_ref.altar_pos)
			draw_circle(ap, 6.0, Color(1.0, 0.88, 0.36))
			draw_string(font, ap + Vector2(8, 4), "渡劫法台", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiKit.GOLD_BRIGHT)
		# 上古秘境阵
		if "secret_realm_pos" in region_ref and region_ref.secret_realm_pos is Vector3 and (region_ref.secret_realm_pos as Vector3).length_squared() > 1.0:
			var sp := _world_to_px(region_ref.secret_realm_pos)
			var sq := PackedVector2Array([sp + Vector2(0, -7), sp + Vector2(7, 0), sp + Vector2(0, 7), sp + Vector2(-7, 0)])
			draw_colored_polygon(sq, Color(0.84, 0.48, 1.0))
			draw_string(font, sp + Vector2(9, 4), "上古秘境", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.92, 0.72, 1.0))
		# 突发动态江湖事件信号
		if "active_event_title" in region_ref and str(region_ref.active_event_title) != "" and is_instance_valid(region_ref.active_event_beam):
			var ep := _world_to_px(region_ref.active_event_pos)
			draw_arc(ep, 11.0, 0, TAU, 20, Color(1.0, 0.42, 0.32), 2.2, true)
			draw_circle(ep, 4.5, Color(1.0, 0.86, 0.36))
			draw_string(font, ep + Vector2(12, 4), "⚡江湖事件", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.68, 0.40))
		# 已有导航信标或新选中目标
		var player_px := Vector2.ZERO
		if region_ref.player and is_instance_valid(region_ref.player):
			player_px = _world_to_px(region_ref.player.global_position)
		if has_selected:
			var tp := _world_to_px(selected_pos)
			if player_px != Vector2.ZERO:
				draw_line(player_px, tp, Color(1.0, 0.88, 0.42, 0.78), 2.0, true)
			draw_arc(tp, 10.0, 0, TAU, 24, UiKit.GOLD_BRIGHT, 2.2, true)
			draw_circle(tp, 3.5, UiKit.GOLD_BRIGHT)
		# 玩家位置与朝向箭矢
		if player_px != Vector2.ZERO:
			var yaw: float = region_ref.player._yaw
			var fwd := Vector2(sin(yaw), cos(yaw)).normalized()
			var rgt := Vector2(-fwd.y, fwd.x)
			var tri := PackedVector2Array([player_px + fwd * 9.0, player_px - fwd * 5.0 - rgt * 5.5, player_px - fwd * 5.0 + rgt * 5.5])
			draw_colored_polygon(tri, Color(1.0, 1.0, 1.0))
			draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), UiKit.CINNABAR, 1.5)
