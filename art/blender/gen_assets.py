"""
gen_assets.py — 《六界问道》全部程序化 3D 美术资源生成脚本 (Blender 5.x, 无界面运行)

用法:
    blender -b --factory-startup -P gen_assets.py -- --out <glb输出目录> [--blend <blend目录>] [--only a,b,c]

每个资源一个函数 asset_<name>() ; 共享工具在本文件上半部分 (原 lib_mesh 部分)。
坐标约定: Blender Z 向上, 1 单位 = 1 米, 正面朝 -Y; 导出 glTF 时转换为 +Y 向上。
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
from lib_mesh import *  # noqa: F401,F403  (开发期; 最终版合并为单文件)

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
DEFAULT_OUT = os.path.join(PROJECT, "game", "assets", "models")
DEFAULT_BLEND = os.path.join(HERE, "blend")


def clamp01(x):
    return max(0.0, min(1.0, x))


def geo_filter(g, keep):
    """保留 keep(center) 为真的面。"""
    faces, tags = [], []
    for f, t in zip(g.faces, g.tags):
        c = sum((g.verts[i] for i in f), Vector()) / len(f)
        if keep(c):
            faces.append(f)
            tags.append(t)
    g.faces, g.tags = faces, tags
    return g


def bevel_geo(g, offset, segs=1):
    bm = g.to_bm()
    bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=offset, segments=segs,
                    affect='EDGES', profile=0.5, clamp_overlap=True)
    return geo_from_bm(bm)


def oriented_box(p0, p1, depth, height, zc=None, bevel=0.0):
    """沿 p0->p1 (水平) 的长方体梁, 截面 depth(水平) x height(竖直)。"""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    L = Vector((d.x, d.y)).length
    ang = math.atan2(d.y, d.x)
    mid = (p0 + p1) * 0.5
    g = box((L, depth, height), (0, 0, 0), bevel=bevel)
    g.transform(T(mid.x, mid.y, mid.z if zc is None else zc) @ Matrix.Rotation(ang, 4, 'Z'))
    return g


def ring_at(rings, z):
    rs = sorted(rings, key=lambda r: r[0])
    if z <= rs[0][0]:
        return rs[0]
    for a, b in zip(rs, rs[1:]):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(lerp(x, y, t) for x, y in zip(a, b))
    return rs[-1]


# AX: 把沿 +Z 放样的形体转到沿 +Y (兵器剑身方向)
AX = R('X', -90)


# =============================================================================
# 角色 (正道剑修 / 魔修) —— 刚体分件, 每件原点在关节处
# =============================================================================
CHAR_CFG = {
    "cultivator_sword": dict(
        style="righteous", scale=(1.0, 1.0), chest=1.0,
        robe="robe_white", trim="trim_azure", inner="robe_inner", belt="belt_azure",
        hair="hair_black", skin="skin", boot="boot_black", eye="eye_dark", brow="hair_black",
        sleeve_flare=1.0, cuff="trim_azure", eye_w=0.020, eye_h=0.0155, eye_tilt=6.0,
    ),
    "demon_cultivator": dict(
        style="demon", scale=(1.07, 1.06), chest=1.08,
        robe="robe_black", trim="trim_crimson", inner="robe_inner_red", belt="trim_crimson",
        hair="hair_darkred", skin="skin_pale", boot="boot_black", eye="glow_purple", brow="hair_darkred",
        sleeve_flare=0.55, cuff="armor_black", eye_w=0.020, eye_h=0.0115, eye_tilt=13.0,
    ),
}

HEAD_Z = 1.46     # 颈根 (Head 原点)
SHOULDER_Z = 1.385
HIP_JOINT_Z = 0.90
HIPS_Z = 0.95
ROBE_Z = 1.00
LEG_X = 0.09
ARM_X = 0.192


def surf_path(surf, specs, off, sub=2):
    """specs: [(角度deg, z)] 沿躯干表面的路径 -> (点, 法线)"""
    specs = cr_interp(specs, sub)
    pts, nrms = [], []
    for a, z in specs:
        loc, n = surf.radial(z, a)
        if loc is None:
            continue
        pts.append(loc + n * off)
        nrms.append(n)
    return pts, nrms


def front_path(surf, specs, off, sub=2):
    """specs: [(x, z)] 从正面投射到曲面 -> (点, 法线)"""
    specs = cr_interp(specs, sub)
    pts, nrms = [], []
    for x, z in specs:
        loc, n = surf.front(x, z)
        if loc is None:
            continue
        pts.append(loc + n * off)
        nrms.append(n)
    return pts, nrms


HEAD_RINGS_BASE = [
    (.055, .014, .014, 0, -.050),
    (.070, .040, .040, 0, -.040),
    (.095, .066, .068, 0, -.024),
    (.128, .085, .088, 0, -.012),
    (.165, .096, .100, 0, -.002),
    (.205, .100, .105, 0, .004),
    (.245, .094, .101, 0, .009),
    (.280, .074, .083, 0, .012),
    (.305, .036, .040, 0, .012),
]


def build_sculpted_head(head_z=HEAD_Z, rx_scale=1.0, ry_scale=1.0, nose_scale=1.0, chin_sharp=1.0):
    """生成带立体鼻梁、眉弓/眼窝起伏与柔和唇部/下颌塑形的国漫头部网格。"""
    head_rings = [
        (head_z + z, rx * rx_scale, ry * ry_scale, cx, cy)
        for z, rx, ry, cx, cy in HEAD_RINGS_BASE
    ]
    # seg=24 (可被 4 整除) 确保正前方 -Y 存在精确中线顶点，雕刻对称挺拔鼻梁与双唇
    head_g = loft(head_rings, seg=24, cap_bottom=0.004, cap_top=0.008, smooth_sub=1)

    def sculpt(v):
        if v.y >= -0.02:
            return v
        zr = v.z - head_z
        ax = abs(v.x)
        dy = 0.0
        dz = 0.0
        # 1. 细腻立体鼻梁与微翘鼻尖（无独立网格描边黑圈，赛璐璐光影自然过渡）
        if 0.104 < zr < 0.198 and ax < 0.036 * rx_scale:
            gx = math.exp(-(v.x / (0.0124 * rx_scale)) ** 2)
            if zr <= 0.128:
                gz = math.exp(-((0.128 - zr) / 0.0110) ** 2)
            else:
                gz = (0.44 + 0.56 * math.exp(-((zr - 0.128) / 0.034) ** 2)) * clamp01((0.198 - zr) / 0.024)
            dy -= 0.0148 * nose_scale * gx * gz
            dz += 0.0024 * nose_scale * gx * math.exp(-((zr - 0.129) / 0.010) ** 2)
        # 2. 柔和眉骨微隆与浅眼窝平面
        if 0.132 < zr < 0.222 and ax < 0.078 * rx_scale:
            dy -= 0.0030 * math.exp(-((zr - 0.198) / 0.014) ** 2) * math.exp(-((ax - 0.034 * rx_scale) / (0.028 * rx_scale)) ** 2)
            dy += 0.0026 * math.exp(-((zr - 0.160) / 0.018) ** 2) * math.exp(-((ax - 0.038 * rx_scale) / (0.020 * rx_scale)) ** 2)
        # 3. 轻盈唇峰与下颌线条
        if 0.056 < zr < 0.114 and ax < 0.036 * rx_scale:
            lx = math.exp(-(v.x / (0.021 * rx_scale)) ** 2)
            dy -= 0.0038 * lx * (math.exp(-((zr - 0.095) / 0.0055) ** 2) + 0.92 * math.exp(-((zr - 0.086) / 0.0060) ** 2))
            dy += 0.0014 * lx * math.exp(-((zr - 0.091) / 0.0030) ** 2)
            dy -= 0.0024 * chin_sharp * math.exp(-(v.x / (0.022 * rx_scale)) ** 2) * math.exp(-((zr - 0.068) / 0.012) ** 2)
        return Vector((v.x, v.y + dy, v.z + dz))

    head_g.map_verts(sculpt)
    return head_g


def add_anime_face(mb, hs, cfg, head_z=HEAD_Z, rx_scale=1.0):
    """在已构建的头部曲面上叠加精细动漫眉眼、双高光、微笑/冷峻唇线与额饰/抹额。"""
    demon = cfg.get("style") == "demon"
    ew, eh, et = cfg["eye_w"], cfg["eye_h"], cfg["eye_tilt"]
    eye_mat = cfg["eye"]
    lash_mat = cfg.get("lash", cfg["brow"])
    glow_eye = eye_mat.startswith("glow_")
    slit_pupil = cfg.get("eye_slit", False)
    ez = head_z + 0.160
    ex = 0.038 * rx_scale

    # 1. 精致分层眼睛（眼白/虹膜/竖瞳/双高光 + 上下睫毛 + 剑眉/柳眉）
    for s in (1, -1):
        loc, n = hs.front(s * ex, ez)
        if loc is None:
            continue
        M_ = frame_matrix(loc - n * 0.0012, n)
        if not glow_eye:
            # 眼白底衬 + 彩色/墨玉虹膜
            mb.add(disc_shape(ew * 1.18, eh * 0.88, 12, 0.0024, s * et), "eye_white", xf=M_)
            mb.add(disc_shape(ew * 0.85, eh * 0.95, 12, 0.0028, s * et), eye_mat, xf=M_ @ T(0, 0, 0.0004))
            if slit_pupil:
                mb.add(disc_shape(ew * 0.23, eh * 0.80, 10, 0.0029, s * et), "eye_dark", xf=M_ @ T(0, 0, 0.0008))
            # 双高光点睛
            hl1 = disc_shape(0.0046, 0.0046, 8, 0.0030)
            mb.add(hl1, "eye_white", xf=M_ @ T(0.0052, 0.0044, 0.0011))
            hl2 = disc_shape(0.0022, 0.0022, 6, 0.0030)
            mb.add(hl2, "eye_white", xf=M_ @ T(-0.0046, -0.0038, 0.0011))
        else:
            mb.add(disc_shape(ew * 1.06, eh * 0.96, 12, 0.0032, s * et), eye_mat, xf=M_)

        # 精致弧形上眼线（带眼尾飞梢）
        lash = []
        for k in range(7):
            u = k / 6
            x = s * (0.014 + 0.050 * u) * rx_scale
            wing = 0.0025 * max(0.0, u - 0.72) / 0.28 if cfg.get("lash_wing", False) else 0.0
            z = ez + eh * 0.84 + 0.0042 * math.sin(math.pi * u) + (u - 0.45) * 0.048 * math.tan(math.radians(et)) + wing
            lash.append((x, z))
        pts, nrms = front_path(hs, lash, 0.0013, sub=0)
        if len(pts) >= 2:
            lw = [0.0022, 0.0042, 0.0054, 0.0056, 0.0050, 0.0038, 0.0018][:len(pts)]
            mb.add(ribbon(pts, nrms, lw, 0.0036), lash_mat)

        # 柔和下眼尾细睫毛（提升三渲二近景眼神清晰度）
        if not glow_eye:
            low_lash = []
            for k in range(4):
                u = k / 3
                x = s * (0.032 + 0.028 * u) * rx_scale
                z = ez - eh * 0.82 + (u - 0.2) * 0.022 * math.tan(math.radians(et))
                low_lash.append((x, z))
            lpts, lnrms = front_path(hs, low_lash, 0.0010, sub=0)
            if len(lpts) >= 2:
                mb.add(ribbon(lpts, lnrms, [0.0010, 0.0018, 0.0016, 0.0009][:len(lpts)], 0.0024), lash_mat)

        # 眉形（可配粗细、眉峰弧度、上挑角度）
        brow_thick = cfg.get("brow_thick", 0.0068)
        brow_arch = cfg.get("brow_arch", 0.0062)
        brow_tilt = cfg.get("brow_tilt", 0.0105 if demon else 0.0050)
        brow_len = cfg.get("brow_len", 0.053)
        brow = []
        for k in range(7):
            u = k / 6
            x = s * (0.016 + brow_len * u) * rx_scale
            z = ez + 0.043 + brow_arch * math.sin(math.pi * (u ** 0.85)) + u * brow_tilt
            brow.append((x, z))
        pts, nrms = front_path(hs, brow, 0.0014, sub=0)
        if len(pts) >= 2:
            wl = [brow_thick * (0.72 + 0.28 * math.sin(math.pi * min(1.0, i / (len(pts) - 1) * 1.15)))
                  * (1.0 - 0.62 * (i / (len(pts) - 1)) ** 1.4) for i in range(len(pts))]
            mb.add(ribbon(pts, nrms, wl, 0.0038), cfg["brow"])

    # 2. 柔美唇线与柔和下唇弧度（女修饱满樱唇 / 男修俊朗利落唇线）
    lip_mat = cfg.get("lip", "mouth")
    lip_soft_mat = cfg.get("lip_soft", "lip_soft")
    full_lips = cfg.get("full_lips", False)
    smile = cfg.get("mouth_smile", -0.0012 if demon else 0.0014)
    mw = cfg.get("mouth_w", 0.0145) * rx_scale
    mz = head_z + 0.0920
    mouth_spec = [
        (-mw, mz + smile), (-mw * 0.58, mz + 0.0004), (-mw * 0.24, mz + 0.0009),
        (0.0, mz - 0.0005),
        (mw * 0.24, mz + 0.0009), (mw * 0.58, mz + 0.0004), (mw, mz + smile),
    ]
    mpts, mn = front_path(hs, mouth_spec, 0.0008, sub=0)
    if len(mpts) >= 2:
        mw_prof = ([0.0013, 0.0023, 0.0030, 0.0026, 0.0030, 0.0023, 0.0013] if full_lips
                   else [0.0012, 0.0022, 0.0027, 0.0024, 0.0027, 0.0022, 0.0012])[:len(mpts)]
        mb.add(ribbon(mpts, mn, mw_prof, 0.0026), lip_mat)
    if full_lips:
        low_lip_spec = [
            (-mw * 0.62, mz - 0.0032), (-mw * 0.28, mz - 0.0044),
            (0.0, mz - 0.0048),
            (mw * 0.28, mz - 0.0044), (mw * 0.62, mz - 0.0032),
        ]
        llpts, lln = front_path(hs, low_lip_spec, 0.0006, sub=0)
        if len(llpts) >= 2:
            llw = [0.0010, 0.0022, 0.0028, 0.0022, 0.0010][:len(llpts)]
            mb.add(ribbon(llpts, lln, llw, 0.0022), lip_soft_mat)
    else:
        # 男修精致微弧下唇影（紧贴唇线不显口红感）
        low_lip_spec = [(-mw * 0.42, mz - 0.0022), (0.0, mz - 0.0028), (mw * 0.42, mz - 0.0022)]
        llpts, lln = front_path(hs, low_lip_spec, 0.0004, sub=0)
        if len(llpts) >= 2:
            mb.add(ribbon(llpts, lln, [0.0009, 0.0018, 0.0009][:len(llpts)], 0.0018), lip_soft_mat)

    # 3. 精致额饰 / 抹额 / 眉心印记
    fh = cfg.get("forehead", "none")
    if fh == "circlet_righteous":
        fz = head_z + 0.228
        band_spec = [(-158, fz), (-132, fz), (-108, fz), (-90, fz), (-72, fz), (-48, fz), (-22, fz)]
        pts, nrms = surf_path(hs, band_spec, 0.0016, sub=1)
        if len(pts) >= 2:
            mb.add(ribbon(pts, nrms, 0.0115, 0.0038), cfg.get("trim", "trim_azure"))
        pts2, nrms2 = surf_path(hs, [(-132, fz), (-108, fz), (-90, fz), (-72, fz), (-48, fz)], 0.0028, sub=1)
        if len(pts2) >= 2:
            mb.add(ribbon(pts2, nrms2, 0.0036, 0.0022), "metal_silver")
        loc, n = hs.front(0.0, fz)
        if loc is not None:
            M_ = frame_matrix(loc + n * 0.0018, n)
            mb.add(disc_shape(0.012, 0.009, 6, 0.0036), "metal_silver", smooth=False, xf=M_)
            mb.add(disc_shape(0.0068, 0.0052, 8, 0.0044), "jade_green", xf=M_ @ T(0, 0, 0.0008))
    elif fh == "circlet_demon":
        fz = head_z + 0.232
        band_spec = [(-154, fz + 0.004), (-125, fz + 0.002), (-104, fz - 0.002), (-90, fz - 0.007),
                     (-76, fz - 0.002), (-55, fz + 0.002), (-26, fz + 0.004)]
        pts, nrms = surf_path(hs, band_spec, 0.0018, sub=1)
        if len(pts) >= 2:
            mb.add(ribbon(pts, nrms, 0.0095, 0.0040), "armor_black")
        loc, n = hs.front(0.0, fz - 0.002)
        if loc is not None:
            M_ = frame_matrix(loc + n * 0.0012, n)
            mb.add(disc_shape(0.010, 0.018, 4, 0.0032), "armor_black", smooth=False, xf=M_)
            mb.add(disc_shape(0.0062, 0.0135, 4, 0.0040), "glow_purple", smooth=False, xf=M_ @ T(0, 0, 0.0006))
    elif fh == "circlet_elder":
        fz = head_z + 0.228
        band_spec = [(-156, fz), (-128, fz), (-90, fz), (-52, fz), (-24, fz)]
        pts, nrms = surf_path(hs, band_spec, 0.0016, sub=1)
        if len(pts) >= 2:
            mb.add(ribbon(pts, nrms, 0.0125, 0.0038), "trim_slate")
        loc, n = hs.front(0.0, fz)
        if loc is not None:
            M_ = frame_matrix(loc + n * 0.0018, n)
            mb.add(disc_shape(0.011, 0.011, 10, 0.0036), "metal_bronze", smooth=False, xf=M_)
            mb.add(disc_shape(0.0055, 0.0055, 8, 0.0044), "jade_green", xf=M_ @ T(0, 0, 0.0008))
    elif fh == "huadian_fairy":
        # 莲瓣花钿 + 金丝眉心链
        fz = head_z + 0.224
        chain_spec = [(-148, fz + 0.010), (-122, fz + 0.005), (-102, fz + 0.002), (-90, fz + 0.001),
                      (-78, fz + 0.002), (-58, fz + 0.005), (-32, fz + 0.010)]
        pts, nrms = surf_path(hs, chain_spec, 0.0015, sub=1)
        if len(pts) >= 2:
            mb.add(ribbon(pts, nrms, 0.0032, 0.0024), "metal_gold_bright")
        loc, n = hs.front(0.0, fz)
        if loc is not None:
            M_ = frame_matrix(loc + n * 0.0008, n)
            for ang, ox, oy in ((0, 0.0, 0.0055), (32, -0.0065, 0.0015), (-32, 0.0065, 0.0015)):
                mb.add(disc_shape(0.0036, 0.0072, 6, 0.0026, ang), "trim_sakura", xf=M_ @ T(ox, oy, 0))
            mb.add(disc_shape(0.0034, 0.0034, 8, 0.0034), "glow_gold", xf=M_ @ T(0, -0.001, 0.0006))
    elif fh == "flame_fox":
        # 妖狐眉心三簇灵火印 + 眼角绯红挑线
        fz = head_z + 0.224
        loc, n = hs.front(0.0, fz)
        if loc is not None:
            M_ = frame_matrix(loc + n * 0.0008, n)
            mb.add(disc_shape(0.0046, 0.0115, 6, 0.0028), "glow_fox", xf=M_ @ T(0, 0.002, 0))
            for s in (1, -1):
                mb.add(disc_shape(0.0030, 0.0078, 6, 0.0026, s * 28), "glow_fox", xf=M_ @ T(s * 0.0065, -0.001, 0))
        for s in (1, -1):
            accent = [(s * 0.054 * rx_scale, ez + 0.003), (s * 0.064 * rx_scale, ez + 0.008), (s * 0.072 * rx_scale, ez + 0.013)]
            apts, anrms = front_path(hs, accent, 0.0011, sub=0)
            if len(apts) >= 2:
                mb.add(ribbon(apts, anrms, [0.0030, 0.0022, 0.0008], 0.0024), "trim_crimson")
    elif fh == "crown_warlord":
        # 魔尊/天将黑金重眉甲护额 + 金焰核心
        fz = head_z + 0.228
        band_spec = [(-160, fz + 0.008), (-130, fz + 0.004), (-106, fz - 0.002), (-90, fz - 0.014),
                     (-74, fz - 0.002), (-50, fz + 0.004), (-20, fz + 0.008)]
        pts, nrms = surf_path(hs, band_spec, 0.0032, sub=1)
        if len(pts) >= 2:
            mb.add(ribbon(pts, nrms, 0.018, 0.0075), "metal_obsidian")
            mb.add(ribbon([p + nr * 0.0035 for p, nr in zip(pts, nrms)], nrms, 0.006, 0.003), "metal_gold_dark")
        loc, n = hs.front(0.0, fz - 0.003)
        if loc is not None:
            M_ = frame_matrix(loc + n * 0.0055, n)
            mb.add(disc_shape(0.014, 0.022, 4, 0.0055), "metal_gold_bright", smooth=False, xf=M_)
            mb.add(disc_shape(0.0085, 0.0155, 4, 0.0068), "glow_gold", smooth=False, xf=M_ @ T(0, 0, 0.0012))


def build_character(name, cfg):
    demon = cfg["style"] == "demon"
    wx, hz = cfg["scale"]
    SC = S(wx, wx, hz)

    def W(p):
        return SC @ Vector(p)

    ch = cfg["chest"]
    arm_x = ARM_X * ch

    root = make_empty("Root", (0, 0, 0))
    hips = make_empty("Hips", W((0, 0, HIPS_Z)), root)

    # ------------------------------------------------------------------ Torso
    tr = [(0.88, .150, .112), (0.98, .142, .102), (1.06, .136, .096), (1.16, .150, .104),
          (1.26, .166, .110), (1.33, .174, .106), (1.385, .168, .096), (1.42, .140, .084),
          (1.448, .094, .070), (1.47, .058, .054)]
    tr = [(z, rx * (1 + (ch - 1) * clamp01((z - 1.1) / 0.3)), ry) for z, rx, ry in tr]
    torso_g = loft(tr, seg=16, exp=2.3, smooth_sub=1)
    tsurf = Surface(torso_g)
    mb = MB("Torso")
    mb.push(SC)
    mb.add(torso_g, cfg["robe"])
    # 交领右衽: 左襟压右襟, 领缘呈 "y" 字
    main = [(95, 1.458), (60, 1.456), (25, 1.452), (-20, 1.445), (-55, 1.42), (-75, 1.37), (-90, 1.31),
            (-108, 1.25), (-125, 1.19), (-142, 1.12), (-155, 1.05)]
    under = [(95, 1.458), (130, 1.456), (165, 1.452), (200, 1.445), (235, 1.42), (255, 1.37), (267, 1.33)]
    for path in (under, main):
        pts, nrms = surf_path(tsurf, path, 0.004)
        mb.add(ribbon(pts, nrms, 0.040, 0.012), cfg["trim"])
    if demon:
        # 内衬暗红细领
        inner = [(80, 1.462), (30, 1.458), (-20, 1.452), (-55, 1.43), (-75, 1.385), (-88, 1.335)]
        pts, nrms = surf_path(tsurf, inner, 0.002)
        pts = [p + Vector((0, 0, 0.012)) for p in pts]
        mb.add(ribbon(pts, nrms, 0.018, 0.010), cfg["inner"])
    tsurf.free()
    # 腰带
    belt = [(0.985, .152, .114), (1.0, .157, .119), (1.06, .152, .113), (1.075, .147, .108)]
    belt = [(z, rx * (1.0 if not demon else 1.01), ry) for z, rx, ry in belt]
    mb.add(loft(belt, seg=20, exp=2.3), cfg["belt"])
    if not demon:
        # 腰结 + 玉佩 + 流苏
        mb.add(box((0.05, 0.02, 0.05), (0.0, -0.121, 1.03), bevel=0.008, segs=1), "belt_azure")
        cord = sweep([(0.07, -0.118, 1.0), (0.074, -0.142, 0.95), (0.076, -0.152, 0.915)],
                     [(.003, .003)] * 3, seg=5)
        mb.add(cord, "ribbon_azure")
        bi = torus(0.022, 0.007, seg=12, rseg=4)
        bi.transform(T(0.076, -0.156, 0.89) @ R('X', 90))
        mb.add(bi, "jade_green")
        tas = sweep([(0.076, -0.156, 0.866), (0.077, -0.158, 0.82), (0.078, -0.16, 0.76)],
                    [(.004, .004), (.007, .007), (0, 0)], seg=5)
        mb.add(tas, "ribbon_azure")
    else:
        # 魔修: 宝石带扣 + 垂带
        gem = disc_shape(0.022, 0.028, seg=6, thick=0.012)
        gem.transform(frame_matrix((0, -0.118, 1.03), (0, -1, 0)))
        mb.add(gem, "glow_purple", smooth=False)
        frame = disc_shape(0.034, 0.040, seg=6, thick=0.006)
        frame.transform(frame_matrix((0, -0.117, 1.03), (0, -1, 0)))
        mb.add(frame, "armor_black", smooth=False)
        for sx in (-1, 1):
            sash = ribbon([(sx * 0.03, -0.12, 1.0), (sx * 0.045, -0.135, 0.9), (sx * 0.05, -0.152, 0.78)],
                          [(0, -1, 0)] * 3, [0.035, 0.032, 0.028], 0.006, smooth_sub=2)
            mb.add(sash, "trim_crimson")
        # 肩甲 (属于 Torso)
        for s in (1, -1):
            plates = [((s * (arm_x + 0.012), 0.0, 1.385), s * 26, 1.0),
                      ((s * (arm_x + 0.050), 0.0, 1.325), s * 52, 0.8)]
            for pos, tilt, k in plates:
                pr = [(0.0, .115 * k, .128 * k), (0.03 * k, .11 * k, .122 * k), (0.06 * k, .09 * k, .10 * k),
                      (0.082 * k, .06 * k, .068 * k), (0.095 * k, .025 * k, .03 * k)]
                pg = loft_shell(pr, 0.012, seg=12, cap_top=True, inner_rings=2)
                M_ = T(pos) @ R('Y', tilt)
                mb.add(pg, {"outer": "armor_black", "inner": "armor_black", "rim": "trim_crimson",
                            "top": "armor_black"}, xf=M_)
                rim = loft_shell([(-0.004, .121 * k, .134 * k), (0.014, .118 * k, .131 * k)], 0.01,
                                 seg=12, cap_top=False)
                mb.add(rim, "trim_crimson", xf=M_)
            Mtop = T((s * (arm_x + 0.012), 0.0, 1.385)) @ R('Y', s * 26)
            gp = Mtop @ Vector((0, -0.112, 0.04))
            gem = uvsphere(0.016, 8, 5)
            gem.transform(T(gp) @ S(1, 0.6, 1))
            mb.add(gem, "glow_purple")
            sp0 = Mtop @ Vector((0, 0, 0.085))
            spike = sweep([sp0, sp0 + Vector((s * 0.05, 0, 0.06)), sp0 + Vector((s * 0.085, 0, 0.12))],
                          [(.022, .022), (.012, .012), (0, 0)], seg=6)
            mb.add(spike, "armor_black")
    torso = mb.build(W((0, 0, HIPS_Z)), hips)

    # ------------------------------------------------------------------ Head
    hr = HEAD_RINGS_BASE
    K = 1.0
    head_g = build_sculpted_head(HEAD_Z, rx_scale=K, ry_scale=K,
                                 nose_scale=1.08 if demon else 1.0,
                                 chin_sharp=1.15 if demon else 1.0)
    hs = Surface(head_g)
    mb = MB("Head")
    mb.push(SC)
    mb.add(head_g, cfg["skin"])
    mb.add(loft([(1.42, .040, .040, 0, .006), (1.57, .040, .043, 0, .010)], seg=12), cfg["skin"])
    for s in (1, -1):
        ear = uvsphere(1.0, 6, 4)
        ear.transform(T(s * 0.099, 0.012, HEAD_Z + 0.158) @ R('Z', s * 15) @ S(0.012, 0.02, 0.03))
        mb.add(ear, cfg["skin"])
    face_cfg = dict(cfg)
    face_cfg.setdefault("forehead", "circlet_demon" if demon else "circlet_righteous")
    add_anime_face(mb, hs, face_cfg, head_z=HEAD_Z, rx_scale=K)
    head = mb.build(W((0, 0, HEAD_Z)), torso)

    # ------------------------------------------------------------------ Hair
    mb = MB("Hair")
    mb.push(SC)
    cap_rings = [(HEAD_Z + z, rx * K + .014, ry * K + .014, cx, cy + .005) for z, rx, ry, cx, cy in hr if z >= .10]
    cap = loft(cap_rings, seg=20, cap_bottom=False, cap_top=0.012, smooth_sub=1)

    def keep(c):
        zr = c.z - HEAD_Z
        return zr > 0.25 or c.y > 0.0 or (abs(c.x) > 0.076 and zr > 0.12 and c.y > -0.055)
    cap = geo_filter(cap, keep)
    mb.add(cap, cfg["hair"])

    def strand_front(specs, widths, thick, lift=0.010):
        pts, nrms = front_path(hs, specs, 0.0, sub=0)
        out = []
        for i, (p, n) in enumerate(zip(pts, nrms)):
            out.append(p + n * (lift + thick[i] * 0.6))
        rad = [(w, t) for w, t in zip(widths, thick)]
        return sweep(out, rad, seg=5, normals=nrms, smooth_sub=1)

    if not demon:
        bangs = [
            [(-0.004, .300), (-0.026, .262), (-0.046, .218), (-0.058, .192)],
            [(0.006, .300), (0.028, .262), (0.046, .222), (0.054, .198)],
            [(-0.040, .292), (-0.064, .252), (-0.080, .205), (-0.086, .182)],
            [(0.044, .292), (0.068, .252), (0.082, .208), (0.088, .186)],
            [(-0.018, .298), (-0.012, .258), (-0.010, .225), (-0.012, .205)],
        ]
    else:
        bangs = [
            [(-0.010, .300), (-0.034, .255), (-0.052, .200), (-0.056, .160)],
            [(0.012, .300), (0.034, .258), (0.050, .205), (0.058, .168)],
            [(-0.046, .292), (-0.070, .245), (-0.084, .190), (-0.088, .150)],
            [(0.048, .292), (0.072, .248), (0.086, .195), (0.090, .155)],
            [(-0.026, .298), (-0.030, .250), (-0.036, .205), (-0.034, .178)],
            [(0.028, .298), (0.026, .252), (0.022, .214), (0.018, .190)],
        ]
    for b in bangs:
        specs = [(x, HEAD_Z + z) for x, z in b]
        mb.add(strand_front(specs, [0.026, 0.024, 0.016, 0.0], [0.011, 0.010, 0.007, 0.0]), cfg["hair"])
    # 鬓发 (长发丝, 垂在脸侧)
    side_len = 0.0 if not demon else -0.12
    for s in (1, -1):
        pts = [(s * 0.072, -0.072, .27), (s * 0.090, -0.078, .20), (s * 0.097, -0.070, .12),
               (s * 0.095, -0.058, .04), (s * 0.090, -0.050, -.04 + side_len * 0.5), (s * 0.086, -0.046, -.09 + side_len)]
        pts = [Vector((x, y, HEAD_Z + z)) for x, y, z in pts]
        nr = [Vector((s, -0.7, 0.1)).normalized()] * len(pts)
        g = sweep(pts, [(.022, .010), (.026, .011), (.024, .010), (.019, .009), (.012, .007), (0, 0)],
                  seg=5, normals=nr, smooth_sub=0)
        mb.add(g, cfg["hair"])
    # 后发
    if not demon:
        xs = [-0.068, -0.034, 0.0, 0.034, 0.068]
        for x in xs:
            pts = [(x * .9, .092, .24), (x, .116, .16), (x * 1.15, .133, .06), (x * 1.25, .143, -.06),
                   (x * 1.3, .147, -.18), (x * 1.25, .143, -.29)]
            pts = [Vector((px, py, HEAD_Z + pz)) for px, py, pz in pts]
            nr = [Vector((x * 4, 1, 0.15)).normalized()] * len(pts)
            g = sweep(pts, [(.030, .014), (.040, .018), (.044, .018), (.044, .016), (.036, .012), (0, 0)],
                      seg=5, normals=nr, smooth_sub=0)
            mb.add(g, cfg["hair"])
        # 耳后发束
        for s in (1, -1):
            for k, (y0, ln) in enumerate(((0.035, 0.0), (0.070, 0.04))):
                pts = [(s * 0.098, y0, .20), (s * 0.108, y0 + 0.01, .12), (s * 0.104, y0 + 0.025, .02 - ln),
                       (s * 0.096, y0 + 0.03, -.07 - ln)]
                pts = [Vector((px, py, HEAD_Z + pz)) for px, py, pz in pts]
                nr = [Vector((s, 0.3, 0)).normalized()] * len(pts)
                mb.add(sweep(pts, [(.026, .012), (.030, .013), (.022, .010), (0, 0)], seg=5, normals=nr, smooth_sub=1),
                       cfg["hair"])
        # 发髻 + 发带 + 发簪
        bun = uvsphere(1.0, 10, 6)
        bun.transform(T(0, 0.022, HEAD_Z + 0.338) @ S(0.040, 0.042, 0.036))
        mb.add(bun, cfg["hair"])
        band = loft_shell([(HEAD_Z + 0.306, .047, .048, 0, .020), (HEAD_Z + 0.330, .046, .047, 0, .021)],
                          0.01, seg=12, cap_top=False)
        mb.add(band, "ribbon_azure")
        for s in (1, -1):
            pts = [(s * 0.014, .062, .318), (s * 0.036, .092, .285), (s * 0.062, .132, .20),
                   (s * 0.085, .160, .09), (s * 0.100, .168, -.02), (s * 0.118, .178, -.10)]
            pts = [Vector((px, py, HEAD_Z + pz)) for px, py, pz in pts]
            nr = [Vector((s * 0.4, 1, 0.3)).normalized()] * len(pts)
            g = ribbon(pts, nr, [0.022, 0.024, 0.024, 0.022, 0.024, 0.028], 0.004, smooth_sub=1)
            mb.add(g, "ribbon_azure")
        pin = sweep([(-0.072, 0.022, HEAD_Z + 0.345), (0.078, 0.022, HEAD_Z + 0.345)], [(.0045, .0045)] * 2, seg=6)
        mb.add(pin, "jade_green")
        bead = uvsphere(0.010, 6, 4)
        bead.transform(T(0.082, 0.022, HEAD_Z + 0.345))
        mb.add(bead, "jade_green")
    else:
        xs = [-0.100, -0.066, -0.033, 0.0, 0.033, 0.066, 0.100]
        for i, x in enumerate(xs):
            L = 1.0 - 0.18 * abs(x) / 0.1 + (0.04 if i % 2 else 0)
            pts = [(x * .8, .094, .25), (x, .118, .16), (x * 1.15, .138, .04), (x * 1.3, .152, -.12 * L),
                   (x * 1.42, .158, -.28 * L), (x * 1.48, .156, -.42 * L), (x * 1.44, .150, -.54 * L)]
            pts = [Vector((px, py, HEAD_Z + pz)) for px, py, pz in pts]
            nr = [Vector((x * 4, 1, 0.1)).normalized()] * len(pts)
            g = sweep(pts, [(.034, .015), (.042, .018), (.046, .018), (.046, .017), (.042, .015), (.030, .011), (0, 0)],
                      seg=5, normals=nr, smooth_sub=0)
            mb.add(g, cfg["hair"])
        # 头顶暗金属冠 + 紫晶
        crown = loft_shell([(HEAD_Z + 0.296, .064, .068, 0, .014), (HEAD_Z + 0.322, .060, .064, 0, .014)],
                           0.008, seg=16, cap_top=False)
        mb.add(crown, "armor_black")
        for k in range(5):
            a = math.radians(-90 + (k - 2) * 32)
            base = Vector((0.062 * math.cos(a), 0.014 + 0.066 * math.sin(a), HEAD_Z + 0.318))
            outw = Vector((math.cos(a), math.sin(a), 0))
            hgt = 0.05 if k == 2 else 0.032
            g = sweep([base, base + outw * 0.006 + Vector((0, 0, hgt * 0.6)), base + outw * 0.012 + Vector((0, 0, hgt))],
                      [(.010, .005), (.006, .003), (0, 0)], seg=4, normals=outw)
            mb.add(g, "armor_black")
        gem = uvsphere(0.011, 8, 5)
        gem.transform(T(0, -0.054, HEAD_Z + 0.310) @ S(1, 0.6, 1.3))
        mb.add(gem, "glow_purple")
    hs.free()
    hair_obj = mb.build(W((0, 0, HEAD_Z)), head)

    # ------------------------------------------------------------------ Arms
    fl = cfg["sleeve_flare"]
    base_sleeve = [(+.052, .018, .020, 0, 0), (+.042, .040, .042, 0, 0), (+.022, .054, .056, 0, 0),
                   (-.02, .058, .060, .002, 0), (-.12, .058, .068, .006, 0), (-.24, .060, .086, .010, .004),
                   (-.36, .064, .110, .015, .010), (-.46, .068, .132, .019, .016), (-.535, .070, .146, .021, .020)]
    sleeve = [(z, rx, .060 + (ry - .060) * fl if z < 0 else ry, cx * fl, cy * fl) for z, rx, ry, cx, cy in base_sleeve]
    arms_map = {}
    for s, nm in ((1, "ArmL"), (-1, "ArmR")):
        px = s * arm_x
        pz = SHOULDER_Z
        mb = MB(nm)
        mb.push(SC)
        rings = sorted([(pz + z, rx, ry, px + s * cx, cy) for z, rx, ry, cx, cy in sleeve], key=lambda r: r[0])
        g = loft_shell(rings, 0.010, seg=14, exp=2.2, cap_top=True, inner_rings=3, smooth_sub=0)
        mb.add(g, {"outer": cfg["robe"], "top": cfg["robe"], "inner": cfg["inner"], "rim": cfg["cuff"]})
        r0 = ring_at(rings, pz - .545)
        r1 = ring_at(rings, pz - .465)
        cuff = loft_shell([(pz - .548, r0[1] + .007, r0[2] + .007, r0[3], r0[4]),
                           (pz - .465, r1[1] + .006, r1[2] + .006, r1[3], r1[4])], 0.016, seg=14, exp=2.2, cap_top=False)
        mb.add(cuff, cfg["cuff"])
        if demon:
            # 护腕 (窄袖下露出)
            br = loft([(pz - .60, .034, .038, px, 0), (pz - .52, .040, .044, px, 0), (pz - .44, .042, .046, px, 0)],
                      seg=12, cap_bottom=True, cap_top=True)
            mb.add(br, "armor_black")
            mb.add(loft_shell([(pz - .575, .040, .044, px, 0), (pz - .565, .040, .044, px, 0)], 0.008, seg=12, cap_top=False),
                   "glow_purple")
        mb.add(loft([(pz - .585, .026, .030, px, 0), (pz - .42, .036, .042, px, 0)], seg=10), cfg["inner"])
        hx = px - s * 0.004
        hand = [(-.735, .010, .016), (-.715, .016, .030), (-.69, .019, .040), (-.65, .021, .045),
                (-.61, .022, .040), (-.585, .021, .030), (-.565, .020, .026)]
        hand = sorted([(pz + z, rx, ry, hx, -0.004) for z, rx, ry in hand], key=lambda r: r[0])
        mb.add(loft(hand, seg=10, cap_bottom=0.006, cap_top=True), cfg["skin"])
        th = sweep([(hx - s * .010, -.026, pz - .600), (hx - s * .016, -.046, pz - .630), (hx - s * .014, -.054, pz - .662)],
                   [(.011, .011), (.010, .009), (0, 0)], seg=6)
        mb.add(th, cfg["skin"])
        arm = mb.build(W((px, 0, pz)), torso)
        arms_map[nm] = arm

    # ------------------------------------------------------------------ Robe (下裳)
    mb = MB("Robe")
    mb.push(SC)
    sk = [(0.17, .270, .232), (0.32, .256, .218), (0.48, .236, .198), (0.65, .212, .174),
          (0.80, .190, .152), (0.90, .172, .134), (0.98, .155, .118), (1.05, .142, .106)]
    skg = loft_shell(sk, 0.012, seg=24, exp=2.2, cap_top=True, inner_rings=3, smooth_sub=1)
    mb.add(skg, {"outer": cfg["robe"], "top": cfg["robe"], "inner": cfg["inner"], "rim": cfg["trim"]})
    hem = [(0.160, .276, .238), (0.250, .268, .230)]
    mb.add(loft_shell(hem, 0.022, seg=24, exp=2.2, cap_top=False), cfg["trim"])
    ssurf = Surface(loft(sk, seg=24, exp=2.2, smooth_sub=1))
    pts, nrms = surf_path(ssurf, [(-150, 1.03), (-150, 0.8), (-150, 0.5), (-150, 0.245)], 0.004, sub=2)
    mb.add(ribbon(pts, nrms, 0.040, 0.012), cfg["trim"])
    ssurf.free()
    if demon:
        mb.add(loft_shell([(0.262, .2675, .2295), (0.272, .2665, .2285)], 0.02, seg=24, exp=2.2, cap_top=False),
               "glow_purple")
    robe_obj = mb.build(W((0, 0, ROBE_Z)), hips)

    # ------------------------------------------------------------------ Legs
    legs_map = {}
    for s, nm in ((1, "LegL"), (-1, "LegR")):
        px = s * LEG_X
        mb = MB(nm)
        mb.push(SC)
        mb.add(loft([(0.30, .050, .052, px, 0), (0.45, .056, .058, px, 0), (0.55, .062, .064, px, 0),
                     (0.75, .075, .078, px, 0), (0.93, .085, .088, px, 0)], seg=10), cfg["inner"])
        mb.add(loft([(0.05, .050, .060, px, -.008), (0.20, .054, .056, px, 0), (0.34, .060, .062, px, 0),
                     (0.36, .063, .065, px, 0)], seg=10), cfg["boot"])
        mb.add(loft_shell([(0.33, .067, .069, px, 0), (0.375, .066, .068, px, 0)], 0.012, seg=10, cap_top=False),
               cfg["trim"])
        foot = [(-0.06, .034, .028, 0, .040), (-0.045, .044, .042, 0, .045), (0.0, .050, .055, 0, .055),
                (0.05, .052, .045, 0, .045), (0.10, .050, .036, 0, .037), (0.145, .040, .028, 0, .032),
                (0.175, .022, .020, 0, .036)]
        fg = loft(foot, seg=10, cap_bottom=0.006, cap_top=0.014, smooth_sub=0)
        fg.transform(Matrix(((1, 0, 0, px), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))))
        fg.map_verts(lambda v: (v.x, v.y, max(v.z, 0.0)))
        mb.add(fg, lambda c, n, t: "sole" if n.z < -0.8 else cfg["boot"])
        legs_map[nm] = mb.build(W((px, 0, HIP_JOINT_Z)), hips)

    # ------------------------------------------------------------------ 真骨骼绑定与 21 套烘焙动画
    from rig_character import rig_and_animate_character
    rig_and_animate_character(
        name,
        {
            "Torso": torso, "Head": head, "Hair": hair_obj,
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


def asset_cultivator_sword():
    build_character("cultivator_sword", CHAR_CFG["cultivator_sword"])


def asset_demon_cultivator():
    build_character("demon_cultivator", CHAR_CFG["demon_cultivator"])


# =============================================================================
# 兵器
# =============================================================================
def grip_rings(y0, y1, rx, ry, n=16, bump=0.0015):
    out = []
    for i in range(n + 1):
        z = y0 + (y1 - y0) * i / n
        d = 0 if i % 2 == 0 else -bump
        out.append((z, rx + d, ry + d))
    return out


def asset_flying_sword():
    mb = MB("flying_sword")
    # 剑柄 (缠绳)
    mb.add(loft(grip_rings(-0.10, 0.10, 0.0165, 0.0135), seg=10), "grip_wrap", xf=AX)
    # 剑首
    pom = [(-0.150, .007, .007), (-0.143, .017, .014), (-0.128, .022, .018), (-0.112, .019, .016), (-0.100, .018, .015)]
    mb.add(loft(pom, seg=12, cap_bottom=0.004, cap_top=True, smooth_sub=1), "jade_azure", xf=AX)
    mb.add(loft([(-0.104, .0195, .0165), (-0.096, .0195, .0165)], seg=12), "silver", xf=AX)
    # 剑格 (云翼形)
    Rh = [(0, .092), (.030, .096), (.056, .100), (.078, .104), (.094, .114), (.099, .130), (.091, .143),
          (.079, .141), (.075, .128), (.060, .123), (.040, .129), (.021, .139), (0, .146)]
    poly = Rh + [(-x, y) for x, y in reversed(Rh[1:-1])]
    guard = bevel_geo(polygon_prism(poly, -0.014, 0.014), 0.0035, 1)
    mb.add(guard, "jade_azure", smooth=False)
    for sz in (1, -1):
        gem = disc_shape(0.012, 0.016, 4, 0.004)
        mb.add(gem, "glow_cyan", smooth=False, xf=frame_matrix((0, 0.118, sz * 0.0135), (0, 0, sz), (0, 1, 0)))
    # 剑身: 菱形截面
    ys = [0.130, 0.20, 0.35, 0.50, 0.65, 0.80, 0.86, 0.90, 0.93]
    ws = [0.026, 0.0255, 0.025, 0.0245, 0.024, 0.023, 0.020, 0.014, 0.0075]
    ts = [0.0062, 0.0062, 0.0060, 0.0058, 0.0056, 0.0054, 0.0049, 0.0040, 0.0026]
    g = Geo()
    for y, w, t in zip(ys, ws, ts):
        g.verts += [Vector((w, y, 0)), Vector((0, y, t)), Vector((-w, y, 0)), Vector((0, y, -t))]
    n = len(ys)
    for j in range(n - 1):
        for i in range(4):
            a, b = j * 4 + i, j * 4 + (i + 1) % 4
            g.faces.append((a, b, b + 4, a + 4))
    g.faces.append((3, 2, 1, 0))
    tip = len(g.verts)
    g.verts.append(Vector((0, 0.955, 0)))
    base = (n - 1) * 4
    for i in range(4):
        g.faces.append((base + i, base + (i + 1) % 4, tip))
    g.tags = [None] * len(g.faces)
    mb.add(g, "blade_steel", smooth=False)
    # 剑脊符文光带 (双面)
    for sz in (1, -1):
        s_w, e = 0.0048, 0.0006
        strip = Geo()
        yy = [0.16 + 0.64 * i / 8 for i in range(9)]
        for y in yy:
            w = interp_profile(list(zip(ys, ws)), y)
            t = interp_profile(list(zip(ys, ts)), y)
            zs = t * (1 - s_w / w) + e
            strip.verts += [Vector((-s_w, y, sz * zs)), Vector((0, y, sz * (t + e))), Vector((s_w, y, sz * zs))]
        for j in range(len(yy) - 1):
            for i in range(2):
                a = j * 3 + i
                f = (a, a + 1, a + 4, a + 3)
                strip.faces.append(f if sz > 0 else tuple(reversed(f)))
        strip.tags = [None] * len(strip.faces)
        mb.add(strip, "glow_cyan", smooth=False)
    # 剑穗
    loop = torus(0.010, 0.0025, 12, 5)
    loop.transform(T(0, -0.158, 0) @ R('Y', 90))
    mb.add(loop, "ribbon_azure")
    knot = uvsphere(0.008, 8, 5)
    knot.transform(T(0, -0.172, -0.010))
    mb.add(knot, "jade_azure")
    for k in range(3):
        dx = (k - 1) * 0.005
        tas = sweep([(dx * 0.3, -0.174, -0.016), (dx, -0.186, -0.05), (dx * 1.6, -0.196, -0.10)],
                    [(.0035, .0035), (.003, .003), (0, 0)], seg=4, smooth_sub=1)
        mb.add(tas, "ribbon_azure")
    mb.build((0, 0, 0))


def asset_demon_blade():
    mb = MB("demon_blade")
    mb.add(loft(grip_rings(-0.11, 0.10, 0.016, 0.019), seg=10), "grip_crimson", xf=AX)
    mb.add(loft([(-0.122, .019, .022), (-0.105, .020, .023)], seg=10), "armor_black", xf=AX)
    ring = torus(0.032, 0.0068, 20, 6)
    ring.transform(T(0, -0.122 - 0.030, 0) @ R('Y', 90))
    mb.add(ring, "armor_black")
    # 护手
    gd = [(0.100, .040, .032), (0.104, .047, .039), (0.113, .047, .039), (0.117, .040, .032)]
    mb.add(loft(gd, seg=16), "trim_crimson", xf=AX)
    for sx in (1, -1):
        gem = uvsphere(0.008, 8, 6)
        gem.transform(T(sx * 0.047, 0.1085, 0))
        mb.add(gem, "glow_purple")
    # 弯刀刀身: 单刃朝 -Z, 刀尖上翘
    ys = [0.117, 0.20, 0.35, 0.50, 0.65, 0.80, 0.88, 0.94, 0.98]
    hs_ = [0.042, 0.043, 0.045, 0.047, 0.050, 0.052, 0.050, 0.036, 0.018]

    def zc(y):
        return 0.075 * ((y - 0.117) / 0.88) ** 2
    g = Geo()
    for y, h in zip(ys, hs_):
        zt = zc(y) + 0.012
        zb = zt - h
        zbv = zb + 0.38 * h
        g.verts += [Vector((-0.0055, y, zt)), Vector((0.0055, y, zt)), Vector((0.0032, y, zbv)),
                    Vector((0.0, y, zb)), Vector((-0.0032, y, zbv))]
    n = len(ys)
    for j in range(n - 1):
        for i in range(5):
            a, b = j * 5 + i, j * 5 + (i + 1) % 5
            g.faces.append((a, a + 5, b + 5, b))
    g.faces.append((0, 1, 2, 3, 4))
    tip = len(g.verts)
    g.verts.append(Vector((0, 1.01, zc(1.01) + 0.010)))
    base = (n - 1) * 5
    for i in range(5):
        g.faces.append((base + i, tip, base + (i + 1) % 5))
    g.tags = [None] * len(g.faces)
    mb.add(g, "steel_dark", smooth=False)
    # 刀脊两侧紫色符文 (分段)
    for sx in (1, -1):
        for k in range(5):
            y0 = 0.19 + k * 0.13
            pts = [Vector((sx * 0.0058, y, zc(y) + 0.012 - 0.0085)) for y in (y0, y0 + 0.045, y0 + 0.09)]
            mb.add(ribbon(pts, [Vector((sx, 0, 0))] * 3, 0.0045, 0.0012), "glow_purple", smooth=False)
    mb.build((0, 0, 0))


# =============================================================================
# 自然
# =============================================================================
def pad_geo(center, r, thick, seed, subdiv=2):
    g = icosphere(1.0, subdiv)
    rnd = random.Random(seed)
    g.transform(T(center) @ R('Z', rnd.uniform(0, 360)) @ S(r, r * rnd.uniform(0.75, 0.95), thick))
    noise_displace(g, r * 0.10, 1.4 / r, seed_off=(seed * 3.1, seed * 1.7, 0), center=center)
    cz = center[2] - thick * 0.45
    g.map_verts(lambda v: (v.x, v.y, max(v.z, cz)))
    return g


def two_tone(top, side, thresh=0.45):
    return lambda c, n, t: top if n.z > thresh else side


def build_pine(mb, seed=1, low=False):
    trunk = [(0, 0, 0), (0.15, 0, 0.8), (0.05, 0.05, 1.6), (-0.25, 0.1, 2.4), (-0.3, 0.05, 3.2),
             (-0.1, 0, 4.0), (0.1, -0.05, 4.7), (0.15, -0.05, 5.25)]
    trad = [0.36, 0.26, 0.23, 0.21, 0.18, 0.15, 0.12, 0.08]
    mb.add(sweep(trunk, trad, seg=8 if low else 10, smooth_sub=1 if low else 2, cap0=True), "bark_brown")
    # (起点索引, 方位角, 长度, 抬升, 冠盘半径)
    branches = [(3, -35, 2.7, 0.35, 1.45), (4, 160, 1.9, 0.45, 1.2), (5, 75, 1.4, 0.4, 1.05),
                (5, -70, 1.3, 0.3, 1.0), (2, 205, 1.1, 0.25, 0.85)]
    pads = [((0.2, -0.05, 5.35), 1.35, 0.42), ((0.15, -0.1, 5.85), 0.75, 0.32)]
    for idx, az, L, rise, pr in branches:
        p0 = Vector(trunk[idx])
        d = Vector((math.cos(math.radians(az)), math.sin(math.radians(az)), 0))
        pts = [p0, p0 + d * L * 0.35 + Vector((0, 0, rise * 0.1 - 0.05)), p0 + d * L * 0.7 + Vector((0, 0, rise * 0.5)),
               p0 + d * L + Vector((0, 0, rise))]
        mb.add(sweep(pts, [0.11, 0.08, 0.06, 0.04], seg=6, smooth_sub=1), "bark_brown")
        tip = pts[-1]
        pads.append((tuple(tip + Vector((0, 0, 0.12))), pr, pr * 0.30))
        # 小枝 + 次冠盘
        side = Vector((-d.y, d.x, 0))
        p1 = pts[2]
        q = p1 + side * 0.5 + Vector((0, 0, 0.35))
        mb.add(sweep([p1, (p1 + q) * 0.5 + Vector((0, 0, 0.05)), q], [0.05, 0.035, 0.025], seg=5), "bark_brown")
        pads.append((tuple(q + Vector((0, 0, 0.08))), pr * 0.62, pr * 0.24))
    rnd = random.Random(seed)
    balls = []
    for c, r, t in pads:
        c = Vector(c)
        balls.append((tuple(c), r * 0.62, (1.0, 0.9, t / (r * 0.62))))
        for k in range(4):
            a = rnd.uniform(0, 2 * math.pi)
            off = Vector((math.cos(a), math.sin(a), 0)) * r * rnd.uniform(0.35, 0.6)
            rr = r * rnd.uniform(0.38, 0.5)
            balls.append((tuple(c + off + Vector((0, 0, rnd.uniform(-0.05, 0.08)))), rr, (1.0, 1.0, t * 0.9 / rr)))
    g = metaball_geo(balls, resolution=0.30 if low else 0.16, threshold=0.6)
    g = decimate(g, 0.35 if low else 0.5)
    mb.add(g, two_tone("pine_light", "pine_dark", 0.15))


def asset_pine_tree():
    mb = MB("pine_tree")
    build_pine(mb, 1)
    mb.build((0, 0, 0), smooth_angle=None)


def build_round_tree(mb, seed=2, low=False):
    trunk = [(0, 0, 0), (0.06, 0, 0.9), (-0.04, 0.05, 1.7), (0.0, 0.0, 2.5)]
    mb.add(sweep(trunk, [0.24, 0.17, 0.14, 0.11], seg=8, smooth_sub=1), "bark_brown")
    for az, L, h in ((20, 1.0, 2.9), (150, 0.9, 3.0), (260, 0.85, 2.8)):
        p0 = Vector(trunk[2])
        d = Vector((math.cos(math.radians(az)), math.sin(math.radians(az)), 0))
        mb.add(sweep([p0, p0 + d * L * 0.5 + Vector((0, 0, 0.5)), p0 + d * L + Vector((0, 0, h - 1.7))],
                     [0.08, 0.06, 0.04], seg=6), "bark_brown")
    balls = [((0, 0, 3.55), 1.55), ((1.0, 0.25, 3.25), 1.15), ((-0.95, -0.35, 3.3), 1.15),
             ((0.2, -0.95, 3.15), 1.05), ((-0.3, 0.95, 3.35), 1.05), ((0.25, 0.15, 4.25), 1.05),
             ((0.7, -0.5, 3.9), 0.8), ((-0.6, 0.4, 4.0), 0.8)]
    g = metaball_geo(balls, resolution=0.22 if not low else 0.5, threshold=0.6)
    g = decimate(g, 0.6 if not low else 0.8)
    mb.add(g, two_tone("blossom_light", "blossom_pink", 0.62))


def asset_tree_round():
    mb = MB("tree_round")
    build_round_tree(mb)
    mb.build((0, 0, 0), smooth_angle=None)


def hull_geo(seed, size, npts=28, flat_bottom=True):
    rnd = random.Random(seed)
    bm = bmesh.new()
    for i in range(npts):
        while True:
            v = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
            if 0.2 < v.length <= 1.0:
                break
        v.normalize()
        v *= rnd.uniform(0.82, 1.0)
        bm.verts.new((v.x * size[0], v.y * size[1], v.z * size[2]))
    res = bmesh.ops.convex_hull(bm, input=list(bm.verts))
    junk = list({e for e in res.get("geom_interior", []) + res.get("geom_unused", []) if isinstance(e, bmesh.types.BMVert)})
    if junk:
        bmesh.ops.delete(bm, geom=junk, context='VERTS')
    g = geo_from_bm(bm)
    if flat_bottom:
        zmin = -size[2] * 0.35
        g.map_verts(lambda v: (v.x, v.y, max(v.z, zmin) - zmin))
    return g


def rock_mat(c, n, t):
    return "moss_green" if n.z > 0.75 else "rock_grey"


def asset_rock_a():
    mb = MB("rock_a")
    g = hull_geo(11, (0.85, 0.7, 1.05), 26)
    g.transform(R('Z', 20))
    mb.add(g, rock_mat, smooth=False)
    mb.build((0, 0, 0))


def asset_rock_b():
    mb = MB("rock_b")
    g = hull_geo(23, (1.5, 1.15, 1.9), 30)
    mb.add(g, rock_mat, smooth=False)
    g2 = hull_geo(37, (0.9, 0.8, 0.85), 22)
    g2.transform(T(1.25, -0.55, 0) @ R('Z', 35))
    mb.add(g2, rock_mat, smooth=False)
    g3 = hull_geo(41, (0.45, 0.4, 0.35), 16)
    g3.transform(T(-1.2, -0.7, 0))
    mb.add(g3, rock_mat, smooth=False)
    mb.build((0, 0, 0))


def asset_grass_tuft():
    mb = MB("grass_tuft")
    rnd = random.Random(5)
    n = 9
    for i in range(n):
        a = i * 2.39996 + rnd.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        h = rnd.uniform(0.24, 0.40)
        lean = rnd.uniform(0.25, 0.55)
        b = d * rnd.uniform(0.0, 0.05)
        pts = [b, b + d * h * lean * 0.25 + Vector((0, 0, h * 0.45)), b + d * h * lean * 0.7 + Vector((0, 0, h * 0.82)),
               b + d * h * lean * 1.1 + Vector((0, 0, h))]
        g = sweep(pts, [(.020, .006), (.016, .005), (.009, .003), (0, 0)], seg=3, normals=d, cap0=False)
        mb.add(g, "grass_light" if i % 3 == 0 else "grass_green")
    mb.build((0, 0, 0), smooth_angle=70)


# =============================================================================
# 建筑
# =============================================================================
def build_roof(mb, shape, z0, height, N=6, Rr=2.7, hx=2.0, hy=1.0, cx=0.0, cy=0.0, lift=0.4, ext=0.3,
               thick=0.12, side_div=8, nrings=9, s_top=0.06, ridge_r=0.06, mats=None, curl=1.0):
    mats = mats or {}
    mt = mats.get("tile", "roof_tile")
    mu = mats.get("under", "roof_under")
    mf = mats.get("fascia", "beam_teal")
    mr = mats.get("ridge", "roof_ridge")
    center = Vector((cx, cy))

    def corners_at(t):
        if shape == "poly":
            ph = 0.0 if N == 6 else math.pi / N
            s = 1 - (1 - s_top) * t
            return [center + Vector((math.cos(2 * math.pi * k / N + ph), math.sin(2 * math.pi * k / N + ph))) * Rr * s
                    for k in range(N)]
        d = t * hy * (1 - s_top)
        ax, ay = hx - d, hy - d
        return [center + Vector(v) for v in ((ax, -ay), (ax, ay), (-ax, ay), (-ax, -ay))]

    rings = []
    for j in range(nrings):
        t = j / (nrings - 1)
        cs = corners_at(t)
        h = height * t ** 1.6
        f = (1 - t) ** 2.5
        ring = []
        for k in range(len(cs)):
            c0, c1 = cs[k], cs[(k + 1) % len(cs)]
            for i in range(side_div):
                u = i / side_div
                p = c0 + (c1 - c0) * u
                w = (1 - 2 * min(u, 1 - u)) ** 2
                dirv = (p - center)
                dirv = dirv.normalized() if dirv.length > 1e-6 else Vector((0, 0))
                p = p + dirv * ext * w * f
                ring.append(Vector((p.x, p.y, z0 + h + lift * w * f)))
        rings.append(ring)
    m = len(rings[0])
    top = Geo()
    under = Geo()
    for ring in rings:
        top.verts += [v.copy() for v in ring]
    for j, ring in enumerate(rings):
        t = j / (nrings - 1)
        under.verts += [v - Vector((0, 0, thick * (1 - 0.5 * t))) for v in ring]
    for j in range(nrings - 1):
        for i in range(m):
            i1 = (i + 1) % m
            q = (j * m + i, j * m + i1, (j + 1) * m + i1, (j + 1) * m + i)
            top.faces.append(q)
            under.faces.append(tuple(reversed(q)))
    ztop = rings[-1][0].z
    ci = len(top.verts)
    top.verts.append(Vector((cx, cy, ztop + 0.02)))
    under.verts.append(Vector((cx, cy, ztop - thick * 0.5)))
    base = (nrings - 1) * m
    for i in range(m):
        top.faces.append((ci, base + i, base + (i + 1) % m))
        under.faces.append((ci, base + (i + 1) % m, base + i))
    top.tags = [None] * len(top.faces)
    under.tags = [None] * len(under.faces)
    mb.add(top, mt)
    mb.add(under, mu)
    fas = Geo()
    for i in range(m):
        fas.verts += [rings[0][i].copy(), rings[0][i] - Vector((0, 0, thick))]
    for i in range(m):
        i1 = (i + 1) % m
        fas.faces.append((2 * i, 2 * i + 1, 2 * i1 + 1, 2 * i1))
    fas.tags = [None] * len(fas.faces)
    mb.add(fas, mf, smooth=False)
    # 戗脊 (角脊) + 起翘
    ncorner = len(rings[0]) // side_div
    for k in range(ncorner):
        pts = [rings[j][k * side_div] + Vector((0, 0, ridge_r * 0.7)) for j in reversed(range(nrings))]
        p_e = pts[-1]
        dirv = Vector((p_e.x - cx, p_e.y - cy, 0)).normalized()
        pts.append(p_e + dirv * (ext * 0.35 + ridge_r) + Vector((0, 0, (lift * 0.35 + ridge_r * 2) * curl)))
        rad = [ridge_r] * (len(pts) - 1) + [ridge_r * 0.6]
        mb.add(sweep(pts, rad, seg=6, smooth_sub=1), mr)
    if shape == "rect":
        L = hx - hy * (1 - s_top)
        zt = ztop + ridge_r * 1.1
        pts = [(cx - L - ridge_r * 2.5, cy, zt + ridge_r * 4 * curl), (cx - L, cy, zt), (cx + L, cy, zt),
               (cx + L + ridge_r * 2.5, cy, zt + ridge_r * 4 * curl)]
        mb.add(sweep(pts, [ridge_r * 1.3] * 4, seg=6, smooth_sub=1), mr)
    return ztop


def build_pavilion(mb, low=False):
    seg_p = 6 if low else 12
    rb = 2.55
    mb.add(loft([(0, rb, rb), (0.36, rb, rb), (0.45, rb - 0.08, rb - 0.08)], seg=6), "stone_light", smooth=False)
    if not low:
        yf = -rb * math.cos(math.radians(30))
        for i in range(2):
            hgt = (i + 1) * 0.15
            depth = (2 - i) * 0.32
            mb.add(box((1.5, depth, hgt), (0, yf - depth * 0.5 + 0.05, hgt * 0.5), bevel=0.02), "stone_light", smooth=False)
    rp = 1.95
    corners = [Vector((rp * math.cos(math.radians(60 * k)), rp * math.sin(math.radians(60 * k)), 0)) for k in range(6)]
    for c in corners:
        mb.add(cylinder(0.13, 0.45, 3.05, seg_p, c.x, c.y), "pillar_red")
        mb.add(loft([(0.45, .19, .19, c.x, c.y), (0.56, .17, .17, c.x, c.y), (0.6, .14, .14, c.x, c.y)], seg=seg_p),
               "stone_grey")
    for k in range(6):
        a, b = corners[k], corners[(k + 1) % 6]
        mb.add(oriented_box(a, b, 0.18, 0.28, zc=2.86, bevel=0.02), "beam_teal", smooth=False)
        mb.add(oriented_box(a, b, 0.12, 0.10, zc=2.55), "pillar_red", smooth=False)
        if not low:
            # 挂落 (楣子) 简化为细格栅板
            mid = (a + b) * 0.5
            for u in (0.25, 0.5, 0.75):
                p = a + (b - a) * u
                mb.add(box((0.05, 0.05, 0.22), (p.x, p.y, 2.39)), "wood_red", smooth=False)
            if k != 4:  # 正面 (朝 -Y) 留出入口
                inward = -mid.normalized()
                pa = a + (b - a) * 0.06 + inward * 0.12
                pb = b + (a - b) * 0.06 + inward * 0.12
                mb.add(oriented_box(pa, pb, 0.38, 0.07, zc=0.92), "wood_red", smooth=False)
                for u in (0.15, 0.85):
                    p = pa + (pb - pa) * u
                    mb.add(box((0.08, 0.08, 0.45), (p.x, p.y, 0.67)), "wood_red", smooth=False)
                # 美人靠 (斜靠背)
                oa = a + (b - a) * 0.06 - inward * 0.03
                ob = b + (a - b) * 0.06 - inward * 0.03
                rail = oriented_box(oa, ob, 0.05, 0.42, zc=0)
                ang = math.atan2((ob - oa).y, (ob - oa).x)
                tilt = Matrix.Rotation(math.radians(-18), 4, Vector((math.cos(ang), math.sin(ang), 0)))
                mido = (oa + ob) * 0.5
                rail.transform(T(mido.x, mido.y, 1.18) @ tilt @ T(-mido.x, -mido.y, 0))
                mb.add(rail, "wood_red", smooth=False)
    ztop = build_roof(mb, "poly", 3.0, 1.55, N=6, Rr=2.75, lift=0.5, ext=0.35, thick=0.14,
                      side_div=4 if low else 8, nrings=6 if low else 9, ridge_r=0.07)
    gourd = [(0.0, .10, .10), (0.08, .13, .13), (0.16, .16, .16), (0.26, .11, .11), (0.30, .06, .06),
             (0.36, .09, .09), (0.44, .07, .07), (0.50, .015, .015)]
    mb.add(loft([(ztop + z, r, r) for z, r, _ in gourd], seg=seg_p, cap_top=True, smooth_sub=0 if low else 1), "gold")


def asset_pavilion():
    mb = MB("pavilion")
    build_pavilion(mb)
    mb.build((0, 0, 0), smooth_angle=35)


def asset_paifang_gate():
    mb = MB("paifang_gate")
    xs = [-3.4, -1.2, 1.2, 3.4]
    for x in xs:
        top = 5.75 if abs(x) < 2 else 4.3
        mb.add(cylinder(0.2, 0.3, top, 12, x, 0), "pillar_red")
        mb.add(box((0.62, 0.62, 0.3), (x, 0, 0.15), bevel=0.03), "stone_light", smooth=False)
        for sy in (1, -1):
            mb.add(box((0.26, 0.55, 0.5), (x, sy * 0.52, 0.55), bevel=0.03), "stone_light", smooth=False)
            drum = cylinder(0.27, -0.09, 0.09, 16)
            drum.transform(T(x, sy * 0.55, 1.02) @ R('Y', 90))
            mb.add(drum, "stone_light", smooth=False)
            mb.add(box((0.3, 0.6, 0.22), (x, sy * 0.5, 0.11), bevel=0.02), "stone_grey", smooth=False)
    # 中间开间
    mb.add(box((2.4, 0.32, 0.36), (0, 0, 4.36), bevel=0.02), "beam_teal", smooth=False)
    mb.add(box((2.4, 0.28, 0.28), (0, 0, 5.30), bevel=0.02), "beam_teal", smooth=False)
    mb.add(box((2.4, 0.12, 0.62), (0, 0, 4.85)), "wood_red", smooth=False)
    mb.add(box((1.70, 0.08, 0.86), (0, -0.09, 4.85), bevel=0.02), "gold", smooth=False)
    mb.add(box((1.50, 0.06, 0.68), (0, -0.13, 4.85)), "plaque", smooth=False)
    mb.add(box((2.4, 0.26, 0.12), (0, 0, 3.95)), "pillar_red", smooth=False)
    # 两侧次间
    for sx in (1, -1):
        cxx = sx * 2.3
        mb.add(box((2.2, 0.28, 0.30), (cxx, 0, 3.15), bevel=0.02), "beam_teal", smooth=False)
        mb.add(box((2.2, 0.24, 0.22), (cxx, 0, 3.95), bevel=0.02), "beam_teal", smooth=False)
        mb.add(box((2.2, 0.10, 0.6), (cxx, 0, 3.55)), "wood_red", smooth=False)
        mb.add(box((1.3, 0.05, 0.36), (cxx, -0.07, 3.55), bevel=0.01), "beam_blue", smooth=False)
        mb.add(box((2.2, 0.22, 0.1), (cxx, 0, 2.85)), "pillar_red", smooth=False)
    # 斗拱带
    def brackets(x0, x1, z, n):
        for i in range(n):
            x = x0 + (x1 - x0) * i / (n - 1)
            mb.add(box((0.16, 0.42, 0.14), (x, 0, z), bevel=0.015), "beam_teal" if i % 2 == 0 else "gold", smooth=False)
            mb.add(box((0.24, 0.24, 0.1), (x, 0, z + 0.12)), "pillar_red", smooth=False)
    brackets(-1.6, 1.6, 5.52, 9)
    for sx in (1, -1):
        brackets(sx * 1.55, sx * 3.15, 4.13, 5)
    build_roof(mb, "rect", 5.72, 1.0, hx=2.05, hy=0.9, lift=0.35, ext=0.25, thick=0.12, side_div=8, nrings=7,
               s_top=0.10, ridge_r=0.08)
    for sx in (1, -1):
        build_roof(mb, "rect", 4.30, 0.78, hx=1.22, hy=0.72, cx=sx * 2.38, lift=0.3, ext=0.22, thick=0.1,
                   side_div=6, nrings=6, s_top=0.1, ridge_r=0.065)
    mb.build((0, 0, 0), smooth_angle=35)


def asset_stone_lantern():
    mb = MB("stone_lantern")
    st = "stone_grey"
    mb.add(loft([(0, .36, .36), (0.10, .36, .36), (0.13, .30, .30), (0.20, .25, .25)], seg=6), st, smooth=False)
    mb.add(loft([(0.20, .10, .10), (0.42, .085, .085), (0.44, .11, .11), (0.48, .11, .11), (0.50, .085, .085),
                 (0.70, .095, .095)], seg=12), st)
    mb.add(loft([(0.70, .16, .16), (0.76, .29, .29), (0.82, .29, .29)], seg=6), st, smooth=False)
    mb.add(loft([(0.84, .13, .13), (1.09, .13, .13)], seg=6), "glow_lantern", smooth=False)
    for k in range(6):
        a = math.radians(60 * k)
        mb.add(box((0.06, 0.06, 0.27), (0.19 * math.cos(a), 0.19 * math.sin(a), 0.955)), st, smooth=False)
    mb.add(loft([(1.09, .24, .24), (1.12, .24, .24)], seg=6), st, smooth=False)
    ztop = build_roof(mb, "poly", 1.12, 0.22, N=6, Rr=0.40, lift=0.07, ext=0.05, thick=0.05, side_div=4,
                      nrings=6, s_top=0.15, ridge_r=0.022,
                      mats={"tile": st, "under": "stone_dark", "fascia": st, "ridge": "stone_dark"}, curl=0.45)
    mb.add(loft([(ztop, .05, .05), (ztop + 0.04, .07, .07), (ztop + 0.10, .06, .06), (ztop + 0.15, .02, .02)],
                seg=8, cap_top=0.02, smooth_sub=1), st)
    mb.build((0, 0, 0), smooth_angle=35)


# =============================================================================
# 地形
# =============================================================================
def spire_geo(H, base_r, seg, nz, seed, lean=(0.9, 0.5), terrace=4.5, offset=(0, 0)):
    """喀斯特石柱: 竖向条纹噪声 + 水平岩层台阶 + 圆顶。"""
    profile = [(0, 1.0), (0.05, 0.93), (0.15, 0.80), (0.3, 0.71), (0.5, 0.67), (0.7, 0.64), (0.84, 0.61),
               (0.92, 0.56), (0.96, 0.47), (0.985, 0.33), (1.0, 0.12)]
    so = Vector((seed * 7.3, seed * 3.1, 0))
    off = Vector((offset[0], offset[1], 0))
    g = Geo()
    for j in range(nz + 1):
        t = j / nz
        z = t * H
        br = interp_profile(profile, t) * base_r
        ln = Vector((lean[0] * math.sin(t * 2.2 + seed), lean[1] * math.sin(t * 3.1 + 1 + seed), 0)) * (H / 40.0)
        for i in range(seg):
            a = 2 * math.pi * i / seg
            ca, sa = math.cos(a), math.sin(a)
            n1 = noise.noise(Vector((ca * 1.3, sa * 1.3, z * 0.04)) + so)
            n2 = noise.noise(Vector((ca * 3.5 + 5, sa * 3.5, z * 0.10)) + so)
            n3 = noise.noise(Vector((ca * 9 + 11, sa * 9, z * 0.015)) + so)
            r = br * (1 + 0.16 * n1 + 0.07 * n2 + 0.06 * n3)
            f = (z / terrace + 0.35 * n1) % 1.0
            r *= 1 + 0.07 * max(0.0, 1 - f / 0.22) * clamp01((0.97 - t) * 10)
            g.verts.append(Vector((ca * r, sa * r, z)) + ln + off)
    for j in range(nz):
        for i in range(seg):
            a, b = j * seg + i, j * seg + (i + 1) % seg
            g.faces.append((a, b, b + seg, a + seg))
    top = sum(g.verts[-seg:], Vector()) / seg
    ci = len(g.verts)
    g.verts.append(top + Vector((0, 0, base_r * 0.06)))
    base = nz * seg
    for i in range(seg):
        g.faces.append((ci, base + i, base + (i + 1) % seg))
    ci = len(g.verts)
    g.verts.append(off.copy())
    for i in range(seg):
        g.faces.append((ci, (i + 1) % seg, i))
    g.tags = [None] * len(g.faces)
    return g, top


def asset_karst_peak():
    mb = MB("karst_peak")

    def pmat(c, n, t):
        if n.z > 0.42:
            return "peak_green"
        if n.z < -0.35:
            return "rock_dark"
        return "rock_bluegrey"
    spires = [spire_geo(40.0, 6.0, 48, 60, 1), spire_geo(24.0, 3.4, 28, 32, 2, offset=(5.3, 2.4)),
              spire_geo(15.0, 2.6, 24, 22, 3, offset=(-4.6, -3.0))]
    for g, _ in spires:
        mb.add(g, pmat)
    surf = Surface(*[g for g, _ in spires])
    rnd = random.Random(3)

    def tree(loc, s):
        tg = uvsphere(1.0, 9, 6)
        tg.transform(T(loc + Vector((0, 0, 0.75 * s))) @ R('Z', rnd.uniform(0, 90)) @ S(s, s * 0.9, 1.25 * s))
        mb.add(tg, two_tone("peak_green", "peak_tree", 0.55))
    # 山顶树林
    for (g, top), count, rad in zip(spires, (22, 7, 4), (3.2, 1.6, 1.1)):
        placed = 0
        for _ in range(count * 4):
            if placed >= count:
                break
            a = rnd.uniform(0, 2 * math.pi)
            rr = rad * math.sqrt(rnd.random())
            loc, n = surf.hit((top.x + rr * math.cos(a), top.y + rr * math.sin(a), top.z + 20), (0, 0, -1))
            if loc is None or n.z < 0.55:
                continue
            tree(loc, rnd.uniform(0.7, 1.5) * (1.0 if rad > 2 else 0.75))
            placed += 1
    # 崖台小树
    placed = 0
    for _ in range(300):
        if placed >= 12:
            break
        loc, n = surf.radial(rnd.uniform(6, 34), rnd.uniform(0, 360), far=30)
        if loc is None or n.z < 0.45:
            continue
        tree(loc, rnd.uniform(0.45, 0.8))
        placed += 1
    surf.free()
    mb.build((0, 0, 0), smooth_angle=55)


def asset_floating_island():
    mb = MB("floating_island")
    Rr = 5.0
    seg = 40
    rnd = random.Random(9)

    def edge_r(a):
        return Rr * (1 + 0.09 * noise.noise(Vector((math.cos(a) * 1.5, math.sin(a) * 1.5, 3.3))))
    # 顶面 (草) 同心环
    g = Geo()
    nr = 6
    g.verts.append(Vector((0, 0, 0.32)))
    for j in range(1, nr + 1):
        f = j / nr
        for i in range(seg):
            a = 2 * math.pi * i / seg
            r = edge_r(a) * f
            z = 0.32 * (1 - f ** 2) + 0.06 * noise.noise(Vector((math.cos(a) * r * 0.5, math.sin(a) * r * 0.5, 1)))
            g.verts.append(Vector((math.cos(a) * r, math.sin(a) * r, z)))
    for i in range(seg):
        g.faces.append((0, 1 + i, 1 + (i + 1) % seg))
    for j in range(nr - 1):
        for i in range(seg):
            a = 1 + j * seg + i
            b = 1 + j * seg + (i + 1) % seg
            g.faces.append((a, a + seg, b + seg, b))
    # 侧壁 + 倒锥底
    depth = [(0.0, 1.0), (-0.45, 1.0), (-0.9, 0.93), (-1.6, 0.80), (-2.5, 0.62), (-3.5, 0.43), (-4.5, 0.26),
             (-5.4, 0.12)]
    top_ring0 = 1 + (nr - 1) * seg
    prev = top_ring0
    for dz, k in depth[1:]:
        start = len(g.verts)
        for i in range(seg):
            a = 2 * math.pi * i / seg
            r = edge_r(a) * k * (1 + 0.12 * noise.noise(Vector((math.cos(a) * 2.5, math.sin(a) * 2.5, dz * 0.4))))
            g.verts.append(Vector((math.cos(a) * r, math.sin(a) * r, dz)))
        for i in range(seg):
            i1 = (i + 1) % seg
            g.faces.append((prev + i, start + i, start + i1, prev + i1))
        prev = start
    tip = len(g.verts)
    g.verts.append(Vector((0.3, -0.2, -6.4)))
    for i in range(seg):
        g.faces.append((prev + i, tip, prev + (i + 1) % seg))
    g.tags = [None] * len(g.faces)

    def imat(c, n, t):
        if n.z > 0.6 and c.z > -0.2:
            return "grass_top"
        if c.z > -0.75:
            return "dirt_brown"
        return "rock_dark" if c.z < -3.2 else "rock_bluegrey"
    top_g = geo_filter(Geo(g.verts, g.faces, g.tags), lambda c: c.z > -0.3)
    bot_g = geo_filter(Geo(g.verts, g.faces, g.tags), lambda c: c.z <= -0.3)
    mb.add(top_g, imat)
    mb.add(bot_g, imat, smooth=False)
    surf = Surface(g)
    # 下方悬挂小石块
    for (x, y, z, r) in ((2.4, 1.0, -1.2, 1.0), (-2.2, -1.5, -1.5, 0.8)):
        sub = loft([(z - 2.2 * r, 0.05, 0.05), (z - 1.2 * r, 0.45 * r, 0.4 * r), (z, 0.8 * r, 0.7 * r)], seg=10,
                   cap_bottom=True, cap_top=True)
        sub.transform(T(x, y, 0))
        mb.add(sub, lambda c, n, t: "rock_dark", smooth=False)

    def ground(x, y):
        loc, n = surf.hit((x, y, 5), (0, 0, -1))
        return loc.z if loc is not None else 0.0
    # 小亭
    px, py = 1.2, 0.8
    mb.push(T(px, py, ground(px, py) - 0.02) @ R('Z', -20) @ S(0.36))
    build_pavilion(mb, low=True)
    mb.pop()
    for (x, y, s, kind) in ((-2.3, 1.4, 0.5, "pine"), (-1.5, -2.5, 0.42, "round"), (3.1, -1.5, 0.36, "round"),
                            (-3.4, -0.7, 0.32, "round")):
        mb.push(T(x, y, ground(x, y) - 0.05) @ R('Z', rnd.uniform(0, 360)) @ S(s))
        if kind == "pine":
            build_pine(mb, 4, low=True)
        else:
            build_round_tree(mb, 3, low=True)
        mb.pop()
    for (x, y, s) in ((0.2, -1.8, 0.45), (2.6, 2.3, 0.6), (-0.8, 3.0, 0.35)):
        rg = hull_geo(int(x * 10 + 50), (s, s * 0.8, s * 0.7), 14)
        rg.transform(T(x, y, ground(x, y) - 0.08))
        mb.add(rg, rock_mat, smooth=False)
    surf.free()
    mb.build((0, 0, 0), smooth_angle=55)


def asset_cloud_puff():
    mb = MB("cloud_puff")
    balls = [((0, 0, 0.0), 2.0, (1.6, 0.8, 0.45)),
             ((0.2, 0.0, 0.75), 1.45), ((1.45, 0.15, 0.35), 1.15), ((-1.35, -0.1, 0.4), 1.2),
             ((-0.55, 0.3, 1.2), 1.0), ((0.75, -0.35, 1.05), 0.95), ((2.45, 0.0, 0.05), 0.8),
             ((-2.5, 0.1, 0.05), 0.8), ((0.1, 0.75, 0.3), 1.0), ((-0.2, -0.75, 0.25), 0.95)]
    g = metaball_geo(balls, resolution=0.2, threshold=0.6)
    zmin = min(v.z for v in g.verts)
    flat = zmin + 0.45
    g.map_verts(lambda v: (v.x, v.y, max(v.z, flat) - flat))
    g = decimate(g, 0.6)
    mb.add(g, "cloud")
    mb.build((0, 0, 0), smooth_angle=None)


def asset_soul_wisp():
    mb = MB("soul_wisp")
    orb = uvsphere(0.075, 16, 10)
    mb.add(orb, "glow_soul")
    main = [(0, 0.0, 0), (0, 0.06, 0.012), (0.018, 0.13, 0.032), (0.0, 0.20, 0.05), (-0.026, 0.26, 0.046),
            (-0.032, 0.31, 0.026), (-0.014, 0.345, 0.012)]
    mb.add(sweep(main, [0.068, 0.056, 0.040, 0.027, 0.016, 0.008, 0.0], seg=10, smooth_sub=2), "glow_soul")
    for sx in (1, -1):
        w = [(sx * 0.035, 0.035, -0.012), (sx * 0.062, 0.10, -0.004), (sx * 0.07, 0.16, 0.018), (sx * 0.052, 0.21, 0.03)]
        mb.add(sweep(w, [0.022, 0.016, 0.008, 0.0], seg=6, smooth_sub=2), "glow_soul")
    w = [(0, 0.03, 0.05), (0.01, 0.09, 0.075), (-0.005, 0.15, 0.085), (-0.02, 0.19, 0.08)]
    mb.add(sweep(w, [0.02, 0.014, 0.007, 0.0], seg=6, smooth_sub=2), "glow_soul")
    mb.build((0, 0, 0), smooth_angle=80)


def taiji_geo(Rr, z, seg=48):
    """太极图: 返回 (白鱼, 黑鱼, 白点, 黑点)"""
    def arc(cx, cy, r, a0, a1, n):
        return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cy + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n)]
    h = seg // 2
    q = seg // 4
    white = arc(0, 0, Rr, math.pi / 2, 3 * math.pi / 2, h) + \
        arc(0, -Rr / 2, Rr / 2, -math.pi / 2, math.pi / 2, q) + \
        arc(0, Rr / 2, Rr / 2, -math.pi / 2, -3 * math.pi / 2, q)
    black = arc(0, 0, Rr, -math.pi / 2, math.pi / 2, h) + \
        arc(0, Rr / 2, Rr / 2, math.pi / 2, 3 * math.pi / 2, q) + \
        arc(0, -Rr / 2, Rr / 2, math.pi / 2, -math.pi / 2, q)
    wg = polygon_prism(white, z, z + 0.02)
    bg = polygon_prism(black, z, z + 0.02)
    dot_b = cylinder(Rr * 0.12, z, z + 0.026, 16, 0, -Rr / 2)
    dot_w = cylinder(Rr * 0.12, z, z + 0.026, 16, 0, Rr / 2)
    return wg, bg, dot_w, dot_b


def asset_altar_breakthrough():
    mb = MB("altar_breakthrough")
    mb.add(loft([(0, 1.5, 1.5), (0.22, 1.5, 1.5), (0.26, 1.46, 1.46)], seg=48), "stone_light", smooth=False)
    mb.add(loft([(0.26, 1.24, 1.24), (0.44, 1.24, 1.24), (0.47, 1.21, 1.21)], seg=48), "stone_grey", smooth=False)
    ztop = 0.47
    wg, bg, dw, db = taiji_geo(0.72, ztop - 0.01)
    mb.add(wg, "taiji_white", smooth=False)
    mb.add(bg, "taiji_black", smooth=False)
    mb.add(dw, "taiji_white", smooth=False)
    mb.add(db, "taiji_black", smooth=False)
    ring = torus(0.80, 0.018, 64, 4)
    ring.transform(T(0, 0, ztop))
    mb.add(ring, "gold", smooth=False)
    ring = torus(1.15, 0.016, 64, 4)
    ring.transform(T(0, 0, ztop))
    mb.add(ring, "gold", smooth=False)
    # 八卦 (先天八卦: 乾兑离震巽坎艮坤), 1=阳爻(实线) 0=阴爻(断线)
    trigrams = [(1, 1, 1), (0, 1, 1), (1, 0, 1), (0, 0, 1), (1, 1, 0), (0, 1, 0), (1, 0, 0), (0, 0, 0)]
    for k, tri in enumerate(trigrams):
        a = math.pi / 2 - k * math.pi / 4
        for line, yang in enumerate(tri):
            rr = 0.88 + line * 0.085
            L = 0.30
            segsx = [(-L / 2, L / 2)] if yang else [(-L / 2, -0.03), (0.03, L / 2)]
            for x0, x1 in segsx:
                b = box((x1 - x0, 0.045, 0.025), ((x0 + x1) / 2, 0, 0))
                b.transform(T(rr * math.cos(a), rr * math.sin(a), ztop + 0.006) @ Matrix.Rotation(a - math.pi / 2, 4, 'Z'))
                mb.add(b, "gold", smooth=False)
    # 外圈发光符文环 + 四角灵柱
    glow = loft_shell([(0.255, 1.40, 1.40), (0.275, 1.40, 1.40)], 0.04, seg=48, cap_top=False)
    mb.add(glow, "glow_cyan", smooth=False)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        x, y = 1.36 * math.cos(a), 1.36 * math.sin(a)
        mb.add(loft([(0.26, .09, .09, x, y), (0.62, .07, .07, x, y), (0.66, .095, .095, x, y), (0.70, .095, .095, x, y)],
                    seg=6), "stone_grey", smooth=False)
        cr = loft([(0.70, .03, .03, x, y), (0.78, .055, .055, x, y), (0.90, .0, .0, x, y)], seg=4,
                  cap_bottom=True, cap_top=False)
        mb.add(cr, "glow_cyan", smooth=False)
    # 蒲团
    cush = [(0.0, .27, .27), (0.03, .32, .32), (0.08, .335, .335), (0.12, .31, .31), (0.145, .22, .22), (0.15, .08, .08)]
    mb.add(loft([(ztop + 0.02 + z, r, r) for z, r, _ in cush], seg=24, cap_top=0.003, smooth_sub=1), "cushion_straw")
    for k in range(12):
        a = 2 * math.pi * k / 12
        pts = [(0.08 * math.cos(a), 0.08 * math.sin(a), ztop + 0.172), (0.22 * math.cos(a), 0.22 * math.sin(a), ztop + 0.168),
               (0.325 * math.cos(a), 0.325 * math.sin(a), ztop + 0.10)]
        mb.add(sweep(pts, [0.006, 0.007, 0.006], seg=4, smooth_sub=1), "sole")
    mb.build((0, 0, 0), smooth_angle=40)


# =============================================================================
ASSETS = [
    ("cultivator_sword", asset_cultivator_sword),
    ("demon_cultivator", asset_demon_cultivator),
    ("flying_sword", asset_flying_sword),
    ("demon_blade", asset_demon_blade),
    ("pine_tree", asset_pine_tree),
    ("tree_round", asset_tree_round),
    ("rock_a", asset_rock_a),
    ("rock_b", asset_rock_b),
    ("grass_tuft", asset_grass_tuft),
    ("pavilion", asset_pavilion),
    ("paifang_gate", asset_paifang_gate),
    ("stone_lantern", asset_stone_lantern),
    ("karst_peak", asset_karst_peak),
    ("floating_island", asset_floating_island),
    ("cloud_puff", asset_cloud_puff),
    ("soul_wisp", asset_soul_wisp),
    ("altar_breakthrough", asset_altar_breakthrough),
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
    print("\n==== SUMMARY ====")
    for name, tris, size in report:
        print("  %-20s %6d tris  %7.1f KB" % (name, tris, size / 1024))


if __name__ == "__main__":
    main()
