class_name CameraRig
extends Node3D
## 第三人称越肩相机：鼠标旋转、滚轮缩放、锁定时自动对准目标（SpringArm 防穿模）。

var follow: Node3D
var yaw := 0.0
var pitch := -0.32
var sensitivity := 0.0032
var arm: SpringArm3D
var cam: Camera3D
var distance := 5.5
var height := 1.55


func _ready() -> void:
	arm = SpringArm3D.new()
	arm.spring_length = distance
	arm.collision_mask = 1
	arm.margin = 0.3
	add_child(arm)
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 2600.0
	arm.add_child(cam)
	cam.current = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * sensitivity
		pitch = clampf(pitch - event.relative.y * sensitivity, -1.2, 0.6)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(2.5, distance - 0.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(14.0, distance + 0.5)


func _process(delta: float) -> void:
	if follow == null or not is_instance_valid(follow):
		return
	var td := TouchControls.consume_look_delta()
	if td.length_squared() > 0.0:
		yaw -= td.x * sensitivity * 1.35
		pitch = clampf(pitch - td.y * sensitivity * 1.15, -1.2, 0.6)
	var target_pos := follow.global_position + Vector3(0, height, 0)
	global_position = global_position.lerp(target_pos, 1.0 - exp(-14.0 * delta))
	var tgt: Node3D = (follow as Fighter).target if follow is Fighter else null
	if tgt and is_instance_valid(tgt):
		var to := tgt.global_position - follow.global_position
		to.y = 0
		if to.length() > 0.5:
			var want := atan2(-to.x, -to.z)
			yaw = lerp_angle(yaw, want, 1.0 - exp(-6.0 * delta))
			pitch = lerpf(pitch, -0.28, 1.0 - exp(-3.0 * delta))
	rotation = Vector3(pitch, yaw, 0)
	var want_dist := distance + (2.4 if (follow is Fighter and (follow as Fighter).is_flying()) else 0.0)
	arm.spring_length = lerpf(arm.spring_length, want_dist, 1.0 - exp(-8.0 * delta))


## 相机水平朝向（用于把输入转换到世界空间）
func flat_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func snap_behind(f: Node3D) -> void:
	yaw = ((f as Fighter)._yaw if f is Fighter else f.rotation.y) + PI
	global_position = f.global_position + Vector3(0, height, 0)
