class_name Projectile
extends Node3D
## 剑气等飞行道具：按距离判定命中（与近战判定方式一致，便于未来服务器权威校验）。

var owner_f: Fighter
var dir := Vector3.FORWARD
var speed := 20.0
var max_range := 18.0
var mult := 1.0
var poise := 20.0
var color := Color.WHITE
var _travel := 0.0
var _hit := {}


static func fire(f: Fighter, direction: Vector3, p: Dictionary) -> Projectile:
	var pr := Projectile.new()
	pr.owner_f = f
	pr.dir = direction.normalized()
	pr.speed = p.get("speed", 20.0)
	pr.max_range = p.get("range", 18.0)
	pr.mult = p.get("mult", 1.0)
	pr.poise = p.get("poise", 20.0)
	pr.color = p.get("color", Color.WHITE)
	f.get_tree().current_scene.add_child(pr)
	pr.global_position = f.global_position + Vector3(0, 1.1, 0) + pr.dir * 0.8
	pr.global_basis = Basis.looking_at(-pr.dir, Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.mesh = Fx._get_arc()
	mi.material_override = Fx.glow_mat(pr.color, true)
	mi.scale = Vector3(1.6, 1.0, 1.0)
	mi.position.z = -0.8
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pr.add_child(mi)
	var mi2 := mi.duplicate()
	mi2.rotation.z = PI * 0.5
	mi2.scale = Vector3(1.2, 1.0, 0.8)
	pr.add_child(mi2)
	return pr


func _physics_process(delta: float) -> void:
	var step := speed * delta
	global_position += dir * step
	_travel += step
	if not is_instance_valid(owner_f):
		queue_free()
		return
	for f in get_tree().get_nodes_in_group("fighters"):
		var o := f as Fighter
		if o == null or _hit.has(o) or not owner_f.is_hostile(o) or not o.is_alive():
			continue
		var c := o.global_position + Vector3(0, 1.0, 0)
		if c.distance_to(global_position) < 1.3:
			_hit[o] = true
			o.take_hit(owner_f, mult, poise, dir, 5.0)
			Fx.burst(c, color, 0.9)
	if _travel >= max_range:
		queue_free()
