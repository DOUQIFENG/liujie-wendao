"""
gen_extra_chars.py — 《六界问道》v0.6.0 差异化角色与荒野妖兽 3D 骨骼模型生成脚本 (Blender 5.x)

生成并导出 5 套全新高辨识度国风三渲二蒙皮角色/妖兽资产（.blend + .glb）：
  1. elder_sage    : 仙风道骨长老 / 讲书老者 / 邋遢道人（长银须、鹤氅道袍、青铜玉簪、葫芦腰饰）
  2. fairy_maiden  : 瑶池仙子 / 孟婆 / 灵韵女修（纤腰双云髻、樱金飘带、凌空披帛、白玉绯樱长裙）
  3. fox_demon     : 妖界九尾狐妖（灵动狐耳、三条发光蓬松狐尾随 RobeBack 摆动、翠金短衣丝带、琥珀竖瞳）
  4. boss_warlord  : 镇界霸主 / 魔尊 / 天将（1.28x 巍峨身躯、黑金重甲、双角帝冠金核、宽幅血色披风）
  5. spirit_beast  : 荒野妖兽 / 灵狼麒麟（非人形四足猛兽骨骼 + 21 套 ProcAnim 完整四足动作烘焙）

用法:
    blender -b --factory-startup -P art/blender/gen_extra_chars.py -- [--out <glb目录>] [--blend <blend目录>] [--only a,b]
"""
import argparse
import math
import os
import sys
import time

import bpy
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib_mesh import *  # noqa: F401,F403
from gen_assets import (
    DEFAULT_OUT,
    DEFAULT_BLEND,
    HEAD_Z,
    SHOULDER_Z,
    HIP_JOINT_Z,
    HIPS_Z,
    ROBE_Z,
    LEG_X,
    ARM_X,
    HEAD_RINGS_BASE,
    clamp01,
    geo_filter,
    ring_at,
    surf_path,
    front_path,
    build_sculpted_head,
    add_anime_face,
)
from rig_character import rig_and_animate_character, _smooth01, _add_weight, _normalize_weights


# =============================================================================
# 人形角色共享辅助模块
# =============================================================================
def _strand_front(hs, specs, widths, thick, lift=0.010):
    pts, nrms = front_path(hs, specs, 0.0, sub=0)
    if len(pts) < 2:
        return Geo()
    out = [p + n * (lift + thick[i] * 0.6) for i, (p, n) in enumerate(zip(pts, nrms))]
    rad = [(w, t) for w, t in zip(widths[:len(out)], thick[:len(out)])]
    return sweep(out, rad, seg=5, normals=nrms, smooth_sub=1)


def _hair_cap(hr, head_z, rx_scale=1.0, ry_scale=1.0, pad=0.014, keep_fn=None):
    cap_rings = [
        (head_z + z, rx * rx_scale + pad, ry * ry_scale + pad, cx, cy + 0.005)
        for z, rx, ry, cx, cy in hr if z >= 0.095
    ]
    cap = loft(cap_rings, seg=22, cap_bottom=False, cap_top=0.012, smooth_sub=1)
    if keep_fn is None:
        def keep_fn(c):
            zr = c.z - head_z
            return zr > 0.245 or c.y > 0.0 or (abs(c.x) > 0.074 * rx_scale and zr > 0.12 and c.y > -0.055)
    return geo_filter(cap, keep_fn)


def _build_standard_arms(SC, W, torso, cfg, arm_x, style="standard"):
    fl = cfg["sleeve_flare"]
    slim = 0.86 if style == "fairy" else (0.92 if style == "fox" else (1.10 if style == "warlord" else 1.0))
    base_sleeve = [
        (+.052, .018 * slim, .020 * slim, 0, 0),
        (+.042, .040 * slim, .042 * slim, 0, 0),
        (+.022, .054 * slim, .056 * slim, 0, 0),
        (-.020, .058 * slim, .060 * slim, .002, 0),
        (-.120, .058 * slim, .068 * slim, .006, 0),
        (-.240, .060 * slim, .086 * slim, .010, .004),
        (-.360, .064 * slim, .110 * slim, .015, .010),
        (-.460, .068 * slim, .132 * slim, .019, .016),
        (-.535, .070 * slim, .146 * slim, .021, .020),
    ]
    sleeve = [
        (z, rx, .056 * slim + (ry - .056 * slim) * fl if z < 0 else ry, cx * fl, cy * fl)
        for z, rx, ry, cx, cy in base_sleeve
    ]
    arms_map = {}
    for s, nm in ((1, "ArmL"), (-1, "ArmR")):
        px = s * arm_x
        pz = SHOULDER_Z
        mb = MB(nm)
        mb.push(SC)
        rings = sorted([(pz + z, rx, ry, px + s * cx, cy) for z, rx, ry, cx, cy in sleeve], key=lambda r: r[0])
        g = loft_shell(rings, 0.010, seg=14, exp=2.2, cap_top=True, inner_rings=3, smooth_sub=0)
        mb.add(g, {"outer": cfg["robe"], "top": cfg["robe"], "inner": cfg["inner"], "rim": cfg["cuff"]})
        r0 = ring_at(rings, pz - 0.545)
        r1 = ring_at(rings, pz - 0.465)
        cuff = loft_shell(
            [(pz - 0.548, r0[1] + 0.007, r0[2] + 0.007, r0[3], r0[4]),
             (pz - 0.465, r1[1] + 0.006, r1[2] + 0.006, r1[3], r1[4])],
            0.015, seg=14, exp=2.2, cap_top=False,
        )
        mb.add(cuff, cfg["cuff"])

        if style == "elder":
            # 青铜袖口细金边
            r_edge = ring_at(rings, pz - 0.542)
            mb.add(loft_shell(
                [(pz - 0.550, r_edge[1] + 0.009, r_edge[2] + 0.009, r_edge[3], r_edge[4]),
                 (pz - 0.534, r_edge[1] + 0.009, r_edge[2] + 0.009, r_edge[3], r_edge[4])],
                0.012, seg=14, exp=2.2, cap_top=False), "metal_bronze")

        elif style == "fairy":
            # 仙子袖口金丝镶边与手腕玉镯
            r_edge = ring_at(rings, pz - 0.540)
            mb.add(loft_shell(
                [(pz - 0.550, r_edge[1] + 0.008, r_edge[2] + 0.008, r_edge[3], r_edge[4]),
                 (pz - 0.532, r_edge[1] + 0.008, r_edge[2] + 0.008, r_edge[3], r_edge[4])],
                0.011, seg=14, exp=2.2, cap_top=False), "metal_gold_bright")
            bangle = torus(0.030, 0.0045, seg=14, rseg=5)
            bangle.transform(T(px, 0, pz - 0.575))
            mb.add(bangle, "jade_green")

        elif style == "fox":
            # 狐妖贴身护腕 + 金环 + 翠玉腕饰
            br = loft([(pz - 0.595, .031, .034, px, 0), (pz - 0.515, .037, .040, px, 0),
                       (pz - 0.435, .040, .043, px, 0)], seg=12, cap_bottom=True, cap_top=True)
            mb.add(br, "robe_inner_jade_d")
            for bz in (pz - 0.585, pz - 0.490):
                bangle = torus(0.038, 0.0045, seg=14, rseg=5)
                bangle.transform(T(px, 0, bz))
                mb.add(bangle, "metal_gold_bright")

        elif style == "warlord":
            # 霸主重装肘甲、黑金臂铠与符文光带
            elb = uvsphere(1.0, 10, 6)
            elb.transform(T(px + s * 0.048, 0.025, pz - 0.285) @ R('Y', s * 20) @ S(0.045, 0.055, 0.068))
            mb.add(elb, "metal_obsidian")
            elb_rim = torus(0.048, 0.008, seg=12, rseg=5)
            elb_rim.transform(T(px + s * 0.045, 0.025, pz - 0.285) @ R('Y', 90))
            mb.add(elb_rim, "metal_gold_dark")
            br = loft([(pz - 0.605, .044, .048, px, 0), (pz - 0.505, .054, .058, px, 0),
                       (pz - 0.410, .056, .060, px, 0)], seg=12, exp=2.4, cap_bottom=True, cap_top=True)
            mb.add(br, "metal_obsidian")
            mb.add(loft_shell([(pz - 0.560, .053, .057, px, 0), (pz - 0.542, .054, .058, px, 0)],
                              0.008, seg=12, exp=2.4, cap_top=False), "glow_gold")
            mb.add(loft_shell([(pz - 0.435, .059, .063, px, 0), (pz - 0.415, .060, .064, px, 0)],
                              0.010, seg=12, exp=2.4, cap_top=False), "metal_gold_dark")

        # 前臂内袖与手掌
        mb.add(loft([(pz - 0.585, .024 * slim, .028 * slim, px, 0),
                     (pz - 0.420, .034 * slim, .040 * slim, px, 0)], seg=10), cfg["inner"])
        hx = px - s * 0.004
        hand_mat = "metal_obsidian" if style == "warlord" else cfg["skin"]
        hs = 0.88 if style == "fairy" else (1.08 if style == "warlord" else 1.0)
        hand = [
            (-.735, .010 * hs, .016 * hs), (-.715, .016 * hs, .030 * hs), (-.690, .019 * hs, .040 * hs),
            (-.650, .021 * hs, .045 * hs), (-.610, .022 * hs, .040 * hs), (-.585, .021 * hs, .030 * hs),
            (-.565, .020 * hs, .026 * hs),
        ]
        hand = sorted([(pz + z, rx, ry, hx, -0.004) for z, rx, ry in hand], key=lambda r: r[0])
        mb.add(loft(hand, seg=10, cap_bottom=0.006, cap_top=True), hand_mat)
        th = sweep(
            [(hx - s * 0.010, -0.026, pz - 0.600),
             (hx - s * 0.016, -0.046, pz - 0.630),
             (hx - s * 0.014, -0.054, pz - 0.662)],
            [(.011 * hs, .011 * hs), (.010 * hs, .009 * hs), (0, 0)], seg=6,
        )
        mb.add(th, hand_mat)
        if style == "warlord":
            kp = box((0.028, 0.068, 0.032), (hx + s * 0.014, -0.005, pz - 0.645), bevel=0.005, segs=1)
            mb.add(kp, "metal_gold_dark")
        arms_map[nm] = mb.build(W((px, 0, pz)), torso)
    return arms_map


def _build_standard_legs(SC, W, hips, cfg, leg_x=LEG_X, style="standard"):
    slim = 0.88 if style == "fairy" else (0.93 if style == "fox" else (1.10 if style == "warlord" else 1.0))
    legs_map = {}
    for s, nm in ((1, "LegL"), (-1, "LegR")):
        px = s * leg_x
        mb = MB(nm)
        mb.push(SC)
        mb.add(loft([
            (0.30, .050 * slim, .052 * slim, px, 0),
            (0.45, .056 * slim, .058 * slim, px, 0),
            (0.55, .062 * slim, .064 * slim, px, 0),
            (0.75, .075 * slim, .078 * slim, px, 0),
            (0.93, .085 * slim, .088 * slim, px, 0),
        ], seg=10), cfg["inner"])
        boot_mat = "metal_obsidian" if style == "warlord" else cfg["boot"]
        mb.add(loft([
            (0.05, .050 * slim, .060 * slim, px, -0.008),
            (0.20, .054 * slim, .056 * slim, px, 0),
            (0.34, .060 * slim, .062 * slim, px, 0),
            (0.36, .063 * slim, .065 * slim, px, 0),
        ], seg=10), boot_mat)
        mb.add(loft_shell(
            [(0.33, .067 * slim, .069 * slim, px, 0), (0.375, .066 * slim, .068 * slim, px, 0)],
            0.012, seg=10, cap_top=False), cfg["trim"])

        if style == "warlord":
            # 霸主护膝与重甲胫甲
            greave = loft([
                (0.14, .066, .072, px, -0.010),
                (0.36, .074, .078, px, -0.008),
                (0.48, .078, .082, px, -0.012),
            ], seg=10, exp=2.3, cap_bottom=True, cap_top=True)
            mb.add(greave, "metal_obsidian")
            knee = uvsphere(1.0, 10, 6)
            knee.transform(T(px, -0.072, 0.495) @ S(0.052, 0.036, 0.064))
            mb.add(knee, "metal_gold_dark")
            kgem = disc_shape(0.012, 0.018, 4, 0.006)
            kgem.transform(frame_matrix((px, -0.106, 0.495), (0, -1, 0)))
            mb.add(kgem, "glow_gold", smooth=False)

        foot = [
            (-0.06, .034 * slim, .028 * slim, 0, .040),
            (-0.045, .044 * slim, .042 * slim, 0, .045),
            (0.0, .050 * slim, .055 * slim, 0, .055),
            (0.05, .052 * slim, .045 * slim, 0, .045),
            (0.10, .050 * slim, .036 * slim, 0, .037),
            (0.145, .040 * slim, .028 * slim, 0, .032),
            (0.175, .022 * slim, .020 * slim, 0, .036),
        ]
        fg = loft(foot, seg=10, cap_bottom=0.006, cap_top=0.014, smooth_sub=0)
        fg.transform(Matrix(((1, 0, 0, px), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))))
        fg.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
        mb.add(fg, lambda c, n, t: "sole" if n.z < -0.8 else boot_mat)
        legs_map[nm] = mb.build(W((px, 0, HIP_JOINT_Z)), hips)
    return legs_map


def _build_double_sided_cloth(grid_pts, thick=0.007, hem_rows=1):
    """从二维网格点阵 [row][col] (row: 上->下, col: +X左 -> -X右) 构建双面有厚度披风/飘带。
    正面朝 +Y（后方），背面朝 -Y，tags: 'outer' / 'inner' / 'hem' / 'rim'。"""
    nr = len(grid_pts)
    nc = len(grid_pts[0])
    # 估算每个网格点的法线（朝后 +Y）
    nrms = []
    for r in range(nr):
        row_n = []
        for c in range(nc):
            r0, r1 = max(0, r - 1), min(nr - 1, r + 1)
            c0, c1 = max(0, c - 1), min(nc - 1, c + 1)
            du = grid_pts[r][c1] - grid_pts[r][c0]  # +X -> -X
            dv = grid_pts[r1][c] - grid_pts[r0][c]  # 上 -> 下
            n = dv.cross(du)  # (-Z) x (-X) = (+Y) 朝后外侧！
            if n.length < 1e-6:
                n = Vector((0, 1, 0))
            else:
                n.normalize()
            row_n.append(n)
        nrms.append(row_n)

    g = Geo()
    for r in range(nr):
        for c in range(nc):
            g.verts.append(grid_pts[r][c] + nrms[r][c] * (thick * 0.5))
    off = nr * nc
    for r in range(nr):
        for c in range(nc):
            g.verts.append(grid_pts[r][c] - nrms[r][c] * (thick * 0.5))

    def oi(r, c):
        return r * nc + c

    def ii(r, c):
        return off + r * nc + c

    # 外表面 (法线 +Y: (r,c)->(r+1,c)->(r+1,c+1)->(r,c+1))
    for r in range(nr - 1):
        is_hem = r >= nr - 1 - hem_rows
        for c in range(nc - 1):
            g.faces.append((oi(r, c), oi(r + 1, c), oi(r + 1, c + 1), oi(r, c + 1)))
            g.tags.append("hem" if is_hem else "outer")
    # 内表面 (反向绕序)
    for r in range(nr - 1):
        for c in range(nc - 1):
            g.faces.append((ii(r, c), ii(r, c + 1), ii(r + 1, c + 1), ii(r + 1, c)))
            g.tags.append("inner")
    # 四周封边
    for c in range(nc - 1):
        # 上边
        g.faces.append((oi(0, c), oi(0, c + 1), ii(0, c + 1), ii(0, c)))
        g.tags.append("rim")
        # 下边
        g.faces.append((oi(nr - 1, c + 1), oi(nr - 1, c), ii(nr - 1, c), ii(nr - 1, c + 1)))
        g.tags.append("hem")
    for r in range(nr - 1):
        # 左边 c=0
        g.faces.append((oi(r + 1, 0), oi(r, 0), ii(r, 0), ii(r + 1, 0)))
        g.tags.append("rim")
        # 右边 c=nc-1
        g.faces.append((oi(r, nc - 1), oi(r + 1, nc - 1), ii(r + 1, nc - 1), ii(r, nc - 1)))
        g.tags.append("rim")
    return g


# =============================================================================
# 1. elder_sage —— 仙风道骨长老 / 说书人 / 隐世老道
# =============================================================================
def asset_elder_sage():
    name = "elder_sage"
    wx, hz = 0.99, 0.99
    ch = 0.98
    arm_x = ARM_X * ch
    SC = S(wx, wx, hz)
    W = lambda p: SC @ Vector(p)

    cfg = dict(
        style="elder",
        robe="robe_cream", trim="trim_slate", inner="robe_inner_cream",
        belt="belt_bronze", hair="hair_silver", skin="skin_warm",
        boot="boot_black", eye="eye_sage", brow="hair_silver", lash="eye_sage",
        sleeve_flare=1.24, cuff="trim_slate",
        eye_w=0.0185, eye_h=0.0118, eye_tilt=3.0,
        brow_thick=0.0092, brow_arch=0.0072, brow_tilt=-0.002, brow_len=0.058,
        mouth_w=0.014, mouth_smile=0.0018,
        forehead="circlet_elder",
    )

    root = make_empty("Root", (0, 0, 0))
    hips = make_empty("Hips", W((0, 0, HIPS_Z)), root)

    # ------------------------------------------------------------------ Torso (宽鹤氅道袍 + 云肩 + 葫芦)
    tr = [
        (0.88, .156, .118), (0.98, .150, .110), (1.06, .145, .104), (1.16, .156, .110),
        (1.26, .168, .114), (1.33, .174, .110), (1.385, .168, .098), (1.42, .142, .086),
        (1.448, .095, .072), (1.47, .058, .055),
    ]
    torso_g = loft(tr, seg=16, exp=2.3, smooth_sub=1)
    tsurf = Surface(torso_g)
    mb = MB("Torso")
    mb.push(SC)
    mb.add(torso_g, cfg["robe"])
    # 交领右衽宽道襟 + 青铜细滚边
    main_lapel = [(95, 1.458), (60, 1.456), (25, 1.452), (-20, 1.445), (-55, 1.42), (-75, 1.37),
                  (-90, 1.31), (-108, 1.24), (-126, 1.18), (-142, 1.11), (-155, 1.04)]
    under_lapel = [(95, 1.458), (130, 1.456), (165, 1.452), (200, 1.445), (235, 1.42), (255, 1.37), (267, 1.33)]
    for path in (under_lapel, main_lapel):
        pts, nrms = surf_path(tsurf, path, 0.004)
        mb.add(ribbon(pts, nrms, 0.044, 0.012), cfg["trim"])
        pts_b = [p + nr * 0.006 for p, nr in zip(pts, nrms)]
        mb.add(ribbon(pts_b, nrms, 0.010, 0.005), "metal_bronze")
    # 仙鹤云肩披肩（肩背青灰衬托青铜云边）
    capelet = [
        (1.24, .184, .130), (1.30, .192, .134), (1.37, .186, .122), (1.42, .152, .096), (1.455, .098, .076),
    ]
    mb.add(loft_shell(capelet, 0.012, seg=18, exp=2.3, cap_top=False), {"outer": "robe_slate", "inner": "robe_slate", "rim": "metal_bronze"})
    tsurf.free()
    # 宽腰带 + 八卦青铜扣 + 玉饰 + 仙家酒葫芦
    belt = [(0.980, .158, .120), (1.005, .165, .126), (1.065, .160, .120), (1.080, .154, .114)]
    mb.add(loft(belt, seg=20, exp=2.3), cfg["belt"])
    buckle = disc_shape(0.032, 0.032, seg=8, thick=0.012)
    buckle.transform(frame_matrix((0.0, -0.125, 1.03), (0, -1, 0)))
    mb.add(buckle, "metal_bronze", smooth=False)
    bgem = disc_shape(0.015, 0.015, seg=8, thick=0.014)
    bgem.transform(frame_matrix((0.0, -0.126, 1.03), (0, -1, 0)))
    mb.add(bgem, "jade_green")
    # 右腰酒葫芦
    gx, gy = -0.155, -0.055
    gourd = [
        (0.75, .016, .016, gx, gy), (0.78, .046, .046, gx, gy), (0.83, .054, .054, gx, gy),
        (0.88, .042, .042, gx, gy), (0.915, .022, .022, gx, gy), (0.955, .036, .036, gx, gy),
        (0.99, .030, .030, gx, gy), (1.015, .012, .012, gx, gy),
    ]
    mb.add(loft(gourd, seg=12, cap_bottom=0.008, cap_top=0.006, smooth_sub=1), "gourd_amber")
    mb.add(loft([(0.905, .026, .026, gx, gy), (0.925, .026, .026, gx, gy)], seg=10), "belt_bronze")
    # 左侧青灰垂带流苏
    sash = sweep([(0.095, -0.122, 1.01), (0.105, -0.146, 0.90), (0.110, -0.158, 0.75)],
                 [(.018, .007), (.020, .006), (.002, .002)], seg=5, normals=(0, -1, 0))
    mb.add(sash, "trim_slate")
    torso = mb.build(W((0, 0, HIPS_Z)), hips)

    # ------------------------------------------------------------------ Head
    head_g = build_sculpted_head(HEAD_Z, rx_scale=1.0, ry_scale=1.0, nose_scale=1.12, chin_sharp=0.95)
    hs = Surface(head_g)
    mb = MB("Head")
    mb.push(SC)
    mb.add(head_g, cfg["skin"])
    mb.add(loft([(1.42, .040, .040, 0, .006), (1.57, .040, .043, 0, .010)], seg=12), cfg["skin"])
    for s in (1, -1):
        ear = uvsphere(1.0, 6, 4)
        ear.transform(T(s * 0.099, 0.012, HEAD_Z + 0.158) @ R('Z', s * 15) @ S(0.012, 0.02, 0.032))
        mb.add(ear, cfg["skin"])
    add_anime_face(mb, hs, cfg, head_z=HEAD_Z, rx_scale=1.0)
    head = mb.build(W((0, 0, HEAD_Z)), torso)

    # ------------------------------------------------------------------ Beard (独立部件，Head -> Chest 平滑蒙皮！)
    mb = MB("Beard")
    mb.push(SC)
    # 连续优雅八字道须（鼻下无缝衔接并向颊边飘落）
    must_all = [
        Vector((0.068, -0.068, HEAD_Z - 0.012)),
        Vector((0.062, -0.074, HEAD_Z + 0.044)),
        Vector((0.048, -0.084, HEAD_Z + 0.084)),
        Vector((0.024, -0.094, HEAD_Z + 0.101)),
        Vector((0.000, -0.098, HEAD_Z + 0.105)),
        Vector((-0.024, -0.094, HEAD_Z + 0.101)),
        Vector((-0.048, -0.084, HEAD_Z + 0.084)),
        Vector((-0.062, -0.074, HEAD_Z + 0.044)),
        Vector((-0.068, -0.068, HEAD_Z - 0.012)),
    ]
    must_rads = [(0, 0), (.010, .006), (.013, .008), (.013, .008), (.011, .007),
                 (.013, .008), (.013, .008), (.010, .006), (0, 0)]
    mb.add(sweep(must_all, must_rads, seg=6, normals=(0, -1, 0.1), smooth_sub=1), "hair_silver")
    # 五缕飘逸银白仙须（由下颌沿胸前垂至胸腹中段，与胸膛保持安全间距不穿模）
    beard_specs = [
        (0.000, -0.37, 0.036, 0.018),
        (-0.028, -0.31, 0.028, 0.014),
        (0.028, -0.31, 0.028, 0.014),
        (-0.054, -0.22, 0.022, 0.011),
        (0.054, -0.22, 0.022, 0.011),
    ]
    for bx, drop, bw, bt in beard_specs:
        y0 = -0.078 + abs(bx) * 0.35
        pts = [
            Vector((bx * 0.85, y0, HEAD_Z + 0.072)),
            Vector((bx * 0.95, y0 - 0.034, HEAD_Z + 0.010)),
            Vector((bx * 1.05, -0.132 + abs(bx) * 0.25, HEAD_Z + drop * 0.42)),
            Vector((bx * 1.12, -0.140 + abs(bx) * 0.22, HEAD_Z + drop * 0.76)),
            Vector((bx * 1.05, -0.134 + abs(bx) * 0.22, HEAD_Z + drop)),
        ]
        nr = [Vector((bx * 4.0, -1.0, 0.1)).normalized()] * len(pts)
        rads = [(bw * 0.85, bt * 0.85), (bw, bt), (bw * 0.95, bt * 0.85), (bw * 0.62, bt * 0.55), (0, 0)]
        mb.add(sweep(pts, rads, seg=5, normals=nr, smooth_sub=1), "hair_silver")
    beard_obj = mb.build(W((0, 0, HEAD_Z)), head)

    # ------------------------------------------------------------------ Hair (银发高髻 + 青铜道冠 + 玉簪)
    mb = MB("Hair")
    mb.push(SC)
    mb.add(_hair_cap(HEAD_RINGS_BASE, HEAD_Z), cfg["hair"])
    # 额侧两缕温和银丝（发根自然埋入发冠）
    for s in (1, -1):
        side_pts = [
            Vector((s * 0.068, -0.048, HEAD_Z + 0.275)),
            Vector((s * 0.090, -0.066, HEAD_Z + 0.20)),
            Vector((s * 0.098, -0.056, HEAD_Z + 0.09)),
            Vector((s * 0.094, -0.046, HEAD_Z - 0.05)),
        ]
        mb.add(sweep(side_pts, [(.010, .006), (.022, .010), (.019, .009), (0, 0)],
                     seg=5, normals=(s, -0.6, 0.1), smooth_sub=1), cfg["hair"])
    # 后披长银发 (HairBack)
    for x in (-0.068, -0.034, 0.0, 0.034, 0.068):
        pts = [
            Vector((x * 0.9, 0.092, HEAD_Z + 0.24)), Vector((x, 0.118, HEAD_Z + 0.15)),
            Vector((x * 1.15, 0.136, HEAD_Z + 0.04)), Vector((x * 1.25, 0.146, HEAD_Z - 0.10)),
            Vector((x * 1.30, 0.150, HEAD_Z - 0.24)), Vector((x * 1.24, 0.146, HEAD_Z - 0.36)),
        ]
        nr = [Vector((x * 4, 1, 0.15)).normalized()] * len(pts)
        mb.add(sweep(pts, [(.030, .014), (.040, .018), (.044, .018), (.044, .016), (.034, .012), (0, 0)],
                     seg=5, normals=nr, smooth_sub=0), cfg["hair"])
    # 银发道髻 + 青铜莲花束发冠 + 翡翠玉簪
    bun = uvsphere(1.0, 10, 6)
    bun.transform(T(0, 0.018, HEAD_Z + 0.348) @ S(0.044, 0.044, 0.044))
    mb.add(bun, cfg["hair"])
    coronet = loft_shell(
        [(HEAD_Z + 0.304, .052, .053, 0, .018), (HEAD_Z + 0.336, .048, .049, 0, .018),
         (HEAD_Z + 0.352, .054, .055, 0, .018)],
        0.008, seg=12, cap_top=False,
    )
    mb.add(coronet, "metal_bronze")
    pin = sweep([(-0.086, 0.018, HEAD_Z + 0.348), (0.092, 0.018, HEAD_Z + 0.348)], [(.0052, .0052)] * 2, seg=6)
    mb.add(pin, "jade_green")
    bead = uvsphere(0.013, 8, 5)
    bead.transform(T(0.096, 0.018, HEAD_Z + 0.348))
    mb.add(bead, "jade_green")
    hs.free()
    hair_obj = mb.build(W((0, 0, HEAD_Z)), head)

    # ------------------------------------------------------------------ Arms / Robe / Legs
    arms_map = _build_standard_arms(SC, W, torso, cfg, arm_x, style="elder")

    mb = MB("Robe")
    mb.push(SC)
    sk = [(0.15, .288, .248), (0.30, .270, .230), (0.48, .246, .206), (0.65, .218, .180),
          (0.80, .194, .156), (0.90, .176, .138), (0.98, .158, .122), (1.05, .148, .112)]
    skg = loft_shell(sk, 0.012, seg=24, exp=2.2, cap_top=True, inner_rings=3, smooth_sub=1)
    mb.add(skg, {"outer": cfg["robe"], "top": cfg["robe"], "inner": cfg["inner"], "rim": "metal_bronze"})
    mb.add(loft_shell([(0.145, .295, .255), (0.280, .280, .240)], 0.022, seg=24, exp=2.2, cap_top=False), "robe_slate")
    mb.add(loft_shell([(0.278, .283, .243), (0.296, .281, .241)], 0.020, seg=24, exp=2.2, cap_top=False), "metal_bronze")
    ssurf = Surface(loft(sk, seg=24, exp=2.2, smooth_sub=1))
    # 正中仙鹤道裳垂幅
    pts, nrms = surf_path(ssurf, [(-90, 1.02), (-90, 0.78), (-90, 0.50), (-90, 0.22)], 0.005, sub=2)
    mb.add(ribbon(pts, nrms, 0.078, 0.012), "trim_slate")
    mb.add(ribbon([p + nr * 0.005 for p, nr in zip(pts, nrms)], nrms, 0.018, 0.005), "metal_bronze")
    ssurf.free()
    robe_obj = mb.build(W((0, 0, ROBE_Z)), hips)

    legs_map = _build_standard_legs(SC, W, hips, cfg, LEG_X, style="elder")

    rig_and_animate_character(
        name,
        {
            "Torso": torso, "Head": head, "Beard": beard_obj, "Hair": hair_obj,
            "ArmL": arms_map["ArmL"], "ArmR": arms_map["ArmR"],
            "Robe": robe_obj,
            "LegL": legs_map["LegL"], "LegR": legs_map["LegR"],
        },
        dict(
            wx=wx, hz=hz, arm_x=arm_x,
            HEAD_Z=HEAD_Z, SHOULDER_Z=SHOULDER_Z, HIP_JOINT_Z=HIP_JOINT_Z,
            HIPS_Z=HIPS_Z, ROBE_Z=ROBE_Z, LEG_X=LEG_X,
        ),
    )
    print("  [%s] rigged skeleton & animations ready" % name)


# =============================================================================
# 2. fairy_maiden —— 瑶池仙子 / 孟婆 / 灵韵女修
# =============================================================================
def asset_fairy_maiden():
    name = "fairy_maiden"
    wx, hz = 0.94, 0.96
    arm_x = 0.168
    leg_x = 0.082
    SC = S(wx, wx, hz)
    W = lambda p: SC @ Vector(p)

    cfg = dict(
        style="fairy",
        robe="robe_jade_white", trim="trim_sakura", inner="robe_inner_jade",
        belt="trim_sakura", hair="hair_fairy", skin="skin_fair",
        boot="robe_jade_white", eye="eye_jade", brow="hair_fairy",
        sleeve_flare=1.30, cuff="trim_sakura",
        eye_w=0.0218, eye_h=0.0178, eye_tilt=5.0, lash_wing=True,
        brow_thick=0.0046, brow_arch=0.0075, brow_tilt=0.0040, brow_len=0.049,
        lip="lip_rose", lip_soft="lip_rose", full_lips=True, mouth_w=0.0132, mouth_smile=0.0020,
        forehead="huadian_fairy",
    )

    root = make_empty("Root", (0, 0, 0))
    hips = make_empty("Hips", W((0, 0, HIPS_Z)), root)

    # ------------------------------------------------------------------ Torso (纤腰柔肩襦裙上衣)
    tr = [
        (0.88, .148, .112, 0, 0), (0.98, .122, .092, 0, 0), (1.07, .106, .082, 0, 0),
        (1.16, .122, .092, 0, -0.004), (1.25, .144, .112, 0, -0.012),
        (1.33, .148, .098, 0, -0.004), (1.385, .146, .086, 0, 0),
        (1.42, .118, .074, 0, 0), (1.448, .076, .060, 0, 0), (1.47, .048, .046, 0, 0),
    ]
    torso_g = loft(tr, seg=18, exp=2.2, smooth_sub=1)
    tsurf = Surface(torso_g)
    mb = MB("Torso")
    mb.push(SC)
    mb.add(torso_g, cfg["robe"])
    # 柔美交领樱粉滚边 + 鎏金细丝
    main_lapel = [(95, 1.456), (55, 1.454), (15, 1.448), (-28, 1.438), (-62, 1.40), (-82, 1.34),
                  (-95, 1.28), (-112, 1.21), (-132, 1.15)]
    under_lapel = [(95, 1.456), (135, 1.454), (175, 1.448), (215, 1.438), (245, 1.40), (262, 1.34)]
    for path in (under_lapel, main_lapel):
        pts, nrms = surf_path(tsurf, path, 0.0035)
        mb.add(ribbon(pts, nrms, 0.032, 0.010), "trim_sakura")
        mb.add(ribbon([p + nr * 0.0045 for p, nr in zip(pts, nrms)], nrms, 0.008, 0.004), "metal_gold_bright")
    tsurf.free()
    # 高束宫廷樱粉束腰 + 金莲腰扣 + 双条樱粉垂带
    belt = [(1.02, .120, .094), (1.07, .114, .090), (1.13, .122, .098), (1.15, .128, .102)]
    mb.add(loft(belt, seg=20, exp=2.2), "trim_sakura")
    mb.add(loft_shell([(1.142, .130, .104), (1.158, .132, .106)], 0.008, seg=20, exp=2.2, cap_top=False), "metal_gold_bright")
    brooch = disc_shape(0.024, 0.018, seg=8, thick=0.010)
    brooch.transform(frame_matrix((0.0, -0.098, 1.09), (0, -1, 0)))
    mb.add(brooch, "metal_gold_bright")
    bdot = disc_shape(0.009, 0.009, seg=8, thick=0.012)
    bdot.transform(frame_matrix((0.0, -0.099, 1.09), (0, -1, 0)))
    mb.add(bdot, "glow_gold")
    for s in (1, -1):
        bow = disc_shape(0.028, 0.013, seg=8, thick=0.008, tilt=s * 18)
        bow.transform(frame_matrix((s * 0.028, -0.100, 1.085), (0, -1, 0)))
        mb.add(bow, "ribbon_sakura")
        rpts = [
            Vector((s * 0.022, -0.102, 1.07)), Vector((s * 0.044, -0.138, 0.90)),
            Vector((s * 0.058, -0.172, 0.72)), Vector((s * 0.070, -0.205, 0.50)),
        ]
        mb.add(ribbon(rpts, [(0, -1, 0)] * len(rpts), [0.020, 0.024, 0.026, 0.014], 0.005, smooth_sub=1), "ribbon_sakura")
    torso = mb.build(W((0, 0, HIPS_Z)), hips)

    # ------------------------------------------------------------------ Scarf (凌空敦煌仙气披帛，独立部件 Chest -> RobeBack)
    mb = MB("Scarf")
    mb.push(SC)
    # 披帛：在脑后化作飘逸凌空仙环，舒展掠过双肩与臂侧，在身侧如云带般轻舞垂落
    scarf_pts = [
        Vector((0.36, 0.28, 0.38)),
        Vector((0.38, 0.18, 0.68)),
        Vector((0.34, 0.04, 0.98)),
        Vector((0.28, -0.03, 1.24)),
        Vector((0.25, 0.10, 1.46)),
        Vector((0.16, 0.21, 1.63)),
        Vector((0.00, 0.24, 1.68)),
        Vector((-0.16, 0.21, 1.63)),
        Vector((-0.25, 0.10, 1.46)),
        Vector((-0.28, -0.03, 1.24)),
        Vector((-0.34, 0.04, 0.98)),
        Vector((-0.38, 0.18, 0.68)),
        Vector((-0.36, 0.28, 0.38)),
    ]
    scarf_nrms = [
        Vector((0.6, 0.8, 0.0)).normalized(),
        Vector((0.7, 0.7, 0.0)).normalized(),
        Vector((0.85, 0.3, 0.1)).normalized(),
        Vector((0.85, -0.3, 0.2)).normalized(),
        Vector((0.5, 0.6, 0.6)).normalized(),
        Vector((0.2, 0.8, 0.5)).normalized(),
        Vector((0.0, 0.9, 0.4)).normalized(),
        Vector((-0.2, 0.8, 0.5)).normalized(),
        Vector((-0.5, 0.6, 0.6)).normalized(),
        Vector((-0.85, -0.3, 0.2)).normalized(),
        Vector((-0.85, 0.3, 0.1)).normalized(),
        Vector((-0.7, 0.7, 0.0)).normalized(),
        Vector((-0.6, 0.8, 0.0)).normalized(),
    ]
    scarf_w = [0.014, 0.048, 0.056, 0.048, 0.046, 0.052, 0.054, 0.052, 0.046, 0.048, 0.056, 0.048, 0.014]
    mb.add(ribbon(scarf_pts, scarf_nrms, scarf_w, 0.007, smooth_sub=2), "scarf_silk")
    # 披帛中央细金纹饰带
    gold_pts = [p + nr * 0.0045 for p, nr in zip(scarf_pts, scarf_nrms)]
    mb.add(ribbon(gold_pts, scarf_nrms, [w * 0.25 for w in scarf_w], 0.003, smooth_sub=2), "scarf_gold")
    scarf_obj = mb.build(W((0, 0, HIPS_Z)), torso)

    # ------------------------------------------------------------------ Head (清雅鹅蛋脸 + 花钿)
    rx_h = 0.94
    head_g = build_sculpted_head(HEAD_Z, rx_scale=rx_h, ry_scale=0.98, nose_scale=0.88, chin_sharp=1.18)
    hs = Surface(head_g)
    mb = MB("Head")
    mb.push(SC)
    mb.add(head_g, cfg["skin"])
    mb.add(loft([(1.42, .034, .034, 0, .006), (1.57, .034, .037, 0, .010)], seg=12), cfg["skin"])
    for s in (1, -1):
        ear = uvsphere(1.0, 6, 4)
        ear.transform(T(s * 0.092, 0.012, HEAD_Z + 0.156) @ R('Z', s * 14) @ S(0.010, 0.018, 0.027))
        mb.add(ear, cfg["skin"])
        # 珍珠耳坠
        drop = uvsphere(0.007, 6, 4)
        drop.transform(T(s * 0.095, 0.004, HEAD_Z + 0.128))
        mb.add(drop, "metal_gold_bright")
    add_anime_face(mb, hs, cfg, head_z=HEAD_Z, rx_scale=rx_h)
    head = mb.build(W((0, 0, HEAD_Z)), torso)

    # ------------------------------------------------------------------ Hair (双云髻 + 步摇金簪 + 粉金发带 + 垂腰秀发)
    mb = MB("Hair")
    mb.push(SC)
    mb.add(_hair_cap(HEAD_RINGS_BASE, HEAD_Z, rx_scale=rx_h, ry_scale=0.98), cfg["hair"])
    # 柔美八字轻盈刘海
    bangs = [
        [(-0.004, .298), (-0.026, .258), (-0.048, .212), (-0.060, .185)],
        [(0.004, .298), (0.026, .258), (0.048, .212), (0.060, .185)],
        [(-0.036, .290), (-0.060, .248), (-0.078, .202), (-0.084, .178)],
        [(0.036, .290), (0.060, .248), (0.078, .202), (0.084, .178)],
        [(0.000, .296), (-0.005, .254), (-0.004, .222), (-0.002, .202)],
    ]
    for b in bangs:
        mb.add(_strand_front(hs, [(x, HEAD_Z + z) for x, z in b],
                             [0.024, 0.021, 0.014, 0.0], [0.009, 0.008, 0.006, 0.0]), cfg["hair"])
    # 双侧垂胸鬓发
    for s in (1, -1):
        pts = [
            Vector((s * 0.070, -0.066, HEAD_Z + 0.265)), Vector((s * 0.088, -0.074, HEAD_Z + 0.19)),
            Vector((s * 0.092, -0.068, HEAD_Z + 0.09)), Vector((s * 0.084, -0.066, HEAD_Z - 0.03)),
            Vector((s * 0.076, -0.072, HEAD_Z - 0.15)), Vector((s * 0.070, -0.074, HEAD_Z - 0.24)),
        ]
        nr = [Vector((s, -0.7, 0.1)).normalized()] * len(pts)
        mb.add(sweep(pts, [(.020, .009), (.024, .010), (.022, .009), (.018, .008), (.012, .006), (0, 0)],
                     seg=5, normals=nr, smooth_sub=1), cfg["hair"])
    # 双云髻（左右高耸流云发髻 + 金环 + 樱花金步摇 + 飘逸粉金丝带）
    for s in (1, -1):
        # 主云髻 + 外侧云环
        bun1 = uvsphere(1.0, 10, 6)
        bun1.transform(T(s * 0.084, 0.015, HEAD_Z + 0.295) @ R('Y', s * 22) @ S(0.044, 0.042, 0.048))
        mb.add(bun1, cfg["hair"])
        bun2 = uvsphere(1.0, 8, 5)
        bun2.transform(T(s * 0.114, 0.020, HEAD_Z + 0.318) @ R('Y', s * 35) @ S(0.028, 0.028, 0.034))
        mb.add(bun2, cfg["hair"])
        ring = torus(0.043, 0.0055, seg=14, rseg=5)
        ring.transform(T(s * 0.080, 0.015, HEAD_Z + 0.278) @ R('Y', s * 32))
        mb.add(ring, "metal_gold_bright")
        # 樱花簪头
        flw = disc_shape(0.018, 0.018, seg=5, thick=0.008)
        flw.transform(frame_matrix((s * 0.100, -0.020, HEAD_Z + 0.300), (s * 0.4, -0.9, 0.2)))
        mb.add(flw, "trim_sakura")
        fcore = uvsphere(0.006, 6, 4)
        fcore.transform(T(s * 0.103, -0.026, HEAD_Z + 0.301))
        mb.add(fcore, "glow_gold")
        # 金簪针
        pin = sweep([(s * 0.042, 0.015, HEAD_Z + 0.290), (s * 0.148, 0.018, HEAD_Z + 0.345)],
                    [(.0035, .0035)] * 2, seg=5)
        mb.add(pin, "metal_gold_bright")
        # 飘逸粉金双丝带
        for k, (mat_r, dx, dz) in enumerate((("ribbon_sakura", 0.0, 0.0), ("scarf_gold", 0.022, -0.05))):
            rpts = [
                Vector((s * (0.088 + dx * 0.3), 0.048, HEAD_Z + 0.270)),
                Vector((s * (0.116 + dx), 0.095, HEAD_Z + 0.17)),
                Vector((s * (0.132 + dx * 1.2), 0.135, HEAD_Z + 0.02 + dz)),
                Vector((s * (0.142 + dx * 1.3), 0.158, HEAD_Z - 0.14 + dz)),
                Vector((s * (0.155 + dx * 1.4), 0.168, HEAD_Z - 0.28 + dz)),
            ]
            nr = [Vector((s * 0.35, 1.0, 0.2)).normalized()] * len(rpts)
            mb.add(ribbon(rpts, nr, [0.018, 0.022, 0.022, 0.018, 0.008], 0.0035, smooth_sub=1), mat_r)
    # 垂腰如瀑长发 (HairBack)
    for i, x in enumerate((-0.086, -0.056, -0.028, 0.0, 0.028, 0.056, 0.086)):
        L = 1.0 - 0.16 * abs(x) / 0.086
        pts = [
            Vector((x * 0.85, 0.088, HEAD_Z + 0.24)),
            Vector((x * 0.95, 0.114, HEAD_Z + 0.14)),
            Vector((x * 1.12, 0.134, HEAD_Z + 0.00)),
            Vector((x * 1.24, 0.148, HEAD_Z - 0.18 * L)),
            Vector((x * 1.32, 0.156, HEAD_Z - 0.38 * L)),
            Vector((x * 1.28, 0.154, HEAD_Z - 0.56 * L)),
        ]
        nr = [Vector((x * 4, 1, 0.12)).normalized()] * len(pts)
        mb.add(sweep(pts, [(.028, .012), (.036, .015), (.040, .015), (.038, .013), (.028, .010), (0, 0)],
                     seg=5, normals=nr, smooth_sub=0), cfg["hair"])
    hs.free()
    hair_obj = mb.build(W((0, 0, HEAD_Z)), head)

    # ------------------------------------------------------------------ Arms / Gown / Legs
    arms_map = _build_standard_arms(SC, W, torso, cfg, arm_x, style="fairy")

    mb = MB("Robe")
    mb.push(SC)
    # 轻盈多层玉白樱金长裙
    sk = [
        (0.11, .312, .268), (0.26, .288, .244), (0.44, .254, .212), (0.62, .218, .178),
        (0.78, .184, .148), (0.90, .158, .124), (0.98, .134, .104), (1.06, .118, .092),
    ]
    skg = loft_shell(sk, 0.011, seg=24, exp=2.1, cap_top=True, inner_rings=3, smooth_sub=1)
    mb.add(skg, {"outer": cfg["robe"], "top": cfg["robe"], "inner": cfg["inner"], "rim": "trim_sakura"})
    # 裙脚樱粉彩带 + 鎏金细纹
    mb.add(loft_shell([(0.105, .318, .274), (0.220, .302, .258)], 0.018, seg=24, exp=2.1, cap_top=False), "trim_sakura")
    mb.add(loft_shell([(0.220, .304, .260), (0.238, .301, .257)], 0.016, seg=24, exp=2.1, cap_top=False), "metal_gold_bright")
    # 莲瓣外层短覆裙（增加仙裙层次感）
    over_sk = [(0.54, .242, .202), (0.72, .202, .165), (0.88, .164, .130), (1.02, .128, .098)]
    mb.add(loft_shell(over_sk, 0.008, seg=20, exp=2.1, cap_top=False),
           {"outer": "ribbon_sakura", "inner": "robe_inner_jade", "rim": "metal_gold_bright"})
    robe_obj = mb.build(W((0, 0, ROBE_Z)), hips)

    legs_map = _build_standard_legs(SC, W, hips, cfg, leg_x, style="fairy")

    rig_and_animate_character(
        name,
        {
            "Torso": torso, "Scarf": scarf_obj, "Head": head, "Hair": hair_obj,
            "ArmL": arms_map["ArmL"], "ArmR": arms_map["ArmR"],
            "Robe": robe_obj,
            "LegL": legs_map["LegL"], "LegR": legs_map["LegR"],
        },
        dict(
            wx=wx, hz=hz, arm_x=arm_x,
            HEAD_Z=HEAD_Z, SHOULDER_Z=SHOULDER_Z, HIP_JOINT_Z=HIP_JOINT_Z,
            HIPS_Z=HIPS_Z, ROBE_Z=ROBE_Z, LEG_X=leg_x,
        ),
    )
    print("  [%s] rigged skeleton & animations ready" % name)


# =============================================================================
# 3. fox_demon —— 妖界九尾狐妖（狐耳 + 三条发光狐尾 + 翠金灵衣）
# =============================================================================
def asset_fox_demon():
    name = "fox_demon"
    wx, hz = 0.95, 0.98
    arm_x = 0.174
    leg_x = 0.086
    SC = S(wx, wx, hz)
    W = lambda p: SC @ Vector(p)

    cfg = dict(
        style="fox",
        robe="robe_emerald", trim="trim_emerald_gold", inner="robe_inner_jade_d",
        belt="ribbon_emerald", hair="hair_fox", skin="skin_fair",
        boot="boot_black", eye="eye_amber", eye_slit=True, brow="hair_fox",
        sleeve_flare=0.45, cuff="trim_emerald_gold",
        eye_w=0.0215, eye_h=0.0152, eye_tilt=12.0, lash_wing=True,
        brow_thick=0.0056, brow_arch=0.0070, brow_tilt=0.0095, brow_len=0.052,
        lip="lip_rose", lip_soft="lip_rose", full_lips=True, mouth_w=0.0145, mouth_smile=0.0022,
        forehead="flame_fox",
    )

    root = make_empty("Root", (0, 0, 0))
    hips = make_empty("Hips", W((0, 0, HIPS_Z)), root)

    # ------------------------------------------------------------------ Torso (灵动修身翠金灵衣 + 丝带腰封)
    tr = [
        (0.88, .148, .110, 0, 0), (0.98, .124, .094, 0, 0), (1.07, .112, .084, 0, 0),
        (1.16, .128, .094, 0, -0.004), (1.25, .148, .110, 0, -0.010),
        (1.33, .154, .100, 0, -0.004), (1.385, .152, .088, 0, 0),
        (1.42, .122, .076, 0, 0), (1.448, .078, .062, 0, 0), (1.47, .050, .048, 0, 0),
    ]
    torso_g = loft(tr, seg=18, exp=2.2, smooth_sub=1)
    tsurf = Surface(torso_g)
    mb = MB("Torso")
    mb.push(SC)
    mb.add(torso_g, cfg["robe"])
    # 翠金斜襟灵衣镶边 + 立领 + 喉间灵狐金玉珠
    main_lapel = [(95, 1.458), (55, 1.454), (10, 1.448), (-35, 1.434), (-68, 1.39), (-88, 1.33),
                  (-108, 1.26), (-128, 1.19), (-148, 1.12)]
    under_lapel = [(95, 1.458), (135, 1.454), (180, 1.448), (222, 1.434), (252, 1.39), (266, 1.34)]
    for path in (under_lapel, main_lapel):
        pts, nrms = surf_path(tsurf, path, 0.004)
        mb.add(ribbon(pts, nrms, 0.030, 0.010), "trim_emerald_gold")
    tsurf.free()
    # 高耸灵狐金边立领 + 灵火喉饰
    collar = loft_shell([(1.445, .076, .064), (1.488, .066, .058)], 0.009, seg=16, cap_top=False)
    mb.add(collar, {"outer": "robe_emerald", "inner": "robe_inner_jade_d", "rim": "metal_gold_bright"})
    pendant = disc_shape(0.014, 0.020, seg=6, thick=0.008)
    pendant.transform(frame_matrix((0.0, -0.095, 1.365), (0, -1, 0.15)))
    mb.add(pendant, "glow_fox", smooth=False)
    # 翠丝金边腰封 + 斜垂丝带 + 灵铃玉坠
    belt = [(0.975, .134, .102), (1.01, .130, .100), (1.07, .122, .094), (1.095, .124, .096)]
    mb.add(loft(belt, seg=20, exp=2.2), "ribbon_emerald")
    mb.add(loft_shell([(0.980, .137, .105), (0.996, .136, .104)], 0.008, seg=20, exp=2.2, cap_top=False), "metal_gold_bright")
    mb.add(loft_shell([(1.078, .126, .098), (1.094, .128, .100)], 0.008, seg=20, exp=2.2, cap_top=False), "metal_gold_bright")
    # 飘逸腰际双翠带
    for s, length in ((1, 0.44), (-1, 0.34)):
        spts = [
            Vector((s * 0.095, -0.090, 1.01)),
            Vector((s * 0.145, -0.105, 0.86)),
            Vector((s * 0.175, -0.095, 1.01 - length * 0.72)),
            Vector((s * 0.195, -0.080, 1.01 - length)),
        ]
        mb.add(ribbon(spts, [(s * 0.7, -0.7, 0)] * len(spts), [0.026, 0.032, 0.028, 0.010], 0.005, smooth_sub=1),
               "ribbon_emerald")
    # 灵狐金铃
    bell = uvsphere(0.015, 8, 6)
    bell.transform(T(-0.068, -0.116, 0.94))
    mb.add(bell, "metal_gold_bright")
    torso = mb.build(W((0, 0, HIPS_Z)), hips)

    # ------------------------------------------------------------------ Head + Fluffy Fox Ears (Head 权重 100%)
    rx_h = 0.95
    head_g = build_sculpted_head(HEAD_Z, rx_scale=rx_h, ry_scale=0.98, nose_scale=0.92, chin_sharp=1.22)
    hs = Surface(head_g)
    mb = MB("Head")
    mb.push(SC)
    mb.add(head_g, cfg["skin"])
    mb.add(loft([(1.42, .036, .036, 0, .006), (1.57, .036, .039, 0, .010)], seg=12), cfg["skin"])
    add_anime_face(mb, hs, cfg, head_z=HEAD_Z, rx_scale=rx_h)
    # 一对高耸蓬松灵狐尖耳（外层红褐毛 + 桃粉内耳 + 奶油白耳尖 + 左耳金环）
    for s in (1, -1):
        # 狐耳主干：自头顶两侧斜向外上伸展
        e_pts = [
            Vector((s * 0.058, 0.012, HEAD_Z + 0.270)),
            Vector((s * 0.090, 0.002, HEAD_Z + 0.340)),
            Vector((s * 0.118, -0.008, HEAD_Z + 0.405)),
            Vector((s * 0.136, -0.014, HEAD_Z + 0.452)),
        ]
        e_nrm = [Vector((s * 0.25, -0.95, 0.15)).normalized()] * len(e_pts)
        ear_outer = sweep(e_pts, [(.038, .024), (.034, .019), (.020, .012), (0, 0)],
                          seg=6, normals=e_nrm, smooth_sub=1)
        mb.add(ear_outer, lambda c, n, t: "hair_fox_tip" if c.z > HEAD_Z + 0.402 else "hair_fox")
        # 温暖浅粉内耳绒毛（略偏前 -Y）
        in_pts = [
            Vector((s * 0.062, -0.006, HEAD_Z + 0.285)),
            Vector((s * 0.090, -0.014, HEAD_Z + 0.342)),
            Vector((s * 0.114, -0.018, HEAD_Z + 0.392)),
            Vector((s * 0.125, -0.020, HEAD_Z + 0.420)),
        ]
        mb.add(sweep(in_pts, [(.022, .009), (.020, .008), (.011, .006), (0, 0)],
                     seg=5, normals=e_nrm, smooth_sub=1), "fox_ear_inner")
        # 耳根绒毛簇
        fluff = uvsphere(1.0, 8, 5)
        fluff.transform(T(s * 0.072, -0.005, HEAD_Z + 0.295) @ S(0.020, 0.016, 0.014))
        mb.add(fluff, "hair_fox_tip")
    # 左狐耳金饰耳环
    ering = torus(0.014, 0.0032, seg=12, rseg=4)
    ering.transform(T(0.118, -0.006, HEAD_Z + 0.355) @ R('Y', 65))
    mb.add(ering, "metal_gold_bright")
    head = mb.build(W((0, 0, HEAD_Z)), torso)

    # ------------------------------------------------------------------ Hair (灵动赤狐长发 + 金月发簪)
    mb = MB("Hair")
    mb.push(SC)
    mb.add(_hair_cap(HEAD_RINGS_BASE, HEAD_Z, rx_scale=rx_h, ry_scale=0.98), cfg["hair"])
    bangs = [
        [(-0.006, .298), (-0.030, .254), (-0.050, .204), (-0.058, .170)],
        [(0.008, .298), (0.032, .256), (0.052, .208), (0.062, .176)],
        [(-0.040, .290), (-0.066, .244), (-0.082, .192), (-0.086, .160)],
        [(0.042, .290), (0.068, .246), (0.084, .196), (0.088, .164)],
        [(-0.016, .295), (-0.014, .250), (-0.018, .214), (-0.015, .192)],
    ]
    for b in bangs:
        mb.add(_strand_front(hs, [(x, HEAD_Z + z) for x, z in b],
                             [0.025, 0.022, 0.015, 0.0], [0.010, 0.009, 0.006, 0.0]), cfg["hair"])
    # 颊侧飘发（发梢浅金奶白）
    for s in (1, -1):
        pts = [
            Vector((s * 0.072, -0.068, HEAD_Z + 0.26)), Vector((s * 0.092, -0.072, HEAD_Z + 0.17)),
            Vector((s * 0.096, -0.060, HEAD_Z + 0.06)), Vector((s * 0.088, -0.056, HEAD_Z - 0.06)),
            Vector((s * 0.084, -0.054, HEAD_Z - 0.16)),
        ]
        nr = [Vector((s, -0.65, 0.1)).normalized()] * len(pts)
        g = sweep(pts, [(.022, .010), (.025, .011), (.021, .009), (.014, .007), (0, 0)],
                  seg=5, normals=nr, smooth_sub=1)
        mb.add(g, lambda c, n, t: "hair_fox_tip" if c.z < HEAD_Z - 0.05 else "hair_fox")
    # 脑后金月发冠 + 高束灵尾长发 (HairBack)
    cres = torus(0.036, 0.007, seg=14, rseg=5)
    cres.transform(T(0, 0.078, HEAD_Z + 0.268) @ R('X', 72))
    mb.add(cres, "metal_gold_bright")
    for x in (-0.078, -0.044, -0.014, 0.014, 0.044, 0.078):
        L = 1.0 - 0.15 * abs(x) / 0.078
        pts = [
            Vector((x * 0.85, 0.090, HEAD_Z + 0.24)), Vector((x * 1.0, 0.118, HEAD_Z + 0.14)),
            Vector((x * 1.18, 0.142, HEAD_Z + 0.00)), Vector((x * 1.32, 0.158, HEAD_Z - 0.16 * L)),
            Vector((x * 1.38, 0.162, HEAD_Z - 0.34 * L)), Vector((x * 1.34, 0.156, HEAD_Z - 0.48 * L)),
        ]
        nr = [Vector((x * 4, 1, 0.15)).normalized()] * len(pts)
        g = sweep(pts, [(.028, .013), (.038, .016), (.042, .016), (.038, .014), (.028, .010), (0, 0)],
                  seg=5, normals=nr, smooth_sub=0)
        mb.add(g, lambda c, n, t: "hair_fox_tip" if c.z < HEAD_Z - 0.24 else "hair_fox")
    hs.free()
    hair_obj = mb.build(W((0, 0, HEAD_Z)), head)

    # ------------------------------------------------------------------ FoxTails (三条蓬松发光灵尾，Hips -> RobeBack)
    mb = MB("FoxTails")
    mb.push(SC)
    tail_defs = [
        # (名称/侧移, 控制点, 半径列表)
        # 中央高翘主尾
        (
            [
                Vector((0.00, 0.110, 0.91)),
                Vector((0.00, 0.235, 0.99)),
                Vector((0.00, 0.385, 1.18)),
                Vector((0.00, 0.540, 1.36)),
                Vector((0.00, 0.675, 1.44)),
                Vector((0.00, 0.775, 1.41)),
            ],
            [(.032, .032), (.068, .064), (.094, .086), (.092, .084), (.054, .050), (0, 0)],
        ),
        # 左侧舒展狐尾
        (
            [
                Vector((0.045, 0.110, 0.90)),
                Vector((0.155, 0.220, 0.96)),
                Vector((0.305, 0.355, 1.09)),
                Vector((0.435, 0.490, 1.21)),
                Vector((0.520, 0.600, 1.23)),
                Vector((0.565, 0.675, 1.17)),
            ],
            [(.028, .028), (.060, .056), (.084, .078), (.082, .076), (.048, .044), (0, 0)],
        ),
        # 右侧舒展狐尾
        (
            [
                Vector((-0.045, 0.110, 0.90)),
                Vector((-0.155, 0.220, 0.96)),
                Vector((-0.305, 0.355, 1.09)),
                Vector((-0.435, 0.490, 1.21)),
                Vector((-0.520, 0.600, 1.23)),
                Vector((-0.565, 0.675, 1.17)),
            ],
            [(.028, .028), (.060, .056), (.084, .078), (.082, .076), (.048, .044), (0, 0)],
        ),
    ]
    for pts, rads in tail_defs:
        p0 = pts[0]
        total_len = (pts[-1] - p0).length
        tg = sweep(pts, rads, seg=10, normals=(0, 0, 1), smooth_sub=1)

        def tail_mat(c, n, t, _p0=p0, _L=total_len):
            u = (c - _p0).length / max(_L, 1e-4)
            if u > 0.72:
                return "glow_fox"
            if u > 0.54:
                return "hair_fox_tip"
            return "hair_fox"

        mb.add(tg, tail_mat)
        # 在每条尾巴中后段加 3 簇蓬松毛尖，让狐尾轮廓充满毛绒动感
        for k_idx, (idx_a, idx_b, ang_deg, sc_r) in enumerate(((2, 3, 28, 0.042), (2, 3, -28, 0.042), (3, 4, 0, 0.048))):
            pa = pts[idx_a]
            pb = pts[idx_b]
            tang = (pb - pa).normalized()
            side = tang.cross(Vector((0, 0, 1)))
            if side.length < 1e-4:
                side = Vector((1, 0, 0))
            side.normalize()
            up_v = side.cross(tang).normalized()
            rad_a = math.radians(ang_deg)
            off_dir = (side * math.sin(rad_a) + up_v * math.cos(rad_a)).normalized()
            t_pts = [pa + off_dir * (sc_r * 0.7), pa + tang * 0.09 + off_dir * (sc_r * 1.45),
                     pa + tang * 0.19 + off_dir * (sc_r * 1.75)]
            tuft = sweep(t_pts, [(.024, .016), (.018, .012), (0, 0)], seg=5, normals=off_dir)
            mb.add(tuft, "glow_fox" if idx_a >= 3 else "hair_fox_tip")
    tails_obj = mb.build(W((0, 0, ROBE_Z)), hips)

    # ------------------------------------------------------------------ Arms / Agile Split Skirt / Legs
    arms_map = _build_standard_arms(SC, W, torso, cfg, arm_x, style="fox")

    mb = MB("Robe")
    mb.push(SC)
    # 干练高开衩翠金妖裙（露出修长灵动的狐靴）
    sk = [
        (0.38, .225, .185), (0.52, .206, .168), (0.68, .186, .148),
        (0.84, .166, .130), (0.96, .146, .112), (1.04, .132, .100),
    ]
    skg = loft_shell(sk, 0.011, seg=22, exp=2.2, cap_top=True, inner_rings=2, smooth_sub=1)
    # 两侧高开衩裁剪，更显灵动敏捷
    skg = geo_filter(skg, lambda c: c.z > 0.68 or abs(c.x) < 0.145)
    mb.add(skg, {"outer": cfg["robe"], "top": cfg["robe"], "inner": cfg["inner"], "rim": "trim_emerald_gold"})
    # 前后灵裙金边垂幅
    ssurf = Surface(loft(sk, seg=22, exp=2.2, smooth_sub=1))
    for ang_c in (-90, 90):
        pts, nrms = surf_path(ssurf, [(ang_c, 1.00), (ang_c, 0.78), (ang_c, 0.54), (ang_c, 0.36)], 0.005, sub=0)
        if len(pts) == 4:
            mb.add(ribbon(pts, nrms, [0.095, 0.110, 0.118, 0.070], 0.010, smooth_sub=1), "robe_emerald")
            mb.add(ribbon([p + nr * 0.005 for p, nr in zip(pts, nrms)], nrms,
                          [0.020, 0.022, 0.022, 0.014], 0.004, smooth_sub=1), "trim_emerald_gold")
    ssurf.free()
    robe_obj = mb.build(W((0, 0, ROBE_Z)), hips)

    legs_map = _build_standard_legs(SC, W, hips, cfg, leg_x, style="fox")

    rig_and_animate_character(
        name,
        {
            "Torso": torso, "Head": head, "Hair": hair_obj, "FoxTails": tails_obj,
            "ArmL": arms_map["ArmL"], "ArmR": arms_map["ArmR"],
            "Robe": robe_obj,
            "LegL": legs_map["LegL"], "LegR": legs_map["LegR"],
        },
        dict(
            wx=wx, hz=hz, arm_x=arm_x,
            HEAD_Z=HEAD_Z, SHOULDER_Z=SHOULDER_Z, HIP_JOINT_Z=HIP_JOINT_Z,
            HIPS_Z=HIPS_Z, ROBE_Z=ROBE_Z, LEG_X=leg_x,
        ),
    )
    print("  [%s] rigged skeleton & animations ready" % name)


# =============================================================================
# 4. boss_warlord —— 镇界霸主 / 魔尊 / 天将（1.28x 巍峨身躯 + 黑金重甲 + 双角帝冠 + 战披风）
# =============================================================================
def asset_boss_warlord():
    name = "boss_warlord"
    wx, hz = 1.24, 1.28
    ch = 1.20
    arm_x = ARM_X * ch
    leg_x = LEG_X * 1.08
    SC = S(wx, wx, hz)
    W = lambda p: SC @ Vector(p)

    cfg = dict(
        style="warlord",
        robe="robe_black", trim="metal_gold_dark", inner="robe_black",
        belt="metal_obsidian", hair="hair_warlord", skin="skin_pale",
        boot="metal_obsidian", eye="glow_gold", brow="hair_warlord",
        sleeve_flare=0.42, cuff="metal_gold_dark",
        eye_w=0.0215, eye_h=0.0108, eye_tilt=15.0,
        brow_thick=0.0086, brow_arch=0.0052, brow_tilt=0.0135, brow_len=0.056,
        mouth_w=0.0155, mouth_smile=-0.0020,
        forehead="crown_warlord",
    )

    root = make_empty("Root", (0, 0, 0))
    hips = make_empty("Hips", W((0, 0, HIPS_Z)), root)

    # ------------------------------------------------------------------ Torso (巍峨宽肩黑金重甲 + 金焰胸核 + 三层巨型肩甲)
    tr = [
        (0.88, .158, .118), (0.98, .152, .110), (1.06, .148, .106), (1.16, .172, .118),
        (1.26, .206, .128), (1.33, .218, .124), (1.385, .212, .112), (1.42, .165, .096),
        (1.448, .104, .078), (1.47, .062, .058),
    ]
    torso_g = loft(tr, seg=18, exp=2.4, smooth_sub=1)
    mb = MB("Torso")
    mb.push(SC)
    mb.add(torso_g, "robe_black")
    # 黑曜重型胸甲层
    cuirass = [
        (1.07, .162, .122), (1.17, .188, .134), (1.27, .222, .144),
        (1.35, .228, .138), (1.40, .200, .120), (1.435, .142, .096),
    ]
    mb.add(loft_shell(cuirass, 0.016, seg=18, exp=2.6, cap_top=False),
           {"outer": "metal_obsidian", "inner": "metal_obsidian", "rim": "metal_gold_dark"})
    # 胸甲鎏金龙脊与肋纹装饰条
    for z_rib, rx_r, ry_r in ((1.14, .185, .134), (1.24, .220, .145), (1.34, .232, .142)):
        mb.add(loft_shell([(z_rib - 0.012, rx_r, ry_r), (z_rib + 0.012, rx_r + 0.004, ry_r + 0.004)],
                          0.012, seg=18, exp=2.6, cap_top=False), "metal_gold_dark")
    # 胸口炽烈金核 (glow_gold)
    core_frame = disc_shape(0.056, 0.068, seg=8, thick=0.016)
    core_frame.transform(frame_matrix((0.0, -0.145, 1.28), (0, -1, 0.1)))
    mb.add(core_frame, "metal_gold_bright", smooth=False)
    core_gem = disc_shape(0.036, 0.046, seg=8, thick=0.022)
    core_gem.transform(frame_matrix((0.0, -0.147, 1.28), (0, -1, 0.1)))
    mb.add(core_gem, "glow_gold", smooth=False)
    # 高耸重甲护颈领 (gorget)
    gorget = loft_shell([(1.415, .118, .094), (1.475, .104, .088)], 0.014, seg=16, exp=2.3, cap_top=False)
    mb.add(gorget, {"outer": "metal_obsidian", "inner": "metal_obsidian", "rim": "metal_gold_bright"})
    # 重装战甲腰封 + 兽面金扣
    belt = [(0.975, .170, .128), (1.005, .178, .135), (1.065, .174, .131), (1.085, .168, .125)]
    mb.add(loft(belt, seg=20, exp=2.5), "metal_obsidian")
    mb.add(loft_shell([(0.985, .180, .137), (1.002, .182, .139)], 0.010, seg=20, exp=2.5, cap_top=False), "metal_gold_dark")
    mb.add(loft_shell([(1.060, .176, .133), (1.078, .174, .131)], 0.010, seg=20, exp=2.5, cap_top=False), "metal_gold_dark")
    lion = disc_shape(0.046, 0.052, seg=6, thick=0.020)
    lion.transform(frame_matrix((0.0, -0.136, 1.03), (0, -1, 0)))
    mb.add(lion, "metal_gold_bright", smooth=False)
    lgem = disc_shape(0.022, 0.028, seg=6, thick=0.024)
    lgem.transform(frame_matrix((0.0, -0.138, 1.03), (0, -1, 0)))
    mb.add(lgem, "glow_gold", smooth=False)

    # 三层巍峨雕花黑金肩甲 + 霸王弯刃肩刺
    for s in (1, -1):
        plates = [
            ((s * (arm_x + 0.015), 0.0, 1.405), s * 20, 1.15),
            ((s * (arm_x + 0.062), 0.0, 1.335), s * 42, 0.96),
            ((s * (arm_x + 0.095), 0.0, 1.258), s * 60, 0.78),
        ]
        for pos, tilt, k in plates:
            pr = [
                (0.0, .126 * k, .142 * k), (0.03 * k, .120 * k, .134 * k),
                (0.06 * k, .098 * k, .110 * k), (0.085 * k, .064 * k, .072 * k),
                (0.100 * k, .026 * k, .032 * k),
            ]
            pg = loft_shell(pr, 0.014, seg=12, cap_top=True, inner_rings=2)
            M_ = T(pos) @ R('Y', tilt)
            mb.add(pg, {"outer": "metal_obsidian", "inner": "metal_obsidian",
                        "rim": "metal_gold_dark", "top": "metal_obsidian"}, xf=M_)
            rim = loft_shell([(-0.005, .132 * k, .148 * k), (0.016, .129 * k, .145 * k)],
                             0.012, seg=12, cap_top=False)
            mb.add(rim, "metal_gold_dark", xf=M_)
        Mtop = T((s * (arm_x + 0.015), 0.0, 1.405)) @ R('Y', s * 20)
        # 肩甲发光金珠 + 披风扣金狮徽
        gp = Mtop @ Vector((0, -0.125, 0.045))
        gem = uvsphere(0.020, 8, 5)
        gem.transform(T(gp) @ S(1, 0.65, 1.15))
        mb.add(gem, "glow_gold")
        # 霸王弧形肩角
        sp0 = Mtop @ Vector((0, 0, 0.095))
        spike = sweep([sp0, sp0 + Vector((s * 0.065, 0, 0.085)), sp0 + Vector((s * 0.115, 0, 0.175))],
                      [(.026, .022), (.016, .014), (0, 0)], seg=6, smooth_sub=1)
        mb.add(spike, "metal_gold_dark")
        # 肩前金披风扣
        clasp = disc_shape(0.028, 0.028, seg=8, thick=0.014)
        clasp.transform(frame_matrix((s * 0.175, -0.112, 1.385), (s * 0.2, -1.0, 0.1)))
        mb.add(clasp, "metal_gold_bright", smooth=False)
    torso = mb.build(W((0, 0, HIPS_Z)), hips)

    # ------------------------------------------------------------------ Cape (宽幅剧场感血红黑金战披风，Chest -> RobeBack)
    mb = MB("Cape")
    mb.push(SC)
    nr, nc = 10, 9
    cape_grid = []
    for r in range(nr):
        v = r / (nr - 1)  # 0=肩顶, 1=下摆
        z = lerp(1.40, 0.17, v)
        half_w = lerp(0.24, 0.44, v ** 0.85)
        base_y = lerp(0.115, 0.295, v) + 0.028 * math.sin(math.pi * v)
        row = []
        for c in range(nc):
            u = 1.0 - 2.0 * c / (nc - 1)  # +1 (+X左) -> -1 (-X右)
            x = u * half_w
            # 柔和披风波浪褶皱 + 肩部环抱弧度
            arch = 0.045 * (1.0 - u * u) * (1.0 - 0.5 * v)
            wave = 0.022 * (v ** 1.1) * math.cos(u * math.pi * 2.5)
            row.append(Vector((x, base_y + arch + wave, z)))
        cape_grid.append(row)
    cg = _build_double_sided_cloth(cape_grid, thick=0.011, hem_rows=1)
    mb.add(cg, {"outer": "cape_crimson", "inner": "cape_inner", "hem": "metal_gold_dark", "rim": "metal_gold_dark"})
    cape_obj = mb.build(W((0, 0, HIPS_Z)), torso)

    # ------------------------------------------------------------------ Head
    head_g = build_sculpted_head(HEAD_Z, rx_scale=1.04, ry_scale=1.02, nose_scale=1.18, chin_sharp=1.25)
    hs = Surface(head_g)
    mb = MB("Head")
    mb.push(SC)
    mb.add(head_g, cfg["skin"])
    mb.add(loft([(1.42, .046, .046, 0, .006), (1.57, .046, .048, 0, .010)], seg=12), cfg["skin"])
    for s in (1, -1):
        ear = uvsphere(1.0, 6, 4)
        ear.transform(T(s * 0.104, 0.012, HEAD_Z + 0.158) @ R('Z', s * 15) @ S(0.012, 0.02, 0.030))
        mb.add(ear, cfg["skin"])
    add_anime_face(mb, hs, cfg, head_z=HEAD_Z, rx_scale=1.04)
    head = mb.build(W((0, 0, HEAD_Z)), torso)

    # ------------------------------------------------------------------ Hair + Horned Imperial Crown (双角帝冠 + 金焰核心)
    mb = MB("Hair")
    mb.push(SC)
    mb.add(_hair_cap(HEAD_RINGS_BASE, HEAD_Z, rx_scale=1.04, ry_scale=1.02), cfg["hair"])
    # 额侧刚毅碎发
    for s in (1, -1):
        pts = [
            Vector((s * 0.082, -0.068, HEAD_Z + 0.25)), Vector((s * 0.104, -0.066, HEAD_Z + 0.16)),
            Vector((s * 0.108, -0.052, HEAD_Z + 0.05)), Vector((s * 0.100, -0.044, HEAD_Z - 0.06)),
        ]
        mb.add(sweep(pts, [(.024, .011), (.026, .012), (.020, .009), (0, 0)],
                     seg=5, normals=(s, -0.6, 0.1), smooth_sub=1), cfg["hair"])
    # 狂放长发 (HairBack)
    for i, x in enumerate((-0.095, -0.062, -0.030, 0.0, 0.030, 0.062, 0.095)):
        L = 1.0 - 0.16 * abs(x) / 0.095
        pts = [
            Vector((x * 0.85, 0.096, HEAD_Z + 0.24)), Vector((x, 0.120, HEAD_Z + 0.15)),
            Vector((x * 1.15, 0.142, HEAD_Z + 0.02)), Vector((x * 1.28, 0.156, HEAD_Z - 0.15 * L)),
            Vector((x * 1.38, 0.162, HEAD_Z - 0.34 * L)), Vector((x * 1.34, 0.156, HEAD_Z - 0.50 * L)),
        ]
        nr = [Vector((x * 4, 1, 0.1)).normalized()] * len(pts)
        mb.add(sweep(pts, [(.032, .014), (.042, .017), (.046, .017), (.042, .015), (.030, .011), (0, 0)],
                     seg=5, normals=nr, smooth_sub=0), cfg["hair"])

    # 巍峨双角黑金帝冠
    crown_base = loft_shell(
        [(HEAD_Z + 0.255, .106, .112, 0, .010),
         (HEAD_Z + 0.295, .098, .104, 0, .012),
         (HEAD_Z + 0.338, .084, .090, 0, .014)],
        0.012, seg=16, cap_top=False,
    )
    mb.add(crown_base, {"outer": "metal_obsidian", "inner": "metal_obsidian", "rim": "metal_gold_dark"})
    # 五峰皇家尖冕（正中最高峰镶嵌炽烈金核 glow_gold）
    for k in range(5):
        a = math.radians(-90 + (k - 2) * 30)
        base = Vector((0.094 * math.cos(a), 0.012 + 0.098 * math.sin(a), HEAD_Z + 0.312))
        outw = Vector((math.cos(a), math.sin(a), 0))
        hgt = 0.105 if k == 2 else (0.068 if k in (1, 3) else 0.048)
        g = sweep([base, base + outw * 0.008 + Vector((0, 0, hgt * 0.55)),
                   base + outw * 0.014 + Vector((0, 0, hgt))],
                  [(.018 if k == 2 else .013, .008), (.010, .005), (0, 0)], seg=4, normals=outw)
        mb.add(g, "metal_gold_bright" if k == 2 else "metal_gold_dark")
    # 帝冠正中炽烈金核
    cgem = disc_shape(0.018, 0.032, seg=4, thick=0.014)
    cgem.transform(frame_matrix((0.0, -0.090, HEAD_Z + 0.335), (0, -1, 0.15)))
    mb.add(cgem, "glow_gold", smooth=False)
    # 霸王双弯巨角（自冠两侧昂扬向外上弯卷，带暗金箍环）
    for s in (1, -1):
        h_pts = [
            Vector((s * 0.088, 0.005, HEAD_Z + 0.295)),
            Vector((s * 0.155, -0.015, HEAD_Z + 0.350)),
            Vector((s * 0.205, -0.035, HEAD_Z + 0.435)),
            Vector((s * 0.195, -0.052, HEAD_Z + 0.520)),
            Vector((s * 0.158, -0.064, HEAD_Z + 0.575)),
        ]
        mb.add(sweep(h_pts, [(.026, .024), (.022, .020), (.016, .015), (.010, .009), (0, 0)],
                     seg=8, smooth_sub=1), "horn_dark")
        for idx_r in (1, 2):
            rg = torus(0.023 if idx_r == 1 else 0.017, 0.0045, seg=12, rseg=4)
            rg.transform(T(h_pts[idx_r]) @ R('Y', s * 42))
            mb.add(rg, "metal_gold_bright")
    hs.free()
    hair_obj = mb.build(W((0, 0, HEAD_Z)), head)

    # ------------------------------------------------------------------ Arms / Armored Tasset Robe / Legs
    arms_map = _build_standard_arms(SC, W, torso, cfg, arm_x, style="warlord")

    mb = MB("Robe")
    mb.push(SC)
    sk = [
        (0.18, .285, .240), (0.34, .268, .224), (0.50, .246, .204), (0.66, .222, .182),
        (0.82, .198, .158), (0.94, .178, .138), (1.03, .162, .124),
    ]
    skg = loft_shell(sk, 0.013, seg=24, exp=2.3, cap_top=True, inner_rings=3, smooth_sub=1)
    mb.add(skg, {"outer": "robe_black", "top": "robe_black", "inner": "cape_inner", "rim": "metal_gold_dark"})
    mb.add(loft_shell([(0.175, .292, .247), (0.265, .282, .238)], 0.022, seg=24, exp=2.3, cap_top=False), "metal_gold_dark")
    # 四面黑金重甲裙甲片 (tassets)
    ssurf = Surface(loft(sk, seg=24, exp=2.3, smooth_sub=1))
    for ang_t, w_t in ((-90, 0.135), (0, 0.145), (180, 0.145)):
        pts, nrms = surf_path(ssurf, [(ang_t, 0.99), (ang_t, 0.80), (ang_t, 0.60), (ang_t, 0.44)], 0.012, sub=0)
        if len(pts) == 4:
            mb.add(ribbon(pts, nrms, [w_t * 0.85, w_t, w_t * 0.96, w_t * 0.68], 0.016, smooth_sub=1), "metal_obsidian")
            mb.add(ribbon([p + nr * 0.009 for p, nr in zip(pts, nrms)], nrms,
                          [w_t * 0.22, w_t * 0.25, w_t * 0.25, w_t * 0.16], 0.006, smooth_sub=1), "metal_gold_dark")
    ssurf.free()
    robe_obj = mb.build(W((0, 0, ROBE_Z)), hips)

    legs_map = _build_standard_legs(SC, W, hips, cfg, leg_x, style="warlord")

    rig_and_animate_character(
        name,
        {
            "Torso": torso, "Cape": cape_obj, "Head": head, "Hair": hair_obj,
            "ArmL": arms_map["ArmL"], "ArmR": arms_map["ArmR"],
            "Robe": robe_obj,
            "LegL": legs_map["LegL"], "LegR": legs_map["LegR"],
        },
        dict(
            wx=wx, hz=hz, arm_x=arm_x,
            HEAD_Z=HEAD_Z, SHOULDER_Z=SHOULDER_Z, HIP_JOINT_Z=HIP_JOINT_Z,
            HIPS_Z=HIPS_Z, ROBE_Z=ROBE_Z, LEG_X=leg_x,
        ),
    )
    print("  [%s] rigged skeleton & animations ready" % name)


# =============================================================================
# 5. spirit_beast —— 荒野妖兽 / 灵狼麒麟（独立四足骨骼 + 21 套 ProcAnim 完整动作）
# =============================================================================
def _build_beast_leg(side_x, is_front):
    """构建一条健硕四足妖兽腿（含肘/飞节、发光灵毛簇与三根弯利爪，掌底稳落 Z=0）。"""
    mb = MB("Leg" + ("F" if is_front else "B") + ("L" if side_x > 0 else "R"))
    s = 1 if side_x > 0 else -1
    if is_front:
        pts = [
            Vector((side_x * 0.94, -0.37, 0.80)),  # 肩胛
            Vector((side_x * 1.00, -0.33, 0.56)),  # 上臂
            Vector((side_x * 1.00, -0.31, 0.42)),  # 肘节
            Vector((side_x * 0.98, -0.36, 0.22)),  # 前臂
            Vector((side_x * 0.98, -0.39, 0.10)),  # 腕节
            Vector((side_x * 0.98, -0.45, 0.045)), # 兽掌
        ]
        rads = [(.102, .122), (.082, .092), (.066, .072), (.054, .058), (.050, .056), (.072, .086)]
        paw_y = -0.46
        tuft_z, tuft_y = 0.24, -0.31
    else:
        pts = [
            Vector((side_x * 0.95, 0.52, 0.78)),   # 臀胯
            Vector((side_x * 1.02, 0.46, 0.56)),   # 健硕大腿
            Vector((side_x * 1.00, 0.60, 0.36)),   # 后屈飞节
            Vector((side_x * 0.98, 0.56, 0.19)),   # 跖骨
            Vector((side_x * 0.98, 0.53, 0.10)),   # 踝节
            Vector((side_x * 0.98, 0.47, 0.045)),  # 后兽掌
        ]
        rads = [(.112, .135), (.092, .106), (.064, .074), (.052, .058), (.048, .054), (.070, .082)]
        paw_y = 0.46
        tuft_z, tuft_y = 0.34, 0.65

    leg_g = sweep(pts, rads, seg=10, normals=(0, -1, 0), smooth_sub=1)
    leg_g.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
    mb.add(leg_g, lambda c, n, t: "beast_fur_belly" if (n.z < -0.25 or c.z < 0.14) else ("beast_fur_mid" if c.z < 0.45 else "beast_fur_dark"))

    # 宽厚肉垫兽掌
    paw = uvsphere(1.0, 10, 6)
    paw.transform(T(side_x * 0.98, paw_y, 0.052) @ S(0.078, 0.092, 0.054))
    paw.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
    mb.add(paw, "beast_fur_dark")

    # 三根锋利弯爪
    for k in (-1, 0, 1):
        cx = side_x * 0.98 + k * 0.036
        cy0 = paw_y - 0.068
        cpts = [
            Vector((cx, cy0, 0.048)),
            Vector((cx + k * 0.006, cy0 - 0.042, 0.036)),
            Vector((cx + k * 0.010, cy0 - 0.072, 0.008)),
        ]
        mb.add(sweep(cpts, [(.013, .016), (.009, .011), (0, 0)], seg=5, normals=(0, 0, 1)), "claw_dark")

    # 麒麟肘/飞节后侧发光灵毛簇
    for k_t, (dz, ln, mat_t) in enumerate(((0.03, 0.18, "hair_beast_mane"), (-0.03, 0.15, "glow_cyan"))):
        t_pts = [
            Vector((side_x * 1.00, tuft_y, tuft_z + dz)),
            Vector((side_x * 1.02 + s * 0.02, tuft_y + ln * 0.55, tuft_z + dz + 0.03)),
            Vector((side_x * 1.04 + s * 0.03, tuft_y + ln, tuft_z + dz + 0.08)),
        ]
        mb.add(sweep(t_pts, [(.024, .016), (.016, .010), (0, 0)], seg=5, normals=(s, 0.2, 0.5)), mat_t)

    return mb.build((0, 0, 0))


def _build_beast_armature():
    """构建 17 根四足灵兽骨骼：Root, Hips, Spine, Chest, Neck, Head, HandR, Tail, TailTip,
    LegFL, ShinFL, LegFR, ShinFR, LegBL, ShinBL, LegBR, ShinBR。"""
    arm_data = bpy.data.armatures.new("Rig")
    arm_obj = bpy.data.objects.new("Rig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')

    def add_bone(nm, head, tail, parent=None, connect=False):
        b = arm_data.edit_bones.new(nm)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent is not None:
            b.parent = arm_data.edit_bones[parent]
            b.use_connect = connect
        return b

    add_bone("Root", (0, 0, 0), (0, 0, 0.24))
    add_bone("Hips", (0, 0.44, 0.80), (0, 0.14, 0.80), "Root")
    add_bone("Spine", (0, 0.14, 0.80), (0, -0.16, 0.81), "Hips", True)
    add_bone("Chest", (0, -0.16, 0.81), (0, -0.46, 0.84), "Spine", True)
    add_bone("Neck", (0, -0.46, 0.84), (0, -0.72, 1.08), "Chest", True)
    add_bone("Head", (0, -0.72, 1.08), (0, -1.08, 1.06), "Neck", True)
    # 兼容武器/技能挂点的虚拟 HandR 骨骼（位于兽吻前端，咬击时同步挥动）
    add_bone("HandR", (0, -1.04, 1.00), (0, -1.16, 0.98), "Head")

    add_bone("Tail", (0, 0.70, 0.80), (0, 1.14, 0.96), "Hips")
    add_bone("TailTip", (0, 1.14, 0.96), (0, 1.58, 1.18), "Tail", True)

    for s, suf in ((1, "L"), (-1, "R")):
        fx = s * 0.21
        add_bone("LegF" + suf, (fx, -0.36, 0.78), (fx, -0.31, 0.42), "Chest")
        add_bone("ShinF" + suf, (fx, -0.31, 0.42), (fx, -0.41, 0.06), "LegF" + suf, True)
        bx = s * 0.20
        add_bone("LegB" + suf, (bx, 0.52, 0.76), (bx, 0.60, 0.36), "Hips")
        add_bone("ShinB" + suf, (bx, 0.60, 0.36), (bx, 0.50, 0.06), "LegB" + suf, True)

    bpy.ops.object.mode_set(mode='OBJECT')
    return arm_obj


def _paint_beast_weights(part_name, obj):
    mw = obj.matrix_world
    for v in obj.data.vertices:
        wp = mw @ v.co
        x, y, z = wp.x, wp.y, wp.z
        i = v.index

        if part_name == "Torso":
            # 沿 Y 轴从臀 (+0.7) -> 脊 (+0.14) -> 胸 (-0.46) -> 颈 (-0.70) 平滑过渡
            if y > 0.26:
                t = _smooth01((0.40 - y) / 0.24)
                _add_weight(obj, i, "Hips", 1.0 - t * 0.45)
                _add_weight(obj, i, "Spine", t * 0.45)
            elif y > -0.04:
                t = _smooth01((0.26 - y) / 0.30)
                _add_weight(obj, i, "Hips", (1.0 - t) * 0.55)
                _add_weight(obj, i, "Spine", 0.45 + 0.35 * math.sin(math.pi * t))
                _add_weight(obj, i, "Chest", t * 0.55)
            elif y > -0.48:
                t = _smooth01((-0.04 - y) / 0.32)
                _add_weight(obj, i, "Spine", (1.0 - t) * 0.35)
                _add_weight(obj, i, "Chest", 0.65 + 0.35 * t)
            else:
                t = _smooth01((-0.44 - y) / 0.22)
                _add_weight(obj, i, "Chest", 1.0 - t)
                _add_weight(obj, i, "Neck", t)

        elif part_name == "Mane":
            t = _smooth01((-0.46 - y) / 0.28)
            _add_weight(obj, i, "Chest", (1.0 - t) * 0.72)
            _add_weight(obj, i, "Neck", 0.28 + t * 0.52)
            if y < -0.64:
                _add_weight(obj, i, "Head", _smooth01((-0.64 - y) / 0.14) * 0.35)

        elif part_name == "Head":
            if y > -0.70 and z < 1.04:
                t = _smooth01((-0.64 - y) / 0.12)
                _add_weight(obj, i, "Neck", 1.0 - t)
                _add_weight(obj, i, "Head", t)
            else:
                _add_weight(obj, i, "Head", 1.0)

        elif part_name == "Tail":
            if y < 0.78:
                t = _smooth01((y - 0.64) / 0.14)
                _add_weight(obj, i, "Hips", 1.0 - t)
                _add_weight(obj, i, "Tail", t)
            elif y < 1.18:
                t = _smooth01((y - 0.96) / 0.24)
                _add_weight(obj, i, "Tail", 1.0 - t * 0.5)
                _add_weight(obj, i, "TailTip", t * 0.5)
            else:
                t = _smooth01((y - 1.12) / 0.20)
                _add_weight(obj, i, "Tail", (1.0 - t) * 0.45)
                _add_weight(obj, i, "TailTip", 0.55 + 0.45 * t)

        elif part_name in ("LegFL", "LegFR"):
            suf = "L" if part_name == "LegFL" else "R"
            if z > 0.68:
                t_sh = _smooth01((z - 0.68) / 0.16) * 0.45
                _add_weight(obj, i, "Chest", t_sh)
                _add_weight(obj, i, "LegF" + suf, 1.0 - t_sh)
            elif z > 0.48:
                _add_weight(obj, i, "LegF" + suf, 1.0)
            elif z > 0.36:
                t = _smooth01((0.48 - z) / 0.12)
                _add_weight(obj, i, "LegF" + suf, 1.0 - t)
                _add_weight(obj, i, "ShinF" + suf, t)
            else:
                _add_weight(obj, i, "ShinF" + suf, 1.0)

        elif part_name in ("LegBL", "LegBR"):
            suf = "L" if part_name == "LegBL" else "R"
            if z > 0.64:
                t_hp = _smooth01((z - 0.64) / 0.16) * 0.45
                _add_weight(obj, i, "Hips", t_hp)
                _add_weight(obj, i, "LegB" + suf, 1.0 - t_hp)
            elif z > 0.42:
                _add_weight(obj, i, "LegB" + suf, 1.0)
            elif z > 0.30:
                t = _smooth01((0.42 - z) / 0.12)
                _add_weight(obj, i, "LegB" + suf, 1.0 - t)
                _add_weight(obj, i, "ShinB" + suf, t)
            else:
                _add_weight(obj, i, "ShinB" + suf, 1.0)

    _normalize_weights(obj)


def _bake_beast_animations(arm_obj):
    """为四足妖兽烘焙 ProcAnim 所需的全部 21 套骨骼动画。
    使用与世界轴对齐的直观角度 (pitch_up, yaw_left, roll_right)：
      - 脊柱/颈/头: pitch_up > 0 = 抬头/昂首挺胸；yaw_left > 0 = 向左转头；roll_right > 0 = 向右翻滚
      - 四肢 (Leg/Shin): pitch_up > 0 = 向前迈出/抬爪；pitch_up < 0 = 向后蹬伸/收膝
      - 尾巴 (Tail/TailTip): pitch_up > 0 = 翘尾上扬；yaw_left > 0 = 向左摆尾
      - Hips 4元组第4项 (left_x, fwd_y, up_z) = 世界米位移！
    """
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    arm_obj.animation_data_create()
    bones = [b.name for b in arm_obj.pose.bones]
    rest_mats = {bn: arm_obj.data.bones[bn].matrix_local.to_3x3() for bn in bones}

    TAIL_BONES = {"Tail", "TailTip"}

    def world_to_local_euler(bn, pitch_up_deg, yaw_left_deg, roll_right_deg):
        # 右手定则：绕 +X 转 -deg 使 -Y(前) 抬向 +Z(上)，并使 -Z(腿) 摆向 -Y(前)！
        # 尾巴朝 +Y(后)，绕 +X 转 +deg 使其抬向 +Z(上)！
        px = math.radians(pitch_up_deg if bn in TAIL_BONES else -pitch_up_deg)
        rz = math.radians(yaw_left_deg)
        ry = math.radians(-roll_right_deg)
        R_world = Matrix.Rotation(rz, 3, 'Z') @ Matrix.Rotation(px, 3, 'X') @ Matrix.Rotation(ry, 3, 'Y')
        R_rest = rest_mats[bn]
        R_local = R_rest.transposed() @ R_world @ R_rest
        return R_local.to_euler('XYZ')

    def world_to_local_loc(bn, left_x, fwd_y, up_z):
        R_rest = rest_mats[bn]
        return R_rest.transposed() @ Vector((left_x, -fwd_y, up_z))

    def bake(clip_name, keyframes):
        act = bpy.data.actions.new(name=clip_name)
        arm_obj.animation_data.action = act
        frames = sorted(keyframes.keys())
        for fr in frames:
            pm = keyframes[fr]
            for bn in bones:
                pb = arm_obj.pose.bones[bn]
                pb.rotation_mode = 'XYZ'
                spec = pm.get(bn)
                if spec is None:
                    pb.rotation_euler = (0.0, 0.0, 0.0)
                    pb.location = (0.0, 0.0, 0.0)
                elif len(spec) == 4:
                    pb.rotation_euler = world_to_local_euler(bn, spec[0], spec[1], spec[2])
                    pb.location = world_to_local_loc(bn, *spec[3])
                else:
                    pb.rotation_euler = world_to_local_euler(bn, spec[0], spec[1], spec[2])
                    pb.location = (0.0, 0.0, 0.0)
                pb.keyframe_insert(data_path='rotation_euler', frame=fr)
                if bn == "Hips":
                    pb.keyframe_insert(data_path='location', frame=fr)
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = clip_name
        strip = track.strips.new(clip_name, frames[0], act)
        strip.name = clip_name
        arm_obj.animation_data.action = None

    # 1. idle（循环 60 帧）：猛兽巡猎吐纳 + 灵尾缓摇 + 警觉微顾
    idle_a = {
        "Hips": (0, 0, 0, (0, 0, 0)),
        "Spine": (2, 0, 0), "Chest": (3, 0, 0), "Neck": (4, 0, 0), "Head": (-4, 3, 0),
        "Tail": (6, 8, 0), "TailTip": (10, 14, 0),
        "LegFL": (4, 0, 0), "ShinFL": (-4, 0, 0),
        "LegFR": (-4, 0, 0), "ShinFR": (4, 0, 0),
        "LegBL": (-3, 0, 0), "LegBR": (3, 0, 0),
    }
    idle_b = {
        "Hips": (1, 0, 0, (0, 0, 0.025)),
        "Spine": (-2, 0, 0), "Chest": (-2, 0, 0), "Neck": (8, -2, 0), "Head": (-2, -4, 0),
        "Tail": (12, -10, 0), "TailTip": (16, -18, 0),
        "LegFL": (2, 0, 0), "ShinFL": (-2, 0, 0),
        "LegFR": (-2, 0, 0), "ShinFR": (2, 0, 0),
        "LegBL": (-2, 0, 0), "LegBR": (2, 0, 0),
    }
    bake("idle", {1: idle_a, 30: idle_b, 60: idle_a})

    # 2. run（循环 20 帧）：迅猛四足狼豹飞驰奔袭（脊柱伸缩 + 前后肢大步交互蹬跃）
    run_1 = {
        "Hips": (12, 0, 0, (0, 0.04, 0.06)),
        "Spine": (10, 0, 0), "Chest": (8, 0, 0), "Neck": (-12, 0, 0), "Head": (-10, 0, 0),
        "LegFL": (54, 0, 0), "ShinFL": (-24, 0, 0),
        "LegFR": (42, 0, 0), "ShinFR": (-38, 0, 0),
        "LegBL": (-46, 0, 0), "ShinBL": (-16, 0, 0),
        "LegBR": (-38, 0, 0), "ShinBR": (-24, 0, 0),
        "Tail": (-12, 4, 0), "TailTip": (-8, 8, 0),
    }
    run_2 = {
        "Hips": (-8, 0, 0, (0, -0.02, -0.06)),
        "Spine": (-12, 0, 0), "Chest": (-8, 0, 0), "Neck": (14, 0, 0), "Head": (8, 0, 0),
        "LegFL": (-36, 0, 0), "ShinFL": (-48, 0, 0),
        "LegFR": (-44, 0, 0), "ShinFR": (-38, 0, 0),
        "LegBL": (48, 0, 0), "ShinBL": (-32, 0, 0),
        "LegBR": (40, 0, 0), "ShinBR": (-40, 0, 0),
        "Tail": (14, -5, 0), "TailTip": (16, -10, 0),
    }
    bake("run", {1: run_1, 10: run_2, 20: run_1})

    # 3. jump：腾空扑跃
    bake("jump", {
        1: {
            "Hips": (20, 0, 0, (0, 0.06, 0.16)), "Spine": (10, 0, 0), "Chest": (8, 0, 0),
            "Neck": (-8, 0, 0), "Head": (-10, 0, 0),
            "LegFL": (62, 0, 0), "ShinFL": (-30, 0, 0),
            "LegFR": (56, 0, 0), "ShinFR": (-34, 0, 0),
            "LegBL": (-52, 0, 0), "ShinBL": (-18, 0, 0),
            "LegBR": (-48, 0, 0), "ShinBR": (-22, 0, 0),
            "Tail": (-18, 0, 0), "TailTip": (-14, 0, 0),
        },
        15: {
            "Hips": (10, 0, 0, (0, 0.04, 0.10)), "Spine": (4, 0, 0), "Chest": (4, 0, 0),
            "LegFL": (48, 0, 0), "ShinFL": (-24, 0, 0),
            "LegFR": (44, 0, 0), "ShinFR": (-26, 0, 0),
            "LegBL": (-36, 0, 0), "ShinBL": (-24, 0, 0),
            "LegBR": (-32, 0, 0), "ShinBR": (-26, 0, 0),
            "Tail": (-10, 0, 0),
        },
    })

    # 4. meditate（循环 60 帧）：灵兽盘卧吐纳
    med_a = {
        "Hips": (4, 0, 0, (0, 0, -0.44)),
        "Spine": (2, 0, 0), "Chest": (4, 0, 0), "Neck": (-10, 0, 0), "Head": (-8, 0, 0),
        "LegFL": (68, 0, -10), "ShinFL": (-105, 0, 0),
        "LegFR": (68, 0, 10), "ShinFR": (-105, 0, 0),
        "LegBL": (64, 0, -14), "ShinBL": (-110, 0, 0),
        "LegBR": (64, 0, 14), "ShinBR": (-110, 0, 0),
        "Tail": (-16, 36, 0), "TailTip": (-6, 48, 0),
    }
    med_b = dict(med_a)
    med_b["Hips"] = (4, 0, 0, (0, 0, -0.41))
    med_b["Chest"] = (8, 0, 0)
    bake("meditate", {1: med_a, 30: med_b, 60: med_a})

    # 5. fly（循环 32 帧）：麒麟御风踏云奔腾
    fly_a = {
        "Hips": (10, 0, 0, (0, 0, 0.12)),
        "Spine": (6, 0, 0), "Chest": (8, 0, 0), "Neck": (8, 0, 0), "Head": (-14, 0, 0),
        "LegFL": (48, 0, 0), "ShinFL": (-52, 0, 0),
        "LegFR": (22, 0, 0), "ShinFR": (-66, 0, 0),
        "LegBL": (-38, 0, 0), "ShinBL": (-26, 0, 0),
        "LegBR": (-18, 0, 0), "ShinBR": (-44, 0, 0),
        "Tail": (12, 12, 0), "TailTip": (16, 20, 0),
    }
    fly_b = {
        "Hips": (4, 0, 0, (0, 0, 0.20)),
        "Spine": (-4, 0, 0), "Chest": (4, 0, 0), "Neck": (12, 0, 0), "Head": (-12, 0, 0),
        "LegFL": (22, 0, 0), "ShinFL": (-66, 0, 0),
        "LegFR": (48, 0, 0), "ShinFR": (-52, 0, 0),
        "LegBL": (-18, 0, 0), "ShinBL": (-44, 0, 0),
        "LegBR": (-38, 0, 0), "ShinBR": (-26, 0, 0),
        "Tail": (18, -12, 0), "TailTip": (22, -20, 0),
    }
    bake("fly", {1: fly_a, 16: fly_b, 32: fly_a})

    # 6. block（循环 30 帧）：伏身龇牙顶角硬抗架势
    blk = {
        "Hips": (-8, 0, 0, (0, -0.06, -0.18)),
        "Spine": (-6, 0, 0), "Chest": (-8, 0, 0), "Neck": (-14, 0, 0), "Head": (-16, 0, 0),
        "LegFL": (32, 0, -14), "ShinFL": (-46, 0, 0),
        "LegFR": (32, 0, 14), "ShinFR": (-46, 0, 0),
        "LegBL": (-18, 0, -10), "ShinBL": (16, 0, 0),
        "LegBR": (-18, 0, 10), "ShinBR": (16, 0, 0),
        "Tail": (24, 0, 0), "TailTip": (18, 0, 0),
    }
    bake("block", {1: blk, 30: blk})

    # 7. channel（循环 30 帧）：聚灵吞吐妖气
    ch_a = {
        "Hips": (8, 0, 0, (0, 0, -0.06)), "Spine": (8, 0, 0), "Chest": (10, 0, 0),
        "Neck": (22, 0, 0), "Head": (12, 0, 0),
        "LegFL": (18, 0, 0), "ShinFL": (-24, 0, 0),
        "LegFR": (18, 0, 0), "ShinFR": (-24, 0, 0),
        "Tail": (28, 12, 0), "TailTip": (24, 18, 0),
    }
    ch_b = dict(ch_a)
    ch_b["Neck"] = (28, 0, 0)
    ch_b["Tail"] = (32, -12, 0)
    bake("channel", {1: ch_a, 15: ch_b, 30: ch_a})

    # 8. kneel：重伤虚弱伏地喘息（魂离态）
    kn = {
        "Hips": (-10, 0, 0, (0, 0, -0.34)),
        "Spine": (-8, 0, 0), "Chest": (-12, 0, 0), "Neck": (-22, 6, 0), "Head": (-18, 8, 0),
        "LegFL": (58, 0, -16), "ShinFL": (-92, 0, 0),
        "LegFR": (58, 0, 16), "ShinFR": (-92, 0, 0),
        "LegBL": (36, 0, -12), "ShinBL": (-68, 0, 0),
        "LegBR": (36, 0, 12), "ShinBR": (-68, 0, 0),
        "Tail": (-22, 14, 0), "TailTip": (-16, 20, 0),
    }
    bake("kneel", {1: kn, 30: kn})

    # 9. dead：侧身倒地毙命
    dd = {
        "Hips": (0, 0, 86, (0, 0, -0.58)),
        "Spine": (-8, 12, 0), "Chest": (-6, 10, 0), "Neck": (-16, 18, 0), "Head": (-12, 16, 0),
        "LegFL": (28, 0, -24), "ShinFL": (-32, 0, 0),
        "LegFR": (12, 0, 18), "ShinFR": (-24, 0, 0),
        "LegBL": (-16, 0, -20), "ShinBL": (-28, 0, 0),
        "LegBR": (8, 0, 16), "ShinBR": (-20, 0, 0),
        "Tail": (-18, -22, 0), "TailTip": (-12, -26, 0),
    }
    bake("dead", {1: dd, 15: dd})

    # 10. slash1（14 帧）：疾扑左向猛咬 + 右前爪挥击
    bake("slash1", {
        1: {
            "Hips": (4, -18, 0, (0, -0.10, -0.08)), "Spine": (6, -16, 0), "Chest": (8, -18, 0),
            "Neck": (16, -22, 0), "Head": (10, -18, 0),
            "LegFR": (54, 0, 16), "ShinFR": (-66, 0, 0),
            "LegFL": (-12, 0, 0),
            "Tail": (22, 20, 0),
        },
        7: {
            "Hips": (-8, 22, 0, (0, 0.24, -0.02)), "Spine": (-10, 20, 0), "Chest": (-8, 24, 0),
            "Neck": (-22, 28, 0), "Head": (-16, 24, 0),
            "LegFR": (72, 0, -12), "ShinFR": (-18, 0, 0),
            "LegFL": (-24, 0, 0),
            "LegBL": (-36, 0, 0), "LegBR": (-32, 0, 0),
            "Tail": (12, -26, 0), "TailTip": (10, -32, 0),
        },
        14: idle_a,
    })

    # 11. slash2（14 帧）：反身右向撕咬 + 左前爪横扫
    bake("slash2", {
        1: {
            "Hips": (4, 18, 0, (0, -0.08, -0.08)), "Spine": (6, 16, 0), "Chest": (8, 18, 0),
            "Neck": (14, 22, 0), "Head": (8, 18, 0),
            "LegFL": (56, 0, -16), "ShinFL": (-64, 0, 0),
            "Tail": (22, -20, 0),
        },
        7: {
            "Hips": (-8, -22, 0, (0, 0.24, -0.02)), "Spine": (-10, -20, 0), "Chest": (-8, -24, 0),
            "Neck": (-20, -28, 0), "Head": (-16, -24, 0),
            "LegFL": (74, 0, 12), "ShinFL": (-16, 0, 0),
            "LegFR": (-24, 0, 0),
            "LegBL": (-34, 0, 0), "LegBR": (-38, 0, 0),
            "Tail": (12, 26, 0), "TailTip": (10, 32, 0),
        },
        14: idle_a,
    })

    # 12. slash3（18 帧）：凌空高扑重压撕咬！
    bake("slash3", {
        1: {
            "Hips": (26, 0, 0, (0, -0.14, -0.14)), "Spine": (18, 0, 0), "Chest": (16, 0, 0),
            "Neck": (18, 0, 0), "Head": (6, 0, 0),
            "LegFL": (78, 0, -14), "ShinFL": (-72, 0, 0),
            "LegFR": (78, 0, 14), "ShinFR": (-72, 0, 0),
            "LegBL": (36, 0, 0), "ShinBL": (-68, 0, 0),
            "LegBR": (36, 0, 0), "ShinBR": (-68, 0, 0),
            "Tail": (34, 0, 0),
        },
        6: {
            "Hips": (18, 0, 0, (0, 0.16, 0.26)), "Spine": (10, 0, 0), "Chest": (8, 0, 0),
            "Neck": (-8, 0, 0), "Head": (-12, 0, 0),
            "LegFL": (82, 0, -8), "ShinFL": (-24, 0, 0),
            "LegFR": (82, 0, 8), "ShinFR": (-24, 0, 0),
            "LegBL": (-52, 0, 0), "ShinBL": (-16, 0, 0),
            "LegBR": (-52, 0, 0), "ShinBR": (-16, 0, 0),
            "Tail": (-20, 0, 0),
        },
        11: {
            "Hips": (-16, 0, 0, (0, 0.34, -0.16)), "Spine": (-14, 0, 0), "Chest": (-12, 0, 0),
            "Neck": (-22, 0, 0), "Head": (-14, 0, 0),
            "LegFL": (46, 0, -12), "ShinFL": (-52, 0, 0),
            "LegFR": (46, 0, 12), "ShinFR": (-52, 0, 0),
            "LegBL": (-26, 0, 0), "LegBR": (-26, 0, 0),
            "Tail": (28, 0, 0), "TailTip": (26, 0, 0),
        },
        18: idle_a,
    })

    # 13. thrust（16 帧）：低伏蓄力 → 麒麟双角猛烈突刺冲撞
    bake("thrust", {
        1: {
            "Hips": (-12, 0, 0, (0, -0.22, -0.20)), "Spine": (-10, 0, 0), "Chest": (-8, 0, 0),
            "Neck": (-16, 0, 0), "Head": (-22, 0, 0),
            "LegFL": (40, 0, 0), "ShinFL": (-72, 0, 0),
            "LegFR": (40, 0, 0), "ShinFR": (-72, 0, 0),
            "LegBL": (46, 0, 0), "ShinBL": (-76, 0, 0),
            "LegBR": (46, 0, 0), "ShinBR": (-76, 0, 0),
        },
        7: {
            "Hips": (8, 0, 0, (0, 0.36, 0.04)), "Spine": (6, 0, 0), "Chest": (4, 0, 0),
            "Neck": (-12, 0, 0), "Head": (-28, 0, 0),
            "LegFL": (-42, 0, 0), "ShinFL": (-28, 0, 0),
            "LegFR": (56, 0, 0), "ShinFR": (-18, 0, 0),
            "LegBL": (-54, 0, 0), "ShinBL": (-16, 0, 0),
            "LegBR": (-48, 0, 0), "ShinBR": (-20, 0, 0),
            "Tail": (-22, 0, 0), "TailTip": (-16, 0, 0),
        },
        16: idle_a,
    })

    # 14. cast（16 帧）：仰首喷吐妖息灵弹
    bake("cast", {
        1: {"Spine": (6, 0, 0), "Chest": (8, 0, 0), "Neck": (26, 0, 0), "Head": (18, 0, 0), "Tail": (22, 0, 0)},
        8: {
            "Hips": (-6, 0, 0, (0, 0.14, -0.06)), "Spine": (-10, 0, 0), "Chest": (-10, 0, 0),
            "Neck": (-18, 0, 0), "Head": (-8, 0, 0),
            "LegFL": (28, 0, 0), "ShinFL": (-32, 0, 0),
            "LegFR": (28, 0, 0), "ShinFR": (-32, 0, 0),
            "Tail": (30, 0, 0), "TailTip": (26, 0, 0),
        },
        16: idle_a,
    })

    # 15. cast_big（24 帧）：人立仰天长啸（啸月震天妖吼！）
    bake("cast_big", {
        1: {
            "Hips": (-8, 0, 0, (0, -0.06, -0.16)), "Spine": (-6, 0, 0), "Neck": (-12, 0, 0),
            "LegFL": (32, 0, 0), "ShinFL": (-52, 0, 0),
            "LegFR": (32, 0, 0), "ShinFR": (-52, 0, 0),
            "LegBL": (30, 0, 0), "ShinBL": (-52, 0, 0),
            "LegBR": (30, 0, 0), "ShinBR": (-52, 0, 0),
        },
        10: {
            "Hips": (36, 0, 0, (0, -0.08, 0.14)), "Spine": (18, 0, 0), "Chest": (18, 0, 0),
            "Neck": (38, 0, 0), "Head": (32, 0, 0),
            "LegFL": (56, 0, -16), "ShinFL": (-82, 0, 0),
            "LegFR": (56, 0, 16), "ShinFR": (-82, 0, 0),
            "LegBL": (-26, 0, 0), "ShinBL": (-16, 0, 0),
            "LegBR": (-26, 0, 0), "ShinBR": (-16, 0, 0),
            "Tail": (-26, 0, 0), "TailTip": (-18, 0, 0),
        },
        17: {
            "Hips": (-10, 0, 0, (0, 0.16, -0.14)), "Spine": (-12, 0, 0), "Chest": (-12, 0, 0),
            "Neck": (-16, 0, 0), "Head": (-14, 0, 0),
            "LegFL": (44, 0, -10), "ShinFL": (-48, 0, 0),
            "LegFR": (44, 0, 10), "ShinFR": (-48, 0, 0),
            "Tail": (34, 0, 0), "TailTip": (28, 0, 0),
        },
        24: idle_a,
    })

    # 16. blood_slash（16 帧）：狂暴旋身双爪血裂扫击
    bake("blood_slash", {
        1: {
            "Hips": (8, -32, 0, (0, -0.08, -0.10)), "Spine": (8, -28, 0), "Chest": (10, -32, 0),
            "Neck": (10, -24, 0), "Head": (6, -18, 0),
            "LegFR": (64, 0, 22), "ShinFR": (-52, 0, 0),
            "Tail": (20, 34, 0),
        },
        8: {
            "Hips": (-6, 36, 0, (0, 0.22, -0.04)), "Spine": (-8, 32, 0), "Chest": (-6, 36, 0),
            "Neck": (-16, 32, 0), "Head": (-12, 26, 0),
            "LegFR": (76, 0, -24), "ShinFR": (-16, 0, 0),
            "LegFL": (62, 0, -20), "ShinFL": (-24, 0, 0),
            "Tail": (18, -38, 0), "TailTip": (16, -42, 0),
        },
        16: idle_a,
    })

    # 17. claw（14 帧）：人立扑爪撕裂
    bake("claw", {
        1: {
            "Hips": (24, 14, 0, (0, -0.06, 0.06)), "Spine": (14, 12, 0), "Chest": (14, 16, 0),
            "Neck": (10, 14, 0),
            "LegFL": (88, 0, -22), "ShinFL": (-56, 0, 0),
            "LegFR": (28, 0, 10), "ShinFR": (-46, 0, 0),
        },
        7: {
            "Hips": (-8, -16, 0, (0, 0.22, -0.08)), "Spine": (-12, -14, 0), "Chest": (-10, -18, 0),
            "Neck": (-18, -16, 0), "Head": (-10, -12, 0),
            "LegFL": (58, 0, 18), "ShinFL": (-14, 0, 0),
            "LegFR": (-24, 0, 0),
            "Tail": (24, 24, 0),
        },
        14: idle_a,
    })

    # 18. dodge（12 帧）：低身迅捷侧跃闪避
    bake("dodge", {
        1: {
            "Hips": (-10, 0, -16, (-0.18, 0.14, -0.22)), "Spine": (-10, 0, 0), "Chest": (-8, 0, 0),
            "Neck": (14, 0, 0), "Head": (12, 0, 0),
            "LegFL": (52, 0, 0), "ShinFL": (-84, 0, 0),
            "LegFR": (52, 0, 0), "ShinFR": (-84, 0, 0),
            "LegBL": (-32, 0, 0), "ShinBL": (-44, 0, 0),
            "LegBR": (-32, 0, 0), "ShinBR": (-44, 0, 0),
            "Tail": (-16, 22, 0),
        },
        12: idle_a,
    })

    # 19. stagger（18 帧）：受重击后仰踉跄硬直
    bake("stagger", {
        1: {
            "Hips": (20, 12, 0, (0, -0.22, -0.08)), "Spine": (14, 10, 0), "Chest": (14, 12, 0),
            "Neck": (26, 16, 0), "Head": (20, 14, 0),
            "LegFL": (48, 0, -14), "ShinFL": (-62, 0, 0),
            "LegFR": (42, 0, 14), "ShinFR": (-56, 0, 0),
            "LegBL": (24, 0, 0), "ShinBL": (-42, 0, 0),
            "LegBR": (20, 0, 0), "ShinBR": (-38, 0, 0),
            "Tail": (-28, 16, 0),
        },
        18: idle_a,
    })

    # 20. flinch（10 帧）：受击急颤微顿
    bake("flinch", {
        1: idle_a,
        4: {
            "Hips": (6, -8, 0, (0, -0.08, -0.04)), "Spine": (8, -8, 0), "Chest": (10, -10, 0),
            "Neck": (16, -12, 0), "Head": (14, -10, 0), "Tail": (-14, 12, 0),
        },
        10: idle_a,
    })

    # 21. parried（14 帧）：扑击被弹反震仰
    bake("parried", {
        1: {
            "Hips": (26, -16, 0, (0, -0.20, 0.04)), "Spine": (16, -14, 0), "Chest": (16, -18, 0),
            "Neck": (28, -22, 0), "Head": (24, -18, 0),
            "LegFL": (66, 0, -24), "ShinFL": (-58, 0, 0),
            "LegFR": (66, 0, 24), "ShinFR": (-58, 0, 0),
            "Tail": (-24, -20, 0),
        },
        14: idle_a,
    })

    for pb in arm_obj.pose.bones:
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
    bpy.ops.object.mode_set(mode='OBJECT')
    print("  [BeastRig] baked %d quadruped clips across %d bones" % (len(arm_obj.animation_data.nla_tracks), len(bones)))


def asset_spirit_beast():
    name = "spirit_beast"

    # ------------------------------------------------------------------ Torso (健硕狼麒麟躯干 + 背脊灵刺)
    mb = MB("Torso")
    body_pts = [
        Vector((0, 0.74, 0.76)),   # 臀尖
        Vector((0, 0.56, 0.79)),   # 健硕后胯
        Vector((0, 0.26, 0.81)),   # 收紧狼腰
        Vector((0, -0.05, 0.80)),  # 胸肋
        Vector((0, -0.36, 0.79)),  # 宽阔雄胸
        Vector((0, -0.56, 0.84)),  # 胸颈衔接
        Vector((0, -0.70, 1.02)),  # 颈根
    ]
    body_rads = [
        (.065, .070), (.215, .215), (.162, .168), (.212, .228),
        (.254, .268), (.195, .205), (.128, .136),
    ]
    torso_g = sweep(body_pts, body_rads, seg=16, normals=(0, 0, 1), exp=2.2, smooth_sub=1)
    mb.add(torso_g, lambda c, n, t: "beast_fur_belly" if (n.z < -0.32 or c.z < 0.64) else (
        "beast_fur_mid" if n.z < 0.28 else "beast_fur_dark"))
    # 背脊 6 枚苍青发光麒麟骨刺
    for k in range(6):
        y_s = -0.34 + k * 0.165
        z_s = 1.02 - 0.05 * abs(y_s - 0.05)
        h_s = 0.14 - 0.012 * k
        sp = sweep(
            [Vector((0, y_s, z_s - 0.02)),
             Vector((0, y_s + 0.06, z_s + h_s * 0.58)),
             Vector((0, y_s + 0.13, z_s + h_s))],
            [(.024, .034), (.014, .022), (0, 0)], seg=4, normals=(0, 0, 1),
        )
        mb.add(sp, "glow_cyan" if k % 2 == 0 else "hair_beast_mane")
    torso_obj = mb.build((0, 0, 0))

    # ------------------------------------------------------------------ Mane (厚实蓬松发光颈鬃与胸毛)
    mb = MB("Mane")
    # 围绕颈肩的 14 簇放射状灵鬃毛簇（深蓝底鬃 + 苍青长鬃 + 6 簇发光青焰鬃刺）
    for k in range(14):
        ang = 2.0 * math.pi * k / 14.0
        ca, sa = math.cos(ang), math.sin(ang)
        is_bottom = sa < -0.35
        r_base = 0.175 if not is_bottom else 0.195
        y0 = -0.54 - 0.08 * sa
        z0 = 0.90 + 0.14 * sa
        out_dir = Vector((ca * 0.85, 0.55 if not is_bottom else -0.25, sa * 0.65 + 0.20)).normalized()
        L = 0.28 if (k % 2 == 0) else 0.22
        p0 = Vector((ca * r_base * 0.8, y0, z0))
        p1 = p0 + out_dir * (L * 0.55) + Vector((0, 0.06, 0.02))
        p2 = p0 + out_dir * L + Vector((0, 0.14, 0.04))
        g = sweep([p0, p1, p2], [(.052, .034), (.034, .022), (0, 0)], seg=5, normals=out_dir, smooth_sub=1)
        mat = "glow_cyan" if (k % 3 == 0 and not is_bottom) else ("hair_beast_mane" if k % 2 == 0 else "beast_fur_dark")
        mb.add(g, mat)
    mane_obj = mb.build((0, 0, 0))

    # ------------------------------------------------------------------ Head (狼麒麟凶猛兽首 + 发光青目 + 獠牙 + 分叉麒麟角)
    mb = MB("Head")
    # 颅骨与修长凶猛上吻部
    skull_pts = [
        Vector((0, -0.62, 1.04)),
        Vector((0, -0.76, 1.13)),
        Vector((0, -0.92, 1.11)),
        Vector((0, -1.06, 1.07)),
        Vector((0, -1.14, 1.05)),
    ]
    skull_rads = [(.135, .132), (.148, .138), (.106, .092), (.072, .062), (.042, .038)]
    skull_g = sweep(skull_pts, skull_rads, seg=14, normals=(0, 0, 1), exp=2.3, smooth_sub=1)
    mb.add(skull_g, lambda c, n, t: "beast_fur_mid" if c.y < -0.94 else "beast_fur_dark")
    # 黑色鼻头
    nose = uvsphere(1.0, 8, 5)
    nose.transform(T(0, -1.155, 1.068) @ S(0.044, 0.028, 0.030))
    mb.add(nose, "nose_dark")
    # 微微张开的凶狠下颌 + 血暗口腔
    jaw_pts = [
        Vector((0, -0.78, 1.01)),
        Vector((0, -0.94, 0.96)),
        Vector((0, -1.09, 0.945)),
    ]
    mb.add(sweep(jaw_pts, [(.096, .048), (.072, .036), (.042, .024)],
                 seg=10, normals=(0, 0, 1), smooth_sub=1), "beast_fur_belly")
    maw = box((0.088, 0.22, 0.040), (0.0, -0.94, 1.005), bevel=0.008, segs=1)
    mb.add(maw, "cape_inner")
    # 锐利雪白獠牙（上下双犬齿 + 侧齿）
    for s in (1, -1):
        # 上犬齿（弯曲向下）
        uf = sweep([Vector((s * 0.046, -1.065, 1.035)), Vector((s * 0.044, -1.072, 0.985)),
                    Vector((s * 0.042, -1.065, 0.955))], [(.012, .012), (.008, .008), (0, 0)], seg=5)
        mb.add(uf, "fang_white")
        # 下犬齿（微弯向上）
        lf = sweep([Vector((s * 0.036, -1.045, 0.962)), Vector((s * 0.036, -1.050, 1.002)),
                    Vector((s * 0.035, -1.046, 1.022))], [(.010, .010), (.006, .006), (0, 0)], seg=5)
        mb.add(lf, "fang_white")
        # 后侧裂齿
        sf = sweep([Vector((s * 0.056, -0.985, 1.025)), Vector((s * 0.056, -0.985, 0.988))],
                   [(.010, .014), (0, 0)], seg=4)
        mb.add(sf, "fang_white")
    # 威严厚重眉脊 + 发光苍青凶目 (glow_cyan)
    for s in (1, -1):
        brow = sweep(
            [Vector((s * 0.032, -0.96, 1.185)), Vector((s * 0.095, -0.89, 1.215)),
             Vector((s * 0.135, -0.80, 1.200))],
            [(.018, .022), (.024, .024), (.012, .014)], seg=6, normals=(0, 0, 1),
        )
        mb.add(brow, "beast_fur_dark")
        eye_loc = Vector((s * 0.092, -0.915, 1.158))
        eye_nrm = Vector((s * 0.72, -0.68, 0.10)).normalized()
        M_eye = frame_matrix(eye_loc, eye_nrm)
        mb.add(disc_shape(0.032, 0.017, seg=10, thick=0.012, tilt=s * -18), "glow_cyan", xf=M_eye)
        # 颊侧麒麟灵须鬃毛
        cheek = sweep(
            [Vector((s * 0.115, -0.82, 1.06)), Vector((s * 0.195, -0.74, 1.05)),
             Vector((s * 0.255, -0.66, 1.08))],
            [(.032, .020), (.022, .014), (0, 0)], seg=5, normals=(s, 0.2, 0.5),
        )
        mb.add(cheek, "hair_beast_mane")
        # 后掠尖狼耳
        ear = sweep(
            [Vector((s * 0.092, -0.74, 1.21)), Vector((s * 0.145, -0.66, 1.32)),
             Vector((s * 0.180, -0.58, 1.41))],
            [(.040, .024), (.028, .016), (0, 0)], seg=5, normals=(s * 0.4, -0.8, 0.3),
        )
        mb.add(ear, "beast_fur_dark")
        ear_in = sweep(
            [Vector((s * 0.096, -0.755, 1.22)), Vector((s * 0.142, -0.680, 1.31)),
             Vector((s * 0.168, -0.615, 1.37))],
            [(.022, .010), (.014, .007), (0, 0)], seg=4, normals=(s * 0.4, -0.8, 0.3),
        )
        mb.add(ear_in, "hair_beast_mane")
        # 双支麒麟玉角（主干向后上昂扬弯曲 + 锋利前分叉 + 发光灵环）
        h_pts = [
            Vector((s * 0.068, -0.81, 1.22)),
            Vector((s * 0.125, -0.72, 1.36)),
            Vector((s * 0.185, -0.58, 1.49)),
            Vector((s * 0.215, -0.45, 1.59)),
        ]
        horn_g = sweep(h_pts, [(.028, .028), (.022, .022), (.014, .014), (0, 0)], seg=7, smooth_sub=1)
        mb.add(horn_g, lambda c, n, t: "glow_cyan" if c.z > 1.50 else "horn_ivory")
        # 前分叉小角
        tine = sweep(
            [h_pts[1], h_pts[1] + Vector((s * 0.035, -0.075, 0.085)),
             h_pts[1] + Vector((s * 0.045, -0.120, 0.145))],
            [(.016, .016), (.010, .010), (0, 0)], seg=6,
        )
        mb.add(tine, "horn_ivory")
    head_obj = mb.build((0, 0, 0))

    # ------------------------------------------------------------------ Tail (蓬松带刺灵尾 + 发光青焰尾尖)
    mb = MB("Tail")
    t_pts = [
        Vector((0, 0.68, 0.80)),
        Vector((0, 0.90, 0.84)),
        Vector((0, 1.14, 0.96)),
        Vector((0, 1.38, 1.12)),
        Vector((0, 1.56, 1.22)),
        Vector((0, 1.68, 1.20)),
    ]
    t_rads = [(.058, .058), (.086, .086), (.112, .106), (.106, .098), (.062, .058), (0, 0)]
    tg = sweep(t_pts, t_rads, seg=10, normals=(0, 0, 1), smooth_sub=1)
    mb.add(tg, lambda c, n, t: "glow_cyan" if c.y > 1.40 else ("hair_beast_mane" if c.y > 1.12 else "beast_fur_dark"))
    # 尾部 4 簇灵毛尖刺
    for k, (idx, ang, mat_t) in enumerate(((2, 36, "hair_beast_mane"), (2, -36, "hair_beast_mane"),
                                           (3, 25, "glow_cyan"), (3, -25, "glow_cyan"))):
        pa, pb = t_pts[idx], t_pts[idx + 1]
        tang = (pb - pa).normalized()
        rad_a = math.radians(ang)
        off = Vector((math.sin(rad_a), 0.1, math.cos(rad_a))).normalized()
        sp = sweep([pa + off * 0.06, pa + tang * 0.11 + off * 0.13, pa + tang * 0.22 + off * 0.16],
                   [(.026, .018), (.016, .011), (0, 0)], seg=5, normals=off)
        mb.add(sp, mat_t)
    tail_obj = mb.build((0, 0, 0))

    # ------------------------------------------------------------------ 4 条健硕四足
    leg_fl = _build_beast_leg(0.21, True)
    leg_fr = _build_beast_leg(-0.21, True)
    leg_bl = _build_beast_leg(0.20, False)
    leg_br = _build_beast_leg(-0.20, False)

    # ------------------------------------------------------------------ 四足骨骼绑定、平滑蒙皮与 21 套动画烘焙
    bpy.context.view_layer.update()
    arm_obj = _build_beast_armature()
    parts = {
        "Torso": torso_obj, "Mane": mane_obj, "Head": head_obj, "Tail": tail_obj,
        "LegFL": leg_fl, "LegFR": leg_fr, "LegBL": leg_bl, "LegBR": leg_br,
    }
    meshes = []
    for pname, obj in parts.items():
        _paint_beast_weights(pname, obj)
        meshes.append(obj)

    bpy.ops.object.select_all(action='DESELECT')
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "BeastMesh"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    body.parent = arm_obj
    mod = body.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj
    mod.use_vertex_groups = True

    _bake_beast_animations(arm_obj)
    print("  [%s] quadruped rigged skeleton & 21 animations ready" % name)


# =============================================================================
# CLI 入口
# =============================================================================
ASSETS = [
    ("elder_sage", asset_elder_sage),
    ("fairy_maiden", asset_fairy_maiden),
    ("fox_demon", asset_fox_demon),
    ("boss_warlord", asset_boss_warlord),
    ("spirit_beast", asset_spirit_beast),
]


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=DEFAULT_OUT, help="glb 输出目录")
    ap.add_argument("--blend", default=DEFAULT_BLEND, help=".blend 输出目录 ('' 表示不保存)")
    ap.add_argument("--only", default="", help="逗号分隔的资源名")
    args = ap.parse_args(argv)
    only = [s.strip() for s in args.only.split(",") if s.strip()]
    report = []
    for name, fn in ASSETS:
        if only and name not in only:
            continue
        t0 = time.time()
        print("=== building %s" % name)
        reset_scene()
        fn()
        tris = scene_tri_count()
        path = export_asset(name, args.out, args.blend or None)
        report.append((name, tris, os.path.getsize(path)))
        print("=== %s: %d tris -> %s (%.1fs)" % (name, tris, path, time.time() - t0))
    print("\n==== EXTRA CHARS SUMMARY ====")
    for name, tris, size in report:
        print("  %-20s %6d tris  %7.1f KB" % (name, tris, size / 1024))


if __name__ == "__main__":
    main()
