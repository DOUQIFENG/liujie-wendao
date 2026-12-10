class_name WorldContent
extends RefCounted
## 2400m 超大六界大世界充实内容建造与动态生态驱动：
## 1. 35 座实景 3D 地标子区域建筑群（剑冢/丹墟/坊市/分殿/营寨/仙岛/星坛）+ 初探解锁横幅
## 2. 六界悬赏榜 3D 告示牌与 5 类动态委托循环
## 3. 14 处野外 3D 交互灵物（灵石晶簇矿脉 / 上古玄金宝箱 / 悟道剑意残碑）
## 4. 巡游漫步生灵生态（真实骨骼行走与闲聊）
## 5. 动态江湖遭遇事件（正魔截杀 / 异宝天降 / 游方秘商）


static func build_all(reg: Node) -> void:
	build_bounty_board(reg)
	build_poi_settlements(reg)
	build_world_interactables(reg)
	spawn_roamers(reg)


# ============================================================
# 1. 六界悬赏榜（每界入口广场一座发光古风告示牌）
# ============================================================
static func build_bounty_board(reg: Node) -> void:
	var bp2: Vector2 = reg.def.get("bounty_pos", (reg.def["spawn"] as Vector2) + Vector2(-8, -10))
	var by: float = reg.ground_y(bp2.x, bp2.y)
	var bpos := Vector3(bp2.x, by, bp2.y)
	reg.bounty_board_pos = bpos

	var root := Node3D.new()
	root.name = "BountyBoard"
	root.position = bpos
	root.rotation.y = deg_to_rad(25.0)
	reg.add_child(root)

	var wood := Toon.make(Color(0.36, 0.21, 0.12), {"outline": true})
	var paper := Toon.make(Color(0.92, 0.85, 0.68), {"outline": true})
	var gold := Toon.make(Color(0.92, 0.74, 0.30), {"outline": true})
	var roof_c := Toon.make(Color(0.24, 0.30, 0.40), {"outline": true})

	for sx: float in [-1.25, 1.25]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.22, 3.2, 0.22)
		post.mesh = pm
		post.material_override = wood
		post.position = Vector3(sx, 1.6, 0.0)
		root.add_child(post)

	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 1.45, 0.14)
	board.mesh = bm
	board.material_override = wood
	board.position = Vector3(0.0, 2.0, 0.0)
	root.add_child(board)

	# 两侧贴满悬赏黄榜纸卷
	for sz: float in [-0.08, 0.08]:
		for px: float in [-0.72, 0.0, 0.72]:
			var sheet := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.54, 0.92, 0.02)
			sheet.mesh = sm
			sheet.material_override = paper
			sheet.position = Vector3(px, 2.0, sz)
			root.add_child(sheet)

	# 飞檐顶盖 + 金饰 + 暖光灯笼
	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(3.1, 0.24, 1.1)
	roof.mesh = rm
	roof.material_override = roof_c
	roof.position = Vector3(0.0, 3.25, 0.0)
	root.add_child(roof)

	var crest := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.1, 0.22, 0.18)
	crest.mesh = cm
	crest.material_override = gold
	crest.position = Vector3(0.0, 3.48, 0.0)
	root.add_child(crest)

	var lantern := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.22
	lm.height = 0.44
	lantern.mesh = lm
	lantern.material_override = Fx.glow_mat(Color(1.0, 0.86, 0.42))
	lantern.position = Vector3(1.42, 2.75, 0.0)
	root.add_child(lantern)

	var lbl := Label3D.new()
	lbl.text = "📜 六界悬赏榜"
	lbl.font = UiKit.body_font()
	lbl.font_size = 38
	lbl.pixel_size = 0.0085
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.outline_size = 10
	lbl.modulate = Color(1.0, 0.90, 0.48)
	lbl.position = Vector3(0.0, 4.15, 0.0)
	root.add_child(lbl)

	if reg.lighting:
		reg.lighting.register_point_light(bpos + Vector3(0.0, 3.1, 0.0), Color(1.0, 0.82, 0.42), 2.2, 14.0, true)

	reg.interactables.append({
		"node": root, "r": 4.2,
		"prompt": func():
			if GameState.is_bounty_complete():
				return "F 交还悬赏领取重赏【六界悬赏榜】"
			return "F 查看【六界悬赏榜】（接取委托 / 领赏）",
		"act": func(): open_bounty_board(reg),
	})


static func open_bounty_board(reg: Node) -> void:
	var gs := GameState
	var opts: Array = []
	var lines: Array = []
	lines.append("【%s · 悬赏告示牌】已完成悬赏：%d 次   当前灵石：%d   妖丹：%d" % [
		str(reg.def["name"]), gs.bounties_done, gs.lingshi, gs.beast_cores
	])
	if not gs.active_bounty.is_empty():
		var cur := int(gs.active_bounty.get("progress", 0))
		var tgt := int(gs.active_bounty.get("target", 1))
		lines.append("\n★ 当前悬赏：【%s】进度 %d / %d\n   %s" % [
			str(gs.active_bounty["title"]), cur, tgt, str(gs.active_bounty["desc"])
		])
		if gs.is_bounty_complete():
			opts.append(["🎉 交付悬赏 · 领取重赏！", func():
				var r := gs.claim_bounty()
				reg.hud.show_dialog("悬赏圆满交差", str(r["msg"]), [["再看悬赏榜", func(): open_bounty_board(reg)], ["收起"]])])
		else:
			opts.append(["放弃当前悬赏", func():
				gs.active_bounty = {}
				gs.changed.emit()
				open_bounty_board(reg)])
	lines.append("\n—— 本界最新委托（可随时接取，完成后点左上或回榜领奖）——")
	for b in gs.generate_bounties(reg.region_id):
		var b_copy: Dictionary = b
		lines.append("· 【%s】%s（赏：%d灵石 + 妖丹×%d + 丹药×2）" % [
			str(b["title"]), str(b["desc"]), int(b["reward_ls"]), int(b["reward_cores"])
		])
		opts.append(["揭榜：%s" % str(b["title"]), func():
			var r := gs.accept_bounty(b_copy)
			reg.hud.show_dialog("已揭榜", str(r["msg"]) + "\n\n" + str(b_copy["desc"]) + "\n提示：按 M 展开 2400m 大地图可一键自动御剑飞往各大子区域！", [["立刻启程"]])])
	opts.append(["离开"])
	reg.hud.show_dialog("六 界 悬 赏 榜", "\n".join(lines), opts)


# ============================================================
# 2. 35 座实景 3D 地标子区域建筑群（每界 5 座，告别空旷）
# ============================================================
static func build_poi_settlements(reg: Node) -> void:
	reg.pois.clear()
	var poi_defs: Array = reg.def.get("pois", [])
	for pd in poi_defs:
		var p2: Vector2 = pd["pos"]
		var py: float = reg.ground_y(p2.x, p2.y)
		var pos := Vector3(p2.x, py, p2.y)
		var rec := {
			"id": str(pd["id"]),
			"name": str(pd["name"]),
			"subtitle": str(pd.get("subtitle", "")),
			"pos": pos,
			"style": str(pd.get("style", "sect_outpost")),
		}
		reg.pois.append(rec)
		# 起点自带建筑群则只记录为地标并默认发现
		if bool(pd.get("built_in", false)):
			if not GameState.is_poi_discovered(reg.region_id, rec["id"]):
				GameState.discovered_pois["%s:%s" % [reg.region_id, rec["id"]]] = true
			continue

		_construct_settlement_geometry(reg, pos, rec["style"], rec["name"])

		# 聚落专属驻守 NPC（对话/切磋/赠礼/劫杀全部支持！）
		if pd.has("npc"):
			var nd: Dictionary = (pd["npc"] as Dictionary).duplicate(true)
			nd["pos"] = p2 + Vector2(6.5, 5.5)
			nd["yaw"] = 160.0
			reg._spawn_single_npc(nd)

		# 聚落守护妖兽或首领
		if pd.has("guard"):
			var gd: Dictionary = (pd["guard"] as Dictionary).duplicate(true)
			gd["pos"] = p2 + Vector2(-9.5, 11.0)
			if bool(gd.get("beast", false)):
				reg._spawn_beast(gd)
			else:
				reg._spawn_enemy(gd, "demon")


static func _construct_settlement_geometry(reg: Node, center: Vector3, style: String, title: String) -> void:
	var root := Node3D.new()
	root.position = center
	reg.add_child(root)

	# 脚下石板圆台（清晰界定聚落范围且无穿模）
	var pad := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 19.0
	pc.bottom_radius = 21.0
	pc.height = 0.35
	pc.radial_segments = 16
	pad.mesh = pc
	var pad_col := Color(0.56, 0.54, 0.48)
	if style == "cosmic_shrine":
		pad_col = Color(0.28, 0.22, 0.46)
	elif style == "sky_pavilion":
		pad_col = Color(0.90, 0.89, 0.84)
	elif style == "ruins_camp":
		pad_col = Color(0.36, 0.26, 0.24)
	pad.material_override = Toon.make(pad_col, {"outline": false})
	pad.position.y = 0.08
	root.add_child(pad)

	var accent := Color(1.0, 0.86, 0.42)
	match style:
		"sword_tomb":
			accent = Color(0.55, 0.92, 1.0)
			# 16 柄斜插巨剑环阵 + 中央发光剑意古碑
			var blade_mat := Toon.make(Color(0.72, 0.78, 0.86), {"outline": true})
			var hilt_mat := Toon.make(Color(0.45, 0.32, 0.16), {"outline": true})
			for i in 16:
				var ang := TAU * float(i) / 16.0
				var rad := 8.5 if i % 2 == 0 else 15.0
				var sx := cos(ang) * rad
				var sz := sin(ang) * rad
				var sy: float = float(reg.ground_y(center.x + sx, center.z + sz)) - center.y
				var sw := Node3D.new()
				sw.position = Vector3(sx, sy, sz)
				sw.rotation = Vector3(sin(ang) * 0.22, -ang, cos(ang) * 0.18)
				var h := 4.5 + float(i % 4) * 1.4
				var b := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.32, h, 0.10)
				b.mesh = bm
				b.material_override = blade_mat
				b.position.y = h * 0.5
				sw.add_child(b)
				var g := MeshInstance3D.new()
				var gm := BoxMesh.new()
				gm.size = Vector3(1.1, 0.16, 0.22)
				g.mesh = gm
				g.material_override = hilt_mat
				g.position.y = h - 0.55
				sw.add_child(g)
				root.add_child(sw)
			var stele := ModelLib.spawn("divine_monolith")
			stele.scale = Vector3.ONE * 1.15
			root.add_child(stele)
			var halo := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 4.6
			tm.outer_radius = 4.95
			halo.mesh = tm
			halo.material_override = Fx.glow_mat(accent)
			halo.position.y = 0.45
			root.add_child(halo)
		"herb_valley":
			accent = Color(0.45, 0.98, 0.72)
			# 中央丹亭 + 炼丹大鼎 + 4 座药圃灯笼 + 灵草晶簇
			var pav := ModelLib.spawn("pavilion")
			pav.scale = Vector3.ONE * 1.35
			pav.position = Vector3(0.0, 0.0, -7.0)
			root.add_child(pav)
			reg._add_cylinder_collider(center + Vector3(0, 0, -7.0), 3.6, 5.0)
			var cauldron := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 1.45
			cm.bottom_radius = 1.15
			cm.height = 1.85
			cauldron.mesh = cm
			cauldron.material_override = Toon.make(Color(0.68, 0.48, 0.22), {"outline": true})
			cauldron.position = Vector3(0.0, 0.95, 2.5)
			root.add_child(cauldron)
			var fire := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.75
			fm.height = 1.2
			fire.mesh = fm
			fire.material_override = Fx.glow_mat(Color(0.36, 1.0, 0.76))
			fire.position = Vector3(0.0, 2.1, 2.5)
			root.add_child(fire)
			for i in 6:
				var ang := TAU * float(i) / 6.0
				var lp := Vector3(cos(ang) * 12.5, 0.0, sin(ang) * 12.5)
				var ln := ModelLib.spawn("stone_lantern")
				ln.position = lp
				root.add_child(ln)
				var hb: Node3D = reg._make_herb()
				hb.position = lp * 0.65
				root.add_child(hb)
		"town_market":
			accent = Color(1.0, 0.80, 0.36)
			# 牌坊入口 + 双凉亭 + 4 间坊市布棚 + 篝火炉
			var gate := ModelLib.spawn("paifang_gate")
			gate.position = Vector3(0.0, 0.0, 14.0)
			gate.scale = Vector3.ONE * 1.15
			root.add_child(gate)
			for sx: float in [-10.0, 10.0]:
				var pv := ModelLib.spawn("pavilion")
				pv.position = Vector3(sx, 0.0, -7.0)
				pv.scale = Vector3.ONE * 1.1
				root.add_child(pv)
				reg._add_cylinder_collider(center + Vector3(sx, 0, -7.0), 3.0, 4.5)
			var wood := Toon.make(Color(0.46, 0.28, 0.16), {"outline": true})
			var stall_cols := [Color(0.76, 0.24, 0.20), Color(0.24, 0.52, 0.62), Color(0.78, 0.56, 0.22), Color(0.58, 0.22, 0.34)]
			for idx in 4:
				var ang := float(idx) * PI * 0.5 + 0.55
				var st := Node3D.new()
				st.position = Vector3(cos(ang) * 11.5, 0.0, sin(ang) * 11.5)
				st.rotation.y = -ang + PI * 0.5
				var roof := MeshInstance3D.new()
				var rbm := BoxMesh.new()
				rbm.size = Vector3(4.2, 0.28, 2.6)
				roof.mesh = rbm
				roof.material_override = Toon.make(stall_cols[idx], {"outline": true})
				roof.position.y = 2.9
				st.add_child(roof)
				for px: float in [-1.8, 1.8]:
					var p := MeshInstance3D.new()
					var pbm := BoxMesh.new()
					pbm.size = Vector3(0.22, 2.9, 0.22)
					p.mesh = pbm
					p.material_override = wood
					p.position = Vector3(px, 1.45, 0.0)
					st.add_child(p)
				root.add_child(st)
			_add_campfire(root, Vector3(0.0, 0.15, 2.0))
		"ruins_camp":
			accent = Color(1.0, 0.44, 0.32)
			var tmpl := ModelLib.spawn("shattered_temple")
			tmpl.scale = Vector3.ONE * 1.5
			tmpl.position = Vector3(0.0, 0.0, -9.0)
			root.add_child(tmpl)
			reg._add_cylinder_collider(center + Vector3(0, 0, -9.0), 4.5, 6.0)
			for i in 4:
				var ang := TAU * float(i) / 4.0 + 0.4
				var ob := ModelLib.spawn("blood_obelisk" if reg.region_id in ["luoxia", "mojie"] else "beast_totem")
				ob.position = Vector3(cos(ang) * 12.5, 0.0, sin(ang) * 12.5)
				ob.scale = Vector3.ONE * 1.35
				root.add_child(ob)
			_add_campfire(root, Vector3(0.0, 0.15, 2.5))
		"sky_pavilion":
			accent = Color(1.0, 0.92, 0.56)
			var arch := ModelLib.spawn("immortal_arch")
			arch.position = Vector3(0.0, 0.0, 12.0)
			arch.scale = Vector3.ONE * 1.35
			root.add_child(arch)
			var pal := ModelLib.spawn("pavilion")
			pal.position = Vector3(0.0, 0.0, -5.0)
			pal.scale = Vector3.ONE * 1.85
			root.add_child(pal)
			reg._add_cylinder_collider(center + Vector3(0, 0, -5.0), 4.2, 6.0)
			for i in 4:
				var ang := TAU * float(i) / 4.0 + PI * 0.25
				var jp := ModelLib.spawn("jade_pillar")
				jp.position = Vector3(cos(ang) * 13.0, 0.0, sin(ang) * 13.0)
				jp.scale = Vector3.ONE * 1.5
				root.add_child(jp)
		"cosmic_shrine":
			accent = Color(0.84, 0.62, 1.0)
			var sh := ModelLib.spawn("shattered_temple")
			sh.position = Vector3(0.0, 0.0, -6.0)
			sh.scale = Vector3.ONE * 1.85
			root.add_child(sh)
			for i in 6:
				var ang := TAU * float(i) / 6.0
				var mn := ModelLib.spawn("divine_monolith")
				mn.position = Vector3(cos(ang) * 14.0, 0.0, sin(ang) * 14.0)
				mn.scale = Vector3.ONE * 1.55
				root.add_child(mn)
		_:
			# sect_outpost 宗门/王庭分殿
			accent = Color(0.95, 0.84, 0.48)
			var main_p := ModelLib.spawn("pavilion")
			main_p.scale = Vector3.ONE * 1.75
			main_p.position = Vector3(0.0, 0.0, -6.0)
			root.add_child(main_p)
			reg._add_cylinder_collider(center + Vector3(0, 0, -6.0), 4.0, 6.0)
			var pgate := ModelLib.spawn("underworld_torii" if reg.region_id == "mingjie" else ("demon_citadel_gate" if reg.region_id == "mojie" else "paifang_gate"))
			pgate.position = Vector3(0.0, 0.0, 13.0)
			pgate.scale = Vector3.ONE * 1.25
			root.add_child(pgate)
			for sx: float in [-9.0, 9.0]:
				var ln := ModelLib.spawn("stone_lantern")
				ln.position = Vector3(sx, 0.0, 8.0)
				root.add_child(ln)

	# 远距可见高空地标灯牌（方便御剑与徒步远眺发现！）
	var sign_lbl := Label3D.new()
	sign_lbl.text = "✦ " + title
	sign_lbl.font = UiKit.body_font()
	sign_lbl.font_size = 54
	sign_lbl.pixel_size = 0.018
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.outline_size = 12
	sign_lbl.modulate = accent
	sign_lbl.position = Vector3(0.0, 14.5, 0.0)
	root.add_child(sign_lbl)

	if reg.lighting:
		reg.lighting.register_point_light(center + Vector3(0.0, 5.0, 0.0), accent, 3.0, 26.0, true)


static func _add_campfire(parent: Node3D, pos: Vector3) -> void:
	var base := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 1.15
	cm.height = 0.35
	base.mesh = cm
	base.material_override = Toon.make(Color(0.32, 0.28, 0.26), {"outline": true})
	base.position = pos
	parent.add_child(base)
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.55
	fm.height = 1.15
	flame.mesh = fm
	flame.material_override = Fx.glow_mat(Color(1.0, 0.58, 0.18))
	flame.position = pos + Vector3(0.0, 0.65, 0.0)
	parent.add_child(flame)
	var tw := flame.create_tween().set_loops()
	tw.tween_property(flame, "scale", Vector3(1.12, 1.26, 1.12), 0.45)
	tw.tween_property(flame, "scale", Vector3(0.92, 0.90, 0.92), 0.45)


# ============================================================
# 3. 14 处野外 3D 交互灵物（5 灵石矿脉 / 5 上古宝箱 / 4 悟道残碑）
# ============================================================
static func build_world_interactables(reg: Node) -> void:
	reg.world_treasures.clear()
	var sp2: Vector2 = reg.def["spawn"]
	var kinds := [
		"vein", "vein", "vein", "vein", "vein",
		"chest", "chest", "chest", "chest", "chest",
		"stele", "stele", "stele", "stele",
	]
	var poi_list: Array = reg.pois
	for idx in kinds.size():
		var kind: String = kinds[idx]
		var pos := Vector3.ZERO
		var ok := false
		# 前几处优先布设在各子区域周边 25~65m，让每个子区域立刻有宝可挖；其余散布 2400m 全图
		if idx < poi_list.size() * 2 and not poi_list.is_empty():
			var p_anchor: Vector3 = poi_list[idx % poi_list.size()]["pos"]
			for _t in 18:
				var ang: float = reg._rng.randf() * TAU
				var dist: float = reg._rng.randf_range(22.0, 68.0)
				var x := p_anchor.x + cos(ang) * dist
				var z := p_anchor.z + sin(ang) * dist
				if absf(x) < TerrainGen.HALF * 0.88 and absf(z) < TerrainGen.HALF * 0.88 and reg.terrain.zone_at(x, z) != "lake":
					pos = Vector3(x, reg.ground_y(x, z), z)
					ok = true
					break
		if not ok:
			for _t in 60:
				var x: float = reg._rng.randf_range(-TerrainGen.HALF * 0.82, TerrainGen.HALF * 0.82)
				var z: float = reg._rng.randf_range(-TerrainGen.HALF * 0.82, TerrainGen.HALF * 0.82)
				if Vector2(x, z).distance_to(sp2) < 35.0:
					continue
				if reg.terrain.is_scatter_ok(x, z, 0.84):
					pos = Vector3(x, reg.ground_y(x, z), z)
					ok = true
					break
		if not ok:
			continue
		var node := _make_world_node(kind)
		node.position = pos
		reg.add_child(node)
		var rec := {"node": node, "kind": kind, "used": false, "pos": pos}
		reg.world_treasures.append(rec)
		var n_ref := node
		var r_ref := rec
		var k_copy := kind
		reg.interactables.append({
			"node": node, "r": 3.6,
			"prompt": func():
				if r_ref["used"] or not is_instance_valid(n_ref) or not n_ref.visible:
					return ""
				if k_copy == "vein":
					return "F 开采【灵石晶脉】（得灵石与矿精）"
				elif k_copy == "chest":
					return "F 开启【上古玄金宝箱】"
				return "F 参悟【太古悟道残碑】",
			"act": func(): _interact_world_node(reg, r_ref),
		})


static func _make_world_node(kind: String) -> Node3D:
	var n := Node3D.new()
	match kind:
		"vein":
			var cmat := Fx.glow_mat(Color(0.36, 0.94, 0.88))
			for i in 5:
				var cr := MeshInstance3D.new()
				var cm := PrismMesh.new()
				var h := 0.85 + float(i % 3) * 0.45
				cm.size = Vector3(0.42, h, 0.42)
				cr.mesh = cm
				cr.material_override = cmat
				var ang := TAU * float(i) / 5.0
				cr.position = Vector3(cos(ang) * 0.48, h * 0.42, sin(ang) * 0.48)
				cr.rotation = Vector3(sin(ang) * 0.25, ang, -cos(ang) * 0.25)
				n.add_child(cr)
		"chest":
			var body := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.15, 0.68, 0.72)
			body.mesh = bm
			body.material_override = Toon.make(Color(0.56, 0.34, 0.14), {"outline": true})
			body.position.y = 0.36
			n.add_child(body)
			var lid := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(1.22, 0.22, 0.78)
			lid.mesh = lm
			lid.material_override = Toon.make(Color(0.95, 0.76, 0.28), {"outline": true})
			lid.position.y = 0.78
			n.add_child(lid)
			var gem := MeshInstance3D.new()
			var gm := SphereMesh.new()
			gm.radius = 0.16
			gm.height = 0.32
			gem.mesh = gm
			gem.material_override = Fx.glow_mat(Color(1.0, 0.88, 0.38))
			gem.position = Vector3(0.0, 1.35, 0.0)
			n.add_child(gem)
		_:
			var slab := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(1.1, 3.2, 0.35)
			slab.mesh = sm
			slab.material_override = Toon.make(Color(0.38, 0.42, 0.48), {"outline": true})
			slab.position.y = 1.6
			n.add_child(slab)
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.82
			tm.outer_radius = 0.94
			ring.mesh = tm
			ring.material_override = Fx.glow_mat(Color(1.0, 0.84, 0.42))
			ring.position.y = 2.6
			n.add_child(ring)
	return n


static func _interact_world_node(reg: Node, rec: Dictionary) -> void:
	if rec["used"]:
		return
	rec["used"] = true
	var n: Node3D = rec["node"]
	if is_instance_valid(n):
		n.visible = false
	var gs := GameState
	var am := reg.get_node_or_null("/root/AudioMgr")
	match str(rec["kind"]):
		"vein":
			var ls: int = 40 + gs.realm_idx * 22 + int(reg._rng.randi_range(0, 35))
			gs.lingshi += ls
			gs.veins_mined += 1
			var extra := ""
			if float(reg._rng.randf()) < 0.45:
				gs.beast_cores += 1
				extra = "、地脉妖晶(妖丹+1)"
			gs.advance_bounty("gather", 1)
			if am and am.has_method("play_sfx"):
				am.play_sfx("alchemy")
			Fx.burst(rec["pos"] + Vector3(0, 1.0, 0), Color(0.36, 0.96, 0.88), 1.4, 0.5)
			gs.say("⛏ 开采灵石晶脉！获灵石 +%d%s" % [ls, extra], Color(0.46, 0.98, 0.90))
			# 灵矿 120 秒后再生
			reg.get_tree().create_timer(120.0).timeout.connect(func():
				if is_instance_valid(n):
					n.visible = true
					rec["used"] = false)
		"chest":
			var ls: int = 65 + gs.realm_idx * 30 + int(reg._rng.randi_range(0, 45))
			gs.lingshi += ls
			gs.chests_opened += 1
			gs.pills["huiyuan"] = int(gs.pills.get("huiyuan", 0)) + 1
			var loot := EncounterGen.grant_random_loot(reg.region_id, "any", 0)
			gs.advance_bounty("gather", 1)
			if am and am.has_method("play_sfx"):
				am.play_sfx("breakthrough")
			Fx.burst(rec["pos"] + Vector3(0, 1.0, 0), Color(1.0, 0.88, 0.40), 1.8, 0.6)
			gs.say("🎁 开启上古宝箱！灵石 +%d · 回元丹×1 · %s" % [ls, loot], Color(1.0, 0.88, 0.42))
		_:
			if gs.equipped_xinfa != "":
				gs.add_xiuwei(gs.required() * 0.16, "参悟古碑")
			else:
				gs.learn_xinfa("tuna_canpian", true)
			gs.gongde += 2
			gs.advance_bounty("explore", 1)
			if am and am.has_method("play_sfx"):
				am.play_sfx("breakthrough")
			Fx.ring(rec["pos"], Color(1.0, 0.86, 0.45), 5.0, 0.8)
			gs.say("🪨 参悟【太古悟道残碑】！道韵灌顶，修为大涨！", Color(1.0, 0.92, 0.56))


# ============================================================
# 4. 巡游漫步生灵（活的世界：道路走动巡逻 + 对话/切磋/赠礼/劫杀）
# ============================================================
static func spawn_roamers(reg: Node) -> void:
	reg.roamers.clear()
	for rd in reg.def.get("roamers", []):
		var pts: Array = rd.get("pts", [])
		if pts.size() < 2:
			continue
		var nd: Dictionary = {
			"kind": str(rd.get("kind", "storyteller")),
			"name": str(rd["name"]),
			"pos": pts[0],
			"yaw": 0.0,
			"realm": int(rd.get("realm", 1)),
			"stage": int(rd.get("stage", 0)),
			"model": str(rd.get("model", "")),
		}
		var f: Fighter = reg._spawn_single_npc(nd)
		if f:
			reg.roamers.append({"fighter": f, "pts": pts, "idx": 1, "wait": 0.0})


static func tick_roamers(reg: Node, delta: float) -> void:
	for r in reg.roamers:
		var f: Fighter = r["fighter"]
		if f == null or not is_instance_valid(f) or not f.is_alive():
			continue
		# 正在战斗/切磋或玩家靠近交谈时停步面向玩家
		if f.team != "neutral" or f.state != Fighter.S.FREE:
			continue
		if reg.player and f.global_position.distance_to(reg.player.global_position) < 5.0:
			f.velocity = Vector3.ZERO
			f.anim.speed = 0.0
			f.face_dir(reg.player.global_position - f.global_position)
			continue
		if float(r["wait"]) > 0.0:
			r["wait"] = float(r["wait"]) - delta
			f.anim.speed = 0.0
			continue
		var pts: Array = r["pts"]
		var tgt2: Vector2 = pts[int(r["idx"])]
		var to := Vector3(tgt2.x - f.global_position.x, 0.0, tgt2.y - f.global_position.z)
		if to.length() < 3.5:
			r["idx"] = (int(r["idx"]) + 1) % pts.size()
			r["wait"] = float(reg._rng.randf_range(2.2, 4.8))
			f.anim.speed = 0.0
			continue
		var dir := to.normalized()
		var spd := 3.6
		f.global_position.x += dir.x * spd * delta
		f.global_position.z += dir.z * spd * delta
		f.global_position.y = float(reg.ground_y(f.global_position.x, f.global_position.z)) + 0.1
		f.face_dir(dir)
		f.anim.speed = spd


# ============================================================
# 5. 2400m 地标初探检测 + 动态江湖遭遇事件（正魔截杀 / 异宝天降 / 游方秘商）
# ============================================================
static func tick_poi_discovery(reg: Node) -> void:
	if reg.player == null or not is_instance_valid(reg.player):
		return
	var ppos: Vector3 = reg.player.global_position
	for p in reg.pois:
		var pid: String = p["id"]
		if GameState.is_poi_discovered(reg.region_id, pid):
			continue
		var dist := Vector2(ppos.x - p["pos"].x, ppos.z - p["pos"].z).length()
		if dist < 85.0:
			var res := GameState.discover_poi(reg.region_id, pid, str(p["name"]))
			if bool(res["fresh"]):
				var cnt := GameState.region_discovery_counts(reg.region_id)
				var am := reg.get_node_or_null("/root/AudioMgr")
				if am and am.has_method("play_sfx"):
					am.play_sfx("breakthrough")
				reg.hud.banner("初探 · %s" % str(p["name"]), "%s · 本界探索度 %d/%d（灵石 +%d）" % [str(p["subtitle"]), cnt.x, cnt.y, int(res["ls"])])


static func trigger_dynamic_event(reg: Node, forced_kind := "") -> bool:
	if reg.player == null or not is_instance_valid(reg.player):
		return false
	if reg.sparring or reg.in_trial or reg._in_secret_trial:
		return false
	# 清理旧事件光柱
	if reg.active_event_beam and is_instance_valid(reg.active_event_beam):
		reg.active_event_beam.queue_free()
		reg.active_event_beam = null

	var ppos: Vector3 = reg.player.global_position
	var fwd: Vector3 = reg.player.forward()
	var epos := Vector3.ZERO
	var found := false
	for _i in 24:
		var ang: float = float(reg._rng.randf_range(-0.9, 0.9))
		var dir: Vector3 = fwd.rotated(Vector3.UP, ang)
		var d: float = float(reg._rng.randf_range(42.0, 82.0))
		var x := clampf(ppos.x + dir.x * d, -TerrainGen.HALF * 0.85, TerrainGen.HALF * 0.85)
		var z := clampf(ppos.z + dir.z * d, -TerrainGen.HALF * 0.85, TerrainGen.HALF * 0.85)
		if reg.terrain.zone_at(x, z) != "lake":
			epos = Vector3(x, float(reg.ground_y(x, z)), z)
			found = true
			break
	if not found:
		return false

	var kind := forced_kind
	if kind == "":
		var pool := ["clash", "treasure", "peddler"]
		kind = pool[int(reg._rng.randi()) % pool.size()]

	var ev_title := ""
	var col := Color(1.0, 0.82, 0.36)
	var r_lv := maxi(GameState.realm_idx, 0)
	match kind:
		"clash":
			ev_title = "江湖遭遇 · 正魔截杀"
			col = Color(1.0, 0.42, 0.36)
			var ally: Fighter = reg._spawn_enemy({"name": "遇险散修", "pos": Vector2(epos.x - 4.0, epos.z), "realm": r_lv, "stage": 1}, "zheng")
			ally.set_meta("no_respawn", true)
			for k in 2:
				var raider: Fighter = reg._spawn_enemy({"name": "劫道血煞魔修", "pos": Vector2(epos.x + 5.0, epos.z + float(k * 5 - 2)), "realm": r_lv, "stage": 1 + k}, "demon")
				raider.set_meta("no_respawn", true)
				raider.target = ally
				ally.target = raider
			GameState.say("⚡ 前方突发【正魔截杀】！可出手相救正道散修，或坐收渔利！", col)
		"treasure":
			ev_title = "天降异宝 · 妖兽护宝"
			col = Color(1.0, 0.88, 0.38)
			var beast: Fighter = reg._spawn_beast({"name": "护宝狂暴灵兽", "pos": Vector2(epos.x + 4.0, epos.z), "realm": r_lv, "stage": 2, "tint": Color(1.0, 0.78, 0.32)})
			beast.set_meta("no_respawn", true)
			var chest := _make_world_node("chest")
			chest.position = epos
			reg.add_child(chest)
			var rec := {"node": chest, "kind": "chest", "used": false, "pos": epos}
			reg.world_treasures.append(rec)
			reg.interactables.append({
				"node": chest, "r": 3.8,
				"prompt": func(): return "F 开启【天降异宝匣】" if not rec["used"] else "",
				"act": func():
					_interact_world_node(reg, rec)
					GameState.events_cleared += 1,
			})
			GameState.say("✨ 霞光贯空！前方【天降异宝】，速去斩兽夺宝！", col)
		_:
			ev_title = "奇遇行商 · 游方秘贾"
			col = Color(0.54, 0.94, 1.0)
			var merch: Fighter = reg._spawn_single_npc({"kind": "canyon_black", "name": "游方秘商·玄冥", "pos": Vector2(epos.x, epos.z), "yaw": 0.0, "realm": r_lv + 1, "stage": 1, "model": "elder_sage"})
			if merch:
				merch.set_meta("dynamic_event", true)
			GameState.say("🏮 荒野偶遇【游方秘商·玄冥】！携带罕见高阶秘籍与破界令牌！", col)

	reg.active_event_pos = epos
	reg.active_event_title = ev_title
	# 竖起 90m 事件信号霞光柱（60 秒后自动淡消）
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 1.4
	cyl.height = 95.0
	beam.mesh = cyl
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(col.r, col.g, col.b, 0.26)
	bm.emission_enabled = true
	bm.emission = col
	bm.emission_energy_multiplier = 2.0
	beam.material_override = bm
	beam.position = epos + Vector3(0.0, 47.5, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reg.add_child(beam)
	reg.active_event_beam = beam
	reg.hud.banner(ev_title, "已在小雷达与大地图标出霞光信号")
	reg.get_tree().create_timer(75.0).timeout.connect(func():
		if is_instance_valid(beam):
			beam.queue_free())
	return true
