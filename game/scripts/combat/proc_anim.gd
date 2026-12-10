class_name ProcAnim
extends Node
## 真实骨骼动画驱动器：优先驱动 Blender 5.2 导出的原生 Skeleton3D + AnimationPlayer（21 根骨骼、21 套烘焙动画），
## 支持动作无缝融合过渡（Cross-Fade）、奔跑速率同步与挥剑精准卡帧；同时保留刚体分件兜底兼容。

const LOOP_CLIPS := ["idle", "run", "meditate", "fly", "block", "channel", "kneel"]
const PARTS := ["Hips", "Torso", "Head", "ArmL", "ArmR", "LegL", "LegR", "Robe"]

var model: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var parts := {}
var rest := {}
var speed := 0.0          # 0~1 移动速度比例
var airborne := false
var pose := "idle"        # 持续姿态：idle / meditate / fly / kneel / dead / block / channel
var action := ""          # 一次性动作
var action_t := 0.0
var action_len := 0.0
var _cur_clip := ""
var _phase := 0.0
var _cur := {}


func setup(m: Node3D) -> void:
	model = m
	skeleton = null
	anim_player = null
	_cur_clip = ""
	if m == null:
		return
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D and skeleton == null:
			skeleton = n as Skeleton3D
		elif n is AnimationPlayer and anim_player == null:
			anim_player = n as AnimationPlayer
		for c in n.get_children():
			stack.append(c)
	if anim_player:
		for cname in anim_player.get_animation_list():
			var anim_res: Animation = anim_player.get_animation(cname)
			if anim_res:
				anim_res.loop_mode = Animation.LOOP_LINEAR if String(cname) in LOOP_CLIPS else Animation.LOOP_NONE
		if anim_player.has_animation("idle"):
			anim_player.play("idle", 0.0)
			_cur_clip = "idle"
		return
	# 兼容兜底：非骨骼模型回退到节点变换
	for p in PARTS:
		var n := m.find_child(p, true, false) as Node3D
		if n:
			parts[p] = n
			rest[p] = n.transform
			_cur[p] = [Vector3.ZERO, Vector3.ZERO]


func is_rigged() -> bool:
	return skeleton != null and anim_player != null


func play(action_name: String, length: float) -> void:
	action = action_name
	action_t = 0.0
	action_len = maxf(length, 0.01)
	if anim_player and anim_player.has_animation(action_name):
		var a: Animation = anim_player.get_animation(action_name)
		var spd := (a.length / action_len) if (a and a.length > 0.01) else 1.0
		anim_player.play(action_name, 0.06, clampf(spd, 0.35, 3.0))
		_cur_clip = action_name


func stop_action() -> void:
	action = ""


func _process(delta: float) -> void:
	if model == null:
		return
	if anim_player != null:
		_process_skeletal(delta)
	else:
		_process_legacy(delta)


func _process_skeletal(delta: float) -> void:
	if action != "":
		action_t += delta
		if action_t >= action_len:
			action = ""
		else:
			return
	var want := "idle"
	if pose in ["meditate", "fly", "kneel", "dead", "block", "channel"]:
		want = pose
	elif airborne:
		want = "jump"
	elif speed > 0.14:
		want = "run"
	if not anim_player.has_animation(want):
		want = "idle"
	var spd := lerpf(0.78, 1.32, clampf(speed, 0.0, 1.0)) if want == "run" else 1.0
	if _cur_clip != want or not anim_player.is_playing():
		anim_player.play(want, 0.14, spd)
		_cur_clip = want
	else:
		anim_player.speed_scale = spd


func _process_legacy(delta: float) -> void:
	_phase += delta * lerpf(4.0, 11.0, speed)
	if action != "":
		action_t += delta
		if action_t >= action_len:
			action = ""
	var k := 1.0 - exp(-10.0 * delta)
	for p in parts:
		var cur: Array = _cur[p]
		cur[0] = cur[0].lerp(Vector3.ZERO, k)
		cur[1] = cur[1].lerp(Vector3.ZERO, k)
		var n: Node3D = parts[p]
		var r: Transform3D = rest[p]
		n.transform = Transform3D(r.basis * Basis.from_euler(cur[0]), r.origin + cur[1])
