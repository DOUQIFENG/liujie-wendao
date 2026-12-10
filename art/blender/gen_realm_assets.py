"""
gen_realm_assets.py — 《六界问道》六界专属程序化 3D 美术资源生成脚本 (Blender 5.x, 无界面运行)

覆盖妖界、冥界、魔界、仙界、神界共 13 套特色建筑、植被与地标资产，
与 gen_assets.py 共享 lib_mesh.py 与导出约定 (Z 向上, 1 单位 = 1 米, 正面 = -Y,
glow_* 前缀材质在 Godot 端自动识别为自发光)。

用法:
    blender -b --factory-startup -P gen_realm_assets.py -- [--out <glb目录>] [--blend <blend目录>] [--only a,b]
"""
import argparse
import math
import os
import random
import sys
import time

import bpy
import bmesh
from mathutils import Vector, Matrix, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib_mesh import *  # noqa: F401,F403
from gen_assets import (
    DEFAULT_OUT,
    DEFAULT_BLEND,
    clamp01,
    bevel_geo,
    oriented_box,
    hull_geo,
    two_tone,
    build_roof,
)


# =============================================================================
# 共享几何辅助
# =============================================================================
def scene_bbox():
    mn = Vector((1e9, 1e9, 1e9))
    mx = -mn
    bpy.context.view_layer.update()
    for ob in bpy.context.scene.objects:
        if ob.type != 'MESH':
            continue
        for c in ob.bound_box:
            w = ob.matrix_world @ Vector(c)
            mn = Vector(map(min, mn, w))
            mx = Vector(map(max, mx, w))
    return mn, mx


def fluted_column(z0, z1, r_outer, r_inner, flutes=12, cx=0.0, cy=0.0,
                  taper=0.95, nz=4, slant=0.0, slant_ang=0.0, jagged=0.0, seed=1):
    """凹槽石柱 / 玉柱。支持顶部斜断与锯齿断口 (用于神殿断柱)。"""
    seg = flutes * 2
    rnd = random.Random(seed)
    jag_off = [rnd.uniform(-jagged, jagged) for _ in range(seg)] if jagged > 0 else [0.0] * seg
    ca_s, sa_s = math.cos(slant_ang), math.sin(slant_ang)
    g = Geo()
    for j in range(nz + 1):
        t = j / nz
        sc = lerp(1.0, taper, t)
        for i in range(seg):
            a = 2 * math.pi * i / seg
            r = (r_outer if i % 2 == 0 else r_inner) * sc
            x = cx + r * math.cos(a)
            y = cy + r * math.sin(a)
            z = lerp(z0, z1, t)
            if j == nz and (slant != 0.0 or jagged > 0.0):
                proj = math.cos(a) * ca_s + math.sin(a) * sa_s
                z += slant * proj + jag_off[i]
            elif j == nz - 1 and (slant != 0.0 or jagged > 0.0):
                proj = math.cos(a) * ca_s + math.sin(a) * sa_s
                z += slant * proj * 0.35
            g.verts.append(Vector((x, y, z)))
    for j in range(nz):
        for i in range(seg):
            i1 = (i + 1) % seg
            g.faces.append((j * seg + i, j * seg + i1, (j + 1) * seg + i1, (j + 1) * seg + i))
            g.tags.append("side")
    # 底部封口
    ci_b = len(g.verts)
    g.verts.append(Vector((cx, cy, z0)))
    for i in range(seg):
        g.faces.append((ci_b, (i + 1) % seg, i))
        g.tags.append("bottom")
    # 顶部封口
    base = nz * seg
    top_center = sum(g.verts[base:base + seg], Vector()) / seg
    if jagged > 0:
        top_center.z += jagged * 0.25
    ci_t = len(g.verts)
    g.verts.append(top_center)
    for i in range(seg):
        g.faces.append((ci_t, base + i, base + (i + 1) % seg))
        g.tags.append("top")
    return g


def crystal_geo(height, rx, ry=None, seg=6, bot_frac=0.25, top_frac=0.35, flat_bottom=False):
    """棱面晶柱 (双尖或平底尖顶), Z=0 为底端。"""
    ry = rx if ry is None else ry
    if flat_bottom:
        z_mid = height * (1.0 - top_frac)
        return loft([(0.0, rx, ry), (z_mid, rx * 0.85, ry * 0.85)], seg=seg,
                    cap_bottom=True, cap_top=height * top_frac)
    z1 = height * bot_frac
    z2 = height * (1.0 - top_frac)
    return loft([(z1, rx * 0.86, ry * 0.86), (z2, rx, ry)], seg=seg,
                cap_bottom=z1, cap_top=height * top_frac)


def loft_profile_x(stations):
    """沿 +X 轴放样闭合 (y, z) 截面。
    stations: [(x, [(y0, z0), (y1, z1), ...]), ...] (x 升序)。
    截面须按从 (+X 看去逆时针) 顺序排列: 底(-Y->+Y) -> 背(+Z上) -> 顶(+Y->-Y) -> 前(-Z下),
    使所有侧面法线朝外。"""
    n = len(stations)
    m = len(stations[0][1])
    g = Geo()
    for x, prof in stations:
        for y, z in prof:
            g.verts.append(Vector((x, y, z)))
    for j in range(n - 1):
        for k in range(m):
            k1 = (k + 1) % m
            g.faces.append((j * m + k, j * m + k1, (j + 1) * m + k1, (j + 1) * m + k))
            g.tags.append(f"s{k}")
    # -X 端盖
    g.faces.append(tuple(reversed(range(m))))
    g.tags.append("cap_l")
    # +X 端盖
    base = (n - 1) * m
    g.faces.append(tuple(range(base, base + m)))
    g.tags.append("cap_r")
    return g


def loft_profile_y(stations, cap_start=True, cap_end=True):
    """沿 +Y 轴放样闭合 (x, z) 截面。
    stations: [(y, [(x0, z0), ...]), ...] (y 升序)。
    截面顺序从 (+X,+Z) 经底 (-Z) 到 (-X,+Z) 再回内腔, 确保 (b-a) x (+Y) 朝外。"""
    n = len(stations)
    m = len(stations[0][1])
    g = Geo()
    for y, prof in stations:
        for x, z in prof:
            g.verts.append(Vector((x, y, z)))
    for j in range(n - 1):
        for k in range(m):
            k1 = (k + 1) % m
            g.faces.append((j * m + k, j * m + k1, (j + 1) * m + k1, (j + 1) * m + k))
            g.tags.append(f"s{k}")
    if cap_start:
        # -Y 端盖: 截面 (b-a) x (+Y) 朝外 => 截面从 +Y 看为顺时针 => -Y 面按顺时针(即原序)法线朝 -Y?
        # 验证: (1,0,1)->(1,0,0)->(-1,0,0): e1=(0,0,-1), e2=(-2,0,0), e1 x e2 = (0, +2, 0) = +Y!
        # 因此 -Y 端盖需要 reversed, +Y 端盖需要正序!
        g.faces.append(tuple(reversed(range(m))))
        g.tags.append("cap0")
    if cap_end:
        base = (n - 1) * m
        g.faces.append(tuple(range(base, base + m)))
        g.tags.append("cap1")
    return g


# =============================================================================
# 1. 妖界参天古妖神树 (demon_giant_tree) — 13m 高, ~2500-4500 tris
# =============================================================================
def asset_demon_giant_tree():
    mb = MB("demon_giant_tree")
    rnd = random.Random(101)

    # 盘结古木主干 (0 -> 11.2m, 平滑伸入顶冠不留平头断口)
    trunk = [
        (0.0, 0.0, 0.0),
        (0.18, -0.08, 1.6),
        (0.32, 0.14, 3.4),
        (0.05, 0.25, 5.2),
        (-0.28, 0.10, 7.0),
        (-0.18, -0.14, 8.8),
        (0.02, -0.06, 10.4),
        (0.05, -0.02, 11.4),
    ]
    tr_rad = [1.30, 0.96, 0.82, 0.72, 0.60, 0.46, 0.30, 0.14]
    tr_g = sweep(trunk, tr_rad, seg=9, smooth_sub=1, cap0=True)
    tr_g.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
    mb.add(tr_g, "bark_ancient")

    # 粗大板根 (6 条盘错撑根, 向外延展 2.4-3.1m, 底部齐平于 z=0)
    for k in range(6):
        ang = math.radians(k * 60 + rnd.uniform(-12, 12))
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        side = Vector((-d.y, d.x, 0.0))
        reach = rnd.uniform(2.35, 3.05)
        h_start = rnd.uniform(2.1, 2.75)
        twist = rnd.choice((-1, 1)) * rnd.uniform(0.25, 0.45)
        pts = [
            Vector((0.08, 0.0, h_start)) + d * 0.48,
            d * (reach * 0.36) + side * (twist * 0.5) + Vector((0, 0, h_start * 0.55)),
            d * (reach * 0.68) + side * twist + Vector((0, 0, 0.42)),
            d * (reach * 0.92) + side * (twist * 0.75) + Vector((0, 0, 0.12)),
            d * reach + side * (twist * 0.5) + Vector((0, 0, 0.02)),
        ]
        rad = [(0.34, 0.48), (0.28, 0.40), (0.22, 0.26), (0.14, 0.14), (0.06, 0.05)]
        rg = sweep(pts, rad, seg=6, normals=Vector((0, 0, 1)), smooth_sub=1)
        rg.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
        mb.add(rg, "bark_ancient")

    # 缠绕树干的古藤 (2 条翠绿螺旋灵藤)
    for vi in range(2):
        vpts = []
        nsteps = 16
        for s in range(nsteps):
            t = s / (nsteps - 1)
            z = 0.4 + t * 7.2
            a = vi * math.pi + t * 2.4 * math.pi
            cx = 0.20 * math.sin(t * math.pi)
            cy = 0.15 * math.sin(t * math.pi)
            rr = lerp(1.06, 0.64, t)
            vpts.append(Vector((cx + rr * math.cos(a), cy + rr * math.sin(a), z)))
        vrad = [lerp(0.11, 0.05, s / (nsteps - 1)) for s in range(nsteps)]
        mb.add(sweep(vpts, vrad, seg=5, smooth_sub=0), "vine_emerald")

    # 粗壮主枝与次枝 + 层叠繁茂树冠云团布局
    # (trunk_idx, azimuth_deg, reach, rise, crown_r, crown_h)
    branches = [
        (3, -35, 4.0, 1.50, 2.75, 1.15),
        (3, 145, 3.8, 1.65, 2.65, 1.10),
        (4, 48, 3.8, 1.75, 2.65, 1.12),
        (4, 225, 3.6, 1.60, 2.55, 1.08),
        (5, -105, 3.1, 1.75, 2.45, 1.08),
        (5, 95, 3.0, 1.85, 2.40, 1.05),
    ]
    canopy_lobes = [
        # 中上层过渡华盖 (饱满连贯, 消除主干空档)
        (Vector((0.0, 0.0, 10.15)), 3.20, 1.35),
        (Vector((1.65, -0.95, 9.65)), 2.45, 1.05),
        (Vector((-1.55, 1.05, 9.85)), 2.40, 1.05),
        # 顶层主华盖 (达 13.0m)
        (Vector((0.05, -0.05, 11.45)), 3.25, 1.35),
        (Vector((1.15, 0.65, 12.15)), 2.25, 1.05),
        (Vector((-1.05, -0.50, 12.30)), 2.15, 1.00),
        (Vector((0.0, 0.10, 12.75)), 1.65, 0.72),
    ]
    fruit_anchors = []

    for idx, az, reach, rise, cr, ch in branches:
        p0 = Vector(trunk[idx])
        d = Vector((math.cos(math.radians(az)), math.sin(math.radians(az)), 0.0))
        side = Vector((-d.y, d.x, 0.0))
        pts = [
            p0,
            p0 + d * (reach * 0.34) + side * 0.25 + Vector((0, 0, rise * 0.22)),
            p0 + d * (reach * 0.70) - side * 0.15 + Vector((0, 0, rise * 0.68)),
            p0 + d * reach + Vector((0, 0, rise)),
        ]
        mb.add(sweep(pts, [0.36, 0.27, 0.19, 0.11], seg=6, smooth_sub=1), "bark_ancient")
        tip = pts[-1]
        canopy_lobes.append((tip + Vector((0, 0, 0.50)), cr, ch))

        # 树冠下垂琥珀灵果挂点
        fruit_anchors.append(pts[2] + Vector((0, 0, -0.05)))
        fruit_anchors.append(tip + side * 0.75 + Vector((0, 0, -0.05)))

        # 次级分杈
        p_mid = pts[2]
        q_dir = (d * 0.65 + side * 0.76).normalized()
        q_tip = p_mid + q_dir * (reach * 0.48) + Vector((0, 0, 0.85))
        mb.add(sweep([p_mid, (p_mid + q_tip) * 0.5 + Vector((0, 0, 0.12)), q_tip],
                     [0.16, 0.11, 0.06], seg=5), "bark_ancient")
        canopy_lobes.append((q_tip + Vector((0, 0, 0.35)), cr * 0.78, ch * 0.82))

    # 多层次翡翠-琥珀灵冠 (Metaball + Decimate, 风格化厚重云层感)
    balls = []
    for c, r, h in canopy_lobes:
        balls.append((tuple(c), r * 0.70, (1.0, 0.94, h / (r * 0.70))))
        for _ in range(3):
            a = rnd.uniform(0, 2 * math.pi)
            off = Vector((math.cos(a), math.sin(a), 0.0)) * r * rnd.uniform(0.32, 0.56)
            rr = r * rnd.uniform(0.42, 0.54)
            balls.append((tuple(c + off + Vector((0, 0, rnd.uniform(-0.12, 0.22)))),
                          rr, (1.0, 0.96, h * 0.88 / rr)))
    canopy = metaball_geo(balls, resolution=0.45, threshold=0.58)
    # 保证最高点接近 13.0m
    zmax = max(v.z for v in canopy.verts)
    if zmax > 13.15:
        sc_z = (13.05 - 6.0) / (zmax - 6.0)
        canopy.map_verts(lambda v: (v.x, v.y, 6.0 + (v.z - 6.0) * sc_z if v.z > 6.0 else v.z))
    canopy = decimate(canopy, 0.36)

    def canopy_mat(c, n, t):
        # 顶冠及高处向阳面带琥珀金辉，中层明翡翠，背阴底面深翠绿
        if n.z > 0.38:
            if c.z > 10.6 or (c.z > 8.6 and (c.x - c.y) > 1.8):
                return "canopy_amber"
            return "canopy_emerald"
        if n.z > 0.05 and c.z > 11.4:
            return "canopy_amber"
        return "vine_emerald"

    mb.add(canopy, canopy_mat)

    # 垂挂藤蔓与发光琥珀灵果 (glow_amber)
    for k, anc in enumerate(fruit_anchors[:10]):
        drop = rnd.uniform(1.15, 2.05)
        sway = Vector((rnd.uniform(-0.18, 0.18), rnd.uniform(-0.18, 0.18), 0.0))
        v_pts = [
            anc,
            anc + sway * 0.5 + Vector((0, 0, -drop * 0.5)),
            anc + sway + Vector((0, 0, -drop)),
        ]
        mb.add(sweep(v_pts, [0.032, 0.022, 0.016], seg=4, cap0=False, cap1=False), "vine_emerald")
        fpos = v_pts[-1]
        # 果蒂
        mb.add(loft([(fpos.z + 0.08, 0.04, 0.04, fpos.x, fpos.y),
                     (fpos.z - 0.02, 0.12, 0.12, fpos.x, fpos.y)], seg=6), "bark_ancient")
        # 发光琥珀灵果 (泪滴状)
        orb = uvsphere(1.0, 8, 5)
        orb.transform(T(fpos.x, fpos.y, fpos.z - 0.22) @ S(0.20, 0.20, 0.27))
        mb.add(orb, "glow_amber")

    mb.build((0, 0, 0), smooth_angle=50)


# =============================================================================
# 2. 妖界荧光灵菇群 (spirit_mushroom) — 3 株 0.8-2.6m, ~800-1500 tris
# =============================================================================
def _build_one_mushroom(mb, base_pos, height, cap_r, lean_dir, lean_amt, cap_mat, spot_mat, seed):
    rnd = random.Random(seed)
    bx, by = base_pos
    ld = Vector((lean_dir[0], lean_dir[1], 0.0)).normalized()
    # 优雅 S 形弯柄 (底部齐平于 z=0)
    pts = [
        Vector((bx, by, 0.0)),
        Vector((bx, by, height * 0.22)) + ld * (lean_amt * 0.45),
        Vector((bx, by, height * 0.55)) + ld * (lean_amt * 0.95),
        Vector((bx, by, height * 0.84)) + ld * (lean_amt * 0.72),
        Vector((bx, by, height * 0.96)) + ld * (lean_amt * 0.52),
    ]
    r0 = cap_r * 0.24
    rads = [r0 * 1.35, r0 * 0.95, r0 * 0.76, r0 * 0.65, r0 * 0.58]
    stem_g = sweep(pts, rads, seg=7, smooth_sub=1, cap0=True, cap1=True)
    stem_g.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
    mb.add(stem_g, "mushroom_stem")

    # 菌环 (柄上部小领圈)
    ring_p = pts[3]
    mb.add(loft([
        (ring_p.z - 0.06 * height, r0 * 0.70, r0 * 0.70, ring_p.x, ring_p.y),
        (ring_p.z - 0.02 * height, r0 * 1.10, r0 * 1.10, ring_p.x, ring_p.y),
        (ring_p.z + 0.02 * height, r0 * 0.68, r0 * 0.68, ring_p.x, ring_p.y),
    ], seg=7), "mushroom_gill")

    # 菌盖局部坐标系 (沿柄顶微倾)
    cap_center = pts[-1]
    tilt_axis = Vector((0, 0, 1)).cross(ld)
    if tilt_axis.length < 1e-6:
        tilt_axis = Vector((1, 0, 0))
    tilt_m = T(cap_center) @ Matrix.Rotation(math.radians(rnd.uniform(8, 16)), 4, tilt_axis)

    # 伞形波浪菌盖 (外壁 + 发光菌褶底面)
    seg = 12
    cap_h = cap_r * 0.58
    prof_outer = [
        (0.0, 1.00),
        (0.22, 0.95),
        (0.55, 0.74),
        (0.85, 0.38),
    ]
    g_cap = Geo()
    for j, (zh, rf) in enumerate(prof_outer):
        for i in range(seg):
            a = 2 * math.pi * i / seg
            wave = 1.0 + (0.07 * math.sin(a * 5 + seed) if j <= 1 else 0.02 * math.sin(a * 5 + seed))
            dz = 0.045 * cap_r * math.cos(a * 5 + seed) * (1.0 - zh)
            rr = cap_r * rf * wave
            g_cap.verts.append(Vector((rr * math.cos(a), rr * math.sin(a), zh * cap_h + dz)))
    n_out = len(prof_outer)
    for j in range(n_out - 1):
        for i in range(seg):
            i1 = (i + 1) % seg
            g_cap.faces.append((j * seg + i, j * seg + i1, (j + 1) * seg + i1, (j + 1) * seg + i))
            g_cap.tags.append("outer")
    # 伞顶封盖
    ci_top = len(g_cap.verts)
    g_cap.verts.append(Vector((0, 0, cap_h * 1.04)))
    top_b = (n_out - 1) * seg
    for i in range(seg):
        g_cap.faces.append((ci_top, top_b + i, top_b + (i + 1) % seg))
        g_cap.tags.append("outer")

    # 内菌褶锥面 (从边缘向内上收至菌柄处, 朝下发光)
    inner_ring = len(g_cap.verts)
    for i in range(seg):
        a = 2 * math.pi * i / seg
        rr = cap_r * 0.52
        g_cap.verts.append(Vector((rr * math.cos(a), rr * math.sin(a), cap_h * 0.14)))
    ci_bot = len(g_cap.verts)
    g_cap.verts.append(Vector((0, 0, cap_h * 0.04)))
    for i in range(seg):
        i1 = (i + 1) % seg
        g_cap.faces.append((i1, inner_ring + i1, inner_ring + i, i))
        g_cap.tags.append("gill_outer")
        g_cap.faces.append((ci_bot, inner_ring + i1, inner_ring + i))
        g_cap.tags.append("gill_inner")

    g_cap.transform(tilt_m)
    mb.add(g_cap, {"outer": cap_mat, "gill_outer": "mushroom_gill", "gill_inner": "glow_soul"})

    # 伞面荧光斑点 (Surface 精准贴附, 零悬浮零穿模)
    surf = Surface(g_cap)
    n_spots = 7 if cap_r > 0.8 else (5 if cap_r > 0.55 else 4)
    for k in range(n_spots):
        a = 2 * math.pi * k / n_spots + rnd.uniform(-0.25, 0.25)
        rr = cap_r * rnd.uniform(0.28, 0.72)
        local_p = Vector((rr * math.cos(a), rr * math.sin(a), cap_h + 0.5))
        world_o = tilt_m @ local_p
        world_d = (tilt_m.to_3x3() @ Vector((0, 0, -1))).normalized()
        loc, nrm = surf.hit(world_o, world_d)
        if loc is not None and nrm.z > 0.15:
            sr = cap_r * rnd.uniform(0.085, 0.155)
            spot = disc_shape(sr, sr * rnd.uniform(0.85, 1.15), seg=6, thick=sr * 0.28)
            mb.add(spot, spot_mat if k % 3 != 0 else "glow_soul",
                   xf=frame_matrix(loc - nrm * 0.008, nrm))
    surf.free()


def asset_spirit_mushroom():
    mb = MB("spirit_mushroom")
    # 苔藓土丘底座 (底部齐平 z=0)
    mound = loft([(0.0, 1.14, 0.98), (0.09, 1.06, 0.90), (0.18, 0.65, 0.55)], seg=12, cap_top=0.04)
    mb.add(mound, two_tone("bark_moss", "bark_ancient", 0.35))

    # 3 株不同高矮姿态的巨型荧光灵菇 (0.85m ~ 2.60m)
    _build_one_mushroom(mb, (-0.18, 0.08), 2.25, 0.98, (-0.4, -0.9), 0.38,
                        "mushroom_cap", "glow_amber", seed=201)
    _build_one_mushroom(mb, (0.58, -0.10), 1.50, 0.68, (0.9, -0.35), 0.30,
                        "mushroom_cap_alt", "glow_soul", seed=202)
    _build_one_mushroom(mb, (-0.52, -0.42), 0.82, 0.42, (-0.8, -0.6), 0.18,
                        "mushroom_cap", "glow_amber", seed=203)

    mb.build((0, 0, 0), smooth_angle=45)


# =============================================================================
# 3. 妖界万妖图腾石柱 (beast_totem) — 5.5m 高, ~1000-2000 tris
# =============================================================================
def asset_beast_totem():
    mb = MB("beast_totem")
    stone_moss = two_tone("bark_moss", "totem_stone", 0.62)

    # 阶梯石座 (0 -> 0.95m)
    mb.add(loft([(0.0, 1.05, 1.05), (0.38, 1.02, 1.02), (0.46, 0.92, 0.92)],
                seg=8, phase=math.pi / 8), stone_moss, smooth=False)
    mb.add(loft([(0.46, 0.80, 0.80), (0.86, 0.76, 0.76), (0.95, 0.66, 0.66)],
                seg=8, phase=math.pi / 8), stone_moss, smooth=False)
    # 底座四角粗砺苔石
    for sx, sy, s, sd in ((0.85, -0.70, 0.38, 1), (-0.88, -0.62, 0.34, 2), (0.78, 0.75, 0.32, 3)):
        rk = hull_geo(300 + sd, (s, s * 0.85, s * 0.7), 12)
        rk.transform(T(sx, sy, 0.0))
        mb.add(rk, stone_moss, smooth=False)

    # 雕刻八角图腾石柱身 (0.95 -> 4.95m, 逐段阶梯收束)
    shaft = [
        (0.95, 0.56, 0.52),
        (1.28, 0.52, 0.48),
        (1.36, 0.58, 0.54),  # 下环凸缘
        (1.52, 0.58, 0.54),
        (1.60, 0.50, 0.46),
        (2.40, 0.48, 0.44),
        (2.50, 0.56, 0.52),  # 兽面段托台
        (2.65, 0.56, 0.52),
        (3.85, 0.54, 0.50),  # 兽面主体
        (4.02, 0.60, 0.55),  # 上额冠凸缘
        (4.22, 0.58, 0.52),
        (4.35, 0.44, 0.40),
        (4.92, 0.34, 0.30),
    ]
    mb.add(loft(shaft, seg=8, phase=math.pi / 8), stone_moss, smooth=False)

    # 顶端羽冠石尖 (达 5.55m)
    mb.add(loft([(4.92, 0.38, 0.24), (5.20, 0.26, 0.16), (5.55, 0.04, 0.04)],
                seg=4, phase=math.pi / 4, cap_top=0.04), "totem_stone", smooth=False)
    # 顶冠发光琥珀图腾晶核
    gem = crystal_geo(0.50, 0.14, 0.10, seg=6)
    gem.transform(T(0.0, -0.22, 4.96))
    mb.add(gem, "glow_amber", smooth=False)

    # 发光琥珀符文环带 (3 道绕柱发光带)
    for rz, rr in ((1.44, 0.595), (2.57, 0.575), (4.12, 0.615)):
        mb.add(loft([(rz - 0.055, rr, rr * 0.93), (rz + 0.055, rr, rr * 0.93)],
                    seg=8, phase=math.pi / 8, cap_bottom=False, cap_top=False), "glow_amber", smooth=False)
    # 柱身正反面竖向发光图腾符纹
    for sy in (-1, 1):
        for kz, kw in ((1.82, 0.26), (2.06, 0.18), (2.28, 0.24), (4.55, 0.22)):
            mb.add(box((kw, 0.05, 0.08), (0.0, sy * 0.47, kz)), "glow_amber", smooth=False)

    # 正面 (-Y) 雕刻妖兽面具浮雕 (z = 2.8 .. 3.9m)
    # 浓眉棱骨
    for sx in (-1, 1):
        brow = box((0.30, 0.16, 0.13), (sx * 0.20, -0.52, 3.68), bevel=0.02)
        brow.transform(T(sx * 0.20, -0.52, 3.68) @ R('Y', -sx * 16) @ T(-sx * 0.20, 0.52, -3.68))
        mb.add(brow, "totem_stone", smooth=False)
        # 炽热琥珀兽眼
        eye = disc_shape(0.11, 0.055, seg=6, thick=0.05, tilt=-sx * 18)
        mb.add(eye, "glow_amber", smooth=False, xf=frame_matrix((sx * 0.19, -0.51, 3.50), (0, -1, 0)))
        # 獠牙
        fang = sweep([
            (sx * 0.18, -0.54, 3.05),
            (sx * 0.22, -0.64, 2.86),
            (sx * 0.19, -0.60, 2.70),
        ], [0.055, 0.036, 0.0], seg=5)
        mb.add(fang, "totem_horn")
    # 兽鼻与血盆口颚框
    mb.add(box((0.18, 0.18, 0.30), (0.0, -0.54, 3.34), bevel=0.02), "totem_stone", smooth=False)
    mb.add(box((0.52, 0.14, 0.12), (0.0, -0.53, 3.04), bevel=0.02), "totem_stone", smooth=False)
    mb.add(box((0.36, 0.06, 0.14), (0.0, -0.50, 2.90)), "glow_amber", smooth=False)

    # 巨型弯曲妖兽双角 (主巨角 + 下方短弯角)
    for sx in (-1, 1):
        # 主角: 从 z=3.75 两侧展开至 x=±1.32, 弧形上翘至 z=5.30
        h_pts = [
            (sx * 0.44, -0.02, 3.68),
            (sx * 0.88, -0.10, 3.78),
            (sx * 1.24, -0.18, 4.18),
            (sx * 1.32, -0.14, 4.72),
            (sx * 1.12, -0.04, 5.26),
        ]
        h_rad = [0.20, 0.16, 0.125, 0.075, 0.0]
        mb.add(sweep(h_pts, h_rad, seg=8, smooth_sub=1), "totem_horn")
        # 角根石环
        collar = torus(0.22, 0.055, seg=10, rseg=5)
        collar.transform(T(sx * 0.54, -0.04, 3.70) @ R('Y', 90))
        mb.add(collar, "totem_stone", smooth=False)

        # 次角: 从 z=2.15 向斜前外挑出
        lh_pts = [
            (sx * 0.42, -0.12, 2.18),
            (sx * 0.72, -0.32, 2.26),
            (sx * 0.86, -0.45, 2.58),
        ]
        mb.add(sweep(lh_pts, [0.11, 0.07, 0.0], seg=6, smooth_sub=1), "totem_horn")

    mb.build((0, 0, 0), smooth_angle=38)


# =============================================================================
# 4. 冥界鬼门关石坊 (underworld_torii) — 8.5m 宽 x 7.5m 高, ~3000-5000 tris
# =============================================================================
def _build_ghost_lantern(mb, anchor_pos, drop=0.45):
    """悬挂式冥界六角幽冥灯笼 (glow_ghost 芯)。"""
    ax, ay, az = anchor_pos
    # 铁链 (3 个竖环)
    for k in range(3):
        lk = torus(0.055, 0.015, seg=8, rseg=4)
        lk.transform(T(ax, ay, az - 0.08 - k * 0.11) @ R('Z', 90 * (k % 2)) @ R('X', 90))
        mb.add(lk, "iron_dark", smooth=False)
    zt = az - drop
    # 尖角黑石灯盖
    mb.add(loft([
        (zt + 0.14, 0.05, 0.05, ax, ay),
        (zt + 0.02, 0.24, 0.24, ax, ay),
        (zt - 0.08, 0.36, 0.36, ax, ay),
        (zt - 0.12, 0.34, 0.34, ax, ay),
    ], seg=6), "underworld_stone_dark", smooth=False)
    # 灯盖六角上翘小鬼角
    for k in range(6):
        a = 2 * math.pi * k / 6
        d = Vector((math.cos(a), math.sin(a), 0))
        p0 = Vector((ax, ay, zt - 0.08)) + d * 0.30
        mb.add(sweep([p0, p0 + d * 0.12 + Vector((0, 0, 0.09))], [0.032, 0.0], seg=4),
               "underworld_stone_dark", smooth=False)
    # 幽青鬼火灯芯 (glow_ghost)
    mb.add(loft([
        (zt - 0.64, 0.16, 0.16, ax, ay),
        (zt - 0.38, 0.20, 0.20, ax, ay),
        (zt - 0.12, 0.16, 0.16, ax, ay),
    ], seg=6), "glow_ghost", smooth=False)
    # 六角铁笼边框
    for k in range(6):
        a = 2 * math.pi * k / 6
        mb.add(box((0.042, 0.042, 0.56), (ax + 0.23 * math.cos(a), ay + 0.23 * math.sin(a), zt - 0.39)),
               "underworld_stone_dark", smooth=False)
    # 底部尖锥收尾
    mb.add(loft([
        (zt - 0.92, 0.02, 0.02, ax, ay),
        (zt - 0.72, 0.18, 0.18, ax, ay),
        (zt - 0.64, 0.27, 0.27, ax, ay),
    ], seg=6, cap_bottom=0.04), "underworld_stone_dark", smooth=False)


def asset_underworld_torii():
    mb = MB("underworld_torii")

    # 1. 双侧巨石鬼门基座 + 外张锯齿石墩 (与四柱红漆牌坊完全不同!)
    for sx in (-1, 1):
        px = sx * 2.55
        # 厚重八角阶梯基座
        mb.add(loft([
            (0.0, 1.02, 1.08, px, 0.0),
            (0.45, 0.96, 1.00, px, 0.0),
            (0.55, 0.84, 0.88, px, 0.0),
            (1.10, 0.72, 0.76, px, 0.0),
        ], seg=8, phase=math.pi / 8), "underworld_stone_dark", smooth=False)
        # 前后尖锐石兽护垛
        for sy in (-1, 1):
            butt = loft([
                (0.0, 0.32, 0.42, px, sy * 0.92),
                (0.75, 0.28, 0.34, px, sy * 0.86),
                (1.55, 0.16, 0.18, px, sy * 0.68),
            ], seg=4, phase=math.pi / 4, cap_top=0.18)
            mb.add(butt, "underworld_stone", smooth=False)
            # 外侧尖牙石翼
        wing = loft([
            (0.0, 0.35, 0.42, px + sx * 0.92, 0.0),
            (0.95, 0.26, 0.32, px + sx * 0.82, 0.0),
            (1.85, 0.12, 0.16, px + sx * 0.60, 0.0),
        ], seg=4, phase=math.pi / 4, cap_top=0.22)
        mb.add(wing, "underworld_stone", smooth=False)

        # 2. 略微内倾的巨型暗蓝灰八角石柱 (z = 1.0 .. 6.26m, 顶部牢牢嵌入弧形鬼角大梁)
        p_rings = [
            (1.00, 0.56, 0.58, px, 0.0),
            (2.20, 0.52, 0.54, sx * 2.48, 0.0),
            (3.60, 0.48, 0.50, sx * 2.42, 0.0),
            (5.10, 0.45, 0.47, sx * 2.36, 0.0),
            (6.26, 0.52, 0.54, sx * 2.32, 0.0),
        ]
        mb.add(loft(p_rings, seg=8, phase=math.pi / 8), "underworld_stone", smooth=False)
        # 石柱铁箍与暗石环
        for cz, cr in ((1.65, 0.60), (3.45, 0.55), (5.30, 0.54)):
            cx_c = lerp(px, sx * 2.32, (cz - 1.0) / 5.26)
            mb.add(loft([(cz - 0.12, cr, cr, cx_c, 0.0), (cz + 0.12, cr, cr, cx_c, 0.0)],
                        seg=8, phase=math.pi / 8), "underworld_stone_dark", smooth=False)
        # 柱身正反面幽冥发光符文条 (glow_ghost)
        for sy in (-1, 1):
            for gz in (2.10, 2.55, 3.00, 3.95, 4.35):
                cx_g = lerp(px, sx * 2.32, (gz - 1.0) / 5.26)
                mb.add(box((0.12, 0.05, 0.28), (cx_g, sy * 0.49, gz)), "glow_ghost", smooth=False)

    # 3. 下层贯梁 (nuki, 跨度 7.5m, 两端尖锐鬼刺出挑)
    nuki_st = []
    nuki_xs = [-3.80, -3.40, -2.38, 0.0, 2.38, 3.40, 3.80]
    for x in nuki_xs:
        ax = abs(x)
        t_end = clamp01((ax - 3.30) / 0.50)
        hy = lerp(0.32, 0.08, t_end)
        zb = 4.35 + 0.20 * t_end
        zt = 4.82 + 0.28 * t_end
        nuki_st.append((x, [(-hy, zb), (hy, zb), (hy * 0.9, zt), (-hy * 0.9, zt)]))
    mb.add(loft_profile_x(nuki_st), "underworld_stone", smooth=False)
    # 下梁幽青符文细线
    for sy in (-1, 1):
        mb.add(box((4.1, 0.04, 0.09), (0.0, sy * 0.32, 4.58)), "glow_ghost", smooth=False)

    # 4. 上层锯齿反翘鬼角石顶梁 (kasagi, 总宽 8.5m, 两端如巨角利刃猛然上翘!)
    # 沿 X 轴 17 截面平滑弯曲放样
    top_st = []
    n_x = 17
    for i in range(n_x):
        u = -1.0 + 2.0 * i / (n_x - 1)  # -1 .. 1
        x = u * 4.25
        au = abs(u)
        # 中心略凹、两侧至端头剧烈上扬起翘 (+1.45m)
        curve_z = 5.75 + 1.48 * (au ** 2.6)
        thick_b = lerp(0.55, 0.16, au ** 1.8)
        w_bot = lerp(0.70, 0.22, au ** 1.7)
        w_top = lerp(0.96, 0.30, au ** 1.5)
        w_ridge = lerp(0.28, 0.06, au ** 1.4)
        ridge_h = lerp(0.38, 0.18, au ** 1.4)
        # 6 点闭合截面: 下底 -> 右檐 -> 顶脊 -> 左檐 (从 +X 看逆时针)
        prof = [
            (-w_bot, curve_z),
            (w_bot, curve_z),
            (w_top, curve_z + thick_b),
            (w_ridge, curve_z + thick_b + ridge_h),
            (-w_ridge, curve_z + thick_b + ridge_h),
            (-w_top, curve_z + thick_b),
        ]
        top_st.append((x, prof))
    mb.add(loft_profile_x(top_st), {
        "s0": "underworld_stone",
        "s1": "underworld_stone_dark",
        "s2": "underworld_stone_dark",
        "s3": "underworld_trim",
        "s4": "underworld_stone_dark",
        "s5": "underworld_stone_dark",
        "cap_l": "underworld_stone_dark",
        "cap_r": "underworld_stone_dark",
    }, smooth=False)

    # 檐下锯齿尖刺与双端反翘鬼角刃 (让轮廓尖锐邪异，彻底区别于圆润屋檐)
    for sx in (-1, 1):
        # 主反翘尖角 (从 x=±3.55 猛然挑向 x=±4.26, z=7.52)
        for sy in (-1, 1):
            horn = sweep([
                (sx * 3.55, sy * 0.38, 6.62),
                (sx * 4.08, sy * 0.46, 7.05),
                (sx * 4.26, sy * 0.42, 7.52),
            ], [0.16, 0.11, 0.0], seg=4, smooth_sub=1)
            mb.add(horn, "underworld_stone_dark", smooth=False)
        # 柱顶外挑斜撑石翼 (根部牢牢锚固在柱顶 x=±2.34, z=5.65, 无悬浮)
        claw = sweep([
            (sx * 2.34, 0.0, 5.55),
            (sx * 3.25, 0.0, 6.08),
            (sx * 4.08, 0.0, 6.82),
        ], [0.22, 0.15, 0.0], seg=4)
        mb.add(claw, "underworld_trim", smooth=False)
        # 顶脊锯齿棘刺 (每侧 4 枚)
        for k in range(4):
            kx = sx * (1.25 + k * 0.68)
            u = abs(kx) / 4.25
            kz = 5.75 + 1.48 * (u ** 2.6) + lerp(0.90, 0.45, u)
            sp = sweep([
                (kx, 0.0, kz - 0.10),
                (kx + sx * 0.14, 0.0, kz + 0.38),
            ], [0.11, 0.0], seg=4)
            mb.add(sp, "underworld_trim", smooth=False)

    # 中央高耸鬼冠角脊 + 幽冥魂珠 (z = 6.5 .. 7.55m)
    mb.add(box((1.35, 0.52, 0.48), (0.0, 0.0, 6.72), bevel=0.04), "underworld_stone_dark", smooth=False)
    for sx in (-1, 1):
        crest_h = sweep([
            (sx * 0.48, 0.0, 6.82),
            (sx * 0.82, 0.0, 7.22),
            (sx * 0.56, 0.0, 7.55),
        ], [0.15, 0.10, 0.0], seg=5, smooth_sub=1)
        mb.add(crest_h, "underworld_stone_dark", smooth=False)
    orb = uvsphere(0.24, 10, 6)
    orb.transform(T(0.0, 0.0, 7.22))
    mb.add(orb, "glow_ghost")

    # 5. 中央「鬼门关」骷髅符箓牌匾 (悬于两梁之间 z = 4.65 .. 5.80m)
    mb.add(box((1.88, 0.38, 1.12), (0.0, 0.0, 5.26), bevel=0.04), "underworld_stone_dark", smooth=False)
    for sy in (-1, 1):
        # 外石框 + 符箓幽光底板
        mb.add(box((1.62, 0.08, 0.88), (0.0, sy * 0.20, 5.26), bevel=0.02), "underworld_trim", smooth=False)
        mb.add(box((1.36, 0.06, 0.68), (0.0, sy * 0.24, 5.26)), "underworld_stone_dark", smooth=False)
        # 两侧发光符箓条
        for sx in (-1, 1):
            mb.add(box((0.16, 0.04, 0.54), (sx * 0.50, sy * 0.28, 5.26)), "glow_ghost", smooth=False)
        # 风格化骨白骷髅徽记 (颅骨 + 颧骨 + 下颌 + 幽火双目)
        cranium = uvsphere(1.0, 10, 6)
        cranium.transform(T(0.0, sy * 0.29, 5.36) @ S(0.24, 0.10, 0.22))
        mb.add(cranium, "bone_pale")
        mb.add(box((0.26, 0.14, 0.16), (0.0, sy * 0.29, 5.14), bevel=0.02), "bone_pale", smooth=False)
        for sx in (-1, 1):
            e_dot = disc_shape(0.055, 0.045, seg=6, thick=0.04)
            mb.add(e_dot, "glow_ghost", smooth=False,
                   xf=frame_matrix((sx * 0.095, sy * 0.36, 5.33), (0, sy, 0)))

    # 6. 两侧下垂幽冥鬼灯 (glow_ghost)
    for sx in (-1, 1):
        _build_ghost_lantern(mb, (sx * 3.30, 0.0, 4.40), drop=0.42)

    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 5. 冥界彼岸花丛 (spider_lily) — 6 支纤茎反卷血瓣 + 发光花蕊, ~500-1000 tris
# =============================================================================
def _build_one_spider_lily(mb, base_xy, height, lean_dir, lean_amt, seed):
    rnd = random.Random(seed)
    bx, by = base_xy
    ld = Vector((lean_dir[0], lean_dir[1], 0.0)).normalized()
    pts = [
        Vector((bx, by, 0.0)),
        Vector((bx, by, height * 0.55)) + ld * (lean_amt * 0.45),
        Vector((bx, by, height)) + ld * lean_amt,
    ]
    mb.add(sweep(pts, [0.015, 0.011, 0.008], seg=3, cap0=False, cap1=False), "stalk_dark")
    top = pts[-1]
    # 5 瓣饱满反卷猩红花瓣 (典型彼岸花放射状向后弯卷)
    n_petals = 5
    base_ang = rnd.uniform(0, 2 * math.pi)
    for k in range(n_petals):
        a = base_ang + 2 * math.pi * k / n_petals
        d = Vector((math.cos(a), math.sin(a), 0.0))
        p_pts = [
            top + Vector((0, 0, -0.005)),
            top + d * 0.068 + Vector((0, 0, 0.038)),
            top + d * 0.140 + Vector((0, 0, 0.006)),
            top + d * 0.128 + Vector((0, 0, -0.070)),
        ]
        g = sweep(p_pts, [(0.013, 0.005), (0.028, 0.006), (0.020, 0.004), (0.0, 0.0)],
                  seg=3, normals=Vector((0, 0, 1)), cap0=False)
        mb.add(g, "spider_lily_red" if k % 2 == 0 else "spider_lily_dark")

    # 4 根细长拱起花丝 + 发光红金花药尖 (glow_crimson)
    n_stamen = 4
    for k in range(n_stamen):
        a = base_ang + math.pi / n_petals + 2 * math.pi * k / n_stamen
        d = Vector((math.cos(a), math.sin(a), 0.0))
        s_pts = [
            top,
            top + d * 0.11 + Vector((0, 0, 0.088)),
            top + d * 0.21 + Vector((0, 0, 0.128)),
        ]
        mb.add(sweep(s_pts, [0.0045, 0.003, 0.0015], seg=3, cap0=False, cap1=False), "spider_lily_red")
        tip = s_pts[-1]
        anther = loft([(tip.z, 0.012, 0.012, tip.x, tip.y)], seg=3, cap_bottom=0.015, cap_top=0.015)
        mb.add(anther, "glow_crimson", smooth=False)


def asset_spider_lily():
    mb = MB("spider_lily")
    # 6 株高低错落的彼岸花
    specs = [
        ((0.0, 0.0), 0.92, (0.3, -0.9), 0.09, 501),
        ((-0.14, 0.07), 0.80, (-0.85, 0.4), 0.13, 502),
        ((0.15, 0.06), 0.76, (0.9, 0.25), 0.12, 503),
        ((-0.07, -0.14), 0.68, (-0.4, -0.9), 0.14, 504),
        ((0.12, -0.13), 0.62, (0.7, -0.7), 0.13, 505),
        ((0.02, 0.16), 0.56, (0.1, 1.0), 0.12, 506),
    ]
    for xy, h, ld, la, sd in specs:
        _build_one_spider_lily(mb, xy, h, ld, la, sd)

    # 基部细长暗绿剑叶 (5 片)
    for k in range(5):
        a = k * 2 * math.pi / 5 + 0.35
        d = Vector((math.cos(a), math.sin(a), 0.0))
        l_pts = [
            d * 0.03,
            d * 0.16 + Vector((0, 0, 0.16)),
            d * 0.34 + Vector((0, 0, 0.08)),
        ]
        mb.add(sweep(l_pts, [(0.022, 0.005), (0.015, 0.004), (0.0, 0.0)],
                     seg=3, normals=Vector((0, 0, 1)), cap0=False), "stalk_dark")

    mb.build((0, 0, 0), smooth_angle=65)


# =============================================================================
# 6. 冥界忘川渡魂舟 (ghost_boat) — 5.5m 长, ~1200-2200 tris
# =============================================================================
def asset_ghost_boat():
    mb = MB("ghost_boat")

    # 1. 传统翘首乌篷渡船船体 (沿 Y 轴, 船头指向 -Y, 总长 5.5m: y = -2.75 .. +2.75)
    hull_specs = [
        (-2.72, 0.07, 0.04, 0.72, 0.94),
        (-2.35, 0.28, 0.16, 0.34, 0.74),
        (-1.85, 0.54, 0.36, 0.10, 0.60),
        (-1.20, 0.74, 0.54, 0.01, 0.52),
        (-0.50, 0.82, 0.62, 0.00, 0.48),
        (0.25, 0.84, 0.64, 0.00, 0.48),
        (1.00, 0.80, 0.60, 0.02, 0.50),
        (1.75, 0.66, 0.48, 0.12, 0.58),
        (2.35, 0.46, 0.32, 0.32, 0.70),
        (2.72, 0.32, 0.22, 0.50, 0.80),
    ]
    thick = 0.075
    t_bot = 0.08
    stations = []
    for y, wt, wb, zb, zg in hull_specs:
        wt_i = max(wt - thick, 0.015)
        wb_i = max(wb - thick, 0.010)
        zb_i = min(zb + t_bot, zg - 0.04)
        prof = [
            (wt, zg),
            (wb, zb),
            (-wb, zb),
            (-wt, zg),
            (-wt_i, zg),
            (-wb_i, zb_i),
            (wb_i, zb_i),
            (wt_i, zg),
        ]
        stations.append((y, prof))

    hull = loft_profile_y(stations, cap_start=True, cap_end=True)
    mb.add(hull, {
        "s0": "wood_ghost",
        "s1": "wood_ghost",
        "s2": "wood_ghost",
        "s3": "wood_ghost_trim",
        "s4": "wood_ghost_trim",
        "s5": "wood_ghost",
        "s6": "wood_ghost_trim",
        "s7": "wood_ghost_trim",
        "cap0": "wood_ghost_trim",
        "cap1": "wood_ghost_trim",
    }, smooth=False)

    # 船首翘尖装饰龙头柱与船尾封板
    mb.add(loft([
        (0.70, 0.06, 0.09, 0.0, -2.72),
        (1.06, 0.05, 0.07, 0.0, -2.80),
    ], seg=6), "wood_ghost_trim", smooth=False)
    mb.add(box((0.52, 0.08, 0.32), (0.0, 2.68, 0.65)), "wood_ghost_trim", smooth=False)

    # 船舷外侧护木条 (每侧一条沿船身弯曲)
    for sx in (-1, 1):
        rail_pts = [(sx * (wt + 0.025), y, zg - 0.06) for y, wt, _, _, zg in hull_specs]
        mb.add(sweep(rail_pts, [(0.032, 0.038)] * len(rail_pts), seg=4,
                     normals=Vector((sx, 0, 0))), "wood_ghost_trim", smooth=False)

    # 船舱横座木板
    for by, bw, bz in ((-1.55, 1.12, 0.42), (-0.65, 1.48, 0.36), (1.70, 1.18, 0.44)):
        mb.add(box((bw, 0.26, 0.06), (0.0, by, bz), bevel=0.01), "wood_ghost_trim", smooth=False)

    # 2. 乌篷竹帘拱棚 (y = -0.35 .. +1.55m, 有厚度无背面剔除瑕疵)
    y_a0, y_a1 = -0.35, 1.55
    awn_st = []
    n_arc = 11
    for j in range(5):
        y = lerp(y_a0, y_a1, j / 4)
        outer_arc = []
        inner_arc = []
        for k in range(n_arc):
            ang = math.pi * k / (n_arc - 1)
            ca, sa = math.cos(ang), math.sin(ang)
            outer_arc.append((0.78 * ca, 0.47 + 1.02 * sa))
            inner_arc.append((0.72 * ca, 0.47 + 0.96 * sa))
        prof = list(reversed(outer_arc)) + inner_arc
        awn_st.append((y, prof))
    mb.add(loft_profile_y(awn_st, cap_start=True, cap_end=True), "awning_dark", smooth=False)

    # 5 道外露竹弓棚骨 (bamboo awning ribs)
    for k in range(5):
        ry = lerp(y_a0 + 0.04, y_a1 - 0.04, k / 4)
        r_pts = []
        for s in range(11):
            ang = math.pi * s / 10
            r_pts.append(Vector((0.805 * math.cos(ang), ry, 0.47 + 1.045 * math.sin(ang))))
        mb.add(sweep(r_pts, [0.028] * len(r_pts), seg=5), "wood_ghost_trim")

    # 3. 船尾收拢斜倚长木桨 (不越界, 总长贴近 5.7m)
    oar_pts = [Vector((0.36, 0.40, 0.56)), Vector((0.52, 1.55, 0.64)), Vector((0.58, 2.38, 0.72))]
    mb.add(sweep(oar_pts, [0.030, 0.030, 0.024], seg=6), "wood_ghost_trim")
    blade = box((0.03, 0.62, 0.16), (0.60, 2.48, 0.72), bevel=0.008)
    blade.transform(T(0.60, 2.48, 0.72) @ R('Z', -4) @ R('X', 5) @ T(-0.60, -2.48, -0.72))
    mb.add(blade, "wood_ghost", smooth=False)

    # 4. 船首弯挑灯竿 + 幽青鬼火灯笼 (glow_ghost)
    post_pts = [
        (0.0, -2.20, 0.42),
        (0.0, -2.38, 1.35),
        (0.0, -2.54, 1.98),
        (0.0, -2.84, 2.12),
    ]
    mb.add(sweep(post_pts, [0.055, 0.044, 0.035, 0.025], seg=6, smooth_sub=1), "wood_ghost_trim")
    # 挂绳与船首灯笼
    lx, ly, lz = 0.0, -2.84, 2.12
    mb.add(cylinder(0.012, lz - 0.28, lz, seg=5, cx=lx, cy=ly), "iron_dark")
    # 灯盖
    mb.add(loft([(lz - 0.26, 0.04, 0.04, lx, ly), (lz - 0.34, 0.21, 0.21, lx, ly),
                 (lz - 0.39, 0.21, 0.21, lx, ly)], seg=6), "wood_ghost", smooth=False)
    # 发光灯笼芯 (glow_ghost, 严格位于灯盖与底座之间避免穿顶)
    mb.add(loft([(lz - 0.73, 0.125, 0.125, lx, ly), (lz - 0.56, 0.165, 0.165, lx, ly),
                 (lz - 0.40, 0.125, 0.125, lx, ly)], seg=6), "glow_ghost")
    # 4 根暗木灯骨 + 底座
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        mb.add(box((0.025, 0.025, 0.37), (lx + 0.17 * math.cos(a), ly + 0.17 * math.sin(a), lz - 0.565)),
               "wood_ghost", smooth=False)
    mb.add(loft([(lz - 0.86, 0.02, 0.02, lx, ly), (lz - 0.73, 0.16, 0.16, lx, ly)], seg=6),
           "wood_ghost", smooth=False)

    mb.build((0, 0, 0), smooth_angle=40)


# =============================================================================
# 7. 魔界九幽黑曜魔门 (demon_citadel_gate) — 10m 宽 x 9m 高, ~2500-4500 tris
# =============================================================================
def asset_demon_citadel_gate():
    mb = MB("demon_citadel_gate")

    # 1. 双侧狰狞黑曜石巨塔 (x = ±3.35m, 高 9.0m, 外扩利刺达 ±5.0m)
    for sx in (-1, 1):
        tx = sx * 3.35
        # 阶梯血石要塞基台 (z = 0 .. 1.35m)
        mb.add(loft([
            (0.0, 1.58, 1.48, tx, 0.0),
            (0.55, 1.48, 1.38, tx, 0.0),
            (0.75, 1.32, 1.24, tx, 0.0),
            (1.30, 1.18, 1.12, tx, 0.0),
        ], seg=6), "bloodstone", smooth=False)

        # 要塞棱角扶壁护垛 (前后及外侧强壮斜撑)
        for sy in (-1, 1):
            butt = loft([
                (0.0, 0.42, 0.44, tx, sy * 1.18),
                (1.10, 0.36, 0.36, tx, sy * 1.10),
                (2.35, 0.22, 0.20, tx, sy * 0.94),
            ], seg=4, phase=math.pi / 4, cap_top=0.32)
            mb.add(butt, "obsidian_edge", smooth=False)
            # 基座发光熔岩缝
            mb.add(box((0.52, 0.06, 0.14), (tx, sy * 1.36, 0.64)), "glow_lava", smooth=False)
        out_butt = loft([
            (0.0, 0.48, 0.50, tx + sx * 1.28, 0.0),
            (1.25, 0.38, 0.40, tx + sx * 1.18, 0.0),
            (2.55, 0.18, 0.22, tx + sx * 0.98, 0.0),
        ], seg=4, phase=math.pi / 4, cap_top=0.35)
        mb.add(out_butt, "obsidian_dark", smooth=False)

        # 主体黑曜石棱塔 (z = 1.25 .. 7.85m, 粗犷内收多面体)
        tower_r = [
            (1.25, 1.12, 1.04, tx, 0.0),
            (3.20, 1.00, 0.94, tx - sx * 0.08, 0.0),
            (5.20, 0.90, 0.84, tx - sx * 0.14, 0.0),
            (6.80, 0.98, 0.88, tx - sx * 0.10, 0.0),
            (7.85, 0.62, 0.56, tx - sx * 0.05, 0.0),
        ]
        mb.add(loft(tower_r, seg=6, cap_top=1.18), "obsidian_dark", smooth=False)

        # 塔身玄铁箍带与角甲护板
        for bz, br in ((2.60, 1.08), (4.70, 0.98), (6.55, 1.05)):
            bx_c = lerp(tx, tx - sx * 0.10, (bz - 1.25) / 5.55)
            mb.add(loft([(bz - 0.18, br, br * 0.94, bx_c, 0.0),
                         (bz + 0.18, br, br * 0.94, bx_c, 0.0)], seg=6), "iron_dark", smooth=False)
            # 铁箍四角铆钉刺
            for sy in (-1, 1):
                mb.add(sweep([(bx_c + sx * 0.55, sy * 0.72, bz), (bx_c + sx * 0.82, sy * 0.98, bz + 0.12)],
                             [0.10, 0.0], seg=4), "iron_dark", smooth=False)

        # 前后正面棱脊护甲 + 发光猩红裂隙纹 (glow_crimson / glow_lava)
        for sy in (-1, 1):
            mb.add(box((0.92, 0.34, 5.20), (tx - sx * 0.10, sy * 0.86, 4.10), bevel=0.05),
                   "obsidian_edge", smooth=False)
            mb.add(box((0.18, 0.08, 4.20), (tx - sx * 0.10, sy * 1.03, 4.15)),
                   "glow_crimson", smooth=False)
            mb.add(box((0.46, 0.08, 0.16), (tx - sx * 0.10, sy * 1.03, 5.65)),
                   "glow_lava", smooth=False)
            mb.add(box((0.36, 0.08, 0.14), (tx - sx * 0.10, sy * 1.03, 3.00)),
                   "glow_lava", smooth=False)

        # 外侧三排斜挑黑曜尖刺刃 (延伸至 ±5.0m 宽度)
        side_spikes = [
            ((tx + sx * 0.85, 0.0, 2.95), (tx + sx * 1.65, 0.0, 4.10), 0.30),
            ((tx + sx * 0.78, 0.0, 5.05), (tx + sx * 1.68, 0.0, 6.45), 0.34),
            ((tx + sx * 0.72, 0.0, 6.85), (tx + sx * 1.50, 0.0, 8.65), 0.28),
        ]
        for p0, p1, r0 in side_spikes:
            p0v, p1v = Vector(p0), Vector(p1)
            mid = p0v.lerp(p1v, 0.55) + Vector((sx * 0.12, 0.0, -0.10))
            mb.add(sweep([p0v, mid, p1v], [r0, r0 * 0.58, 0.0], seg=4), "obsidian_edge", smooth=False)

        # 塔顶护冠尖棘 (4 角护刺环绕主塔尖)
        for k in range(4):
            a = k * math.pi / 2 + math.pi / 4
            ox, oy = 0.56 * math.cos(a), 0.52 * math.sin(a)
            mb.add(sweep([
                (tx - sx * 0.08 + ox, oy, 6.85),
                (tx - sx * 0.05 + ox * 1.38, oy * 1.38, 8.25),
            ], [0.20, 0.0], seg=4), "obsidian_dark", smooth=False)

        # 门洞内侧悬挂熔岩血火盆 (glow_lava)
        bx_b = sx * 2.18
        mb.add(box((0.55, 0.14, 0.14), (sx * 2.45, 0.0, 4.25)), "iron_dark", smooth=False)
        for ck in range(2):
            lk = torus(0.055, 0.016, seg=8, rseg=4)
            lk.transform(T(bx_b, 0.0, 4.14 - ck * 0.12) @ R('Z', 90 * ck) @ R('X', 90))
            mb.add(lk, "iron_dark", smooth=False)
        mb.add(loft([(3.45, 0.08, 0.08, bx_b, 0.0), (3.70, 0.28, 0.28, bx_b, 0.0),
                     (3.84, 0.32, 0.32, bx_b, 0.0)], seg=6), "iron_dark", smooth=False)
        mb.add(loft([(3.80, 0.22, 0.22, bx_b, 0.0), (4.06, 0.04, 0.04, bx_b, 0.0)], seg=6, cap_top=0.06),
               "glow_lava", smooth=False)

    # 2. 锯齿魔角过梁与拱门 (中央通道宽 ~4.4m, 净高 5.1m)
    for sx in (-1, 1):
        sh_pts = [
            (sx * 2.45, 0.0, 5.05),
            (sx * 1.55, 0.0, 5.65),
            (sx * 0.70, 0.0, 5.75),
        ]
        mb.add(sweep(sh_pts, [(0.55, 0.48), (0.48, 0.42), (0.36, 0.32)], seg=4,
                     normals=Vector((0, 0, 1))), "obsidian_dark", smooth=False)
        # 巨大内弯魔角拱门 (双角相向合抱中央悬浮红晶)
        arch_horn = [
            (sx * 2.85, 0.0, 6.45),
            (sx * 2.25, 0.0, 7.65),
            (sx * 1.35, 0.0, 8.42),
            (sx * 0.62, 0.0, 8.75),
            (sx * 0.32, 0.0, 8.40),
        ]
        mb.add(sweep(arch_horn, [0.46, 0.38, 0.28, 0.15, 0.0], seg=6, smooth_sub=1),
               "obsidian_edge", smooth=False)
        # 魔角背脊锯齿尖牙 (5 枚强化锯齿轮廓)
        for k, (kx, kz) in enumerate(((2.55, 7.35), (2.15, 7.90), (1.68, 8.32), (1.18, 8.62), (0.75, 8.76))):
            mb.add(sweep([
                (sx * kx, 0.0, kz),
                (sx * (kx + 0.16), 0.0, kz + 0.54 - k * 0.06),
            ], [0.13, 0.0], seg=4), "iron_dark", smooth=False)
        # 门洞下缘玄铁尖齿
        for gx in (2.05, 1.55, 1.05, 0.55):
            mb.add(sweep([
                (sx * gx, 0.0, 5.45),
                (sx * gx, 0.0, 4.86 if gx > 1.3 else 5.05),
            ], [0.11, 0.0], seg=4), "iron_dark", smooth=False)

    # 跨门顶梁黑曜桥连 + 中央血纹徽标
    mb.add(box((4.8, 0.62, 0.44), (0.0, 0.0, 5.65), bevel=0.05), "iron_dark", smooth=False)
    for sy in (-1, 1):
        mb.add(box((3.4, 0.06, 0.10), (0.0, sy * 0.32, 5.65)), "glow_crimson", smooth=False)

    # 3. 中央悬浮猩红巨晶 (glow_crimson) + 双玄铁尖刺禁锢环 + 漂浮碎晶
    cz = 6.95
    cryst = crystal_geo(1.98, 0.46, 0.38, seg=6, bot_frac=0.38, top_frac=0.42)
    cryst.transform(T(0.0, 0.0, cz - 0.99))
    mb.add(cryst, "glow_crimson", smooth=False)

    # 倾斜禁锢铁环 (双交叉 + 环周小刺)
    for rx_d, ry_d, rr in ((24, 18, 0.82), (-22, -26, 0.98)):
        xf_r = T(0.0, 0.0, cz) @ R('X', rx_d) @ R('Y', ry_d)
        mb.add(torus(rr, 0.058, seg=24, rseg=6), "iron_dark", smooth=False, xf=xf_r)
        for sk in range(6):
            a = sk * math.pi / 3
            d = Vector((math.cos(a), math.sin(a), 0.0))
            mb.add(sweep([d * rr, d * (rr + 0.22)], [0.055, 0.0], seg=4), "obsidian_edge", smooth=False, xf=xf_r)

    # 能量牵引链条 (连向双塔)
    for sx in (-1, 1):
        for dz in (-0.35, 0.45):
            mb.add(sweep([(sx * 2.55, 0.0, cz + dz * 1.4), (sx * 0.95, 0.0, cz + dz * 0.5)],
                         [0.036, 0.028], seg=5), "glow_lava", smooth=False)

    # 4 枚环绕悬浮黑曜碎晶
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        sx_p = 1.28 * math.cos(a)
        sz_p = cz + 0.56 * math.sin(a)
        sh = crystal_geo(0.58, 0.12, 0.09, seg=4)
        sh.transform(T(sx_p, 0.0, sz_p - 0.29) @ R('Y', 25 * math.cos(a)))
        mb.add(sh, "obsidian_edge", smooth=False)

    mb.build((0, 0, 0), smooth_angle=30)


# =============================================================================
# 8. 魔界熔岩黑曜尖峰 (lava_spire) — 8m 高, ~800-1600 tris
# =============================================================================
def _jagged_spire(height, r_base, seg=7, lean=(0.35, -0.2), twist_deg=22.0, seed=1):
    """构建带锐利棱面与熔岩裂隙凹凸的黑曜尖峰。"""
    rnd = random.Random(seed)
    nz = 7
    prof = [(0.0, 1.0), (0.14, 0.92), (0.30, 0.78), (0.48, 0.66), (0.65, 0.50), (0.82, 0.30), (0.94, 0.13), (1.0, 0.03)]
    ang_jitter = [rnd.uniform(-0.16, 0.16) for _ in range(seg)]
    rad_jitter = [rnd.uniform(0.78, 1.22) for _ in range(seg)]
    g = Geo()
    for j in range(nz + 1):
        t = j / nz
        z = t * height
        br = interp_profile(prof, t) * r_base
        cx = lean[0] * (t ** 1.3)
        cy = lean[1] * (t ** 1.3)
        tw = math.radians(twist_deg * t)
        for i in range(seg):
            a = 2 * math.pi * i / seg + ang_jitter[i] + tw
            jag = 1.0 + 0.12 * math.sin(j * 2.1 + i * 1.7 + seed)
            r = br * rad_jitter[i] * jag
            g.verts.append(Vector((cx + r * math.cos(a), cy + r * math.sin(a), z)))
    for j in range(nz):
        for i in range(seg):
            i1 = (i + 1) % seg
            g.faces.append((j * seg + i, j * seg + i1, (j + 1) * seg + i1, (j + 1) * seg + i))
            g.tags.append("side")
    ci_b = len(g.verts)
    g.verts.append(Vector((0, 0, 0)))
    for i in range(seg):
        g.faces.append((ci_b, (i + 1) % seg, i))
        g.tags.append("bottom")
    base = nz * seg
    ci_t = len(g.verts)
    g.verts.append(Vector((lean[0], lean[1], height + r_base * 0.22)))
    for i in range(seg):
        g.faces.append((ci_t, base + i, base + (i + 1) % seg))
        g.tags.append("top")
    return g


def asset_lava_spire():
    mb = MB("lava_spire")
    obs_mat = lambda c, n, t: "obsidian_edge" if n.z > 0.45 else "obsidian_dark"

    # 火山熔岩裂缝岩盘底座
    base_disk = loft([
        (0.0, 1.85, 1.72),
        (0.32, 1.65, 1.54),
        (0.55, 1.32, 1.25),
    ], seg=10)
    noise_displace(base_disk, 0.14, 1.1, seed_off=(8.1, 2.3, 0.0))
    base_disk.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
    mb.add(base_disk, obs_mat, smooth=False)

    # 底座四周散落火山碎岩
    for k, (ox, oy, sz) in enumerate(((-1.35, 0.95, 0.55), (1.30, -0.88, 0.48), (-0.45, -1.42, 0.42))):
        rk = hull_geo(850 + k, (sz, sz * 0.8, sz * 0.9), 12)
        rk.transform(T(ox, oy, 0.0))
        mb.add(rk, obs_mat, smooth=False)

    # 底座熔岩光脉池 (glow_lava 嵌入裂隙)
    for k in range(5):
        a = k * 2 * math.pi / 5 + 0.2
        d = Vector((math.cos(a), math.sin(a), 0.0))
        side = Vector((-d.y, d.x, 0.0))
        pts = [
            d * 0.45 + Vector((0, 0, 0.36)),
            d * 1.05 + side * 0.16 + Vector((0, 0, 0.30)),
            d * 1.62 - side * 0.08 + Vector((0, 0, 0.12)),
        ]
        mb.add(sweep(pts, [(0.12, 0.06), (0.09, 0.05), (0.03, 0.03)], seg=4,
                     normals=Vector((0, 0, 1))), "glow_lava", smooth=False)

    # 主黑曜尖峰 (8.0m 高)
    main_sp = _jagged_spire(7.85, 1.18, seg=8, lean=(0.45, -0.25), twist_deg=28.0, seed=801)
    mb.add(main_sp, obs_mat, smooth=False)

    # 3 座斜耸伴生黑曜尖晶
    subs = [
        (4.35, 0.72, (-0.95, -0.45), (-22, 12), 802),
        (3.15, 0.58, (0.98, 0.42), (18, 16), 803),
        (2.35, 0.48, (0.28, -0.92), (10, -24), 804),
    ]
    sub_geos = []
    for h, rb, (ox, oy), (rx, ry), sd in subs:
        sp = _jagged_spire(h, rb, seg=6, lean=(0.15, 0.1), twist_deg=-18.0, seed=sd)
        sp.transform(T(ox, oy, 0.0) @ R('Y', rx) @ R('X', ry))
        sp.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
        mb.add(sp, obs_mat, smooth=False)
        sub_geos.append((sp, h, ox, oy))

    # 沿主峰裂隙蜿蜒攀升的熔岩光带 (glow_lava, 贴合表面外凸防 Z-fighting)
    surf = Surface(main_sp)
    for vi in range(4):
        base_ang = vi * 90 + 25
        v_pts, v_nrms = [], []
        for s in range(9):
            t = s / 8.0
            z = 0.45 + t * 6.55
            ang = base_ang + 36.0 * t + 14.0 * math.sin(t * 9.0 + vi)
            loc, nrm = surf.radial(z, ang, cx=0.45 * (t ** 1.3), cy=-0.25 * (t ** 1.3), far=6.0)
            if loc is not None:
                v_pts.append(loc + nrm * 0.035)
                v_nrms.append(nrm)
        if len(v_pts) >= 3:
            ws = [lerp(0.16, 0.04, i / (len(v_pts) - 1)) for i in range(len(v_pts))]
            mb.add(ribbon(v_pts, v_nrms, ws, 0.06), "glow_lava", smooth=False)
    surf.free()

    # 2 座最大伴生尖晶上的熔岩细纹
    for sp, h, ox, oy in sub_geos[:2]:
        ssurf = Surface(sp)
        for ang0 in (-110, 70):
            v_pts, v_nrms = [], []
            for s in range(6):
                t = s / 5.0
                z = 0.35 + t * (h * 0.72)
                loc, nrm = ssurf.radial(z, ang0 + 20 * t, cx=ox, cy=oy, far=5.0)
                if loc is not None:
                    v_pts.append(loc + nrm * 0.03)
                    v_nrms.append(nrm)
            if len(v_pts) >= 3:
                ws = [lerp(0.10, 0.03, i / (len(v_pts) - 1)) for i in range(len(v_pts))]
                mb.add(ribbon(v_pts, v_nrms, ws, 0.045), "glow_lava", smooth=False)
        ssurf.free()

    mb.build((0, 0, 0), smooth_angle=25)


# =============================================================================
# 9. 魔界血煞聚魂碑 (blood_obelisk) — 5.2m 高, ~900-1800 tris
# =============================================================================
def asset_blood_obelisk():
    mb = MB("blood_obelisk")

    # 1. 阶梯血石法坛基座 (0 -> 1.05m)
    mb.add(loft([(0.0, 1.25, 1.25), (0.36, 1.22, 1.22), (0.45, 1.12, 1.12)],
                seg=8, phase=math.pi / 8), "bloodstone", smooth=False)
    mb.add(loft([(0.45, 0.96, 0.96), (0.86, 0.92, 0.92), (0.98, 0.80, 0.80)],
                seg=8, phase=math.pi / 8), "obsidian_dark", smooth=False)
    # 坛面发光血煞聚魂法环
    ring_g = torus(0.62, 0.045, seg=20, rseg=4)
    ring_g.transform(T(0.0, 0.0, 1.00))
    mb.add(ring_g, "glow_crimson", smooth=False)

    # 四角内弯玄铁爪柱 (护持悬浮断碑)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0.0))
        claw = [
            d * 1.04 + Vector((0, 0, 0.35)),
            d * 1.12 + Vector((0, 0, 1.15)),
            d * 0.92 + Vector((0, 0, 1.85)),
            d * 0.68 + Vector((0, 0, 2.25)),
        ]
        mb.add(sweep(claw, [0.13, 0.11, 0.075, 0.0], seg=4), "iron_dark", smooth=False)

    # 2. 悬浮分裂黑曜石碑 (z = 1.40 .. 5.25m, 悬空于基座上方 0.42m!)
    # 下段倒锥悬浮石体 (z = 1.40 .. 2.55m)
    mb.add(loft([
        (1.90, 0.42, 0.42),
        (2.55, 0.56, 0.56),
    ], seg=4, phase=math.pi / 4, cap_bottom=0.50, cap_top=True), "obsidian_dark", smooth=False)

    # 上段高耸方尖石碑 (z = 3.30 .. 5.25m, 中间留出 0.75m 晶核腔)
    mb.add(loft([
        (3.30, 0.52, 0.52),
        (4.15, 0.42, 0.42),
        (4.75, 0.30, 0.30),
    ], seg=4, phase=math.pi / 4, cap_bottom=True, cap_top=0.52), "obsidian_dark", smooth=False)

    # 四角细玄铁符肋连接上下碑体 (形成镂空能量笼)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0.0))
        pts = [
            d * 0.54 + Vector((0, 0, 2.45)),
            d * 0.64 + Vector((0, 0, 2.92)),
            d * 0.50 + Vector((0, 0, 3.40)),
        ]
        mb.add(sweep(pts, [0.055, 0.065, 0.050], seg=4), "iron_dark", smooth=False)

    # 四面发光猩红碑文条 (glow_crimson)
    for k in range(4):
        a = k * math.pi / 2
        d = Vector((math.cos(a), math.sin(a), 0.0))
        for rz, rh, rr in ((3.68, 0.42, 0.36), (4.22, 0.32, 0.31), (2.25, 0.30, 0.36)):
            b = box((0.08, 0.05, rh), (0, 0, 0))
            b.transform(T(d.x * rr, d.y * rr, rz) @ Matrix.Rotation(a - math.pi / 2, 4, 'Z'))
            mb.add(b, "glow_crimson", smooth=False)

    # 3. 悬浮猩红晶核 (glow_crimson, 位于中空腔 z = 2.58 .. 3.28m)
    core = crystal_geo(0.76, 0.25, 0.25, seg=6, bot_frac=0.45, top_frac=0.45)
    core.transform(T(0.0, 0.0, 2.55))
    mb.add(core, "glow_crimson", smooth=False)

    # 4. 倾斜环绕碎晶光环 (orbiting shard ring, z = 2.95m, 倾角 20°)
    orbit_xf = T(0.0, 0.0, 2.95) @ R('X', 20) @ R('Y', -14)
    orb_ring = torus(1.02, 0.028, seg=24, rseg=4)
    mb.add(orb_ring, "glow_crimson", smooth=False, xf=orbit_xf)
    for k in range(6):
        a = 2 * math.pi * k / 6
        px, py = 1.02 * math.cos(a), 1.02 * math.sin(a)
        shard = crystal_geo(0.46 if k % 2 == 0 else 0.32, 0.10, 0.07, seg=4, bot_frac=0.4, top_frac=0.4)
        shard.transform(T(px, py, -0.20) @ R('Z', math.degrees(a)))
        mb.add(shard, "obsidian_edge" if k % 2 == 0 else "iron_dark", smooth=False, xf=orbit_xf)

    mb.build((0, 0, 0), smooth_angle=30)


# =============================================================================
# 10. 仙界白玉琉璃天门 (immortal_arch) — 10.5m 宽 x 8.5m 高, ~3500-5500 tris
# =============================================================================
def asset_immortal_arch():
    mb = MB("immortal_arch")
    xs = [-4.05, -1.65, 1.65, 4.05]

    # 1. 白玉云纹须弥座台基 (4 柱基座 + 云纹抱鼓玉石)
    for x in xs:
        inner = abs(x) < 2.2
        top_z = 6.25 if inner else 4.55
        # 两层白玉须弥座
        mb.add(box((0.92, 0.96, 0.24), (x, 0.0, 0.12)), "jade_marble_shade", smooth=False)
        mb.add(box((0.76, 0.80, 0.24), (x, 0.0, 0.36)), "jade_marble", smooth=False)
        mb.add(box((0.80, 0.84, 0.07), (x, 0.0, 0.48)), "gold_bright", smooth=False)
        # 前后白玉云纹抱鼓石
        for sy in (-1, 1):
            mb.add(box((0.30, 0.62, 0.46), (x, sy * 0.56, 0.52)), "jade_marble", smooth=False)
            drum = cylinder(0.28, -0.10, 0.10, 10)
            drum.transform(T(x, sy * 0.60, 0.96) @ R('Y', 90))
            mb.add(drum, "jade_marble", smooth=False)
            trim_d = cylinder(0.18, -0.115, 0.115, 8)
            trim_d.transform(T(x, sy * 0.60, 0.96) @ R('Y', 90))
            mb.add(trim_d, "gold_bright", smooth=False)
        # 白玉主柱 (带金环装饰)
        mb.add(cylinder(0.24 if inner else 0.21, 0.50, top_z, 8, x, 0.0), "jade_marble")
        for cz in ([0.58, 2.20, 4.10, 5.25, 6.15] if inner else [0.58, 2.15, 3.85, 4.48]):
            rr = 0.275 if inner else 0.245
            mb.add(loft([(cz - 0.07, rr, rr, x, 0.0), (cz + 0.07, rr, rr, x, 0.0)], seg=8),
                   "gold_bright", smooth=False)

    # 2. 中央大开间 (宽 3.3m) 白玉金饰横梁 + 天门金匾
    mb.add(box((3.30, 0.36, 0.36), (0.0, 0.0, 4.35)), "jade_marble", smooth=False)
    mb.add(box((3.30, 0.40, 0.12), (0.0, 0.0, 4.15)), "gold_bright", smooth=False)
    mb.add(box((3.30, 0.34, 0.30), (0.0, 0.0, 5.18)), "jade_roof", smooth=False)
    mb.add(box((3.30, 0.32, 0.28), (0.0, 0.0, 6.08)), "jade_roof", smooth=False)
    mb.add(box((3.30, 0.16, 0.62), (0.0, 0.0, 4.78)), "jade_marble_shade", smooth=False)
    mb.add(box((3.30, 0.16, 0.62), (0.0, 0.0, 5.65)), "jade_marble", smooth=False)
    # 中央鎏金仙门牌匾 (双面可见)
    for sy in (-1, 1):
        mb.add(box((1.90, 0.09, 0.90), (0.0, sy * 0.15, 4.88)), "gold_bright", smooth=False)
        mb.add(box((1.62, 0.06, 0.68), (0.0, sy * 0.20, 4.88)), "jade_marble", smooth=False)
        med = disc_shape(0.22, 0.22, seg=8, thick=0.04)
        mb.add(med, "glow_gold", smooth=False, xf=frame_matrix((0.0, sy * 0.23, 4.88), (0, sy, 0)))

    # 3. 两侧次间白玉琉璃梁坊
    for sx in (-1, 1):
        cxx = sx * 2.85
        mb.add(box((2.40, 0.30, 0.30), (cxx, 0.0, 3.45)), "jade_marble", smooth=False)
        mb.add(box((2.40, 0.34, 0.10), (cxx, 0.0, 3.28)), "gold_bright", smooth=False)
        mb.add(box((2.40, 0.26, 0.24), (cxx, 0.0, 4.28)), "jade_roof", smooth=False)
        mb.add(box((2.40, 0.12, 0.56), (cxx, 0.0, 3.86)), "jade_marble_shade", smooth=False)
        for sy in (-1, 1):
            mb.add(box((1.35, 0.06, 0.34), (cxx, sy * 0.10, 3.86)), "gold_bright", smooth=False)

    # 4. 鎏金斗拱带
    def cel_brackets(x0, x1, z, n):
        for i in range(n):
            x = x0 + (x1 - x0) * i / (n - 1)
            mb.add(box((0.18, 0.46, 0.14), (x, 0.0, z)),
                   "gold_bright" if i % 2 == 0 else "jade_roof", smooth=False)
            mb.add(box((0.26, 0.28, 0.10), (x, 0.0, z + 0.12)), "jade_marble", smooth=False)

    cel_brackets(-2.05, 2.05, 5.36, 5)
    cel_brackets(-1.85, 1.85, 6.26, 5)
    for sx in (-1, 1):
        cel_brackets(sx * 1.95, sx * 3.85, 4.46, 3)

    # 5. 华丽双层鎏金琉璃飞檐屋顶 (中央重檐 + 两侧偏殿飞檐, 总宽 ~10.5m)
    gold_mats = {"tile": "gold_roof", "under": "jade_marble", "fascia": "jade_roof", "ridge": "gold_bright"}
    # 中央下檐 (重檐第一层)
    build_roof(mb, "rect", 5.52, 0.72, hx=2.68, hy=1.10, lift=0.38, ext=0.30, thick=0.12,
               side_div=3, nrings=3, s_top=0.22, ridge_r=0.075, mats=gold_mats, curl=1.25)
    # 中央上檐 (重檐主顶, 达 z = 7.45m)
    z_top = build_roof(mb, "rect", 6.42, 1.02, hx=2.30, hy=0.96, lift=0.45, ext=0.34, thick=0.12,
                       side_div=4, nrings=4, s_top=0.10, ridge_r=0.085, mats=gold_mats, curl=1.35)
    # 两侧边顶 (外檐伸展至 x ≈ ±5.25m)
    for sx in (-1, 1):
        build_roof(mb, "rect", 4.62, 0.80, hx=1.55, hy=0.80, cx=sx * 3.25, lift=0.36, ext=0.28, thick=0.11,
                   side_div=3, nrings=3, s_top=0.12, ridge_r=0.07, mats=gold_mats, curl=1.25)

    # 6. 顶冠发光金轮光环 (glow_gold, 矗立于主脊之上 z = 7.45 .. 8.58m)
    hz = z_top + 0.56
    mb.add(loft([(z_top - 0.04, 0.34, 0.24), (z_top + 0.14, 0.44, 0.28), (z_top + 0.24, 0.22, 0.16)],
                seg=8), "gold_bright", smooth=False)
    outer_halo = torus(0.56, 0.055, seg=18, rseg=5)
    outer_halo.transform(T(0.0, 0.0, hz) @ R('X', 90))
    mb.add(outer_halo, "glow_gold")
    inner_halo = torus(0.32, 0.032, seg=14, rseg=4)
    inner_halo.transform(T(0.0, 0.0, hz) @ R('X', 90))
    mb.add(inner_halo, "gold_bright")
    for k in range(8):
        a = k * math.pi / 4
        dx, dz = math.cos(a), math.sin(a)
        p0 = Vector((dx * 0.12, 0.0, hz + dz * 0.12))
        p1 = Vector((dx * 0.72, 0.0, hz + dz * 0.72))
        mb.add(sweep([p0, p0.lerp(p1, 0.7), p1], [0.042, 0.034, 0.0], seg=4),
               "glow_gold" if k % 2 == 0 else "gold_bright", smooth=False)
    pearl = uvsphere(0.14, 8, 5)
    pearl.transform(T(0.0, 0.0, hz))
    mb.add(pearl, "glow_gold")

    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 11. 仙界盘龙玉柱 (jade_pillar) — 7.5m 高, ~1200-2200 tris
# =============================================================================
def asset_jade_pillar():
    mb = MB("jade_pillar")

    # 1. 阶梯祥云白玉基座 (0 -> 1.25m)
    mb.add(loft([(0.0, 1.12, 1.12), (0.34, 1.12, 1.12), (0.42, 1.02, 1.02)],
                seg=8, phase=math.pi / 8), "jade_marble_shade", smooth=False)
    mb.add(loft([(0.42, 0.88, 0.88), (0.82, 0.84, 0.84), (0.94, 0.72, 0.72), (1.16, 0.56, 0.56)],
                seg=8, phase=math.pi / 8), "jade_marble", smooth=False)
    # 基座金边与四方祥云卷饰
    mb.add(loft([(0.82, 0.88, 0.88), (0.90, 0.88, 0.88)], seg=8, phase=math.pi / 8),
           "gold_bright", smooth=False)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0.0))
        c_pts = [
            d * 0.96 + Vector((0, 0, 0.42)),
            d * 0.98 + Vector((0, 0, 0.86)),
            d * 0.76 + Vector((0, 0, 1.14)),
            d * 0.58 + Vector((0, 0, 1.04)),
        ]
        mb.add(sweep(c_pts, [0.10, 0.09, 0.075, 0.05], seg=5, smooth_sub=1), "jade_marble")

    # 2. 十二道凹槽白玉柱身 (1.15 -> 5.85m)
    mb.add(loft([(1.12, 0.54, 0.54), (1.28, 0.48, 0.48)], seg=16), "gold_bright", smooth=False)
    col = fluted_column(1.25, 5.85, r_outer=0.40, r_inner=0.355, flutes=12, taper=0.90, nz=4)
    mb.add(col, "jade_marble", smooth=False)

    # 柱顶金箍 + 莲瓣柱头 (5.75 -> 6.42m)
    mb.add(loft([(5.72, 0.42, 0.42), (5.88, 0.44, 0.44)], seg=16), "gold_bright", smooth=False)
    mb.add(loft([
        (5.88, 0.40, 0.40),
        (6.14, 0.62, 0.62),
        (6.32, 0.72, 0.72),
        (6.42, 0.66, 0.66),
    ], seg=12), "jade_marble", smooth=False)
    mb.add(loft([(6.26, 0.74, 0.74), (6.36, 0.74, 0.74)], seg=12), "gold_bright", smooth=False)

    # 3. 盘旋金龙浮雕带 (螺旋上升 2.4 圈 + 龙头翘首)
    coil_pts = []
    coil_rads = []
    n_coil = 44
    for i in range(n_coil):
        t = i / (n_coil - 1)
        z = lerp(1.48, 5.55, t)
        a = -math.pi / 2 + t * 2.35 * 2 * math.pi
        rr = lerp(0.455, 0.415, t)
        coil_pts.append(Vector((rr * math.cos(a), rr * math.sin(a), z)))
        # 尾细 -> 身粗 -> 颈略收 -> 龙头宽厚
        if t < 0.12:
            w = lerp(0.025, 0.085, t / 0.12)
        elif t > 0.90:
            w = lerp(0.085, 0.135, (t - 0.90) / 0.10)
        else:
            w = 0.085 + 0.015 * math.sin(t * 28.0)
        coil_rads.append((w, w * 0.65))
    # 龙头昂首外伸
    head_p = coil_pts[-1]
    hd = Vector((head_p.x, head_p.y, 0.0)).normalized()
    coil_pts.append(head_p + hd * 0.22 + Vector((0, 0, 0.18)))
    coil_rads.append((0.095, 0.075))
    coil_pts.append(head_p + hd * 0.34 + Vector((0, 0, 0.12)))
    coil_rads.append((0.03, 0.025))
    mb.add(sweep(coil_pts, coil_rads, seg=6), "gold_bright")
    # 龙头双小角
    for s_ang in (-25, 25):
        h_ang = math.atan2(hd.y, hd.x) + math.radians(s_ang)
        ad = Vector((math.cos(h_ang), math.sin(h_ang), 0.7)).normalized()
        h0 = coil_pts[-2]
        mb.add(sweep([h0, h0 + ad * 0.24], [0.028, 0.0], seg=4), "gold_bright")

    # 4. 柱顶白玉金莲托座 + 悬浮发光金莲宝珠 (glow_gold, 达 7.55m)
    for k in range(8):
        a = k * math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0.0))
        pet = [
            d * 0.24 + Vector((0, 0, 6.40)),
            d * 0.56 + Vector((0, 0, 6.62)),
            d * 0.64 + Vector((0, 0, 6.96)),
            d * 0.44 + Vector((0, 0, 7.16)),
        ]
        mb.add(sweep(pet, [(0.11, 0.03), (0.14, 0.035), (0.09, 0.025), (0.0, 0.0)],
                     seg=4, normals=d), "jade_marble" if k % 2 == 0 else "gold_bright")

    # 悬浮金莲明珠 (glow_gold) + 倾斜金光环
    orb = uvsphere(0.32, 12, 8)
    orb.transform(T(0.0, 0.0, 7.18))
    mb.add(orb, "glow_gold")
    halo = torus(0.52, 0.028, seg=24, rseg=5)
    halo.transform(T(0.0, 0.0, 7.18) @ R('X', 26) @ R('Y', -15))
    mb.add(halo, "glow_gold")

    mb.build((0, 0, 0), smooth_angle=38)


# =============================================================================
# 12. 神界太初星环神碑 (divine_monolith) — 8.5m 高, ~1200-2400 tris
# =============================================================================
def asset_divine_monolith():
    mb = MB("divine_monolith")

    # 1. 碎裂太初神座底座 (0 -> 1.40m)
    mb.add(loft([(0.0, 1.85, 1.85), (0.35, 1.78, 1.78), (0.48, 1.56, 1.56)],
                seg=6), "divine_stone_dark", smooth=False)
    mb.add(loft([(0.48, 1.28, 1.28), (0.85, 1.18, 1.18)],
                seg=6), "divine_stone", smooth=False)
    # 断裂残桩 (锯齿断口)
    stump = fluted_column(0.80, 1.32, r_outer=0.72, r_inner=0.64, flutes=3,
                          taper=0.92, nz=2, slant=0.22, slant_ang=0.5, jagged=0.14, seed=1201)
    mb.add(stump, "divine_stone", smooth=False)
    # 碎裂底座能量裂谷 (glow_star)
    crater = disc_shape(0.58, 0.58, seg=8, thick=0.06)
    crater.transform(T(0.0, 0.0, 1.22))
    mb.add(crater, "glow_star", smooth=False)
    # 四周崩落的紫岩碎块
    for k in range(5):
        a = k * 2 * math.pi / 5 + 0.3
        rr = 1.45 + (k % 2) * 0.28
        deb = hull_geo(1210 + k, (0.42, 0.34, 0.30), 12)
        deb.transform(T(rr * math.cos(a), rr * math.sin(a), 0.0) @ R('Z', k * 55))
        mb.add(deb, "divine_stone_dark", smooth=False)

    # 2. 三段悬浮碎裂紫岩神碑 (悬空于 z = 1.90 .. 8.55m)
    # 下主碑体 (z = 1.90 .. 4.65m)
    mb.add(loft([
        (2.35, 0.72, 0.56),
        (3.55, 0.78, 0.60),
        (4.55, 0.68, 0.52),
    ], seg=6, cap_bottom=0.45, cap_top=0.18), "divine_stone", smooth=False)
    # 中段悬浮断碑 (微微偏移旋转, z = 5.05 .. 6.65m)
    mid_b = loft([
        (5.05, 0.62, 0.48),
        (6.48, 0.50, 0.40),
    ], seg=6, cap_bottom=0.20, cap_top=0.18)
    mid_b.transform(T(0.08, -0.05, 0.0) @ R('Z', 8))
    mb.add(mid_b, "divine_stone", smooth=False)
    # 顶段悬浮尖顶 (达 z = 8.55m)
    top_b = loft([
        (7.10, 0.42, 0.34),
        (7.72, 0.28, 0.22),
    ], seg=6, cap_bottom=0.18, cap_top=0.83)
    top_b.transform(T(-0.04, 0.04, 0.0) @ R('Z', -6))
    mb.add(top_b, "divine_stone_light", smooth=False)

    # 断裂缝隙中迸发的星光核心 (glow_star & glow_gold)
    for gz, gr, mat in ((4.85, 0.34, "glow_star"), (6.88, 0.24, "glow_gold")):
        gc = crystal_geo(gr * 2.0, gr * 0.75, gr * 0.65, seg=6)
        gc.transform(T(0.0, 0.0, gz - gr))
        mb.add(gc, mat, smooth=False)

    # 碑身正反面星轨几何光纹
    for sy in (-1, 1):
        mb.add(box((0.12, 0.05, 1.95), (0.0, sy * 0.56, 3.45)), "glow_star", smooth=False)
        mb.add(box((0.52, 0.05, 0.09), (0.0, sy * 0.57, 3.85)), "glow_gold", smooth=False)
        mb.add(box((0.10, 0.05, 1.15), (0.06, sy * 0.45, 5.75)), "glow_star", smooth=False)

    # 6 枚环绕断缝的悬浮微晶碎石
    for k in range(6):
        a = k * math.pi / 3 + 0.4
        rr = 0.96 + (k % 2) * 0.22
        zz = 4.75 + (k % 3 - 1) * 1.15
        sp = crystal_geo(0.38, 0.10, 0.08, seg=4)
        sp.transform(T(rr * math.cos(a), rr * math.sin(a), zz) @ R('X', 22 * (k - 2)) @ R('Z', k * 50))
        mb.add(sp, "divine_stone_light" if k % 2 == 0 else "glow_star", smooth=False)

    # 3. 双层倾斜交错发光星环 (glow_gold & glow_star, 中心 z = 4.95m)
    rc_z = 4.95
    # 外星环 (鎏金星辉 glow_gold, 半径 2.05m)
    xf_out = T(0.0, 0.0, rc_z) @ R('X', 28) @ R('Y', 18)
    mb.add(torus(2.05, 0.062, seg=32, rseg=6), "glow_gold", smooth=False, xf=xf_out)
    mb.add(torus(1.92, 0.032, seg=32, rseg=4), "divine_stone_dark", smooth=False, xf=xf_out)
    for k in range(8):
        a = k * math.pi / 4
        nd = crystal_geo(0.32, 0.09, 0.09, seg=4)
        nd.transform(T(2.05 * math.cos(a), 2.05 * math.sin(a), -0.16))
        mb.add(nd, "glow_star" if k % 2 == 0 else "gold_bright", smooth=False, xf=xf_out)

    # 内星环 (紫白星辰 glow_star, 半径 1.48m, 反向大倾角)
    xf_in = T(0.0, 0.0, rc_z + 0.15) @ R('X', -38) @ R('Y', -24)
    mb.add(torus(1.48, 0.055, seg=28, rseg=6), "glow_star", smooth=False, xf=xf_in)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        nd = crystal_geo(0.26, 0.08, 0.08, seg=4)
        nd.transform(T(1.48 * math.cos(a), 1.48 * math.sin(a), -0.13))
        mb.add(nd, "glow_gold", smooth=False, xf=xf_in)

    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 13. 神界碎裂神殿断柱 (shattered_temple) — 10m 宽, ~1800-3200 tris
# =============================================================================
def asset_shattered_temple():
    mb = MB("shattered_temple")

    # 1. 碎裂阶梯神殿台基 (10.0m 宽 x 3.4m 深, z = 0 .. 0.78m, 分裂成错位巨石板块)
    # 底层台基 (左右断裂微错)
    mb.add(box((5.65, 3.30, 0.28), (-2.18, 0.0, 0.14), bevel=0.03), "divine_stone_dark", smooth=False)
    mb.add(box((4.15, 3.10, 0.28), (2.90, 0.08, 0.14), bevel=0.03), "divine_stone_dark", smooth=False)
    # 二层台基
    mb.add(box((5.25, 2.86, 0.26), (-2.12, 0.0, 0.41), bevel=0.03), "divine_stone", smooth=False)
    mb.add(box((3.75, 2.70, 0.26), (2.82, 0.06, 0.41), bevel=0.03), "divine_stone", smooth=False)
    # 顶层神殿地坪
    mb.add(box((4.85, 2.42, 0.24), (-2.08, 0.0, 0.66), bevel=0.025), "divine_stone_light", smooth=False)
    mb.add(box((3.45, 2.28, 0.24), (2.78, 0.05, 0.66), bevel=0.025), "divine_stone_light", smooth=False)
    # 地坪断裂缝中的星芒地脉 (glow_star)
    mb.add(box((0.22, 2.45, 0.08), (0.68, 0.02, 0.74)), "glow_star", smooth=False)
    mb.add(box((0.14, 1.95, 0.08), (0.92, -0.15, 0.54)), "glow_star", smooth=False)

    # 2. 四根高低错落的凹槽神殿断柱 (x = -3.75, -1.25, +1.25, +3.75)
    col_specs = [
        # (x, y, z_top, intact, slant, slant_ang, jagged, seed)
        (-3.75, 0.0, 5.65, True, 0.0, 0.0, 0.0, 1301),
        (-1.25, 0.0, 5.65, True, 0.0, 0.0, 0.0, 1302),
        (1.25, 0.05, 3.05, False, 0.34, 0.4, 0.12, 1303),
        (3.75, 0.05, 4.30, False, -0.32, -0.6, 0.14, 1304),
    ]
    for cx, cy, zt, intact, sl, sla, jag, sd in col_specs:
        # 柱础
        mb.add(box((1.06, 1.06, 0.26), (cx, cy, 0.90), bevel=0.03), "divine_stone", smooth=False)
        mb.add(loft([(1.03, 0.48, 0.48, cx, cy), (1.18, 0.44, 0.44, cx, cy)], seg=12),
               "gold_bright", smooth=False)
        # 凹槽柱身
        cg = fluted_column(1.16, zt, r_outer=0.40, r_inner=0.355, flutes=10,
                           cx=cx, cy=cy, taper=0.91, nz=4 if intact else 3,
                           slant=sl, slant_ang=sla, jagged=jag, seed=sd)
        mb.add(cg, "divine_stone_light", smooth=False)
        if intact:
            # 完整神殿柱头
            mb.add(loft([(zt - 0.10, 0.42, 0.42, cx, cy), (zt + 0.08, 0.54, 0.54, cx, cy)], seg=12),
                   "gold_bright", smooth=False)
            mb.add(box((1.08, 1.08, 0.24), (cx, cy, zt + 0.20), bevel=0.03), "divine_stone", smooth=False)

    # 第 4 柱上方悬浮断柱头 (神力悬空 z = 5.00 .. 5.75m)
    fcx, fcy = 3.78, 0.06
    f_drum = fluted_column(5.05, 5.68, r_outer=0.37, r_inner=0.33, flutes=10,
                           cx=fcx, cy=fcy, taper=0.98, nz=2, slant=-0.16, slant_ang=-0.6, jagged=0.06, seed=1305)
    f_drum.transform(T(fcx, fcy, 5.35) @ R('Y', -7) @ T(-fcx, -fcy, -5.35))
    mb.add(f_drum, "divine_stone_light", smooth=False)
    cap_f = box((1.04, 1.04, 0.22), (fcx + 0.06, fcy, 5.82), bevel=0.03)
    cap_f.transform(T(fcx, fcy, 5.82) @ R('Y', -7) @ T(-fcx, -fcy, -5.82))
    mb.add(cap_f, "divine_stone", smooth=False)

    # 第 3 柱倒塌滚落的断柱残节 (斜卧在前方台基旁)
    fallen = fluted_column(0.0, 1.65, r_outer=0.38, r_inner=0.34, flutes=10,
                           taper=0.96, nz=2, slant=0.18, jagged=0.08, seed=1306)
    fallen.transform(T(0.95, -1.35, 0.38) @ R('Z', 24) @ R('Y', 84))
    mb.add(fallen, "divine_stone_light", smooth=False)

    # 3. 残破神殿檐部横梁 (entablature fragments)
    # 左侧完好横梁 (压在 1、2 号柱上, x = -4.55 .. -0.35, 右端斜断)
    mb.add(box((4.15, 1.18, 0.42), (-2.48, 0.0, 6.18), bevel=0.03), "divine_stone", smooth=False)
    mb.add(box((4.35, 1.44, 0.28), (-2.45, 0.0, 6.54), bevel=0.03), "divine_stone_light", smooth=False)
    mb.add(box((3.95, 1.24, 0.10), (-2.48, 0.0, 6.38)), "gold_bright", smooth=False)
    # 左侧残缺三角山花碎块
    ped_st = [
        (-4.40, [(-0.56, 6.68), (0.56, 6.68), (0.48, 6.90), (-0.48, 6.90)]),
        (-2.60, [(-0.56, 6.68), (0.56, 6.68), (0.42, 7.36), (-0.42, 7.36)]),
        (-1.10, [(-0.52, 6.68), (0.52, 6.68), (0.35, 7.08), (-0.35, 7.08)]),
        (-0.55, [(-0.44, 6.68), (0.44, 6.68), (0.28, 6.78), (-0.28, 6.78)]),
    ]
    mb.add(loft_profile_x(ped_st), "divine_stone", smooth=False)

    # 右侧悬浮倾斜断檐块 (x = +2.35 .. +4.45, z = 6.15 .. 6.85m)
    xf_ent = T(3.45, 0.05, 6.32) @ R('Y', -10) @ R('Z', 4)
    mb.add(box((2.10, 1.12, 0.38), (0.0, 0.0, 0.0), bevel=0.03), "divine_stone", smooth=False, xf=xf_ent)
    mb.add(box((2.28, 1.36, 0.24), (0.05, 0.0, 0.30), bevel=0.03), "divine_stone_light", smooth=False, xf=xf_ent)
    mb.add(box((1.95, 1.18, 0.08), (0.0, 0.0, 0.17)), "gold_bright", smooth=False, xf=xf_ent)

    # 地面散落断檐碎石块
    for (dx, dy, dz, sx, sy, sz, rot) in (
        (2.35, -1.25, 0.26, 0.95, 0.72, 0.52, 18),
        (-0.25, 1.38, 0.22, 0.78, 0.62, 0.44, -24),
        (4.45, -0.95, 0.18, 0.56, 0.48, 0.36, 35),
    ):
        blk = box((sx, sy, sz), (0, 0, 0), bevel=0.04)
        blk.transform(T(dx, dy, dz) @ R('Z', rot))
        mb.add(blk, "divine_stone", smooth=False)

    # 4. 悬浮星光神晶碎片 (glow_star & glow_gold, 悬于断柱与断檐之间)
    astral_shards = [
        (0.45, 0.0, 5.85, 0.78, 0.16, 15, "glow_star"),
        (1.28, 0.05, 4.15, 0.88, 0.18, -10, "glow_star"),
        (1.65, -0.35, 5.15, 0.62, 0.13, 22, "glow_gold"),
        (2.45, 0.25, 5.45, 0.70, 0.15, -18, "glow_star"),
        (3.75, 0.05, 4.65, 0.54, 0.15, 6, "glow_star"),
        (0.90, 0.40, 3.65, 0.48, 0.11, -26, "glow_gold"),
        (-0.15, -0.25, 6.45, 0.58, 0.12, 28, "glow_star"),
        (3.10, -0.38, 6.95, 0.62, 0.13, -14, "glow_star"),
    ]
    for sx, sy, sz, h, r, tilt, mat in astral_shards:
        sh = crystal_geo(h, r, r * 0.85, seg=5, bot_frac=0.4, top_frac=0.4)
        sh.transform(T(sx, sy, sz - h * 0.5) @ R('Y', tilt) @ R('X', tilt * 0.6))
        mb.add(sh, mat, smooth=False)

    # 连接断檐的星轨能量弧带
    arc_pts = [
        Vector((-0.45, 0.0, 6.22)),
        Vector((0.65, 0.0, 6.55)),
        Vector((1.75, 0.04, 6.48)),
        Vector((2.45, 0.05, 6.28)),
    ]
    mb.add(sweep(arc_pts, [0.04, 0.055, 0.055, 0.04], seg=5, smooth_sub=1), "glow_star")

    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
ASSETS = [
    ("demon_giant_tree", asset_demon_giant_tree),
    ("spirit_mushroom", asset_spirit_mushroom),
    ("beast_totem", asset_beast_totem),
    ("underworld_torii", asset_underworld_torii),
    ("spider_lily", asset_spider_lily),
    ("ghost_boat", asset_ghost_boat),
    ("demon_citadel_gate", asset_demon_citadel_gate),
    ("lava_spire", asset_lava_spire),
    ("blood_obelisk", asset_blood_obelisk),
    ("immortal_arch", asset_immortal_arch),
    ("jade_pillar", asset_jade_pillar),
    ("divine_monolith", asset_divine_monolith),
    ("shattered_temple", asset_shattered_temple),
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
        mn, mx = scene_bbox()
        sz = mx - mn
        path = export_asset(name, args.out, args.blend or None)
        report.append((name, tris, os.path.getsize(path), sz, mn, mx))
        print("=== %s: %d tris  size=(%.2f, %.2f, %.2f)  min_z=%.2f max_z=%.2f -> %s (%.1fs)" % (
            name, tris, sz.x, sz.y, sz.z, mn.z, mx.z, path, time.time() - t0))
    print("\n==== REALM ASSETS SUMMARY ====")
    for name, tris, size, sz, mn, mx in report:
        print("  %-20s %6d tris  %7.1f KB  bbox=(%.2f x %.2f x %.2f)  z=[%.2f, %.2f]" % (
            name, tris, size / 1024, sz.x, sz.y, sz.z, mn.z, mx.z))


if __name__ == "__main__":
    main()
