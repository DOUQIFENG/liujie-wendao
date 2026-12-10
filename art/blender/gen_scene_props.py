"""
gen_scene_props.py — 《六界问道》v0.7.0 高精国风仙侠场景建筑与风物道具生成脚本 (Blender 5.x)

生成 12 套全新高细节国风仙侠环境建筑与道具资产 (.blend + .glb):
  1. hall_grand           — 宗门主殿 / 仙宫大殿 (~16x12x13m)
  2. courtyard_house      — 青瓦白墙仙侠民居 / 客栈商铺 (~8.5x6.5x6.2m)
  3. stone_wall_arch      — 青石庭院围墙与雕花照壁 (~9.0x1.0x3.4m)
  4. ancient_statue       — 问道仙尊石像 / 护法雕像 (~3.0x3.0x6.8m)
  5. market_cart          — 江湖商旅货车与茶酒杂货堆 (~3.8x2.4x2.5m)
  6. weapons_rack         — 宗门演武兵器架 + 迎风飘扬旌旗 (~3.6x1.4x4.6m)
  7. alchemy_furnace_prop — 三足青铜八卦丹炉 (~3.0x3.0x3.8m)
  8. giant_sword_monument — 太古巨剑残骸 (~2.6x1.8x9.5m)
  9. bamboo_cluster       — 国风翠竹林丛 (~3.5x3.5x8.5m)
 10. willow_blossom       — 仙侠垂柳 / 灵樱古树 (~7.5x7.5x8.2m)
 11. cliff_arch_rock      — 国风太湖石 / 层岩奇石假山 (~6.5x4.8x5.4m)
 12. lotus_pond_prop      — 白玉灵莲池 / 香炉灵莲组 (~4.2x4.2x1.8m)

约定: Blender Z 向上, 1 单位 = 1 米, 正面朝 -Y, 底部严实落于 z=0 (Godot y=0)。
用法:
    blender -b --factory-startup -P gen_scene_props.py -- [--out <glb目录>] [--blend <blend目录>] [--only a,b]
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
    oriented_box,
    hull_geo,
    two_tone,
    build_roof,
)


# =============================================================================
# 共享几何辅助工具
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


def ground_mb(mb, z_target=0.0):
    """确保整个 MeshBuilder 最低顶点严格贴合 z_target (默认 z=0)。"""
    if not mb.bm.verts:
        return
    min_z = min(v.co.z for v in mb.bm.verts)
    if abs(min_z - z_target) > 1e-4:
        bmesh.ops.translate(mb.bm, verts=list(mb.bm.verts), vec=Vector((0.0, 0.0, z_target - min_z)))


def solid_sheet(grid, thick, mat_fn=None):
    """把 (rows x cols) 曲面点阵挤出为闭合双面薄壳 Geo (用于旌旗、车篷等)。
    保证正面/背面/四边封口全部法线朝外, 避免背面剔除穿帮。
    返回 Geo, tags 为 'front:<r>:<c>' / 'back:<r>:<c>' / 'edge'。"""
    R_n = len(grid)
    C_n = len(grid[0])
    # 计算每格法线
    nrms = [[Vector((0, 0, 0)) for _ in range(C_n)] for _ in range(R_n)]
    for r in range(R_n):
        for c in range(C_n):
            r0, r1 = max(0, r - 1), min(R_n - 1, r + 1)
            c0, c1 = max(0, c - 1), min(C_n - 1, c + 1)
            dr = grid[r1][c] - grid[r0][c]
            dc = grid[r][c1] - grid[r][c0]
            n = dc.cross(dr)
            if n.length < 1e-6:
                n = Vector((0, 0, 1))
            nrms[r][c] = n.normalized()

    g = Geo()
    half = thick * 0.5
    # 前表面: 0 .. R*C-1
    for r in range(R_n):
        for c in range(C_n):
            g.verts.append(grid[r][c] + nrms[r][c] * half)
    # 后表面: R*C .. 2*R*C-1
    off = R_n * C_n
    for r in range(R_n):
        for c in range(C_n):
            g.verts.append(grid[r][c] - nrms[r][c] * half)

    def idx(r, c):
        return r * C_n + c

    for r in range(R_n - 1):
        for c in range(C_n - 1):
            a, b, d, e = idx(r, c), idx(r, c + 1), idx(r + 1, c + 1), idx(r + 1, c)
            # (b-a) = +dc, (e-a) = +dr => dc x dr = +nrm => (a, b, d, e) 法线朝 +nrm
            g.faces.append((a, b, d, e))
            g.tags.append(("front", r, c))
            # 背面反转绕向
            g.faces.append((off + a, off + e, off + d, off + b))
            g.tags.append(("back", r, c))

    # 四周封边
    for c in range(C_n - 1):
        # r = 0 边
        a, b = idx(0, c), idx(0, c + 1)
        g.faces.append((a, off + a, off + b, b))
        g.tags.append(("edge", 0, c))
        # r = R-1 边
        a, b = idx(R_n - 1, c), idx(R_n - 1, c + 1)
        g.faces.append((b, off + b, off + a, a))
        g.tags.append(("edge", R_n - 1, c))
    for r in range(R_n - 1):
        # c = 0 边
        a, b = idx(r, 0), idx(r + 1, 0)
        g.faces.append((b, off + b, off + a, a))
        g.tags.append(("edge", r, 0))
        # c = C-1 边
        a, b = idx(r, C_n - 1), idx(r + 1, C_n - 1)
        g.faces.append((a, off + a, off + b, b))
        g.tags.append(("edge", r, C_n - 1))
    return g


def add_hanging_lantern(mb, hook_pos, r=0.22, h=0.44, cord_len=0.28,
                        body_mat="glow_red", frame_mat="cinnabar", accent_mat="metal_gold_bright"):
    """中式宫灯: 吊绳 + 金顶盖 + 棱瓜发光灯笼体 + 底部金托与流苏。"""
    x, y, z_hook = hook_pos
    z_top = z_hook - cord_len
    mb.add(cylinder(0.016, z_top, z_hook, seg=4, cx=x, cy=y), accent_mat)
    # 顶盖
    mb.add(loft([
        (z_top - 0.04, r * 0.64, r * 0.64, x, y),
        (z_top + 0.04, r * 0.24, r * 0.24, x, y),
    ], seg=6), frame_mat, smooth=False)
    mb.add(loft([
        (z_top - 0.055, r * 0.68, r * 0.68, x, y),
        (z_top - 0.025, r * 0.68, r * 0.68, x, y),
    ], seg=6), accent_mat, smooth=False)
    # 灯笼体 (发光纸面)
    z_bot = z_top - h
    mb.add(loft([
        (z_bot + 0.02, r * 0.56, r * 0.56, x, y),
        (z_bot + h * 0.32, r * 0.98, r * 0.98, x, y),
        (z_bot + h * 0.68, r * 0.98, r * 0.98, x, y),
        (z_top - 0.03, r * 0.58, r * 0.58, x, y),
    ], seg=6), body_mat)
    # 四条竖向灯骨框
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [
            Vector((x + ca * r * 0.60, y + sa * r * 0.60, z_bot + 0.02)),
            Vector((x + ca * r * 1.04, y + sa * r * 1.04, z_bot + h * 0.50)),
            Vector((x + ca * r * 0.60, y + sa * r * 0.60, z_top - 0.03)),
        ]
        mb.add(sweep(pts, [0.016, 0.018, 0.016], seg=3, smooth_sub=0), frame_mat, smooth=False)
    # 底托 + 流苏
    mb.add(loft([
        (z_bot - 0.03, r * 0.50, r * 0.50, x, y),
        (z_bot + 0.03, r * 0.64, r * 0.64, x, y),
    ], seg=6), accent_mat, smooth=False)
    mb.add(loft([
        (z_bot - 0.24, r * 0.24, r * 0.24, x, y),
        (z_bot - 0.05, r * 0.14, r * 0.14, x, y),
    ], seg=5), frame_mat)


def add_lattice_window(mb, center, facing_axis, width, height, depth=0.14,
                       frame_mat="timber_dark", glow_mat="glow_gold",
                       cols=3, rows=4, sill=True):
    """中式雕花格栅发光窗。facing_axis: '-Y', '+Y', '-X', '+X'。"""
    cx, cy, cz = center
    rot_map = {'-Y': 0, '+Y': 180, '+X': 90, '-X': -90}
    xf = T(cx, cy, cz) @ R('Z', rot_map[facing_axis])
    # 发光窗纸背板 (局部 -Y 为朝外)
    mb.add(box((width - 0.12, 0.06, height - 0.12), (0, 0.02, 0)), glow_mat, smooth=False, xf=xf)
    # 外框
    ft = 0.09
    mb.add(box((width + 0.08, depth, ft), (0, -0.02, height * 0.5)), frame_mat, smooth=False, xf=xf)
    mb.add(box((width + 0.08, depth, ft), (0, -0.02, -height * 0.5)), frame_mat, smooth=False, xf=xf)
    for sx in (-1, 1):
        mb.add(box((ft, depth, height), (sx * (width * 0.5), -0.02, 0)), frame_mat, smooth=False, xf=xf)
    # 窗台挑板
    if sill:
        mb.add(box((width + 0.22, depth + 0.10, 0.08), (0, -0.05, -height * 0.5 - 0.05)),
               frame_mat, smooth=False, xf=xf)
    # 细木格栅条
    bar = 0.036
    for i in range(1, cols):
        u = -0.5 + i / cols
        mb.add(box((bar, 0.06, height - 0.08), (u * width, -0.03, 0)), frame_mat, smooth=False, xf=xf)
    for j in range(1, rows):
        v = -0.5 + j / rows
        mb.add(box((width - 0.08, 0.06, bar), (0, -0.03, v * height)), frame_mat, smooth=False, xf=xf)


def add_chiwen(mb, pos, dir_x, scale=1.0, mat="metal_gold_bright"):
    """正脊两端翘尾鸱吻饰件 (dir_x = +1 向 +X 端外翘, -1 向 -X 端外翘)。"""
    px, py, pz = pos
    pts = [
        Vector((px, py, pz)),
        Vector((px + dir_x * 0.08 * scale, py, pz + 0.28 * scale)),
        Vector((px + dir_x * 0.24 * scale, py, pz + 0.54 * scale)),
        Vector((px + dir_x * 0.10 * scale, py, pz + 0.72 * scale)),
        Vector((px - dir_x * 0.10 * scale, py, pz + 0.62 * scale)),
    ]
    rads = [
        (0.16 * scale, 0.14 * scale),
        (0.15 * scale, 0.13 * scale),
        (0.12 * scale, 0.10 * scale),
        (0.08 * scale, 0.07 * scale),
        (0.03 * scale, 0.03 * scale),
    ]
    mb.add(sweep(pts, rads, seg=4, smooth_sub=0), mat, smooth=False)


def add_roof_tile_ribs(mb, z0, height, hx, hy, lift, ext, count_x=7, count_y=4,
                       s_top=0.10, rib_r=0.035, mat="roof_teal", cx=0.0, cy=0.0):
    """在四坡屋面上添加纵向筒瓦棱脊条, 增强国风屋顶的赛璐璐光影层次。"""
    def roof_pt(side, u, t):
        # side: 0=-Y, 1=+Y, 2=-X, 3=+X
        d = t * hy * (1.0 - s_top)
        ax, ay = hx - d, hy - d
        if side == 0:
            p = Vector((lerp(-ax, ax, u), -ay))
        elif side == 1:
            p = Vector((lerp(-ax, ax, u), ay))
        elif side == 2:
            p = Vector((-ax, lerp(-ay, ay, u)))
        else:
            p = Vector((ax, lerp(-ay, ay, u)))
        w = (1.0 - 2.0 * min(u, 1.0 - u)) ** 2
        f = (1.0 - t) ** 2.5
        dirv = p.normalized() if p.length > 1e-6 else Vector((0, 0))
        p = p + dirv * ext * w * f
        z = z0 + height * (t ** 1.6) + lift * w * f + rib_r * 0.45
        return Vector((cx + p.x, cy + p.y, z))

    for side, cnt in ((0, count_x), (1, count_x), (2, count_y), (3, count_y)):
        for i in range(1, cnt):
            u = i / cnt
            pts = [roof_pt(side, u, t) for t in (0.02, 0.48, 0.96)]
            mb.add(sweep(pts, [rib_r, rib_r * 0.88, rib_r * 0.72], seg=3, cap0=False, cap1=False),
                   mat, smooth=False)


def lotus_petal_geo(length, width, cup=0.22, curl=0.10, thick=0.028):
    """单瓣立体莲瓣 (基部在原点, 沿 +Y 伸展, 向 +Z 微卷杯状, 闭合 3D 网格)。"""
    stations = [
        (0.00, 0.28, 0.00, 0.85),
        (0.28, 0.88, cup * 0.25, 1.00),
        (0.60, 1.00, cup * 0.68, 0.90),
        (0.84, 0.58, cup * 0.95 + curl * 0.4, 0.62),
        (1.00, 0.00, cup + curl, 0.00),
    ]
    g = Geo()
    ring_starts = []
    for t, wf, zoff, tf in stations:
        y = t * length
        hw = width * 0.5 * wf
        ht = thick * 0.5 * tf
        if wf < 1e-5:
            ring_starts.append(len(g.verts))
            g.verts.append(Vector((0.0, y, zoff)))
        else:
            ring_starts.append(len(g.verts))
            cup_dip = ht * 0.35
            g.verts.append(Vector((hw, y, zoff + cup_dip)))
            g.verts.append(Vector((0.0, y, zoff - ht)))
            g.verts.append(Vector((-hw, y, zoff + cup_dip)))
            g.verts.append(Vector((0.0, y, zoff + ht * 0.65)))

    for j in range(len(stations) - 1):
        a = ring_starts[j]
        b = ring_starts[j + 1]
        is_tip = (j == len(stations) - 2)
        for k in range(4):
            k1 = (k + 1) % 4
            if is_tip:
                g.faces.append((a + k, a + k1, b))
            else:
                g.faces.append((a + k, a + k1, b + k1, b + k))
            g.tags.append("petal")
    g.faces.append((0, 3, 2, 1))
    g.tags.append("base")
    return g


def lance_leaf_geo(length, width, thick=0.018, droop=0.14):
    """超轻量立体披针形竹叶 (6 顶点 8 三角面闭合棱叶, 100% 法线朝外, 极省面)。"""
    hw = width * 0.5
    ht = thick * 0.5
    ym = length * 0.36
    zm = droop * 0.16
    verts = [
        Vector((0.0, 0.0, 0.0)),           # 0: 叶柄根
        Vector((hw, ym, zm)),              # 1: 右缘
        Vector((0.0, ym, zm - ht)),        # 2: 下脊
        Vector((-hw, ym, zm)),             # 3: 左缘
        Vector((0.0, ym, zm + ht)),        # 4: 上脊
        Vector((0.0, length, -droop)),     # 5: 垂尖
    ]
    faces = [
        (0, 2, 1), (0, 3, 2), (0, 4, 3), (0, 1, 4),
        (1, 2, 5), (2, 3, 5), (3, 4, 5), (4, 1, 5),
    ]
    return Geo(verts, faces, ["leaf"] * 8)


def notched_lotus_pad_geo(radius, thick=0.032, notch_deg=26.0, seg=18, cup=0.045, wave=0.018, seed=1):
    """带缺口的立体圆荷叶 (闭合实体, 边缘略上翘并带波浪起伏)。"""
    notch_rad = math.radians(notch_deg)
    a_start = notch_rad * 0.5
    a_end = 2.0 * math.pi - notch_rad * 0.5
    pts_top = [Vector((0.0, 0.0, thick * 0.35))]
    pts_bot = [Vector((0.0, 0.0, -thick * 0.50))]
    for i in range(seg + 1):
        u = i / seg
        a = lerp(a_start, a_end, u)
        edge_r = radius * (1.0 + 0.05 * math.sin(a * 5.0 + seed * 1.7))
        dz = cup + wave * math.sin(a * 6.0 + seed * 2.3)
        # 缺口两侧稍收敛回中心
        if i == 0 or i == seg:
            edge_r *= 0.96
            dz *= 0.7
        x, y = edge_r * math.cos(a), edge_r * math.sin(a)
        pts_top.append(Vector((x, y, dz + thick * 0.5)))
        pts_bot.append(Vector((x, y, dz - thick * 0.5)))

    g = Geo()
    n = len(pts_top)  # 0=中心, 1..seg+1=外缘
    g.verts.extend(pts_top)
    g.verts.extend(pts_bot)
    # 顶面扇形 (CCW -> +Z)
    for i in range(1, n - 1):
        g.faces.append((0, i, i + 1))
        g.tags.append("top")
    # 底面扇形 (CW -> -Z)
    for i in range(1, n - 1):
        g.faces.append((n, n + i + 1, n + i))
        g.tags.append("bottom")
    # 外缘侧壁
    for i in range(1, n - 1):
        g.faces.append((i, n + i, n + i + 1, i + 1))
        g.tags.append("rim")
    # 缺口两条径向封边
    # 缺口第一边: center(0) -> edge(1): top(0)->top(1)->bot(1)->bot(0) -> (t1-t0)x(b0-t0) = (+rad)x(-Z) = 朝向缺口内侧!
    # 仔细验证: t0=(0,0,t), t1=(r,0,t), b1=(r,0,-t), b0=(0,0,-t)
    # (0, 1, n+1, n): e1=(+r,0,0), e2=(0,0,-2t) => e1 x e2 = (0, +2rt, 0) = 朝 +Y (进叶片内!), 所以要反转!
    g.faces.append((0, n, n + 1, 1))
    g.tags.append("rim")
    # 缺口另一边: center(0) -> edge(n-1)
    last = n - 1
    g.faces.append((0, last, n + last, n))
    g.tags.append("rim")
    return g


# =============================================================================
# 1. hall_grand — 宗门主殿 / 仙宫大殿 (~16m W x 12m D x 13m H)
# =============================================================================
def asset_hall_grand():
    mb = MB("hall_grand")

    # --- 1. 双层须弥座石阶台基 (z = 0.0 .. 1.65m) ---
    # 下层台基: 14.4m x 10.2m x 0.85m
    mb.add(box((14.6, 10.4, 0.26), (0.0, 0.0, 0.13)), "stone_dark", smooth=False)
    mb.add(box((14.2, 10.0, 0.44), (0.0, 0.0, 0.48)), "stone_grey", smooth=False)
    mb.add(box((14.5, 10.3, 0.16), (0.0, 0.0, 0.78)), "stone_light", smooth=False)
    # 上层汉白玉主台: 13.0m x 8.8m x 0.80m
    mb.add(box((13.1, 8.9, 0.18), (0.0, 0.0, 0.95)), "stone_grey", smooth=False)
    mb.add(box((12.7, 8.5, 0.42), (0.0, 0.0, 1.25)), "stone_dark", smooth=False)
    mb.add(box((13.2, 9.0, 0.20), (0.0, 0.0, 1.55)), "stone_light", smooth=False)

    # 正面中央御阶 (-Y) + 丹陛雕石 + 阶梯护栏
    stair_w = 3.80
    n_steps = 7
    for s in range(n_steps):
        z_top = (s + 1) * (1.65 / n_steps)
        depth = 0.34
        y_c = -4.50 - (n_steps - 1 - s) * depth - depth * 0.5
        mb.add(box((stair_w, depth + 0.04, z_top), (0.0, y_c, z_top * 0.5)),
               "stone_light" if s % 2 == 0 else "stone_grey", smooth=False)
    # 中央丹陛斜雕石板 (云纹金边御道)
    ramp_len = n_steps * 0.34 + 0.20
    ramp_ang = math.degrees(math.atan2(1.56, ramp_len))
    ramp_xf = T(0.0, -4.50 - ramp_len * 0.5, 0.84) @ R('X', ramp_ang)
    mb.add(box((1.16, ramp_len, 0.16), (0, 0, 0)), "jade_marble", smooth=False, xf=ramp_xf)
    mb.add(box((0.92, ramp_len - 0.14, 0.06), (0, 0, 0.08)), "metal_gold_dark", smooth=False, xf=ramp_xf)
    # 御阶两侧斜护栏与莲花望柱
    for sx in (-1, 1):
        bx = sx * (stair_w * 0.5 + 0.16)
        bal_xf = T(bx, -4.50 - ramp_len * 0.5, 1.15) @ R('X', ramp_ang)
        mb.add(box((0.26, ramp_len + 0.25, 0.52), (0, 0, 0)), "stone_light", smooth=False, xf=bal_xf)
        mb.add(box((0.30, ramp_len + 0.28, 0.10), (0, 0, 0.28)), "jade_marble", smooth=False, xf=bal_xf)
        # 底部与顶部望柱
        for py, pz in ((-4.50 - ramp_len - 0.10, 0.0), (-4.50, 1.65)):
            h_post = 1.15 if pz < 0.5 else 0.92
            mb.add(box((0.32, 0.32, h_post), (bx, py, pz + h_post * 0.5)), "stone_light", smooth=False)
            mb.add(loft([(pz + h_post, 0.16, 0.16, bx, py),
                         (pz + h_post + 0.16, 0.18, 0.18, bx, py),
                         (pz + h_post + 0.30, 0.05, 0.05, bx, py)], seg=6), "jade_marble")

    # 背面次级石阶 (+Y, 保证 360° 宏伟完整)
    for s in range(3):
        z_top = (s + 1) * (1.65 / 3)
        y_c = 4.50 + (2 - s) * 0.42 + 0.21
        mb.add(box((2.60, 0.44, z_top), (0.0, y_c, z_top * 0.5)), "stone_grey", smooth=False)

    # 平台四周石栏杆 + 望柱
    rail_z = 1.65
    for sx in (-1, 1):
        mb.add(box((4.35, 0.18, 0.56), (sx * 4.22, -4.38, rail_z + 0.30)), "stone_light", smooth=False)
        mb.add(box((4.42, 0.24, 0.10), (sx * 4.22, -4.38, rail_z + 0.62)), "jade_marble", smooth=False)
        mb.add(box((4.95, 0.18, 0.56), (sx * 3.92, 4.38, rail_z + 0.30)), "stone_light", smooth=False)
        mb.add(box((5.02, 0.24, 0.10), (sx * 3.92, 4.38, rail_z + 0.62)), "jade_marble", smooth=False)
        mb.add(box((0.18, 8.76, 0.56), (sx * 6.42, 0.0, rail_z + 0.30)), "stone_light", smooth=False)
        mb.add(box((0.24, 8.86, 0.10), (sx * 6.42, 0.0, rail_z + 0.62)), "jade_marble", smooth=False)
        for py in (-4.38, 0.0, 4.38):
            mb.add(box((0.28, 0.28, 0.86), (sx * 6.42, py, rail_z + 0.43)), "stone_light", smooth=False)
            mb.add(loft([(rail_z + 0.86, 0.14, 0.14, sx * 6.42, py),
                         (rail_z + 1.06, 0.04, 0.04, sx * 6.42, py)], seg=4), "jade_marble", smooth=False)
        for py in (-4.38, 4.38):
            mb.add(box((0.26, 0.26, 0.84), (sx * 4.25, py, rail_z + 0.42)), "stone_light", smooth=False)
            mb.add(loft([(rail_z + 0.84, 0.13, 0.13, sx * 4.25, py),
                         (rail_z + 1.04, 0.04, 0.04, sx * 4.25, py)], seg=4), "jade_marble", smooth=False)

    # --- 2. 一层殿身与八根朱红大柱 (z = 1.65 .. 6.45m) ---
    pillar_xs = (-5.30, -2.05, 2.05, 5.30)
    for px in pillar_xs:
        for py in (-3.65, 3.65):
            mb.add(loft([(1.65, 0.44, 0.44, px, py),
                         (1.96, 0.34, 0.34, px, py)], seg=6), "stone_grey", smooth=False)
            mb.add(cylinder(0.27, 1.94, 6.20, seg=8, cx=px, cy=py), "pillar_red")
            for gz in (2.06, 5.95):
                mb.add(cylinder(0.30, gz - 0.06, gz + 0.06, seg=6, cx=px, cy=py), "metal_gold_bright", smooth=False)

    # 殿身围墙 (宽 10.6m x 深 5.5m)
    mb.add(box((10.6, 5.4, 0.85), (0.0, 0.0, 2.075)), "stone_dark", smooth=False)
    mb.add(box((10.4, 5.2, 3.55), (0.0, 0.0, 4.25)), "plaster_ivory", smooth=False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.add(box((0.36, 0.36, 4.55), (sx * 5.20, sy * 2.60, 3.92)), "timber_dark", smooth=False)
        mb.add(box((0.30, 5.30, 0.24), (sx * 5.22, 0.0, 5.80)), "beam_teal", smooth=False)
    for sy in (-1, 1):
        mb.add(box((11.1, 0.36, 0.42), (0.0, sy * 3.65, 5.82)), "beam_teal", smooth=False)
        mb.add(box((11.2, 0.40, 0.14), (0.0, sy * 3.65, 5.54)), "metal_gold_bright", smooth=False)
        mb.add(box((11.0, 0.32, 0.34), (0.0, sy * 3.65, 6.18)), "beam_blue", smooth=False)
    for sx in (-1, 1):
        mb.add(box((0.36, 7.65, 0.42), (sx * 5.30, 0.0, 5.82)), "beam_teal", smooth=False)
        mb.add(box((0.32, 7.55, 0.34), (sx * 5.30, 0.0, 6.18)), "beam_blue", smooth=False)

    # 雄伟暗木雕花双扇殿门 (-Y) + 鎏金门钉与铺首衔环
    mb.add(box((3.20, 0.32, 3.55), (0.0, -2.65, 3.42)), "timber_dark", smooth=False)
    mb.add(box((3.45, 0.38, 0.26), (0.0, -2.68, 5.22)), "wood_red", smooth=False)
    for sx in (-1, 1):
        mb.add(box((1.36, 0.14, 3.24), (sx * 0.72, -2.76, 3.30)), "timber_dark", smooth=False)
        mb.add(box((1.02, 0.10, 1.15), (sx * 0.72, -2.82, 4.10)), "wood_red", smooth=False)
        mb.add(box((1.02, 0.10, 0.95), (sx * 0.72, -2.82, 2.55)), "wood_red", smooth=False)
        mb.add(disc_shape(0.15, 0.15, seg=6, thick=0.05), "metal_gold_bright", smooth=False,
               xf=frame_matrix((sx * 0.28, -2.86, 3.35), (0, -1, 0)))
        kn = torus(0.13, 0.028, seg=8, rseg=4)
        kn.transform(T(sx * 0.28, -2.90, 3.22) @ R('X', 90))
        mb.add(kn, "metal_gold_bright")
        for row_z in (2.42, 3.92, 4.38):
            for dx in (-0.28, 0.28):
                mb.add(box((0.068, 0.05, 0.068), (sx * 0.72 + dx, -2.87, row_z)),
                       "metal_gold_bright", smooth=False)

    # 殿身四周温暖发光木格窗
    for sx in (-1, 1):
        add_lattice_window(mb, (sx * 3.55, -2.64, 3.90), '-Y', 1.75, 2.20,
                           frame_mat="timber_dark", glow_mat="glow_gold", cols=2, rows=2)
        add_lattice_window(mb, (sx * 3.30, 2.64, 3.90), '+Y', 1.75, 2.10,
                           frame_mat="timber_dark", glow_mat="glow_gold", cols=2, rows=1, sill=False)
        add_lattice_window(mb, (sx * 5.24, 0.0, 3.90), '+X' if sx > 0 else '-X', 2.85, 2.10,
                           frame_mat="timber_dark", glow_mat="glow_gold", cols=2, rows=2, sill=False)
    add_lattice_window(mb, (0.0, 2.64, 3.90), '+Y', 2.40, 2.35,
                       frame_mat="timber_dark", glow_mat="glow_gold", cols=2, rows=1, sill=False)

    # 华丽前檐大殿金匾额
    plaque_xf = T(0.0, -3.82, 5.72) @ R('X', -10)
    mb.add(box((2.95, 0.16, 1.25), (0, 0, 0)), "metal_gold_bright", smooth=False, xf=plaque_xf)
    mb.add(box((2.58, 0.12, 0.92), (0, -0.06, 0)), "plaque", smooth=False, xf=plaque_xf)
    mb.add(torus(0.28, 0.035, seg=8, rseg=4), "metal_gold_bright", xf=plaque_xf @ T(0, -0.14, 0) @ R('X', 90))
    mb.add(disc_shape(0.14, 0.14, seg=6, thick=0.04), "glow_gold", smooth=False,
           xf=plaque_xf @ frame_matrix((0, -0.13, 0), (0, -1, 0)))

    # 一层斗拱带 (前后檐各 5 组, 左右檐各 3 组)
    for i in range(5):
        bx = lerp(-4.8, 4.8, i / 4.0)
        for sy in (-1, 1):
            mb.add(box((0.36, 0.65, 0.24), (bx, sy * 3.72, 6.42)),
                   "metal_gold_bright" if i % 2 == 0 else "beam_teal", smooth=False)
    for i in range(3):
        by = lerp(-2.2, 2.2, i / 2.0)
        for sx in (-1, 1):
            mb.add(box((0.62, 0.34, 0.22), (sx * 5.38, by, 6.40)),
                   "beam_teal" if i % 2 == 0 else "metal_gold_bright", smooth=False)

    # 前廊悬挂两盏仙宫红金宫灯
    for sx in (-1, 1):
        add_hanging_lantern(mb, (sx * 3.65, -3.72, 5.50), r=0.28, h=0.56, cord_len=0.32,
                            body_mat="glow_gold", frame_mat="cinnabar", accent_mat="metal_gold_bright")

    # --- 3. 下层飞檐琉璃瓦大屋顶 (z = 6.45 .. 8.55m, 外扩至 ~16m x 12m) ---
    roof_mats = {
        "tile": "jade_tile",
        "under": "roof_under",
        "fascia": "beam_teal",
        "ridge": "metal_gold_bright",
    }
    build_roof(mb, "rect", 6.45, 1.95, hx=7.25, hy=5.25, lift=0.82, ext=0.68, thick=0.22,
               side_div=3, nrings=3, s_top=0.30, ridge_r=0.13, mats=roof_mats, curl=1.25)
    add_roof_tile_ribs(mb, 6.45, 1.95, hx=7.25, hy=5.25, lift=0.82, ext=0.68,
                       count_x=5, count_y=3, s_top=0.30, rib_r=0.044, mat="roof_teal")

    for sx in (-1, 1):
        for sy in (-1, 1):
            cx_e = sx * (7.25 + 0.56)
            cy_e = sy * (5.25 + 0.56)
            mb.add(box((0.18, 0.18, 0.24), (cx_e, cy_e, 7.62)), "metal_gold_bright", smooth=False)

    # --- 4. 二层重檐明楼 (z = 8.15 .. 10.15m, 8.6m x 5.0m) ---
    mb.add(box((8.60, 5.00, 1.95), (0.0, 0.0, 9.10)), "pillar_red", smooth=False)
    mb.add(box((8.85, 5.25, 0.34), (0.0, 0.0, 9.95)), "beam_teal", smooth=False)
    mb.add(box((8.95, 5.35, 0.14), (0.0, 0.0, 9.72)), "metal_gold_bright", smooth=False)
    for sx in (-2.75, 0.0, 2.75):
        for sy in (-1, 1):
            add_lattice_window(mb, (sx, sy * 2.52, 8.95), '-Y' if sy < 0 else '+Y', 1.65, 1.05,
                               depth=0.12, frame_mat="timber_dark", glow_mat="glow_gold",
                               cols=1, rows=1, sill=False)
    for sx in (-1, 1):
        add_lattice_window(mb, (sx * 4.32, 0.0, 8.95), '+X' if sx > 0 else '-X', 2.40, 1.05,
                           depth=0.12, frame_mat="timber_dark", glow_mat="glow_gold",
                           cols=2, rows=1, sill=False)
    for i in range(3):
        bx = lerp(-3.4, 3.4, i / 2.0)
        for sy in (-1, 1):
            mb.add(box((0.30, 0.52, 0.18), (bx, sy * 2.66, 10.16)),
                   "metal_gold_bright" if i % 2 == 0 else "beam_teal", smooth=False)

    # --- 5. 上层重檐主屋顶 + 鎏金正脊鸱吻与宝顶 (z = 10.15 .. 13.10m) ---
    roof_mats_top = {
        "tile": "jade_tile",
        "under": "roof_under",
        "fascia": "metal_gold_dark",
        "ridge": "metal_gold_bright",
    }
    z_top = build_roof(mb, "rect", 10.15, 2.25, hx=5.85, hy=3.85, lift=0.85, ext=0.65, thick=0.20,
                       side_div=3, nrings=3, s_top=0.08, ridge_r=0.14, mats=roof_mats_top, curl=1.35)
    add_roof_tile_ribs(mb, 10.15, 2.25, hx=5.85, hy=3.85, lift=0.85, ext=0.65,
                       count_x=4, count_y=2, s_top=0.08, rib_r=0.042, mat="roof_teal")

    L_ridge = 5.85 - 3.85 * (1.0 - 0.08)
    for sx in (-1, 1):
        add_chiwen(mb, (sx * (L_ridge + 0.12), 0.0, z_top + 0.12), sx, scale=1.12, mat="metal_gold_bright")
    mb.add(loft([
        (z_top + 0.04, 0.36, 0.28),
        (z_top + 0.26, 0.44, 0.34),
        (z_top + 0.52, 0.26, 0.24),
        (z_top + 0.78, 0.05, 0.05),
    ], seg=6, cap_top=0.10), "metal_gold_bright", smooth=False)
    mb.add(uvsphere(0.18, 6, 4), "glow_gold", xf=T(0.0, 0.0, z_top + 0.52))

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 2. courtyard_house — 青瓦白墙仙侠民居 / 客栈商铺 (~8.5m W x 6.5m D x 6.2m H)
# =============================================================================
def asset_courtyard_house():
    mb = MB("courtyard_house")

    # --- 1. 青石阶台地基 (z = 0.0 .. 0.54m) ---
    mb.add(box((7.30, 5.45, 0.38), (0.0, 0.10, 0.19)), "stone_grey", smooth=False)
    mb.add(box((7.46, 5.60, 0.16), (0.0, 0.10, 0.46)), "stone_light", smooth=False)
    # 正门三步青石台阶 (-Y)
    for i in range(3):
        h = (i + 1) * 0.17
        yc = -2.70 - (2 - i) * 0.24 - 0.12
        mb.add(box((2.10, 0.28, h), (0.0, yc, h * 0.5)), "stone_light", smooth=False)

    # --- 2. 粉墙主体与深木构架 (z = 0.54 .. 3.72m) ---
    yc_body = 0.75
    mb.add(box((6.82, 3.82, 0.58), (0.0, yc_body, 0.83)), "stone_dark", smooth=False)
    mb.add(box((6.70, 3.72, 2.55), (0.0, yc_body, 2.38)), "plaster_ivory", smooth=False)

    # 暗木立柱框架 + 横枋腰线
    wall_xs = (-3.36, -1.20, 1.20, 3.36)
    for wx in wall_xs:
        for wy in (-1.12, 2.62):
            mb.add(box((0.20, 0.20, 3.16), (wx, wy, 2.12)), "timber_dark", smooth=False)
    for sx in (-1, 1):
        mb.add(box((0.20, 0.20, 3.16), (sx * 3.36, yc_body, 2.12)), "timber_dark", smooth=False)
        mb.add(box((0.22, 3.88, 0.18), (sx * 3.38, yc_body, 3.55)), "timber_dark", smooth=False)
        mb.add(box((0.18, 3.84, 0.12), (sx * 3.38, yc_body, 1.16)), "timber_dark", smooth=False)
    for wy in (-1.14, 2.64):
        mb.add(box((6.92, 0.22, 0.20), (0.0, wy, 3.55)), "timber_dark", smooth=False)
        mb.add(box((6.86, 0.16, 0.12), (0.0, wy, 1.16)), "timber_dark", smooth=False)

    # --- 3. 前廊木柱、美人靠栏杆与雕花店门 ---
    porch_y = -2.42
    for px in (-3.32, -1.12, 1.12, 3.32):
        mb.add(loft([(0.54, 0.22, 0.22, px, porch_y),
                     (0.72, 0.17, 0.17, px, porch_y)], seg=8), "stone_grey", smooth=False)
        mb.add(cylinder(0.135, 0.70, 3.60, seg=8, cx=px, cy=porch_y), "timber_dark")
        mb.add(box((0.46, 0.12, 0.20), (px, porch_y, 3.30)), "timber_warm", smooth=False)
    mb.add(box((6.90, 0.24, 0.24), (0.0, porch_y, 3.52)), "timber_dark", smooth=False)
    mb.add(box((6.76, 0.12, 0.10), (0.0, porch_y, 3.16)), "timber_warm", smooth=False)
    for sx in (-1, 1):
        mb.add(box((0.20, 1.50, 0.22), (sx * 3.32, -1.78, 3.52)), "timber_dark", smooth=False)
        mb.add(box((2.06, 0.32, 0.08), (sx * 2.22, porch_y + 0.08, 1.02)), "timber_warm", smooth=False)
        mb.add(box((2.06, 0.10, 0.50), (sx * 2.22, porch_y, 1.32)), "timber_dark", smooth=False)
        for u in (-0.65, 0.0, 0.65):
            mb.add(box((0.08, 0.08, 0.50), (sx * 2.22 + u, porch_y, 0.78)), "timber_dark", smooth=False)

    # 双扇雕花木门 (-Y) + 客栈/民居匾额
    mb.add(box((1.95, 0.18, 2.38), (0.0, -1.16, 1.74)), "timber_dark", smooth=False)
    for sx in (-1, 1):
        mb.add(box((0.78, 0.12, 2.12), (sx * 0.44, -1.21, 1.66)), "timber_warm", smooth=False)
        mb.add(box((0.56, 0.08, 0.76), (sx * 0.44, -1.25, 2.12)), "timber_dark", smooth=False)
        mb.add(uvsphere(0.055, 6, 4), "metal_bronze", xf=T(sx * 0.16, -1.28, 1.64))
    mb.add(box((1.66, 0.10, 0.56), (0.0, porch_y - 0.14, 3.16)), "metal_gold_dark", smooth=False)
    mb.add(box((1.46, 0.08, 0.40), (0.0, porch_y - 0.18, 3.16)), "timber_dark", smooth=False)

    # --- 4. 暖光雕花木格窗 (前2 + 后2 + 左1 + 右1) ---
    for sx in (-1, 1):
        add_lattice_window(mb, (sx * 2.28, -1.16, 2.25), '-Y', 1.48, 1.32,
                           frame_mat="timber_dark", glow_mat="glow_amber", cols=3, rows=3)
        add_lattice_window(mb, (sx * 2.10, 2.64, 2.25), '+Y', 1.45, 1.25,
                           frame_mat="timber_dark", glow_mat="glow_amber", cols=3, rows=3)
        add_lattice_window(mb, (sx * 3.38, yc_body, 2.28), '+X' if sx > 0 else '-X', 1.55, 1.28,
                           frame_mat="timber_dark", glow_mat="glow_amber", cols=3, rows=3)

    # --- 5. 檐下悬挂两盏大红宫灯 (glow_red / cinnabar) ---
    for sx in (-1, 1):
        add_hanging_lantern(mb, (sx * 1.38, porch_y - 0.12, 3.44), r=0.22, h=0.44, cord_len=0.22,
                            body_mat="glow_red", frame_mat="cinnabar", accent_mat="metal_gold_bright")

    # 阶边青瓷酒缸
    mb.add(loft([(0.54, 0.24, 0.24, -2.90, -1.85),
                 (0.84, 0.32, 0.32, -2.90, -1.85),
                 (1.06, 0.18, 0.18, -2.90, -1.85),
                 (1.14, 0.22, 0.22, -2.90, -1.85)], seg=8), "porcelain_jade")
    mb.add(loft([(1.12, 0.21, 0.21, -2.90, -1.85),
                 (1.22, 0.15, 0.15, -2.90, -1.85)], seg=8), "cinnabar")

    # --- 6. 江南曲坡青瓦飞檐庑殿顶 (z = 3.56 .. 6.18m, 外展 ~8.5m x 6.5m) ---
    slate_mats = {
        "tile": "roof_slate",
        "under": "timber_warm",
        "fascia": "timber_dark",
        "ridge": "roof_ridge",
    }
    z_top = build_roof(mb, "rect", 3.56, 2.15, hx=3.80, hy=2.82, cx=0.0, cy=0.10,
                       lift=0.46, ext=0.32, thick=0.14, side_div=4, nrings=4,
                       s_top=0.10, ridge_r=0.09, mats=slate_mats, curl=1.15)
    add_roof_tile_ribs(mb, 3.56, 2.15, hx=3.80, hy=2.82, lift=0.46, ext=0.32,
                       count_x=7, count_y=4, s_top=0.10, rib_r=0.026, mat="roof_ridge", cx=0.0, cy=0.10)
    L_r = 3.80 - 2.82 * 0.90
    for sx in (-1, 1):
        add_chiwen(mb, (sx * (L_r + 0.06), 0.10, z_top + 0.08), sx, scale=0.60, mat="roof_ridge")
    mb.add(loft([(z_top + 0.05, 0.16, 0.14, 0.0, 0.10),
                 (z_top + 0.24, 0.18, 0.16, 0.0, 0.10),
                 (z_top + 0.38, 0.04, 0.04, 0.0, 0.10)], seg=6), "stone_light")

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 3. stone_wall_arch — 青石庭院围墙与雕花照壁 (~9.0m W x 1.0m T x 3.4m H)
# =============================================================================
def asset_stone_wall_arch():
    mb = MB("stone_wall_arch")

    # --- 1. 阶梯式青石墙基 (z = 0.0 .. 0.64m) ---
    mb.add(box((8.90, 0.92, 0.24), (0.0, 0.0, 0.12)), "stone_dark", smooth=False)
    mb.add(box((8.65, 0.78, 0.26), (0.0, 0.0, 0.37)), "stone_grey", smooth=False)
    mb.add(box((8.78, 0.86, 0.14), (0.0, 0.0, 0.57)), "stone_light", smooth=False)

    # --- 2. 照壁墙体 (x = -3.85 .. +3.85, z = 0.64 .. 2.74m) ---
    # 外白粉墙 + 石质线脚边框
    mb.add(box((7.70, 0.52, 2.08), (0.0, 0.0, 1.68)), "plaster_ivory", smooth=False)
    # 中央影壁框与两侧副壁框 (双面雕刻, 360° 皆美)
    for sy in (-1, 1):
        # 中央浮雕壁框 (2.6m x 1.72m)
        mb.add(box((2.76, 0.08, 0.14), (0.0, sy * 0.28, 2.50)), "stone_light", smooth=False)
        mb.add(box((2.76, 0.08, 0.14), (0.0, sy * 0.28, 0.86)), "stone_light", smooth=False)
        for sx in (-1, 1):
            mb.add(box((0.14, 0.08, 1.74), (sx * 1.32, sy * 0.28, 1.68)), "stone_light", smooth=False)
        # 暖玉浮雕底板
        mb.add(box((2.46, 0.05, 1.48), (0.0, sy * 0.27, 1.68)), "plaster_warm", smooth=False)
        # 圆形玉质浮雕盘 + 鎏金徽章环
        med_xf = frame_matrix((0.0, sy * 0.30, 1.68), (0, sy, 0))
        mb.add(disc_shape(0.62, 0.62, seg=18, thick=0.05), "jade_marble_shade", smooth=False, xf=med_xf)
        ring_out = torus(0.60, 0.048, seg=24, rseg=5)
        ring_out.transform(T(0.0, sy * 0.34, 1.68) @ R('X', 90))
        mb.add(ring_out, "metal_gold_bright")
        ring_in = torus(0.36, 0.028, seg=18, rseg=4)
        ring_in.transform(T(0.0, sy * 0.35, 1.68) @ R('X', 90))
        mb.add(ring_in, "metal_gold_dark")
        # 徽章中央四方祥云纹与莲花浮雕
        mb.add(disc_shape(0.18, 0.18, seg=8, thick=0.05), "metal_gold_bright", smooth=False,
               xf=frame_matrix((0.0, sy * 0.33, 1.68), (0, sy, 0)))
        for k in range(8):
            a = k * math.pi * 0.25
            px = 0.48 * math.cos(a)
            pz = 1.68 + 0.48 * math.sin(a)
            b = box((0.14, 0.06, 0.06), (0, 0, 0))
            b.transform(T(px, sy * 0.35, pz) @ R('Y', -math.degrees(a)))
            mb.add(b, "metal_gold_bright" if k % 2 == 0 else "jade_marble", smooth=False)

        # 两侧八角/菱形雕花漏窗装饰 (x = ±2.62m)
        for sx in (-1, 1):
            wx = sx * 2.62
            # 八角青石窗框
            oct_r = torus(0.56, 0.065, seg=8, rseg=4)
            oct_r.transform(T(wx, sy * 0.28, 1.68) @ R('X', 90) @ R('Z', 22.5))
            mb.add(oct_r, "stone_grey", smooth=False)
            # 内部深色衬底与冰裂/十字木石格栅
            mb.add(disc_shape(0.50, 0.50, seg=8, thick=0.04, tilt=22.5), "stone_dark", smooth=False,
                   xf=frame_matrix((wx, sy * 0.26, 1.68), (0, sy, 0)))
            for rot_d in (0, 90, 45, -45):
                bar = box((0.94 if rot_d in (0, 90) else 0.62, 0.05, 0.055), (0, 0, 0))
                bar.transform(T(wx, sy * 0.30, 1.68) @ R('Y', rot_d))
                mb.add(bar, "stone_light", smooth=False)
            mb.add(disc_shape(0.14, 0.14, seg=8, thick=0.05), "jade_marble", smooth=False,
                   xf=frame_matrix((wx, sy * 0.31, 1.68), (0, sy, 0)))

    # --- 3. 两侧青石望柱端柱 + 莲花宝顶 (x = ±4.16m, z = 0 .. 3.42m) ---
    for sx in (-1, 1):
        px = sx * 4.16
        # 阶梯柱基
        mb.add(box((0.86, 0.96, 0.30), (px, 0.0, 0.15)), "stone_dark", smooth=False)
        mb.add(box((0.76, 0.86, 0.36), (px, 0.0, 0.48)), "stone_grey", smooth=False)
        # 柱身与凹槽线脚
        mb.add(box((0.66, 0.72, 2.08), (px, 0.0, 1.70)), "stone_light", smooth=False)
        for sy in (-1, 1):
            mb.add(box((0.40, 0.06, 1.56), (px, sy * 0.37, 1.70)), "stone_grey", smooth=False)
        mb.add(box((0.06, 0.44, 1.56), (px + sx * 0.34, 0.0, 1.70)), "stone_grey", smooth=False)
        # 柱帽檐盘
        mb.add(box((0.82, 0.88, 0.14), (px, 0.0, 2.80)), "stone_grey", smooth=False)
        mb.add(box((0.92, 0.96, 0.12), (px, 0.0, 2.93)), "stone_light", smooth=False)
        # 雕花莲瓣宝顶 (z = 2.99 .. 3.44m)
        mb.add(loft([(2.99, 0.28, 0.28, px, 0.0),
                     (3.10, 0.32, 0.32, px, 0.0),
                     (3.16, 0.20, 0.20, px, 0.0)], seg=8), "metal_gold_dark", smooth=False)
        mb.add(loft([(3.14, 0.18, 0.18, px, 0.0),
                     (3.26, 0.24, 0.24, px, 0.0),
                     (3.38, 0.12, 0.12, px, 0.0),
                     (3.45, 0.02, 0.02, px, 0.0)], seg=8, smooth_sub=1), "jade_marble")
        # 四向小莲瓣围托
        for k in range(6):
            a = k * math.pi / 3.0
            pet = lotus_petal_geo(0.24, 0.15, cup=0.06, curl=0.03, thick=0.024)
            pet.transform(T(px, 0.0, 3.06) @ R('Z', math.degrees(a)) @ R('X', 52))
            mb.add(pet, "jade_marble_shade")

    # --- 4. 墙顶青瓦飞檐压顶屋脊 (z = 2.66 .. 3.36m, 跨度 8.1m x 宽 1.02m) ---
    coping_mats = {
        "tile": "roof_slate",
        "under": "stone_grey",
        "fascia": "stone_light",
        "ridge": "roof_ridge",
    }
    z_top = build_roof(mb, "rect", 2.68, 0.56, hx=3.92, hy=0.52, lift=0.14, ext=0.08,
                       thick=0.09, side_div=6, nrings=4, s_top=0.10, ridge_r=0.062,
                       mats=coping_mats, curl=0.85)
    # 屋脊中央金铜装饰脊饰
    mb.add(box((1.65, 0.14, 0.12), (0.0, 0.0, z_top + 0.10)), "metal_gold_dark", smooth=False)
    mb.add(loft([(z_top + 0.14, 0.14, 0.12), (z_top + 0.28, 0.12, 0.10), (z_top + 0.36, 0.03, 0.03)], seg=8),
           "metal_gold_bright")

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 4. ancient_statue — 问道仙尊石像 / 护法雕像 (~3.0m W x 3.0m D x 6.8m H)
# =============================================================================
def asset_ancient_statue():
    mb = MB("ancient_statue")

    # --- 1. 双层八角雕花莲花石座 (z = 0.0 .. 1.96m, 宽 ~3.0m) ---
    ph = math.pi / 8.0
    mb.add(loft([(0.00, 1.60, 1.60), (0.28, 1.58, 1.58), (0.38, 1.46, 1.46)],
                seg=8, phase=ph), "stone_dark", smooth=False)
    mb.add(loft([(0.38, 1.44, 1.44), (0.64, 1.38, 1.38), (0.74, 1.30, 1.30)],
                seg=8, phase=ph), "stone_grey", smooth=False)
    # 第二层须弥束腰座
    mb.add(loft([(0.74, 1.22, 1.22), (0.94, 1.00, 1.00), (1.28, 1.00, 1.00), (1.48, 1.22, 1.22)],
                seg=8, phase=ph), "statue_stone_dark", smooth=False)
    for k in range(8):
        a = k * math.pi * 0.25 + ph
        px, py = 1.08 * math.cos(a), 1.08 * math.sin(a)
        mb.add(box((0.15, 0.15, 0.52), (px, py, 1.12)), "statue_stone", smooth=False)
    mb.add(loft([(1.46, 1.26, 1.26), (1.56, 1.26, 1.26)], seg=8, phase=ph), "metal_gold_dark", smooth=False)
    mb.add(loft([(1.54, 1.18, 1.18), (1.88, 1.08, 1.08), (1.96, 1.00, 1.00)],
                seg=12), "statue_stone", smooth=False)
    # 12 片立体雕刻仰莲石瓣环绕座顶
    for k in range(12):
        a = k * 2.0 * math.pi / 12.0
        pet = lotus_petal_geo(0.70, 0.44, cup=0.14, curl=0.05, thick=0.075)
        pet.transform(T(0.80 * math.cos(a), 0.80 * math.sin(a), 1.56) @ R('Z', math.degrees(a) - 90) @ R('X', 58))
        mb.add(pet, "statue_stone" if k % 2 == 0 else "jade_marble_shade")

    # --- 2. 仙尊道袍雕塑主体 (z = 1.92 .. 5.20m) ---
    robe_z = [1.92, 2.30, 2.75, 3.22, 3.68]
    robe_rx = [0.88, 0.78, 0.68, 0.58, 0.50]
    robe_ry = [0.70, 0.62, 0.54, 0.47, 0.42]
    seg_r = 24
    g_robe = Geo()
    for j, (z, rx, ry) in enumerate(zip(robe_z, robe_rx, robe_ry)):
        pleat_amp = lerp(0.068, 0.025, j / (len(robe_z) - 1))
        for i in range(seg_r):
            a = 2.0 * math.pi * i / seg_r
            fold = 1.0 + pleat_amp * math.cos(a * 8.0 + 0.4 * j)
            g_robe.verts.append(Vector((rx * fold * math.cos(a), ry * fold * math.sin(a), z)))
    for j in range(len(robe_z) - 1):
        for i in range(seg_r):
            i1 = (i + 1) % seg_r
            g_robe.faces.append((j * seg_r + i, j * seg_r + i1, (j + 1) * seg_r + i1, (j + 1) * seg_r + i))
            g_robe.tags.append("side")
    ci = len(g_robe.verts)
    g_robe.verts.append(Vector((0.0, 0.0, 1.92)))
    for i in range(seg_r):
        g_robe.faces.append((ci, (i + 1) % seg_r, i))
        g_robe.tags.append("bottom")
    mb.add(g_robe, lambda c, n, t: "statue_stone" if n.z > -0.15 else "statue_stone_dark")

    # 上身宽肩道袍胸甲 + 浑然一体云肩披风 (消除背面肩缝割裂感!)
    torso_rings = [
        (3.62, 0.50, 0.41, 0.0, 0.0),
        (4.00, 0.58, 0.43, 0.0, -0.02),
        (4.42, 0.74, 0.45, 0.0, -0.01),
        (4.76, 0.86, 0.42, 0.0, 0.0),
        (4.96, 0.64, 0.34, 0.0, 0.0),
        (5.06, 0.25, 0.23, 0.0, 0.0),
    ]
    mb.add(loft(torso_rings, seg=18, smooth_sub=1), "statue_stone")
    # 仙尊雕花云肩披帛 (覆盖双肩并自然垂于背部)
    mb.add(loft([
        (4.36, 0.90, 0.48, 0.0, 0.04),
        (4.62, 0.92, 0.47, 0.0, 0.02),
        (4.86, 0.82, 0.42, 0.0, 0.00),
        (5.02, 0.44, 0.30, 0.0, 0.00),
    ], seg=16, smooth_sub=1), "jade_marble_shade")
    # 背部垂落石雕披风褶皱 (背面 360° 威严大气)
    cape_pts = [
        Vector((0.0, 0.36, 4.78)),
        Vector((0.0, 0.48, 4.05)),
        Vector((0.0, 0.58, 3.15)),
        Vector((0.0, 0.66, 2.25)),
    ]
    mb.add(sweep(cape_pts, [(0.58, 0.11), (0.64, 0.12), (0.68, 0.10), (0.52, 0.07)],
                 seg=8, normals=Vector((0, 1, 0)), smooth_sub=1), "statue_stone_dark")

    # 玉带与前垂绶带 (腰间 z = 3.68m)
    mb.add(loft([(3.56, 0.55, 0.45), (3.76, 0.55, 0.45)], seg=18), "metal_gold_dark", smooth=False)
    mb.add(box((0.28, 0.12, 0.25), (0.0, -0.47, 3.66)), "metal_gold_bright", smooth=False)
    for sy, y_off in ((-1, -0.48),):
        sash_pts = [
            Vector((0.0, y_off, 3.62)),
            Vector((0.0, y_off + sy * 0.14, 3.00)),
            Vector((0.0, y_off + sy * 0.28, 2.38)),
            Vector((0.0, y_off + sy * 0.36, 1.98)),
        ]
        mb.add(sweep(sash_pts, [(0.16, 0.05), (0.19, 0.05), (0.21, 0.045), (0.18, 0.04)],
                     seg=6, normals=Vector((0, sy, 0))), "statue_stone_dark")

    # 交领右衽道袍大领 (V形浮雕领缘)
    for sx in (-1, 1):
        lap_pts = [
            Vector((sx * 0.28, -0.14, 4.98)),
            Vector((sx * 0.26, -0.40, 4.55)),
            Vector((sx * 0.06, -0.46, 4.02)),
            Vector((-sx * 0.12 if sx > 0 else sx * 0.05, -0.46, 3.74)),
        ]
        mb.add(sweep(lap_pts, [(0.085, 0.045), (0.095, 0.048), (0.085, 0.045), (0.07, 0.04)],
                     seg=6, normals=Vector((0, -1, 0))), "jade_marble_shade")

    # --- 3. 飘逸广袖石臂 + 镇坛道剑 (平滑连体广袖雕塑感) ---
    for sx in (-1, 1):
        # 上臂自然从云肩内侧延展至胸前护剑
        arm_pts = [
            Vector((sx * 0.62, 0.00, 4.62)),
            Vector((sx * 0.80, -0.14, 4.20)),
            Vector((sx * 0.54, -0.46, 3.94)),
            Vector((sx * 0.16, -0.58, 4.04 if sx < 0 else 3.96)),
        ]
        mb.add(sweep(arm_pts, [0.28, 0.28, 0.23, 0.15], seg=10, smooth_sub=1), "statue_stone")
        # 宽大垂落连体石袖摆 (贴合袍身两侧自然垂坠如瀑)
        sl_pts = [
            Vector((sx * 0.72, -0.14, 4.22)),
            Vector((sx * 0.74, -0.18, 3.55)),
            Vector((sx * 0.78, -0.14, 2.86)),
            Vector((sx * 0.72, -0.08, 2.38)),
        ]
        sl_rad = [(0.26, 0.34), (0.30, 0.38), (0.30, 0.32), (0.16, 0.14)]
        mb.add(sweep(sl_pts, sl_rad, seg=8, smooth_sub=1), "statue_stone")
        # 袖口金纹边
        mb.add(loft([(2.40, 0.20, 0.22, sx * 0.72, -0.09),
                     (2.54, 0.24, 0.26, sx * 0.74, -0.11)], seg=8), "statue_stone_dark")

    # 仙尊正面竖持古朴镇山道剑 (剑尖稳落莲台 z=1.94m, 剑柄由双手护持于胸前 z=4.0m)
    sy_sw = -0.64
    mb.add(loft([
        (1.94, 0.02, 0.01, 0.0, sy_sw),
        (2.26, 0.11, 0.045, 0.0, sy_sw),
        (3.74, 0.14, 0.055, 0.0, sy_sw),
    ], seg=4), "metal_bronze_patina", smooth=False)
    mb.add(box((0.035, 0.105, 1.56), (0.0, sy_sw, 2.94)), "metal_gold_bright", smooth=False)
    mb.add(box((0.68, 0.14, 0.14), (0.0, sy_sw, 3.80)), "metal_gold_dark", smooth=False)
    for sx in (-1, 1):
        wg = box((0.26, 0.12, 0.10), (0, 0, 0))
        wg.transform(T(sx * 0.34, sy_sw, 3.86) @ R('Y', -sx * 24))
        mb.add(wg, "metal_gold_bright", smooth=False)
    mb.add(cylinder(0.058, 3.86, 4.38, seg=8, cx=0.0, cy=sy_sw), "timber_dark")
    mb.add(uvsphere(0.10, 8, 6), "metal_gold_bright", xf=T(0.0, sy_sw, 4.44))
    mb.add(box((0.26, 0.18, 0.22), (0.0, sy_sw - 0.01, 4.02)), "statue_stone", smooth=False)

    # --- 4. 庄严仙尊雕像头面、长髯、发髻与金莲道冠 (z = 5.04 .. 6.26m) ---
    mb.add(cylinder(0.18, 5.00, 5.26, seg=10), "statue_stone")
    head_rings = [
        (5.22, 0.14, 0.15, 0.0, -0.02),
        (5.36, 0.24, 0.26, 0.0, -0.02),
        (5.58, 0.27, 0.29, 0.0, 0.00),
        (5.80, 0.25, 0.27, 0.0, 0.02),
        (5.96, 0.14, 0.16, 0.0, 0.02),
    ]
    mb.add(loft(head_rings, seg=16, cap_top=0.04, smooth_sub=1), "statue_stone")
    mb.add(box((0.28, 0.07, 0.055), (0.0, -0.265, 5.66)), "statue_stone", smooth=False)
    mb.add(box((0.065, 0.09, 0.15), (0.0, -0.285, 5.56)), "statue_stone", smooth=False)
    for sx in (-1, 1):
        mb.add(box((0.06, 0.10, 0.20), (sx * 0.27, -0.02, 5.56)), "statue_stone", smooth=False)
    beard_pts = [
        Vector((0.0, -0.24, 5.34)),
        Vector((0.0, -0.32, 4.98)),
        Vector((0.0, -0.36, 4.62)),
        Vector((0.0, -0.34, 4.34)),
    ]
    mb.add(sweep(beard_pts, [(0.14, 0.06), (0.12, 0.05), (0.08, 0.04), (0.02, 0.02)],
                 seg=6, normals=Vector((0, -1, 0))), "jade_marble_shade")
    mb.add(loft([(5.12, 0.25, 0.22, 0.0, 0.10),
                 (5.56, 0.28, 0.26, 0.0, 0.06),
                 (5.94, 0.22, 0.22, 0.0, 0.04)], seg=12), "statue_stone_dark")
    mb.add(loft([(5.94, 0.15, 0.15, 0.0, 0.03),
                 (6.14, 0.16, 0.16, 0.0, 0.03),
                 (6.26, 0.10, 0.10, 0.0, 0.03)], seg=10), "statue_stone_dark")
    mb.add(loft([(5.95, 0.18, 0.18, 0.0, 0.03),
                 (6.16, 0.21, 0.21, 0.0, 0.03)], seg=8), "metal_gold_bright", smooth=False)
    pin = cylinder(0.024, -0.38, 0.38, seg=6)
    pin.transform(T(0.0, 0.03, 6.08) @ R('Y', 90))
    mb.add(pin, "metal_gold_bright")

    # --- 5. 脑后悬浮鎏金仙道光轮 (glow_gold, z 最高达 ~6.80m) ---
    hz = 5.76
    hy = 0.44
    outer_halo = torus(0.94, 0.052, seg=24, rseg=5)
    outer_halo.transform(T(0.0, hy, hz) @ R('X', 90))
    mb.add(outer_halo, "glow_gold")
    inner_halo = torus(0.68, 0.032, seg=20, rseg=4)
    inner_halo.transform(T(0.0, hy, hz) @ R('X', 90))
    mb.add(inner_halo, "metal_gold_bright")
    for k in range(8):
        a = k * math.pi * 0.25
        dx, dz = math.cos(a), math.sin(a)
        r_in = 0.68
        r_out = 1.08 if k % 2 == 0 else 0.98
        pts = [
            Vector((dx * r_in, hy, hz + dz * r_in)),
            Vector((dx * ((r_in + r_out) * 0.55), hy, hz + dz * ((r_in + r_out) * 0.55))),
            Vector((dx * r_out, hy, hz + dz * r_out)),
        ]
        mb.add(sweep(pts, [0.045, 0.036, 0.0], seg=4),
               "glow_gold" if k % 2 == 0 else "metal_gold_bright", smooth=False)

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=42)


# =============================================================================
# 5. market_cart — 江湖商旅货车与茶酒杂货堆 (~3.8m x 2.4m x 2.5m)
# =============================================================================
def asset_market_cart():
    mb = MB("market_cart")

    # 车体沿 X 方向: 车身 x = -0.75 .. +1.45 (长 2.2m), 前推拉车辕伸向 -X 至 x = -2.25 (总长 ~3.8m)
    wheel_r = 0.52
    axle_x = 0.35
    axle_z = wheel_r

    # --- 1. 双木辐条大车轮 (左右 y = ±0.88m, 严实着地于 z = 0) ---
    for sy in (-1, 1):
        wy = sy * 0.88
        wxf = T(axle_x, wy, axle_z) @ R('X', 90)
        # 木轮辋 + 玄铁外轮箍
        rim_wood = torus(wheel_r - 0.055, 0.048, seg=16, rseg=5)
        mb.add(rim_wood, "timber_dark", xf=wxf)
        rim_iron = torus(wheel_r - 0.018, 0.022, seg=16, rseg=4)
        mb.add(rim_iron, "steel_dark", smooth=False, xf=wxf)
        # 轮毂与青铜轴帽
        mb.add(cylinder(0.11, -0.09, 0.09, seg=8), "timber_dark", xf=wxf)
        mb.add(cylinder(0.06, -0.125, 0.125, seg=8), "metal_bronze", smooth=False, xf=wxf)
        # 10 根木辐条
        for k in range(10):
            a = k * 2.0 * math.pi / 10.0
            sp = cylinder(0.026, 0.09, wheel_r - 0.06, seg=5, r1=0.020)
            sp.transform(T(axle_x, wy, axle_z) @ R('Y', math.degrees(a)))
            mb.add(sp, "timber_warm")

    # 车轴横梁
    ax_bar = cylinder(0.065, -0.96, 0.96, seg=8)
    ax_bar.transform(T(axle_x, 0.0, axle_z) @ R('X', 90))
    mb.add(ax_bar, "timber_dark")

    # --- 2. 车架、拉辕、撑脚与平板货斗 (z = 0.0 .. 1.18m) ---
    bed_z = 0.68
    # 两条纵主梁兼拉车长辕 (x = -1.96 .. +1.50, 全长 ~3.8m)
    for sy in (-1, 1):
        mb.add(box((3.44, 0.11, 0.11), (-0.22, sy * 0.62, bed_z - 0.06)), "timber_dark", smooth=False)
        mb.add(cylinder(0.048, -0.13, 0.13, seg=6), "timber_warm",
               xf=T(-1.94, sy * 0.62, bed_z - 0.04) @ R('Y', 90))
        mb.add(box((0.09, 0.09, bed_z - 0.06), (-0.70, sy * 0.62, (bed_z - 0.06) * 0.5)),
               "timber_dark", smooth=False)
        mb.add(box((0.09, 0.09, bed_z - 0.06), (1.32, sy * 0.62, (bed_z - 0.06) * 0.5)),
               "timber_dark", smooth=False)
    mb.add(box((0.09, 1.32, 0.08), (-1.68, 0.0, bed_z - 0.06)), "timber_dark", smooth=False)

    # 货斗木板底面
    mb.add(box((2.32, 1.56, 0.08), (0.34, 0.0, bed_z + 0.03)), "timber_warm", smooth=False)
    # 四周栅栏挡板 (前侧 -Y 略低方便展示货物)
    for sy in (-1, 1):
        h_rail = 0.34 if sy < 0 else 0.46
        mb.add(box((2.32, 0.07, 0.07), (0.34, sy * 0.75, bed_z + h_rail)), "timber_dark", smooth=False)
        mb.add(box((2.28, 0.05, h_rail - 0.10), (0.34, sy * 0.75, bed_z + 0.05 + (h_rail - 0.10) * 0.5)),
               "timber_warm", smooth=False)
    for sx_pos in (-0.78, 1.46):
        mb.add(box((0.07, 1.54, 0.07), (sx_pos, 0.0, bed_z + 0.46)), "timber_dark", smooth=False)
        mb.add(box((0.05, 1.48, 0.36), (sx_pos, 0.0, bed_z + 0.25)), "timber_warm", smooth=False)

    # --- 3. 四角立柱与红米条纹拱形布篷 (z = 0.70 .. 2.38m) ---
    post_xs = (-0.76, 1.44)
    post_ys = (-0.74, 0.74)
    for px in post_xs:
        for py in post_ys:
            mb.add(box((0.085, 0.085, 1.32), (px, py, bed_z + 0.66)), "timber_dark", smooth=False)
    for py in post_ys:
        mb.add(box((2.36, 0.07, 0.07), (0.34, py, 2.00)), "timber_dark", smooth=False)

    n_x = 9
    n_arc = 11
    grid = []
    for ix in range(n_x):
        ux = ix / (n_x - 1)
        x = lerp(-0.92, 1.60, ux)
        row = []
        for ia in range(n_arc):
            ua = ia / (n_arc - 1)
            ang = lerp(-math.pi * 0.04, math.pi * 1.04, ua)
            y = -math.cos(ang) * 0.96
            z = 1.94 + math.sin(ang) * 0.46
            if ia == 0 or ia == n_arc - 1:
                z -= 0.14 + 0.04 * math.sin(ux * 8.0 * math.pi)
            row.append(Vector((x, y, z)))
        grid.append(row)
    canopy_g = solid_sheet(grid, thick=0.036)
    mb.add(canopy_g, lambda c, n, t: "cinnabar" if (t[1] % 2 == 0) else "canopy_cream")

    for ax_r in (-0.76, 0.34, 1.44):
        rib_pts = [Vector((ax_r, -math.cos(lerp(0, math.pi, k / 8.0)) * 0.88,
                           1.94 + math.sin(lerp(0, math.pi, k / 8.0)) * 0.42)) for k in range(9)]
        mb.add(sweep(rib_pts, [0.028] * 9, seg=4), "timber_dark")

    # --- 4. 丰富茶酒杂货堆: 木箱、青瓷/青花酒坛、卷轴 ---
    def add_crate(pos, sz, rot_z=0.0):
        cx_, cy_, cz_ = pos
        sx_, sy_, sz_ = sz
        xf = T(cx_, cy_, cz_ + sz_ * 0.5) @ R('Z', rot_z)
        mb.add(box((sx_, sy_, sz_), (0, 0, 0)), "timber_warm", smooth=False, xf=xf)
        for s1 in (-1, 1):
            mb.add(box((sx_ + 0.03, 0.06, 0.06), (0, s1 * (sy_ * 0.5), sz_ * 0.44)), "timber_dark", smooth=False, xf=xf)
            mb.add(box((sx_ + 0.03, 0.06, 0.06), (0, s1 * (sy_ * 0.5), -sz_ * 0.44)), "timber_dark", smooth=False, xf=xf)
            mb.add(box((0.06, sy_ + 0.03, 0.06), (s1 * (sx_ * 0.5), 0, sz_ * 0.44)), "timber_dark", smooth=False, xf=xf)
            mb.add(box((0.06, sy_ + 0.03, 0.06), (s1 * (sx_ * 0.5), 0, -sz_ * 0.44)), "timber_dark", smooth=False, xf=xf)

    add_crate((0.92, 0.22, bed_z + 0.07), (0.76, 0.64, 0.52), rot_z=6)
    add_crate((0.88, 0.25, bed_z + 0.59), (0.56, 0.48, 0.40), rot_z=-12)
    add_crate((0.18, 0.34, bed_z + 0.07), (0.64, 0.52, 0.44), rot_z=-4)
    add_crate((-0.92, -0.78, 0.0), (0.56, 0.46, 0.42), rot_z=18)

    def add_wine_jar(pos, scale=1.0, mat="porcelain_jade"):
        jx, jy, jz = pos
        mb.add(loft([
            (jz, 0.14 * scale, 0.14 * scale, jx, jy),
            (jz + 0.18 * scale, 0.22 * scale, 0.22 * scale, jx, jy),
            (jz + 0.34 * scale, 0.21 * scale, 0.21 * scale, jx, jy),
            (jz + 0.46 * scale, 0.11 * scale, 0.11 * scale, jx, jy),
            (jz + 0.52 * scale, 0.14 * scale, 0.14 * scale, jx, jy),
        ], seg=8), mat)
        mb.add(loft([
            (jz + 0.46 * scale, 0.125 * scale, 0.125 * scale, jx, jy),
            (jz + 0.54 * scale, 0.145 * scale, 0.145 * scale, jx, jy),
            (jz + 0.58 * scale, 0.09 * scale, 0.09 * scale, jx, jy),
        ], seg=8), "cinnabar")
        mb.add(torus(0.12 * scale, 0.016 * scale, seg=10, rseg=4), "metal_gold_bright",
               xf=T(jx, jy, jz + 0.48 * scale))

    add_wine_jar((-0.34, -0.26, bed_z + 0.07), 1.05, "porcelain_jade")
    add_wine_jar((0.12, -0.32, bed_z + 0.07), 0.92, "porcelain_blue")
    add_wine_jar((-0.44, 0.24, bed_z + 0.07), 0.98, "porcelain_blue")
    add_wine_jar((0.64, -0.36, bed_z + 0.07), 0.85, "porcelain_jade")
    add_wine_jar((1.22, -0.96, 0.0), 1.00, "porcelain_jade")

    scroll_specs = [
        ((0.05, 0.30, bed_z + 0.57), (0, 88, 15)),
        ((0.20, 0.36, bed_z + 0.57), (0, 86, -8)),
        ((0.14, 0.32, bed_z + 0.68), (0, 90, 6)),
        ((0.86, 0.20, bed_z + 1.05), (0, 90, 32)),
    ]
    for spos, srot in scroll_specs:
        sxf = T(spos) @ R('Z', srot[2]) @ R('Y', srot[1])
        mb.add(cylinder(0.055, -0.26, 0.26, seg=6), "scroll_paper", xf=sxf)
        mb.add(cylinder(0.022, -0.32, 0.32, seg=5), "timber_dark", xf=sxf)
        mb.add(torus(0.058, 0.012, seg=8, rseg=4), "cinnabar", xf=sxf)

    # --- 5. 前角弯挑木灯杆 + 暖光吊灯 (高至 ~2.52m) ---
    pole_pts = [
        Vector((1.44, -0.74, 1.90)),
        Vector((1.56, -0.96, 2.34)),
        Vector((1.62, -1.16, 2.52)),
        Vector((1.60, -1.28, 2.44)),
    ]
    mb.add(sweep(pole_pts, [0.032, 0.026, 0.020, 0.014], seg=5, smooth_sub=1), "bamboo_node")
    add_hanging_lantern(mb, tuple(pole_pts[-1]), r=0.17, h=0.34, cord_len=0.16,
                        body_mat="glow_amber", frame_mat="cinnabar", accent_mat="metal_gold_bright")

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=38)


# =============================================================================
# 6. weapons_rack — 宗门演武兵器架 + 迎风飘扬旌旗 (~3.6m W x 1.4m D x 4.6m H)
# =============================================================================
def _add_rack_sword(mb, center, length, blade_mat, guard_mat, grip_mat, gem_mat, rot_z=0.0):
    """精细仙侠佩剑 (水平横架展示, 局部 +X 为剑尖方向)。"""
    xf = T(center) @ R('Z', rot_z)
    hilt_l = length * 0.22
    blade_l = length * 0.78
    mb.add(cylinder(0.022, -hilt_l, 0.0, seg=8), grip_mat, xf=xf @ R('Y', 90))
    mb.add(uvsphere(0.038, 6, 4), guard_mat, xf=xf @ T(-hilt_l - 0.02, 0, 0))
    mb.add(box((0.06, 0.06, 0.24), (0.0, 0.0, 0.0)), guard_mat, smooth=False, xf=xf)
    for sz in (-1, 1):
        w = box((0.09, 0.045, 0.12), (0, 0, 0))
        w.transform(T(0.04, 0.0, sz * 0.12) @ R('Y', sz * 26))
        mb.add(w, guard_mat, smooth=False, xf=xf)
    mb.add(uvsphere(0.026, 5, 4), gem_mat, xf=xf @ T(0.0, -0.032, 0.0))
    bl = loft([
        (0.02, 0.018, 0.044),
        (blade_l * 0.78, 0.014, 0.034),
        (blade_l, 0.002, 0.002),
    ], seg=4)
    bl.transform(R('Y', 90))
    mb.add(bl, blade_mat, smooth=False, xf=xf)


def asset_weapons_rack():
    mb = MB("weapons_rack")

    # --- 1. 雕花暗木兵器架主体 (x = -1.62 .. +0.52, z = 0.0 .. 1.96m) ---
    rack_x0, rack_x1 = -1.62, 0.52
    rack_xc = (rack_x0 + rack_x1) * 0.5
    rack_w = rack_x1 - rack_x0

    for rx in (rack_x0 + 0.18, rack_x1 - 0.18):
        mb.add(box((0.18, 1.12, 0.16), (rx, 0.0, 0.08)), "timber_dark", smooth=False)
        mb.add(box((0.20, 0.86, 0.12), (rx, 0.0, 0.20)), "wood_red", smooth=False)
        for sy in (-1, 1):
            mb.add(cylinder(0.085, -0.095, 0.095, seg=8), "metal_bronze", smooth=False,
                   xf=T(rx, sy * 0.56, 0.14) @ R('Y', 90))
        mb.add(box((0.14, 0.14, 1.76), (rx, 0.0, 1.06)), "timber_dark", smooth=False)
        mb.add(loft([(1.92, 0.10, 0.10, rx, 0.0),
                     (2.06, 0.13, 0.13, rx, 0.0),
                     (2.16, 0.04, 0.04, rx, 0.0)], seg=6), "metal_gold_dark", smooth=False)

    mb.add(box((rack_w, 0.14, 0.12), (rack_xc, 0.0, 0.34)), "timber_dark", smooth=False)
    mb.add(box((rack_w, 0.12, 0.10), (rack_xc, 0.0, 1.12)), "timber_dark", smooth=False)
    mb.add(box((rack_w + 0.34, 0.18, 0.16), (rack_xc, 0.0, 1.88)), "timber_dark", smooth=False)
    mb.add(box((rack_w - 0.16, 0.10, 0.24), (rack_xc, 0.0, 1.70)), "wood_red", smooth=False)
    mb.add(torus(0.12, 0.022, seg=12, rseg=4), "metal_gold_bright",
           xf=T(rack_xc, -0.07, 1.72) @ R('X', 90))
    mb.add(torus(0.12, 0.022, seg=12, rseg=4), "metal_gold_bright",
           xf=T(rack_xc, 0.07, 1.72) @ R('X', 90))

    for sx_b in (-1.18, -0.44):
        mb.add(box((0.08, 0.10, 1.24), (sx_b, 0.0, 0.96)), "timber_dark", smooth=False)
        for cz in (0.64, 1.00, 1.36):
            mb.add(box((0.08, 0.24, 0.06), (sx_b, -0.10, cz)), "metal_bronze", smooth=False)
            mb.add(box((0.08, 0.05, 0.10), (sx_b, -0.20, cz + 0.04)), "metal_bronze", smooth=False)

    # --- 2. 三柄精细仙侠宝剑 ---
    _add_rack_sword(mb, (-1.16, -0.13, 1.43), 1.38, "blade_steel", "metal_gold_bright", "grip_wrap", "glow_cyan")
    _add_rack_sword(mb, (-1.10, -0.13, 1.07), 1.28, "steel_dark", "metal_bronze", "cinnabar", "glow_gold")
    _add_rack_sword(mb, (-1.14, -0.13, 0.71), 1.32, "blade_steel", "metal_silver", "jade_azure", "glow_cyan")

    # --- 3. 两柄直立长兵器: 方天画戟 & 青龙长枪 ---
    hx = 0.00
    mb.add(cylinder(0.028, 0.06, 2.26, seg=8, cx=hx, cy=-0.04), "timber_warm")
    mb.add(cylinder(0.036, 0.02, 0.16, seg=8, cx=hx, cy=-0.04), "metal_bronze", smooth=False)
    mb.add(cylinder(0.038, 2.16, 2.30, seg=8, cx=hx, cy=-0.04), "metal_gold_bright", smooth=False)
    mb.add(loft([(2.28, 0.038, 0.020, hx, -0.04),
                 (2.50, 0.055, 0.024, hx, -0.04),
                 (2.78, 0.002, 0.002, hx, -0.04)], seg=4), "blade_steel", smooth=False)
    cres_pts = [
        Vector((hx + 0.03, -0.04, 2.38)),
        Vector((hx + 0.16, -0.04, 2.52)),
        Vector((hx + 0.22, -0.04, 2.36)),
        Vector((hx + 0.16, -0.04, 2.18)),
        Vector((hx + 0.04, -0.04, 2.24)),
    ]
    mb.add(sweep(cres_pts, [(0.014, 0.042), (0.012, 0.056), (0.010, 0.048), (0.010, 0.036), (0.008, 0.018)],
                 seg=4, normals=Vector((0, 1, 0))), "blade_steel", smooth=False)
    mb.add(loft([(1.98, 0.075, 0.075, hx, -0.04),
                 (2.14, 0.042, 0.042, hx, -0.04)], seg=8), "cinnabar")

    sx_p = 0.26
    mb.add(cylinder(0.026, 0.06, 2.18, seg=8, cx=sx_p, cy=0.05), "timber_dark")
    mb.add(cylinder(0.036, 2.08, 2.22, seg=8, cx=sx_p, cy=0.05), "metal_gold_bright", smooth=False)
    mb.add(loft([(2.20, 0.035, 0.018, sx_p, 0.05),
                 (2.38, 0.062, 0.024, sx_p, 0.05),
                 (2.65, 0.002, 0.002, sx_p, 0.05)], seg=4), "blade_steel", smooth=False)
    mb.add(loft([(1.90, 0.072, 0.072, sx_p, 0.05),
                 (2.08, 0.038, 0.038, sx_p, 0.05)], seg=8), "cinnabar")

    # --- 4. 高耸 4.6m 朱漆旌旗杆 + 迎风飘扬绯金道旗 ---
    fx, fy = 0.90, 0.02
    mb.add(loft([(0.00, 0.42, 0.42, fx, fy),
                 (0.24, 0.40, 0.40, fx, fy),
                 (0.46, 0.32, 0.32, fx, fy),
                 (0.58, 0.20, 0.20, fx, fy)], seg=10), "stone_grey", smooth=False)
    mb.add(loft([(0.56, 0.16, 0.16, fx, fy), (0.72, 0.12, 0.12, fx, fy)], seg=10), "metal_bronze", smooth=False)
    mb.add(cylinder(0.056, 0.56, 4.35, seg=10, cx=fx, cy=fy, r1=0.040), "pillar_red")
    for gz in (1.40, 2.65, 3.95, 4.22):
        mb.add(cylinder(0.058, gz - 0.04, gz + 0.04, seg=10, cx=fx, cy=fy), "metal_gold_bright", smooth=False)
    mb.add(loft([(4.35, 0.082, 0.082, fx, fy),
                 (4.46, 0.092, 0.092, fx, fy),
                 (4.66, 0.004, 0.004, fx, fy)], seg=8), "metal_gold_bright", smooth=False)
    mb.add(cylinder(0.026, 0.0, 0.88, seg=8), "pillar_red", xf=T(fx, fy, 4.18) @ R('Y', 90))
    mb.add(uvsphere(0.055, 6, 4), "metal_gold_bright", xf=T(fx + 0.90, fy, 4.18))

    # 迎风飘扬的 3D 曲面绯金旌旗 (细密边框 + 双面立体金色宗门徽环)
    r_cnt, c_cnt = 15, 11
    b_grid = []
    for ir in range(r_cnt):
        vr = ir / (r_cnt - 1)
        z = lerp(4.15, 1.66, vr)
        row = []
        for ic in range(c_cnt):
            uc = ic / (c_cnt - 1)
            x = fx + 0.06 + uc * 0.80 + 0.14 * (vr ** 1.4) * math.sin(vr * 3.8)
            y = fy + 0.18 * (vr ** 1.15) * math.sin(vr * 5.2 + uc * 1.5) + 0.07 * uc * math.sin(vr * 3.0)
            z_mod = z - (0.22 * abs(uc - 0.5) * 2.0 if ir == r_cnt - 1 else 0.0)
            row.append(Vector((x, y, z_mod)))
        b_grid.append(row)
    banner_g = solid_sheet(b_grid, thick=0.030)

    def banner_mat(c, n, t):
        kind, r, col = t
        if kind == "edge" or r == 0 or r == r_cnt - 2 or col == 0 or col == c_cnt - 2:
            return "metal_gold_bright"
        return "cinnabar"

    mb.add(banner_g, banner_mat)

    # 旗面双侧立体金色仙门徽章 (紧贴旗面曲率中上部)
    crest_c = b_grid[4][5]
    c_u = (b_grid[4][6] - b_grid[4][4]).normalized()
    c_v = (b_grid[5][5] - b_grid[3][5]).normalized()
    c_n = c_u.cross(c_v).normalized()
    for s_side in (-1, 1):
        cxf = frame_matrix(crest_c + c_n * (s_side * 0.022), c_n * s_side)
        mb.add(torus(0.22, 0.028, seg=14, rseg=4), "metal_gold_bright", xf=cxf)
        mb.add(disc_shape(0.11, 0.11, seg=8, thick=0.025), "glow_gold", smooth=False, xf=cxf)

    # 横杆外端随风飘动的发光金流苏 (glow_gold)
    tas_pts = [
        Vector((fx + 0.88, fy, 4.14)),
        Vector((fx + 0.96, fy + 0.08, 3.88)),
        Vector((fx + 1.04, fy + 0.16, 3.60)),
    ]
    mb.add(sweep(tas_pts, [0.025, 0.055, 0.015], seg=6, smooth_sub=1), "glow_gold")

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=40)


# =============================================================================
# 7. alchemy_furnace_prop — 三足青铜八卦丹炉 (~3.0m W x 3.0m D x 3.8m H)
# =============================================================================
def asset_alchemy_furnace_prop():
    mb = MB("alchemy_furnace_prop")

    # --- 1. 雕花青石八卦地火炉台 (z = 0.0 .. 0.62m, 直径 ~3.0m) ---
    ph = math.pi / 8.0
    mb.add(loft([(0.00, 1.50, 1.50), (0.22, 1.48, 1.48), (0.30, 1.38, 1.38)],
                seg=8, phase=ph), "stone_dark", smooth=False)
    mb.add(loft([(0.30, 1.36, 1.36), (0.50, 1.32, 1.32), (0.60, 1.24, 1.24)],
                seg=8, phase=ph), "stone_grey", smooth=False)
    # 炉台外沿白石镶边与内凹地火槽
    mb.add(loft_shell([(0.56, 1.26, 1.26), (0.66, 1.22, 1.22)], thick=0.22, seg=8,
                      cap_top=False, phase=ph), "stone_light", smooth=False)
    # 地火炉芯发光翡翠灵焰池 (glow_cyan, 清晰照亮三足炉底!)
    mb.add(loft([(0.52, 0.86, 0.86), (0.58, 0.84, 0.84)], seg=12), "glow_cyan")
    # 炉底升腾的立体灵焰舌 (glow_cyan)
    flame_specs = [
        ((0.0, 0.0, 0.56), (0.04, -0.04, 1.28), 0.30),
        ((0.28, -0.22, 0.56), (0.38, -0.30, 1.18), 0.16),
        ((-0.26, -0.24, 0.56), (-0.34, -0.32, 1.14), 0.15),
        ((0.10, 0.30, 0.56), (0.14, 0.38, 1.12), 0.16),
        ((-0.24, 0.20, 0.56), (-0.32, 0.28, 1.08), 0.14),
    ]
    for p0, p1, r0 in flame_specs:
        v0, v1 = Vector(p0), Vector(p1)
        vm = v0.lerp(v1, 0.48) + Vector((0.05, -0.04, 0.04))
        mb.add(sweep([v0, vm, v1], [r0, r0 * 0.62, 0.0], seg=6, smooth_sub=1), "glow_cyan")

    # --- 2. 三只弯曲青铜兽首云纹鼎足 (z = 0.56 .. 1.68m, 两前-30°/-150°, 一后+90°) ---
    for deg in (-150, -30, 90):
        a = math.radians(deg)
        d = Vector((math.cos(a), math.sin(a), 0.0))
        # 兽爪垫墩
        foot_c = d * 0.92
        mb.add(loft([(0.56, 0.24, 0.24, foot_c.x, foot_c.y),
                     (0.70, 0.20, 0.20, foot_c.x, foot_c.y)], seg=8), "metal_bronze_dark", smooth=False)
        # 优雅外拱 S 形鼎足
        leg_pts = [
            d * 0.92 + Vector((0, 0, 0.64)),
            d * 1.12 + Vector((0, 0, 0.98)),
            d * 1.04 + Vector((0, 0, 1.38)),
            d * 0.80 + Vector((0, 0, 1.66)),
        ]
        mb.add(sweep(leg_pts, [(0.17, 0.18), (0.15, 0.16), (0.19, 0.22), (0.22, 0.24)],
                     seg=8, smooth_sub=1), "metal_bronze_dark")
        # 鼎足膝部鎏金兽面浮雕
        knee = d * 1.08 + Vector((0, 0, 1.34))
        mb.add(uvsphere(0.18, 8, 6), "metal_gold_dark",
               xf=T(knee) @ R('Z', deg + 90) @ S(1.0, 0.72, 1.15))

    # --- 3. 浑厚青铜包浆八卦炉腹 (z = 1.15 .. 2.58m, r_max ≈ 1.02m) ---
    belly_rings = [
        (1.16, 0.36, 0.36),
        (1.26, 0.68, 0.68),
        (1.52, 0.96, 0.96),
        (1.86, 1.04, 1.04),
        (2.18, 0.98, 0.98),
        (2.40, 0.82, 0.82),
        (2.54, 0.90, 0.90),
    ]
    mb.add(loft(belly_rings, seg=20, smooth_sub=1), "metal_bronze_patina")

    # 三道凸起鎏金弦纹环带
    for rz, rr, tr in ((1.52, 0.98, 0.045), (2.22, 0.98, 0.048), (2.52, 0.92, 0.055)):
        ring = torus(rr, tr, seg=24, rseg=5)
        ring.transform(T(0.0, 0.0, rz))
        mb.add(ring, "metal_gold_dark")

    # 炉腹八面凸起八卦符牌 + 发光丹火气孔缝 (glow_cyan)
    trigrams = [(1, 1, 1), (0, 1, 1), (1, 0, 1), (0, 0, 1), (1, 1, 0), (0, 1, 0), (1, 0, 0), (0, 0, 0)]
    for k, tri in enumerate(trigrams):
        a = k * math.pi * 0.25 - math.pi * 0.5
        ca, sa = math.cos(a), math.sin(a)
        pxf = T(ca * 1.03, sa * 1.03, 1.88) @ Matrix.Rotation(a + math.pi * 0.5, 4, 'Z')
        # 青铜八卦底牌
        mb.add(box((0.44, 0.08, 0.52), (0, 0, 0)), "metal_bronze_dark", smooth=False, xf=pxf)
        # 金色卦爻浮雕
        for row_i, yang in enumerate(tri):
            zz = -0.14 + row_i * 0.14
            if yang:
                mb.add(box((0.30, 0.06, 0.055), (0, -0.04, zz)), "metal_gold_bright", smooth=False, xf=pxf)
            else:
                for sx in (-1, 1):
                    mb.add(box((0.12, 0.06, 0.055), (sx * 0.09, -0.04, zz)), "metal_gold_bright", smooth=False, xf=pxf)
        # 牌间发光灵火透气孔 (位于 k + 0.5 方位)
        av = a + math.pi * 0.125
        vxf = T(math.cos(av) * 1.02, math.sin(av) * 1.02, 1.88) @ Matrix.Rotation(av + math.pi * 0.5, 4, 'Z')
        mb.add(box((0.08, 0.07, 0.36), (0, 0, 0)), "glow_cyan", smooth=False, xf=vxf)

    # --- 4. 双侧龙纹卷云炉耳 (x = ±0.98 .. ±1.48m, z = 1.92 .. 2.90m) ---
    for sx in (-1, 1):
        ear_pts = [
            Vector((sx * 0.94, 0.0, 1.94)),
            Vector((sx * 1.38, 0.0, 2.08)),
            Vector((sx * 1.48, 0.0, 2.48)),
            Vector((sx * 1.32, 0.0, 2.86)),
            Vector((sx * 1.02, 0.0, 2.82)),
            Vector((sx * 0.86, 0.0, 2.50)),
        ]
        mb.add(sweep(ear_pts, [0.11, 0.10, 0.095, 0.09, 0.085, 0.095], seg=8, smooth_sub=1), "metal_bronze")
        # 耳尖龙首卷珠金饰
        mb.add(uvsphere(0.11, 8, 6), "metal_gold_bright", xf=T(sx * 1.34, 0.0, 2.86))

    # --- 5. 镂空丹炉穹顶盖 + 宝塔莲珠顶 (z = 2.52 .. 3.82m) ---
    # 炉盖下圈
    mb.add(loft([(2.52, 0.88, 0.88), (2.68, 0.84, 0.84)], seg=16), "metal_bronze_dark", smooth=False)
    # 内部发光灵焰丹心 (透过镂空盖柱清晰发光!)
    mb.add(loft([(2.62, 0.56, 0.56), (2.92, 0.44, 0.44), (3.10, 0.22, 0.22)], seg=12), "glow_cyan")
    # 6 根弧形青铜镂空盖肋
    for k in range(6):
        a = k * math.pi / 3.0
        d = Vector((math.cos(a), math.sin(a), 0.0))
        rib = [
            d * 0.80 + Vector((0, 0, 2.64)),
            d * 0.68 + Vector((0, 0, 2.94)),
            d * 0.42 + Vector((0, 0, 3.16)),
        ]
        mb.add(sweep(rib, [(0.11, 0.08), (0.095, 0.07), (0.08, 0.06)], seg=6, smooth_sub=1),
               "metal_bronze_patina", smooth=False)
    # 盖顶双层迷你宝塔刹顶 (z = 3.12 .. 3.82m)
    mb.add(loft([(3.10, 0.48, 0.48), (3.22, 0.54, 0.54), (3.30, 0.34, 0.34)], seg=8),
           "metal_bronze_dark", smooth=False)
    mb.add(loft([(3.30, 0.30, 0.30), (3.44, 0.36, 0.36), (3.54, 0.16, 0.16)], seg=8),
           "metal_gold_dark", smooth=False)
    mb.add(loft([(3.54, 0.12, 0.12), (3.66, 0.18, 0.18), (3.82, 0.02, 0.02)], seg=8),
           "metal_gold_bright")
    # 炉顶逸出悬浮丹灵珠
    mb.add(uvsphere(0.11, 8, 6), "glow_cyan", xf=T(0.0, 0.0, 3.68))

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=38)


# =============================================================================
# 8. giant_sword_monument — 太古巨剑残骸 (~2.6m W x 1.8m D x 9.5m H)
# =============================================================================
def asset_giant_sword_monument():
    mb = MB("giant_sword_monument")

    def rock_tone(c, n, t):
        if n.z > 0.68 and c.z > 0.35:
            return "moss_green" if ((c.x + c.y) > -0.25) else "cliff_stone_light"
        if n.z > 0.25:
            return "cliff_stone_light"
        if n.z < -0.25:
            return "cliff_stone_dark"
        return "cliff_stone_mid"

    # --- 1. 巨剑坠地裂岩基座 (z = 0.0 .. 1.95m, 雄浑碎岩堆 ~2.6m x 1.8m) ---
    base_specs = [
        (801, (1.42, 0.96, 1.55), (0.0, 0.0, 0.0), 8),
        (802, (0.98, 0.78, 1.25), (-0.84, -0.26, 0.0), -22),
        (803, (0.92, 0.74, 1.12), (0.86, 0.22, 0.0), 34),
        (804, (0.72, 0.62, 0.90), (0.38, -0.58, 0.0), 15),
        (805, (0.76, 0.58, 0.96), (-0.42, 0.56, 0.0), -30),
        (806, (0.62, 0.52, 0.68), (1.12, -0.26, 0.0), 42),
    ]
    for sd, sz, pos, rot in base_specs:
        rk = hull_geo(sd, sz, npts=18, flat_bottom=True)
        rk.transform(T(pos) @ R('Z', rot))
        mb.add(rk, rock_tone, smooth=False)

    # 撞击裂隙发光青金灵脉 (嵌入岩堆裂口)
    for k in range(5):
        a = k * 2.0 * math.pi / 5.0 + 0.35
        d = Vector((math.cos(a), math.sin(a), 0.0))
        vpts = [
            d * 0.24 + Vector((0, 0, 1.24)),
            d * 0.76 + Vector((0, 0, 0.74)),
            d * 1.24 + Vector((0, 0, 0.20)),
        ]
        mb.add(sweep(vpts, [0.068, 0.050, 0.015], seg=4), "glow_cyan", smooth=False)

    # --- 2. 宏伟斜插太古巨剑 (英雄斜角 6.0° 绕 Y, -2.5° 绕 X) ---
    sword_xf = T(-0.18, 0.04, 0.32) @ R('Y', 6.0) @ R('X', -2.5)

    # 巨剑双刃宽锋 (十边形带血槽剖面, 自带两处古战残缺刃口!)
    stations = [
        (0.00, 0.32, 0.12),
        (1.20, 0.38, 0.13),
        (2.40, 0.44, 0.14),
        (3.25, 0.48, 0.15),
        (3.55, 0.42, 0.15),
        (3.85, 0.50, 0.15),
        (5.10, 0.54, 0.16),
        (6.40, 0.58, 0.17),
    ]
    g_blade = Geo()
    for j, (z, hw, ht) in enumerate(stations):
        notch_r = 0.82 if j == 4 else 1.0
        notch_l = 0.85 if j == 2 else 1.0
        prof = [
            Vector((hw * notch_r, 0.0, z)),
            Vector((hw * 0.56, ht, z)),
            Vector((hw * 0.22, ht * 0.58, z)),
            Vector((-hw * 0.22, ht * 0.58, z)),
            Vector((-hw * 0.56, ht, z)),
            Vector((-hw * notch_l, 0.0, z)),
            Vector((-hw * 0.56, -ht, z)),
            Vector((-hw * 0.22, -ht * 0.58, z)),
            Vector((hw * 0.22, -ht * 0.58, z)),
            Vector((hw * 0.56, -ht, z)),
        ]
        g_blade.verts.extend(prof)
    m = 10
    for j in range(len(stations) - 1):
        for i in range(m):
            i1 = (i + 1) % m
            g_blade.faces.append((j * m + i, j * m + i1, (j + 1) * m + i1, (j + 1) * m + i))
            g_blade.tags.append("fuller" if i in (2, 7) else "edge")
    g_blade.faces.append(tuple(reversed(range(m))))
    g_blade.tags.append("edge")
    base_top = (len(stations) - 1) * m
    g_blade.faces.append(tuple(range(base_top, base_top + m)))
    g_blade.tags.append("edge")
    mb.add(g_blade, {"fuller": "steel_dark", "edge": "blade_steel"}, smooth=False, xf=sword_xf)

    for sy in (-1, 1):
        mb.add(box((0.085, 0.045, 5.10), (0.0, sy * 0.115, 3.62)), "glow_cyan", smooth=False, xf=sword_xf)
        for k in range(7):
            rz = 1.45 + k * 0.72
            w_r = 0.22 + 0.015 * k
            mb.add(box((w_r, 0.055, 0.09), (0.0, sy * 0.125, rz)), "metal_gold_bright", smooth=False, xf=sword_xf)
            if k % 2 == 0:
                mb.add(box((w_r * 0.65, 0.06, 0.22), (0.0, sy * 0.128, rz + 0.34)),
                       "glow_cyan", smooth=False, xf=sword_xf)

    # --- 3. 华丽展翼青铜大剑格 ---
    mb.add(box((1.35, 0.44, 0.42), (0.0, 0.0, 6.52)), "metal_bronze_dark", smooth=False, xf=sword_xf)
    mb.add(box((1.48, 0.34, 0.18), (0.0, 0.0, 6.32)), "metal_gold_dark", smooth=False, xf=sword_xf)
    for sx in (-1, 1):
        w_pts = [
            Vector((sx * 0.56, 0.0, 6.52)),
            Vector((sx * 0.96, 0.0, 6.62)),
            Vector((sx * 1.24, 0.0, 6.92)),
            Vector((sx * 1.12, 0.0, 7.14)),
        ]
        mb.add(sweep(w_pts, [(0.22, 0.18), (0.18, 0.15), (0.12, 0.10), (0.03, 0.03)],
                     seg=6, smooth_sub=1), "metal_bronze", smooth=False, xf=sword_xf)
        w2 = [
            Vector((sx * 0.62, 0.0, 6.36)),
            Vector((sx * 0.98, 0.0, 6.22)),
            Vector((sx * 1.18, 0.0, 6.34)),
        ]
        mb.add(sweep(w2, [0.11, 0.08, 0.02], seg=4), "metal_gold_bright", smooth=False, xf=sword_xf)
    for sy in (-1, 1):
        gem = loft([(0.0, 0.22, 0.28), (0.12, 0.08, 0.12)], seg=6, cap_top=0.04)
        mb.add(gem, "glow_cyan", smooth=False,
               xf=sword_xf @ frame_matrix((0.0, sy * 0.21, 6.52), (0, sy, 0)))

    # --- 4. 缠布巨剑剑柄与镂空剑首环 ---
    mb.add(loft([(6.72, 0.22, 0.18), (7.45, 0.18, 0.15), (8.25, 0.20, 0.17)], seg=10),
           "grip_wrap", xf=sword_xf)
    for hz in (6.95, 7.28, 7.62, 7.96):
        ring = torus(0.20, 0.034, seg=14, rseg=4)
        ring.transform(T(0.0, 0.0, hz))
        mb.add(ring, "metal_bronze", smooth=False, xf=sword_xf)
    mb.add(loft([(8.20, 0.28, 0.22), (8.42, 0.34, 0.26), (8.54, 0.22, 0.18)], seg=8),
           "metal_gold_dark", smooth=False, xf=sword_xf)
    pom_ring = torus(0.38, 0.085, seg=18, rseg=6)
    pom_ring.transform(T(0.0, 0.0, 8.88) @ R('X', 90))
    mb.add(pom_ring, "metal_gold_bright", xf=sword_xf)
    mb.add(uvsphere(0.15, 8, 6), "glow_cyan", xf=sword_xf @ T(0.0, 0.0, 8.88))

    # --- 5. 双道倾斜悬浮发光符文剑环 ---
    ring_specs = [
        (3.45, 1.02, 22, -16, 8),
        (5.45, 0.88, -18, 20, 6),
    ]
    for rz, rad, rx_d, ry_d, n_nodes in ring_specs:
        rxf = sword_xf @ T(0.0, 0.0, rz) @ R('X', rx_d) @ R('Y', ry_d)
        mb.add(torus(rad, 0.036, seg=24, rseg=5), "glow_cyan", xf=rxf)
        for k in range(n_nodes):
            a = k * 2.0 * math.pi / n_nodes
            px, py = rad * math.cos(a), rad * math.sin(a)
            tab = box((0.15, 0.055, 0.22), (0, 0, 0))
            tab.transform(T(px, py, 0.0) @ R('Z', math.degrees(a) + 90))
            mb.add(tab, "metal_gold_bright", smooth=False, xf=rxf)

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 9. bamboo_cluster — 国风翠竹林丛 (~3.5m W x 3.5m D x 8.5m H)
# =============================================================================
def asset_bamboo_cluster():
    mb = MB("bamboo_cluster")
    rnd = random.Random(907)

    # --- 1. 苔石竹根土丘 (z = 0.0 .. 0.30m) ---
    mound = loft([(0.0, 0.98, 0.92), (0.14, 0.84, 0.78), (0.26, 0.48, 0.44)], seg=8)
    noise_displace(mound, 0.06, 1.5, seed_off=(2.3, 5.1, 0.0))
    mound.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
    mb.add(mound, "moss_green")
    for sd, pos, sz in ((91, (-0.64, -0.34, 0.0), (0.42, 0.32, 0.30)),
                        (92, (0.60, 0.36, 0.0), (0.38, 0.30, 0.25)),
                        (93, (0.18, -0.62, 0.0), (0.30, 0.25, 0.20))):
        rk = hull_geo(sd, sz, npts=10, flat_bottom=True)
        rk.transform(T(pos))
        mb.add(rk, lambda c, n, t: "moss_green" if n.z > 0.65 else "rock_grey", smooth=False)

    # --- 2. 7 竿优雅弯拱多节翡翠竹竿 (高 5.5m ~ 8.5m, 丛宽 ~3.8m) ---
    culms = [
        (0.04,  0.04, 8.50, 0.092, -35, 0.68, 9),
        (-0.38, -0.22, 7.75, 0.084, -145, 0.66, 8),
        (0.40, -0.16, 7.40, 0.080,  25, 0.64, 8),
        (-0.16, 0.40, 6.95, 0.078,  110, 0.62, 8),
        (0.32,  0.34, 6.50, 0.074,  62, 0.60, 7),
        (-0.48, 0.20, 5.95, 0.070,  165, 0.58, 7),
        (0.08, -0.44, 5.55, 0.068, -82, 0.56, 7),
    ]

    for ci, (bx, by, H, rb, ang_deg, lean_d, n_nodes) in enumerate(culms):
        ang = math.radians(ang_deg)
        ld = Vector((math.cos(ang), math.sin(ang), 0.0))
        side = Vector((-ld.y, ld.x, 0.0))

        def culm_pt(t):
            arch = (t ** 2.1) * lean_d
            sway = math.sin(t * math.pi) * 0.06 * (1 if ci % 2 == 0 else -1)
            z = H * t - 0.12 * (t ** 3.0) * lean_d
            return Vector((bx, by, max(0.0, z))) + ld * arch + side * sway

        pts = [culm_pt(i / n_nodes) for i in range(n_nodes + 1)]
        rads = [lerp(rb, rb * 0.36, i / n_nodes) for i in range(n_nodes + 1)]
        mb.add(sweep(pts, rads, seg=6, smooth_sub=0, cap0=True, cap1=True), "bamboo_jade")

        # 竹节凸环与精致水墨叶扇簇
        for ni in range(1, n_nodes + 1):
            t = ni / n_nodes
            p = pts[ni]
            r = rads[ni]
            tang = (pts[min(ni + 1, n_nodes)] - pts[max(ni - 1, 0)]).normalized()
            nxf = frame_matrix(p, tang)
            mb.add(loft([(-0.024, r * 1.20, r * 1.20),
                         (0.024,  r * 1.20, r * 1.20)], seg=6), "bamboo_node", smooth=False, xf=nxf)

            # 从中上段竹节萌发竹枝 + 舒展披针竹叶扇 (8-tri 闭合棱叶, 写意通透且省面!)
            if t >= 0.38:
                n_twigs = 2 if (ni == n_nodes or (ni + ci) % 2 == 0) else 1
                for ti in range(n_twigs):
                    twig_az = ang + (ti - 0.5) * 1.45 + rnd.uniform(-0.45, 0.45) + (ni % 2) * 0.85
                    td = Vector((math.cos(twig_az), math.sin(twig_az), 0.0))
                    t_len = rnd.uniform(0.42, 0.72) * lerp(1.05, 0.72, t)
                    t_up = rnd.uniform(0.22, 0.42)
                    p1 = p + td * (t_len * 0.55) + Vector((0, 0, t_up * 0.65))
                    p2 = p + td * t_len + Vector((0, 0, t_up))
                    mb.add(sweep([p, p2], [0.015, 0.006], seg=3, cap0=False, cap1=False), "bamboo_node")

                    for anc_i, anc in enumerate((p1, p2)):
                        n_leaves = 2 if anc_i == 0 else 4
                        for li in range(n_leaves):
                            fan_a = twig_az + (li - (n_leaves - 1) * 0.5) * 0.44 + rnd.uniform(-0.08, 0.08)
                            pitch = rnd.uniform(-22, 18) if anc_i == 1 else rnd.uniform(-28, 10)
                            roll = rnd.uniform(-20, 20)
                            llen = rnd.uniform(0.50, 0.78)
                            lw = llen * rnd.uniform(0.24, 0.30)
                            lf = lance_leaf_geo(llen, lw, thick=0.024, droop=llen * 0.24)
                            lxf = T(anc) @ R('Z', math.degrees(fan_a) - 90) @ R('X', pitch) @ R('Y', roll)
                            lf.transform(lxf)
                            is_light = (t > 0.62 and (li % 2 == 0 or anc_i == 1)) or (anc_i == 1 and li in (1, 2))
                            mb.add(lf, "bamboo_leaf_light" if is_light else "bamboo_leaf_dark", smooth=False)

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=50)


# =============================================================================
# 10. willow_blossom — 仙侠垂柳 / 灵樱古树 (~7.5m W x 7.5m D x 8.2m H)
# =============================================================================
def asset_willow_blossom():
    mb = MB("willow_blossom")
    rnd = random.Random(1012)

    # --- 1. 盘曲苍劲古树主干 + 5 条外展盘根 (z = 0.0 .. 4.4m) ---
    trunk = [
        (0.00,  0.00, 0.00),
        (0.14, -0.08, 0.95),
        (0.22,  0.12, 2.05),
        (0.06,  0.20, 3.18),
        (-0.08, 0.08, 4.35),
    ]
    tr_g = sweep(trunk, [0.76, 0.56, 0.48, 0.42, 0.34], seg=8, smooth_sub=1, cap0=True)
    tr_g.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
    mb.add(tr_g, "bark_brown")

    for k in range(5):
        a = math.radians(k * 72 + rnd.uniform(-14, 14))
        d = Vector((math.cos(a), math.sin(a), 0.0))
        side = Vector((-d.y, d.x, 0.0))
        reach = rnd.uniform(1.30, 1.75)
        r_pts = [
            Vector((0.06, 0.0, 1.15)) + d * 0.30,
            d * (reach * 0.45) + side * 0.15 + Vector((0, 0, 0.48)),
            d * (reach * 0.85) + side * 0.08 + Vector((0, 0, 0.12)),
            d * reach + Vector((0, 0, 0.03)),
        ]
        rg = sweep(r_pts, [(0.24, 0.28), (0.18, 0.22), (0.11, 0.11), (0.04, 0.03)],
                   seg=5, normals=Vector((0, 0, 1)), smooth_sub=1)
        rg.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
        mb.add(rg, "bark_ancient")

    # --- 2. 4 条舒展主枝 + 次枝 (托起浑然一体大伞状灵樱垂柳华盖) ---
    main_limbs = [
        (-40, 2.55, 1.95),
        (52,  2.45, 2.10),
        (142, 2.60, 1.90),
        (232, 2.40, 2.05),
    ]
    # 构建连贯丰满的多层云冠球群 (相互充分交叠融合, 绝不分裂成小孤块!)
    balls = [
        # 中心主华盖 (宽厚饱满, 衔接四向大枝)
        ((0.0,  0.0,  6.55), 2.25, (1.10, 1.08, 0.62)),
        ((0.05, 0.0,  7.45), 1.75, (1.05, 1.02, 0.56)),
        ((0.85, -0.55, 7.20), 1.45, (1.0, 0.98, 0.58)),
        ((-0.82, 0.58, 7.15), 1.45, (1.0, 0.98, 0.58)),
        ((-0.65, -0.70, 6.95), 1.38, (1.0, 0.96, 0.56)),
        ((0.70, 0.72, 7.00), 1.40, (1.0, 0.96, 0.56)),
    ]
    curtain_anchors = []

    p_fork = Vector(trunk[3])
    p_top = Vector(trunk[4])
    mb.add(sweep([p_top, p_top + Vector((0.10, -0.05, 1.25)), p_top + Vector((0.0, 0.02, 2.45))],
                 [0.32, 0.20, 0.09], seg=6, smooth_sub=1), "bark_brown")

    for li, (az, reach, rise) in enumerate(main_limbs):
        a = math.radians(az)
        d = Vector((math.cos(a), math.sin(a), 0.0))
        side = Vector((-d.y, d.x, 0.0))
        p0 = p_fork if li % 2 == 0 else p_top
        pts = [
            p0,
            p0 + d * (reach * 0.36) + side * 0.22 + Vector((0, 0, rise * 0.45)),
            p0 + d * (reach * 0.72) - side * 0.12 + Vector((0, 0, rise * 0.85)),
            p0 + d * reach + Vector((0, 0, rise)),
        ]
        mb.add(sweep(pts, [0.28, 0.21, 0.15, 0.09], seg=6, smooth_sub=1), "bark_brown")
        tip = pts[-1]

        # 次级分枝
        p_mid = pts[2]
        q_dir = (d * 0.62 + side * 0.78).normalized()
        q_tip = p_mid + q_dir * (reach * 0.48) + Vector((0, 0, 0.55))
        mb.add(sweep([p_mid, p_mid.lerp(q_tip, 0.5) + Vector((0, 0, 0.14)), q_tip],
                     [0.13, 0.09, 0.05], seg=5), "bark_brown")

        # 桥接内冠球 + 外展主冠球 + 侧向副冠球 (确保整树呈丰茂伞云!)
        mid_c = p0.lerp(tip, 0.55) + Vector((0, 0, 0.95))
        balls.append((tuple(mid_c), 1.72, (1.06, 1.02, 0.58)))
        tip_c = tip + Vector((0, 0, 0.55))
        balls.append((tuple(tip_c), 1.82, (1.06, 1.02, 0.56)))
        q_c = q_tip + Vector((0, 0, 0.42))
        balls.append((tuple(q_c), 1.56, (1.02, 1.0, 0.56)))
        out_c = tip + d * 0.62 + Vector((0, 0, 0.22))
        balls.append((tuple(out_c), 1.32, (1.0, 0.98, 0.55)))

        # 将每条垂柳花蔓起点直接锚定在各云球腹心正下方 (绝无一丝悬空缝隙!)
        for anc_c, r_sp, n_c in ((tip_c, 0.88, 4), (q_c, 0.70, 2), (out_c, 0.62, 2)):
            for k in range(n_c):
                ka = rnd.uniform(0.0, 2.0 * math.pi)
                off = Vector((math.cos(ka), math.sin(ka), 0.0)) * rnd.uniform(0.25, r_sp)
                p_anc = Vector((anc_c.x + off.x, anc_c.y + off.y, anc_c.z - 0.12))
                kd = Vector((p_anc.x, p_anc.y, 0.0)).normalized()
                curtain_anchors.append((p_anc, kd))

    # 生成柔顺饱满的灵樱云冠 (高分辨率 metaball + 柔和减面保留圆润云感)
    canopy = metaball_geo(balls, resolution=0.30, threshold=0.52)
    zmax = max(v.z for v in canopy.verts)
    if zmax > 8.28:
        sc_z = (8.22 - 4.6) / (zmax - 4.6)
        canopy.map_verts(lambda v: (v.x, v.y, 4.6 + (v.z - 4.6) * sc_z if v.z > 4.6 else v.z))
    canopy = decimate(canopy, 0.30)

    def blossom_canopy_mat(c, n, t):
        if n.z > 0.34:
            return "sakura_light"
        if n.z < -0.32:
            return "willow_jade" if c.z < 6.0 else "sakura_petal"
        return "sakura_petal"

    mb.add(canopy, blossom_canopy_mat)

    # --- 3. 32 道丰盈随风垂坠柳帘 / 灵樱花蔓 (成簇错落 + 柔和拂风曲线 + 发光仙粉梢) ---
    for ci, (anc, out_d) in enumerate(curtain_anchors):
        drop = rnd.uniform(2.10, 3.65)
        if anc.z - drop < 1.65:
            drop = max(1.30, anc.z - 1.65)
        sway_side = Vector((-out_d.y, out_d.x, 0.0)) * rnd.uniform(-0.26, 0.26)
        out_flare = out_d * rnd.uniform(0.14, 0.36)
        # 优雅微拂风弧线
        v_pts = [
            anc + Vector((0, 0, 0.32)),  # 起点深扎云冠内部
            anc + out_flare * 0.32 + sway_side * 0.28 + Vector((0, 0, -drop * 0.28)),
            anc + out_flare * 0.68 + sway_side * 0.72 + Vector((0, 0, -drop * 0.64)),
            anc + out_flare + sway_side * 0.95 + Vector((0, 0, -drop)),
        ]
        # 丰满柳叶帘片 (上部宽厚连贯, 中下部轻盈收尖)
        w0 = rnd.uniform(0.18, 0.25)
        rads = [(w0 * 0.95, 0.075), (w0, 0.068), (w0 * 0.72, 0.048), (0.018, 0.018)]
        c_mat = "willow_light" if ci % 3 == 0 else ("willow_jade" if ci % 3 == 1 else "sakura_petal")
        mb.add(sweep(v_pts, rads, seg=4, normals=out_d, smooth_sub=0), c_mat, smooth=False)
        # 发光仙粉灵珠垂坠于一半柳梢
        if ci % 2 == 0:
            mb.add(uvsphere(0.088, 5, 4), "glow_gold", xf=T(v_pts[-1] + Vector((0, 0, -0.05))))

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=52)


# =============================================================================
# 11. cliff_arch_rock — 国风太湖石 / 层岩奇石假山 (~6.5m W x 4.8m D x 5.4m H)
# =============================================================================
def _strata_pillar(seed, base_pos, height, rx, ry, lean=(0.0, 0.0), seg=9, nz=6):
    """分层折面太湖/仙侠奇岩柱体 (棱角分明, 适配三渲二硬朗山石笔触)。"""
    rnd = random.Random(seed)
    ang_j = [rnd.uniform(-0.18, 0.18) for _ in range(seg)]
    rad_j = [rnd.uniform(0.76, 1.18) for _ in range(seg)]
    bx, by, bz = base_pos
    g = Geo()
    for j in range(nz + 1):
        t = j / nz
        z = bz + t * height
        step = 1.0 + 0.14 * math.sin(t * 4.5 * math.pi + seed)
        taper = lerp(1.08, 0.72, t) * step
        cx = bx + lean[0] * (t ** 1.3)
        cy = by + lean[1] * (t ** 1.3)
        for i in range(seg):
            a = 2.0 * math.pi * i / seg + ang_j[i]
            n = 1.0 + 0.12 * math.sin(j * 1.9 + i * 2.1 + seed)
            g.verts.append(Vector((cx + rx * taper * rad_j[i] * n * math.cos(a),
                                   cy + ry * taper * rad_j[i] * n * math.sin(a), z)))
    for j in range(nz):
        for i in range(seg):
            i1 = (i + 1) % seg
            g.faces.append((j * seg + i, j * seg + i1, (j + 1) * seg + i1, (j + 1) * seg + i))
            g.tags.append("side")
    ci_b = len(g.verts)
    g.verts.append(Vector((bx, by, bz)))
    for i in range(seg):
        g.faces.append((ci_b, (i + 1) % seg, i))
        g.tags.append("bottom")
    base = nz * seg
    top_c = sum(g.verts[base:base + seg], Vector()) / seg
    top_c.z += height * 0.05
    ci_t = len(g.verts)
    g.verts.append(top_c)
    for i in range(seg):
        g.faces.append((ci_t, base + i, base + (i + 1) % seg))
        g.tags.append("top")
    return g


def asset_cliff_arch_rock():
    mb = MB("cliff_arch_rock")

    def cliff_mat(c, n, t):
        # 斑驳自然的苔藓岩帽 (保留硬朗太湖石露骨灰白岩棱!)
        moss_n = noise.noise(c * 0.65 + Vector((1.7, 3.1, 0.4)))
        if n.z > 0.72 and c.z > 0.55 and moss_n > -0.18:
            return "moss_green" if moss_n > 0.12 else "peak_green"
        if n.z > 0.24:
            return "cliff_stone_light"
        if n.z < -0.22:
            return "cliff_stone_dark"
        return "cliff_stone_mid"

    # --- 1. 左侧主峰崖石 (x ≈ -2.0, 高 4.35m, 带挑出层岩肩台) ---
    left_main = _strata_pillar(1101, (-1.95, 0.05, 0.0), 4.25, 1.38, 1.55, lean=(0.25, -0.15), seg=9, nz=6)
    mb.add(left_main, cliff_mat, smooth=False)
    left_sub = _strata_pillar(1102, (-2.45, -0.82, 0.0), 2.55, 0.92, 0.98, lean=(-0.35, -0.22), seg=7, nz=4)
    mb.add(left_sub, cliff_mat, smooth=False)
    left_back = _strata_pillar(1103, (-1.65, 1.32, 0.0), 3.10, 1.15, 0.98, lean=(0.20, 0.28), seg=8, nz=5)
    mb.add(left_back, cliff_mat, smooth=False)

    # --- 2. 右侧副峰石墩 (x ≈ +2.05, 高 3.15m, 与左峰间留出宽敞穿山石洞!) ---
    right_main = _strata_pillar(1104, (2.05, -0.10, 0.0), 3.15, 1.25, 1.35, lean=(-0.38, 0.12), seg=8, nz=5)
    mb.add(right_main, cliff_mat, smooth=False)
    right_low = _strata_pillar(1105, (2.52, 0.85, 0.0), 1.95, 0.85, 0.95, lean=(0.22, 0.18), seg=7, nz=4)
    mb.add(right_low, cliff_mat, smooth=False)

    # --- 3. 层叠折面天然穿山石拱桥 (多块棱角岩层交错咬合, 告别圆管感!) ---
    arch_blocks = [
        (1120, (1.18, 1.02, 0.72), (-1.22, -0.12, 3.68), (8,  -16, 12)),
        (1121, (1.16, 0.96, 0.66), (-0.12, -0.10, 3.92), (-6,  10, -8)),
        (1122, (1.14, 0.94, 0.68), ( 0.95, -0.06, 3.55), (10,  22, 18)),
        (1123, (1.02, 0.96, 0.72), ( 1.68, -0.08, 2.95), (-5,  28, -14)),
        # 拱桥背脊错落层岩片 (强化国风皴法轮廓)
        (1124, (0.85, 0.76, 0.54), (-0.52,  0.34, 4.18), (6,  -12, 24)),
        (1125, (0.72, 0.68, 0.44), ( 0.58, -0.32, 3.88), (-8,  16, -20)),
    ]
    for sd, sz, pos, (rx, ry, rz) in arch_blocks:
        rk = hull_geo(sd, sz, npts=20, flat_bottom=False)
        rk.transform(T(pos) @ R('Z', rz) @ R('Y', ry) @ R('X', rx))
        mb.add(rk, cliff_mat, smooth=False)

    # 底部散落阶石与峭壁挑岩块
    accent_rocks = [
        (1110, (0.95, 0.75, 0.82), (-2.35, 1.12, 0.0), 20),
        (1111, (0.88, 0.78, 0.68), (1.72, -1.35, 0.0), -35),
        (1112, (0.72, 0.60, 0.56), (-0.88, -1.55, 0.0), 12),
        (1113, (0.65, 0.55, 0.45), (0.92, 1.48, 0.0), 48),
        (1114, (1.15, 0.88, 0.52), (-1.75, -0.35, 3.78), -14),
    ]
    for sd, sz, pos, rot in accent_rocks:
        rk = hull_geo(sd, sz, npts=16, flat_bottom=(pos[2] < 0.1))
        rk.transform(T(pos) @ R('Z', rot))
        mb.add(rk, cliff_mat, smooth=False)

    # --- 4. 峭壁肩头探出的盘曲迎客盆景古松 (z = 3.90 .. 5.55m) ---
    pine_base = Vector((-1.62, -0.18, 3.94))
    bonsai_trunk = [
        pine_base,
        pine_base + Vector((0.36, -0.16, 0.46)),
        pine_base + Vector((0.94, -0.26, 0.78)),
        pine_base + Vector((1.62, -0.16, 0.94)),
        pine_base + Vector((2.16, -0.04, 1.06)),
    ]
    mb.add(sweep(bonsai_trunk, [0.19, 0.145, 0.115, 0.08, 0.045], seg=6, smooth_sub=1), "bark_brown")
    b_up = [
        bonsai_trunk[1],
        bonsai_trunk[1] + Vector((-0.24, 0.18, 0.58)),
        bonsai_trunk[1] + Vector((-0.06, 0.24, 1.02)),
    ]
    mb.add(sweep(b_up, [0.105, 0.072, 0.04], seg=5, smooth_sub=1), "bark_brown")
    b_low = [
        bonsai_trunk[2],
        bonsai_trunk[2] + Vector((0.28, -0.54, -0.10)),
        bonsai_trunk[2] + Vector((0.56, -0.84, -0.02)),
    ]
    mb.add(sweep(b_low, [0.085, 0.058, 0.032], seg=5), "bark_brown")
    b_back = [
        bonsai_trunk[2],
        bonsai_trunk[2] + Vector((0.18, 0.48, 0.22)),
        bonsai_trunk[2] + Vector((0.42, 0.76, 0.34)),
    ]
    mb.add(sweep(b_back, [0.08, 0.052, 0.030], seg=5), "bark_brown")

    # 5 层国画云片松针盘 (pine_light 上面 / pine_dark 下面)
    pad_specs = [
        (b_up[-1] + Vector((0.0, 0.0, 0.12)), 0.78, 0.30, 1),
        (bonsai_trunk[3] + Vector((-0.12, 0.14, 0.22)), 0.84, 0.28, 2),
        (bonsai_trunk[-1] + Vector((0.12, 0.04, 0.15)), 0.72, 0.26, 3),
        (b_low[-1] + Vector((0.06, -0.05, 0.10)), 0.62, 0.24, 4),
        (b_back[-1] + Vector((0.04, 0.06, 0.10)), 0.60, 0.22, 5),
    ]
    for pc, pr, ph, sd in pad_specs:
        pg = icosphere(1.0, subdiv=2)
        pg.transform(T(pc) @ S(pr, pr * 0.86, ph))
        noise_displace(pg, pr * 0.14, 2.0 / pr, seed_off=(sd * 2.7, sd * 1.3, 0.0), center=pc)
        zcut = pc.z - ph * 0.52
        pg.map_verts(lambda v: (v.x, v.y, max(v.z, zcut)))
        mb.add(pg, two_tone("pine_light", "pine_dark", 0.20))

    # 崖脚点缀几丛岩缝翠草叶
    for gx, gy, gz, sc in ((-1.10, -1.25, 0.42, 0.55), (1.35, -1.05, 0.48, 0.50), (2.25, 0.45, 1.85, 0.48)):
        for k in range(5):
            ang_g = k * 72.0 + gx * 30.0
            lf = lance_leaf_geo(0.55 * sc, 0.14 * sc, thick=0.02 * sc, droop=0.16 * sc)
            lf.transform(T(gx, gy, gz) @ R('Z', ang_g) @ R('X', 38))
            mb.add(lf, "grass_light" if k % 2 == 0 else "grass_green", smooth=False)

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=32)


# =============================================================================
# 12. lotus_pond_prop — 白玉灵莲池 / 香炉灵莲组 (~4.2m W x 4.2m D x 1.8m H)
# =============================================================================
def _add_blooming_lotus(mb, base_pos, stem_top, scale=1.0, tilt_deg=8.0, tilt_az=0.0):
    """带弯茎、两层 8 瓣立体粉色灵莲花冠 + 发光金莲蓬花心。"""
    p0, p1 = Vector(base_pos), Vector(stem_top)
    pm = p0.lerp(p1, 0.5) + Vector((0.06 * scale, -0.04 * scale, 0.04 * scale))
    mb.add(sweep([p0, pm, p1], [0.032 * scale, 0.026 * scale, 0.024 * scale], seg=6, smooth_sub=1), "lotus_pad")
    fxf = T(p1) @ R('Z', tilt_az) @ R('X', tilt_deg)
    mb.add(loft([(0.0, 0.04 * scale, 0.04 * scale), (0.06 * scale, 0.11 * scale, 0.11 * scale)], seg=8),
           "lotus_pad_light", xf=fxf)
    for k in range(8):
        a = k * 45.0
        pet = lotus_petal_geo(0.46 * scale, 0.26 * scale, cup=0.14 * scale, curl=0.04 * scale, thick=0.026 * scale)
        pet.transform(T(0.0, 0.0, 0.05 * scale) @ R('Z', a) @ R('X', 22))
        mb.add(pet, "sakura_petal", xf=fxf)
    for k in range(8):
        a = k * 45.0 + 22.5
        pet = lotus_petal_geo(0.35 * scale, 0.20 * scale, cup=0.16 * scale, curl=0.02 * scale, thick=0.022 * scale)
        pet.transform(T(0.0, 0.0, 0.07 * scale) @ R('Z', a) @ R('X', 48))
        mb.add(pet, "sakura_light", xf=fxf)
    mb.add(loft([(0.06 * scale, 0.08 * scale, 0.08 * scale),
                 (0.18 * scale, 0.14 * scale, 0.14 * scale),
                 (0.22 * scale, 0.11 * scale, 0.11 * scale)], seg=10), "glow_gold", xf=fxf)
    mb.add(torus(0.15 * scale, 0.022 * scale, seg=12, rseg=4), "metal_gold_bright",
           xf=fxf @ T(0.0, 0.0, 0.15 * scale))


def asset_lotus_pond_prop():
    mb = MB("lotus_pond_prop")
    ph = math.pi / 8.0

    # --- 1. 雕花汉白玉八角莲池 (边对边 ~4.2m, z = 0.0 .. 0.62m) ---
    mb.add(loft([(0.00, 2.26, 2.26), (0.16, 2.24, 2.24)], seg=8, phase=ph), "jade_marble_shade", smooth=False)
    mb.add(loft_shell([
        (0.14, 2.16, 2.16),
        (0.50, 2.14, 2.14),
        (0.58, 2.22, 2.22),
    ], thick=0.28, seg=8, cap_top=False, phase=ph), "jade_marble", smooth=False)
    for k in range(8):
        a = k * math.pi * 0.25 + ph
        px, py = 2.14 * math.cos(a), 2.14 * math.sin(a)
        mb.add(box((0.13, 0.13, 0.44), (px, py, 0.34)), "metal_gold_dark", smooth=False)
        mb.add(uvsphere(0.10, 6, 4), "jade_marble", xf=T(px * 0.96, py * 0.96, 0.64))

    # --- 2. 盈润青碧灵池水面 (glow_cyan + 灵气涟漪环) ---
    water_z = 0.46
    mb.add(loft([(0.16, 1.95, 1.95), (water_z, 1.95, 1.95)], seg=8, phase=ph), "glow_cyan", smooth=False)
    for wr in (0.72, 1.24, 1.66):
        rip = torus(wr, 0.014, seg=24, rseg=4)
        rip.transform(T(-0.08, 0.06, water_z + 0.008))
        mb.add(rip, "glow_soul")

    # --- 3. 8 片带缺口翡翠荷叶 (浮于水面 z = 0.47 .. 0.54m) ---
    pads = [
        ((-0.66, -0.62, 0.49), 0.60, 35,  "lotus_pad",       1),
        (( 0.62, -0.70, 0.48), 0.56, 140, "lotus_pad_light", 2),
        ((-0.88,  0.48, 0.50), 0.64, -50, "lotus_pad_light", 3),
        (( 0.78,  0.42, 0.49), 0.58, 210, "lotus_pad",       4),
        (( 0.04, -1.04, 0.48), 0.48, 95,  "lotus_pad",       5),
        (( 0.14,  0.94, 0.50), 0.54, -120,"lotus_pad_light", 6),
        ((-0.18,  0.08, 0.52), 0.50, 15,  "lotus_pad_light", 7),
        (( 1.15, -0.10, 0.48), 0.42, 175, "lotus_pad",       8),
    ]
    for (px, py, pz), rad, rot_d, mat, sd in pads:
        pg = notched_lotus_pad_geo(rad, thick=0.032, notch_deg=28.0, seg=14, cup=0.042, wave=0.015, seed=sd)
        pg.transform(T(px, py, pz) @ R('Z', rot_d))
        mb.add(pg, mat)

    # --- 4. 3 朵盛放多瓣粉金灵莲 + 2 支含苞灵莲花蕾 ---
    _add_blooming_lotus(mb, (-0.12,  0.04, 0.44), (-0.06,  0.08, 1.08), scale=1.12, tilt_deg=6,  tilt_az=-20)
    _add_blooming_lotus(mb, ( 0.72, -0.30, 0.44), ( 0.78, -0.36, 0.78), scale=0.86, tilt_deg=14, tilt_az=45)
    _add_blooming_lotus(mb, (-0.76, -0.22, 0.44), (-0.86, -0.28, 0.86), scale=0.82, tilt_deg=12, tilt_az=-120)

    for bp, tp in (((0.28, 0.66, 0.44), (0.36, 0.74, 0.96)),
                   ((-0.48, 0.70, 0.44), (-0.56, 0.78, 0.84))):
        mb.add(sweep([Vector(bp), Vector(tp)], [0.022, 0.018], seg=5), "lotus_pad")
        mb.add(loft([(0.0, 0.03, 0.03), (0.10, 0.11, 0.11), (0.24, 0.08, 0.08), (0.32, 0.01, 0.01)],
                    seg=8, smooth_sub=1), "sakura_petal", xf=T(tp) @ R('X', 12))

    # --- 5. 池畔白玉雕花香炉墩 + 袅袅灵烟 (置于池沿 +Y/+X 侧, z 达 ~1.82m) ---
    ix, iy = 1.38, 1.38
    mb.add(loft([(0.54, 0.38, 0.38, ix, iy),
                 (0.70, 0.34, 0.34, ix, iy),
                 (0.92, 0.25, 0.25, ix, iy),
                 (1.06, 0.36, 0.36, ix, iy),
                 (1.12, 0.34, 0.34, ix, iy)], seg=8), "jade_marble", smooth=False)
    mb.add(loft([(1.12, 0.19, 0.19, ix, iy),
                 (1.22, 0.27, 0.27, ix, iy),
                 (1.36, 0.26, 0.26, ix, iy),
                 (1.42, 0.22, 0.22, ix, iy),
                 (1.46, 0.25, 0.25, ix, iy)], seg=12), "metal_bronze")
    for s_ear in (-1, 1):
        mb.add(torus(0.075, 0.022, seg=10, rseg=4), "metal_gold_bright",
               xf=T(ix + s_ear * 0.26, iy - s_ear * 0.02, 1.35) @ R('X', 90))
    mb.add(loft([(1.42, 0.16, 0.16, ix, iy), (1.47, 0.14, 0.14, ix, iy)], seg=10), "glow_amber")
    for dx, dy, tilt in ((-0.04, 0.02, -8), (0.0, 0.0, 0), (0.04, -0.02, 9)):
        mb.add(cylinder(0.010, 0.0, 0.22, seg=5), "timber_dark",
               xf=T(ix + dx, iy + dy, 1.45) @ R('Y', tilt))
    wisp1 = [
        Vector((ix, iy, 1.54)),
        Vector((ix - 0.06, iy + 0.04, 1.64)),
        Vector((ix + 0.05, iy - 0.03, 1.74)),
        Vector((ix - 0.02, iy + 0.02, 1.82)),
    ]
    mb.add(sweep(wisp1, [0.024, 0.038, 0.032, 0.0], seg=6, smooth_sub=1), "glow_soul")

    ground_mb(mb, 0.0)
    mb.build((0, 0, 0), smooth_angle=40)


# =============================================================================
ASSETS = [
    ("hall_grand", asset_hall_grand),
    ("courtyard_house", asset_courtyard_house),
    ("stone_wall_arch", asset_stone_wall_arch),
    ("ancient_statue", asset_ancient_statue),
    ("market_cart", asset_market_cart),
    ("weapons_rack", asset_weapons_rack),
    ("alchemy_furnace_prop", asset_alchemy_furnace_prop),
    ("giant_sword_monument", asset_giant_sword_monument),
    ("bamboo_cluster", asset_bamboo_cluster),
    ("willow_blossom", asset_willow_blossom),
    ("cliff_arch_rock", asset_cliff_arch_rock),
    ("lotus_pond_prop", asset_lotus_pond_prop),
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
    print("\n==== SCENE PROPS SUMMARY ====")
    for name, tris, size, sz, mn, mx in report:
        print("  %-22s %6d tris  %7.1f KB  bbox=(%.2f x %.2f x %.2f)  z=[%.2f, %.2f]" % (
            name, tris, size / 1024, sz.x, sz.y, sz.z, mn.z, mx.z))


if __name__ == "__main__":
    main()
