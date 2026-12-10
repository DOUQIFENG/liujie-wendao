extends Node3D
## 六界云海沙盘（策划案 7.3）：御剑自由飞行，俯瞰六界 7 座悬空浮岛；
## 靠近浮岛按 F 俯冲降落，亦可点击右侧【六界导引】自动御剑飞渡并降落（兼容手机触控）。

const REGION := "res://scenes/region.tscn"

var rig: CameraRig
var flyer: Node3D
var model: Node3D
var anim: ProcAnim
var touch: TouchControls
var islands: Array = []
var prompt: Label
var _help: Control
var vel := Vector3.ZERO
var _diving := false
var _near = null
var _auto_target = null  # 自动御剑寻路目标浮岛
var _barrier_cd := 0.0
var _toast_lbl: Label


func _ready() -> void:
	var built := SkyWorld.build(self)
	islands = built["islands"]
	flyer = Node3D.new()
	add_child(flyer)
	model = ModelLib.spawn("demon_cultivator" if GameState.demonic else "cultivator_sword")
	flyer.add_child(model)
	anim = ProcAnim.new()
	flyer.add_child(anim)
	anim.setup(model)
	anim.pose = "fly"
	var sword := ModelLib.spawn("demon_blade" if GameState.demonic else "flying_sword")
	flyer.add_child(sword)
	sword.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 1.8), Vector3(0, 0.05, -0.3))
	var trail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.08, 0.02, 3.4)
	trail.mesh = tm
	trail.material_override = Fx.glow_mat(Color(0.6, 0.9, 1.0, 0.5) if not GameState.demonic else Color(0.7, 0.3, 1.0, 0.5))
	trail.position = Vector3(0, 0.05, -2.4)
	flyer.add_child(trail)
	var from: String = str(Router.payload.get("from", GameState.current_region))
	var start := Vector3(-158, 38, 22)
	var look_yaw := PI
	for it in islands:
		if it["def"]["id"] == from:
			var ipos: Vector3 = it["node"].position
			start = ipos + Vector3(-28, 30, 64)
			var to_isl := ipos + Vector3(24, 0, -30) - start
			look_yaw = atan2(to_isl.x, to_isl.z)
	flyer.position = start
	flyer.rotation.y = look_yaw
	rig = CameraRig.new()
	rig.distance = 9.0
	rig.height = 2.0
	add_child(rig)
	rig.follow = flyer
	rig.snap_behind(flyer)
	_build_ui()
	touch = TouchControls.new()
	touch.mode = "cloud"
	add_child(touch)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if TouchControls.enabled else Input.MOUSE_MODE_CAPTURED
	var am := get_node_or_null("/root/AudioMgr")
	if am and am.has_method("set_region_bgm"):
		am.set_region_bgm("cloud_sea", false)
	Debug.on_cloud_sea_ready(self)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	layer.add_child(root)

	# 左上：六界云海玉牌（显示境界与破界令牌）
	var hdr_card := UiKit.hud_card(UiKit.GOLD, 10, 14, 10)
	hdr_card.position = Vector2(20, 16)
	root.add_child(hdr_card)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hdr_card.add_child(hbox)
	hbox.add_child(UiKit.seal_badge("云", UiKit.CINNABAR, 42))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	hbox.add_child(hv)
	hv.add_child(UiKit.title_label("六界云海", 32, UiKit.IVORY))
	var pass_cnt := GameState.realm_passes.size()
	var sub_txt := "%s · 已持破界令 %d 枚 · 高阶界域需境界或破界令方可降落" % [GameState.display_realm(), pass_cnt]
	hv.add_child(UiKit.label(sub_txt, 12, Color(0.84, 0.90, 0.95), false))

	var help_card := UiKit.hud_card(Color(0.65, 0.56, 0.38, 0.35), 6, 10, 5, Color(0.04, 0.05, 0.09, 0.65))
	help_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_card.offset_left = 20.0
	help_card.offset_top = -46.0
	help_card.offset_bottom = -14.0
	help_card.add_child(UiKit.label("WASD 飞行  鼠标 转向  Space 上升  Ctrl 下降  Shift 疾飞  F 俯冲降落  Esc 释放鼠标点击右侧六界导引", 12, Color(0.92, 0.90, 0.84), false))
	root.add_child(help_card)
	_help = help_card

	prompt = UiKit.label("", 22, UiKit.GOLD_BRIGHT, true)
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.position = Vector2(-380, 136)
	prompt.custom_minimum_size = Vector2(760, 0)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt)

	_toast_lbl = UiKit.label("", 17, Color(1.0, 0.72, 0.48), true)
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -380.0
	_toast_lbl.offset_top = 86.0
	_toast_lbl.offset_right = 380.0
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_toast_lbl)

	# 右上：六界导引玉匣（明确标示已开放 / 🔒结界封锁及破界条件）
	var nav_card := UiKit.hud_card(UiKit.GOLD, 10, 12, 10)
	nav_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	nav_card.offset_left = -316.0
	nav_card.offset_top = 16.0
	nav_card.offset_right = -18.0
	root.add_child(nav_card)

	var nav := VBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	nav_card.add_child(nav)
	var nhdr := UiKit.title_label("六界导引", 24, UiKit.GOLD_BRIGHT)
	nhdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(nhdr)
	nav.add_child(UiKit.divider(UiKit.GOLD_DIM, 1.0))
	for it in islands:
		var dd: Dictionary = it["def"]
		var rid := str(dd["id"])
		var gate: Dictionary = GameState.can_enter_region(rid)
		var unlocked := bool(gate["ok"])
		var entry = it
		var label_txt := ("✦ %s · %s" % [dd["realm"], dd["name"]]) if unlocked else ("🔒 %s · %s（%s）" % [dd["realm"], dd["name"], gate["short"]])
		var accent := UiKit.realm_color(str(dd["realm"])) if unlocked else Color(0.76, 0.36, 0.34)
		var btn := UiKit.hud_btn(label_txt, func():
			var chk: Dictionary = GameState.can_enter_region(rid)
			if not bool(chk["ok"]):
				_show_toast("🔒 结界阻挡：" + str(chk["reason"]))
				GameState.say(str(chk["reason"]), Color(1.0, 0.56, 0.40))
				return
			_auto_target = entry
			_show_toast("御剑飞往【%s·%s】……" % [dd["realm"], dd["name"]], Color(0.66, 0.94, 1.0))
			GameState.say("御剑飞往【%s·%s】……" % [dd["realm"], dd["name"]], Color(0.7, 0.92, 1.0)), accent, 274, 34)
		nav.add_child(btn)


func _show_toast(msg: String, col := Color(1.0, 0.72, 0.48)) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_lbl.add_theme_color_override("font_color", col)
	_toast_lbl.modulate.a = 1.0
	var tw := _toast_lbl.create_tween()
	tw.tween_interval(3.4)
	tw.tween_property(_toast_lbl, "modulate:a", 0.0, 0.8)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not TouchControls.enabled:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("menu"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if _help:
		_help.visible = not TouchControls.enabled
	_barrier_cd = maxf(0.0, _barrier_cd - delta)
	for it in islands:
		var rn: Node3D = it.get("ring", null)
		if rn != null and is_instance_valid(rn) and rn.is_visible_in_tree():
			rn.rotate_y(0.45 * delta)
	if _diving:
		return
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if TouchControls.move_vec.length() > v.length():
		v = TouchControls.move_vec
	var manual_y := 0.0
	if TouchControls.action_pressed("jump"):
		manual_y += 1.0
	if TouchControls.action_pressed("descend"):
		manual_y -= 1.0
	if v.length() > 0.15 or absf(manual_y) > 0.1:
		_auto_target = null

	var dir := Vector3.ZERO
	var speed := 85.0 if TouchControls.action_pressed("dodge") else 36.0
	if _auto_target != null:
		var goal: Vector3 = _auto_target["node"].position + Vector3(0, 20, 0)
		var to := goal - flyer.position
		if to.length() < 24.0:
			var id: String = _auto_target["def"]["id"]
			_auto_target = null
			dive(id)
			return
		dir = to.normalized()
		speed = 92.0
		rig.yaw = lerp_angle(rig.yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-3.5 * delta))
	else:
		dir = rig.flat_basis() * Vector3(v.x, 0, v.y)
		dir.y += manual_y

	vel = vel.lerp(dir.normalized() * speed if dir.length() > 0.05 else Vector3.ZERO, 1.0 - exp(-3.2 * delta))
	flyer.position += vel * delta
	flyer.position.y = clampf(flyer.position.y, 4.0, 210.0)
	flyer.position.x = clampf(flyer.position.x, -950.0, 950.0)
	flyer.position.z = clampf(flyer.position.z, -950.0, 950.0)
	var flat := Vector3(vel.x, 0, vel.z)
	if flat.length() > 1.0:
		var want := atan2(flat.x, flat.z)
		flyer.rotation.y = lerp_angle(flyer.rotation.y, want, 1.0 - exp(-5.0 * delta))
	var bank := clampf(-v.x * 0.35, -0.35, 0.35)
	model.rotation.z = lerpf(model.rotation.z, bank, 1.0 - exp(-4.0 * delta))
	_check_islands()


func _check_islands() -> void:
	_near = null
	var best := INF
	for it in islands:
		var d := flyer.position.distance_to(it["node"].position)
		var r: float = float(it["def"]["scale"]) * 10.5 + 26.0
		if d < r and d < best:
			best = d
			_near = it
	if _near == null:
		prompt.text = ""
		if touch:
			touch.set_interact_prompt("")
		return
	var dd: Dictionary = _near["def"]
	var rid := str(dd["id"])
	var gate: Dictionary = GameState.can_enter_region(rid)
	if not bool(gate["ok"]):
		prompt.text = "🔒 【%s】%s —— 结界封锁（%s）" % [dd["realm"], dd["name"], gate["short"]]
		prompt.add_theme_color_override("font_color", Color(1.0, 0.68, 0.46))
		if touch:
			touch.set_interact_prompt("")
		# 撞上结界光罩时柔和弹回，并提示破界条件
		var dome_r := float(dd["scale"]) * 8.2
		var off := flyer.position - (_near["node"] as Node3D).position
		if off.length() < dome_r:
			var push_dir := off.normalized() if off.length() > 0.1 else Vector3.UP
			flyer.position = (_near["node"] as Node3D).position + push_dir * (dome_r + 1.5)
			vel = push_dir * 18.0
			if _barrier_cd <= 0.0:
				_barrier_cd = 2.5
				Fx.ring(flyer.position, Color(1.0, 0.52, 0.34), 6.0, 0.6)
				_show_toast("🔒 结界弹回：" + str(gate["reason"]))
				GameState.say(str(gate["reason"]), Color(1.0, 0.56, 0.40))
	else:
		var msg := "F 俯冲降落 · 【%s】%s" % [dd["realm"], dd["name"]]
		prompt.text = "" if TouchControls.enabled else msg
		prompt.add_theme_color_override("font_color", UiKit.GOLD_BRIGHT)
		if touch:
			touch.set_interact_prompt(msg)
		if TouchControls.action_just_pressed("interact"):
			dive(rid)


func dive(region_id: String) -> void:
	if _diving:
		return
	var gate: Dictionary = GameState.can_enter_region(region_id)
	if not bool(gate["ok"]):
		_show_toast("🔒 无法降落：" + str(gate["reason"]))
		GameState.say(str(gate["reason"]), Color(1.0, 0.56, 0.40))
		return
	_diving = true
	var target := flyer.position
	for it in islands:
		if it["def"]["id"] == region_id:
			target = it["node"].position
	var tw := create_tween()
	tw.tween_property(flyer, "position", target + Vector3(0, -6, 0), 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	get_tree().create_timer(0.6).timeout.connect(func(): Router.go(REGION, {"region": region_id, "arrive": true}))
