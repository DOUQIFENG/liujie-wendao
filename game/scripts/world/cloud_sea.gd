extends Node3D
## 云海层（策划案 7.3）：御剑自由飞行，俯瞰各区域浮岛；靠近后按 F 俯冲降落，穿云遮罩掩盖加载。

const REGION := "res://scenes/region.tscn"

var rig: CameraRig
var flyer: Node3D
var model: Node3D
var anim: ProcAnim
var islands: Array = []
var prompt: Label
var vel := Vector3.ZERO
var _diving := false
var _near = null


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
	tm.size = Vector3(0.08, 0.02, 3.0)
	trail.mesh = tm
	trail.material_override = Fx.glow_mat(Color(0.6, 0.9, 1.0, 0.5) if not GameState.demonic else Color(0.7, 0.3, 1.0, 0.5))
	trail.position = Vector3(0, 0.05, -2.2)
	flyer.add_child(trail)
	var from: String = str(Router.payload.get("from", GameState.current_region))
	var start := Vector3(0, 30, 0)
	var look_yaw := PI
	for it in islands:
		if it["def"]["id"] == from:
			var ipos: Vector3 = it["node"].position
			start = ipos + Vector3(-28, 30, 62)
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
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Debug.on_cloud_sea_ready(self)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	layer.add_child(root)
	var title := UiKit.title_label("云海 · 人界", 40, Color(1, 0.97, 0.9))
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.15, 0.7))
	title.position = Vector2(28, 18)
	root.add_child(title)
	var help := UiKit.label("WASD 飞行  鼠标 转向  Space 上升  Ctrl 下降  Shift 疾飞  F 降落", 15, Color(1, 1, 1), true)
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(28, -44)
	root.add_child(help)
	prompt = UiKit.label("", 26, Color(1, 0.95, 0.75), true)
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.position = Vector2(-300, 140)
	prompt.custom_minimum_size = Vector2(600, 0)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("menu"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if _diving:
		return
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := rig.flat_basis() * Vector3(v.x, 0, v.y)
	if Input.is_action_pressed("jump"):
		dir.y += 1.0
	if Input.is_action_pressed("descend"):
		dir.y -= 1.0
	var speed := 55.0 if Input.is_action_pressed("dodge") else 26.0
	vel = vel.lerp(dir.normalized() * speed if dir.length() > 0.05 else Vector3.ZERO, 1.0 - exp(-3.0 * delta))
	flyer.position += vel * delta
	flyer.position.y = clampf(flyer.position.y, 2.0, 160.0)
	flyer.position.x = clampf(flyer.position.x, -650.0, 650.0)
	flyer.position.z = clampf(flyer.position.z, -650.0, 650.0)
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
		var r: float = it["def"]["scale"] * 10.0 + 22.0
		if d < r and d < best:
			best = d
			_near = it
	if _near == null:
		prompt.text = ""
		return
	var dd: Dictionary = _near["def"]
	if dd["locked"] != "":
		prompt.text = "%s —— %s" % [dd["name"], dd["locked"]]
	else:
		prompt.text = "F 俯冲降落 · %s" % dd["name"]
		if Input.is_action_just_pressed("interact"):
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
