"""
lib_mesh.py — 《六界问道》程序化建模共享工具库 (Blender 5.x, bpy + bmesh)

所有几何体都以纯 Python 生成 (顶点/面列表), 再写入一个 MeshBuilder (bmesh)。
约定: Blender Z 轴向上, 1 单位 = 1 米, 角色/物件正面朝 -Y。
"""
import math
import os

import bpy
import bmesh
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

V = Vector

# ---------------------------------------------------------------------------
# 调色板: 材质名 -> (sRGB hex, roughness, metallic)
# 每个颜色 = 一个材质; Godot 端读取 albedo 并替换为卡通着色器。
# 以 glow_ 开头的材质会被游戏代码设置为自发光。
# ---------------------------------------------------------------------------
PALETTE = {
    # --- 正道剑修 ---
    "skin":            ("#f7dfcc", 0.6, 0.0),
    "robe_white":      ("#f3f5f7", 0.7, 0.0),
    "robe_inner":      ("#d9e4ea", 0.7, 0.0),
    "trim_azure":      ("#3f9cc6", 0.6, 0.0),
    "belt_azure":      ("#2d6894", 0.6, 0.0),
    "ribbon_azure":    ("#6cc6e2", 0.6, 0.0),
    "hair_black":      ("#1d1e29", 0.5, 0.0),
    "boot_black":      ("#2a2d38", 0.6, 0.0),
    "sole":            ("#5a4a3e", 0.8, 0.0),
    "jade_green":      ("#72d1ac", 0.3, 0.0),
    "silver":          ("#c9d4de", 0.3, 0.8),
    "eye_dark":        ("#1b2436", 0.4, 0.0),
    "eye_white":       ("#ffffff", 0.4, 0.0),
    "mouth":           ("#c4736d", 0.6, 0.0),
    # --- 魔修 ---
    "robe_black":      ("#1e1b25", 0.7, 0.0),
    "trim_crimson":    ("#a31f2e", 0.6, 0.0),
    "robe_inner_red":  ("#5a1622", 0.7, 0.0),
    "hair_darkred":    ("#4a1520", 0.5, 0.0),
    "skin_pale":       ("#ecdcd6", 0.6, 0.0),
    "armor_black":     ("#2d2935", 0.4, 0.7),
    "glow_purple":     ("#b450ff", 0.4, 0.0),
    # --- 兵器 ---
    "blade_steel":     ("#d5e1ea", 0.25, 0.9),
    "jade_azure":      ("#5ec3cc", 0.3, 0.0),
    "grip_wrap":       ("#2a4a6c", 0.7, 0.0),
    "glow_cyan":       ("#5ff2ff", 0.4, 0.0),
    "steel_dark":      ("#3b3a48", 0.3, 0.9),
    "grip_crimson":    ("#5c1621", 0.7, 0.0),
    # --- 自然 (青绿山水) ---
    "bark_brown":      ("#6e4c3b", 0.9, 0.0),
    "pine_dark":       ("#2f6b55", 0.8, 0.0),
    "pine_light":      ("#5d9e6e", 0.8, 0.0),
    "blossom_pink":    ("#eeaabd", 0.8, 0.0),
    "blossom_light":   ("#fbd3dd", 0.8, 0.0),
    "rock_grey":       ("#9aa3a8", 0.9, 0.0),
    "moss_green":      ("#7fae6f", 0.9, 0.0),
    "grass_green":     ("#5f9e58", 0.8, 0.0),
    "grass_light":     ("#9ccf7a", 0.8, 0.0),
    "rock_bluegrey":   ("#7f8f9e", 0.9, 0.0),
    "rock_dark":       ("#5d6b7a", 0.9, 0.0),
    "peak_green":      ("#6ea872", 0.9, 0.0),
    "peak_tree":       ("#3f7d5c", 0.9, 0.0),
    "grass_top":       ("#8dc283", 0.9, 0.0),
    "dirt_brown":      ("#9c7b5e", 0.9, 0.0),
    "cloud":           ("#ffffff", 0.9, 0.0),
    "glow_soul":       ("#8ff7df", 0.4, 0.0),
    # --- 建筑 ---
    "stone_light":     ("#cfc9bb", 0.9, 0.0),
    "stone_grey":      ("#a8a69d", 0.9, 0.0),
    "stone_dark":      ("#7d7b74", 0.9, 0.0),
    "pillar_red":      ("#b5332d", 0.6, 0.0),
    "wood_red":        ("#8f3328", 0.7, 0.0),
    "beam_teal":       ("#2f7e72", 0.6, 0.0),
    "beam_blue":       ("#2f5f8a", 0.6, 0.0),
    "roof_tile":       ("#3a4656", 0.7, 0.0),
    "roof_ridge":      ("#2a313c", 0.7, 0.0),
    "roof_under":      ("#7c3a2c", 0.8, 0.0),
    "gold":            ("#d9b45a", 0.3, 0.8),
    "plaque":          ("#22344a", 0.5, 0.0),
    "glow_lantern":    ("#ffcf73", 0.4, 0.0),
    "taiji_white":     ("#f1ede2", 0.6, 0.0),
    "taiji_black":     ("#23252d", 0.6, 0.0),
    "cushion_straw":   ("#d6ad62", 0.9, 0.0),
    # --- 妖界 (古妖林 / 荧光灵菇 / 万妖图腾) ---
    "bark_ancient":    ("#4a372d", 0.9, 0.0),
    "bark_moss":       ("#3d5940", 0.85, 0.0),
    "vine_emerald":    ("#237a57", 0.75, 0.0),
    "canopy_emerald":  ("#3ea86b", 0.75, 0.0),
    "canopy_amber":    ("#d99c3c", 0.75, 0.0),
    "glow_amber":      ("#ffb838", 0.35, 0.0),
    "mushroom_cap":    ("#1e6e64", 0.55, 0.0),
    "mushroom_cap_alt":("#2d8a68", 0.55, 0.0),
    "mushroom_stem":   ("#dfd8c5", 0.75, 0.0),
    "mushroom_gill":   ("#58b89a", 0.65, 0.0),
    "totem_stone":     ("#636d65", 0.9, 0.0),
    "totem_horn":      ("#cbb998", 0.7, 0.0),
    # --- 冥界 (鬼门关 / 彼岸花 / 忘川渡魂舟) ---
    "underworld_stone":      ("#394452", 0.9, 0.0),
    "underworld_stone_dark": ("#242c37", 0.9, 0.0),
    "underworld_trim":       ("#536477", 0.8, 0.0),
    "glow_ghost":            ("#56f0d8", 0.35, 0.0),
    "spider_lily_red":       ("#d91e36", 0.55, 0.0),
    "spider_lily_dark":      ("#8c1124", 0.6, 0.0),
    "stalk_dark":            ("#2f4a3c", 0.8, 0.0),
    "wood_ghost":            ("#3a322e", 0.85, 0.0),
    "wood_ghost_trim":       ("#52453c", 0.8, 0.0),
    "awning_dark":           ("#2a2c34", 0.85, 0.0),
    "bone_pale":             ("#d6d0c0", 0.7, 0.0),
    # --- 魔界 (黑曜魔门 / 熔岩尖峰 / 血煞碑) ---
    "obsidian_dark":   ("#1c1a24", 0.35, 0.25),
    "obsidian_edge":   ("#352d40", 0.4, 0.3),
    "iron_dark":       ("#2e2932", 0.4, 0.8),
    "bloodstone":      ("#4e1c24", 0.75, 0.0),
    "glow_lava":       ("#ff5a1f", 0.35, 0.0),
    "glow_crimson":    ("#ff2248", 0.3, 0.0),
    # --- 仙界 (白玉琉璃天门 / 盘龙玉柱) ---
    "jade_marble":       ("#eef2f0", 0.4, 0.0),
    "jade_marble_shade": ("#cfdcd7", 0.5, 0.0),
    "gold_bright":       ("#f2cb57", 0.25, 0.85),
    "gold_roof":         ("#d49e32", 0.35, 0.7),
    "jade_roof":         ("#46b5a5", 0.4, 0.1),
    "glow_gold":         ("#ffe47a", 0.3, 0.0),
    # --- 神界 (太初星环神碑 / 碎裂神殿) ---
    "divine_stone":       ("#4a425e", 0.75, 0.1),
    "divine_stone_light": ("#7d7394", 0.75, 0.05),
    "divine_stone_dark":  ("#2e2840", 0.8, 0.15),
    "glow_star":          ("#b892ff", 0.3, 0.0),
    # --- v0.6.0 角色面部/五官/金属细化 ---
    "lip_rose":           ("#d9535f", 0.5, 0.0),
    "lip_soft":           ("#d4867e", 0.55, 0.0),
    "skin_warm":          ("#f2d5be", 0.6, 0.0),
    "skin_fair":          ("#fae8dd", 0.55, 0.0),
    "metal_silver":       ("#d6e0ea", 0.25, 0.85),
    "metal_bronze":       ("#9e7a48", 0.35, 0.75),
    "metal_gold_bright":  ("#f2cc63", 0.25, 0.85),
    "metal_gold_dark":    ("#b88934", 0.3, 0.82),
    "metal_obsidian":     ("#1e1b28", 0.32, 0.78),
    # --- 仙风长老 (elder_sage) ---
    "robe_cream":         ("#ece5d4", 0.72, 0.0),
    "robe_slate":         ("#56687a", 0.72, 0.0),
    "robe_inner_cream":   ("#cfc6b2", 0.75, 0.0),
    "trim_slate":         ("#415468", 0.65, 0.0),
    "belt_bronze":        ("#7d5e37", 0.55, 0.2),
    "hair_silver":        ("#e3eaf0", 0.45, 0.0),
    "eye_sage":           ("#344454", 0.4, 0.0),
    "gourd_amber":        ("#c98836", 0.5, 0.0),
    # --- 瑶池仙子 (fairy_maiden) ---
    "robe_jade_white":    ("#eef6f2", 0.65, 0.0),
    "robe_inner_jade":    ("#cde5dd", 0.68, 0.0),
    "trim_sakura":        ("#e98fa6", 0.55, 0.0),
    "ribbon_sakura":      ("#f7b7c8", 0.5, 0.0),
    "scarf_silk":         ("#f9dce5", 0.48, 0.0),
    "scarf_gold":         ("#f2cf7e", 0.42, 0.3),
    "hair_fairy":         ("#201e30", 0.45, 0.0),
    "eye_jade":           ("#2b6c75", 0.35, 0.0),
    # --- 九尾狐妖 (fox_demon) ---
    "robe_emerald":       ("#1e6e58", 0.65, 0.0),
    "robe_inner_jade_d":  ("#143b32", 0.7, 0.0),
    "trim_emerald_gold":  ("#dfb04c", 0.4, 0.4),
    "ribbon_emerald":     ("#3eb890", 0.55, 0.0),
    "hair_fox":           ("#b84b2c", 0.48, 0.0),
    "hair_fox_tip":       ("#f6dec0", 0.5, 0.0),
    "fox_ear_inner":      ("#f2b6a8", 0.65, 0.0),
    "eye_amber":          ("#f09b22", 0.3, 0.0),
    "glow_fox":           ("#ffd56b", 0.3, 0.0),
    # --- 霸主魔尊/天将 (boss_warlord) ---
    "cape_crimson":       ("#7d1828", 0.72, 0.0),
    "cape_inner":         ("#301018", 0.75, 0.0),
    "hair_warlord":       ("#181620", 0.45, 0.0),
    "horn_dark":          ("#2c2432", 0.45, 0.3),
    # --- 荒野妖兽/灵狼麒麟 (spirit_beast) ---
    "beast_fur_dark":     ("#263445", 0.75, 0.0),
    "beast_fur_mid":      ("#3d5770", 0.72, 0.0),
    "beast_fur_belly":    ("#aec9d6", 0.72, 0.0),
    "hair_beast_mane":    ("#4da8ba", 0.52, 0.0),
    "horn_ivory":         ("#dfd7c2", 0.45, 0.1),
    "fang_white":         ("#f6f6f0", 0.35, 0.0),
    "claw_dark":          ("#1c1f28", 0.4, 0.4),
    "nose_dark":          ("#1a1e28", 0.45, 0.0),
    # --- v0.7.0 场景建筑与风物道具 (HD Scene Props) ---
    "jade_tile":          ("#2b7a78", 0.52, 0.08),
    "roof_teal":          ("#245e66", 0.58, 0.05),
    "roof_slate":         ("#46586b", 0.68, 0.0),
    "plaster_ivory":      ("#f2ebdc", 0.85, 0.0),
    "plaster_warm":       ("#e3d7c1", 0.85, 0.0),
    "timber_dark":        ("#45291e", 0.78, 0.0),
    "timber_warm":        ("#7a4c32", 0.78, 0.0),
    "cinnabar":           ("#c93028", 0.58, 0.0),
    "glow_red":           ("#ff5638", 0.35, 0.0),
    "canopy_cream":       ("#efe3c8", 0.82, 0.0),
    "porcelain_blue":     ("#dce8ee", 0.25, 0.05),
    "porcelain_jade":     ("#6bc4aa", 0.28, 0.05),
    "scroll_paper":       ("#ecdcb8", 0.85, 0.0),
    "metal_bronze_patina":("#4e7a6d", 0.42, 0.65),
    "metal_bronze_dark":  ("#5c4730", 0.40, 0.72),
    "bamboo_jade":        ("#4ea65e", 0.52, 0.0),
    "bamboo_node":        ("#85bd68", 0.58, 0.0),
    "bamboo_leaf_light":  ("#6dc46c", 0.68, 0.0),
    "bamboo_leaf_dark":   ("#2e7a48", 0.72, 0.0),
    "willow_jade":        ("#68b878", 0.75, 0.0),
    "willow_light":       ("#9ad48e", 0.75, 0.0),
    "sakura_petal":       ("#f29eb4", 0.68, 0.0),
    "sakura_light":       ("#fde0e8", 0.65, 0.0),
    "lotus_pad":          ("#2d855c", 0.65, 0.0),
    "lotus_pad_light":    ("#4ca874", 0.65, 0.0),
    "statue_stone":       ("#b8beb6", 0.82, 0.0),
    "statue_stone_dark":  ("#7c8480", 0.85, 0.0),
    "cliff_stone_light":  ("#9aa6ab", 0.88, 0.0),
    "cliff_stone_mid":    ("#6f7d87", 0.90, 0.0),
    "cliff_stone_dark":   ("#495561", 0.92, 0.0),
}


def srgb_to_linear(hexstr):
    h = hexstr.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92)
    return tuple(out)


def get_mat(name):
    """返回(或创建)名为 name 的平涂材质: Principled BSDF Base Color, 无贴图。"""
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    hexcol, rough, metal = PALETTE.get(name, ("#ff00ff", 0.5, 0.0))
    col = srgb_to_linear(hexcol)
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True  # 5.x 中默认即为 True (已弃用属性)
    except Exception:
        pass
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*col, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if name.startswith("glow_"):
        bsdf.inputs["Emission Color"].default_value = (*col, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 3.0
    m.diffuse_color = (*col, 1.0)  # Workbench 预览用
    m.roughness = rough
    return m


# ---------------------------------------------------------------------------
# 变换快捷函数
# ---------------------------------------------------------------------------
def T(x=0.0, y=0.0, z=0.0):
    if isinstance(x, (Vector, tuple, list)):
        return Matrix.Translation(V(x))
    return Matrix.Translation((x, y, z))


def R(axis, deg):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def S(x, y=None, z=None):
    y = x if y is None else y
    z = x if z is None else z
    return Matrix.Diagonal((x, y, z, 1.0))


def frame_matrix(origin, z_axis, up_hint=(0, 0, 1)):
    """局部 Z 轴 = z_axis, 局部 X 轴尽量水平。用于把贴花状小件贴到曲面上。"""
    z = V(z_axis).normalized()
    up = V(up_hint)
    x = up.cross(z)
    if x.length < 1e-6:
        x = V((1, 0, 0))
    x.normalize()
    y = z.cross(x)
    o = V(origin)
    return Matrix(((x.x, y.x, z.x, o.x),
                   (x.y, y.y, z.y, o.y),
                   (x.z, y.z, z.z, o.z),
                   (0, 0, 0, 1)))


def lerp(a, b, t):
    return a + (b - a) * t


def interp_profile(profile, t):
    """profile: [(t, value), ...] 升序; 线性插值。"""
    if t <= profile[0][0]:
        return profile[0][1]
    for (t0, v0), (t1, v1) in zip(profile, profile[1:]):
        if t <= t1:
            return lerp(v0, v1, (t - t0) / (t1 - t0))
    return profile[-1][1]


def cr_interp(seq, sub=1):
    """Catmull-Rom 平滑: 在相邻元组之间插入 sub 个点 (元组各分量独立插值)。"""
    seq = [tuple(s) for s in seq]
    n = len(seq)
    if n < 3 or sub <= 0:
        return seq
    out = []
    for i in range(n - 1):
        p0 = seq[max(i - 1, 0)]
        p1 = seq[i]
        p2 = seq[i + 1]
        p3 = seq[min(i + 2, n - 1)]
        for k in range(sub + 1):
            t = k / (sub + 1)
            out.append(tuple(
                0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t +
                       (-a + 3 * b - 3 * c + d) * t ** 3)
                for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(seq[-1])
    return out


# ---------------------------------------------------------------------------
# Geo: 纯数据几何体 (verts, faces, tags)。tags 用于给不同面分配不同材质。
# ---------------------------------------------------------------------------
class Geo:
    def __init__(self, verts=None, faces=None, tags=None):
        self.verts = [V(v) for v in (verts or [])]
        self.faces = [tuple(f) for f in (faces or [])]
        self.tags = list(tags) if tags is not None else [None] * len(self.faces)

    def extend(self, other, tag=None):
        off = len(self.verts)
        self.verts += [v.copy() for v in other.verts]
        self.faces += [tuple(i + off for i in f) for f in other.faces]
        if tag is None:
            self.tags += other.tags
        else:
            self.tags += [tag] * len(other.faces)
        return self

    def transform(self, m):
        self.verts = [m @ v for v in self.verts]
        if m.determinant() < 0:
            self.faces = [tuple(reversed(f)) for f in self.faces]
        return self

    def map_verts(self, fn):
        self.verts = [V(fn(v)) for v in self.verts]
        return self

    def to_bm(self):
        bm = bmesh.new()
        bv = [bm.verts.new(v) for v in self.verts]
        for f in self.faces:
            if len(set(f)) < 3:
                continue
            try:
                bm.faces.new([bv[i] for i in f])
            except ValueError:
                pass
        bm.normal_update()
        return bm


def geo_from_bm(bm, free=True):
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    g = Geo([v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])
    if free:
        bm.free()
    return g


def _ring(cx, cy, z, rx, ry, seg, exp=2.0, phase=0.0):
    pts = []
    for i in range(seg):
        a = 2 * math.pi * i / seg + phase
        c, s = math.cos(a), math.sin(a)
        if exp != 2.0:
            c = math.copysign(abs(c) ** (2.0 / exp), c)
            s = math.copysign(abs(s) ** (2.0 / exp), s)
        pts.append(V((cx + rx * c, cy + ry * s, z)))
    return pts


def _norm_ring(r):
    z, rx, ry = r[0], r[1], r[2]
    cx = r[3] if len(r) > 3 else 0.0
    cy = r[4] if len(r) > 4 else 0.0
    return z, rx, ry, cx, cy


def loft(rings, seg=16, cap_bottom=True, cap_top=True, exp=2.0, phase=0.0, smooth_sub=0):
    """沿 Z 轴放样: rings = [(z, rx, ry, cx, cy), ...] (z 升序)。
    cap_*: False=开口, True=平盖, 数值=盖中心沿轴偏移(做圆头/尖头)。
    返回 Geo, tags: 'side' / 'bottom' / 'top'。"""
    rings = [_norm_ring(r) for r in rings]
    if smooth_sub:
        rings = cr_interp(rings, smooth_sub)
    g = Geo()
    for z, rx, ry, cx, cy in rings:
        g.verts += _ring(cx, cy, z, rx, ry, seg, exp, phase)
    n = len(rings)
    for j in range(n - 1):
        for i in range(seg):
            a = j * seg + i
            b = j * seg + (i + 1) % seg
            c = (j + 1) * seg + (i + 1) % seg
            d = (j + 1) * seg + i
            g.faces.append((a, b, c, d))
            g.tags.append("side")
    if cap_bottom is not False and cap_bottom is not None:
        z, rx, ry, cx, cy = rings[0]
        off = 0.0 if cap_bottom is True else float(cap_bottom)
        ci = len(g.verts)
        g.verts.append(V((cx, cy, z - off)))
        for i in range(seg):
            g.faces.append((ci, (i + 1) % seg, i))
            g.tags.append("bottom")
    if cap_top is not False and cap_top is not None:
        z, rx, ry, cx, cy = rings[-1]
        off = 0.0 if cap_top is True else float(cap_top)
        ci = len(g.verts)
        base = (n - 1) * seg
        g.verts.append(V((cx, cy, z + off)))
        for i in range(seg):
            g.faces.append((ci, base + i, base + (i + 1) % seg))
            g.tags.append("top")
    return g


def loft_shell(rings, thick, seg=16, exp=2.0, cap_top=True, inner_rings=None, smooth_sub=0, phase=0.0):
    """有厚度的开口放样 (裙摆、袖口)。底部开口; cap_top=True 时顶部封闭, 否则顶部也开口。
    inner_rings: 内壁只做最下面的几圈 (节省面数), None=全部。
    tags: 'outer' / 'inner' / 'rim' / 'top'。"""
    rings = [_norm_ring(r) for r in rings]
    if smooth_sub:
        rings = cr_interp(rings, smooth_sub)
    n = len(rings)
    ni = n if (inner_rings is None or not cap_top) else max(2, min(n, inner_rings))
    g = Geo()
    for z, rx, ry, cx, cy in rings:
        g.verts += _ring(cx, cy, z, rx, ry, seg, exp, phase)
    for z, rx, ry, cx, cy in rings[:ni]:
        g.verts += _ring(cx, cy, z, max(rx - thick, 0.001), max(ry - thick, 0.001), seg, exp, phase)
    ib = n * seg
    for j in range(n - 1):
        for i in range(seg):
            i1 = (i + 1) % seg
            g.faces.append((j * seg + i, j * seg + i1, (j + 1) * seg + i1, (j + 1) * seg + i))
            g.tags.append("outer")
    for j in range(ni - 1):
        for i in range(seg):
            i1 = (i + 1) % seg
            g.faces.append((ib + (j + 1) * seg + i, ib + (j + 1) * seg + i1, ib + j * seg + i1, ib + j * seg + i))
            g.tags.append("inner")
    # 下缘
    for i in range(seg):
        i1 = (i + 1) % seg
        g.faces.append((i, ib + i, ib + i1, i1))
        g.tags.append("rim")
    if cap_top:
        z, rx, ry, cx, cy = rings[-1]
        ci = len(g.verts)
        g.verts.append(V((cx, cy, z)))
        base = (n - 1) * seg
        for i in range(seg):
            g.faces.append((ci, base + i, base + (i + 1) % seg))
            g.tags.append("top")
        if ni < n or True:
            z, rx, ry, cx, cy = rings[ni - 1]
            ci = len(g.verts)
            g.verts.append(V((cx, cy, z)))
            base = ib + (ni - 1) * seg
            for i in range(seg):
                g.faces.append((ci, base + (i + 1) % seg, base + i))
                g.tags.append("inner")
    else:
        # 上缘也开口: 连接外壁与内壁的上缘
        to = (n - 1) * seg
        ti = ib + (n - 1) * seg
        for i in range(seg):
            i1 = (i + 1) % seg
            g.faces.append((to + i, to + i1, ti + i1, ti + i))
            g.tags.append("rim")
    return g


def sweep(points, radii, seg=8, normals=None, cap0=True, cap1=True, exp=2.0, phase=0.0, smooth_sub=0):
    """沿折线扫掠椭圆截面。radii: [(a, b)] a=侧向半径, b=法向半径。
    normals: 每点参考法向(或单个向量), 控制扁平截面朝向 (头发贴头皮)。
    半径为 0 的端点自动收成尖头。"""
    pts = [V(p) for p in points]
    rad = [tuple(r) if isinstance(r, (tuple, list)) else (r, r) for r in radii]
    if normals is not None:
        if isinstance(normals, Vector) or (len(normals) == 3 and isinstance(normals[0], (int, float))):
            normals = [V(normals)] * len(pts)
    nrm = [V(n) for n in normals] if normals is not None else None
    if smooth_sub:
        packed = [tuple(p) + tuple(r) + (tuple(nrm[i]) if nrm else ()) for i, (p, r) in enumerate(zip(pts, rad))]
        packed = cr_interp(packed, smooth_sub)
        pts = [V(p[0:3]) for p in packed]
        rad = [(max(p[3], 0.0), max(p[4], 0.0)) for p in packed]
        if nrm:
            nrm = [V(p[5:8]) for p in packed]
    n = len(pts)
    tang = []
    for i in range(n):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        tang.append(t.normalized())
    # 参考法向 (平行传输)
    frames = []
    prevN = None
    for i in range(n):
        t = tang[i]
        if nrm is not None:
            N = nrm[i] - t * nrm[i].dot(t)
            if N.length < 1e-6:
                N = prevN if prevN is not None else V((0, 0, 1))
        elif prevN is None:
            up = V((0, 0, 1)) if abs(t.z) < 0.9 else V((1, 0, 0))
            N = up - t * up.dot(t)
        else:
            N = prevN - t * prevN.dot(t)
            if N.length < 1e-6:
                N = V((0, 0, 1))
        N.normalize()
        B = N.cross(t).normalized()
        frames.append((B, N))
        prevN = N
    g = Geo()
    tip0 = rad[0][0] < 1e-6 and rad[0][1] < 1e-6
    tip1 = rad[-1][0] < 1e-6 and rad[-1][1] < 1e-6
    ring_ids = []
    for i in range(n):
        if (i == 0 and tip0) or (i == n - 1 and tip1):
            ring_ids.append(len(g.verts))
            g.verts.append(pts[i].copy())
            continue
        B, N = frames[i]
        a, b = rad[i]
        ring_ids.append(len(g.verts))
        for k in range(seg):
            ang = 2 * math.pi * k / seg + phase
            c, s = math.cos(ang), math.sin(ang)
            if exp != 2.0:
                c = math.copysign(abs(c) ** (2.0 / exp), c)
                s = math.copysign(abs(s) ** (2.0 / exp), s)
            g.verts.append(pts[i] + B * (a * c) + N * (b * s))
    for i in range(n - 1):
        A = ring_ids[i]
        Bi = ring_ids[i + 1]
        t0 = (i == 0 and tip0)
        t1 = (i + 1 == n - 1 and tip1)
        for k in range(seg):
            k1 = (k + 1) % seg
            if t0:
                g.faces.append((A, Bi + k1, Bi + k))
            elif t1:
                g.faces.append((A + k, A + k1, Bi))
            else:
                g.faces.append((A + k, A + k1, Bi + k1, Bi + k))
            g.tags.append("side")
    if cap0 and not tip0:
        ci = len(g.verts)
        g.verts.append(pts[0].copy())
        for k in range(seg):
            g.faces.append((ci, ring_ids[0] + (k + 1) % seg, ring_ids[0] + k))
            g.tags.append("cap")
    if cap1 and not tip1:
        ci = len(g.verts)
        g.verts.append(pts[-1].copy())
        for k in range(seg):
            g.faces.append((ci, ring_ids[-1] + k, ring_ids[-1] + (k + 1) % seg))
            g.tags.append("cap")
    return g


def ribbon(points, normals, width, thick, smooth_sub=0):
    """矩形截面扫掠 (衣领滚边、腰带、眉毛等)。width/thick 可为常数或每点列表。"""
    n = len(points)
    w = width if isinstance(width, (list, tuple)) else [width] * n
    t = thick if isinstance(thick, (list, tuple)) else [thick] * n
    k = 1.0 / math.sqrt(2.0)
    radii = [(w[i] * 0.5 / k, t[i] * 0.5 / k) for i in range(n)]
    return sweep(points, radii, seg=4, normals=normals, phase=math.pi / 4, smooth_sub=smooth_sub)


def box(size, center=(0, 0, 0), bevel=0.0, segs=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = V((v.co.x * size[0] + center[0], v.co.y * size[1] + center[1], v.co.z * size[2] + center[2]))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=bevel, segments=segs,
                        affect='EDGES', profile=0.5, clamp_overlap=True)
    return geo_from_bm(bm)


def cylinder(r, z0, z1, seg=12, cx=0.0, cy=0.0, caps=True, r1=None):
    r1 = r if r1 is None else r1
    return loft([(z0, r, r, cx, cy), (z1, r1, r1, cx, cy)], seg, cap_bottom=caps, cap_top=caps)


def icosphere(radius=1.0, subdiv=2):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    return geo_from_bm(bm)


def uvsphere(radius=1.0, u=16, v=8):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
    return geo_from_bm(bm)


def torus(R_, r, seg=24, rseg=8):
    """XY 平面上的圆环, 中心在原点。"""
    g = Geo()
    for i in range(seg):
        a = 2 * math.pi * i / seg
        ca, sa = math.cos(a), math.sin(a)
        for j in range(rseg):
            b = 2 * math.pi * j / rseg
            rr = R_ + r * math.cos(b)
            g.verts.append(V((rr * ca, rr * sa, r * math.sin(b))))
    for i in range(seg):
        i1 = (i + 1) % seg
        for j in range(rseg):
            j1 = (j + 1) % rseg
            g.faces.append((i * rseg + j, i1 * rseg + j, i1 * rseg + j1, i * rseg + j1))
            g.tags.append("side")
    return g


def polygon_prism(pts2d, z0, z1, top_tag="top"):
    """把 2D 多边形 (逆时针) 挤出为棱柱。"""
    n = len(pts2d)
    g = Geo()
    for x, y in pts2d:
        g.verts.append(V((x, y, z0)))
    for x, y in pts2d:
        g.verts.append(V((x, y, z1)))
    g.faces.append(tuple(reversed(range(n))))
    g.tags.append("bottom")
    g.faces.append(tuple(range(n, 2 * n)))
    g.tags.append(top_tag)
    for i in range(n):
        i1 = (i + 1) % n
        g.faces.append((i, i1, n + i1, n + i))
        g.tags.append("side")
    return g


def disc_shape(w, h, seg=14, thick=0.003, tilt=0.0):
    """局部 XY 平面上的椭圆薄片 (眼睛、宝石), 沿 +Z 挤出。"""
    g = loft([(0.0, w, h), (thick, w, h)], seg, cap_bottom=True, cap_top=True)
    if tilt:
        g.transform(R('Z', tilt))
    return g


def noise_displace(g, amp, freq, seed_off=(0, 0, 0), along_normal_of_center=True, center=None):
    c = V(center) if center is not None else sum(g.verts, V()) / max(len(g.verts), 1)
    so = V(seed_off)
    out = []
    for v in g.verts:
        d = v - c
        n = noise.noise(v * freq + so)
        if d.length > 1e-6:
            out.append(v + d.normalized() * amp * n)
        else:
            out.append(v)
    g.verts = out
    return g


# ---------------------------------------------------------------------------
# 需要 depsgraph 的操作: 细分 / 减面 / 元球
# ---------------------------------------------------------------------------
def _eval_with_modifier(g_or_mesh, mod_type, **props):
    if isinstance(g_or_mesh, Geo):
        me = bpy.data.meshes.new("_tmp")
        bm = g_or_mesh.to_bm()
        bm.to_mesh(me)
        bm.free()
    else:
        me = g_or_mesh
    ob = bpy.data.objects.new("_tmp", me)
    bpy.context.scene.collection.objects.link(ob)
    md = ob.modifiers.new("m", mod_type)
    for k, v in props.items():
        setattr(md, k, v)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bm2 = bmesh.new()
    bm2.from_mesh(me2)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    bpy.data.meshes.remove(me2)
    return geo_from_bm(bm2)


def subsurf(g, levels=1):
    return _eval_with_modifier(g, 'SUBSURF', levels=levels, render_levels=levels)


def decimate(g, ratio):
    return _eval_with_modifier(g, 'DECIMATE', ratio=ratio)


def metaball_geo(balls, resolution=0.2, threshold=0.6):
    """balls: [((x,y,z), radius, (sx,sy,sz)?)] -> 融合的光滑团块 Geo。"""
    mb = bpy.data.metaballs.new("_meta")
    mb.resolution = resolution
    mb.render_resolution = resolution
    mb.threshold = threshold
    for b in balls:
        e = mb.elements.new()
        e.co = V(b[0])
        e.radius = b[1]
        if len(b) > 2:
            e.type = 'ELLIPSOID'
            e.size_x, e.size_y, e.size_z = b[2]
    ob = bpy.data.objects.new("_meta", mb)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.objects.remove(ob)
    bpy.data.metaballs.remove(mb)
    bpy.data.meshes.remove(me)
    return geo_from_bm(bm)


# ---------------------------------------------------------------------------
# 曲面射线投射 (把衣领/眼睛/头发贴在已有曲面上)
# ---------------------------------------------------------------------------
class Surface:
    def __init__(self, *geos):
        g = Geo()
        for x in geos:
            g.extend(x)
        self.bm = g.to_bm()
        self.bvh = BVHTree.FromBMesh(self.bm)

    def hit(self, origin, direction):
        loc, nrm, idx, dist = self.bvh.ray_cast(V(origin), V(direction).normalized())
        if loc is None:
            return None, None
        return loc, nrm

    def radial(self, z, ang_deg, cx=0.0, cy=0.0, far=2.0):
        """从外向轴心水平射线: 角度 0=+X(角色左), -90=-Y(正面)。"""
        a = math.radians(ang_deg)
        d = V((math.cos(a), math.sin(a), 0.0))
        o = V((cx, cy, z)) + d * far
        return self.hit(o, -d)

    def front(self, x, z, far=2.0):
        return self.hit((x, -far, z), (0, 1, 0))

    def free(self):
        self.bm.free()


# ---------------------------------------------------------------------------
# MeshBuilder: 累积多个 Geo -> 一个网格对象 (每个材质一个槽)
# ---------------------------------------------------------------------------
class MB:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []
        self.xf = Matrix.Identity(4)
        self._stack = []

    def push(self, m):
        self._stack.append(self.xf.copy())
        self.xf = self.xf @ m

    def pop(self):
        self.xf = self._stack.pop()

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def add(self, g, mat, smooth=True, xf=None):
        """mat: 材质名 | {tag: 材质名} | callable(face_center, face_normal, tag)->材质名"""
        M = self.xf @ xf if xf is not None else self.xf
        flip = M.determinant() < 0
        bv = [self.bm.verts.new(M @ v) for v in g.verts]
        for k, f in enumerate(g.faces):
            if len(set(f)) < 3:
                continue
            idx = list(reversed(f)) if flip else list(f)
            try:
                face = self.bm.faces.new([bv[i] for i in idx])
            except ValueError:
                continue
            tag = g.tags[k] if k < len(g.tags) else None
            if isinstance(mat, dict):
                m = mat.get(tag, mat.get(None))
            elif callable(mat):
                face.normal_update()
                m = mat(face.calc_center_median(), face.normal, tag)
            else:
                m = mat
            face.material_index = self._mi(m)
            face.smooth = smooth
        return self

    def tri_count(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)

    def build(self, pivot=(0, 0, 0), parent=None, smooth_angle=40.0):
        """生成对象: 网格顶点相对 pivot (=对象原点, 世界坐标)。"""
        bm = self.bm
        piv = V(pivot)
        bmesh.ops.translate(bm, verts=list(bm.verts), vec=-piv)
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
        bm.normal_update()
        if smooth_angle is not None:
            lim = math.radians(smooth_angle)
            for e in bm.edges:
                lf = e.link_faces
                if len(lf) == 2 and lf[0].smooth and lf[1].smooth:
                    if lf[0].normal.angle(lf[1].normal, 0.0) > lim:
                        e.smooth = False
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(get_mat(m))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        set_parent(ob, parent, piv)
        return ob


WORLD_PIVOT = {}


def set_parent(ob, parent, world_pivot):
    WORLD_PIVOT[ob.name] = V(world_pivot)
    if parent is not None:
        ob.parent = parent
        ob.location = V(world_pivot) - WORLD_PIVOT[parent.name]
    else:
        ob.location = V(world_pivot)


def make_empty(name, world_pos, parent=None, size=0.05):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'PLAIN_AXES'
    e.empty_display_size = size
    bpy.context.scene.collection.objects.link(e)
    set_parent(e, parent, V(world_pos))
    return e


# ---------------------------------------------------------------------------
# 场景管理 / 导出
# ---------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    WORLD_PIVOT.clear()


def scene_tri_count():
    dg = bpy.context.evaluated_depsgraph_get()
    total = 0
    for ob in bpy.context.scene.objects:
        if ob.type == 'MESH':
            me = ob.evaluated_get(dg).data
            total += sum(len(p.vertices) - 2 for p in me.polygons)
    return total


def export_asset(name, out_dir, blend_dir=None):
    os.makedirs(out_dir, exist_ok=True)
    bpy.context.view_layer.update()
    if blend_dir:
        os.makedirs(blend_dir, exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(blend_dir, name + ".blend"), compress=True)
    path = os.path.join(out_dir, name + ".glb")
    has_rig = any(o.type == 'ARMATURE' for o in bpy.context.scene.objects)
    kwargs = dict(
        filepath=path,
        export_format='GLB',
        use_selection=False,
        export_apply=not has_rig,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_materials='EXPORT',
        export_animations=has_rig,
        export_extras=False,
    )
    if has_rig:
        kwargs.update(dict(
            export_skins=True,
            export_animation_mode='NLA_TRACKS',
            export_nla_strips=True,
            export_anim_slide_to_zero=True,
            export_optimize_animation_size=False,
        ))
    bpy.ops.export_scene.gltf(**kwargs)
    return path


def print_pivots():
    bpy.context.view_layer.update()
    for ob in sorted(bpy.context.scene.objects, key=lambda o: o.name):
        p = ob.matrix_world.translation
        par = ob.parent.name if ob.parent else "-"
        tris = sum(len(f.vertices) - 2 for f in ob.data.polygons) if ob.type == 'MESH' else 0
        print("    PIVOT %-10s parent=%-8s world=(%.3f, %.3f, %.3f)  tris=%d" % (ob.name, par, p.x, p.y, p.z, tris))
