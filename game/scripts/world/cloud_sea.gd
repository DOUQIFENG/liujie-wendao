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
var _help: Label
var vel := Vector3.ZERO
var _diving := false
var _near = null
var _auto_target = null  # 自动御剑寻路目标浮岛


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
	Debug.on_cloud_sea_ready(self)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	layer.add_child(root)
	var title := UiKit.title_label("六界云海", 44, Color(1, 0.97, 0.9))
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.15, 0.75))
	title.position = Vector2(28, 18)
	root.add_child(title)
	_help = UiKit.label("WASD 飞行  鼠标 转向  Space 上升  Ctrl 下降  Shift 疾飞  F 降落  Esc 释放鼠标点击右侧六界导引", 14, Color(1, 1, 1), true)
	_help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_help.position = Vector2(28, -42)
	root.add_child(_help)
	prompt = UiKit.label("", 26, Color(1, 0.95, 0.75), true)
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.position = Vector2(-320, 140)
	prompt.custom_minimum_size = Vector2(640, 0)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt)

	# 右上：六界导引（支持鼠标/触屏一键御剑飞往任意界域浮岛）
	var nav := VBoxContainer.new()
	nav.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	nav.offset_left = -224.0
	nav.offset_top = 18.0
	nav.offset_right = -20.0
	nav.offset_bottom = 390.0
	nav.add_theme_constant_override("separation", 6)
	root.add_child(nav)
	var nhdr := UiKit.label("六界导引（点击飞往）", 15, Color(1.0, 0.93, 0.72), true)
	nhdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	nav.add_child(nhdr)
	for it in islands:
		var dd: Dictionary = it["def"]
		var entry = it
		var label_txt := "%s · %s" % [dd["realm"], dd["name"]]
		var btn := Button.new()
		btn.text = label_txt
		btn.custom_minimum_size = Vector2(196, 36)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_color_override("font_color", Color(0.98, 0.97, 0.94))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.55))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.09, 0.14, 0.72)
		sb.border_color = (dd.get("tint", Color.WHITE) as Color).lightened(0.2)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		var sbh := sb.duplicate()
		sbh.bg_color = Color(0.16, 0.18, 0.28, 0.88)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sbh)
		btn.add_theme_stylebox_override("pressed", sbh)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var go_cb := func():
			_auto_target = entry
			GameState.say("御剑飞往【%s·%s】……" % [dd["realm"], dd["name"]], Color(0.7, 0.92, 1.0))
		btn.pressed.connect(go_cb)
		nav.add_child(btn)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not TouchControls.enabled:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("menu"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if _help:
		_help.visible = not TouchControls.enabled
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
		var r: float = it["def"]["scale"] * 10.5 + 26.0
		if d < r and d < best:
			best = d
			_near = it
	if _near == null:
		prompt.text = ""
		if touch:
			touch.set_interact_prompt("")
		return
	var dd: Dictionary = _near["def"]
	if dd["locked"] != "":
		prompt.text = "%s —— %s" % [dd["name"], dd["locked"]]
		if touch:
			touch.set_interact_prompt("")
	else:
		var msg := "F 俯冲降落 · 【%s】%s" % [dd["realm"], dd["name"]]
		prompt.text = "" if TouchControls.enabled else msg
		if touch:
			touch.set_interact_prompt(msg)
		if TouchControls.action_just_pressed("interact"):
			dive(dd["id"])


func dive(region_id: String) -> void:
	if _diving:
		return
	_diving = true
	var target := flyer.position
	for it in islands:
		if it["def"]["id"] == region_id:
			target = it["node"].position
	var tw := create_tween()
	tw.tween_property(flyer, "position", target + Vector3(0, -6, 0), 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	get_tree().create_timer(0.6).timeout.connect(func(): Router.go(REGION, {"region": region_id, "arrive": true}))
