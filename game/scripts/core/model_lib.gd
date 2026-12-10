class_name ModelLib
extends RefCounted
## 模型库：加载 Blender 导出的 glb（res://assets/models/），自动转三渲二材质。
## 若模型缺失则生成占位几何体（保持相同节点命名，代码可照常运行）。

const DIR := "res://assets/models/"
static var _scenes := {}


static func has_model(model_name: String) -> bool:
	return ResourceLoader.exists(DIR + model_name + ".glb")


static func spawn(model_name: String, opts := {}) -> Node3D:
	var node: Node3D
	if has_model(model_name):
		if not _scenes.has(model_name):
			_scenes[model_name] = load(DIR + model_name + ".glb")
		node = (_scenes[model_name] as PackedScene).instantiate()
		Toon.apply(node, opts)
	else:
		node = _fallback(model_name)
	node.name = model_name
	return node


## 合并模型中所有网格为 (mesh, transform) 列表，用于 MultiMesh 批量绘制（草、远景等）
static func first_mesh(model_name: String) -> Mesh:
	var n := spawn(model_name)
	var meshes := Toon._meshes(n)
	var m: Mesh = null
	if meshes.size() > 0 and meshes[0].mesh:
		m = meshes[0].mesh.duplicate()
		for j in m.get_surface_count():
			var mat := meshes[0].get_surface_override_material(j)
			if mat:
				m.surface_set_material(j, mat)
	n.free()
	return m


# ------------------------------------------------------------
# 占位模型
# ------------------------------------------------------------
static func _mi(mesh: Mesh, color: Color, pos := Vector3.ZERO, opts := {}) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.set_surface_override_material(0, Toon.make(color, opts))
	return mi


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


static func _humanoid(robe: Color, trim: Color, hair: Color) -> Node3D:
	var root := Node3D.new()
	var r2 := Node3D.new(); r2.name = "Root"; root.add_child(r2)
	var hips := Node3D.new(); hips.name = "Hips"; hips.position.y = 0.95; r2.add_child(hips)
	var torso := Node3D.new(); torso.name = "Torso"; hips.add_child(torso)
	torso.add_child(_mi(_capsule(0.2, 0.62), robe, Vector3(0, 0.28, 0)))
	var head := Node3D.new(); head.name = "Head"; head.position.y = 0.58; torso.add_child(head)
	var hs := SphereMesh.new(); hs.radius = 0.14; hs.height = 0.3
	head.add_child(_mi(hs, Color(1.0, 0.86, 0.76), Vector3(0, 0.15, 0)))
	var hair_n := Node3D.new(); hair_n.name = "Hair"; head.add_child(hair_n)
	var hm := SphereMesh.new(); hm.radius = 0.155; hm.height = 0.24
	hair_n.add_child(_mi(hm, hair, Vector3(0, 0.2, -0.02)))
	for side in [["ArmL", 1.0], ["ArmR", -1.0]]:
		var arm := Node3D.new(); arm.name = side[0]
		arm.position = Vector3(0.24 * side[1], 0.5, 0); torso.add_child(arm)
		arm.add_child(_mi(_capsule(0.06, 0.6), trim, Vector3(0, -0.28, 0)))
		var hand := Node3D.new(); hand.name = "HandL" if side[1] > 0 else "HandR"
		hand.position = Vector3(0, -0.58, 0.02); arm.add_child(hand)
	var robe_n := Node3D.new(); robe_n.name = "Robe"; hips.add_child(robe_n)
	var cone := CylinderMesh.new(); cone.top_radius = 0.2; cone.bottom_radius = 0.34; cone.height = 0.7
	robe_n.add_child(_mi(cone, robe, Vector3(0, -0.3, 0)))
	for side in [["LegL", 1.0], ["LegR", -1.0]]:
		var leg := Node3D.new(); leg.name = side[0]
		leg.position = Vector3(0.1 * side[1], 0.0, 0); hips.add_child(leg)
		leg.add_child(_mi(_capsule(0.07, 0.9), Color(0.2, 0.2, 0.25), Vector3(0, -0.45, 0)))
	return root


static func _fallback(model_name: String) -> Node3D:
	match model_name:
		"cultivator_sword":
			return _humanoid(Color(0.95, 0.96, 0.98), Color(0.45, 0.7, 0.9), Color(0.08, 0.08, 0.1))
		"demon_cultivator":
			return _humanoid(Color(0.12, 0.1, 0.12), Color(0.6, 0.1, 0.15), Color(0.3, 0.05, 0.08))
		"elder_sage":
			return _humanoid(Color(0.82, 0.78, 0.68), Color(0.66, 0.56, 0.34), Color(0.92, 0.92, 0.95))
		"fairy_maiden":
			return _humanoid(Color(0.96, 0.88, 0.94), Color(0.42, 0.84, 0.86), Color(0.08, 0.07, 0.12))
		"fox_demon":
			return _humanoid(Color(0.86, 0.24, 0.30), Color(0.98, 0.84, 0.44), Color(0.94, 0.42, 0.18))
		"boss_warlord":
			var bw := _humanoid(Color(0.14, 0.12, 0.18), Color(0.82, 0.26, 0.20), Color(0.06, 0.06, 0.08))
			bw.scale = Vector3.ONE * 1.18
			return bw
		"spirit_beast":
			var sb := Node3D.new()
			var body := BoxMesh.new(); body.size = Vector3(0.65, 0.55, 1.35)
			sb.add_child(_mi(body, Color(0.28, 0.34, 0.42), Vector3(0, 0.68, 0)))
			var head := SphereMesh.new(); head.radius = 0.28; head.height = 0.5
			sb.add_child(_mi(head, Color(0.36, 0.42, 0.52), Vector3(0, 0.88, 0.72)))
			return sb
		"flying_sword", "demon_blade":
			var n := Node3D.new()
			var b := BoxMesh.new(); b.size = Vector3(0.05, 1.0, 0.012)
			var col := Color(0.8, 0.9, 1.0) if model_name == "flying_sword" else Color(0.5, 0.2, 0.6)
			n.add_child(_mi(b, col, Vector3(0, 0.55, 0)))
			return n
		"pine_tree", "tree_round":
			var t := Node3D.new()
			var trunk := CylinderMesh.new(); trunk.top_radius = 0.15; trunk.bottom_radius = 0.25; trunk.height = 3.0
			t.add_child(_mi(trunk, Color(0.4, 0.28, 0.2), Vector3(0, 1.5, 0)))
			var crown := SphereMesh.new(); crown.radius = 1.8; crown.height = 2.6
			var cc := Color(0.3, 0.55, 0.35) if model_name == "pine_tree" else Color(0.95, 0.7, 0.78)
			t.add_child(_mi(crown, cc, Vector3(0, 3.8, 0)))
			return t
		"soul_wisp":
			var w := Node3D.new()
			var s := SphereMesh.new(); s.radius = 0.15; s.height = 0.3
			w.add_child(_mi(s, Color(0.6, 0.4, 1.0), Vector3.ZERO, {"emission": 2.5, "outline": false}))
			return w
		"cloud_puff":
			var c := Node3D.new()
			for i in 4:
				var s := SphereMesh.new(); s.radius = 2.0 + i * 0.4; s.height = s.radius * 1.6
				c.add_child(_mi(s, Color.WHITE, Vector3(i * 2.2 - 3.0, sin(i) * 0.6, 0), {"outline": false}))
			return c
		"hall_grand":
			var h := Node3D.new()
			var b := BoxMesh.new(); b.size = Vector3(14.0, 6.5, 10.0)
			h.add_child(_mi(b, Color(0.76, 0.22, 0.18), Vector3(0, 3.6, 0)))
			var rf := PrismMesh.new(); rf.size = Vector3(17.5, 4.2, 12.5)
			h.add_child(_mi(rf, Color(0.22, 0.34, 0.44), Vector3(0, 9.0, 0)))
			return h
		"courtyard_house":
			var ch := Node3D.new()
			var b := BoxMesh.new(); b.size = Vector3(7.6, 3.4, 5.6)
			ch.add_child(_mi(b, Color(0.90, 0.86, 0.78), Vector3(0, 1.9, 0)))
			var rf := PrismMesh.new(); rf.size = Vector3(9.2, 2.2, 6.8)
			ch.add_child(_mi(rf, Color(0.26, 0.32, 0.40), Vector3(0, 4.7, 0)))
			return ch
		"stone_wall_arch":
			var sw := Node3D.new()
			var w := BoxMesh.new(); w.size = Vector3(8.5, 2.6, 0.7)
			sw.add_child(_mi(w, Color(0.72, 0.70, 0.65), Vector3(0, 1.3, 0)))
			return sw
		"ancient_statue":
			var st := Node3D.new()
			var ped := CylinderMesh.new(); ped.top_radius = 1.4; ped.bottom_radius = 1.7; ped.height = 1.6
			st.add_child(_mi(ped, Color(0.72, 0.70, 0.64), Vector3(0, 0.8, 0)))
			var body := CylinderMesh.new(); body.top_radius = 0.6; body.bottom_radius = 0.9; body.height = 4.2
			st.add_child(_mi(body, Color(0.84, 0.72, 0.44), Vector3(0, 3.7, 0)))
			return st
		"market_cart":
			var mc := Node3D.new()
			var b := BoxMesh.new(); b.size = Vector3(3.2, 1.3, 1.9)
			mc.add_child(_mi(b, Color(0.52, 0.32, 0.16), Vector3(0, 1.0, 0)))
			return mc
		"weapons_rack":
			var wr := Node3D.new()
			var b := BoxMesh.new(); b.size = Vector3(3.0, 2.2, 0.6)
			wr.add_child(_mi(b, Color(0.46, 0.28, 0.15), Vector3(0, 1.1, 0)))
			return wr
		"alchemy_furnace_prop":
			var af := Node3D.new()
			var c := CylinderMesh.new(); c.top_radius = 1.25; c.bottom_radius = 1.05; c.height = 2.6
			af.add_child(_mi(c, Color(0.48, 0.40, 0.24), Vector3(0, 1.3, 0)))
			return af
		"giant_sword_monument":
			var gs := Node3D.new()
			var b := BoxMesh.new(); b.size = Vector3(1.1, 8.6, 0.3)
			gs.add_child(_mi(b, Color(0.72, 0.78, 0.86), Vector3(0, 4.3, 0)))
			return gs
		"bamboo_cluster":
			var bc := Node3D.new()
			for i in 5:
				var c := CylinderMesh.new(); c.top_radius = 0.08; c.bottom_radius = 0.12; c.height = 6.8
				bc.add_child(_mi(c, Color(0.32, 0.64, 0.30), Vector3(cos(i * 1.26) * 0.6, 3.4, sin(i * 1.26) * 0.6)))
			return bc
		"willow_blossom":
			var wb := Node3D.new()
			var t := CylinderMesh.new(); t.top_radius = 0.32; t.bottom_radius = 0.55; t.height = 4.2
			wb.add_child(_mi(t, Color(0.38, 0.26, 0.18), Vector3(0, 2.1, 0)))
			var cr := SphereMesh.new(); cr.radius = 3.2; cr.height = 4.4
			wb.add_child(_mi(cr, Color(0.92, 0.66, 0.78), Vector3(0, 5.4, 0)))
			return wb
		"cliff_arch_rock":
			var cr := Node3D.new()
			var m := BoxMesh.new(); m.size = Vector3(5.2, 4.4, 3.6)
			cr.add_child(_mi(m, Color(0.44, 0.46, 0.50), Vector3(0, 2.2, 0)))
			return cr
		"lotus_pond_prop":
			var lp := Node3D.new()
			var rim := CylinderMesh.new(); rim.top_radius = 2.1; rim.bottom_radius = 2.2; rim.height = 0.75
			lp.add_child(_mi(rim, Color(0.86, 0.86, 0.82), Vector3(0, 0.38, 0)))
			var wat := CylinderMesh.new(); wat.top_radius = 1.85; wat.bottom_radius = 1.85; wat.height = 0.68
			lp.add_child(_mi(wat, Color(0.32, 0.78, 0.82), Vector3(0, 0.42, 0), {"outline": false}))
			return lp
	var box := Node3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2, 2, 2)
	box.add_child(_mi(bm, Color(0.6, 0.6, 0.62), Vector3(0, 1, 0)))
	return box
