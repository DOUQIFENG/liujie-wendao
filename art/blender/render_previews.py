"""
render_previews.py — 为每个导出的 .glb 渲染预览图 (Workbench, 无 GPU 依赖的无界面渲染)

用法:
    blender -b --factory-startup -P render_previews.py -- --models <glb目录> --out <png目录>
            [--only a,b] [--views 3q,front,side,back] [--size 800x600]

注意: 预览直接重新导入 .glb 渲染, 因此同时验证了导出文件可被正确读取。
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))

VIEWS = {
    # 方向 = 相机相对目标的位置方向 (Blender 坐标, 正面 = -Y)
    "3q": Vector((0.65, -1.0, 0.42)),
    "front": Vector((0.0, -1.0, 0.08)),
    "side": Vector((1.0, 0.0, 0.08)),
    "back": Vector((-0.5, 1.0, 0.3)),
    "top": Vector((0.2, -0.4, 1.0)),
    "face": Vector((0.35, -1.0, 0.1)),
}


def setup_scene(w, h):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.render.film_transparent = False
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'MATERIAL'
    sh.show_object_outline = True
    sh.object_outline_color = (0.08, 0.08, 0.1)
    sh.show_cavity = True
    sh.cavity_type = 'WORLD'
    sh.show_backface_culling = True  # 便于发现法线翻转
    sh.show_specular_highlight = False
    try:
        sh.show_shadows = True
        sh.shadow_intensity = 0.35
    except Exception:
        pass
    sc.display.render_aa = '8'
    if sc.world is None:
        sc.world = bpy.data.worlds.new("World")
    sc.world.color = (0.62, 0.70, 0.78)
    sc.view_settings.view_transform = 'Standard'


def fix_materials():
    for m in bpy.data.materials:
        if not m.node_tree:
            continue
        b = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        if b is None:
            continue
        c = b.inputs["Base Color"].default_value
        if m.name.startswith("glow_"):
            e = b.inputs["Emission Color"].default_value
            if sum(e[:3]) > 0.01:
                c = e
        m.diffuse_color = (c[0], c[1], c[2], 1.0)
        m.roughness = 0.6
        m.metallic = 0.0


def bbox():
    mn = Vector((1e9, 1e9, 1e9))
    mx = -mn
    for ob in bpy.context.scene.objects:
        if ob.type != 'MESH':
            continue
        for c in ob.bound_box:
            w = ob.matrix_world @ Vector(c)
            mn = Vector(map(min, mn, w))
            mx = Vector(map(max, mx, w))
    return mn, mx


def render(name, glb, out_path, view, w, h):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup_scene(w, h)
    bpy.ops.import_scene.gltf(filepath=glb)
    fix_materials()
    bpy.context.view_layer.update()
    mn, mx = bbox()
    center = (mn + mx) * 0.5
    radius = (mx - mn).length * 0.5
    if view == "face":  # 角色头部特写
        center = Vector((center.x, center.y, mx.z - 0.19))
        radius = 0.24
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 50
    cam_data.sensor_width = 36
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    d = VIEWS[view].normalized()
    fov = 2 * math.atan(18 / 50 * min(1.0, h / w) * 1.0)
    dist = radius / math.sin(fov / 2) * 0.86
    cam.location = center + d * dist
    look = (center - cam.location).normalized()
    cam.rotation_euler = look.to_track_quat('-Z', 'Y').to_euler()
    cam_data.clip_start = dist * 0.01
    cam_data.clip_end = dist * 10
    bpy.context.scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    size = mx - mn
    print("PREVIEW %s view=%s bbox_min=(%.2f,%.2f,%.2f) bbox_max=(%.2f,%.2f,%.2f) size=(%.2f,%.2f,%.2f) -> %s" % (
        name, view, mn.x, mn.y, mn.z, mx.x, mx.y, mx.z, size.x, size.y, size.z, out_path))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--models", default=os.path.join(PROJECT, "game", "assets", "models"))
    ap.add_argument("--out", default=os.path.join(PROJECT, "art", "previews"))
    ap.add_argument("--only", default="")
    ap.add_argument("--views", default="3q")
    ap.add_argument("--size", default="800x600")
    a = ap.parse_args(argv)
    w, h = (int(x) for x in a.size.split("x"))
    only = [s.strip() for s in a.only.split(",") if s.strip()]
    views = [v.strip() for v in a.views.split(",") if v.strip()]
    os.makedirs(a.out, exist_ok=True)
    for fn in sorted(os.listdir(a.models)):
        if not fn.endswith(".glb"):
            continue
        name = fn[:-4]
        if only and name not in only:
            continue
        for v in views:
            suffix = "" if v == "3q" and len(views) == 1 else ("_" + v if v != "3q" else "")
            render(name, os.path.join(a.models, fn), os.path.join(a.out, name + suffix + ".png"), v, w, h)


if __name__ == "__main__":
    main()
