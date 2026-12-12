"""Build the Sunday Cup drivers with Blender 4.3 or later.

blender -b --python-exit-code 1 -P tools/blender/racer_sunday_cup.py -- assets/models/racers
Append quoted driver names to rebuild only those drivers.
"""

import math
import sys

import bpy
from pathlib import Path
from math import sin, cos, pi
from mathutils import Euler, Matrix, Vector

out = Path(sys.argv[sys.argv.index("--") + 1]) if "--" in sys.argv else Path.cwd()
out.mkdir(exist_ok=True, parents=True)
selected_names = set(sys.argv[sys.argv.index("--") + 2 :]) if "--" in sys.argv else set()
names = "Manny Manifold|Lou Linguini|Princess Pitstop|Duchess Daffodrift|Porto Bello|Skids McGecko|Baron Backfire|Banana Clutch|Shelby Shellshift|Boo Neutral|Axle Rattle|Hush Muffler|Pippa Portabella|Otto Overdraft|Vince Longshot|Stella Apogee".split(
    "|"
)
colors = "cb2431 158456 ed82af f8a12f 2256ad 51b75c e69b30 794027 edba36 b5b1df 9cabb1 bf2938 de659f dfab34 7956ab 64bdb8".split()
cream = "fff1da"
skin = "ffc49f"
dark = "262937"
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
        blend = 0.40 if kind != "metal" else 0.22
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


def box(pos, size, col, kind, rad=0.04, label="Panel"):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    o = bpy.context.object
    for v in o.data.vertices:
        for j in range(3):
            v.co[j] *= size[j]
    bevel(o, rad)
    return finish(o, label, col, kind)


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
heart = [
    (-1, 0.14, 0.23, 0.17),
    (-0.85, 0.41, 0.57, 0.15),
    (-0.56, 0.62, 0.83, 0.09),
    (-0.22, 0.84, 0.99, 0.035),
    (0.02, 0.99, 1, 0.0),
    (0.35, 0.97, 0.97, -0.025),
    (0.72, 0.80, 0.86, -0.04),
    (0.98, 0.51, 0.60, -0.05),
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


def sweet_eye(obj, d, x, z, closed):
    if closed:
        ink(
            obj,
            "Iris_L" if d < 0 else "Iris_R",
            x,
            z,
            [(-0.053, -0.003), (-0.031, 0.022), (0, 0.033), (0.034, 0.020), (0.052, -0.003)],
            0.014,
            "4a3534",
        )
    else:
        y = face_point(obj, x, z)
        eye = b(x, y + 0.006, z, 0.030, 0.016, 0.045, "453334", label="Eye")
        eye.rotation_euler.z = -d * 0.32
        eye.name = "Iris_L" if d < 0 else "Iris_R"
        b(x - 0.007, y + 0.020, z + 0.014, 0.006, 0.004, 0.007, "fff5de", label="Catchlight")


def baker_cap(z, p):
    crown = contour(
        "Peaked cloth crown",
        (0, -0.235, z + 0.275),
        (0.482, 0.465, 0.34),
        [
            (-0.31, 0.83, 0.92, 0),
            (-0.18, 0.94, 0.99, 0),
            (0.09, 1, 1, 0.016),
            (0.35, 0.985, 0.97, 0.05),
            (0.63, 0.83, 0.84, 0.11),
            (0.86, 0.61, 0.63, 0.20),
            (0.99, 0.35, 0.39, 0.26),
            (1.02, 0.15, 0.18, 0.30),
        ],
        0.94,
        p,
    )
    for v in crown.data.vertices:
        v.co.z += 0.275 * v.co.y
    # Follow the subdivided crown so panel stitching sits flush against the fabric.
    bpy.context.view_layer.update()
    shell = crown.evaluated_get(bpy.context.evaluated_depsgraph_get())
    stitch = {13: "96732d", 14: "553879"}.get(index, "9a2431" if n == 0 else "21623f")
    for meridian in [3, 13, 19, 29]:
        pts = []
        for row in range(1, 8):
            vertex = crown.data.vertices[row * 32 + meridian]
            ok, co, norm, _ = shell.closest_point_on_mesh(vertex.co)
            if ok:
                pts.append(tuple(crown.location + co + norm * 0.003))
        sweep("Cap panel seam", pts, 0.0047, stitch, [0.25, 0.8, 1, 1, 0.9, 0.8, 0.2])
    b(0, -0.132, z + 0.617, 0.032, 0.033, 0.015, stitch, label="Covered cap button")
    brim = b(0, 0.154, z + 0.300, 0.415, 0.369, 0.040, p, label="Cap peak")
    brim.rotation_euler.x = -0.09
    under = b(0, 0.170, z + 0.287, 0.400, 0.349, 0.030, stitch, label="Brim lining")
    under.rotation_euler.x = -0.09


for index, (name, p) in enumerate(zip(names, colors)):
    if selected_names and name not in selected_names:
        continue
    n = {13: 0, 14: 1, 15: 2}.get(index, index)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    model = empty(name)
    parent = empty("Driver")
    parent.parent = model
    face = skin if n in [0, 1, 2, 3, 4, 12] else cream if n in [9, 10] else p
    if n == 8:
        face = "87a86d"
    torso_color = (
        "4b315e"
        if index == 13
        else "363049" if index == 14 else "3368b4" if n < 2 else cream if n == 9 else p
    )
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
    z = 1.76 if n == 1 else 1.66
    profile = heart if n in [2, 3, 4, 12] else block if n in [6, 7, 10, 11] else jaw
    width = [0.445, 0.39, 0.393, 0.414, 0.40, 0.40, 0.49, 0.47, 0.38, 0.46, 0.39, 0.425, 0.39][n]
    height = [0.45, 0.51, 0.46, 0.432, 0.34, 0.45, 0.40, 0.415, 0.306, 0.45, 0.47, 0.48, 0.34][n]
    # Preserve the forehead and eye line. Shape the lower half around the mouth.
    if n in [0, 1, 2, 3, 4, 12]:
        plumber = n < 2
        chin = [0.318, 0.357, 0.290, 0.274, 0.235, 0, 0, 0, 0, 0, 0, 0, 0.235][n]
        cheek = [0.427, 0.382, 0.346, 0.369, 0.389, 0, 0, 0, 0, 0, 0, 0, 0.402][n]
        sections = [
            (-chin, 0.12, 0.32, 0.10),
            (-chin + 0.024, 0.38, 0.57, 0.09),
            (-chin + 0.070, 0.65, 0.78, 0.080),
            (-0.106, 0.87, 0.91, 0.060),
            (-0.040, 0.99, 0.98, 0.030),
            (0.025, 1, 1, 0),
            (0.105, 0.94, 0.99, -0.015),
            (0.20, 0.86, 0.91, -0.03),
            (0.30, 0.73, 0.82, -0.04),
            (0.37, 0.46, 0.60, -0.05),
        ]
        face_mesh = contour("Cheeks and jaw", (0, -0.22, z), (cheek, 0.41, 1), sections, 0.98, face)
        # Give each cheek a smooth forward swell on the same continuous surface.
        for vertex in face_mesh.data.vertices:
            x, y, h = vertex.co
            if y > 0:
                swell = math.exp(-(((abs(x) - cheek * 0.61) / 0.119) ** 2) - ((h + 0.056) / 0.074) ** 2)
                vertex.co.y += 0.044 * swell * (y / 0.41)
        b(0, -0.23, z - chin - 0.024, 0.14, 0.142, 0.125, skin)
    elif n == 8:
        # Sweep the cheeks into a tall, tapered crown. The chin rests on
        # the collar and the nose projects just beyond the brow in profile.
        turtle_profile = [
            (-1.00, 0.33, 0.44, 0.16),
            (-0.90, 0.65, 0.72, 0.12),
            (-0.66, 0.88, 0.91, 0.08),
            (-0.32, 1.00, 1.00, 0.03),
            (0.08, 0.98, 0.99, 0.00),
            (0.47, 0.89, 0.91, -0.02),
            (0.78, 0.68, 0.73, -0.05),
            (0.96, 0.39, 0.46, -0.05),
            (1.00, 0.16, 0.19, -0.05),
        ]
        face_mesh = contour("Face sculpt", (0, -0.22, 1.65), (0.38, 0.37, 0.366), turtle_profile, 0.98, face)
    else:
        low = {5: 0.76, 6: 0.79, 7: 0.76, 9: 1, 10: 0.71, 11: 0.78}[n]
        sections = [(h * low if h < 0 else h, w, dep, off) for h, w, dep, off in profile]
        face_mesh = contour("Face sculpt", (0, -0.22, z), (width, 0.41, height), sections, 0.95, face)
    for d in [-1, 1]:
        b(d * 0.36, -0.1, 1.12, 0.15, 0.2, 0.16, p)
        b(d * 0.29, 0.13, 1.07, 0.13, 0.24, 0.13, face)
        b(d * 0.24, 0.37, 1.10, 0.135, 0.14, 0.13, cream)
    if n < 2:
        b(0, -0.40, z + 0.085, 0.397 if n == 0 else 0.355, 0.284, 0.207, brown, label="Back hair")
        baker_cap(z, p)
        for d in [-1, 1]:
            b(d * (0.406 if n == 0 else 0.36), -0.15, z, 0.070, 0.102, 0.096, skin)
        contour("Nose", (0, 0.250, z + 0.014), (0.115 if n == 0 else 0.105, 0.128, 0.099), snout, 0.86, skin)
    if n in [2, 3]:
        hair = "dce8d6" if index == 15 else "f1b331" if n == 2 else "b45a2e"
        b(0, -0.45, 1.78, 0.412, 0.31, 0.42, hair)
        for d in [-1, 1]:
            b(d * 0.385, 0.04, 1.52, 0.071, 0.075, 0.071, "52cadb")
        b(0, -0.22, 2.105, 0.23, 0.22, 0.13, gold)
        for d in [-1, 0, 1]:
            b(d * 0.155, -0.19, 2.235, 0.061, 0.06, 0.11, gold)
        b(0, -0.005, 2.13, 0.049, 0.03, 0.061, "eb4d79")
    if n in [4, 12]:
        b(0, -0.24, 2.105, 0.62, 0.58, 0.415, cream if n == 4 else p)
        for j in range(5):
            t = j * 2 * pi / 5
            b(0.51 * sin(t), -0.24 + 0.48 * cos(t), 2.155, 0.147, 0.121, 0.141, "de3a40" if n == 4 else cream)
        if n == 12:
            for d in [-1, 1]:
                for j in range(3):
                    b(d * (0.46 + j * 0.069), -0.38, 1.84 - j * 0.17, 0.14, 0.14, 0.15, p)
    if n in [5, 6, 10]:
        b(0, -0.58, 1.16, 0.48, 0.29, 0.48, cream)
        b(0, -0.67, 1.16, 0.44, 0.25, 0.44, "78818b" if n == 10 else "378e48")
        if n == 6:
            for d in [-1, 1]:
                b(d * 0.40, -0.25, 2.015, 0.09, 0.10, 0.225, cream)
                b(d * 0.28, -0.79, 1.42, 0.095, 0.12, 0.13, cream)
        if n in [5, 6]:
            for j in range(3):
                b(0, -0.24 - 0.13 * j, 2.12 - j * 0.055, 0.12, 0.12, 0.14, "d9512b")
    if n in [7, 10]:
        muzzle = contour(
            "Muzzle",
            (0, 0.18, 1.56),
            (0.37, 0.34, 0.187),
            snout,
            0.85 if n in [6, 7, 10] else 0.91,
            p if n == 5 else cream if n == 10 else "ebc394",
        )
        for d in [-1, 1]:
            b(d * 0.102, 0.481, 1.64, 0.027, 0.023, 0.026, dark)
    if n == 7:
        b(0, 0.022, 1.08, 0.099, 0.076, 0.235, "db3440")
        for d in [-1, 1]:
            b(d * 0.44, -0.22, 1.72, 0.12, 0.10, 0.12, "d89d73")
    if n == 9:
        b(0, 0.142, 1.55, 0.20, 0.096, 0.13, dark)
        b(0, 0.22, 1.475, 0.123, 0.075, 0.09, "ff7993")
    if n == 11:
        face_mesh = contour("Porcelain mask", (0, 0.085, 1.69), (0.304, 0.16, 0.374), jaw, 0.97, cream)
    if n < 2:
        for d in [-1, 1]:
            b(d * 0.19, -0.04, 1.18, 0.067, 0.064, 0.16, "285291")
            b(d * 0.18, 0.002, 1.17, 0.04, 0.031, 0.04, gold, "metal")
    if n in [2, 3]:
        b(0, 0.026, 1.18, 0.069, 0.038, 0.09, gold, "metal")
        b(0, 0.062, 1.18, 0.048, 0.020, 0.062, "40bcd2", "paint")
        for d in [-1, 0, 1]:
            rod((d * 0.155, -0.19, 2.22), (d * 0.17, -0.19, 2.39), 0.066, gold, "metal", 0.009)
    if n == 6:
        for d in [-1, 1]:
            rod((d * 0.40, -0.25, 2.02), (d * 0.49, -0.29, 2.31), 0.095, cream, "satin", 0.004)
    if n == 9:
        for d in [-1, 1]:
            rod((d * 0.094, 0.22, 1.62), (d * 0.094, 0.225, 1.54), 0.036, cream, "satin", 0.003)
    if n == 10:
        for j in range(3):
            b(0, 0.022, 0.94 + j * 0.096, 0.21 - j * 0.014, 0.073, 0.036, cream)
    if n == 11:
        b(0, -0.29, 0.88, 0.427, 0.346, 0.065, "4b342d")
        box((0, 0.054, 0.884), (0.115, 0.025, 0.083), gold, "metal", 0.008)
    # Sculpt the individual face, costume and silhouette details.
    if n < 2:
        for d in [-1, 1]:
            b(d * (0.338 if n == 0 else 0.292), -0.14, z + 0.03, 0.073, 0.11, 0.13, brown)
            b(d * (0.415 if n == 0 else 0.37), -0.088, z, 0.051, 0.046, 0.064, "ed9674")
            xs = [0.004, 0.066, 0.136, 0.195, 0.256]
            sweep(
                "Swept moustache",
                [
                    (d * x, y, z + dz)
                    for x, y, dz in zip(
                        xs, [0.247, 0.240, 0.206, 0.162, 0.099], [-0.073, -0.087, -0.086, -0.066, -0.017]
                    )
                ],
                0.039 if n == 0 else 0.034,
                "694637",
                [0.73, 1.12, 1.09, 0.88, 0.10],
            )
            if n == 0:
                for x, y, dz, r in [
                    (0.075, 0.228, -0.11, 0.044),
                    (0.137, 0.202, -0.105, 0.043),
                    (0.184, 0.173, -0.084, 0.037),
                ]:
                    b(d * x, y, z + dz, r, 0.028, r * 0.65, "694637")
            sweep(
                "Sideburn",
                [
                    (d * 0.369, -0.023, z + 0.144),
                    (d * 0.389, -0.041, z + 0.064),
                    (d * 0.386, -0.047, z - 0.003),
                ],
                0.042,
                brown,
                [0.88, 1.12, 0.25],
            )

    if n in [2, 3]:
        hair = "e3ecd6" if index == 15 else "f5ba38" if n == 2 else "aa4c28"
        for d in [-1, 1]:
            hair_lock(
                "Temple curl",
                [
                    (d * 0.07, -0.1, 2.10, 0.42),
                    (d * 0.21, -0.018, 2.04, 1),
                    (d * 0.33, 0.014, 1.94, 0.93),
                    (d * 0.40, -0.013, 1.87, 0.64),
                    (d * 0.48, -0.06, 1.86, 0.019),
                ],
                0.128,
                0.098,
                hair,
            )
            hair_lock(
                "Face framing lock",
                [
                    (d * 0.28, -0.080, 1.95, 0.64),
                    (d * 0.37, -0.058, 1.84, 1),
                    (d * 0.37, -0.032, 1.71, 0.65),
                    (d * 0.34, 0.038, 1.60, 0.03),
                ],
                0.088,
                0.081,
                hair,
            )
            for k in range(2):
                hair_lock(
                    "Layered ends",
                    [
                        (d * (0.24 + 0.05 * k), -0.40, 1.94, 0.68),
                        (d * (0.31 + 0.055 * k), -0.41, 1.77, 1),
                        (d * (0.35 + 0.053 * k), -0.43, 1.58, 0.91),
                        (d * (0.41 + 0.038 * k), -0.47, 1.46 + 0.10 * k, 0.65),
                        (d * (0.48 + 0.046 * k), -0.50, 1.39 + 0.10 * k, 0.015),
                    ],
                    0.17,
                    0.15,
                    hair,
                )
            if d == 1:
                hair_lock(
                    "Forelock",
                    [
                        (-0.15, -0.03, 2.11, 0.54),
                        (-0.08, 0.035, 2.035, 1),
                        (-0.035, 0.104, 1.96, 0.90),
                        (0.028, 0.142, 1.895, 0.045),
                    ],
                    0.142,
                    0.089,
                    hair,
                )

            b(d * 0.34, -0.13, 1.24, 0.172, 0.155, 0.162, p)
        b(0, 0.193, 1.648, 0.055, 0.048, 0.055, skin)
        if n == 2:
            b(0, -0.54, 1.64, 0.31, 0.205, 0.37, hair)
        else:
            for j in range(6):
                t = j * pi / 3
                b(0.061 * cos(t), 0.069, 1.18 + 0.061 * sin(t), 0.036, 0.017, 0.037, cream)
    if n in [4, 12]:
        for d in [-1, 1]:
            b(d * 0.17, -0.007, 1.10, 0.14, 0.096, 0.20, "2968cd" if n == 4 else "ed4d88")
            rod((d * 0.08, 0.07, 0.94), (d * 0.09, 0.088, 1.24), 0.021, gold, "satin")
    eye_pad = {}
    if n == 5:
        muzzle = contour("Long snout", (0, 0.245, 1.64), (0.323, 0.305, 0.223), snout, 0.94, "52bd42")
        b(0, 0.248, 1.458, 0.312, 0.31, 0.150, cream)
        for d in [-1, 1]:
            eye_pad[d] = b(d * 0.16, 0.085, 1.927, 0.123, 0.13, 0.214, p)
            x, h = d * 0.118, 1.72
            b(x, face_point(muzzle, x, h), h, 0.021, 0.015, 0.014, "453334")
            paint_cheek(muzzle, d * 0.228, 1.63, 0.048, 0.021, "edac92")
    if n == 6:
        b(0, -0.23, 1.84, 0.436, 0.35, 0.31, "409942")
        muzzle = contour("Heavy muzzle", (0, 0.207, 1.54), (0.390, 0.345, 0.185), snout, 0.87, "f4c98a")
        for d in [-1, 1]:
            b(d * 0.34, 0.075, 1.112, 0.151, 0.105, 0.14, "2c2e32")
            for k in range(3):
                rod(
                    (d * 0.34 + 0.073 * cos(k * 2 * pi / 3), 0.163, 1.11 + 0.07 * sin(k * 2 * pi / 3)),
                    (d * 0.34 + 0.09 * cos(k * 2 * pi / 3), 0.219, 1.11 + 0.08 * sin(k * 2 * pi / 3)),
                    0.027,
                    cream,
                    "metal",
                    0.003,
                )
    if n == 7:
        for d in [-1, 1]:
            b(d * 0.38, -0.13, 1.20, 0.212, 0.22, 0.205, p)
            b(d * 0.355, 0.095, 1.09, 0.168, 0.24, 0.155, p)
            b(d * 0.24, 0.38, 1.10, 0.145, 0.146, 0.137, "dca471")
        for j in range(3):
            rod(
                (0, -0.23 - 0.075 * j, 2.065),
                (0, -0.28 - 0.11 * j, 2.204 - 0.035 * j),
                0.085,
                p,
                "satin",
                0.008,
            )
    if n == 8:
        # A short horn-colored beak and flush, widely spaced eyes give Shelby
        # a turtle profile. The shell sits up over the seat in chase view.
        muzzle = contour("Muzzle", (0, 0.047, 1.526), (0.276, 0.189, 0.145), snout, 0.93, "d3b775")
        for v in muzzle.data.vertices:
            # Turtles have a single keratin edge with a slight central hook.
            front = max(0.0, v.co.y / 0.189)
            hook = math.exp(-((v.co.x / 0.105) ** 2)) * front**2
            v.co.y += 0.032 * hook
            v.co.z -= 0.019 * hook
        b(0, -0.22, 1.27, 0.215, 0.20, 0.137, face, label="Turtle neck")
        bpy.context.view_layer.update()
        shell_head = face_mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
        for side in (-1, 1):
            stripe = []
            for y, h in [(0.030, 1.684), (-0.08, 1.66), (-0.24, 1.636), (-0.40, 1.65), (-0.49, 1.68)]:
                origin = shell_head.matrix_world.inverted() @ Vector((side, y, h))
                hit, point, normal, _ = shell_head.ray_cast(origin, Vector((-side, 0, 0)))
                if hit:
                    stripe.append(tuple(shell_head.matrix_world @ (point + normal * 0.005)))
            sweep("Temple stripe", stripe, 0.013, "d3b775", [0.2, 1, 1, 0.75, 0.1])
            # A cluster of darker olive scales above each cheek stripe.
            for y, h, radius in [(-0.08, 1.767, 0.036), (-0.165, 1.813, 0.026), (-0.194, 1.729, 0.043)]:
                origin = shell_head.matrix_world.inverted() @ Vector((side, y, h))
                hit, point, normal, _ = shell_head.ray_cast(origin, Vector((-side, 0, 0)))
                if hit:
                    pos = shell_head.matrix_world @ point
                    scale = b(*pos, radius, radius * 0.82, 0.007, "50734e", label="Temple scale")
                    scale.rotation_euler = normal.to_track_quat("Z", "Y").to_euler()
        b(0, 0.033, 1.433, 0.236, 0.17, 0.087, "e4cf9e", label="Lower beak")
        for d in (-1, 1):
            x, h = d * 0.065, 1.585
            b(x, face_point(muzzle, x, h), h, 0.018, 0.015, 0.012, "453334")
        b(0, -0.58, 1.28, 0.566, 0.34, 0.54, "d7c596", label="Carapace rim")
        b(0, -0.67, 1.28, 0.54, 0.32, 0.515, "50734e", label="Carapace dome")

        # Project each scute joint onto the dome so it follows its curvature.
        def shell_point(x, z):
            depth = math.sqrt(max(0, 1 - x * x - z * z))
            return (0.54 * x, -0.67 - 0.32 * depth - 0.005, 1.28 + 0.515 * z)

        corners = [(0.47 * cos(pi * j / 3), 0.54 * sin(pi * j / 3)) for j in range(6)]
        for j, (x, z0) in enumerate(corners):
            x1, z1 = corners[(j + 1) % 6]
            for end_x, end_z in [(x1, z1), (0.98 * cos(pi * j / 3), 0.98 * sin(pi * j / 3))]:
                pts = [shell_point(x + (end_x - x) * t / 4, z0 + (end_z - z0) * t / 4) for t in range(5)]
                sweep("Carapace scute seam", pts, 0.019, "b2af7e", [0.9, 1, 1, 1, 0.9])
        for h, w in [(0.90, 0.19), (1.012, 0.22), (1.12, 0.19)]:
            b(0, 0.035, h, w, 0.055, 0.071, "d3b775", label="Belly shield")

    if n == 9:
        # A floating ghost is a single round body with stubby arms and a curled tail.
        for obj in list(parent.children):
            bpy.data.objects.remove(obj, do_unlink=True)
        face_mesh = contour(
            "Ghost cowl",
            (0, -0.21, 1.52),
            (0.551, 0.50, 0.57),
            [
                (-1, 0.15, 0.29, -0.34),
                (-0.86, 0.54, 0.65, -0.16),
                (-0.53, 0.88, 0.89, -0.09),
                (-0.15, 1, 1, 0),
                (0.22, 0.92, 0.96, 0),
                (0.58, 0.76, 0.81, -0.04),
                (0.87, 0.54, 0.63, -0.10),
                (1, 0.24, 0.31, -0.15),
            ],
            0.86,
            "fff8ee",
        )
        b(0, -0.63, 1.36, 0.31, 0.34, 0.22, "fff8ee")
        rod((0, -0.82, 1.36), (0, -1.00, 1.59), 0.15, "fff8ee", "satin", 0.004)
        for d in [-1, 1]:
            arm = b(d * 0.48, -0.02, 1.45, 0.24, 0.15, 0.119, "fff8ee")
            arm.rotation_euler.y = -d * 0.39
    if n == 11:
        for d in [-1, 1]:
            b(d * 0.398, -0.17, 1.73, 0.058, 0.066, 0.06, "956d52")
    for d in [-1, 1]:
        surface = eye_pad.get(d, face_mesh)
        eye_x = d * (0.15 if n != 11 else 0.117)
        eye_z = {
            4: z + 0.025,
            12: z + 0.025,
            5: 1.975,
            6: 1.875,
            7: 1.862,
            8: 1.945,
            9: 1.65,
            10: 1.849,
            11: 1.775,
        }.get(n, z + 0.093)
        closed = n in [0, 9] or (n in [3, 7] and d == -1)
        if n in (5, 6, 7, 8):
            eye_x = d * {5: 0.155, 6: 0.165, 7: 0.165, 8: 0.190}[n]
            eye_z = {5: 1.978, 6: 1.872, 7: 1.853, 8: 1.728}[n]
            y = face_point(surface, eye_x, eye_z)
            radius = 0.072 if n == 5 else 0.061
            tilt = -d * (0.53 if n == 8 else 0.29)
            rim = b(eye_x, y + 0.008, eye_z, radius, 0.029, radius * 1.20, cream, label="Eye rim")
            rim.rotation_euler.z = tilt
            iris = b(
                eye_x - d * 0.004,
                y + 0.031,
                eye_z,
                radius * 0.71,
                0.029,
                radius * 0.98,
                "453334",
                label="Iris_L" if d < 0 else "Iris_R",
            )
            iris.rotation_euler.z = tilt
            b(eye_x - 0.015, y + 0.057, eye_z + 0.027, 0.014, 0.008, 0.015, "fff5de", label="Catchlight")
            if n in (6, 7):
                # Outer ends lift. Banana raises one brow higher for a cocky grin.
                lift = 0.035 if n == 7 and d < 0 else 0
                ink(
                    surface,
                    "Brow ridge",
                    eye_x,
                    eye_z,
                    [
                        (d * -0.076, 0.042 + lift),
                        (d * -0.039, 0.069 + lift),
                        (d * 0.022, 0.102 + lift * 0.5),
                        (d * 0.092, 0.096),
                    ],
                    0.033,
                    "a34935" if n == 6 else "533428",
                )
        else:
            sweet_eye(surface, d, eye_x, eye_z, closed)
        if n in [0, 1, 2, 3, 4, 9, 11, 12]:
            blush_z = {9: 1.51, 11: 1.65}.get(n, z - 0.033)
            blush_x = 0.244 if n != 11 else 0.184
            paint_cheek(
                face_mesh,
                d * blush_x,
                blush_z,
                0.046 if n != 9 else 0.067,
                0.019 if n != 9 else 0.028,
                "f1aaa2" if n in [9, 11] else "edac92",
            )
    if n in [0, 1, 2, 3, 4, 9, 11, 12]:
        mouth_z = {0: z - 0.155, 1: z - 0.155, 2: 1.576, 3: 1.576, 4: 1.585, 9: 1.49, 11: 1.594, 12: 1.585}[n]
        span = 0.105 if n in [0, 1, 9] else 0.071
        ink(
            face_mesh,
            "Upturned smile",
            0,
            mouth_z,
            [(-span, 0.014), (-span * 0.58, -0.01), (0, -0.023), (span * 0.58, -0.008), (span, 0.019)],
            0.014,
            "9a5551" if n not in [9, 11] else "86585b",
        )
    if n in [5, 6, 7, 8, 10]:
        h = {5: 1.55, 6: 1.47, 7: 1.49, 8: 1.494, 10: 1.52}[n]
        smile = [(-0.17, 0.025), (-0.10, -0.005), (0, -0.014), (0.11, -0.003), (0.17, 0.030)]
        if n == 7:
            smile = [(-0.20, 0.006), (-0.10, -0.009), (0, -0.015), (0.12, 0.005), (0.215, 0.064)]
        elif n == 5:
            smile = [(-0.18, 0.040), (-0.10, 0.001), (0, -0.022), (0.10, 0.001), (0.18, 0.040)]
        ink(
            muzzle,
            "Little grin",
            0,
            h,
            smile,
            0.013,
            "88624b",
        )
    if n == 6:
        for d in (-1, 1):
            x, h = d * 0.165, 1.494
            y = face_point(muzzle, x, h)
            hair_lock(
                "Little tusk",
                [
                    (x, y, h - 0.013, 0.55),
                    (x + d * 0.009, y + 0.014, h + 0.002, 1),
                    (x + d * 0.017, y + 0.021, h + 0.034, 0.68),
                    (x + d * 0.022, y + 0.015, h + 0.056, 0.08),
                ],
                0.025,
                0.020,
                cream,
            )
            nx, nz = d * 0.095, 1.595
            b(nx, face_point(muzzle, nx, nz), nz, 0.024, 0.015, 0.017, "453334", label="Nostril")
    if n != 9:
        for d in [-1, 1]:
            glove = "dca471" if n == 7 else cream
            cuff = b(d * 0.264, 0.26, 1.085, 0.137, 0.075, 0.125, glove, label="Turned cuff")
            thumb = b(d * 0.172, 0.39, 1.128, 0.070, 0.081, 0.059, glove, label="Gripping thumb")
            thumb.rotation_euler.y = -d * 0.39
            for j in range(2):
                sweep(
                    "Glove seam",
                    [
                        (d * (0.277 + j * 0.031), 0.437, 1.193 - j * 0.011),
                        (d * (0.283 + j * 0.029), 0.464, 1.165 - j * 0.01),
                        (d * (0.280 + j * 0.027), 0.477, 1.136 - j * 0.01),
                    ],
                    0.005,
                    "946b50" if n == 7 else "d6cbb9",
                    [0.18, 0.8, 0.18],
                )
    # Costume details are large enough to read from the chase camera.
    if n < 2:
        bib = "574269" if index == 13 else "383346" if index == 14 else "305792"
        pocket = contour("Bib pocket", (0, 0.045, 1.029), (0.129, 0.025, 0.110), block, 0.75, bib)
        sweep(
            "Pocket binding",
            [(-0.112, 0.064, 1.08), (0, 0.082, 1.066), (0.112, 0.064, 1.08)],
            0.009,
            gold,
            [0.6, 1, 0.6],
        )
        for d in [-1, 1]:
            sweep(
                "Back braces",
                [
                    (d * 0.17, -0.42, 1.31),
                    (d * 0.17, -0.49, 1.18),
                    (d * 0.11, -0.55, 1.01),
                    (d * 0.08, -0.565, 0.90),
                ],
                0.033,
                bib,
                [0.8, 1, 1, 0.7],
            )
    if n in [2, 3]:
        for d in [-1, 1]:
            sweep(
                "Bolero piping",
                [
                    (d * 0.06, 0.048, 1.20),
                    (d * 0.19, 0.017, 1.25),
                    (d * 0.29, -0.07, 1.27),
                    (d * 0.31, -0.20, 1.26),
                ],
                0.016,
                cream,
                [0.5, 1, 1, 0.45],
            )
    if n in [4, 12]:
        for d in [-1, 1]:
            sweep(
                "Vest hem",
                [(d * 0.08, 0.079, 0.96), (d * 0.17, 0.092, 0.952), (d * 0.27, 0.057, 0.984)],
                0.014,
                gold,
                [0.5, 1, 0.5],
            )
        ring((0, -0.24, 2.015), 0.525, 0.017, (0, 0, 0), gold, "satin")
    if n in [5, 6, 10]:
        # Raised shell scutes sit against the curved shell, with a silhouette visible above the seat.
        shellcolor = {5: "51975b", 6: "285d48", 8: "48914e", 10: "72838c"}[n]
        for cx, cz, w, h in [
            (0, 1.19, 0.205, 0.235),
            (-0.265, 1.16, 0.125, 0.185),
            (0.265, 1.16, 0.125, 0.185),
            (0, 1.46, 0.150, 0.092),
            (0, 0.92, 0.153, 0.094),
        ]:
            depth = math.sqrt(max(0.1, 1 - (cx / 0.44) ** 2 - ((cz - 1.16) / 0.44) ** 2))
            plate = contour(
                "Carapace plate", (cx, -0.66 - 0.235 * depth, cz), (w, 0.048, h), block, 0.69, shellcolor
            )
            plate.rotation_euler.z = -cx * 1.35
            if n == 6:
                rod(
                    (cx, -0.67 - 0.235 * depth, cz),
                    (cx * 1.10, -0.76 - 0.275 * depth, cz + 0.073),
                    0.060,
                    cream,
                    "satin",
                    0.008,
                ).name = "Carapace stud"
    if n == 6:
        for d in [-1, 1]:
            for j in range(3):
                hair_lock(
                    "Mane quill",
                    [
                        (d * (0.12 + 0.065 * j), -0.32, 2.09 - 0.055 * j, 0.42),
                        (d * (0.19 + 0.064 * j), -0.45, 2.15 - 0.065 * j, 1),
                        (d * (0.27 + 0.062 * j), -0.60, 2.10 - 0.068 * j, 0.78),
                        (d * (0.32 + 0.058 * j), -0.73, 2.04 - 0.074 * j, 0.02),
                    ],
                    0.092,
                    0.09,
                    "c75232",
                )
            ring((d * 0.41, -0.252, 2.075), 0.076, 0.016, (0, 0, 0), gold, "metal")
    if n == 7:
        for d in [-1, 1]:
            hair_lock(
                "Shoulder ruff",
                [(d * 0.35, -0.20, 1.30, 0.55), (d * 0.45, -0.24, 1.24, 1), (d * 0.50, -0.31, 1.11, 0.02)],
                0.118,
                0.10,
                "683c29",
            )
    if n == 9:
        for d in [-1, 1]:
            sweep(
                "Sheet fold",
                [(d * 0.27, -0.56, 1.53), (d * 0.31, -0.57, 1.38), (d * 0.26, -0.57, 1.21)],
                0.023,
                "e6dfd9",
                [0.15, 1, 0.1],
            )
            sweep(
                "Float sleeve",
                [(d * 0.44, 0.04, 1.41), (d * 0.35, 0.22, 1.28), (d * 0.23, 0.37, 1.13)],
                0.09,
                "fff8ee",
                [1, 0.83, 0.64],
            )
    if n == 11:
        for d in [-1, 1]:
            sweep(
                "Hood binding",
                [(d * 0.28, -0.43, 1.93), (d * 0.33, -0.47, 1.72), (d * 0.24, -0.51, 1.46)],
                0.016,
                "8d3241",
                [0.2, 1, 0.4],
            )
    if index == 13:
        for d in [-1, 1]:
            # Brass aviator goggles resting above the peak, with smoked lenses.
            b(d * 0.135, 0.168, z + 0.39, 0.122, 0.049, 0.085, "b69453", "metal", label="Goggle rim")
            b(d * 0.135, 0.201, z + 0.39, 0.099, 0.036, 0.065, "364757", "paint", label="Goggle glass")
            sweep(
                "Handlebar curl",
                [
                    (d * 0.16, 0.174, z - 0.073),
                    (d * 0.233, 0.146, z - 0.06),
                    (d * 0.28, 0.10, z + 0.005),
                    (d * 0.25, 0.098, z + 0.047),
                ],
                0.033,
                "694637",
                [0.8, 1, 0.69, 0.12],
            )
    if index == 14:
        scarf = "b5c77e"
        for d in [-1, 1]:
            hair_lock(
                "Scarf tail",
                [
                    (d * 0.035, -0.43, 1.30, 0.46),
                    (d * 0.092, -0.57, 1.26, 1),
                    (d * 0.15, -0.64, 1.12, 0.72),
                    (d * 0.20, -0.66, 1.05, 0.06),
                ],
                0.076,
                0.033,
                scarf,
            )
        sweep(
            "Scarf collar",
            [
                (-0.23, -0.17, 1.29),
                (-0.16, -0.007, 1.28),
                (0, 0.035, 1.24),
                (0.16, -0.007, 1.28),
                (0.23, -0.17, 1.29),
            ],
            0.049,
            scarf,
            [0.8, 1, 1, 1, 0.8],
        )
    if index == 15:
        for j in range(3):
            hair_lock(
                "Comet sweep",
                [
                    (-0.30 + 0.09 * j, -0.10, 2.04, 0.49),
                    (-0.18 + 0.09 * j, 0.04, 2.09, 1),
                    (0.02 + 0.09 * j, 0.08, 2.02, 0.92),
                    (0.19 + 0.08 * j, 0.10, 1.89, 0.55),
                    (0.24 + 0.06 * j, 0.09, 1.86, 0.02),
                ],
                0.103,
                0.065,
                "e3ecd6",
            )
        for d in [-1, 1]:
            hair_lock(
                "Cape panel",
                [
                    (d * 0.13, -0.45, 1.29, 0.49),
                    (d * 0.22, -0.54, 1.20, 1),
                    (d * 0.25, -0.64, 1.04, 1),
                    (d * 0.31, -0.64, 0.88, 0.15),
                ],
                0.155,
                0.055,
                "408f98",
            )

    # Mushroom racers sit low; heavyweights lean forward and fill the cockpit.
    if n in [0, 1, 2, 3]:
        # Expand the eye/forehead interval from the nose bridge, retaining the seat contact.
        stretch = [1.13, 1.19, 1.12, 1.10][n]
        for part in parent.children:
            if part.location.z > 1.30:
                part.location.z = z + (part.location.z - z) * stretch
                part.scale.z *= stretch
        # Set the shortened face down into its collar while keeping the hands on the rim.
        for part in parent.children:
            if part.location.z > 1.30:
                part.location.z -= [0.045, 0.085, 0.028, 0.026][n]

    if n != 9:
        pivot = Vector((0, -0.22, 1.37))
        degrees = [
            (-2, 4, 7),
            (-1, -3, -4),
            (2, -3, 6),
            (0, 4, 4),
            (1, 2, -4),
            (-2, 4, 4),
            (-3, 2, 6),
            (-2, -3, 5),
            (4, -2, 4),
            (0, 0, 0),
            (1, 3, -5),
            (0, -4, 6),
            (-1, 4, 4),
        ][n]
        rot = Euler(tuple(math.radians(v) for v in degrees)).to_matrix()
        for part in list(parent.children):
            if part.location.z <= 1.34 or part.name.startswith("Carapace"):
                continue
            part.location = pivot + rot @ (part.location - pivot)
            part.rotation_euler = (rot @ part.rotation_euler.to_matrix()).to_euler()
    # Fit each sculpt to the game's common grip points and seat.
    if n != 9:
        for side in (-1, 1):
            b(side * 0.18, 0.12, 0.57, 0.14, 0.29, 0.14, torso_color, label="Trouser leg")
            boot = b(side * 0.18, 0.55, 0.53, 0.139, 0.23, 0.105, "584337", label="Driving boot")
            boot.rotation_euler.x = -0.14
    bpy.context.view_layer.update()

    parts = list(parent.children)
    head_parts = [o for o in parts if (o.location.z > 1.34 or n == 9) and not o.name.startswith("Carapace")]
    peak = max((obj.matrix_world @ Vector(corner)).z for obj in head_parts for corner in obj.bound_box)
    # The body has to reach a fixed wheel. Seat the face separately using
    # one scale for its jaw, forehead, muzzle and accessories in all axes.
    heavy = n in (6, 7) or index == 13
    small = n in (4, 12)
    height_target = 1.30 if heavy or small or n == 1 else 1.25
    shoulder_width = 0.78 if heavy else 0.63 if n == 1 or small else 0.71
    body_height = 0.75 if heavy else 0.66 if small else 0.72
    grip = Vector((0, 0.37, 1.10))
    hand_target = Vector((0, 0.50, 0.46))
    body_fit = (
        Matrix.Translation(hand_target)
        @ Matrix.Diagonal((shoulder_width, 0.86, body_height, 1))
        @ Matrix.Translation(-grip)
    )
    neck = Vector((0, -0.22, 1.37))
    anchor = grip if n == 9 else neck
    attachment = body_fit @ anchor
    if n == 8:
        # Recess the animated pivot into the shell opening.
        attachment += Vector((0, -0.025, -0.045))
        height_target = 1.20
    face_scale = (height_target - attachment.z) / (peak - anchor.z)
    head_fit = Matrix.Translation(attachment) @ Matrix.Scale(face_scale, 4) @ Matrix.Translation(-anchor)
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

    head = pivot("Head", head_fit @ neck, racer)
    groups = {racer: [], head: []}
    eyes = {}
    for side in ["L", "R"]:
        iris = next(obj for obj in parts if obj.name.startswith("Iris_" + side))
        center = iris.matrix_world @ (sum((Vector(pt) for pt in iris.bound_box), Vector()) / 8)
        eye = pivot("Eye_" + side, center, head)
        groups[eye] = [iris]
        eyes[side] = eye
    for obj in parts:
        if obj.name.startswith("Iris_"):
            continue
        if obj.name.startswith(("Catchlight", "Eye rim")):
            root = eyes["L" if obj.location.x < 0 else "R"]
        elif obj.name.startswith(("Scarf tail", "Cape panel", "Mane quill", "Layered ends")):
            root = pivot(
                "Wob_" + obj.name.replace(" ", "_").replace(".", "_"),
                obj.matrix_world.translation,
                head if obj in head_parts else racer,
            )
            groups[root] = []
        else:
            root = head if obj in head_parts else racer
        groups[root].append(obj)
    # Apply sculpt modifiers before deciding the shared triangle budget.
    for obj in parts:
        bpy.context.view_layer.objects.active = obj
        obj.data.calc_loop_triangles()
    triangles = sum(len(obj.data.loop_triangles) for obj in parts)
    ratio = min(1.0, 19300 / triangles)
    for obj in parts:
        if len(obj.data.loop_triangles) > 60:
            dec = obj.modifiers.new("Racing mesh", "DECIMATE")
            dec.ratio = ratio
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
                    if color in ["453334", "4a3534", "fff5de"]
                    else (
                        "hair"
                        if color in [brown, "694637", "a34935", "533428", "c75232", "f5ba38", "e3ecd6", "aa4c28"]
                        else "mouth" if color in ["86585b", "9a5551", "88624b"] else "fabric"
                    )
                )
            )
            m.name = prefix + "_" + color
    if n in (5, 6, 7, 8, 10):
        for obj in parts:
            if obj in head_parts and obj.name.startswith(
                ("Face sculpt", "Muzzle", "Long snout", "Heavy muzzle")
            ):
                original = obj.data.materials[0]
                prefix = "skin_fur" if n == 7 else "skin"
                key = prefix + "_" + original.name.rsplit("_", 1)[1]
                if key not in bpy.data.materials:
                    surface = original.copy()
                    surface.name = key
                obj.data.materials[0] = bpy.data.materials[key]
    # Reuse close swatches for seams, piping and trim. Keep the eyes, blush and
    # smile independent so small facial details retain their intended contrast.
    counts = {}
    for obj in parts:
        material = obj.data.materials[0]
        counts[material] = counts.get(material, 0) + len(obj.data.polygons)

    def swatch(material):
        color = material.name.rsplit("_", 1)[-1]
        return tuple(int(color[i : i + 2], 16) / 255 for i in (0, 2, 4))

    def visual_distance(first, second):
        a, b = swatch(first), swatch(second)
        hue = sum(w * (x - y) ** 2 for w, x, y in zip((0.30, 0.52, 0.18), a, b))
        return hue + (0.08 if first.name.split("_")[0] != second.name.split("_")[0] else 0)

    while len(counts) > 11:
        candidates = [
            m
            for m in counts
            if not m.name.startswith(("eye_", "mouth_", "metal_"))
            and not m.name.startswith("skin_")
            and m.name not in {"hair_694637", "hair_a34935", "hair_533428"}
        ]
        pairs = [
            (visual_distance(m, other) * counts[m] ** 0.55, m.name, other.name, m, other)
            for m in candidates
            for other in counts
            if other != m and not other.name.startswith(("eye_", "mouth_"))
        ]
        _, _, _, discard, keep = min(pairs, key=lambda pair: pair[:3])
        for obj in parts:
            if obj.data.materials[0] == discard:
                obj.data.materials[0] = keep
        counts[keep] += counts.pop(discard)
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
        if root.name.startswith(("Eye_", "Wob_")):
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
        filepath=str(out / (name.lower() + ".glb")),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_texcoords=False,
    )
