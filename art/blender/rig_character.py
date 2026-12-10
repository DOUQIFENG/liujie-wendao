"""
rig_character.py — 《六界问道》角色真骨骼绑定、平滑蒙皮权重与 21 套烘焙骨骼动画模块 (Blender 5.2)。

生成 18 根完整人形 + 飘动长发/下裳骨骼 (Rig)，将角色各部位按解剖学平滑过渡赋权并合并为单张蒙皮网格，
烘焙 21 套 NLA 关键帧骨骼动画导出至 glTF (.glb)，供 Godot 4.7 原生 Skeleton3D + AnimationPlayer + BoneAttachment3D 驱动。

坐标约定 (Blender): +Z 向上, -Y 朝前, +X 角色左侧。
"""
import math
import bpy
from mathutils import Vector

FPS = 30

# 朝上骨骼: (+X 前倾, +Y 左转, +Z 右歪)
UP_BONES = {"Root", "Hips", "Spine", "Chest", "Neck", "Head"}


def _smooth01(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _add_weight(obj, v_idx, bone_name, w):
    if w <= 1e-4:
        return
    vg = obj.vertex_groups.get(bone_name)
    if vg is None:
        vg = obj.vertex_groups.new(name=bone_name)
    vg.add([v_idx], w, 'ADD')


def _normalize_weights(obj):
    for v in obj.data.vertices:
        tot = sum(g.weight for g in v.groups)
        if tot > 1e-6:
            for g in v.groups:
                g.weight /= tot


def _paint_part_weights(part_name, obj, p):
    """按部件语义与世界 Z 坐标写入平滑关节权重（手肘、膝盖、腰胸、长发、下裳均平滑过渡）。"""
    hz = p["hz"]
    wx = p["wx"]
    mw = obj.matrix_world
    sh_z = p["SHOULDER_Z"] * hz
    elbow_z = (p["SHOULDER_Z"] - 0.29) * hz
    wrist_z = (p["SHOULDER_Z"] - 0.58) * hz
    head_z = p["HEAD_Z"] * hz
    knee_z = 0.48 * hz
    ankle_z = 0.08 * hz

    for v in obj.data.vertices:
        wp = mw @ v.co
        z = wp.z
        x = wp.x
        y = wp.y
        i = v.index

        if part_name == "Torso":
            if z < 1.04 * hz:
                t = _smooth01((z - 0.94 * hz) / (0.12 * hz))
                _add_weight(obj, i, "Hips", 1.0 - t)
                _add_weight(obj, i, "Spine", t)
            elif z < 1.26 * hz:
                t = _smooth01((z - 1.12 * hz) / (0.14 * hz))
                _add_weight(obj, i, "Spine", 1.0 - t)
                _add_weight(obj, i, "Chest", t)
            elif z < 1.43 * hz:
                _add_weight(obj, i, "Chest", 1.0)
            else:
                t = _smooth01((z - 1.43 * hz) / (0.05 * hz))
                _add_weight(obj, i, "Chest", 1.0 - t)
                _add_weight(obj, i, "Neck", t)

        elif part_name == "Head":
            if z < head_z + 0.05 * hz:
                t = _smooth01((z - (head_z - 0.03 * hz)) / (0.08 * hz))
                _add_weight(obj, i, "Neck", 1.0 - t)
                _add_weight(obj, i, "Head", t)
            else:
                _add_weight(obj, i, "Head", 1.0)

        elif part_name == "Hair":
            # 后披长发下段平滑绑定到 HairBack，随奔跑/挥剑/御剑飘动
            if y > 0.072 * wx and z < head_z + 0.14 * hz:
                t = _smooth01((head_z + 0.14 * hz - z) / (0.30 * hz)) * 0.88
                _add_weight(obj, i, "Head", 1.0 - t)
                _add_weight(obj, i, "HairBack", t)
            else:
                _add_weight(obj, i, "Head", 1.0)

        elif part_name in ("ArmL", "ArmR"):
            suf = "L" if part_name == "ArmL" else "R"
            if z > elbow_z + 0.055 * hz:
                # 肩部柔和融合一点 Chest 防止撕裂
                t_sh = _smooth01((z - (sh_z - 0.03 * hz)) / (0.08 * hz)) * 0.25
                _add_weight(obj, i, "Chest", t_sh)
                _add_weight(obj, i, "UpperArm" + suf, 1.0 - t_sh)
            elif z > elbow_z - 0.055 * hz:
                t = _smooth01((elbow_z + 0.055 * hz - z) / (0.11 * hz))
                _add_weight(obj, i, "UpperArm" + suf, 1.0 - t)
                _add_weight(obj, i, "Forearm" + suf, t)
            elif z > wrist_z + 0.035 * hz:
                _add_weight(obj, i, "Forearm" + suf, 1.0)
            elif z > wrist_z - 0.035 * hz:
                t = _smooth01((wrist_z + 0.035 * hz - z) / (0.07 * hz))
                _add_weight(obj, i, "Forearm" + suf, 1.0 - t)
                _add_weight(obj, i, "Hand" + suf, t)
            else:
                _add_weight(obj, i, "Hand" + suf, 1.0)

        elif part_name in ("LegL", "LegR"):
            suf = "L" if part_name == "LegL" else "R"
            if z > knee_z + 0.055 * hz:
                t_hip = _smooth01((z - 0.85 * hz) / (0.08 * hz)) * 0.25
                _add_weight(obj, i, "Hips", t_hip)
                _add_weight(obj, i, "Thigh" + suf, 1.0 - t_hip)
            elif z > knee_z - 0.055 * hz:
                t = _smooth01((knee_z + 0.055 * hz - z) / (0.11 * hz))
                _add_weight(obj, i, "Thigh" + suf, 1.0 - t)
                _add_weight(obj, i, "Shin" + suf, t)
            elif z > ankle_z + 0.03 * hz:
                _add_weight(obj, i, "Shin" + suf, 1.0)
            else:
                t = _smooth01((ankle_z + 0.03 * hz - z) / (0.06 * hz))
                _add_weight(obj, i, "Shin" + suf, 1.0 - t)
                _add_weight(obj, i, "Foot" + suf, t)

        elif part_name == "Robe":
            # 腰部固着于 Hips，下摆平滑分配给 RobeFront/RobeBack + 少量左右腿带动
            skirt_t = _smooth01((0.92 * hz - z) / (0.55 * hz))
            w_hips = 1.0 - skirt_t * 0.90
            rem = 1.0 - w_hips
            _add_weight(obj, i, "Hips", w_hips)
            front_w = _smooth01((-y + 0.06 * wx) / (0.12 * wx))
            leg_share = 0.32 * _smooth01((abs(x) - 0.04 * wx) / (0.14 * wx))
            rb_share = 1.0 - leg_share
            _add_weight(obj, i, "RobeFront", rem * rb_share * front_w)
            _add_weight(obj, i, "RobeBack", rem * rb_share * (1.0 - front_w))
            if leg_share > 1e-4:
                _add_weight(obj, i, "ThighL" if x >= 0 else "ThighR", rem * leg_share)

        elif part_name == "Beard":
            # 上段紧贴下颌绑定到 Head，垂至胸口部分平滑过渡至 Chest，转头不穿模
            t = _smooth01((head_z + 0.04 * hz - z) / (0.20 * hz)) * 0.82
            _add_weight(obj, i, "Head", 1.0 - t)
            _add_weight(obj, i, "Chest", t)

        elif part_name == "Cape":
            # 披风肩部固定在 Chest，向下平滑过渡给 RobeBack 随奔跑/挥砍/御剑猎猎飘扬
            t = _smooth01((1.34 * hz - z) / (0.48 * hz)) * 0.92
            _add_weight(obj, i, "Chest", 1.0 - t)
            _add_weight(obj, i, "RobeBack", t)

        elif part_name == "FoxTails":
            # 三条狐尾根部锚定在 Hips，沿尾部展开长度平滑过渡到 RobeBack 随移动/挥击摆动
            dist = math.hypot(x * 0.55, max(0.0, y - 0.09 * wx))
            t = _smooth01(dist / (0.20 * wx)) * 0.92
            _add_weight(obj, i, "Hips", 1.0 - t)
            _add_weight(obj, i, "RobeBack", t)

        elif part_name == "Scarf":
            # 仙子披帛：肩背高拱段随 Chest（略融 HairBack），垂落长飘带平滑过渡到 RobeBack
            if z > 1.26 * hz:
                t_hb = _smooth01((y - 0.06 * wx) / (0.14 * wx)) * 0.35
                _add_weight(obj, i, "Chest", 1.0 - t_hb)
                _add_weight(obj, i, "HairBack", t_hb)
            else:
                t = _smooth01((1.26 * hz - z) / (0.42 * hz)) * 0.90
                _add_weight(obj, i, "Chest", 1.0 - t)
                _add_weight(obj, i, "RobeBack", t)

    _normalize_weights(obj)


def _build_armature(p):
    """创建 18 根标准人形 + 长发 + 下裳骨骼。"""
    wx, hz = p["wx"], p["hz"]
    arm_x = p["arm_x"] * wx
    leg_x = p["LEG_X"] * wx
    sh_z = p["SHOULDER_Z"] * hz
    head_z = p["HEAD_Z"] * hz
    hips_z = p["HIPS_Z"] * hz
    hip_j_z = p["HIP_JOINT_Z"] * hz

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

    add_bone("Root", (0, 0, 0), (0, 0, 0.20 * hz))
    add_bone("Hips", (0, 0, hips_z), (0, 0, 1.08 * hz), "Root")
    add_bone("Spine", (0, 0, 1.08 * hz), (0, 0, 1.24 * hz), "Hips", True)
    add_bone("Chest", (0, 0, 1.24 * hz), (0, 0, 1.42 * hz), "Spine", True)
    add_bone("Neck", (0, 0, 1.42 * hz), (0, 0, head_z), "Chest", True)
    add_bone("Head", (0, 0, head_z), (0, 0, (p["HEAD_Z"] + 0.25) * hz), "Neck", True)
    add_bone("HairBack", (0, 0.11 * wx, (p["HEAD_Z"] + 0.13) * hz), (0, 0.14 * wx, (p["HEAD_Z"] - 0.25) * hz), "Head")

    for s, suf in ((1, "L"), (-1, "R")):
        px = s * arm_x
        add_bone("UpperArm" + suf, (px, 0, sh_z), (px, 0, (p["SHOULDER_Z"] - 0.29) * hz), "Chest")
        add_bone("Forearm" + suf, (px, 0, (p["SHOULDER_Z"] - 0.29) * hz), (px, 0, (p["SHOULDER_Z"] - 0.58) * hz), "UpperArm" + suf, True)
        add_bone("Hand" + suf, (px, -0.004 * wx, (p["SHOULDER_Z"] - 0.58) * hz), (px, -0.004 * wx, (p["SHOULDER_Z"] - 0.72) * hz), "Forearm" + suf, True)

        lx = s * leg_x
        add_bone("Thigh" + suf, (lx, 0, hip_j_z), (lx, 0, 0.48 * hz), "Hips")
        add_bone("Shin" + suf, (lx, 0, 0.48 * hz), (lx, 0, 0.08 * hz), "Thigh" + suf, True)
        add_bone("Foot" + suf, (lx, 0, 0.08 * hz), (lx, -0.14 * wx, 0.02 * hz), "Shin" + suf, True)

    add_bone("RobeFront", (0, -0.14 * wx, 0.88 * hz), (0, -0.20 * wx, 0.24 * hz), "Hips")
    add_bone("RobeBack", (0, 0.14 * wx, 0.88 * hz), (0, 0.20 * wx, 0.24 * hz), "Hips")

    bpy.ops.object.mode_set(mode='OBJECT')
    return arm_obj


def _pose_euler(bone_name, fwd_deg=0.0, twist_left_deg=0.0, out_right_deg=0.0):
    """
    统一直观角度（度）转换为 Blender 骨骼局部欧拉角 (弧度)：
      - UP_BONES (Hips/Spine/Chest/Neck/Head):
          fwd_deg > 0 = 向前俯身/低头
          twist_left_deg > 0 = 向左转体
          out_right_deg > 0 = 向右歪斜
      - DOWN_BONES (四肢/下裳/长发):
          fwd_deg > 0 = 向前抬起（手肘向前弯传正值；膝盖向后弯传负值！）
          twist_left_deg > 0 = 绕骨轴向左旋
          out_right_deg > 0 = 向角色右侧摆动（左臂外展传负值，右臂外展传正值）
    """
    if bone_name in UP_BONES:
        return (math.radians(fwd_deg), math.radians(twist_left_deg), math.radians(out_right_deg))
    return (math.radians(-fwd_deg), math.radians(-twist_left_deg), math.radians(out_right_deg))


def _bake_clip(arm_obj, clip_name, keyframes, bone_names, loc_scale=1.0):
    """将 {frame: {bone: (fwd, twist_l, right) 或 (fwd, twist_l, right, (dx,dy,dz))}} 烘焙为 NLA Track。"""
    act = bpy.data.actions.new(name=clip_name)
    arm_obj.animation_data.action = act
    frames = sorted(keyframes.keys())
    for fr in frames:
        pose_map = keyframes[fr]
        for bn in bone_names:
            pb = arm_obj.pose.bones[bn]
            pb.rotation_mode = 'XYZ'
            spec = pose_map.get(bn)
            if spec is None:
                pb.rotation_euler = (0.0, 0.0, 0.0)
                pb.location = (0.0, 0.0, 0.0)
            elif len(spec) == 4:
                pb.rotation_euler = _pose_euler(bn, spec[0], spec[1], spec[2])
                # Hips 骨骼局部 +Y = 世界 +Z（向上），局部 +Z = 世界 -Y（朝前）
                dx, dy_up, dz_fwd = (c * loc_scale for c in spec[3])
                pb.location = (dx, dy_up, dz_fwd) if bn in UP_BONES else (dx, -dy_up, -dz_fwd)
            else:
                pb.rotation_euler = _pose_euler(bn, spec[0], spec[1], spec[2])
                pb.location = (0.0, 0.0, 0.0)
            pb.keyframe_insert(data_path='rotation_euler', frame=fr)
            if bn == "Hips":
                pb.keyframe_insert(data_path='location', frame=fr)

    # 压入独立 NLA Track（glTF 导出器按每个 NLA Track 输出独立 Godot Animation！）
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = clip_name
    strip = track.strips.new(clip_name, frames[0], act)
    strip.name = clip_name
    arm_obj.animation_data.action = None


def _build_all_animations(arm_obj, loc_scale=1.0):
    """制作全部 21 套仙侠实战与修行骨骼动画（含真实肘/膝弯曲、腰胸扭转、飘发与衣摆联动）。"""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='POSE')
    arm_obj.animation_data_create()
    bones = [b.name for b in arm_obj.pose.bones]

    def bake(clip_name, keyframes, bone_names):
        _bake_clip(arm_obj, clip_name, keyframes, bone_names, loc_scale=loc_scale)

    # 1. idle（循环 60 帧 = 2.0s）：自然呼吸 + 微抬持剑手肘 + 长发微拂
    bake("idle", {
        1: {
            "Spine": (2, 0, 0), "Chest": (2, 0, 0), "Head": (-2, 0, 0),
            "UpperArmL": (4, 0, -8), "ForearmL": (16, 0, 0),
            "UpperArmR": (10, 0, 10), "ForearmR": (24, 0, 0),
            "ThighL": (2, 0, -2), "ShinL": (-4, 0, 0),
            "ThighR": (-2, 0, 2), "ShinR": (-4, 0, 0),
            "HairBack": (-5, 0, 0), "RobeFront": (3, 0, 0), "RobeBack": (-4, 0, 0),
        },
        30: {
            "Hips": (0, 0, 0, (0, 0.012, 0)),
            "Spine": (-1, 0, 0), "Chest": (-2, 0, 0), "Head": (1, 2, 0),
            "UpperArmL": (2, 0, -10), "ForearmL": (18, 0, 0),
            "UpperArmR": (14, 0, 12), "ForearmR": (28, 0, 0),
            "ThighL": (2, 0, -2), "ShinL": (-4, 0, 0),
            "ThighR": (-2, 0, 2), "ShinR": (-4, 0, 0),
            "HairBack": (-10, 0, 2), "RobeFront": (4, 0, 0), "RobeBack": (-8, 0, 0),
        },
        60: {
            "Spine": (2, 0, 0), "Chest": (2, 0, 0), "Head": (-2, 0, 0),
            "UpperArmL": (4, 0, -8), "ForearmL": (16, 0, 0),
            "UpperArmR": (10, 0, 10), "ForearmR": (24, 0, 0),
            "ThighL": (2, 0, -2), "ShinL": (-4, 0, 0),
            "ThighR": (-2, 0, 2), "ShinR": (-4, 0, 0),
            "HairBack": (-5, 0, 0), "RobeFront": (3, 0, 0), "RobeBack": (-4, 0, 0),
        },
    }, bones)

    # 2. run（循环 24 帧 = 0.8s）：真正屈膝跨步、摆臂屈肘、腰胸反扭、长发下裳飘起！
    bake("run", {
        1: {
            "Hips": (6, 8, 0, (0, -0.04, 0)),
            "Spine": (8, -6, 0), "Chest": (6, -8, 0), "Head": (-10, 4, 0),
            "ThighL": (46, 0, -2), "ShinL": (-28, 0, 0), "FootL": (14, 0, 0),
            "ThighR": (-38, 0, 2), "ShinR": (-68, 0, 0), "FootR": (-16, 0, 0),
            "UpperArmL": (-36, 0, -10), "ForearmL": (58, 0, 0),
            "UpperArmR": (34, 0, 12), "ForearmR": (64, 0, 0),
            "HairBack": (-26, 0, 5), "RobeFront": (32, 0, 0), "RobeBack": (-34, 0, 0),
        },
        7: {
            "Hips": (6, 0, 0, (0, 0.03, 0)),
            "Spine": (10, 0, 0), "Chest": (6, 0, 0), "Head": (-10, 0, 0),
            "ThighL": (8, 0, -2), "ShinL": (-18, 0, 0),
            "ThighR": (16, 0, 2), "ShinR": (-78, 0, 0),
            "UpperArmL": (0, 0, -10), "ForearmL": (52, 0, 0),
            "UpperArmR": (6, 0, 12), "ForearmR": (56, 0, 0),
            "HairBack": (-34, 0, 0), "RobeFront": (22, 0, 0), "RobeBack": (-40, 0, 0),
        },
        13: {
            "Hips": (6, -8, 0, (0, -0.04, 0)),
            "Spine": (8, 6, 0), "Chest": (6, 8, 0), "Head": (-10, -4, 0),
            "ThighL": (-38, 0, -2), "ShinL": (-68, 0, 0), "FootL": (-16, 0, 0),
            "ThighR": (46, 0, 2), "ShinR": (-28, 0, 0), "FootR": (14, 0, 0),
            "UpperArmL": (34, 0, -10), "ForearmL": (64, 0, 0),
            "UpperArmR": (-36, 0, 12), "ForearmR": (58, 0, 0),
            "HairBack": (-26, 0, -5), "RobeFront": (32, 0, 0), "RobeBack": (-34, 0, 0),
        },
        19: {
            "Hips": (6, 0, 0, (0, 0.03, 0)),
            "Spine": (10, 0, 0), "Chest": (6, 0, 0), "Head": (-10, 0, 0),
            "ThighL": (16, 0, -2), "ShinL": (-78, 0, 0),
            "ThighR": (8, 0, 2), "ShinR": (-18, 0, 0),
            "UpperArmL": (6, 0, -10), "ForearmL": (56, 0, 0),
            "UpperArmR": (0, 0, 12), "ForearmR": (52, 0, 0),
            "HairBack": (-34, 0, 0), "RobeFront": (22, 0, 0), "RobeBack": (-40, 0, 0),
        },
        24: {
            "Hips": (6, 8, 0, (0, -0.04, 0)),
            "Spine": (8, -6, 0), "Chest": (6, -8, 0), "Head": (-10, 4, 0),
            "ThighL": (46, 0, -2), "ShinL": (-28, 0, 0), "FootL": (14, 0, 0),
            "ThighR": (-38, 0, 2), "ShinR": (-68, 0, 0), "FootR": (-16, 0, 0),
            "UpperArmL": (-36, 0, -10), "ForearmL": (58, 0, 0),
            "UpperArmR": (34, 0, 12), "ForearmR": (64, 0, 0),
            "HairBack": (-26, 0, 5), "RobeFront": (32, 0, 0), "RobeBack": (-34, 0, 0),
        },
    }, bones)

    # 3. jump：腾空提膝展臂
    bake("jump", {
        1: {
            "Hips": (4, 0, 0, (0, 0.06, 0)), "Spine": (6, 0, 0), "Chest": (4, 0, 0),
            "ThighL": (54, 0, -6), "ShinL": (-78, 0, 0),
            "ThighR": (-12, 0, 6), "ShinR": (-42, 0, 0),
            "UpperArmL": (26, 0, -34), "ForearmL": (42, 0, 0),
            "UpperArmR": (26, 0, 34), "ForearmR": (42, 0, 0),
            "HairBack": (-30, 0, 0), "RobeBack": (-32, 0, 0),
        },
        15: {
            "Hips": (2, 0, 0, (0, 0.04, 0)), "Spine": (4, 0, 0), "Chest": (4, 0, 0),
            "ThighL": (48, 0, -6), "ShinL": (-72, 0, 0),
            "ThighR": (-8, 0, 6), "ShinR": (-38, 0, 0),
            "UpperArmL": (22, 0, -38), "ForearmL": (38, 0, 0),
            "UpperArmR": (22, 0, 38), "ForearmR": (38, 0, 0),
            "HairBack": (-36, 0, 0), "RobeBack": (-36, 0, 0),
        },
    }, bones)

    # 4. meditate（循环 60 帧）：标准盘腿打坐（双膝深屈外展 + 双手结印垂膝 + 吐纳起伏）
    med_base = {
        "Hips": (0, 0, 0, (0, -0.66, 0)),
        "Spine": (2, 0, 0), "Chest": (-2, 0, 0), "Head": (4, 0, 0),
        "ThighL": (78, -32, -38), "ShinL": (-118, 0, 14), "FootL": (20, 0, 0),
        "ThighR": (78, 32, 38), "ShinR": (-118, 0, -14), "FootR": (20, 0, 0),
        "UpperArmL": (22, 0, -18), "ForearmL": (64, -22, 16),
        "UpperArmR": (22, 0, 18), "ForearmR": (64, 22, -16),
        "RobeFront": (42, 0, 0), "RobeBack": (-14, 0, 0), "HairBack": (-6, 0, 0),
    }
    med_mid = dict(med_base)
    med_mid["Hips"] = (0, 0, 0, (0, -0.63, 0))
    med_mid["Chest"] = (-5, 0, 0)
    med_mid["HairBack"] = (-12, 0, 0)
    bake("meditate", {1: med_base, 30: med_mid, 60: med_base}, bones)

    # 5. fly（循环 40 帧）：御剑凌空破风姿势（单手负后、单手剑诀、长发下裳猎猎向后飘飞）
    fly_a = {
        "Hips": (8, -14, 0, (0, 0.04, 0)),
        "Spine": (6, 8, 0), "Chest": (4, 10, 0), "Head": (-12, -4, 0),
        "ThighL": (12, 0, -8), "ShinL": (-16, 0, 0),
        "ThighR": (-14, 0, 8), "ShinR": (-24, 0, 0),
        "UpperArmL": (-28, 0, -24), "ForearmL": (42, 0, 18),
        "UpperArmR": (42, 0, 20), "ForearmR": (46, 0, -12),
        "HairBack": (-58, 0, 6), "RobeFront": (-22, 0, 0), "RobeBack": (-54, 0, 0),
    }
    fly_b = dict(fly_a)
    fly_b["Hips"] = (8, -14, 0, (0, 0.09, 0))
    fly_b["HairBack"] = (-68, 0, -6)
    fly_b["RobeBack"] = (-64, 0, 0)
    bake("fly", {1: fly_a, 20: fly_b, 40: fly_a}, bones)

    # 6. block（循环 30 帧）：横剑格挡防御架势（屈膝扎马 + 右肘横剑护胸）
    blk = {
        "Hips": (6, -12, 0, (0, -0.10, 0)),
        "Spine": (8, 6, 0), "Chest": (6, 10, 0), "Head": (-8, -4, 0),
        "ThighL": (26, 0, -10), "ShinL": (-36, 0, 0),
        "ThighR": (-16, 0, 10), "ShinR": (-24, 0, 0),
        "UpperArmR": (72, 24, -18), "ForearmR": (82, 0, -35), "HandR": (10, 0, 0),
        "UpperArmL": (62, -20, 16), "ForearmL": (78, 0, 24),
        "HairBack": (-16, 0, 0), "RobeBack": (-16, 0, 0),
    }
    bake("block", {1: blk, 30: blk}, bones)

    # 7. channel（循环 30 帧）：摄魂/超度引导手诀
    ch_a = {
        "Hips": (4, -10, 0, (0, -0.06, 0)),
        "Spine": (8, -12, 0), "Chest": (6, -14, 0), "Head": (-6, 10, 0),
        "ThighL": (20, 0, -8), "ShinL": (-28, 0, 0),
        "ThighR": (-18, 0, 8), "ShinR": (-22, 0, 0),
        "UpperArmR": (96, 0, 6), "ForearmR": (22, 0, 0),
        "UpperArmL": (22, 0, -32), "ForearmL": (54, 0, 0),
        "HairBack": (-20, 0, 0),
    }
    ch_b = dict(ch_a)
    ch_b["UpperArmR"] = (102, 0, 10)
    ch_b["HairBack"] = (-28, 0, 6)
    bake("channel", {1: ch_a, 15: ch_b, 30: ch_a}, bones)

    # 8. kneel：重伤魂离半跪
    kn = {
        "Hips": (12, 0, 0, (0, -0.44, 0)),
        "Spine": (22, 0, 0), "Chest": (18, 0, 0), "Head": (24, 0, 0),
        "ThighL": (76, 0, -10), "ShinL": (-108, 0, 0),
        "ThighR": (22, 0, 10), "ShinR": (-115, 0, 0),
        "UpperArmL": (24, 0, -14), "ForearmL": (36, 0, 0),
        "UpperArmR": (24, 0, 14), "ForearmR": (36, 0, 0),
        "HairBack": (16, 0, 0), "RobeFront": (35, 0, 0),
    }
    bake("kneel", {1: kn, 30: kn}, bones)

    # 9. dead：倒地身亡
    dd = {
        "Hips": (-84, 0, 0, (0, -0.82, -0.18)),
        "Spine": (-8, 0, 0), "Head": (-12, 22, 0),
        "UpperArmL": (10, 0, -68), "ForearmL": (24, 0, 0),
        "UpperArmR": (10, 0, 68), "ForearmR": (24, 0, 0),
        "ThighL": (8, 0, -12), "ShinL": (-14, 0, 0),
        "ThighR": (4, 0, 14), "ShinR": (-10, 0, 0),
    }
    bake("dead", {1: dd, 15: dd}, bones)

    # 10. slash1（14 帧）：右肩高举斜劈斩（蓄力 → 爆发斜斩 → 收势）
    bake("slash1", {
        1: {
            "Hips": (4, -22, 0, (0, -0.05, 0)), "Spine": (-6, -18, 0), "Chest": (-8, -22, 0), "Head": (4, 24, 0),
            "UpperArmR": (132, -20, 42), "ForearmR": (66, 0, 0),
            "UpperArmL": (34, 0, -24), "ForearmL": (56, 0, 0),
            "ThighL": (18, 0, -8), "ShinL": (-26, 0, 0), "ThighR": (-18, 0, 8), "ShinR": (-24, 0, 0),
            "HairBack": (-18, 0, -12),
        },
        7: {
            "Hips": (12, 28, 0, (0, -0.12, 0.08)), "Spine": (14, 22, 0), "Chest": (14, 28, 0), "Head": (-14, -26, 0),
            "UpperArmR": (56, 25, -42), "ForearmR": (22, 0, 0), "HandR": (22, 0, 0),
            "UpperArmL": (-24, 0, -34), "ForearmL": (48, 0, 0),
            "ThighL": (-24, 0, -8), "ShinL": (-28, 0, 0), "ThighR": (36, 0, 10), "ShinR": (-42, 0, 0),
            "HairBack": (-42, 0, 18), "RobeBack": (-34, 0, 0),
        },
        14: {
            "Spine": (2, 0, 0), "UpperArmR": (16, 0, 12), "ForearmR": (28, 0, 0), "UpperArmL": (6, 0, -10), "ForearmL": (20, 0, 0),
        },
    }, bones)

    # 11. slash2（14 帧）：反手横撩斩
    bake("slash2", {
        1: {
            "Hips": (6, 26, 0, (0, -0.06, 0)), "Spine": (8, 22, 0), "Chest": (6, 26, 0), "Head": (-6, -24, 0),
            "UpperArmR": (72, 20, -48), "ForearmR": (54, 0, 0),
            "UpperArmL": (-16, 0, -28), "ForearmL": (52, 0, 0),
            "ThighL": (28, 0, -8), "ShinL": (-34, 0, 0), "ThighR": (-16, 0, 8), "ShinR": (-20, 0, 0),
        },
        7: {
            "Hips": (10, -28, 0, (0, -0.11, 0.06)), "Spine": (10, -24, 0), "Chest": (10, -28, 0), "Head": (-10, 26, 0),
            "UpperArmR": (88, -18, 66), "ForearmR": (16, 0, 0), "HandR": (18, 0, 0),
            "UpperArmL": (34, 0, -18), "ForearmL": (58, 0, 0),
            "ThighL": (38, 0, -10), "ShinL": (-44, 0, 0), "ThighR": (-26, 0, 10), "ShinR": (-26, 0, 0),
            "HairBack": (-40, 0, -20),
        },
        14: {
            "Spine": (2, 0, 0), "UpperArmR": (16, 0, 12), "ForearmR": (28, 0, 0),
        },
    }, bones)

    # 12. slash3（18 帧）：凌空蓄力重劈（双手高举过顶 → 沉腰弓步力劈华山！）
    bake("slash3", {
        1: {
            "Hips": (-4, 0, 0, (0, 0.04, -0.05)), "Spine": (-12, 0, 0), "Chest": (-14, 0, 0), "Head": (-12, 0, 0),
            "UpperArmR": (162, 0, 12), "ForearmR": (46, 0, 0),
            "UpperArmL": (152, 0, -12), "ForearmL": (52, 0, 0),
            "ThighL": (14, 0, -8), "ShinL": (-24, 0, 0), "ThighR": (-14, 0, 8), "ShinR": (-28, 0, 0),
            "HairBack": (-32, 0, 0),
        },
        9: {
            "Hips": (18, 8, 0, (0, -0.20, 0.16)), "Spine": (22, 6, 0), "Chest": (20, 8, 0), "Head": (-22, -6, 0),
            "UpperArmR": (58, 0, -8), "ForearmR": (18, 0, 0), "HandR": (30, 0, 0),
            "UpperArmL": (42, 0, -20), "ForearmL": (44, 0, 0),
            "ThighR": (52, 0, 8), "ShinR": (-62, 0, 0), "ThighL": (-36, 0, -8), "ShinL": (-28, 0, 0),
            "HairBack": (-58, 0, 0), "RobeBack": (-46, 0, 0),
        },
        18: {
            "Spine": (2, 0, 0), "UpperArmR": (14, 0, 12), "ForearmR": (26, 0, 0),
        },
    }, bones)

    # 13. thrust（16 帧）：御剑突刺（弓步深蹲 + 右臂笔直前刺）
    bake("thrust", {
        1: {
            "Hips": (8, -24, 0, (0, -0.14, 0)), "Spine": (12, -16, 0), "Chest": (10, -18, 0), "Head": (-14, 24, 0),
            "UpperArmR": (18, 0, 22), "ForearmR": (84, 0, 0),
            "UpperArmL": (54, 0, -18), "ForearmL": (42, 0, 0),
            "ThighR": (46, 0, 8), "ShinR": (-56, 0, 0), "ThighL": (-34, 0, -8), "ShinL": (-26, 0, 0),
        },
        6: {
            "Hips": (18, -14, 0, (0, -0.22, 0.20)), "Spine": (20, -10, 0), "Chest": (16, -12, 0), "Head": (-24, 16, 0),
            "UpperArmR": (92, 0, 4), "ForearmR": (8, 0, 0), "HandR": (36, 0, 0),
            "UpperArmL": (-42, 0, -32), "ForearmL": (26, 0, 0),
            "ThighR": (58, 0, 8), "ShinR": (-66, 0, 0), "ThighL": (-46, 0, -8), "ShinL": (-20, 0, 0),
            "HairBack": (-58, 0, 0), "RobeBack": (-48, 0, 0),
        },
        16: {
            "Spine": (2, 0, 0), "UpperArmR": (14, 0, 12), "ForearmR": (26, 0, 0),
        },
    }, bones)

    # 14. cast（16 帧）：双掌结印催动灵诀
    bake("cast", {
        1: {
            "Spine": (-6, 0, 0), "Chest": (-6, 0, 0),
            "UpperArmL": (32, 0, -18), "ForearmL": (78, 0, 22),
            "UpperArmR": (32, 0, 18), "ForearmR": (78, 0, -22),
        },
        8: {
            "Hips": (6, 0, 0, (0, -0.08, 0.06)), "Spine": (10, 0, 0), "Chest": (10, 0, 0), "Head": (-10, 0, 0),
            "UpperArmL": (92, 0, -10), "ForearmL": (16, 0, 0),
            "UpperArmR": (92, 0, 10), "ForearmR": (16, 0, 0),
            "ThighL": (24, 0, -8), "ShinL": (-32, 0, 0), "ThighR": (-16, 0, 8), "ShinR": (-20, 0, 0),
            "HairBack": (-34, 0, 0),
        },
        16: {"Spine": (2, 0, 0), "UpperArmR": (14, 0, 12), "ForearmR": (26, 0, 0)},
    }, bones)

    # 15. cast_big（24 帧）：万剑归宗 / 九霄神雷大招（双臂擎天仰首 → 雷霆下压！）
    bake("cast_big", {
        1: {"Spine": (4, 0, 0), "UpperArmL": (42, 0, -22), "ForearmL": (64, 0, 0), "UpperArmR": (42, 0, 22), "ForearmR": (64, 0, 0)},
        9: {
            "Hips": (-4, 0, 0, (0, 0.08, 0)), "Spine": (-14, 0, 0), "Chest": (-16, 0, 0), "Head": (-26, 0, 0),
            "UpperArmL": (162, 0, -26), "ForearmL": (18, 0, 0),
            "UpperArmR": (162, 0, 26), "ForearmR": (18, 0, 0),
            "HairBack": (-56, 0, 0), "RobeBack": (-40, 0, 0),
        },
        16: {
            "Hips": (12, 0, 0, (0, -0.14, 0.10)), "Spine": (16, 0, 0), "Chest": (16, 0, 0), "Head": (-14, 0, 0),
            "UpperArmL": (86, 0, -14), "ForearmL": (14, 0, 0),
            "UpperArmR": (86, 0, 14), "ForearmR": (14, 0, 0),
            "ThighL": (34, 0, -10), "ShinL": (-46, 0, 0), "ThighR": (-22, 0, 10), "ShinR": (-26, 0, 0),
            "HairBack": (-48, 0, 0),
        },
        24: {"Spine": (2, 0, 0), "UpperArmR": (14, 0, 12), "ForearmR": (26, 0, 0)},
    }, bones)

    # 16. blood_slash（16 帧）：血煞横扫魔斩
    bake("blood_slash", {
        1: {
            "Hips": (8, -34, 0, (0, -0.10, 0)), "Spine": (10, -28, 0), "Chest": (10, -32, 0), "Head": (-10, 32, 0),
            "UpperArmR": (108, -24, 72), "ForearmR": (44, 0, 0),
            "UpperArmL": (42, 0, -26), "ForearmL": (64, 0, 0),
            "ThighR": (32, 0, 10), "ShinR": (-44, 0, 0), "ThighL": (-20, 0, -10), "ShinL": (-24, 0, 0),
        },
        8: {
            "Hips": (14, 38, 0, (0, -0.16, 0.12)), "Spine": (16, 32, 0), "Chest": (16, 36, 0), "Head": (-16, -34, 0),
            "UpperArmR": (66, 28, -68), "ForearmR": (16, 0, 0),
            "UpperArmL": (-36, 0, -40), "ForearmL": (48, 0, 0),
            "ThighR": (46, 0, 12), "ShinR": (-54, 0, 0), "ThighL": (-32, 0, -12), "ShinL": (-30, 0, 0),
            "HairBack": (-56, 0, 24), "RobeBack": (-42, 0, 0),
        },
        16: {"Spine": (2, 0, 0), "UpperArmR": (14, 0, 12), "ForearmR": (26, 0, 0)},
    }, bones)

    # 17. claw（14 帧）：左爪摄魂魔爪扑击
    bake("claw", {
        1: {
            "Hips": (10, 24, 0, (0, -0.10, 0)), "Spine": (14, 18, 0), "Chest": (12, 22, 0),
            "UpperArmL": (24, 0, -52), "ForearmL": (76, 0, 0),
            "ThighL": (34, 0, -10), "ShinL": (-46, 0, 0),
        },
        7: {
            "Hips": (16, -22, 0, (0, -0.16, 0.14)), "Spine": (18, -18, 0), "Chest": (18, -22, 0), "Head": (-18, 18, 0),
            "UpperArmL": (102, 0, 18), "ForearmL": (28, 0, 0),
            "UpperArmR": (-34, 0, 34), "ForearmR": (46, 0, 0),
            "ThighL": (48, 0, -10), "ShinL": (-56, 0, 0), "ThighR": (-32, 0, 10), "ShinR": (-28, 0, 0),
            "HairBack": (-48, 0, -18),
        },
        14: {"Spine": (2, 0, 0), "UpperArmL": (6, 0, -10), "ForearmL": (20, 0, 0)},
    }, bones)

    # 18. dodge（12 帧）：低身迅捷闪避冲刺
    bake("dodge", {
        1: {
            "Hips": (22, 0, 0, (0, -0.22, 0.08)), "Spine": (26, 0, 0), "Chest": (22, 0, 0), "Head": (-30, 0, 0),
            "ThighL": (62, 0, -6), "ShinL": (-82, 0, 0), "ThighR": (-22, 0, 6), "ShinR": (-48, 0, 0),
            "UpperArmL": (-44, 0, -34), "ForearmL": (42, 0, 0),
            "UpperArmR": (-44, 0, 34), "ForearmR": (42, 0, 0),
            "HairBack": (-62, 0, 0), "RobeBack": (-56, 0, 0),
        },
        12: {"Spine": (2, 0, 0)},
    }, bones)

    # 19. stagger（18 帧）：破防后仰硬直
    bake("stagger", {
        1: {
            "Hips": (-10, 14, 0, (0, -0.08, -0.10)), "Spine": (-18, 12, 0), "Chest": (-22, 14, 0), "Head": (-26, 0, 0),
            "UpperArmL": (-28, 0, -56), "ForearmL": (34, 0, 0),
            "UpperArmR": (-28, 0, 56), "ForearmR": (34, 0, 0),
            "ThighL": (18, 0, -10), "ShinL": (-28, 0, 0), "ThighR": (-14, 0, 10), "ShinR": (-22, 0, 0),
            "HairBack": (24, 0, 0),
        },
        18: {"Spine": (2, 0, 0)},
    }, bones)

    # 20. flinch（10 帧）：受击微顿
    bake("flinch", {
        1: {"Spine": (2, 0, 0)},
        4: {"Spine": (-12, 6, 0), "Chest": (-14, 8, 0), "Head": (-14, 0, 0), "UpperArmL": (-14, 0, -24), "UpperArmR": (-14, 0, 24)},
        10: {"Spine": (2, 0, 0)},
    }, bones)

    # 21. parried（14 帧）：攻击被弹反震开
    bake("parried", {
        1: {
            "Hips": (-8, -16, 0, (0, -0.06, -0.10)), "Spine": (-18, -16, 0), "Chest": (-22, -18, 0), "Head": (-20, 14, 0),
            "UpperArmR": (146, 0, 56), "ForearmR": (36, 0, 0),
            "UpperArmL": (-22, 0, -48), "ForearmL": (34, 0, 0),
        },
        14: {"Spine": (2, 0, 0)},
    }, bones)

    # 复位到静止姿态
    for pb in arm_obj.pose.bones:
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
    bpy.ops.object.mode_set(mode='OBJECT')
    print("  [Rig] baked %d skeletal animation clips across %d bones" % (len(arm_obj.animation_data.nla_tracks), len(bones)))


def rig_and_animate_character(name, part_objs, params):
    """
    将分件角色网格绑定到 18 根人形骨骼并烘焙 21 套骨骼动画：
    part_objs: dict[str, bpy.types.Object] ("Torso", "Head", "Hair", "ArmL", "ArmR", "Robe", "LegL", "LegR")
    """
    bpy.context.view_layer.update()

    # 1. 创建骨骼系统
    arm_obj = _build_armature(params)

    # 2. 为各部件解绑父级、保留世界变换并精确写入平滑骨骼权重
    meshes = []
    for pname, obj in part_objs.items():
        if obj is None or obj.type != 'MESH':
            continue
        mw = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = mw
        _paint_part_weights(pname, obj, params)
        meshes.append(obj)

    # 3. 清理不再需要的临时 Empty 节点（Root/Hips/HandL/HandR 已由骨骼系统正式接管！）
    for ob in list(bpy.context.scene.objects):
        if ob.type == 'EMPTY':
            bpy.data.objects.remove(ob, do_unlink=True)

    # 4. 合并为单张蒙皮角色网格（极大降低移动端的 Draw Call 并消除部件接缝）
    bpy.ops.object.select_all(action='DESELECT')
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "CharacterMesh"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # 5. 绑定 Armature 修改器与骨骼父子关系
    body.parent = arm_obj
    mod = body.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm_obj
    mod.use_vertex_groups = True

    # 6. 烘焙全部 21 套关键帧骨骼动画（NLA Tracks）
    _build_all_animations(arm_obj, loc_scale=params.get("hz", 1.0))
    return arm_obj, body
