class_name ProcAnim
extends Node
## 程序化动画：驱动 Blender 导出的刚体分件角色（Hips/Torso/Head/ArmL/ArmR/LegL/LegR/Robe）。
## 约定：模型正面朝 +Z，手臂/腿自然下垂指向 -Y。
##   - 手臂/腿 绕 X 轴负方向旋转 = 向前抬起
##   - 左臂绕 Z 正方向 / 右臂绕 Z 负方向 = 向外展开
##   - 躯干绕 X 正方向 = 前倾

const PARTS := ["Hips", "Torso", "Head", "ArmL", "ArmR", "LegL", "LegR", "Robe"]

var model: Node3D
var parts := {}
var rest := {}
var speed := 0.0          # 0~1 移动速度比例
var airborne := false
var pose := "idle"        # 持续姿态：idle / meditate / fly / kneel / dead / block / channel
var action := ""          # 一次性动作
var action_t := 0.0
var action_len := 0.0
var _phase := 0.0
var _cur := {}            # part -> [rot: Vector3, pos: Vector3]


func setup(m: Node3D) -> void:
	model = m
	for p in PARTS:
		var n := m.find_child(p, true, false) as Node3D
		if n:
			parts[p] = n
			rest[p] = n.transform
			_cur[p] = [Vector3.ZERO, Vector3.ZERO]


func play(action_name: String, length: float) -> void:
	action = action_name
	action_t = 0.0
	action_len = maxf(length, 0.01)


func stop_action() -> void:
	action = ""


func _process(delta: float) -> void:
	if model == null:
		return
	_phase += delta * lerpf(4.0, 11.0, speed)
	var target := {}
	for p in parts:
		target[p] = [Vector3.ZERO, Vector3.ZERO]
	_base_pose(target)
	var sharp := 10.0
	if action != "":
		action_t += delta
		var t := clampf(action_t / action_len, 0.0, 1.0)
		_action_pose(target, action, t)
		sharp = 28.0
		if action_t >= action_len:
			action = ""
	var k := 1.0 - exp(-sharp * delta)
	for p in parts:
		var cur: Array = _cur[p]
		cur[0] = cur[0].lerp(target[p][0], k)
		cur[1] = cur[1].lerp(target[p][1], k)
		var n: Node3D = parts[p]
		var r: Transform3D = rest[p]
		n.transform = Transform3D(r.basis * Basis.from_euler(cur[0]), r.origin + cur[1])


func _padd(t: Dictionary, p: String, rot: Vector3, pos := Vector3.ZERO) -> void:
	if t.has(p):
		t[p][0] += rot
		t[p][1] += pos


func _pset(t: Dictionary, p: String, rot: Vector3, pos := Vector3.ZERO) -> void:
	if t.has(p):
		t[p] = [rot, pos]


func _base_pose(t: Dictionary) -> void:
	var tm := Time.get_ticks_msec() / 1000.0
	match pose:
		"meditate":
			_pset(t, "Hips", Vector3.ZERO, Vector3(0, -0.62, 0))
			_pset(t, "LegL", Vector3(-1.45, 0, 0.45))
			_pset(t, "LegR", Vector3(-1.45, 0, -0.45))
			_pset(t, "ArmL", Vector3(-0.55, 0, 0.25))
			_pset(t, "ArmR", Vector3(-0.55, 0, -0.25))
			_pset(t, "Torso", Vector3(0.03 * sin(tm * 1.2), 0, 0))
			_pset(t, "Robe", Vector3(-0.6, 0, 0), Vector3(0, 0, 0.05))
			return
		"kneel":
			_pset(t, "Hips", Vector3.ZERO, Vector3(0, -0.42, 0))
			_pset(t, "LegL", Vector3(-1.2, 0, 0.1))
			_pset(t, "LegR", Vector3(-0.9, 0, -0.1))
			_pset(t, "Torso", Vector3(0.45 + 0.05 * sin(tm * 6.0), 0, 0))
			_pset(t, "Head", Vector3(0.45, 0, 0))
			_pset(t, "ArmL", Vector3(-0.2, 0, 0.15))
			_pset(t, "ArmR", Vector3(-0.2, 0, -0.15))
			return
		"dead":
			_pset(t, "Hips", Vector3(-1.45, 0, 0), Vector3(0, -0.78, -0.2))
			_pset(t, "ArmL", Vector3(0, 0, 1.2))
			_pset(t, "ArmR", Vector3(0, 0, -1.2))
			_pset(t, "Head", Vector3(-0.2, 0.3, 0))
			return
		"fly":
			_pset(t, "Torso", Vector3(0.18 + 0.03 * sin(tm * 2.0), 0, 0))
			_pset(t, "ArmL", Vector3(0.45, 0, 0.35))
			_pset(t, "ArmR", Vector3(0.45, 0, -0.35))
			_pset(t, "LegL", Vector3(-0.15, 0, 0.05))
			_pset(t, "LegR", Vector3(0.2, 0, -0.05))
			_pset(t, "Robe", Vector3(0.35, 0, 0))
			return
		"block":
			_pset(t, "ArmR", Vector3(-1.35, 0.2, 0.75))
			_pset(t, "ArmL", Vector3(-1.2, -0.2, -0.65))
			_pset(t, "Torso", Vector3(0.12, 0, 0))
			_pset(t, "LegL", Vector3(-0.25, 0, 0.08))
			_pset(t, "LegR", Vector3(0.25, 0, -0.08))
			return
		"channel":
			_pset(t, "ArmR", Vector3(-1.65 + 0.05 * sin(tm * 30.0), 0, -0.1))
			_pset(t, "ArmL", Vector3(-0.4, 0, 0.6))
			_pset(t, "Torso", Vector3(0.1, -0.25, 0))
			_pset(t, "LegL", Vector3(-0.3, 0, 0.1))
			_pset(t, "LegR", Vector3(0.3, 0, -0.1))
			return
	# idle / locomotion
	var s := sin(_phase)
	var amp := speed
	if airborne:
		_pset(t, "LegL", Vector3(-0.7, 0, 0.05))
		_pset(t, "LegR", Vector3(0.2, 0, -0.05))
		_pset(t, "ArmL", Vector3(-0.4, 0, 0.5))
		_pset(t, "ArmR", Vector3(-0.4, 0, -0.5))
		return
	_pset(t, "LegL", Vector3(-0.75 * amp * s, 0, 0))
	_pset(t, "LegR", Vector3(0.75 * amp * s, 0, 0))
	_pset(t, "ArmL", Vector3(0.55 * amp * s, 0, 0.08))
	_pset(t, "ArmR", Vector3(-0.55 * amp * s - 0.15 * amp, 0, -0.08))
	_pset(t, "Torso", Vector3(0.12 * amp + 0.025 * sin(tm * 1.8), 0.08 * amp * s, 0))
	_pset(t, "Hips", Vector3.ZERO, Vector3(0, -0.04 * amp * absf(cos(_phase)), 0))
	_pset(t, "Robe", Vector3(0.18 * amp, 0, 0.05 * amp * s))
	_pset(t, "Head", Vector3(-0.06 * amp, 0, 0))


## 一次性动作姿态，t ∈ [0,1]。前段为蓄力，中段为出手，后段收招。
func _action_pose(t: Dictionary, a: String, x: float) -> void:
	var strike := smoothstep(0.3, 0.55, x)
	var recover := smoothstep(0.75, 1.0, x)
	var e := strike * (1.0 - recover)
	match a:
		"slash1":
			_pset(t, "ArmR", Vector3(lerpf(-2.4, -1.1, strike), 0, lerpf(-0.7, 0.7, strike)).lerp(Vector3.ZERO, recover))
			_padd(t, "Torso", Vector3(0.1, lerpf(-0.45, 0.5, strike) * (1.0 - recover), 0))
			_padd(t, "LegR", Vector3(-0.4 * e, 0, 0))
			_padd(t, "LegL", Vector3(0.3 * e, 0, 0))
		"slash2":
			_pset(t, "ArmR", Vector3(lerpf(-1.5, -1.4, strike), 0, lerpf(1.0, -1.1, strike)).lerp(Vector3.ZERO, recover))
			_padd(t, "Torso", Vector3(0.1, lerpf(0.55, -0.55, strike) * (1.0 - recover), 0))
			_padd(t, "LegL", Vector3(-0.4 * e, 0, 0))
		"slash3":
			_pset(t, "ArmR", Vector3(lerpf(-3.0, -1.3, strike), 0, -0.1).lerp(Vector3.ZERO, recover))
			_pset(t, "ArmL", Vector3(lerpf(-2.6, -0.6, strike), 0, 0.2).lerp(Vector3.ZERO, recover))
			_padd(t, "Torso", Vector3(lerpf(-0.25, 0.45, strike) * (1.0 - recover), 0, 0))
			_padd(t, "LegR", Vector3(-0.7 * e, 0, 0))
			_padd(t, "LegL", Vector3(0.5 * e, 0, 0))
			_padd(t, "Hips", Vector3.ZERO, Vector3(0, -0.12 * e, 0.15 * e))
		"thrust":
			_pset(t, "ArmR", Vector3(-1.55, 0, 0.1).lerp(Vector3.ZERO, recover))
			_pset(t, "ArmL", Vector3(0.6, 0, 0.4).lerp(Vector3.ZERO, recover))
			_padd(t, "Torso", Vector3(0.35 * (1.0 - recover), 0, 0))
			_padd(t, "LegR", Vector3(-0.9 * (1.0 - recover), 0, 0))
			_padd(t, "LegL", Vector3(0.7 * (1.0 - recover), 0, 0))
		"cast":
			_pset(t, "ArmR", Vector3(lerpf(-0.4, -1.6, strike), 0, 0.15).lerp(Vector3.ZERO, recover))
			_pset(t, "ArmL", Vector3(lerpf(-0.4, -1.5, strike), 0, -0.15).lerp(Vector3.ZERO, recover))
			_padd(t, "Torso", Vector3(lerpf(-0.15, 0.15, strike) * (1.0 - recover), 0, 0))
		"cast_big":
			var up := smoothstep(0.0, 0.4, x) * (1.0 - smoothstep(0.55, 0.7, x))
			var fw := smoothstep(0.55, 0.7, x) * (1.0 - recover)
			_pset(t, "ArmR", Vector3(-2.9 * up - 1.5 * fw, 0, -0.35 * up))
			_pset(t, "ArmL", Vector3(-2.9 * up - 1.5 * fw, 0, 0.35 * up))
			_padd(t, "Torso", Vector3(-0.25 * up + 0.2 * fw, 0, 0))
			_padd(t, "Head", Vector3(-0.35 * up, 0, 0))
		"blood_slash":
			_pset(t, "ArmR", Vector3(lerpf(-2.0, -0.8, strike), 0, lerpf(-1.4, 1.3, strike)).lerp(Vector3.ZERO, recover))
			_padd(t, "Torso", Vector3(0.25 * e, lerpf(-0.8, 0.9, strike) * (1.0 - recover), 0))
			_padd(t, "Hips", Vector3(0, lerpf(-0.3, 0.3, strike) * (1.0 - recover), 0), Vector3(0, -0.1 * e, 0))
			_padd(t, "LegR", Vector3(-0.6 * e, 0, 0))
		"claw":
			_pset(t, "ArmL", Vector3(lerpf(-0.3, -1.7, strike), 0, lerpf(0.8, 0.0, strike)).lerp(Vector3.ZERO, recover))
			_padd(t, "Torso", Vector3(0.3 * e, 0.4 * e, 0))
			_padd(t, "LegL", Vector3(-0.6 * e, 0, 0))
		"dodge":
			_padd(t, "Torso", Vector3(0.6 * (1.0 - x), 0, 0))
			_pset(t, "LegL", Vector3(-1.0 * (1.0 - x), 0, 0))
			_pset(t, "LegR", Vector3(-0.3 * (1.0 - x), 0, 0))
			_pset(t, "ArmL", Vector3(0.6 * (1.0 - x), 0, 0.5 * (1.0 - x)))
			_pset(t, "ArmR", Vector3(0.6 * (1.0 - x), 0, -0.5 * (1.0 - x)))
			_padd(t, "Hips", Vector3.ZERO, Vector3(0, -0.2 * (1.0 - x), 0))
		"stagger":
			var k := 1.0 - x
			_padd(t, "Torso", Vector3(-0.45 * k, 0.2 * k, 0))
			_padd(t, "Head", Vector3(-0.35 * k, 0, 0))
			_pset(t, "ArmL", Vector3(0.5 * k, 0, 0.9 * k))
			_pset(t, "ArmR", Vector3(0.5 * k, 0, -0.9 * k))
		"flinch":
			var k2 := sin(x * PI)
			_padd(t, "Torso", Vector3(-0.25 * k2, 0, 0))
			_padd(t, "Head", Vector3(-0.2 * k2, 0, 0))
		"parried":
			var k3 := 1.0 - x
			_pset(t, "ArmR", Vector3(-2.6 * k3, 0, -0.8 * k3))
			_padd(t, "Torso", Vector3(-0.5 * k3, 0, 0))
		"jump":
			_pset(t, "LegL", Vector3(-0.8, 0, 0.05))
			_pset(t, "LegR", Vector3(-0.2, 0, -0.05))
		_:
			pass
