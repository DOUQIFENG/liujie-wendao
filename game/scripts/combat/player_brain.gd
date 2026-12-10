class_name PlayerBrain
extends RefCounted
## 玩家输入 → 战斗意图。移动相对相机；Tab/鼠标中键锁定；锁定后自动面向目标。

static var input_enabled := true

var rig: CameraRig


func _init(r: CameraRig) -> void:
	rig = r


func think(f: Fighter, _delta: float) -> Dictionary:
	if not input_enabled:
		return {}
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if TouchControls.move_vec.length() > v.length():
		v = TouchControls.move_vec
	var move := rig.flat_basis() * Vector3(v.x, 0, v.y)
	move.y = 0
	if move.length() > 1.0:
		move = move.normalized()
	if TouchControls.action_just_pressed("lock_on"):
		if f.target:
			f.target = null
		else:
			f.target = find_lock_target(f)
	var intent := {
		"move": move,
		"run": true,
		"attack": TouchControls.action_just_pressed("attack"),
		"block": TouchControls.action_pressed("block"),
		"dodge": TouchControls.action_just_pressed("dodge"),
		"boost_hold": TouchControls.action_pressed("dodge"),
		"jump": TouchControls.action_just_pressed("jump"),
		"jump_hold": TouchControls.action_pressed("jump"),
		"descend_hold": TouchControls.action_pressed("descend"),
		"skill": -1,
	}
	for i in 3:
		if TouchControls.action_just_pressed("skill_%d" % (i + 1)):
			intent["skill"] = i
	if f.target and f.global_position.distance_to(f.target.global_position) < 15.0:
		intent["face"] = f.target.global_position - f.global_position
	return intent


func find_lock_target(f: Fighter) -> Fighter:
	var best: Fighter = null
	var best_score := INF
	var cam_fwd := -(rig.flat_basis().z)
	for n in f.get_tree().get_nodes_in_group("fighters"):
		var o := n as Fighter
		if o == null or not f.is_hostile(o) or not o.is_alive():
			continue
		var to := o.global_position - f.global_position
		var d := to.length()
		if d > 22.0:
			continue
		to.y = 0
		var ang := cam_fwd.angle_to(to.normalized()) if to.length() > 0.1 else 0.0
		var score := d + ang * 8.0
		if score < best_score:
			best_score = score
			best = o
	return best
