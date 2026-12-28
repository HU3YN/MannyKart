"""Build the Grand Prix designs with jointed racing suits.
From the project root: blender -b --python-exit-code 1 -P tools/drivers/tailor.py
Optionally append -- Juke Vela to export a subset. Dimensions in metres after fitting.
"""

import math
import random
import bmesh
import sys
from pathlib import Path
from math import sin, cos, pi, tau

import bpy
from mathutils import Matrix, Vector

selected_names = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else set()
names = "Juke Vela Brick Riva Sorrel Pella Marlo Cedar Pip Mochi Rook Sol Remy Lumi Bram Zuzu".split()
colors = "fc7124 8970cc 6c36ae 348adb 159c95 e33347 ffc332 2c965d ffad13 f2689f 454acd b5312a 132c39 7773d9 166b5f d22e55".split()
cream = "fff1da"
skin = "ffc49f"
gold = "f0c779"
brown = "88543c"


def mat(hex, kind="satin"):
    key = kind + "_" + hex
    if key in bpy.data.materials:
        return bpy.data.materials[key]
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    s = m.node_tree.nodes.get("Principled BSDF")
    rgb = [int(hex[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    linear = [((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in rgb]
    # The kart shader boosts chroma in linear light. Retain the value of each
    # swatch while tempering saturated cloth, shell and enamel in that space.
    if max(rgb) - min(rgb) > 0.20 and hex not in {skin, "edac92", "ed9674", "ebc394", "f4c98a", "dca471"}:
        gray = sum(v * weight for v, weight in zip(linear, (0.2126, 0.7152, 0.0722)))
        blend = 0.31 if kind != "metal" else 0.22
        linear = [v * (1 - blend) + gray * blend for v in linear]
    s.inputs["Base Color"].default_value = (*linear, 1)
    s.inputs["Metallic"].default_value = {"metal": 0.88, "paint": 0.19}.get(kind, 0)
    s.inputs["Roughness"].default_value = {"metal": 0.23, "paint": 0.22, "rubber": 0.66}.get(kind, 0.43)
    if kind == "satin":
        s.inputs["Roughness"].default_value = 0.62
        if hex in colors:
            s.inputs["Sheen Weight"].default_value = 0.12
    if kind == "paint":
        s.inputs["Coat Weight"].default_value = 0.85
    if kind == "lamp":
        s.inputs["Emission Color"].default_value = (0.7, 0.9, 1, 1)
        s.inputs["Emission Strength"].default_value = 2.4
    return m


def finish(o, label, col, kind):
    o.name = label
    o.data.materials.append(mat(col, kind))
    o.parent = parent
    for poly in o.data.polygons:
        poly.use_smooth = True
    return o


def b(x, y, z, a, h, c, col, kind="satin", label="Sculpt"):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, location=(x, y, z))
    o = bpy.context.object
    o.scale = (a, h, c)
    return finish(o, label, col, kind)


def bevel(o, width):
    m = o.modifiers.new("Rounded edges", "BEVEL")
    m.width = width
    m.segments = 3
    o.modifiers.new("Face normals", "WEIGHTED_NORMAL")


def rod(A, B, r, col, kind, r2=None):
    v = Vector(B) - Vector(A)
    bpy.ops.mesh.primitive_cone_add(
        vertices=24,
        radius1=r,
        radius2=r if r2 is None else r2,
        depth=v.length,
        location=(Vector(A) + Vector(B)) / 2,
    )
    o = bpy.context.object
    o.rotation_euler = v.to_track_quat("Z", "Y").to_euler()
    bevel(o, min(0.018, r * 0.22))
    return finish(o, "Turned detail", col, kind)


def ring(pos, major, minor, rot, col, kind):
    bpy.ops.mesh.primitive_torus_add(
        location=pos,
        rotation=rot,
        major_radius=major,
        minor_radius=minor,
        major_segments=48,
        minor_segments=10,
    )
    return finish(bpy.context.object, "Rim", col, kind)


def empty(name):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    return o


def contour(label, center, size, sections, power, color):
    # Each horizontal section sets width, depth and forward shift at that height.
    # Rounded rectangular sections make the transition from cheek to jaw visible.
    verts = []
    faces = []
    steps = 32
    for height, width, depth, offset in sections:
        for i in range(steps):
            t = 2 * pi * i / steps
            x = math.copysign(abs(cos(t)) ** power, cos(t))
            y = math.copysign(abs(sin(t)) ** power, sin(t))
            verts.append((size[0] * width * x, size[1] * (depth * y + offset), size[2] * height))
    faces.append(tuple(reversed(range(steps))))
    for j in range(len(sections) - 1):
        for i in range(steps):
            a = j * steps + i
            bb = j * steps + (i + 1) % steps
            faces.append((a, bb, bb + steps, a + steps))
    faces.append(tuple(range(len(verts) - steps, len(verts))))
    mesh = bpy.data.meshes.new(label)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    o = bpy.data.objects.new(label, mesh)
    bpy.context.collection.objects.link(o)
    o.location = center
    smooth = o.modifiers.new("Continuous surface", "SUBSURF")
    smooth.levels = 2
    smooth.render_levels = 2
    return finish(o, label, color, "satin")


# Profiles are ordered from the base of the chin to the crown.
jaw = [
    (-1, 0.22, 0.29, 0.13),
    (-0.91, 0.58, 0.65, 0.12),
    (-0.68, 0.76, 0.84, 0.09),
    (-0.30, 0.85, 0.98, 0.035),
    (0.01, 0.98, 1, 0),
    (0.27, 0.96, 0.98, -0.01),
    (0.62, 0.87, 0.90, -0.06),
    (0.89, 0.66, 0.73, -0.07),
    (1, 0.37, 0.46, -0.08),
]
block = [
    (-0.98, 0.38, 0.52, 0.02),
    (-0.85, 0.76, 0.82, 0.02),
    (-0.57, 0.93, 0.96, 0.01),
    (-0.13, 0.99, 0.98, 0),
    (0.26, 0.95, 1, 0),
    (0.65, 0.85, 0.89, -0.02),
    (0.91, 0.68, 0.71, -0.04),
    (1, 0.39, 0.52, -0.04),
]
snout = [
    (-0.92, 0.46, 0.48, 0.09),
    (-0.78, 0.78, 0.79, 0.07),
    (-0.44, 0.93, 0.97, 0.03),
    (-0.04, 1, 1, 0),
    (0.34, 0.96, 0.92, -0.025),
    (0.70, 0.79, 0.78, -0.07),
    (0.91, 0.53, 0.58, -0.10),
    (1, 0.30, 0.36, -0.13),
]


def sweep(label, points, radius, color, radii):
    curve = bpy.data.curves.new(label, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 12
    curve.bevel_depth = radius
    curve.bevel_resolution = 4
    curve.use_fill_caps = True
    line = curve.splines.new("BEZIER")
    line.bezier_points.add(len(points) - 1)
    for bp, position, r in zip(line.bezier_points, points, radii):
        bp.co = Vector(position) - Vector(points[0])
        bp.radius = r
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
    o = bpy.data.objects.new(label, curve)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = points[0]
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o.data.materials.append(mat(color))
    return o


def hair_lock(label, points, width, depth, col):
    # A lock is broad at its root, then turns and narrows to a tip.
    sections = []
    faces = []
    sides = 12
    for j, (cx, cy, cz, r) in enumerate(points):
        tangent = Vector(points[min(j + 1, len(points) - 1)][:3]) - Vector(points[max(0, j - 1)][:3])
        sideways = Vector((0, 1, 0)).cross(tangent).normalized()
        for k in range(sides):
            a = k * 2 * pi / sides
            pos = (
                Vector((cx, cy, cz)) + sideways * width * r * cos(a) + Vector((0, 1, 0)) * depth * r * sin(a)
            )
            sections.append(tuple(pos))
        if j:
            for k in range(sides):
                faces.append(
                    (
                        (j - 1) * sides + k,
                        (j - 1) * sides + (k + 1) % sides,
                        j * sides + (k + 1) % sides,
                        j * sides + k,
                    )
                )
    mesh = bpy.data.meshes.new(label)
    mesh.from_pydata(sections, [], faces)
    mesh.update()
    o = bpy.data.objects.new(label, mesh)
    bpy.context.collection.objects.link(o)
    center = Vector(points[0][:3])
    o.location = center
    for v in mesh.vertices:
        v.co -= center
    sub = o.modifiers.new("Swept layers", "SUBSURF")
    sub.levels = 2
    sub.render_levels = 2
    return finish(o, label, col, "satin")


def face_point(obj, x, z):
    # Fit a detail to the evaluated, rounded face in driver space.
    bpy.context.view_layer.update()
    o = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    world = o.matrix_world
    origin = world.inverted() @ Vector((x, 2.0, z))
    direction = (world.inverted().to_3x3() @ Vector((0, -1, 0))).normalized()
    ok, local, normal, _ = o.ray_cast(origin, direction)
    if not ok:
        raise ValueError((obj.name, x, z))
    return (world @ local).y


def paint_cheek(obj, x, z, rx, rz, color):
    verts = [(0, 0.003, 0)]
    faces = []
    cy = face_point(obj, x, z)
    for j in range(1, 4):
        for i in range(24):
            t = 2 * pi * i / 24
            dx = rx * (j / 3) * cos(t)
            dz = rz * (j / 3) * sin(t)
            verts.append((dx, face_point(obj, x + dx, z + dz) - cy + 0.003, dz))
            a = 1 + (j - 1) * 24 + i
            b = 1 + (j - 1) * 24 + (i + 1) % 24
            if j == 1:
                faces.append((0, b, a))
            else:
                faces.append((a - 24, b - 24, b, a))
    me = bpy.data.meshes.new("Cheek tint")
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new("Cheek tint", me)
    bpy.context.collection.objects.link(o)
    o.location = (x, cy, z)
    return finish(o, "Cheek tint", color, "satin")


def ink(obj, label, x, z, points, r, color):
    xyz = [(x + dx, face_point(obj, x + dx, z + dz) + 0.006, z + dz) for dx, dz in points]
    return sweep(label, xyz, r, color, [0.22] + [1.0] * (len(points) - 2) + [0.22])


def wink(obj, d, x, z):
    ink(
        obj,
        "Iris_L" if d < 0 else "Iris_R",
        x,
        z,
        [(-0.053, -0.003), (-0.031, 0.022), (0, 0.033), (0.034, 0.020), (0.052, -0.003)],
        0.014,
        "4a3534",
    )


ink_color = "372637"
navy = "233452"
sun = "ffbe32"


def gem(x, y, z, r, col, points=5):
    # Soft raised star with bevels that catch light from either side.
    rim = []
    for i in range(2 * points):
        a = pi * i / points
        radius = r * (0.56 if i % 2 else 1.0)
        rim.append((radius * sin(a), 0, radius * cos(a)))
    verts = [(u, v + t, w) for t in (-r * 0.16, r * 0.16) for u, v, w in rim]
    n = len(rim)
    faces = [tuple(reversed(range(n))), tuple(range(n, n * 2))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, j + n, i + n))
    me = bpy.data.meshes.new("Facets")
    me.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("Jewel", me)
    bpy.context.collection.objects.link(obj)
    obj.location = (x, y, z)
    finish(obj, "Jewel", col, "paint")
    return bevel(obj, r * 0.105)


def strand(label, pts, size, color, depth=0.68):
    return hair_lock(
        label, [(*p, r) for p, r in zip(pts, (0.54, 1.2, 0.90, 0.025))], size, size * depth, color
    )


def belt(z, r, h, col):
    return contour(
        "Headband",
        (0, -0.216, z),
        (r, 0.44, h),
        [(-1, 0.94, 0.92, 0), (-0.94, 1, 1, 0), (0.87, 1, 1, 0), (1, 0.94, 0.94, 0)],
        1,
        col,
    )


def mechanic(suit, hair):
    # A swept pompadour above a woven headband, finished with a side knot.
    belt(1.945, 0.457, 0.086, suit)
    belt(1.926, 0.461, 0.018, cream)
    for d in (-1, 1):
        b(0.395 * d, -0.127, 1.805, 0.052, 0.112, 0.139, hair, label="Sideburn")
        strand(
            "Handlebar",
            [
                (d * 0.006, 0.197, 1.619),
                (d * 0.076, 0.226, 1.635),
                (d * 0.159, 0.184, 1.591),
                (d * 0.244, 0.141, 1.659),
            ],
            0.047,
            hair,
        )
        strand(
            "Band end",
            [
                (-0.19, -0.56, 1.95),
                (-0.32, -0.69, 1.96 + d * 0.087),
                (-0.405, -0.70, 1.892 + d * 0.11),
                (-0.516, -0.65, 1.867 + d * 0.13),
            ],
            0.062,
            suit,
        )
    b(-0.19, -0.635, 1.959, 0.087, 0.064, 0.068, suit, label="Knot")
    b(0, -0.193, 1.996, 0.424, 0.376, 0.199, hair, label="Crown")
    for j in range(4):
        x = -0.236 + 0.134 * j
        strand(
            "Quiff",
            [
                (x, -0.30, 1.976),
                (x + 0.01, -0.116, 2.182 - 0.028 * j),
                (x + 0.044, 0.063, 2.164 - 0.025 * j),
                (x + 0.163, 0.045, 1.992),
            ],
            0.175,
            hair,
            0.91,
        )
    sweep(
        "Highlight",
        [(-0.326, -0.064, 2.21), (-0.245, 0.035, 2.253), (-0.135, 0.1, 2.212)],
        0.022,
        "bb6842",
        [0.15, 1, 0.08],
    )


def inventor(suit, hair):
    # Stacked curls, copper wire frames and an asymmetrical radio earpiece.
    for j in range(10):
        a = tau * j / 10
        b(
            0.329 * sin(a),
            -0.215 + 0.308 * cos(a),
            1.992 + 0.046 * sin(3 * a),
            0.15,
            0.157,
            0.163,
            hair,
            label="Curls",
        )
    b(0, -0.208, 2.043, 0.341, 0.339, 0.19, hair, label="Curls")
    for d in (-1, 1):
        lens = ring((d * 0.155, 0.179, 1.727), 0.115, 0.014, (pi / 2, 0, 0), sun, "satin")
        lens.rotation_euler.z = -d * 0.32
        sweep(
            "Frame",
            [(d * 0.264, 0.142, 1.749), (d * 0.369, 0.015, 1.758), (d * 0.395, -0.125, 1.724)],
            0.012,
            sun,
            [1, 1, 1],
        )
        b(d * 0.404, -0.17, 1.715, 0.077, 0.124, 0.15, suit, label="Radio cup")
        b(d * 0.463, -0.17, 1.715, 0.03, 0.081, 0.091, sun, label="Dial")
        b(d * 0.487, -0.17, 1.715, 0.014, 0.042, 0.05, navy, label="Dial")
    sweep("Bridge", [(-0.05, 0.205, 1.724), (0, 0.216, 1.746), (0.05, 0.205, 1.724)], 0.012, sun, [1, 1, 1])
    sweep(
        "Radio", [(0.44, -0.17, 1.671), (0.44, 0.009, 1.57), (0.301, 0.159, 1.548)], 0.017, navy, [1, 1, 0.86]
    )
    b(0.302, 0.156, 1.548, 0.052, 0.045, 0.033, navy, label="Mic")


def court(hair, lunar):
    for d in (-1, 1):
        strand(
            "Temple",
            [
                (d * 0.24, -0.089, 1.994),
                (d * 0.381, -0.008, 1.889),
                (d * 0.36, 0.024, 1.711),
                (d * 0.32, 0.034, 1.594),
            ],
            0.092,
            hair,
        )
        b(d * 0.431, -0.118, 1.549, 0.049, 0.044, 0.065, sun if lunar else cream, label="Pendant")
        if lunar:
            strand(
                "Ribbon",
                [
                    (d * 0.21, -0.479, 1.97),
                    (d * 0.266, -0.627, 1.852),
                    (d * 0.355, -0.709, 1.517),
                    (d * 0.25, -0.677, 1.38),
                ],
                0.156,
                hair,
                0.87,
            )
        else:
            b(d * 0.374, -0.305, 1.954, 0.192, 0.204, 0.202, hair, label="Coral bun")
            for j in range(5):
                a = j * tau / 5
                petal = b(
                    d * 0.405 + 0.063 * sin(a),
                    -0.101,
                    1.952 + 0.063 * cos(a),
                    0.043,
                    0.026,
                    0.068,
                    cream,
                    label="Plumeria",
                )
                petal.rotation_euler.y = a
            b(d * 0.405, -0.083, 1.952, 0.042, 0.031, 0.042, sun, label="Plumeria")
    b(0, -0.224, 1.967, 0.436, 0.385, 0.215, hair, label="Hairline")
    for j in range(3):
        x = -0.243 + j * 0.154
        strand(
            "Fringe",
            [
                (x - 0.009, -0.026, 2.068),
                (x + 0.04, 0.097, 1.992),
                (x + 0.103, 0.17, 1.936),
                (x + 0.213, 0.155, 1.835 + j * 0.018),
            ],
            0.112,
            hair,
        )
    if lunar:
        # The circlet follows the fringe and carries a single floating star.
        ring((0, -0.194, 2.076), 0.36, 0.025, (0, 0, 0), sun, "satin")
        gem(0, 0.199, 2.137, 0.128, sun)
        for d in (-1, 1):
            gem(d * 0.193, 0.132, 2.092, 0.062, cream, 4)
        b(0, -0.551, 1.993, 0.123, 0.128, 0.111, sun, label="Ribbon clasp")
        strand(
            "Ponytail",
            [(0, -0.518, 1.976), (0, -0.714, 2.243), (0, -0.803, 1.908), (-0.16, -0.769, 1.611)],
            0.219,
            hair,
        )
    else:
        # Five fluted shell lobes surround the pearl above the brow.
        for j in range(-2, 3):
            a = j * 0.42
            shell = b(
                0.088 * sin(a),
                0.122,
                2.025 + 0.091 * cos(a),
                0.045,
                0.044,
                0.123 - abs(j) * 0.012,
                sun,
                label="Shell",
            )
            shell.rotation_euler.y = a
        b(0, 0.167, 2.035, 0.057, 0.045, 0.055, cream, label="Pearl")
        for j in range(9):
            a = (j - 4) * 0.298
            b(0.408 * sin(a), -0.369 - 0.335 * cos(a), 1.87, 0.031, 0.03, 0.033, cream, label="Pearl")


def dragon(scales):
    for d in (-1, 1):
        sweep(
            "Twisted horn",
            [
                (d * 0.318, -0.26, 1.955),
                (d * 0.465, -0.301, 2.029),
                (d * 0.49, -0.402, 2.176),
                (d * 0.428, -0.462, 2.248),
            ],
            0.103,
            sun,
            [1, 0.94, 0.54, 0.03],
        )
        for j in range(2):
            strand(
                "Fin",
                [
                    (d * 0.374, -0.253, 1.786 - j * 0.13),
                    (d * 0.466, -0.245, 1.793 - j * 0.124),
                    (d * 0.598, -0.333, 1.841 - j * 0.178),
                    (d * 0.631, -0.397, 1.934 - j * 0.197),
                ],
                0.081,
                scales,
            )
    for j in range(4):
        y = 0.023 - 0.198 * j
        strand(
            "Flame",
            "Ruff",
            [(0, y, 1.948), (0, y + 0.028, 2.11), (0, y - 0.131, 2.206), (0, y - 0.257, 2.246 - 0.039 * j)],
            0.109,
            "ff632d",
            1.13,
        )
    for d in (-1, 1):
        for j in range(3):
            b(
                d * (0.089 + 0.063 * j),
                -0.61 + 0.019 * j,
                1.812 + 0.055 * (j % 2),
                0.026,
                0.02,
                0.033,
                sun,
                label="Scales",
            )


def frill(suit, face):
    # A scalloped leaf fan with secondary veins visible from the chase camera.
    for j in range(-3, 4):
        a = j * 0.44
        x, z = sin(a), cos(a)
        for front in (-1, 1):
            leaf = b(
                x * 0.438,
                -0.448 + front * 0.026,
                1.679 + z * 0.392,
                0.148 if front < 0 else 0.129,
                0.082,
                0.234 if front < 0 else 0.198,
                "145b51" if front < 0 else suit,
                label="Fern",
            )
            leaf.rotation_euler.y = a
        vein = b(x * 0.472, -0.552, 1.679 + z * 0.43, 0.024, 0.011, 0.133, "e2e989", label="Leaf vein")
        vein.rotation_euler.y = a
    for d in (-1, 1):
        sweep(
            "Horn",
            [(d * 0.221, 0.033, 1.899), (d * 0.25, 0.065, 1.969), (d * 0.279, 0.085, 2.084)],
            0.06,
            cream,
            [1, 0.74, 0.035],
        )
        for j in range(3):
            x = d * (0.311 + 0.047 * j)
            paint_cheek(face, x, 1.655 + 0.043 * (j % 2), 0.016, 0.021, cream)
    sweep("Horn", [(0, 0.275, 1.714), (0, 0.325, 1.771), (0, 0.338, 1.855)], 0.054, cream, [1, 0.65, 0.031])


def berry(suit):
    # Heart-shaped fruit hood, golden seeds, and three fluttering calyx leaves.
    b(0, -0.363, 1.78, 0.508, 0.437, 0.499, suit, label="Berry hood")
    for j in range(3):
        for k in range(9):
            a = (k - 4) * 0.455 + 0.18 * (j % 2)
            z = 1.687 + j * 0.188
            t = math.sqrt(1 - ((z - 1.78) / 0.499) ** 2)
            seed = b(
                0.508 * t * sin(a), -0.363 - 0.437 * t * cos(a), z, 0.022, 0.014, 0.042, sun, label="Pip"
            )
            seed.rotation_euler.z = a
            seed.rotation_euler.x = (1.78 - z) * 1.8
    for d in (-1, 1):
        b(0.172 * d, -0.036, 2.017, 0.231, 0.169, 0.162, suit, label="Berry hood")
        for j in [0, 1]:
            b(
                d * (0.111 + j * 0.13),
                0.134 - 0.022 * j,
                2.042 + 0.042 * j,
                0.019,
                0.015,
                0.031,
                sun,
                label="Pip",
            )
    for j in (-1, 0, 1):
        strand(
            "Leaf",
            [
                (0, -0.289, 2.223),
                (0.101 * j, -0.259, 2.307),
                (0.226 * j, -0.206, 2.348 - 0.066 * abs(j)),
                (0.326 * j, -0.172, 2.384 - 0.207 * abs(j)),
            ],
            0.081,
            "319663",
        )
    b(0, -0.281, 2.246, 0.081, 0.078, 0.071, "319663", label="Leaf knot")


def duck(suit):
    # Two curved plates give the bill a clear smile line.
    b(0, 0.24, 1.572, 0.183, 0.157, 0.061, "ed6c2f", label="Lower bill")
    b(0, 0.243, 1.6, 0.2, 0.165, 0.031, ink_color, label="Smile")
    b(0, 0.252, 1.631, 0.214, 0.17, 0.055, "ff9229", label="Bill")
    for d in (-1, 1):
        b(d * 0.053, 0.346, 1.673, 0.015, 0.018, 0.007, ink_color, label="Nostril")
        for j in range(2):
            strand(
                "Plume",
                [
                    (d * 0.372, -0.209, 1.606 + j * 0.052),
                    (d * 0.455, -0.25, 1.594 + j * 0.064),
                    (d * 0.507, -0.325, 1.567 + j * 0.084),
                    (d * 0.553, -0.376, 1.62 + j * 0.1),
                ],
                0.069,
                suit,
            )
    belt(1.983, 0.452, 0.048, "238c94")
    for d in [-1, 1]:
        for y, r, col in [(0.151, 0.137, navy), (0.182, 0.108, "22b5bf")]:
            b(d * 0.151, y, 1.997, r, 0.042, r * 0.84, col, label="Lens").rotation_euler.z = -d * 0.336
        b(d * 0.15 - 0.026, 0.228, 2.021, 0.044, 0.009, 0.014, cream, label="Reflection").rotation_euler.y = (
            -0.61
        )
    for j in (-1, 0, 1):
        strand(
            "Plume",
            [
                (j * 0.056, -0.181, 2.031),
                (j * 0.081, -0.184, 2.16),
                (j * 0.095, -0.272, 2.235 - 0.039 * abs(j)),
                (j * 0.117, -0.386, 2.218 - 0.075 * abs(j)),
            ],
            0.075,
            suit,
        )


def guests(key, suit, face):
    if key == "pip":
        b(0, -0.338, 1.718, 0.489, 0.435, 0.468, navy, label="Flight hood")
        for j in range(2):
            ring((0, -0.338, 1.746 + 0.157 * j), 0.464 - 0.042 * j, 0.042, (0, 0, 0), sun, "satin")
        for d in (-1, 1):
            sweep(
                "Antenna",
                [(0.103 * d, -0.26, 2.135), (0.187 * d, -0.234, 2.255), (0.269 * d, -0.191, 2.26)],
                0.023,
                navy,
                [1, 0.9, 0.75],
            )
            b(d * 0.281, -0.191, 2.261, 0.058, 0.058, 0.062, sun, label="Beacon")
            for j in range(2):
                wing = b(
                    d * (0.438 - 0.038 * j),
                    -0.577,
                    1.305 - j * 0.198,
                    0.167,
                    0.056,
                    0.348 - 0.121 * j,
                    "87e3eb",
                    label="Wing",
                )
                wing.rotation_euler.y = d * (0.718 + j * 1.48)
                spot = b(
                    d * (0.438 - 0.038 * j),
                    -0.625,
                    1.305 - j * 0.198,
                    0.10,
                    0.022,
                    0.235 - 0.106 * j,
                    cream,
                    label="Wing mark",
                )
                spot.rotation_euler.y = wing.rotation_euler.y
        gem(0, 0.024, 2.039, 0.094, sun, 4)
    elif key == "mochi":
        for d in (-1, 1):
            for j, c in enumerate((cream, "f994b7")):
                ear = b(
                    d * 0.214,
                    -0.238 + j * 0.066,
                    2.103,
                    0.116 - j * 0.051,
                    0.092 - j * 0.055,
                    0.287 - j * 0.047,
                    c,
                    label="Ear",
                )
                ear.rotation_euler.y = d * 0.28
            b(d * 0.406, -0.178, 1.719, 0.103, 0.145, 0.165, suit, label="Ear warmer")
            b(d * 0.478, -0.178, 1.719, 0.046, 0.096, 0.11, "99def2", label="Ear warmer")
        ring((0, -0.199, 1.699), 0.414, 0.033, (pi / 2, 0, 0), suit, "satin")
        b(0, 0.196, 1.635, 0.033, 0.022, 0.024, "ca5576", label="Nose")
        for d in (-1, 1):
            b(d * 0.073, 0.11, 1.978, 0.087, 0.052, 0.06, suit, label="Bow").rotation_euler.y = -d * 0.32
        b(0, 0.146, 1.976, 0.04, 0.038, 0.04, "99def2", label="Knot")
    elif key == "rook":
        for d in (-1, 1):
            for j, c in enumerate((navy, "c18688")):
                ear = b(
                    d * 0.338,
                    -0.223 + 0.064 * j,
                    1.977,
                    0.115 - 0.044 * j,
                    0.089 - 0.048 * j,
                    0.161 - 0.068 * j,
                    c,
                    label="Ear",
                )
                ear.rotation_euler.y = d * 0.49
            paint_cheek(face, d * 0.211, 1.729, 0.146, 0.106, navy)
            for j in range(2):
                strand(
                    "Ruff",
                    [
                        (d * 0.308, -0.108, 1.67),
                        (d * 0.43, -0.154, 1.65 - j * 0.068),
                        (d * 0.5, -0.198, 1.66 - j * 0.088),
                        (d * 0.569, -0.232, 1.736 - j * 0.129),
                    ],
                    0.078,
                    cream,
                )
        belt(1.947, 0.429, 0.052, suit)
        gem(-0.225, 0.182, 1.955, 0.074, "75f9df", 4)
    else:
        b(0, -0.376, 1.758, 0.532, 0.321, 0.46, "a53724", label="Mane")
        for j in range(-5, 6):
            a = 0.431 * j
            lock = b(
                0.467 * sin(a),
                -0.29,
                1.724 + 0.398 * cos(a),
                0.152,
                0.197,
                0.212,
                "a53724" if j % 2 else "d35321",
                label="Mane",
            )
            lock.rotation_euler.y = a
        for d in (-1, 1):
            b(0.389 * d, -0.117, 1.958, 0.123, 0.059, 0.127, sun, label="Ear")
            b(0.397 * d, -0.069, 1.958, 0.07, 0.028, 0.074, "a53724", label="Ear")
        gem(0, -0.702, 1.769, 0.133, sun)
        for j in range(-1, 2):
            strand(
                "Fringe",
                [
                    (0.127 * j, -0.19, 2.118),
                    (0.127 * j, -0.07, 2.114),
                    (0.135 * j, 0.052, 2.018),
                    (0.137 * j - 0.074, 0.088, 1.90 + 0.045 * abs(j)),
                ],
                0.112,
                "a53724",
            )
    if key in ("rook", "sol"):
        muzzle = contour("Muzzle", (0, 0.152, 1.582), (0.225, 0.157, 0.14), snout, 0.89, cream)
        b(0, 0.297, 1.63, 0.072, 0.041, 0.044, ink_color, label="Nose")
        ink(
            muzzle,
            "Smile",
            0,
            1.545,
            [(-0.12, 0.02), (-0.057, 0.002), (0, -0.009), (0.077, 0.004), (0.129, 0.038)],
            0.011,
            ink_color,
        )
        for d in (-1, 1):
            for j in range(3):
                x = d * (0.09 + j * 0.028)
                z = 1.599 - 0.021 * (j % 2)
                b(x, face_point(muzzle, x, z), z, 0.01, 0.007, 0.011, ink_color, label="Freckle")


def otter_head(coat):
    """One continuous cheek, brow and jaw surface, including the pale bib."""
    def gaussian(v):
        return math.exp(-v*v)

    def section(z):
        t = (z-1.711)/.393
        r = math.sqrt(max(0., 1.-t*t))
        return (.433*r*(1.+.073*gaussian((z-1.597)/.126)), .411*r, -.196-.032*t)

    def plane(x, z):
        # Paired whisker pads, a lifted cheek on either side and recessed eyes.
        ax = abs(x)
        return (.113*gaussian((ax-.063)/.159)*gaussian((z-1.607)/.079)
                + .070*gaussian(x/.252)*gaussian((z-1.459)/.108)
                + .031*gaussian((ax-.273)/.109)*gaussian((z-1.60)/.097)
                - .019*gaussian((ax-.17)/.096)*gaussian((z-1.734)/.072))

    def front(x, z):
        w, h, y = section(z)
        return y+h*math.sqrt(max(0.,1.-(x/w)**2))+plane(x,z)

    # Keep one loop on the colour boundary. The bib wraps around the cheeks
    # and tapers under the ears without any overlapping shells or hard seam.
    steps = 80
    rings = [-1.,-.97,-.89,-.76,-.62,-.48,-.34,-.22,-.11,0.,
             .075,.15,.225,.30,.375,.45,.525,.61,.70,.79,.88,.95,.99,1.]
    vertices, faces = [], []
    for j,v in enumerate(rings):
        for i in range(steps):
            a = tau*i/steps
            edge = 1.689-.043*gaussian((abs(sin(a))-.463)/.241)-.074*(1-cos(a))**2
            z = edge + (2.103-edge)*v if v>=0 else edge+(edge-1.319)*v
            w, h, y = section(z)
            x = w*sin(a)
            vertices.append((x,y+h*cos(a)+(plane(x,z) if cos(a)>0 else 0.),z-1.711))
            if j:
                k, l = j*steps+i, j*steps+(i+1)%steps
                faces.append((k-steps,k,l,l-steps))
    faces.extend([tuple(range(steps)), tuple(reversed(range(len(vertices)-steps,len(vertices))))])
    mesh = bpy.data.meshes.new("Otter")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Otter", mesh)
    bpy.context.collection.objects.link(obj)
    obj.location.z = 1.711
    finish(obj,"Otter",coat,"skin_fur")
    mesh.materials.append(mat("d5ac7d","skin_fur"))
    for i,f in enumerate(mesh.polygons):
        f.material_index = int(i < rings.index(0.)*steps or i == len(faces)-2)

    # Smile follows the chin in profile. The lips meet at both corners.
    def ribbon(label, width, top, bottom, gap, col):
        verts, polys = [], []
        for i in range(25):
            u = sin((i/12-1)*pi/2)
            x = u*width
            for j in range(6):
                z = bottom(u)+(top(u)-bottom(u))*j/5
                verts.append((x,front(x,z)+gap,z-1.5))
                if i and j:
                    k = 6*i+j
                    polys.append((k-7,k-6,k,k-1))
        m = bpy.data.meshes.new(label)
        m.from_pydata(verts,[],polys)
        m.update()
        patch = bpy.data.objects.new(label,m)
        bpy.context.collection.objects.link(patch)
        patch.location.z = 1.5
        finish(patch,label,col,"mouth")

    def lip(u):
        return 1.408 + .081*(1.-math.sqrt(1.-u*u)) + .061*u*u

    def upper(u):
        return (1.538 + .033*u*u - .021*u**16 + .003*gaussian(u/.22)
                - .003*gaussian((abs(u)-.36)/.27))

    ribbon("Smile", .151, upper, lip, .009, "4c171a")
    ribbon("Smile tongue", .09, lambda u: 1.486-.033*u*u,
           lambda u: lip(.596*u)+.007, .016, "ee7769")
    for d in (-1,1):
        # Round ivory tips inside the lip, carried by the smile pivot.
        x = d*.091
        z = upper(x/.151) - .002
        b(x,front(x,z)+.010,z,.014,.009,.015,cream,"fabric","Smile incisor")
        for j in range(3):
            x,z = d*(.123+.03*j),1.601+.009*(j%2)
            b(x,front(x,z)+.002,z,.005,.005,.005,coat,"skin_fur",label="Freckle")
            sweep("Whisker",[(d*.151,front(.151,1.605-j*.009)+.005,1.605-j*.009),
                  (d*.36,.26,1.647-j*.054),(d*(.561-.02*j),.165,1.699-j*.096)],
                  .0031,cream,[.78,1,.09])
    # Broad bridge and a narrower underside, with a pair of inset nostrils.
    nose = contour("Nose",(0,.299,1.641),(.078,.049,.041),[
        (-1,.22,.42,0),(-.76,.64,.76,0),(-.26,.98,1,0),(.38,1,.96,0),
        (.82,.68,.71,0),(1,.28,.35,0)],.91,"391f1c")
    nose.data.materials[0] = mat("391f1c","mouth")
    for d in (-1,1):
        b(d*.042,.336,1.635,.014,.007,.010,"231411","mouth","Nostril").rotation_euler.y = .52*d
    return obj


def otter_eye(face, d):
    # Shape the entire eye as one cap, cropped by a raised cheek at the
    # bottom. All its colour rings meet exactly, including during blinks.
    x, z = d*.147, 1.715
    y = face_point(face,x,z)
    steps = 32
    verts, polys = [], []
    rings = [.016,.31,.476,.597,.736,1.]
    def eye_surface(u,v,r):
        return -.408*u-.31*v+.012+.023*(1-r*r)
    for j,r in enumerate(rings):
        for i in range(steps):
            a = tau*i/steps
            u = .075*r*cos(a)-.016*(1-r)
            v = .069*r*sin(a)+.006*(1-r)
            if v < 0:
                v *= .59+.38*cos(a)**2
            verts.append((d*u,eye_surface(u,v,r),v))
            if j:
                k, l = j*steps+i, j*steps+(i+1)%steps
                quad = (k-steps,l-steps,l,k)
                polys.append(quad if d==1 else quad[::-1])
    polys.append(tuple(range(steps))[::-d])
    mesh = bpy.data.meshes.new("Amber iris")
    mesh.from_pydata(verts,[],polys)
    mesh.update()
    eye = bpy.data.objects.new("Eye",mesh)
    bpy.context.collection.objects.link(eye)
    eye.location = (x,y,z)
    finish(eye,"Iris_L" if d<0 else "Iris_R","231411","mouth")
    mesh.materials.append(mat("8b451a","eye"))
    mesh.materials.append(mat(cream,"eye"))
    for i,f in enumerate(mesh.polygons[:-1]):
        if i//steps in [2,3]:
            f.material_index = 1
        if i//steps == 4:
            f.material_index = 2
    u, v = -.015*d-.007,.025
    b(x+d*u,y+eye_surface(u,v,.45)+.002,z+v,.012,.007,.012,cream,"eye","Catchlight")
    sweep("Eye rim lid",[(x+d*u,y+eye_surface(u,v,.96),z+v) for u,v in
        [(-.075,.002),(-.048,.055),(.002,.069),(.050,.052),(.075,-.006)]],
        .010,"391f1c",[.26,.93,1.,.91,.11])
    ink(face,"Brow",x,z+.082,[(-.066*d,.009),(-.023*d,.029),(.019*d,.025),(.079*d,-.003)],.014,"391f1c")


def tour_driver(key, suit, coat):
    """Distinct silhouettes even from the chase camera."""
    leather = "301c1b"
    for d in (-1, 1):
        if key == "remy":
            b(.448*d, -.153, 1.804, .109, .089, .113, coat, label="Ear")
            b(.459*d, -.086, 1.809, .070, .032, .070, "442019", label="Ear lining")
            existing = set(parent.children)
            # Brass goggles on the forehead. One continuous leather strap at the back.
            x = .152*d
            rod((x, -.043, 2.012), (x, .092, 2.012), .139, leather, "rubber")
            ring((x, .09, 2.012), .114, .021, (pi/2, 0, 0), gold, "metal")
            b(x, .093, 2.012, .104, .037, .104, "074050", "gloss", "Glass")
            ring((x, .058, 2.012), .13, .012, (pi/2, 0, 0), leather, "rubber")
            for j in (-1, 1):
                b(x+j*.116,.111,2.012,.011,.007,.011,leather,"rubber","Set screw")
            # Tilt the goggles up onto the forehead and flatten their profile.
            pivot = Vector((x,.09,2.012))
            fit = (Matrix.Translation(pivot+Vector((0,-.047,.037)))
                   @ Matrix.Rotation(.61,4,"X") @ Matrix.Diagonal((.96,1.,.69,1.))
                   @ Matrix.Translation(-pivot))
            bpy.context.view_layer.update()
            for detail in parent.children:
                if detail not in existing:
                    # Bake the tilt into local geometry to keep the nonuniform
                    # scale from shearing the round brass rims on export.
                    xf = detail.matrix_world
                    detail.data.transform(xf.inverted() @ fit @ xf)
                    detail.name = "Goggle " + detail.name
        if key == "lumi":
            # Two overlapping heart-shaped facial discs, scalloped flight feathers.
            pad = b(.173*d, .114, 1.697, .217, .056, .222, cream, label="Facial disc")
            pad.rotation_euler.z = -.46*d
            for j in range(3):
                tuft = b(d*(.277+j*.037), -.25, 2.001-j*.048, .09, .087, .196-j*.018,
                         cream if j != 1 else suit, label="Plume")
                tuft.rotation_euler.y = d*(.73+j*.26)
                plume = b(d*(.081+j*.111), -.575+j*.034, 1.74-j*.035,
                          .082, .039, .146, cream if j==0 else suit, label="Feather")
                plume.rotation_euler.y = d*.36
        if key == "bram":
            ear = b(.417*d,-.212,1.906,.096,.078,.197,coat,label="Ear")
            ear.rotation_euler.y = 1.09*d
            b(.448*d,-.156,1.921,.062,.046,.14,cream,label="Lining").rotation_euler.y = 1.09*d
            sweep("Antler",[(d*.21,-.236,1.96),(d*.26,-.238,2.108),(d*.409,-.227,2.18),
                            (d*.457,-.194,2.322)],.049,"673629",[1.3,1,.89,.58])
            sweep("Antler",[(d*.29,-.238,2.12),(d*.26,-.218,2.22),(d*.284,-.20,2.307)],
                  .045,"673629",[1,.8,.5])
            for x, y, z in [(0.457,-.194,2.322),(.284,-.20,2.307)]:
                b(d*x,y,z,.032,.032,.035,gold,"metal","Antler tip")
            for j in range(3):
                b(d*(.086+.066*j),-.521+j*.019,1.927-j*.025,.028,.035,.04,cream,label="Dapple")
        if key == "zuzu":
            for layer, color in enumerate((cream, navy)):
                ear = b(.326*d,-.24+.067*layer,1.989,.129-layer*.046,.085-layer*.044,
                        .186-layer*.052,color,label="Ear")
                ear.rotation_euler.y = .52*d
            for j in range(2):
                tuft = b(d*.377,-.106,1.637-j*.089,.168-j*.031,.093,.077,
                         cream,label="Ruff")
                tuft.rotation_euler.y = .25*d
            b(d*.209,-.463,1.83,.167,.103,.23,navy,label="Hood")
        if key == "zuzu":
            b(d*.19,.113,1.839,.064,.027,.032,cream,label="Brow").rotation_euler.z = -.42*d
        if key == "remy":
            # Leather headband buckles.
            b(d*.31,-.016,1.996,.025,.045,.063,gold,"metal","Buckle")
        elif key not in ("lumi", "bram"):
            b(d*.073,.19,1.576,.128,.081,.086,cream,label="Muzzle")
    if key == "remy":
        rod((-.036,.058,2.048),(.044,.058,2.048),.018,gold,"metal")
        # One windswept fringe, tapering down past the temples.
        for j in range(4):
            strand("Forelock", [(-.202,.051,1.948+.019*j),(-.058,.152,1.968+.014*j),
                   (.134,.155-.017*j,1.922+.016*j),(.26+.023*j,.066-.016*j,1.856+.031*j)],
                   .035,brown if j in (1,3) else coat,.65)
        for j in range(2):
            strand("Forelock",[(-.117,.087,2.004),(-.187,.117,1.955),
                   (-.301,.066,1.894+.039*j),(-.387,-.04,1.867+.051*j)],.034,coat,.76)
        # Three windswept locks behind the brass rims.
        for j in range(3):
            x = -.188 + j*.118
            strand("Forelock", [(x,-.16,2.002),(x+.045,-.143,2.096),
                                 (x+.11,-.151,2.222+.044*(j==1)),(x+.31,-.252,2.16+.059*(j==1))],
                   .064, brown if j!=1 else coat, .95)
        for layer in range(3):
            x = -.185 + .075*layer
            strand("Forelock", [(x+.12,-.11,2.05),(x+.09,-.052,2.144),
                   (x+.202,-.095,2.212-.028*layer),(x+.348,-.098,2.219-.047*layer)],
                   .049, brown if layer%2 else coat, .51)
        for d in (-1,1):
            for j in range(3):
                strand("Ruff",[(d*.325,-.16,1.644-j*.047),(d*.382,-.133,1.624-j*.046),
                        (d*(.405-j*.014),-.127,1.626-j*.048),
                        (d*(.451-j*.014),-.161,1.651-j*.053)],.033, coat, .81)
            for j in range(3):
                x = .126+j*.044
                strand("Forelock",[(d*x,-.28,2.017),(d*(x+.08),-.40,2.052-j*.026),
                    (d*(x+.133),-.458,2.015-j*.036),
                    (d*(x+.199),-.486,1.984-j*.04)],.069, brown if j==1 else coat,.88)
        # Feather the nape below the headband. Follow the round back of the skull.
        for j in range(-4,5):
            a = j*.237
            def nape(delta, radius, z):
                return (radius*1.17*sin(a+delta), -.202-radius*cos(a+delta), z)
            strand("Nape", [nape(0,.32,1.895), nape(.012,.39,1.799),
                   nape(.035,.403,1.682), nape(.112,.408,1.604+.035*(j%3))],
                   .065, coat if j%3 else brown, .39)
        # Goggle strap fitted to the skull. The edges rise at the temples
        # and dip at the back, exposing the swept locks above the buckle.
        def strap_point(a, z, add=0.):
            # Tuck the strap ends under the forward goggle cups.
            turn = max(0.,1.-cos(a))
            radius = .452 - .123*turn*turn - z*.51*turn
            return ((radius+add)*sin(a), -.209-(.406+add)*cos(a),
                    1.835+.076*turn+z)

        verts, faces = [], []
        section = [(-.079,-.024),(-.079,.002),(-.068,.011),(.068,.011),(.079,.002),(.079,-.024)]
        for i in range(41):
            a = (i-20)*.087
            for j,(z,depth) in enumerate(section):
                verts.append(strap_point(a,z,depth))
                if i and j:
                    k = len(verts)-1
                    faces.append((k-7,k-1,k,k-6))
        band = bpy.data.meshes.new("Strap")
        band.from_pydata(verts,[],faces)
        band.update()
        strap = bpy.data.objects.new("Goggle strap",band)
        bpy.context.collection.objects.link(strap)
        # Keep the origin on the head so the rig fitter groups it correctly.
        strap.location.z = 1.835
        band.transform(Matrix.Translation((0,0,-1.835)))
        finish(strap,"Goggle strap",suit,"fabric")
        for d in (-1,1):
            arc = [strap_point(i*.139,d*.058,.014) for i in range(-12,13)]
            sweep("Band seam",arc,.004,cream,[1.]*len(arc))
        b(0,-.63,1.835,.084,.015,.084,suit,"fabric","Buckle inset")
        ring((0,-.65,1.835),.074,.013,(pi/2,0,0),gold,"metal").name = "Goggle Rim buckle"
        rod((-.075,-.663,1.835),(.006,-.663,1.835),.009,gold,"metal")
        # Layer staggered feather tips over the crown. Each lock curves
        # around the skull before it lifts in the slipstream.
        rng = random.Random(4242)
        for row in range(5):
            for j in range(4):
                x = -.336 + j*.13 + rng.uniform(-.021,.021)
                lift = .243 - row*.043 + rng.uniform(-.018,.018)
                length = rng.uniform(.28,.36)
                pts = []
                for k,r in enumerate((.42,1.,.9,.63,.31,.01)):
                    u = k/5.
                    xx = x + length*u
                    y = -.478-row*.032 + .93*xx*xx + .037*cos(4.*u)
                    z = 1.926 + lift*(.47+.61*u) + .075*sin(3.5*u) - .37*xx*xx + .126*u**5
                    pts.append((xx,y,z,r))
                hair_lock("Forelock",pts,.052,.032,coat if (j+row)%3 else "522718")
        # Run slimmer highlights up the outside of the sweep, following
        # the profile of the crown instead of forming a separate crest.
        for j in range(10):
            x = -.327 + .039*j
            h = 2.206 + .016*cos(j*.71)
            strand("Forelock",[(x,-.4,2.01),(x+.072,-.481,h-.05),
                   (x+.181,-.484,h+.03),(x+.342,-.396,h+.057*sin(j*3.6))],
                   .017,coat if j%2 else "522718",.73)
        # Fine nape tufts leave the lower row of strap stitching visible.
        for j in range(-8,9):
            a = j*.126
            pts = []
            for k,r in enumerate((.64,1.,.88,.53,.02)):
                u = k/4.
                angle = a + .16*u*u
                rad = .372 + .052*sin(2.6*u)
                pts.append((1.12*rad*sin(angle),-.206-rad*cos(angle),
                            1.74-.224*u+.028*cos(j*2.)*u,r))
            hair_lock("Nape",pts,.031,.013,coat if j%3 else "522718")
    if key == "lumi":
        b(0,.207,1.613,.069,.083,.055,sun,"paint","Beak")
        b(0,.223,1.58,.043,.044,.041,sun,label="Beak")
        gem(0,.087,1.972,.073,gold,4)
    elif key == "bram":
        muzzle = contour("Muzzle", (0,.154,1.558), (.213,.172,.154), snout, .92, "fec483")
        b(0,.305,1.607,.099,.047,.054,"673629","rubber","Nose")
        ink(muzzle, "Smile", 0, 1.534, [(-.113,.006),(-.047,-.009),(.023,-.008),(.121,.037)],.011,ink_color)
        for d in (-1,1):
            for j in range(3):
                x=d*(.103+j*.024)
                b(x,face_point(muzzle,x,1.58),1.58,.009,.007,.008,"673629",label="Freckle")
    elif key != "remy":
        b(0,.26,1.625,.071,.042,.046,ink_color,"rubber","Nose")
        sweep("Smile",[(-.095,.266,1.562),(-.043,.267,1.541),(0,.257,1.558),
                       (.043,.267,1.541),(.095,.266,1.562)],.009,ink_color,[.4,1,1,1,.4])
    if key == "zuzu":
        for j in range(4):
            b(0,-.275,2.02+j*.044,.254-j*.032,.254-j*.032,.082,suit,label="Knit cap")
        b(0,-.275,2.243,.098,.098,.098,cream,label="Plume")
    if key == "bram":
        for j in range(3):
            b((j-1)*.102,-.008,1.966,.069,.056,.094,cream,label="Dapple").rotation_euler.y=(j-1)*.32


def new_driver(key, suit):
    human = key in ("juke", "sorrel", "riva", "vela")
    royal = key in ("riva", "vela")
    beast = key in ("brick", "cedar")
    # Face width, height, complexion, hair and scarf colour.
    w, h, base_color, hair, contrast = {
        "remy": (.487, .405, "6c331c", navy, "004958"),
        "lumi": (.458, .427, "9bc4ee", navy, sun),
        "bram": (.466, .435, "cf813f", navy, gold),
        "zuzu": (.48, .39, "c44325", navy, navy),
        "juke": (0.431, 0.426, "f1ad78", "522c27", navy),
        "vela": (0.402, 0.398, skin, "9982e4", "46318a"),
        "brick": (0.497, 0.435, "484191", "ff632d", sun),
        "riva": (0.398, 0.393, "b96b49", "f76d84", sun),
        "sorrel": (0.392, 0.438, "d18153", navy, navy),
        "pella": (0.397, 0.354, "ffcc96", "319663", "319663"),
        "marlo": (0.443, 0.429, suit, navy, "238c94"),
        "pip": (0.417, 0.389, "ffcc66", navy, navy),
        "mochi": (0.429, 0.404, cream, "ffaabc", "99def2"),
        "rook": (0.459, 0.411, "8995ae", navy, "75f9df"),
        "sol": (0.455, 0.425, "ffb34c", "ae4224", sun),
        "cedar": (0.479, 0.412, "6dc8a0", "145b51", "145b51"),
    }[key]
    base = 1.694
    profile = block if key == "brick" else snout
    if human:
        chin = 0.62 if royal else 0.71
        profile = [
            (-0.9, 0.25, 0.31, 0.10),
            (-0.817, 0.51, 0.65, 0.105),
            (-0.627, chin + 0.07, 0.864, 0.085),
            (-0.315, 0.953, 0.987, 0.047),
        ] + jaw[4:]
    face = otter_head(base_color) if key == "remy" else contour(
        "Face sculpt", (0, -0.202, base), (w, 0.398, h), profile, 0.89 if beast else 0.985, base_color
    )
    b(0, -0.226, 1.284, 0.211, 0.198, 0.191, base_color, label="Neck")
    ring((0, -0.24, 1.268), 0.238, 0.073, (0, 0, 0), contrast, "satin")
    b(0, -0.015, 1.239, 0.071, 0.055, 0.069, sun if royal else cream, label="Clasp")
    strand(
        "Scarf tail",
        [(0.10, -0.42, 1.28), (0.25, -0.56, 1.17), (0.4, -0.63, 1.11), (0.47, -0.66, 1.04)],
        0.08,
        contrast,
    )
    if human:
        b(0, -0.369, 1.745, w * 1.084, 0.351, 0.392, hair, label="Back hair")
        r = 0.068 if key == "juke" else 0.044
        b(0, 0.191, 1.655, r, 0.051 if key == "juke" else 0.031, r * 0.87, base_color, label="Nose")
    for d in [-1, 1]:
        sweep(
            "Jacket stripe",
            [(0.303 * d, -0.2, 1.24), (0.28 * d, -0.016, 1.18), (0.206 * d, 0.016, 1.012)],
            0.028,
            cream,
            [0.7, 1, 0.5],
        )
        if human:
            b(d * (w - 0.012), -0.162, 1.655, 0.073, 0.076, 0.094, base_color, label="Ear")
        if key == "remy":
            otter_eye(face,d)
            continue
        x = d * w * (0.38 if human else 0.426)
        z = base + (0.069 if beast else 0.026)
        y = face_point(face, x, z)
        if key == "lumi":
            y += .038
        if key == "zuzu":
            b(x,y-.026,z-.016,.107,.048,.137,navy,label="Mask").rotation_euler.z = -.36*d
            y += .021
        if key == "riva" and d < 0:
            wink(face, d, x, z)
        else:
            rx = .067 if key == "lumi" else .043 if human else .052
            if beast or key in ("rook", "sol", "zuzu", "bram"):
                b(x, y, z, rx * 1.38, 0.023, 0.087, cream, label="Eye rim").rotation_euler.z = -d * 0.36
            iris = b(
                x, y+.015, z, rx, .025, .064 if human else .072,
                ink_color,
                label="Iris_L" if d < 0 else "Iris_R",
            )
            iris.rotation_euler.z = -d * 0.36
            b(x - 0.011, y + 0.036, z + 0.024, 0.012, 0.007, 0.014, cream, label="Catchlight")
        if key not in ("pella", "riva", "lumi", "zuzu"):
            tilt = 0.044 if key == "brick" else -0.013
            ink(
                face,
                "Brow",
                x,
                z + 0.105,
                [(-0.067 * d, -tilt), (-0.024 * d, 0.006), (0.019 * d, 0.024), (0.072 * d, tilt)],
                0.024 if key in ("juke", "brick") else 0.012,
                ink_color,
            )
        if not beast and key not in ("rook", "sol"):
            paint_cheek(face, d * w * 0.591, base - 0.062, 0.047, 0.021, "ec8266")
    if beast:
        muzzle = contour(
            "Muzzle",
            (0, 0.159, 1.583),
            (0.332, 0.205, 0.154),
            snout,
            0.86,
            "ffaf4c" if key == "brick" else "e2e989",
        )
        for d in (-1, 1):
            b(
                0.11 * d,
                face_point(muzzle, 0.11 * d, 1.623),
                1.623,
                0.029,
                0.015,
                0.017,
                ink_color,
                label="Nostril",
            )
            if key == "brick":
                sweep(
                    "Fang",
                    [(d * 0.138, 0.336, 1.555), (d * 0.146, 0.351, 1.515), (d * 0.168, 0.345, 1.471)],
                    0.027,
                    cream,
                    [1, 0.76, 0.038],
                )
        ink(
            muzzle,
            "Smile",
            0,
            1.548,
            [(-0.202, 0.022), (-0.102, 0.006), (0, -0.014), (0.116, 0.002), (0.205, 0.048)],
            0.011,
            ink_color,
        )
    elif key in ("remy", "lumi", "bram", "zuzu"):
        tour_driver(key, suit, base_color)
    elif key not in ("marlo", "rook", "sol"):
        level = 1.534 if key == "juke" else 1.574
        ink(
            face,
            "Smile",
            0,
            level,
            [(-0.105, 0.025), (-0.054, 0.002), (0, -0.008), (0.059, 0.005), (0.109, 0.045)],
            0.013,
            "86585b" if key != "riva" else ink_color,
        )
    if royal:
        court(hair, key == "vela")
    elif key == "juke":
        mechanic(suit, hair)
    elif key == "sorrel":
        inventor(suit, hair)
    elif key == "brick":
        dragon(base_color)
    elif key == "cedar":
        frill(suit, face)
    elif key == "pella":
        berry(suit)
    elif key == "marlo":
        duck(suit)
    elif key in ("pip", "mochi", "rook", "sol"):
        guests(key, suit, face)


def finish_details(key):
    # Build the reflection from the actual ellipsoid. Both highlights follow the
    # same blink pivot as the pupil. Leave the curved happy eyes untouched.
    for iris in list(parent.children):
        if not iris.name.startswith("Iris_") or iris.scale.z > 0.2:
            continue
        local = iris.rotation_euler.to_matrix()
        rx, ry, rz = iris.scale

        def surface(u, v):
            y = math.sqrt(1 - u * u - v * v)
            return iris.location + local @ Vector((rx * u, ry * (y + 0.018), rz * v))

        pos = surface(0.39, -0.37)
        light = b(*pos, rx * 0.128, ry * 0.155, rz * 0.112, "fff5de", label="Catchlight pin")
        light.rotation_euler = iris.rotation_euler.copy()
        # Small bounce of sky light at the bottom edge.
        tint = "517c98" if key in ("vela", "riva", "marlo") else "985c48"
        arc = sweep(
            "Catchlight arc",
            [tuple(surface(u, -0.70 + 0.47 * u * u)) for u in (-0.55, -0.30, 0, 0.28, 0.55)],
            rx * 0.115,
            tint,
            [0.08, 0.82, 1, 0.75, 0.08],
        )
        arc.data.materials[0] = mat(tint, "eye")

    for d in (-1, 1):
        sweep(
            "Raglan seam",
            [
                (d * 0.12, -0.498, 1.182),
                (d * 0.214, -0.457, 1.162),
                (d * 0.319, -0.343, 1.123),
                (d * 0.365, -0.258, 1.084),
            ],
            0.018,
            cream,
            [0.3, 1, 1, 0.2],
        )


def sleeve(parent, profile, cloth):
    # One continuous surface with rounded overlap at the elbow and raised racing stripes.
    n = 14
    verts = [(r * cos(tau * j / n), y, r * sin(tau * j / n)) for y, r, _ in profile for j in range(n)]
    faces = []
    for i in range(len(profile) - 1):
        for k in range(n):
            a, b = i * n + k, i * n + (k + 1) % n
            faces.append((a, a + n, b + n, b))
    mesh = bpy.data.meshes.new("Knit")
    mesh.from_pydata(verts, [], faces)
    for m in cloth:
        mesh.materials.append(m)
    for poly in mesh.polygons:
        poly.material_index = profile[poly.index // n][2]
        poly.use_smooth = True
    obj = bpy.data.objects.new("Panel", mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent


def arms(root, suit, span, pilot=False):
    # Each arm has independent shoulder, elbow and grip pivots. The jacket
    # drives the shoulder anchor. IK stretches the sleeves along local +Y.
    r = span * 0.108
    cloth = [mat(suit), mat(cream), mat(navy)]
    for side, d in [("L", -1), ("R", 1)]:
        x = span * 0.314 * d
        shoulder = pivot("Wob_Upper" + side, (x, 0.01, .544 if pilot else .423), root)
        elbow = pivot("Wob_Lower" + side, (x, 0.30, .544 if pilot else .423), root)
        sleeve(
            shoulder,
            [
                (-r, 0.001, 0),
                (-r * 0.78, r * 0.78, 0),
                (-r * 0.42, r * 1.12, 0),
                (0, r * 1.22, 0),
                (0.063, r * 1.18, 1),
                (0.082, r * 1.18, 0),
                (0.094, r * 1.17, 1),
                (0.102, r * 1.17, 0),
                (0.19, r * 0.99, 0),
                (0.285, r * 0.9, 0),
                (0.31, r * 0.65, 0),
                (0.33, 0.001, 0),
            ],
            cloth,
        )
        sleeve(
            elbow,
            [
                (-0.052, 0.001, 0),
                (-0.038, r * 0.71, 0),
                (-0.017, r * 0.95, 0),
                (0, r, 0),
                (0.065, r * 1.02, 0),
                (0.136, r * 0.92, 2),
                (0.165, r * 0.92, 1),
                (0.175, r * 0.91, 0),
                (0.218, r * 0.81, 0),
                (0.26, 0.001, 0),
            ],
            cloth,
        )

        palm = pivot("Wob_Palm" + side, (0.13 * d, 0.50, 0.46), root)
        pads = [
            ((0, 0.012, 0), (0.089, 0.082, 0.084)),
            ((-0.062 * d, -0.018, 0.032), (0.043, 0.052, 0.044)),
        ]
        if pilot:
            palm.scale = (1.28, 1.29, 1.33)
            pads = [((0,.001,0),(.081,.074,.074)), ((-.062*d,.008,.028),(.039,.062,.043))]
            for finger in range(4):
                offset = finger - 1.5
                pads.append(((offset*.035,.052-.006*offset**2,.016),(.021,.043,.056-.004*offset**2)))
            cuff = empty("Gauntlet")
            cuff.parent = palm
            cuff.location = (0,-.046,0)
            sleeve(cuff, [(-.036,.056,0),(-.028,.073,0),(-.017,.074,1),
                          (-.005,.074,2),(.001,.072,0),(.016,.069,0)], [mat(suit), mat(cream),mat(gold,"metal")])
        for pos, scale in pads:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=12 if pilot else 14, ring_count=8 if pilot else 9)
            glove = bpy.context.object
            glove.parent = palm
            glove.location = pos
            glove.scale = scale
            glove.data.materials.append(cloth[1])
            for poly in glove.data.polygons:
                poly.use_smooth = True


def dress_head(key, obj):
    """Separate coat, hair and gear even when they share a paint swatch."""
    label = obj.name.split(".")[0]
    pile = {"remy", "sol", "rook", "mochi", "bram", "zuzu", "marlo", "lumi"}
    hair = {"Curls", "Back hair", "Temple", "Hairline", "Fringe", "Ponytail",
            "Sideburn", "Quiff", "Handlebar", "Coral bun", "Forelock"}
    coat = {"Face sculpt", "Muzzle", "Ruff", "Nape", "Ear", "Ear lining", "Mane",
            "Feather", "Plume", "Facial disc", "Lining", "Dapple"}
    if label in hair or (key == "juke" and label == "Crown"):
        kind = "hair"
    elif key in pile and label in coat:
        kind = "skin_fur"
    else:
        return
    src = obj.data.materials[0]
    target = kind + "_" + src.name.rsplit("_", 1)[1]
    if target not in bpy.data.materials:
        clone = src.copy()
        clone.name = target
    obj.data.materials[0] = bpy.data.materials[target]


def guard_hairs(obj):
    """A sparse fringe of tapered locks. Leave the face clear around the eyes.
    Inherit the coat normal to avoid a sawtooth edge in low-angle sunlight.
    """
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.normal_update()
    rng = random.Random(1403)
    faces = [f for f in bm.faces if f.normal.y < .44 and f.normal.z < .8]
    rng.shuffle(faces)
    normals = {}
    for face in faces[:220]:
        n = face.normal.copy()
        p = face.calc_center_median()
        flow = Vector((.56 * n.x, -.56, -.91))
        t = (flow - n * n.dot(flow)).normalized()
        if t.length < .9:
            continue
        width = n.cross(t)
        t = (t + width * rng.uniform(-.28,.28)).normalized()
        span = rng.uniform(.016,.037)
        base = p - n*.003
        tip = p + t*span + n*span*.23
        left, right, end = [bm.verts.new(v) for v in
                            (base + width*span*.19, base - width*span*.19, tip)]
        tuft = bm.faces.new((left, right, end))
        tuft.material_index = face.material_index
        tuft.smooth = True
        normals[left] = normals[right] = n
        normals[end] = (n + t*.18).normalized()
    bm.verts.index_update()
    overrides = {v.index: n for v, n in normals.items()}
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    mesh.normals_split_custom_set_from_vertices([overrides.get(v.index, v.normal) for v in mesh.vertices])


for name, p in zip(names, colors):
    if selected_names and name not in selected_names:
        continue
    key = name.lower()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parent = empty("Driver")
    torso_color = p
    torso = contour(
        "Tailored torso",
        (0, -0.26, 0.96),
        (0.43, 0.32, 0.43),
        [
            (-1, 0.63, 0.70, 0),
            (-0.78, 0.90, 0.94, 0),
            (-0.31, 0.88, 1, 0),
            (0.12, 0.78, 0.89, 0),
            (0.51, 0.90, 0.91, -0.02),
            (0.73, 0.88, 0.78, -0.06),
            (0.98, 0.36, 0.55, -0.06),
        ],
        0.85,
        torso_color,
    )

    new_driver(key, p)
    if key == "remy":
        # A raised roll collar hides the seam between the animated head
        # and torso. Follow the shoulders with paired ivory racing stripes.
        for j in range(3):
            ring((0,-.224,1.252+.037*j),.247,.041,(0,0,0),p,"fabric")
        for d in (-1,1):
            for inset in (.0,.046):
                sweep("Shoulder stripe",[(d*(.16+inset),-.416,1.23),
                      (d*(.234+inset),-.46,1.183),(d*(.305+inset),-.424,1.13),
                      (d*(.37+inset),-.34,1.08)],.019 if inset else .011,cream,[1,1,1,.6])
        sweep("Zipper",[(0,.027,.85),(0,.034,.976),(0,.022,1.16)],.012,gold,[.7,1,1])
        for d in (-1,1):
            sweep("Jacket piping",[(d*.21,.006,1.13),(d*.167,.008,1.047),(d*.142,.014,.871)],
                  .016,cream,[.8,1,1])
    finish_details(key)
    for side in (-1, 1):
        b(side * 0.17, 0.14, 0.62, 0.145, 0.35, 0.14, torso_color, label="Trouser leg")
        b(side * 0.17, 0.535, 0.61, 0.139, 0.215, 0.118, "584337", label="Driving boot")
    bpy.context.view_layer.update()
    parts = list(parent.children)
    head_parts = [o for o in parts if o.location.z > 1.34]
    peak = max((o.matrix_world @ Vector(pt)).z for o in head_parts for pt in o.bound_box)
    heavy = key in ("cedar", "brick", "sol", "bram")
    small = key in ("lumi", "pella", "riva", "vela", "pip", "mochi")
    span = 0.66 if heavy else 0.535 if small else 0.59
    body_fit = Matrix.Diagonal((span, 0.66, 0.76, 1)) @ Matrix.Translation((0, 0.22, -0.53))
    neck = Vector((0, -0.22, 1.37))
    attachment = Vector((0, 0.008, 0.60 if heavy else 0.574))
    if key == "remy":
        # A taller torso keeps the chin above the screen at driving height.
        span = .844
        body_fit = Matrix.Diagonal((span, .82, .855, 1)) @ Matrix.Translation((0, .22, -.53))
        attachment = Vector((0, .014, .67))
    target = 1.475 if key == "remy" else 1.245 if heavy else 1.19 if small else 1.20
    scale = (target - attachment.z) / (peak - neck.z)
    head_fit = Matrix.Translation(attachment) @ Matrix.Scale(scale, 4) @ Matrix.Translation(-neck)
    for obj in parts:
        bpy.context.view_layer.objects.active = obj
        for modifier in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        world = (head_fit if obj in head_parts else body_fit) @ obj.matrix_world
        anchor = Matrix.Translation(world.translation)
        obj.data.transform(anchor.inverted() @ world)
        obj.parent = None
        obj.matrix_world = anchor
    bpy.context.view_layer.update()
    racer = empty("Racer")

    def pivot(name, location, root):
        obj = empty(name)
        obj.parent = root
        bpy.context.view_layer.update()
        obj.matrix_world = Matrix.Translation(location)
        return obj

    def attach(obj, root):
        bpy.context.view_layer.update()
        world = obj.matrix_world.copy()
        obj.parent = root
        obj.matrix_world = world

    jacket = pivot("Wob_Jacket", (0, 0, 0.12), racer)
    head = pivot("Head", attachment, jacket)
    groups = {racer: [], head: [], jacket: []}
    eyes = {}
    for side in ["L", "R"]:
        iris = next(obj for obj in parts if obj.name.startswith("Iris_" + side))
        center = iris.matrix_world @ (sum((Vector(pt) for pt in iris.bound_box), Vector()) / 8)
        eye = pivot("Eye_" + side, center, head)
        groups[eye] = [iris]
        eyes[side] = eye
    if key == "remy":
        # Both ribbons pivot from the upper lip so they open as one shape.
        grin = pivot("Wob_Grin", head_fit @ Vector((0,.266,1.551)), head)
        groups[grin] = []
    for obj in parts:
        if obj.name.startswith("Iris_"):
            continue
        if obj.name.startswith(("Catchlight", "Eye rim")):
            root = eyes["L" if obj.location.x < 0 else "R"]

        elif key == "remy" and obj.name.startswith("Smile"):
            root = grin
        elif obj.name.split(".")[0] in (
            "Scarf tail",
            "Ponytail",
            "Leaf",
            "Band end",
            "Ribbon",
            "Fin",
            "Plume",
            "Flame",
            "Ruff",
        ):
            root = pivot(
                "Wob_" + obj.name.replace(" ", "_").replace(".", "_"),
                obj.matrix_world.translation,
                head if obj in head_parts else jacket,
            )
            groups[root] = []
        elif obj.name.startswith(("Driving boot", "Trouser leg")):
            root = racer
        else:
            root = head if obj in head_parts else jacket
        groups[root].append(obj)
    arms(racer, p, span, key == "remy")
    for obj in parts:
        obj.data.calc_loop_triangles()

    # Keep more samples around the eyes and mouth than on hidden clothing.
    def priority(obj):
        if key == "remy" and obj.name.startswith(("Goggle Rim", "Goggle Glass")):
            return 2.35
        if key == "remy" and obj.name.startswith(("Driving boot", "Trouser", "Turned detail", "Tailored torso", "Neck", "Set screw")):
            return .38
        if obj.name.startswith(("Catchlight", "Iris_", "Smile", "Brow", "Eye rim")):
            return 1.85
        if obj.name.startswith(("Trouser", "Driving boot", "Tailored torso")):
            return 0.56
        return 1.0

    weighted = sum(len(o.data.loop_triangles) * priority(o) for o in parts)
    ratio = min(1.0, (16400 if key == "remy" else 17400) / weighted)
    for obj in parts:
        if key == "remy" and obj.name.startswith(("Otter", "Smile", "Iris_", "Goggle strap")):
            continue
        if len(obj.data.loop_triangles) > 60:
            dec = obj.modifiers.new("Racing mesh", "DECIMATE")
            dec.ratio = min(1.0, ratio * priority(obj))
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=dec.name)
    # Preserve the shader's surface semantics for the game importer.
    for m in bpy.data.materials:
        if m.name.startswith("satin_"):
            color = m.name.split("_")[1]
            prefix = (
                "skin"
                if color in [skin, "edac92", "ebc394", "f4c98a", "dca471"]
                else (
                    "eye"
                    if color in [ink_color, "4a3534"]
                    else (
                        "hair"
                        if color
                        in [brown, "694637", "a34935", "533428", "c75232", "f5ba38", "e3ecd6", "aa4c28"]
                        else "mouth" if color in ["86585b", "9a5551", "88624b"] else "fabric"
                    )
                )
            )
            m.name = prefix + "_" + color

    fur_parts = ("Face sculpt", "Muzzle")
    if key == "remy":
        fur_parts += ("Nape", "Forelock", "Ruff", "Ear")
    for obj in head_parts:
        if key == "remy" and obj.name.startswith(("Brow", "Eye rim lid")):
            obj.data.materials[0] = mat("391f1c","mouth")
        if obj.name.startswith(fur_parts):
            original = obj.data.materials[0]
            prefix = "skin_fur_" if key == "remy" else "skin_"
            label = prefix + original.name.rsplit("_", 1)[1]
            if label not in bpy.data.materials:
                surface = original.copy()
                surface.name = label
            obj.data.materials[0] = bpy.data.materials[label]
    parts.extend(o for o in racer.children_recursive if o.type == "MESH")
    # Reuse close swatches for seams, piping and trim. Keep the eyes, blush and
    # smile independent so small facial details retain their intended contrast.
    counts = {}
    for obj in parts:
        for poly in obj.data.polygons:
            material = obj.data.materials[poly.material_index]
            counts[material] = counts.get(material, 0) + 1

    def swatch(material):
        color = material.name.rsplit("_", 1)[-1]
        return tuple(int(color[i : i + 2], 16) / 255 for i in (0, 2, 4))

    def visual_distance(first, second):
        a, b = swatch(first), swatch(second)
        hue = sum(w * (x - y) ** 2 for w, x, y in zip((0.30, 0.52, 0.18), a, b))
        return hue + (0.08 if first.name.split("_")[0] != second.name.split("_")[0] else 0)

    while len(counts) > (16 if key == "remy" else 11):
        candidates = [
            m
            for m in counts
            if not m.name.startswith(("eye_", "mouth_", "metal_"))
            and not (key == "remy" and m.name.startswith("gloss_"))
            and not m.name.startswith("skin_")
            and m.name not in {"fabric_522c27", "fabric_9982e4", "fabric_f76d84", "fabric_319663"}
        ]
        pairs = [
            (visual_distance(m, other) * counts[m] ** 0.55, m.name, other.name, m, other)
            for m in candidates
            for other in counts
            if other != m and not other.name.startswith(("eye_", "mouth_"))
        ]
        _, _, _, discard, keep = min(pairs, key=lambda pair: pair[:3])
        for obj in parts:
            for slot in obj.material_slots:
                if slot.material == discard:
                    slot.material = keep
        counts[keep] += counts.pop(discard)
    # Do this after palette reduction so the swatch budget cannot make
    # a cream glove furry or turn a mane into jacket fabric.
    for obj in head_parts:
        dress_head(key, obj)
        if obj.name.split(".")[0] in ("Face sculpt", "Otter") and obj.data.materials[0].name.startswith("skin_fur_"):
            guard_hairs(obj)
    for root, meshes in groups.items():
        if not meshes:
            continue
        for obj in meshes:
            attach(obj, root)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in meshes:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        if len(meshes) > 1:
            bpy.ops.object.join()
        mesh_obj = bpy.context.object
        if root != jacket and root.name.startswith(("Eye_", "Wob_")):
            # Store the joined mesh directly at its rig pivot.
            bpy.context.view_layer.update()
            mesh_obj.data.transform(root.matrix_world.inverted() @ mesh_obj.matrix_world)
            mesh_obj.parent = root.parent
            mesh_obj.matrix_world = root.matrix_world.copy()
            label = root.name
            bpy.data.objects.remove(root, do_unlink=True)
            mesh_obj.name = label
        else:
            mesh_obj.name = "BodyMesh" if root == racer else "Geometry"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [racer, *racer.children_recursive]:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(Path("assets/drivers", key, "pit.glb").resolve()),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_texcoords=False,
    )
