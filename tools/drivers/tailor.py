"""Build the eight original Encore designs with jointed racing suits.
From the project root: blender -b --python-exit-code 1 -P tools/drivers/tailor.py
Optionally append -- Juke Vela to export a subset. Dimensions in metres after fitting.
"""

import math
import sys
from pathlib import Path
from math import sin, cos, pi, tau

import bpy
from mathutils import Matrix, Vector

selected_names = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else set()
names = "Juke Vela Brick Riva Sorrel Pella Marlo Cedar".split()
colors = "f47929 6ac6ba 7146a9 4c87cb 279c95 c5344c efaa27 2e9261".split()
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
        blend = 0.365 if kind != "metal" else 0.22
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


def moon_moth():
    navy, tide, aqua, sun = "25385d", "377491", "79e2d6", "ffc04b"
    mask = contour("Face sculpt", (0, -0.183, 1.704), (0.417, 0.383, 0.374), snout, 0.94, cream)
    b(0, -0.318, 1.754, 0.462, 0.416, 0.433, navy, label="Midnight hood")
    b(0, -0.255, 1.29, 0.245, 0.21, 0.16, cream, label="Fluffy collar")
    for d in [-1, 1]:
        for j in [0, 1, 2]:
            b(d * (0.047 + j * 0.101), -0.056 - j * 0.052, 1.307, 0.122, 0.116, 0.096, cream, label="Collar")
        x, z = d * 0.155, 1.729
        y = face_point(mask, x, z)
        b(
            x, y + 0.006, z, 0.052, 0.028, 0.076, "253647", label="Iris_L" if d < 0 else "Iris_R"
        ).rotation_euler.z = (-d * 0.33)
        b(x - 0.013, y + 0.031, z + 0.024, 0.014, 0.008, 0.016, "fff5de", label="Catchlight")
        paint_cheek(mask, d * 0.248, 1.646, 0.051, 0.024, "ed9674")
        sweep(
            "Feeler",
            [
                (d * 0.12, -0.23, 2.111),
                (d * 0.165, -0.20, 2.223),
                (d * 0.245, -0.18, 2.275),
                (d * 0.317, -0.16, 2.267),
            ],
            0.019,
            navy,
            [1, 1, 0.95, 0.78],
        )
        b(d * 0.319, -0.16, 2.269, 0.055, 0.053, 0.061, sun, label="Moon tip")
        # Forward and reverse markings on both upper and lower wings.
        for upper in [True, False]:
            x, z = (0.48, 1.377) if upper else (0.44, 1.033)
            angle = d * (0.77 if upper else 2.10)
            a, h = (0.216, 0.413) if upper else (0.17, 0.302)
            for k, c in enumerate([navy, tide if upper else aqua]):
                wing = b(
                    x * d,
                    -0.614,
                    z,
                    a - k * 0.035,
                    0.077 + 0.012 * k,
                    h - k * 0.048,
                    c,
                    label="Carapace wing",
                )
                wing.rotation_euler.y = angle
            for side in [-1, 1]:
                x1, z1 = (0.615, 1.516) if upper else (0.521, 0.99)
                for k, col in enumerate([navy, sun if upper else tide]):
                    rad = (0.094 if upper else 0.070) - k * 0.032
                    b(
                        d * x1,
                        -0.614 + side * (0.079 + k * 0.009),
                        z1,
                        rad,
                        0.012,
                        rad,
                        col,
                        label="Carapace spot",
                    )
        b(d * 0.118, 0.057, 2.018, 0.08, 0.037, 0.098, navy, label="Hood scallop")
    b(0, 0.065, 2.04, 0.108, 0.036, 0.085, navy, label="Moon patch")
    b(0, 0.099, 2.048, 0.063, 0.018, 0.063, sun, label="Crescent")
    b(0.023, 0.116, 2.058, 0.050, 0.013, 0.051, navy, label="Moon shadow")
    b(0, 0.06, 1.265, 0.063, 0.037, 0.078, sun, label="Clasp")
    ink(
        mask,
        "Smile",
        0,
        1.615,
        [(-0.082, 0.019), (-0.047, -0.009), (0, -0.014), (0.05, -0.008), (0.081, 0.021)],
        0.012,
        "453334",
    )
    return mask


def flight_goggles(h, depth, r, trim):
    for d in (-1, 1):
        x = d * r * 1.12
        for layer, radius, col in [(0, r, trim), (0.023, r * 0.8, "26455b")]:
            f = b(x, depth + layer, h, radius, 0.034, radius * 0.86, col, label="Flight lens")
            f.rotation_euler.z = -d * 0.29
        b(
            x - 0.024, depth + 0.052, h + 0.027, r * 0.34, 0.008, r * 0.105, cream, label="Lens glint"
        ).rotation_euler.y = -0.53
    rod((-0.048, depth, h), (0.048, depth, h), 0.021, trim, "satin")


def original_driver(i, suit):
    # The returning drivers use the same seat, sculpt profiles, material budget
    # and animation hierarchy as the Sunday Cup. All measurements precede fitting.
    if i == 1:
        return moon_moth()
    human = i in (0, 5)
    fur = [skin, "f4c98a", "884632", "f58aa7", "ce592f", "ae6044", "87523d", "bf6a34"][i]
    contrast = ["263548", "573e86", "482f33", "c23261", "245865", "22344e", "277e84", "185849"][i]
    trim = [cream, "f2d379", "ffbd41", "ffe5cd", cream, cream, "7bdfd0", "f7c250"][i]
    w = [0.403, 0.398, 0.50, 0.417, 0.456, 0.409, 0.415, 0.463][i]
    h = [0.398, 0.413, 0.446, 0.352, 0.397, 0.408, 0.415, 0.424][i]
    base = 1.685
    sections = jaw if human else block if i == 2 else snout if i in (3, 6, 4, 7) else jaw
    if human:
        sections = [
            (-0.893, 0.24, 0.38, 0.13),
            (-0.831, 0.54, 0.68, 0.105),
            (-0.603, 0.80, 0.89, 0.07),
            (-0.323, 0.955, 0.982, 0.04),
        ] + jaw[4:]
    face = contour("Face sculpt", (0, -0.210, base), (w, 0.395, h), sections, 0.98, fur)
    b(0, -0.24, 1.288, 0.219, 0.199, 0.207, fur, label="Neck")
    if i in (3, 4, 7):
        b(0, -0.223, 1.338, 0.288, 0.259, 0.073, contrast, label="Rolled collar")
    # Pieced racing jackets, cuff bands and split collars.
    for d in [-1, 1]:
        sweep(
            "Jacket stripe",
            [(0.303 * d, -0.20, 1.24), (0.28 * d, -0.016, 1.18), (0.206 * d, 0.016, 1.012)],
            0.031,
            trim,
            [0.7, 1, 0.5],
        )
    ring((0, -0.24, 1.27), 0.222, 0.062, (0, 0, 0), contrast, "satin")
    b(0, -0.046, 1.247, 0.12, 0.053, 0.07, trim, label="Scarf knot")
    hair_lock(
        "Scarf tail",
        [
            (0.10, -0.42, 1.28, 0.5),
            (0.25, -0.56, 1.17, 1),
            (0.40, -0.63, 1.11, 0.84),
            (0.47, -0.66, 1.04, 0.03),
        ],
        0.08,
        0.046,
        contrast,
    )
    # Position all ink against the evaluated surface to keep the expression
    # attached even at the temples. Whites, irises and highlights blink together.
    for d in [-1, 1]:
        x = d * w * (0.365 if human else 0.41)
        z = base + (0.028 if human else 0.054)
        y = face_point(face, x, z)
        if i == 3 and d < 0:
            wink(face, d, x, z)
        else:
            rx = 0.034 if human else 0.044
            if not human and i != 3:
                b(x, y + 0.001, z, rx * 1.42, 0.019, 0.081, "fff5de", label="Eye rim").rotation_euler.z = (
                    -d * 0.36
                )
            pupil = b(
                x,
                y + 0.016,
                z,
                rx,
                0.023,
                0.056 if human else 0.064,
                "453334",
                label="Iris_L" if d < 0 else "Iris_R",
            )
            pupil.rotation_euler.z = -d * 0.36
            b(x - 0.009, y + 0.036, z + 0.020, 0.010, 0.006, 0.012, "fff5de", label="Catchlight")
        if i != 3:
            tilt = 0.026 if i == 2 else -0.011
            ink(
                face,
                "Brow",
                x,
                z + 0.100,
                [(-0.060 * d, -tilt), (-0.025 * d, 0.009), (0.022 * d, 0.014), (0.063 * d, tilt)],
                0.018 if i == 2 else 0.011,
                "4a3534",
            )
        if human or i == 3:
            paint_cheek(face, d * w * 0.59, base - 0.058, 0.047, 0.023, "ed9674" if i != 3 else contrast)
        if human:
            b(d * (w - 0.013), -0.162, base - 0.03, 0.071, 0.072, 0.102, fur, label="Ear")
    if human or i == 3:
        if human:
            b(0, 0.181, base - 0.046, 0.053, 0.042, 0.046, fur, label="Nose")
        ink(
            face,
            "Smile",
            0,
            base - 0.132,
            [(-0.104, 0.029), (-0.05, 0.002), (0, -0.005), (0.057, 0.003), (0.107, 0.041)],
            0.013,
            "86585b",
        )
    else:
        muzzle = contour(
            "Muzzle",
            (0, 0.137, 1.575),
            (0.312 if i == 2 else 0.214, 0.184, 0.154 if i == 2 else 0.136),
            snout,
            0.91,
            "ebc394" if i == 2 else cream,
        )
        if i == 2:
            for d in [-1, 1]:
                b(d * 0.097, 0.308, 1.597, 0.03, 0.015, 0.024, "4a3534", label="Nostril")
        else:
            b(0, 0.312, 1.621, 0.071, 0.042, 0.044, "453334", label="Nose")
        ink(
            muzzle,
            "Smile",
            0,
            1.534,
            [(-0.125, 0.025), (-0.072, 0.003), (0, -0.009), (0.074, 0.004), (0.13, 0.037)],
            0.011,
            "4a3534",
        )
    if human:
        hair = "533428" if i == 0 else "402b30"
        b(0, -0.374, 1.77, w * 1.08, 0.341, 0.402, hair, label="Back hair")
        for d in [-1, 1]:
            hair_lock(
                "Temple curl",
                [
                    (d * 0.218, -0.05, 1.983, 0.65),
                    (d * 0.315, -0.036, 1.901, 1),
                    (d * 0.356, -0.082, 1.744, 0.86),
                    (d * 0.35, -0.108, 1.607, 0.01),
                ],
                0.08,
                0.076,
                hair,
            )
        for j in range(3):
            x = -0.215 + 0.155 * j
            hair_lock(
                "Swept fringe",
                [
                    (x + 0.06, -0.043, 2.034, 0.4),
                    (x + 0.09, 0.081, 1.982, 1),
                    (x + 0.027, 0.139, 1.912, 0.77),
                    (x - 0.065, 0.156, 1.836 + j * 0.022, 0.01),
                ],
                0.12,
                0.054,
                hair,
            )
    if i == 0:
        contour(
            "Aviator cap",
            (0, -0.226, 1.955),
            (0.445, 0.444, 0.328),
            [
                (-0.2, 0.9, 0.9, 0),
                (-0.19, 1, 1, 0),
                (0.24, 1, 1, 0),
                (0.69, 0.8, 0.81, 0),
                (0.96, 0.45, 0.47, 0),
                (1, 0.11, 0.14, 0),
            ],
            1,
            suit,
        )
        ring((0, -0.226, 1.971), 0.434, 0.034, (0, 0, 0), contrast, "satin")
        flight_goggles(2.013, 0.184, 0.138, cream)
        for d in [-1, 1]:
            b(d * 0.394, -0.18, 1.697, 0.071, 0.139, 0.159, contrast, label="Ear cup")
            b(d * 0.445, -0.18, 1.697, 0.042, 0.093, 0.11, suit)
    elif i == 5:
        for d in [-1, 1]:
            for j in range(4):
                b(
                    d * (0.354 + 0.039 * sin(j * 2)),
                    -0.112 - j * 0.038,
                    1.631 - j * 0.067,
                    0.082,
                    0.079,
                    0.084,
                    hair if j < 3 else suit,
                    label="Braid",
                )
        contour(
            "Knit hat",
            (0, -0.207, 1.957),
            (0.445, 0.449, 0.339),
            [
                (-0.13, 0.89, 0.89, 0),
                (0.12, 1, 1, 0),
                (0.56, 0.89, 0.90, -0.04),
                (0.85, 0.62, 0.62, -0.1),
                (1, 0.22, 0.24, -0.16),
            ],
            1,
            suit,
        )
        ring((0, -0.207, 1.965), 0.411, 0.065, (0, 0, 0), cream, "satin")
        ring((0, -0.224, 2.098), 0.393, 0.024, (0, 0, 0), cream, "satin")
        b(0, -0.255, 2.308, 0.104, 0.102, 0.109, cream, label="Wool pom")
    elif i == 3:
        for d in [-1, 1]:
            for j in [-1, 0, 1]:
                hair_lock(
                    "Mane quill",
                    [
                        (d * 0.31, -0.20, 1.69 + j * 0.048, 0.25),
                        (d * 0.449, -0.168, 1.695 + j * 0.13, 0.9),
                        (d * (0.567 - 0.046 * abs(j)), -0.163, 1.69 + j * 0.232, 1),
                        (d * (0.659 - 0.061 * abs(j)), -0.174, 1.72 + j * 0.303, 0.016),
                    ],
                    0.085,
                    0.054,
                    contrast,
                )
        for j in range(5):
            t = j * 2 * pi / 5
            b(
                -0.229 + 0.065 * cos(t),
                0.075,
                1.94 + 0.066 * sin(t),
                0.046,
                0.037,
                0.055,
                cream,
                label="Flower petal",
            )
        b(-0.229, 0.107, 1.94, 0.047, 0.039, 0.047, gold, label="Flower center")
    else:
        for d in [-1, 1]:
            if i in (2, 7):
                b(d * 0.42, -0.235, 1.89, 0.174, 0.073, 0.101, fur, label="Folded ear").rotation_euler.y = (
                    -d * 0.44
                )
                b(d * 0.467, -0.178, 1.91, 0.091, 0.023, 0.054, "ebc394").rotation_euler.y = -d * 0.44
            if i == 2:
                sweep(
                    "Horn",
                    [
                        (d * 0.307, -0.226, 1.972),
                        (d * 0.459, -0.206, 2.014),
                        (d * 0.546, -0.209, 2.103),
                        (d * 0.565, -0.199, 2.226),
                    ],
                    0.101,
                    cream,
                    [1, 0.91, 0.58, 0.06],
                )
            elif i == 4:
                for cy, k, c in [(-0.196, 1, fur), (-0.104, 0.61, cream)]:
                    hair_lock(
                        "Pointed ear",
                        [
                            (d * 0.235, cy, 1.867, 0.77 * k),
                            (d * 0.307, cy, 1.999, 1.19 * k),
                            (d * 0.37, cy, 2.154, 0.79 * k),
                            (d * 0.428, cy, 2.222 - 0.13 * (1 - k), 0.012),
                        ],
                        0.126,
                        0.111 * k,
                        c,
                    )
                b(d * 0.401, -0.176, 1.669, 0.061, 0.125, 0.127, contrast)
                b(d * 0.448, -0.176, 1.669, 0.033, 0.088, 0.094, suit)
                paint_cheek(face, d * 0.285, 1.642, 0.047, 0.026, cream)
            elif i == 6:
                b(d * 0.376, -0.201, 1.869, 0.115, 0.069, 0.124, fur)
                b(d * 0.401, -0.146, 1.871, 0.065, 0.028, 0.071, "ebc394")
                for j in range(3):
                    x = d * (0.103 + j * 0.028)
                    z = 1.588 - 0.028 * (j % 2)
                    b(x, face_point(muzzle, x, z), z, 0.009, 0.008, 0.009, "4a3534")
            elif i == 7:
                sweep(
                    "Antler",
                    [
                        (d * 0.212, -0.21, 2.016),
                        (d * 0.306, -0.227, 2.136),
                        (d * 0.391, -0.22, 2.219),
                        (d * 0.402, -0.224, 2.303),
                    ],
                    0.052,
                    "ebc394",
                    [1, 0.92, 0.76, 0.32],
                )
                rod((d * 0.299, -0.222, 2.124), (d * 0.27, -0.221, 2.276), 0.043, "ebc394", "satin", 0.021)
                for j in range(3):
                    paint_cheek(face, d * (0.059 + 0.054 * j), 1.941 - 0.021 * j, 0.016, 0.024, cream)
        if i in (2, 4):
            for j in [-1, 0, 1]:
                x = 0.13 * j
                hair_lock(
                    "Forelock",
                    [
                        (x, -0.25, 2.012, 0.32),
                        (x + 0.026, -0.093, 2.107, 0.91),
                        (x + 0.044, 0.072, 2.014, 1),
                        (x - 0.07, 0.112, 1.892 + 0.044 * abs(j), 0.01),
                    ],
                    0.11,
                    0.082,
                    contrast if i == 2 else fur,
                )
        if i == 6:
            b(0, 0.058, 1.972, 0.44, 0.296, 0.04, suit, label="Sun visor").rotation_euler.x = -0.10
            ring((0, -0.21, 1.968), 0.339, 0.042, (0, 0, 0), contrast, "satin")
    return face


def finish_details(index):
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
        tint = "517c98" if index in (1, 3, 6) else "985c48"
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
        if index == 0:
            # Twin stitched flight stripes follow the cap front to back.
            pts = [
                (0.066 * d, y, z)
                for y, z in [
                    (-0.646, 2.018),
                    (-0.612, 2.111),
                    (-0.51, 2.213),
                    (-0.37, 2.264),
                    (-0.226, 2.28),
                    (-0.082, 2.264),
                    (0.058, 2.213),
                    (0.155, 2.121),
                ]
            ]
            sweep("Stripe", pts, 0.023, cream, [0.4, 1, 1, 1, 1, 1, 1, 0.1])
            b(d * 0.484, -0.18, 1.697, 0.008, 0.041, 0.041, cream, label="Headset button")
        if index == 1:
            for j in range(3):
                b(
                    d * (0.42 + 0.074 * j),
                    -0.707,
                    1.432 - 0.042 * j,
                    0.026,
                    0.012,
                    0.029,
                    "ffc04b",
                    label="Carapace freckle",
                )
            sweep(
                "Hood seam",
                [
                    (d * 0.093, -0.725, 1.795),
                    (d * 0.195, -0.69, 1.799),
                    (d * 0.30, -0.637, 1.833),
                    (d * 0.404, -0.52, 1.846),
                ],
                0.017,
                "79e2d6",
                [0.1, 1, 0.9, 0.15],
            )
        if index == 2:
            rod((d * 0.392, -0.213, 1.995), (d * 0.432, -0.21, 2.012), 0.094, "ffbd41", "satin", 0.092)
        if index in (4, 6):

            for j in range(2):
                b(
                    d * (0.182 + 0.063 * j),
                    -0.545 + 0.047 * j,
                    1.67 + 0.061 * j,
                    0.034,
                    0.019,
                    0.042,
                    cream,
                    label="Fur fleck",
                )

        if index == 7:
            for j in range(3):
                b(
                    d * (0.072 + 0.059 * j),
                    -0.591 + 0.016 * j,
                    1.824 - 0.044 * j,
                    0.021,
                    0.016,
                    0.032,
                    cream,
                    label="Fawn spot",
                )
    if index == 5:
        for j in range(26):
            a = j * 2 * pi / 26
            sweep(
                "Knit rib",
                [
                    (r * cos(a), -0.207 + r * sin(a), h)
                    for r, h in [(0.454, 1.924), (0.477, 1.965), (0.454, 2.005)]
                ],
                0.009,
                cream,
                [0.5, 1, 0.5],
            )
    if index == 1:
        # Small five-point star on the back of the midnight hood.
        for j in range(5):
            a = j * 2 * pi / 5
            ray = b(
                0.052 * sin(a),
                -0.724,
                1.756 + 0.052 * cos(a),
                0.032,
                0.014,
                0.066,
                "ffc04b",
                label="Hood star",
            )
            ray.rotation_euler.y = a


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


def arms(key, root, suit, span):
    # Each arm has independent shoulder, elbow and grip pivots. The jacket
    # drives the shoulder anchor. IK stretches the sleeves along local +Y.
    r = span * 0.108
    cloth = [mat(suit), mat(cream), mat("25385d" if key == "vela" else "263548")]
    for side, d in [("L", -1), ("R", 1)]:
        x = span * 0.314 * d
        shoulder = pivot("Wob_Upper" + side, (x, 0.01, 0.423), root)
        elbow = pivot("Wob_Lower" + side, (x, 0.30, 0.423), root)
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
        for pos, scale in [
            ((0, 0.012, 0), (0.089, 0.082, 0.084)),
            ((-0.062 * d, -0.018, 0.032), (0.043, 0.052, 0.044)),
        ]:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=9)
            glove = bpy.context.object
            glove.parent = palm
            glove.location = pos
            glove.scale = scale
            glove.data.materials.append(cloth[1])
            for poly in glove.data.polygons:
                poly.use_smooth = True


for index, (name, p) in enumerate(zip(names, colors)):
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

    original_driver(index, p)
    finish_details(index)
    for side in (-1, 1):
        b(side * 0.17, 0.14, 0.62, 0.145, 0.35, 0.14, torso_color, label="Trouser leg")
        b(side * 0.17, 0.535, 0.61, 0.139, 0.215, 0.118, "584337", label="Driving boot")
    bpy.context.view_layer.update()
    parts = list(parent.children)
    head_parts = [o for o in parts if o.location.z > 1.34 and not o.name.startswith("Carapace")]
    peak = max((o.matrix_world @ Vector(pt)).z for o in head_parts for pt in o.bound_box)
    heavy = key in ("cedar", "brick")
    small = key in ("pella", "riva", "vela")
    span = 0.66 if heavy else 0.535 if small else 0.59
    body_fit = Matrix.Diagonal((span, 0.66, 0.76, 1)) @ Matrix.Translation((0, 0.22, -0.53))
    neck = Vector((0, -0.22, 1.37))
    attachment = Vector((0, 0.008, 0.60 if heavy else 0.574))
    target = 1.245 if heavy else 1.19 if small else 1.20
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
    wings = {}
    antennae = {}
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

        elif obj.name.startswith(("Carapace", "Feeler", "Moon tip")):
            wing = obj.name.startswith("Carapace")
            pair = wings if wing else antennae
            d = -1 if obj.location.x < 0 else 1
            if d not in pair:
                label = ("Wing" if wing else "Feeler") + ("L" if d < 0 else "R")
                pos = (
                    body_fit @ Vector((d * 0.285, -0.614, 1.22))
                    if wing
                    else head_fit @ Vector((d * 0.12, -0.23, 2.111))
                )
                pair[d] = pivot("Wob_" + label, pos, jacket if wing else head)
                groups[pair[d]] = []
            root = pair[d]
        elif obj.name.startswith(("Scarf tail", "Mane quill", "Wool pom")):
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
    arms(key, racer, p, span)
    for obj in parts:
        obj.data.calc_loop_triangles()

    # Keep more samples around the eyes and mouth than on hidden clothing.
    def priority(obj):
        if obj.name.startswith(("Catchlight", "Iris_", "Smile", "Brow", "Eye rim")):
            return 1.85
        if obj.name.startswith(("Trouser", "Driving boot", "Tailored torso")):
            return 0.56
        return 1.0

    weighted = sum(len(o.data.loop_triangles) * priority(o) for o in parts)
    ratio = min(1.0, 17000 / weighted)
    for obj in parts:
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
                    if color in ["453334", "4a3534", "fff5de", "253647"]
                    else (
                        "hair"
                        if color
                        in [brown, "694637", "a34935", "533428", "c75232", "f5ba38", "e3ecd6", "aa4c28"]
                        else "mouth" if color in ["86585b", "9a5551", "88624b"] else "fabric"
                    )
                )
            )
            m.name = prefix + "_" + color

    for obj in head_parts:
        if obj.name.startswith(("Face sculpt", "Muzzle")):
            original = obj.data.materials[0]
            label = "skin_" + original.name.rsplit("_", 1)[1]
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
            for slot in obj.material_slots:
                if slot.material == discard:
                    slot.material = keep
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
