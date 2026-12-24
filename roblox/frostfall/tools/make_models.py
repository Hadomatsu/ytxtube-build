"""Builds the Rime Fox and Snow Owl in Blender and exports FBX.
Run: python make_models.py <out_dir> [preview.png]   (needs `pip install bpy`)
"""
import math
import sys

import bpy
from mathutils import Vector

OUT = sys.argv[1]


def lin(c):
    return tuple((v / 255) ** 2.2 for v in c)


SNOW, PEARL, ICE, DEEP = lin((244, 249, 255)), lin((208, 226, 248)), lin((132, 190, 245)), lin((66, 112, 190))
INK, AMBER, CYAN, WHITE = lin((18, 24, 42)), lin((255, 176, 40)), lin((60, 215, 255)), lin((255, 255, 255))


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    t = t * t * (3 - 2 * t)
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def paint(o, fn):
    """Vertex colours (Roblox keeps these on import). fn(position, normal) -> linear rgb."""
    me = o.data
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in me.vertices:
        attr.data[v.index].color = (*fn(o.matrix_world @ v.co, v.normal), 1)
    mat = bpy.data.materials.get("Painted")
    if not mat:
        mat = bpy.data.materials.new("Painted")
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        b = nodes["Principled BSDF"]
        col = nodes.new("ShaderNodeAttribute")
        col.attribute_name = "Col"
        mat.node_tree.links.new(col.outputs["Color"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.62
    me.materials.clear()
    me.materials.append(mat)


def ball(at, size, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, location=at, rotation=rot)
    o = bpy.context.object
    o.scale = Vector(size) / 2
    return o


def chain(points, steps=9):
    """Overlapping spheres along (position, radius) points: a tapered limb."""
    out = []
    for (a, ra), (b, rb) in zip(points, points[1:]):
        for i in range(steps + 1):
            f = i / steps
            r = ra + (rb - ra) * f
            out.append(ball(Vector(a).lerp(Vector(b), f), (2 * r,) * 3))
    return out


def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return o


def apply(o, kind, **kw):
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new(kind, kind)
    for k, v in kw.items():
        setattr(m, k, v)
    bpy.ops.object.modifier_apply(modifier=m.name)


def sculpt(parts, fn, voxel=0.055, smooth=8, tris=6000):
    """Fuses primitives into one smooth skin, then paints it."""
    o = join(parts, "skin")
    apply(o, "REMESH", mode="VOXEL", voxel_size=voxel)
    apply(o, "SMOOTH", factor=0.6, iterations=smooth)
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if n > tris:
        apply(o, "DECIMATE", ratio=tris / n)
    bpy.ops.object.shade_smooth()
    paint(o, fn)
    return o


def shape(at, size, color, rot=(0, 0, 0)):
    o = ball(at, size, rot)
    bpy.ops.object.shade_smooth()
    o = join([o], "d")
    paint(o, lambda p, n: color)
    return o


def leaf(base, tip, width, thick, c0, c1, up=(0, 0, 1)):
    """A tapered blade from base to tip: feathers, fur tufts, ears, ice shards."""
    base, tip = Vector(base), Vector(tip)
    d = tip - base
    side = d.cross(Vector(up)).normalized()
    norm = side.cross(d).normalized()
    profile = ((0, 0.25), (0.18, 0.8), (0.42, 1.0), (0.68, 0.78), (0.87, 0.45), (1.0, 0.02))
    verts, faces = [], []
    for f, w in profile:
        c = base + d * f
        for k in range(8):
            a = k / 8 * math.tau
            verts.append(c + side * (math.cos(a) * w * width / 2) + norm * (math.sin(a) * w * thick / 2))
    for r in range(len(profile) - 1):
        for k in range(8):
            a, b = r * 8 + k, r * 8 + (k + 1) % 8
            faces.append((a, b, b + 8, a + 8))
    faces.append(tuple(range(7, -1, -1)))
    faces.append(tuple(range(len(verts) - 8, len(verts))))
    me = bpy.data.meshes.new("leaf")
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new("leaf", me)
    bpy.context.scene.collection.objects.link(o)
    paint(o, lambda p, n: mix(c0, c1, (p - base).dot(d) / d.length_squared))
    return o


def eyes(parts, at, r, iris, forward=(0, 1, 0)):
    f = Vector(forward).normalized()
    for s in (-1, 1):
        c = Vector((s * at[0], at[1], at[2]))
        parts.append(shape(c, (r * 2.3, r * 1.3, r * 2.1), INK))
        parts.append(shape(c + f * r * 0.42, (r * 1.75, r * 0.9, r * 1.65), iris))
        parts.append(shape(c + f * r * 0.8, (r * 0.95, r * 0.45, r * 1.05), INK))
        parts.append(shape(c + f * r * 1.0 + Vector((r * 0.33, 0, r * 0.36)), (r * 0.42,) * 3, WHITE))


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=f"{OUT}/{name}.fbx", use_selection=True,
                             axis_forward="-Z", axis_up="Y", colors_type="SRGB")


bpy.ops.wm.read_factory_settings(use_empty=True)

# ---- Rime Fox. Blender Z up, faces +Y. ----
skin = []
skin += chain([((0, -0.85, 1.35), 0.56), ((0, -0.2, 1.3), 0.47), ((0, 0.55, 1.42), 0.62)])  # hips, waist, chest
skin += chain([((0, 0.65, 1.55), 0.46), ((0, 1.12, 2.12), 0.34)])  # neck
skin.append(ball((0, 1.25, 2.38), (1.16, 1.0, 0.98)))  # skull
skin += chain([((0, 1.55, 2.24), 0.29), ((0, 2.18, 2.12), 0.11)])  # muzzle
for s in (-1, 1):
    skin.append(ball((s * 0.38, 1.38, 2.2), (0.55, 0.55, 0.45)))  # cheeks
    skin += chain([((s * 0.33, 0.62, 1.3), 0.27), ((s * 0.37, 0.74, 0.62), 0.15), ((s * 0.38, 0.8, 0.16), 0.13)])
    skin.append(ball((s * 0.38, 0.93, 0.13), (0.36, 0.52, 0.26)))
    skin.append(ball((s * 0.36, -0.85, 1.15), (0.5, 0.82, 0.86)))  # thigh
    skin += chain([((s * 0.38, -0.8, 0.95), 0.2), ((s * 0.4, -1.18, 0.55), 0.13), ((s * 0.4, -0.95, 0.14), 0.12)])
    skin.append(ball((s * 0.4, -0.82, 0.12), (0.34, 0.48, 0.24)))
skin += chain([((0, -1.25, 1.45), 0.2), ((0, -1.85, 1.55), 0.46), ((0, -2.45, 2.0), 0.55),
               ((0, -2.7, 2.65), 0.36), ((0, -2.5, 3.15), 0.06)], steps=12)  # plume tail


def fox_colour(p, n):
    c = SNOW
    c = mix(c, PEARL, n.z * 1.4 - 0.2)  # back a shade cooler
    c = mix(c, ICE, (0.75 - p.z) / 0.55)  # stockings
    c = mix(c, DEEP, (0.3 - p.z) / 0.2)
    if p.y < -1.5:
        c = mix(SNOW, ICE, (p.z - 2.0) / 0.6)
        c = mix(c, DEEP, (p.z - 2.75) / 0.35)
    if p.y > 1.4 and p.z > 2.28:
        c = mix(c, PEARL, (p.z - 2.28) / 0.15)
    return c


parts = [sculpt(skin, fox_colour, tris=9000)]
for s in (-1, 1):
    parts.append(leaf((s * 0.3, 1.15, 2.7), (s * 0.72, 1.0, 3.58), 0.6, 0.2, SNOW, DEEP, up=(0, 1, 0)))
    parts.append(leaf((s * 0.33, 1.24, 2.76), (s * 0.66, 1.12, 3.36), 0.32, 0.1, ICE, DEEP, up=(0, 1, 0)))
    for i, (dz, ln) in enumerate(((0.05, 0.62), (-0.12, 0.5), (-0.28, 0.34))):  # cheek ruff
        parts.append(leaf((s * 0.45, 1.25, 2.2 + dz), (s * (0.45 + ln * 0.8), 1.25 - ln * 0.6, 2.15 + dz * 1.6),
                          0.24, 0.12, SNOW, PEARL, up=(0, 1, 0)))
for i in range(-3, 4):  # chest ruff
    a = i * 0.32
    base = Vector((math.sin(a) * 0.48, 0.95 + math.cos(a) * 0.12, 1.62 - abs(i) * 0.02))
    parts.append(leaf(base, base + Vector((math.sin(a) * 0.25, 0.2, -0.62 + abs(i) * 0.07)), 0.27, 0.13, SNOW, PEARL, up=(0, 1, 0)))
for i, h in enumerate((0.42, 0.55, 0.5, 0.4, 0.3)):  # ice mane
    y = 0.75 - i * 0.36
    z = 1.92 - i * 0.07
    parts.append(leaf((0, y, z), (0, y - h * 0.8, z + h), 0.2, 0.1, ICE, CYAN, up=(1, 0, 0)))
parts.append(shape((0, 2.29, 2.14), (0.22, 0.17, 0.17), INK))
eyes(parts, (0.25, 1.70, 2.47), 0.11, CYAN, (0.12, 1, 0))
fox = join(parts, "Fox")
export([fox], "Fox")

# ---- Snow Owl ----
skin = []
skin.append(ball((0, -0.02, -0.15), (1.7, 1.45, 2.05)))
skin.append(ball((0, -0.18, -0.6), (1.35, 1.2, 1.55)))
skin.append(ball((0, 0.1, 0.98), (1.66, 1.38, 1.35)))


def owl_colour(p, n):
    c = SNOW
    c = mix(c, PEARL, -n.y)
    if p.z < 0.45 and p.y > 0.2:  # rows of little chevrons on the belly
        row = math.floor((p.z + 2) / 0.24)
        x = p.x + (row % 2) * 0.17
        v = (p.z + 2) / 0.24 - row - abs((x / 0.34) % 1 - 0.5) * 0.7
        if 0.05 < v < 0.3:
            c = mix(c, ICE, 0.85)
    if p.z > 1.45:
        c = mix(c, ICE, (p.z - 1.45) / 0.25)
    return c


parts = [sculpt(skin, owl_colour, tris=8000)]
for s in (-1, 1):  # heart shaped facial disc
    for i in range(16):
        a = i / 16 * math.tau
        c = Vector((s * 0.34, 0.66, 1.04))
        d = Vector((math.cos(a), 0, math.sin(a)))
        parts.append(leaf(c + d * 0.17, c + d * 0.47 + Vector((0, -0.1, 0)), 0.17, 0.06, SNOW, PEARL if i % 2 else ICE, up=(0, 1, 0)))
    parts.append(shape((s * 0.33, 0.68, 1.04), (0.62, 0.22, 0.64), SNOW))
    parts.append(leaf((s * 0.45, 0.35, 1.5), (s * 0.86, 0.12, 2.08), 0.34, 0.14, PEARL, DEEP, up=(0, 1, 0)))  # ear tufts
    parts.append(leaf((s * 0.08, 0.77, 1.38), (s * 0.66, 0.66, 1.55), 0.16, 0.1, ICE, DEEP, up=(0, 1, 0)))  # brows
eyes(parts, (0.31, 0.79, 1.08), 0.15, AMBER)
parts.append(leaf((0, 0.78, 0.98), (0, 0.98, 0.6), 0.22, 0.18, lin((90, 100, 130)), INK, up=(0, 1, 0)))
for s in (-1, 1):  # feet
    parts.append(shape((s * 0.34, 0.22, -1.32), (0.44, 0.48, 0.42), SNOW))
    for t in (-0.15, 0, 0.15):
        parts.append(leaf((s * 0.34 + t, 0.4, -1.42), (s * 0.34 + t * 1.5, 0.72, -1.6), 0.1, 0.1, INK, INK))
for i in range(-2, 3):  # tail fan
    parts.append(leaf((i * 0.12, -0.6, -0.75), (i * 0.42, -1.3, -1.6 + abs(i) * 0.09), 0.42, 0.09, SNOW, ICE, up=(0, 1, 0)))
body = join(parts, "Body")

wings = []
for s, name in ((1, "WingR"), (-1, "WingL")):
    w = []
    shoulder = Vector((s * 0.7, -0.1, 0.45))
    wrist = shoulder + Vector((s * 1.15, -0.05, 0.42))
    w += [leaf(shoulder, wrist, 0.5, 0.22, SNOW, SNOW, up=(0, 1, 0)),
          leaf(wrist - Vector((s * 0.2, 0, 0.02)), wrist + Vector((s * 0.75, 0, 0.05)), 0.3, 0.16, SNOW, PEARL, up=(0, 1, 0))]
    for i in range(8):  # secondaries
        f = i / 7
        base = shoulder.lerp(wrist, f) + Vector((0, -0.02 * i, -0.05))
        w.append(leaf(base, base + Vector((s * (0.02 + f * 0.35), -0.04, -1.05 - f * 0.15)), 0.3, 0.06, SNOW, PEARL, up=(0, 1, 0)))
    for i in range(7):  # primaries fan out
        a = math.radians(-72 + i * 13)
        base = wrist + Vector((s * i * 0.07, 0.015 * i, 0))
        ln = 1.25 + 0.55 * math.sin(i / 6 * math.pi * 0.8)
        w.append(leaf(base, base + Vector((s * math.cos(a) * ln, 0, math.sin(a) * ln)), 0.29, 0.05, PEARL, DEEP if i > 2 else ICE, up=(0, 1, 0)))
    for i in range(7):  # coverts
        base = shoulder.lerp(wrist, i / 6) + Vector((0, 0.09, 0.02))
        w.append(leaf(base, base + Vector((s * 0.18, 0.02, -0.55)), 0.27, 0.09, SNOW, SNOW, up=(0, 1, 0)))
    wings.append(join(w, name))
export([body] + wings, "Owl")

if len(sys.argv) > 2:
    scene = bpy.context.scene
    fox.location, fox.rotation_euler = (-2.7, 0, 0), (0, 0, math.radians(-48))
    for o in [body] + wings:
        o.location = o.location + Vector((2.3, 0, 2.2))
    bpy.ops.mesh.primitive_plane_add(size=60)
    paint(bpy.context.object, lambda p, n: (0.12, 0.2, 0.38))
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.02, 0.05, 0.14, 1)
    for at, energy, col in (((-6, 8, 9), 1800, (1, 0.9, 0.8)), ((8, 3, 4), 700, (0.4, 0.7, 1)), ((0, -6, 7), 900, (0.6, 0.5, 1))):
        light = bpy.data.lights.new("l", "AREA")
        light.energy, light.color, light.size = energy, col, 5
        o = bpy.data.objects.new("l", light)
        o.location = at
        o.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(o)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.location = (0, 15, 4.6)
    cam.rotation_euler = (Vector((0, 0, 1.8)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 58
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.filepath = sys.argv[2]
    bpy.ops.render.render(write_still=True)
