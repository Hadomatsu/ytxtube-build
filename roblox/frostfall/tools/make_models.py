"""Builds the Rime Fox and Snow Owl in Blender and exports FBX.
Run: python make_models.py <out_dir> [preview.png]   (needs `pip install bpy`)
"""
import math
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = sys.argv[1]


def lin(c):
    return tuple((v / 255) ** 2.2 for v in c)


SNOW, FROST, GLACIER, NAVY = lin((232, 228, 240)), lin((172, 210, 248)), lin((60, 170, 250)), lin((70, 90, 210))
INK, CYAN, WHITE = lin((18, 24, 42)), lin((60, 215, 255)), lin((255, 255, 255))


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


TUFT = (0.6, 0.9, 1, 0.93, 0.72, 0.44, 0.2, 0.05)  # lock thickness from root to tip
ROUND = (0.75, 0.95, 1, 1, 0.95, 0.74, 0.46, 0.08)
DISC = [(math.cos(k / 26 * math.tau), math.sin(k / 26 * math.tau)) for k in range(26)]


def scaled(outline, sx, sy=None, dx=0.0, dy=0.0):
    return [(x * sx + dx, y * (sy or sx) + dy) for x, y in outline]


def spline(points, n):
    """n + 1 samples of a Catmull-Rom curve through the points (any dimension)."""
    p = [Vector(q) for q in points]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    out = []
    for i in range(n + 1):
        u = i / n * (len(p) - 3)
        k = min(int(u), len(p) - 4)
        u -= k
        a, b, c, d = p[k:k + 4]
        out.append((b * 2 + (c - a) * u + (a * 2 - b * 5 + c * 4 - d) * u * u + (b * 3 - a - c * 3 + d) * u ** 3) / 2)
    return out


def mesh(verts, faces, smooth=True):
    me = bpy.data.meshes.new("m")
    me.from_pydata(verts, [], faces)
    me.polygons.foreach_set("use_smooth", [smooth] * len(faces))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("m", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def loft(rings, smooth=True):
    """Skins a list of equally long closed vertex rings and caps both ends."""
    k = len(rings[0])
    verts = [v for r in rings for v in r]
    faces = [(r * k + i, r * k + (i + 1) % k, (r + 1) * k + (i + 1) % k, (r + 1) * k + i)
             for r in range(len(rings) - 1) for i in range(k)]
    faces += [tuple(range(k - 1, -1, -1)), tuple(range(len(verts) - k, len(verts)))]
    return mesh(verts, faces, smooth)


class Fur:
    """Fat curved locks that get fused into one skin; remembers each lock so its root can be shaded."""

    normal = Vector((0, 0, 1))  # which way the flat side of the next locks faces

    def __init__(self):
        self.parts, self.samples = [], []

    def lock(self, base, out, length, radius, bend=(0, 0, 0), flat=0.72, profile=TUFT):
        base, out, bend = Vector(base), Vector(out).normalized(), Vector(bend)
        axis = [base + out * length * t + bend * length * t * t for t in (0, 0.15, 0.32, 0.5, 0.68, 0.84, 0.95, 1)]
        rings = []
        for i, (c, w) in enumerate(zip(axis, profile)):
            d = (axis[min(i + 1, 7)] - axis[max(i - 1, 0)]).normalized()
            side = d.cross(self.normal).normalized()
            up = side.cross(d)
            rings.append([c + (side * math.cos(a) + up * math.sin(a) * flat) * w * radius
                          for a in (k / 10 * math.tau for k in range(10))])
            self.samples.append((c, max(w, 0.35) * radius, i / 7))
        self.parts.append(loft(rings))

    def along(self, p):
        """0 at the root of the nearest lock, 1 at its tip."""
        return min(self.samples, key=lambda s: (s[0] - p).length / s[1])[2]


def drape(target, centre, look, outline, colour, lift, bulge=0.03, rings=4, roll=0.0, flip=1):
    """Lays a flat outline onto the target's surface, so eyes sit in the face. flip=-1 mirrors it."""
    look = Vector(look).normalized()
    side = look.cross(Vector((0, 0, 1))).normalized() * flip
    up = Vector((0, 0, 1)) - look * look.z
    up.normalize()
    c, s = math.cos(roll), math.sin(roll)
    verts = []
    for r in range(rings + 1):
        f = r / rings
        for x, y in outline if r else [(sum(q[0] for q in outline) / len(outline), sum(q[1] for q in outline) / len(outline))]:
            if r:
                mx, my = verts[0][1]
                x, y = mx + (x - mx) * f, my + (y - my) * f
            o = Vector(centre) + side * (x * c - y * s) + up * (x * s + y * c)
            hit, at, _, _ = target.ray_cast(o + look * 1.5, -look)
            verts.append(((at if hit else o) + look * (lift + bulge * (1 - f * f)), (x, y)))
    k = len(outline)
    faces = [(0, 1 + i, 1 + (i + 1) % k) for i in range(k)]
    faces += [(1 + r * k + i, 1 + (r + 1) * k + i, 1 + (r + 1) * k + (i + 1) % k, 1 + r * k + (i + 1) % k)
              for r in range(rings - 1) for i in range(k)]
    o = mesh([v[0] for v in verts], faces)
    if sum((p.normal for p in o.data.polygons), Vector()).dot(look) < 0:
        o.data.flip_normals()
    paint(o, colour if callable(colour) else lambda p, n: colour)
    return o


def stroke(target, centre, look, line, radius, colour, flip=1):
    """A thin tapered line drawn on the target's surface."""
    look = Vector(look).normalized()
    side = look.cross(Vector((0, 0, 1))).normalized() * flip
    dots = []
    for q in line:
        o = Vector(centre) + side * q.x + Vector((0, 0, q.y))
        hit, at, _, _ = target.ray_cast(o + look * 1.5, -look)
        dots.append(at if hit else o)
    rings = []
    for i, at in enumerate(dots):
        d = (dots[min(i + 1, len(dots) - 1)] - dots[max(i - 1, 0)]).normalized()
        up = d.cross(look).normalized()
        w = radius * (0.35 + 0.65 * math.sin(math.pi * i / (len(dots) - 1)))
        rings.append([at + up * math.cos(a) * w + look * math.sin(a) * w for a in (k / 6 * math.tau for k in range(6))])
    o = loft(rings)
    paint(o, lambda p, n: colour)
    return o


def crystal(base, tip, radius):
    """A six sided, hard edged ice shard."""
    base, tip = Vector(base), Vector(tip)
    d = tip - base
    side = d.cross(Vector((1, 0.2, 0))).normalized()
    up = side.cross(d).normalized()
    rings = [[base + d * f + (side * math.cos(a) + up * math.sin(a)) * radius * w
              for a in (k / 6 * math.tau for k in range(6))] for f, w in ((0, 0.7), (0.62, 1), (1, 0.04))]
    o = loft(rings, smooth=False)
    paint(o, lambda p, n: WHITE if (p - base).dot(d) > 0.9 * d.length_squared
          else mix(NAVY, CYAN, (p - base).dot(d) / d.length_squared * 1.7))
    return o


def shade_folds(furs, everything, reach=0.8, strength=1.0, soft=FROST, deep=GLACIER):
    """Tints creases and undersides blue (baked occlusion), so the white coat keeps its shape in flat light."""
    verts, faces = [], []
    for o in everything:
        n = len(verts)
        verts += [v.co.copy() for v in o.data.vertices]
        faces += [tuple(n + i for i in p.vertices) for p in o.data.polygons]
    tree = BVHTree.FromPolygons(verts, faces)
    rays = []
    for i in range(40):  # even spread over the sphere
        z = 1 - (2 * i + 1) / 40
        a = i * 2.39996
        rays.append(Vector((math.sqrt(1 - z * z) * math.cos(a), math.sqrt(1 - z * z) * math.sin(a), z)))
    for o in furs:
        cols = o.data.color_attributes["Col"].data
        for v in o.data.vertices:
            light, total = 0.0, 0.0
            for r in rays:
                w = r.dot(v.normal)
                if w > 0.05:
                    w *= 1.25 + r.z  # sky light counts more
                    total += w
                    dist = tree.ray_cast(v.co + v.normal * 0.02, r, reach)[3]
                    light += w * (1 if dist is None else dist / reach * 0.6)
            dark = (1 - light / total) * strength if total else 0
            tint = mix(mix(WHITE, soft, dark * 2.2), deep, dark * 1.6 - 0.35)
            c = cols[v.index].color
            cols[v.index].color = (c[0] * tint[0], c[1] * tint[1], c[2] * tint[2], 1)


def part(parts, name, at):
    """One named, separately moving piece whose origin sits on its joint."""
    o = join(parts, name)
    o.data.transform(Matrix.Translation(-Vector(at)))
    o.location = at
    return o


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=f"{OUT}/{name}.fbx", use_selection=True,
                             axis_forward="-Z", axis_up="Y", colors_type="SRGB")


bpy.ops.wm.read_factory_settings(use_empty=True)

# ---- Rime Fox: a faceted round cub in a frost fur scarf. Blender Z up, faces +Y. ----
MILK, LILAC = lin((243, 241, 252)), lin((214, 210, 236))
SCARF, SHADE, INNER, NIGHT = lin((178, 210, 252)), lin((164, 196, 250)), lin((150, 184, 244)), lin((38, 46, 108))


def flat(o):
    o.data.polygons.foreach_set("use_smooth", [False] * len(o.data.polygons))
    return o


def tinted(o, colour):
    paint(o, lambda p, n: colour)
    return o


def hull(points):
    """The convex hull of a few corner points."""
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    me = bpy.data.meshes.new("m")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("m", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def facet(parts, tris, smooth=5, soft_above=99):
    """Fuses the parts, then cuts the skin down to a few mirrored facets. Faces above soft_above stay smooth."""
    o = join(parts, "skin")
    apply(o, "REMESH", mode="VOXEL", voxel_size=0.06)
    apply(o, "SMOOTH", factor=0.6, iterations=smooth)
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    apply(o, "DECIMATE", ratio=tris / n, use_symmetry=True, symmetry_axis="X")
    o.data.polygons.foreach_set("use_smooth", [f.center.z > soft_above for f in o.data.polygons])
    return tinted(o, MILK)


def shell(rings):
    k = len(rings[0])
    return mesh([v for q in rings for v in q], [(i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j) for i in range(len(rings) - 1) for j in range(k)], smooth=False)


def both(points):
    return [(x * s, y, z) for x, y, z in points for s in (-1, 1)]


egg = []  # one round egg, cut into broad facets
for row, (z, w) in enumerate(((0.25, 0.68), (0.42, 0.89), (0.86, 1.0), (1.36, 1.0), (1.82, 0.88), (2.2, 0.7))):
    for k in range(12):
        a = (k + 0.5 * (row % 2)) / 12 * math.tau
        egg.append((math.sin(a) * w * 1.62, math.cos(a) * w * 1.46, z + 0.05 * math.sin(k * 2.4 + row)))
trunk = [tinted(flat(hull(egg)), MILK)]

# Wide head: a dome, a wedge that ends in the cheek points, and a short snout.
head = facet([
    ball((0, 0.4, 2.86), (2.58, 2.3, 1.84)),
    hull(both([(1.68, 0.28, 2.68), (1.36, 0.45, 2.3), (0.85, 0.95, 2.06), (1.3, 0.5, 3.05), (1.1, 0.95, 2.9), (0.95, 1.22, 2.5), (0.62, 1.52, 2.42), (0.55, 1.42, 2.1), (0.8, -0.5, 2.5), (1.2, -0.1, 2.75), (0, 1.5, 1.9), (0, -0.4, 2.2)])),
    hull(both([(0.15, 2.04, 2.74), (0.17, 1.95, 2.4), (0.4, 1.35, 2.93), (0.62, 1.25, 2.6), (0.55, 1.4, 2.2), (0.2, 1.72, 2.04), (0, 1.74, 2.0)])),
], 900, smooth=7, soft_above=1.95)
skull = [head]
feet = {}

hollows = []
for s in (-1, 1):
    for y, end in ((0.68, "F"), (-0.64, "B")):  # stubby feet
        rings = [[Vector((s * 0.68 + math.copysign(min(abs(math.cos(a)) * 1.25, 1), math.cos(a)) * w, y + math.copysign(min(abs(math.sin(a)) * 1.25, 1), math.sin(a)) * w, z))
                  for a in ((k + 0.5) / 8 * math.tau for k in range(8))] for z, w in ((0, 0.265), (0.07, 0.32), (0.5, 0.325))]
        feet[f"Foot{end}{'R' if s > 0 else 'L'}"] = tinted(loft(rings, smooth=False), MILK), (s * 0.68, y, 0.42)

    # Ears: a white cup with a blue hollow.
    rim = [Vector((s * x, y, z)) for x, y, z in ((0.34, 0.8, 3.66), (0.6, 0.74, 3.86), (0.86, 0.65, 4.01), (1.1, 0.56, 4.09), (1.33, 0.47, 4.11), (1.42, 0.42, 3.78), (1.43, 0.38, 3.45), (1.28, 0.36, 2.95), (0.8, 0.6, 3.05))]
    mid = sum(rim, Vector()) / len(rim)
    lip = [mid + (p - mid) * 0.69 for p in rim]
    back = [[mid + (p - mid) * k + Vector((0, -d, -0.35 * d)) for p in rim] for k, d in ((0.01, 0.76), (0.25, 0.74), (0.5, 0.62), (0.8, 0.34))]
    skull.append(tinted(shell(back + [rim, lip]), MILK))
    n = len(lip)
    hollow = mesh([p + Vector((0, 0.004, 0)) for p in lip] + [mid + Vector((s * -0.05, -0.3, -0.1))], [(i, (i + 1) % n, n) for i in range(n)], smooth=False)
    if sum((f.normal.y for f in hollow.data.polygons)) < 0:
        hollow.data.flip_normals()
    hollows.append(tinted(hollow, INNER))


def scarf(columns, size):
    """A thick band around the neck. Each column: angle and height of the jagged lower edge, then of the upper edge."""
    def at(angle, z, k):
        a = math.radians(angle)
        x, y = -math.sin(a), math.cos(a)
        r = 1 / math.hypot(x / 1.72, y / (1.86 if y > 0 else 1.34))
        r *= size * (1 - 0.13 * max(0, min(1, (z - 1.5) / 0.6)) * max(0, y))
        return Vector((x * r * k, y * r * k, z))
    rings = []
    for i, (a, z, b, h) in enumerate(columns):
        near = [c[1] for c in columns[max(i - 1, 0):i + 2]]
        flare = 1.05 if z == min(near) else 0.93 if z == max(near) else 1  # tips stand off, notches tuck in
        loose = max(0, min(1, (1.95 - h) / 0.15))  # the hanging end does not tuck in under the chin
        thick = min(1, (h - z) / 0.35)
        depth = min(0.18, (h - z) * 0.8 + 0.03)
        inner = 0.5 + (0.51 - 0.25 * thick) * loose
        rings.append([at(b, h - 0.08 * thick, inner), at(b, h, 0.86 + 0.15 * loose), at((a + b) / 2, (z + h) / 2, 0.5 + flare * 0.52), at(a, z, flare),
                      at(a, z - depth, flare - 0.08 * thick), at(a, z - depth * 0.3, flare - 0.26 * thick)])
    o = loft(rings, smooth=False)
    # The outside is pale, the cut underside a shade deeper, with a crisp edge between them.
    pale = [k >= len(o.data.polygons) - 2 or k % 6 < 3 for k in range(len(o.data.polygons))]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len({pale[f.index] for f in e.link_faces}) > 1])
    bm.to_mesh(o.data)
    bm.free()
    tinted(o, SHADE)
    cols = o.data.color_attributes["Col"].data
    for f in o.data.polygons:
        if pale[f.index]:
            for v in f.vertices:
                cols[v].color = (*SCARF, 1)
    return [o]


SIDE = [(47, 1.55, 42, 2.26), (52, 1.94, 52, 2.32), (68, 1.64, 66, 2.38), (92, 1.42, 84, 2.45), (99, 1.75, 92, 2.52), (102, 2.2, 100, 2.6), (113, 1.95, 110, 2.68),
        (126, 1.88, 120, 2.72), (130, 2.36, 130, 2.76), (142, 2.18, 142, 2.78), (158, 2.08, 155, 2.8), (163, 2.35, 166, 2.8), (180, 2.2, 180, 2.8)]
trunk += scarf([(-11, 0.69, -12, 0.72), (-7, 0.88, -20, 1.05), (3, 1.2, -18, 1.45), (14, 1.66, -10, 1.74), (28, 1.4, 6, 2.0), (42, 1.28, 28, 2.17)] + SIDE, 1.03)
trunk += scarf([(-a, z, -b, h) for a, z, b, h in [(-10, 1.62, -10, 1.95), (10, 1.55, 10, 1.98), (27, 1.42, 20, 2.08), (42, 1.28, 32, 2.2)] + SIDE], 0.96)

# Tail: one round puff, split by a zigzag into a blue base and a white tip.
axis = Vector((0, -0.72, 0.69)).normalized()
right = Vector((1, 0, 0))
up = right.cross(axis)


def puff(lat, k, skew=0.0):
    a = (k + skew) / 16 * math.tau
    lat = math.radians(lat)
    d = axis * math.cos(lat) + (right * math.cos(a) + up * math.sin(a)) * math.sin(lat)
    return Vector((d.x * 0.92, -1.84 + d.y * 0.94, 1.63 + d.z * 0.97))


zigzag = [puff(104 if k % 2 else 78, k, 0.45 if k % 2 else -0.05) for k in range(16)]


brush = [tinted(shell([[puff(lat, k) for k in range(16)] for lat in (178, 150, 125)] + [zigzag]), lin((158, 194, 250)))]
brush.append(tinted(shell([zigzag] + [[puff(lat, k) for k in range(16)] for lat in (56, 30, 0.5)]), MILK))

extras = hollows
for s in (-1, 1):
    eye = lambda *a, **k: extras.append(drape(head, (s * 0.51, 1.4, 2.84), (s * 0.25, 1, 0), *a, rings=2, **k))
    eye(scaled(DISC, 0.118, 0.162), NIGHT, 0.012, bulge=0.02)
    eye(scaled(DISC, 0.03, 0.036, dx=0.035, dy=0.065), WHITE, 0.034, bulge=0)
extras.append(tinted(flat(hull([(-0.135, 2.02, 2.74), (0.135, 2.02, 2.74), (0, 2.06, 2.54), (0, 2.09, 2.73), (-0.1, 1.8, 2.75), (0.1, 1.8, 2.75), (0, 1.8, 2.56)])), NIGHT))
smile = [Vector((x, 0.085 * (x / 0.2) ** 2)) for x in (i / 6 * 0.2 for i in range(-6, 7))]
extras.append(stroke(head, (0, 1.95, 2.385), (0, 1, 0), smile, 0.024, NIGHT))

coat = trunk + skull + brush + [o for o, _ in feet.values()]
shade_folds(coat, coat, strength=0.4, soft=LILAC, deep=SHADE)
# A neck inside the scarf. Only seen when the head dips.
neck = tinted(flat(loft([[Vector((math.sin(a) * w * 1.1, math.cos(a) * w * 0.85 - 0.35, z)) for a in (k / 10 * math.tau for k in range(10))]
                               for z, w in ((2.0, 1.0), (2.35, 0.95), (2.55, 0.72), (2.68, 0.3))], smooth=False)), MILK)
fox = [part(trunk + [neck], "Body", (0, 0, 0.9)), part(skull + extras, "Head", (0, 0.15, 2.15)), part(brush, "Tail", (0, -1.15, 1.5))]
fox += [part([o], name, at) for name, (o, at) in feet.items()]
export(fox, "Fox")
for o in fox:
    o.name = "Fox" + o.name  # frees the plain names for the owl

# ---- Snow Owl, a round fledgling. Origin at the middle of the body, faces +Y. ----
def feather(base, tip, width, face, colours, curl=0.0, thick=0.06):
    """A broad vane with a raised quill and a round tip. colours: one per ring, root to tip."""
    base, tip, face = Vector(base), Vector(tip), Vector(face)
    d = tip - base
    side = d.cross(face).normalized()
    face = side.cross(d).normalized()
    shape_ = ((0, 0.5), (0.25, 0.82), (0.5, 0.98), (0.7, 1), (0.85, 0.84), (0.95, 0.52), (1, 0.16))
    rings = [[base + d * f + face * (curl * f * f) + side * (x * w * width / 2) + face * (y * thick * (1 - f * 0.6))
              for x, y in ((-1, 0), (0, 0.5), (1, 0), (0, -0.5))] for f, w in shape_]
    o = loft(rings)
    paint(o, lambda p, n: WHITE)
    cols = o.data.color_attributes["Col"].data
    for i in range(len(cols)):
        cols[i].color = (*colours[i // 4], 1)
    return o


FLIGHT = (SNOW, SNOW, FROST, GLACIER, mix(GLACIER, NAVY, 0.5), NAVY, NAVY)
COVERT = (SNOW, SNOW, SNOW, SNOW, FROST, GLACIER, GLACIER)

# One plump egg, belly wrapped in scalloped rows.
skin = [ball((0, -0.02, 0.45), (2.16, 1.92, 2.3)), ball((0, -0.05, -0.35), (2.2, 1.96, 2.1))]
plumes = Fur()
for row, z in enumerate((0.2, -0.05, -0.3, -0.55, -0.79, -1.01)):
    wide = math.sqrt(1 - ((z + 0.35) / 1.05) ** 2) if row else 0.93
    count = (16, 16, 16, 15, 13, 10)[row]
    for i in range(count):
        a = (i + 0.5 * (row % 2)) / count * math.tau
        d = Vector((math.sin(a), math.cos(a), 0))
        plumes.normal = d
        plumes.lock((d.x * 1.0 * wide, d.y * 0.88 * wide - 0.05, z), d * (0.42 if row else 0.3) + Vector((0, 0, -1)), 0.44, 0.215, d * (-0.05 - row * 0.09), 0.75, ROUND)
for s in (-1, 1):
    skin.append(ball((s * 0.4, 0.14, -1.28), (0.5, 0.5, 0.42)))  # fluffy ankles


def plume_colour(p, n):
    t = plumes.along(p)
    back = max(0, min(1, (0.1 - p.y) / 0.7))
    if p.z > 0.22:
        return mix(SNOW, GLACIER, max(back * 0.8, (p.z - 1.25) / 0.35 * 0.9))
    c = mix(SNOW, GLACIER, back * 0.6)
    return mix(c, GLACIER, (t - 0.4) / 0.35)  # every scallop is edged in blue


coat = [sculpt(skin + plumes.parts, plume_colour, voxel=0.045, smooth=2, tris=6200)]

# Heart shaped face, a soft shallow mask on the front of the egg.
rim = Fur()
skin = [ball((0, 0.62, 0.7), (0.9, 0.76, 0.8))]
for s in (-1, 1):
    skin.append(ball((s * 0.4, 0.6, 0.72), (1.12, 0.78, 1.1)))
    skin.append(ball((s * 0.2, 0.6, 0.42), (0.8, 0.62, 0.72)))
    for k in range(8):
        a = math.radians(78 - k * 24)
        d = Vector((s * math.cos(a), 0, math.sin(a)))
        rim.normal = Vector((0, 1, 0))
        rim.lock(Vector((s * 0.42, 0.55 - 0.16 * max(0, math.cos(a)), 0.7)) + d * 0.42, d + Vector((0, -0.6, 0)), 0.3, 0.17, (0, -0.15, 0), 0.7, ROUND)


def mask_colour(p, n):
    r = math.hypot(abs(p.x) - 0.42, p.z - 0.72)
    if r < 0.47 or abs(p.x) < 0.25 and p.z < 0.8:
        dx, dz = abs(p.x) - 0.38, p.z - 0.74
        away = math.hypot(dx, dz)
        ray = 0.5 + 0.5 * math.cos(11 * math.atan2(dz, dx))  # feathers radiating from the eye
        return mix(SNOW, mix(FROST, GLACIER, 0.45), min(1, 1.25 - away / 0.36) * (0.45 + 0.55 * ray))
    return mix(mix(WHITE, GLACIER, (r - 0.47) / 0.08), FROST, (r - 0.6) / 0.14)


face = sculpt(skin + rim.parts, mask_colour, voxel=0.042, smooth=4, tris=2900)
for v in face.data.vertices:  # shallow sockets, so the eyes sit in the face
    if v.co.y > 0.4:
        v.co.y -= 0.085 * math.exp(-((abs(v.co.x) - 0.38) ** 2 + (v.co.z - 0.74) ** 2) / 0.07)
face.data.update()
coat.append(face)

extras = []
SLATE = lin((70, 65, 100))
feet = []
for s in (-1, 1):
    eye = lambda *a, **k: extras.append(drape(face, (s * 0.38, 0.9, 0.74), (s * 0.2, 1, 0.02), *a, flip=s, **k))
    eye(scaled(DISC, 0.23), INK, 0.006, bulge=0.012)
    eye(scaled(DISC, 0.2), lambda p, n: mix(lin((255, 215, 70)), lin((245, 130, 5)), (p.z - 0.65) / 0.25), 0.018, bulge=0.012)
    eye(scaled(DISC, 0.128), INK, 0.036, bulge=0.005, rings=2)
    eye(scaled(DISC, 0.05, dx=-0.048 * s, dy=0.06), WHITE, 0.05, bulge=0, rings=1)
    eye(scaled(DISC, 0.024, dx=0.054 * s, dy=-0.066), WHITE, 0.05, bulge=0, rings=1)
    for k in range(3):  # ear tufts of ice
        a = math.radians(74 - k * 20)
        at = Vector((s * (0.5 + 0.1 * k), 0.16 - 0.1 * k, 1.28 - 0.06 * k))
        extras.append(crystal(at, at + Vector((s * math.cos(a), -0.18, math.sin(a))) * (0.95, 0.8, 0.62)[k], (0.15, 0.135, 0.115)[k]))
    toes = Fur()
    for x in (-1, 0, 1):
        toes.normal = Vector((1, 0, 0))
        toes.lock((s * 0.4 + x * 0.12, 0.26, -1.42), (x * 0.35, 1, -0.05), 0.32, 0.085, (0, 0, -0.45), 1)
    toes = join(toes.parts, "toes")
    paint(toes, lambda p, n: SLATE)
    # A bit of fluff goes along with the toes, so a lifted foot never looks loose.
    fluff = loft([[Vector((s * 0.4 + math.cos(a) * w, 0.14 + math.sin(a) * w, z)) for a in (k / 10 * math.tau for k in range(10))]
                  for z, w in ((-1.47, 0.09), (-1.41, 0.18), (-1.28, 0.23), (-1.1, 0.2), (-0.98, 0.1))])
    paint(fluff, lambda p, n: mix(SNOW, FROST, 0.5))
    feet.append(part([toes, fluff], "FootR" if s > 0 else "FootL", (s * 0.4, 0.12, -1.15)))

rings = []  # small hooked beak
for q in spline(((0, 0.88, 0.68, 0.08), (0, 1.03, 0.62, 0.125), (0, 1.15, 0.5, 0.085), (0, 1.13, 0.36, 0.012)), 8):
    rings.append([q.to_3d() + Vector((math.cos(a) * q[3], math.sin(a) * q[3] * 0.75, math.sin(a) * q[3] * 0.75))
                  for a in (k / 10 * math.tau for k in range(10))])
beak = loft(rings)
paint(beak, lambda p, n: mix(mix(INK, SLATE, 0.6), lin((112, 108, 150)), (p.z - 0.42) / 0.25))
extras.append(beak)
for i in range(-2, 3):  # stubby tail fan
    coat.append(feather((i * 0.14, -0.7 + abs(i) * 0.02, -0.75), (i * 0.3, -1.4 + abs(i) * 0.08, -1.4 + abs(i) * 0.08), 0.46,
                        (0, 1, -0.8), FLIGHT, thick=0.09))

wings = []
for s, name in ((1, "WingR"), (-1, "WingL")):
    arm = spline(((s * 0.8, -0.1, 0.28), (s * 1.3, -0.14, 0.6), (s * 1.85, -0.14, 0.76), (s * 2.25, -0.14, 0.68)), 32)
    down = Fur()
    down.parts = [ball(q, (2 * r, 1.35 * r, 2 * r)) for q, r in ((arm[i], 0.27 - 0.005 * i) for i in range(0, 33, 2))]
    for i in range(7):
        q = arm[1 + i * 4]
        a = math.radians(-98 + (i / 6) ** 1.4 * 75)
        for side_ in (1, -1):  # front and back
            down.normal = Vector((0, 1, 0))
            down.lock(q + Vector((0, side_ * 0.11, -0.02)), (s * math.cos(a), side_ * 0.1, math.sin(a)), 0.4, 0.18, (0, side_ * -0.1, 0), 0.7, ROUND)

    def down_colour(p, n, down=down):
        c = mix(SNOW, GLACIER, (-0.1 - p.y) / 0.2 * 0.6)
        return mix(mix(c, GLACIER, 0.3), c, down.along(p) * 1.6)

    w = [sculpt(down.parts, down_colour, voxel=0.042, smooth=2, tris=1500)]
    for i in range(11):  # flight feathers fan from the shoulder to the wing tip
        f = i / 10
        q = arm[min(32, int(2 + 34 * f ** 0.9))]
        a = math.radians(-100 + 112 * f ** 1.4)
        ln = 1.0 + 0.4 * math.sin(math.pi * min(1, f * 0.95) ** 1.5)
        w.append(feather(q + Vector((0, -0.06 + 0.018 * i, 0)), q + Vector((s * math.cos(a) * ln, -0.13 + 0.018 * i, math.sin(a) * ln)),
                         0.44 - 0.04 * f, (0, 1, 0), FLIGHT, curl=0.1))
    for side_ in (1, -1):  # coverts over the quills, front and back
        for i in range(8):
            f = i / 7
            q = arm[int(2 + 30 * f)]
            a = math.radians(-99 + 100 * f ** 1.4)
            ln = 0.72 + 0.1 * math.sin(math.pi * f)
            y = -0.05 + 0.18 * f + side_ * 0.06
            w.append(feather(q + Vector((0, y, 0)), q + Vector((s * math.cos(a) * ln, y - 0.05, math.sin(a) * ln)), 0.4, (0, 1, 0), COVERT, curl=0.03))
    shade_folds(w, w, reach=0.5, strength=0.7)
    wings.append(part(w, name, (s * 0.8, -0.1, 0.28)))
shade_folds(coat, coat)
body = join(coat + extras, "Body")
owl = [body] + wings + feet
export(owl, "Owl")

if len(sys.argv) > 2:
    scene = bpy.context.scene
    turn = Matrix.Translation((-3.1, 0, 0)) @ Matrix.Rotation(math.radians(-48), 4, "Z")
    for o in fox:
        o.matrix_world = turn @ o.matrix_world
    for o in owl:
        o.location = o.location + Vector((2.9, 0, 2.2))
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
    cam.data.lens = 42
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.filepath = sys.argv[2]
    bpy.ops.render.render(write_still=True)
