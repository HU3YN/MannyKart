"""Kart modelling kit for Starlight Circuit (used by tools/blender/kart_*.py).

Everything here is built in GODOT space (x right, y up, -z forward, metres) so the
layouts can be read side by side with scripts/kart_model.gd; export() turns the
scene into Blender space (+90 deg about X) just before writing the .glb, and the
glTF exporter turns it back, so the numbers land in Godot unchanged.

Material names the game recognises (scripts/kart_model.gd, KartModel.look_for):
  kpaint kpaint2 ksecond ktrim krim kframe   per-racer colour slots (recoloured in game)
  paint_* plastic_* metal_* rubber_* fabric_* glow_*   fixed looks (colour from the material)
Rear-view kit: pipe_tip (big outlet with a rolled lip and a dark bore facing the mouth), coilover
(brass metal_brass spring on a chrome damper), hexbolt, round_light, stripe_path (a stripe that runs
over a cover and down its back). rbox never uses a bare 1-segment chamfer above 8 mm radius.
Empties: Exhaust_<n> (flame emitter, local -Y = out of the pipe as in the old code),
Plate_<n> (number plate centre; its scale x/y = plate width/height).
"""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Quaternion
import common as C

PI = math.pi
TAU = 2 * math.pi
OUT = "/home/user/kart-racer/assets/models/karts/"


def reset():
    C.reset()
    C._mats.clear()
    global _M
    _M = None


# ------------------------------------------------------------------ materials

_M = None


def M():
    """Material palette (created lazily after reset)."""
    global _M
    if _M is None:
        _M = {
            "paint": C.mat("kpaint", "ff8a2a", 0.28, coat=1.0),
            "paint2": C.mat("kpaint2", "c8661c", 0.32, coat=1.0),
            "second": C.mat("ksecond", "2b2d42", 0.3, coat=1.0),
            "trim": C.mat("ktrim", "2b2d42", 0.35, coat=0.45),
            "rim": C.mat("krim", "fff3b0", 0.25, coat=1.0),
            "frame": C.mat("kframe", "2b2d42", 0.25, metal=0.5, coat=0.7),
            "chrome": C.metal("chrome", (0.93, 0.94, 0.97), 0.12),
            "steel": C.metal("steel", (0.56, 0.58, 0.63), 0.28),
            "dark": C.mat("plastic_dark", (0.12, 0.12, 0.14), 0.5, coat=0.25),
            "carbon": C.mat("plastic_carbon", (0.13, 0.13, 0.16), 0.35, metal=0.3, coat=0.6),
            "tyre": C.rubber("tyre", (0.075, 0.075, 0.085)),
            "white": C.plastic("white", (0.98, 0.98, 0.98), 0.3),
            "hl": C.mat("glow_head", (1.0, 0.95, 0.75), 0.3, emit=3.0),
            "tl": C.mat("glow_tail", (1.0, 0.12, 0.1), 0.3, emit=2.6),
            "amber": C.mat("glow_amber", (1.0, 0.6, 0.1), 0.3, emit=2.5),
            "seat": C.fabric("seat", (0.14, 0.14, 0.17), 0.85),
            "soot": C.rubber("soot", (0.03, 0.03, 0.035)),
            "gold": C.mat("paint_gold", (1.0, 0.82, 0.2), 0.25, coat=1.0),
            "cream": C.mat("paint_cream", (1.0, 0.98, 0.85), 0.25, coat=1.0),
            "hazard": C.mat("paint_hazard", (1.0, 0.8, 0.1), 0.3, coat=0.8),
            "leaf": C.mat("paint_leaf", (0.32, 0.78, 0.36), 0.25, coat=1.0),
            "leafdark": C.mat("paint_leafdark", (0.25, 0.55, 0.25), 0.4, coat=0.6),
            "redbox": C.mat("paint_toolbox", (0.88, 0.2, 0.16), 0.22, coat=1.0),
            "rope": C.mat("plastic_rope", (0.75, 0.75, 0.7), 0.6, metal=0.4),
            "brass": C.metal("brass", (0.95, 0.72, 0.3), 0.18),
        }
    return _M


# ------------------------------------------------------------------ transforms (Godot conventions)

def T(p=(0, 0, 0), r=(0, 0, 0), s=(1, 1, 1)):
    """Godot Transform3D(Basis.from_euler(r) [YXZ] * scale(s), p)."""
    R = Matrix.Rotation(r[1], 4, "Y") @ Matrix.Rotation(r[0], 4, "X") @ Matrix.Rotation(r[2], 4, "Z")
    return Matrix.Translation(Vector(p)) @ R @ Matrix.Diagonal((s[0], s[1], s[2], 1.0))


def TA(p, d, s=(1, 1, 1)):
    """Local +Y along d."""
    dn = Vector(d).normalized()
    q = Vector((0, 1, 0)).rotation_difference(dn)
    return Matrix.Translation(Vector(p)) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((s[0], s[1], s[2], 1.0))


def V(x, y, z):
    return Vector((x, y, z))


# ------------------------------------------------------------------ curves

def bez(p0, p1, p2, n=8):
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    out = []
    for i in range(n + 1):
        t = i / n
        out.append(p0 * (1 - t) ** 2 + p1 * 2 * (1 - t) * t + p2 * t * t)
    return out


def bez3(p0, p1, p2, p3, n=10):
    p0, p1, p2, p3 = Vector(p0), Vector(p1), Vector(p2), Vector(p3)
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(p0 * u ** 3 + p1 * 3 * u * u * t + p2 * 3 * u * t * t + p3 * t ** 3)
    return out


def helix(a, b, rad, turns, n=40):
    a, b = Vector(a), Vector(b)
    ax = (b - a).normalized()
    up = Vector((0, 1, 0)) if abs(ax.y) < 0.9 else Vector((1, 0, 0))
    u = ax.cross(up).normalized()
    v = ax.cross(u)
    out = []
    for i in range(n + 1):
        t = i / n
        ang = t * turns * TAU
        out.append(a + (b - a) * t + (u * math.cos(ang) + v * math.sin(ang)) * rad)
    return out


# ------------------------------------------------------------------ object helpers

def _obj(bm, name, m, xf):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if m is not None:
        o.data.materials.append(m)
    o.matrix_world = xf if xf is not None else Matrix.Identity(4)
    return o


def _smooth(o, wn=True):
    for p in o.data.polygons:
        p.use_smooth = True
    if wn:
        w = o.modifiers.new("wn", "WEIGHTED_NORMAL")
        w.keep_sharp = False
        w.weight = 50
        C._apply_mod(o, w)
    return o


def _bevel(o, width, seg, angle=30.0):
    b = o.modifiers.new("bevel", "BEVEL")
    b.width = width
    b.segments = seg
    b.limit_method = "ANGLE"
    b.angle_limit = math.radians(angle)
    b.use_clamp_overlap = True
    b.profile = 0.5
    C._apply_mod(o, b)


def _subd(o, lv=1):
    s = o.modifiers.new("subd", "SUBSURF")
    s.levels = lv
    s.render_levels = lv
    C._apply_mod(o, s)


# ------------------------------------------------------------------ primitives

def rbox(size, r, xf=None, m=None, taper=(1.0, 1.0), seg=3, sub=0, name="rbox"):
    """Rounded box. taper scales x / y towards the front (-z), bottom stays flat."""
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    r = max(0.002, min(r, hx * 0.98, hy * 0.98, hz * 0.98))
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        x, y, z = v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]
        if taper != (1.0, 1.0):
            f = min(max(0.5 - z / (2 * hz), 0.0), 1.0)
            x *= 1 + (taper[0] - 1) * f
            y = -hy + (y + hy) * (1 + (taper[1] - 1) * f)
        v.co = Vector((x, y, z))
    o = _obj(bm, name, m, None)
    # tiny parts need fewer bevel segments, but never a bare chamfer above 8 mm (knife edges up close)
    seg = min(seg, 1 if r < 0.008 else (2 if r < 0.03 else seg))
    _bevel(o, r, seg)
    if sub:
        _subd(o, sub)
    _smooth(o)
    o.matrix_world = xf if xf is not None else Matrix.Identity(4)
    return o


def sph(r, xf=None, m=None, seg=20, rings=10, name="sph"):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
    o = _obj(bm, name, m, xf)
    return _smooth(o, False)


def cyl(rt, rb, h, xf=None, m=None, seg=20, bevel=0.0, bseg=2, name="cyl", cap=True):
    """Cylinder/cone along local +Y (Godot CylinderMesh convention), centred."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, segments=seg, radius1=rb, radius2=rt, depth=h)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(-PI / 2, 3, "X"))
    o = _obj(bm, name, m, None)
    if bevel > 0 and cap:
        _bevel(o, bevel, bseg, 40.0)
    _smooth(o)
    o.matrix_world = xf if xf is not None else Matrix.Identity(4)
    return o


def tor(inner, outer, xf=None, m=None, rings=32, rs=10, name="tor"):
    """Torus around local Y (Godot TorusMesh convention)."""
    R = (inner + outer) / 2
    rr = (outer - inner) / 2
    bm = bmesh.new()
    vs = []
    for i in range(rings):
        a = TAU * i / rings
        for j in range(rs):
            b = TAU * j / rs
            vs.append(bm.verts.new(((R + rr * math.cos(b)) * math.cos(a), rr * math.sin(b), (R + rr * math.cos(b)) * math.sin(a))))
    for i in range(rings):
        for j in range(rs):
            a = i * rs + j
            b2 = ((i + 1) % rings) * rs + j
            c = ((i + 1) % rings) * rs + (j + 1) % rs
            d = i * rs + (j + 1) % rs
            bm.faces.new((vs[a], vs[d], vs[c], vs[b2]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _obj(bm, name, m, xf)
    return _smooth(o, False)


def lathe(prof, xf=None, m=None, segs=32, a0=0.0, a1=TAU, closed=False, cap=False, name="lathe"):
    """Revolve (radius, y) profile around local Y."""
    full = abs((a1 - a0) - TAU) < 1e-6
    n = segs if full else segs + 1
    bm = bmesh.new()
    rows = []
    for (rr, y) in prof:
        row = []
        for s in range(n):
            a = a0 + (a1 - a0) * s / segs
            row.append(bm.verts.new((rr * math.cos(a), y, rr * math.sin(a))))
        rows.append(row)
    np_ = len(prof)
    nrows = np_ if closed else np_ - 1
    for k in range(nrows):
        k2 = (k + 1) % np_
        for s in range(segs):
            s2 = (s + 1) % n if full else s + 1
            try:
                bm.faces.new((rows[k][s], rows[k][s2], rows[k2][s2], rows[k2][s]))
            except ValueError:
                pass
    if cap and closed and not full:
        bm.faces.new([rows[k][0] for k in range(np_)])
        bm.faces.new([rows[k][segs] for k in range(np_)][::-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _obj(bm, name, m, xf)
    return _smooth(o, cap)


def tube(pts, radii, m=None, sides=12, caps=True, xf=None, name="tube"):
    """Swept tube with rounded (domed) ends."""
    pts = [Vector(p) for p in pts]
    if isinstance(radii, (int, float)):
        radii = [radii]
    n = len(pts)
    rad = [radii[min(i, len(radii) - 1)] for i in range(n)]
    bm = bmesh.new()
    rings = []
    prev = None
    frames = []
    for i in range(n):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev is None:
            up = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            nrm = t.cross(up).normalized()
        else:
            nrm = (prev - t * prev.dot(t)).normalized()
        prev = nrm
        frames.append((t, nrm, t.cross(nrm)))

    def ring(c, f, r):
        _, nr, bn = f
        return [bm.verts.new(c + (nr * math.cos(TAU * s / sides) + bn * math.sin(TAU * s / sides)) * r) for s in range(sides)]

    def bridge(a, b):
        for s in range(sides):
            bm.faces.new((a[s], a[(s + 1) % sides], b[(s + 1) % sides], b[s]))

    if caps:
        t0 = frames[0][0]
        for k, ang in enumerate((1.3, 0.85)):
            rings.append(ring(pts[0] - t0 * rad[0] * math.cos(ang), frames[0], rad[0] * math.sin(ang)))
    for i in range(n):
        rings.append(ring(pts[i], frames[i], rad[i]))
    if caps:
        t1 = frames[-1][0]
        for ang in (0.85, 1.3):
            rings.append(ring(pts[-1] + t1 * rad[-1] * math.cos(ang), frames[-1], rad[-1] * math.sin(ang)))
    for i in range(len(rings) - 1):
        bridge(rings[i], rings[i + 1])
    if caps:
        c0 = bm.verts.new(pts[0] - frames[0][0] * rad[0])
        c1 = bm.verts.new(pts[-1] + frames[-1][0] * rad[-1])
        for s in range(sides):
            bm.faces.new((c0, rings[0][(s + 1) % sides], rings[0][s]))
            bm.faces.new((c1, rings[-1][s], rings[-1][(s + 1) % sides]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _obj(bm, name, m, xf)
    return _smooth(o, False)


def prism(poly, depth, xf=None, m=None, bevel=None, seg=2, name="prism"):
    """Flat outline in local XY extruded along Z, centred, with rounded edges."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, -depth / 2)) for (x, y) in poly]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    o = _obj(bm, name, m, None)
    bw = depth * 0.35 if bevel is None else bevel
    if bw > 0:
        b = o.modifiers.new("bevel", "BEVEL")
        b.width = bw
        b.segments = seg
        b.limit_method = "ANGLE"
        b.angle_limit = math.radians(60)
        b.use_clamp_overlap = True
        C._apply_mod(o, b)
    _smooth(o)
    o.matrix_world = xf if xf is not None else Matrix.Identity(4)
    return o


# ------------------------------------------------------------------ 2D shapes (same as KartModel.poly_*)

def poly_star(n, ro, ri):
    out = []
    for i in range(n * 2):
        a = PI * 0.5 + PI * i / n
        r = ro if i % 2 == 0 else ri
        out.append((math.cos(a) * r, math.sin(a) * r))
    return out


def poly_heart(s):
    out = []
    for i in range(32):
        t = TAU * i / 32.0
        x = 16.0 * math.sin(t) ** 3
        y = 13.0 * math.cos(t) - 5.0 * math.cos(2 * t) - 2.0 * math.cos(3 * t) - math.cos(4 * t)
        out.append((x * s / 17.0, (y + 2.0) * s / 17.0))
    return out


def poly_bolt(s):
    pts = [(-0.05, 0.5), (0.32, 0.5), (0.1, 0.1), (0.34, 0.1), (-0.24, -0.58), (-0.02, -0.05), (-0.26, -0.05)]
    return [(-y * s, x * s) for (x, y) in pts]


def poly_flame(s):
    out = []
    for i in range(9):
        a = PI * 0.5 - PI * i / 8.0
        out.append((0.25 + math.cos(a) * 0.16, math.sin(a) * 0.16))
    out += [(-0.35, -0.1), (-0.05, -0.035), (-0.58, 0.02), (-0.1, 0.075), (-0.44, 0.17)]
    return [(x * s, y * s) for (x, y) in out]


def poly_leaf(l, w):
    out = []
    n = 10
    for i in range(n + 1):
        t = i / n
        out.append((-l * 0.5 + l * t, w * 0.5 * math.sin(PI * t) ** 0.8))
    for i in range(n - 1, 0, -1):
        t = i / n
        out.append((-l * 0.5 + l * t, -w * 0.5 * math.sin(PI * t) ** 0.8))
    return out


def poly_gear(teeth, ro, ri):
    out = []
    for i in range(teeth):
        a = TAU * i / teeth
        da = TAU / teeth
        for f, r in ((0.0, ri), (0.2, ro), (0.5, ro), (0.7, ri)):
            out.append((math.cos(a + da * f) * r, math.sin(a + da * f) * r))
    return out


def poly_chevron(s):
    pts = [(-0.25, 0.22), (0.0, 0.22), (0.25, 0.0), (0.0, -0.22), (-0.25, -0.22), (0.0, 0.0)]
    return [(x * s, y * s) for (x, y) in pts]


# ------------------------------------------------------------------ sculpt / paint / join

def fuse(objs, name, m, voxel=0.012, target=6000, smooth=3):
    o = C.sculpt(objs, name, m, voxel=voxel, smooth=smooth, smooth_factor=0.5, target_tris=target)
    return o


def paint_faces(o, m, test):
    """Assign material m to every face whose (centre, normal) in WORLD space passes test."""
    mats = o.data.materials
    if m.name not in [x.name for x in mats if x]:
        mats.append(m)
    idx = [x.name if x else "" for x in mats].index(m.name)
    mw = o.matrix_world
    nm = mw.to_3x3().inverted().transposed()
    for p in o.data.polygons:
        c = mw @ p.center
        n = (nm @ p.normal).normalized()
        if test(c, n):
            p.material_index = idx
    return o


def marker(name, xf):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(e)
    e.matrix_world = xf
    return e


def tris(objs=None):
    objs = objs or [o for o in bpy.context.scene.objects if o.type == "MESH"]
    return sum(C.tri_count(o) for o in objs)


def export(path, join_name="Kart"):
    """Join all meshes into one multi-material object, rotate into Blender space, export."""
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    import os
    if os.environ.get("KART_DEBUG"):
        agg = {}
        for o in meshes:
            k = o.name.split(".")[0] + ":" + (o.data.materials[0].name if o.data.materials and o.data.materials[0] else "-")
            agg[k] = agg.get(k, 0) + C.tri_count(o)
        print("[tris]", sorted(agg.items(), key=lambda kv: -kv[1])[:14])
    if meshes:
        j = C.join(meshes, join_name)
        # merge material slots with the same material
        bpy.ops.object.select_all(action="DESELECT")
        C._activate(j)
        bpy.ops.object.material_slot_remove_unused()
    rot = Matrix.Rotation(PI / 2, 4, "X")
    for o in bpy.context.scene.objects:
        if o.parent is None:
            # meshes get their transform applied below; empties keep a node transform, which the
            # glTF exporter conjugates (Blender -> glTF axes), so pre-conjugate them here
            o.matrix_world = rot @ o.matrix_world if o.type == "MESH" else rot @ o.matrix_world @ rot.inverted()
    bpy.context.view_layer.update()
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            C._activate(o)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    n = C.export_glb(path)
    return n


# ------------------------------------------------------------------ kart furniture

def plate(pos, rot, w, h, i):
    """Number plate (trim frame + white plate) and its Plate_<i> marker for the game's label."""
    B = T(pos, rot)
    zb = B.to_3x3() @ Vector((0, 0, 1))
    rbox((w + 0.04, h + 0.04, 0.022), 0.017, Matrix.Translation(-zb * 0.006) @ B, M()["trim"], seg=2)
    rbox((w, h, 0.028), 0.014, B, M()["white"], seg=2)
    marker("Plate_%d" % i, T(pos, rot, (w, h, 1.0)))


def headlight(p, r, d=(0, 0, -1)):
    t = TA(p, d)
    lathe([(r * 0.5, -0.0), (r * 1.15, 0.02 * r), (r * 1.3, 0.35 * r), (r * 1.28, 0.6 * r), (r * 1.12, 0.7 * r), (r * 0.98, 0.62 * r)],
          t, M()["chrome"], segs=16)
    sph(r, t @ T((0, r * 0.5, 0), (0, 0, 0), (1, 0.42, 1)), M()["hl"], seg=14, rings=6)


def pipe_tip(p, d, r, segs=18):
    """Big readable exhaust outlet: chrome tip with a fat rolled lip and a deep sooty bore.
    p = centre of the opening, d = out of the pipe, r = bore radius."""
    t = TA(p, d)
    lathe([(r * 0.98, -1.7 * r), (r * 1.06, -0.9 * r), (r * 1.16, -0.35 * r), (r * 1.26, -0.08 * r), (r * 1.27, 0.04 * r),
           (r * 1.2, 0.13 * r), (r * 1.06, 0.15 * r), (r * 0.94, 0.08 * r), (r * 0.9, -0.08 * r)],
          t, M()["chrome"], segs=segs)
    # the bore: dark inner wall and floor facing the mouth, so the opening reads as a hole from far behind
    bore = lathe([(r * 0.91, -0.06 * r), (r * 0.88, -0.7 * r), (r * 0.7, -1.15 * r), (r * 0.25, -1.3 * r), (0.0, -1.32 * r)],
                 t, M()["soot"], segs=max(12, segs - 6))
    face_towards(bore, Vector(p) + Vector(d).normalized() * r * 0.5)


def face_towards(o, pt):
    """Orient every face of o so its normal points towards world point pt (for insides of open shells)."""
    mw = o.matrix_world
    loc = mw.inverted() @ Vector(pt)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bad = [f for f in bm.faces if f.normal.dot(loc - f.calc_center_median()) < 0]
    bmesh.ops.reverse_faces(bm, faces=bad)
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def hexbolt(p, d, r, m=None):
    """Hex bolt head (rounded edges) on a surface: p on the surface, d = surface normal."""
    t = TA(p, d)
    # six-sided head with a rolled top edge (smooth-shaded, so the flats read soft); base sunk into the surface
    lathe([(r, -r * 0.4), (r, r * 0.45), (r * 0.82, r * 0.72), (0.0, r * 0.8)], t, m or M()["chrome"], segs=6, name="bolt")


def coilover(top, bot, rad, turns=5.0, wire=None, spring_m=None):
    """Coil-over damper: brass spring round a chrome damper with dark spring seats."""
    top, bot = Vector(top), Vector(bot)
    ax = (bot - top).normalized()
    wire = wire or rad * 0.24
    n = int(turns * 6)
    a, b = top + ax * 0.03, bot - ax * 0.03
    tube(helix(a, b, rad, turns, n), wire, spring_m or M()["brass"], sides=6, caps=False)
    tube([top - ax * 0.02, bot + ax * 0.02], rad * 0.42, M()["chrome"], sides=8)
    for c in (top + ax * 0.02, bot - ax * 0.02):
        cyl(rad * 1.28, rad * 1.28, rad * 0.32, TA(c, ax), M()["dark"], seg=10, bevel=rad * 0.12, bseg=1)


def round_light(p, r, d=(0, 0, 1), m=None, bezel=True):
    """Round tail light / reflector: chrome bezel ring round a domed lens."""
    t = TA(p, d)
    if bezel:
        lathe([(r * 0.92, -0.03), (r * 1.25, -0.03), (r * 1.34, 0.0), (r * 1.3, 0.025), (r * 1.14, 0.034), (r * 0.98, 0.02)],
              t, M()["chrome"], segs=18)
    sph(r, t @ T((0, 0.004, 0), (0, 0, 0), (1, 0.45, 1)), m or M()["tl"], seg=16, rings=6)


def stripe_path(target, pts, hw, m, off=0.004, side=None, n_per=3):
    """Paint stripe of half-width hw that follows a path of points over target's surface
    (e.g. over the top of an engine cover and down its back), shrink-wrapped onto it."""
    pts = [Vector(q) for q in pts]
    # resample the path evenly
    dense = []
    for i in range(len(pts) - 1):
        for k in range(n_per):
            dense.append(pts[i].lerp(pts[i + 1], k / n_per))
    dense.append(pts[-1])
    sd = Vector(side) if side is not None else Vector((1, 0, 0))
    bm = bmesh.new()
    rows = []
    for q in dense:
        rows.append([bm.verts.new(q + sd * hw * f) for f in (-1.0, 0.0, 1.0)])
    for i in range(len(rows) - 1):
        for j in range(2):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    o = _obj(bm, "stripe", m, None)
    sw = o.modifiers.new("sw", "SHRINKWRAP")
    sw.wrap_method = "NEAREST_SURFACEPOINT"
    sw.target = target
    sw.offset = off
    C._apply_mod(o, sw)
    for p_ in o.data.polygons:
        p_.use_smooth = True
    # face outward: away from the target's centre of mass
    me = o.data
    me.update()
    cen = sum((v.co for v in target.data.vertices), Vector()) / max(1, len(target.data.vertices))
    cen = target.matrix_world @ cen
    score = sum(pl.normal.dot(pl.center - cen) for pl in me.polygons)
    if score < 0:
        bm2 = bmesh.new()
        bm2.from_mesh(me)
        bmesh.ops.reverse_faces(bm2, faces=bm2.faces)
        bm2.to_mesh(me)
        bm2.free()
    return o


def exhaust_marker(p, rot, i):
    marker("Exhaust_%d" % i, T(p, rot))


def decal_marker(x, y, z, s):
    """Right-hand side decal frame (the game mirrors it for the left side)."""
    marker("Decal_R", T((x, y, z), (0, PI * 0.5, 0), (s, s, s)))


def _drop_misses(o, test):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bad = [v for v in bm.verts if test(v.co)]
    bmesh.ops.delete(bm, geom=bad, context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def stripe_on(target, x0, x1, z0, z1, m, nz=24, nx=3, off=0.004, y_top=3.0):
    """Thin paint strip draped over target's top surface between x0..x1 and z0..z1 (Godot space)."""
    bm = bmesh.new()
    rows = []
    for i in range(nz + 1):
        z = z0 + (z1 - z0) * i / nz
        rows.append([bm.verts.new((x0 + (x1 - x0) * j / nx, y_top, z)) for j in range(nx + 1)])
    for i in range(nz):
        for j in range(nx):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    o = _obj(bm, "stripe", m, None)
    bpy.context.view_layer.update()
    sw = o.modifiers.new("sw", "SHRINKWRAP")
    sw.wrap_method = "PROJECT"
    sw.use_project_y = True
    sw.use_negative_direction = True
    sw.use_positive_direction = False
    sw.target = target
    sw.offset = off
    C._apply_mod(o, sw)
    _drop_misses(o, lambda co: co.y > y_top - 0.01)
    for p in o.data.polygons:
        p.use_smooth = True
    # keep it facing up
    me = o.data
    me.update()
    if sum(p.normal.y for p in me.polygons) < 0:
        bm2 = bmesh.new()
        bm2.from_mesh(me)
        bmesh.ops.reverse_faces(bm2, faces=bm2.faces)
        bm2.to_mesh(me)
        bm2.free()
    return o


def stripe_side(target, y0, y1, z0, z1, side, m, nz=24, ny=2, off=0.004, x_out=3.0):
    """Thin strip draped on target's side (side=+1 right / -1 left)."""
    bm = bmesh.new()
    rows = []
    for i in range(nz + 1):
        z = z0 + (z1 - z0) * i / nz
        rows.append([bm.verts.new((x_out * side, y0 + (y1 - y0) * j / ny, z)) for j in range(ny + 1)])
    for i in range(nz):
        for j in range(ny):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    o = _obj(bm, "sstripe", m, None)
    sw = o.modifiers.new("sw", "SHRINKWRAP")
    sw.wrap_method = "PROJECT"
    sw.use_project_x = True
    sw.use_negative_direction = side > 0
    sw.use_positive_direction = side < 0
    sw.target = target
    sw.offset = off
    C._apply_mod(o, sw)
    _drop_misses(o, lambda co: abs(co.x) > x_out - 0.01)
    for p in o.data.polygons:
        p.use_smooth = True
    me = o.data
    me.update()
    if sum(p.normal.x for p in me.polygons) * side < 0:
        bm2 = bmesh.new()
        bm2.from_mesh(me)
        bmesh.ops.reverse_faces(bm2, faces=bm2.faces)
        bm2.to_mesh(me)
        bm2.free()
    return o


def carve(shell, cutters):
    """Boolean-subtract cutters from shell (exact solver); cutters are deleted."""
    for c in cutters:
        b = shell.modifiers.new("cut", "BOOLEAN")
        b.operation = "DIFFERENCE"
        b.solver = "EXACT"
        b.object = c
        C._apply_mod(shell, b)
        bpy.data.objects.remove(c, do_unlink=True)
    return shell


def shell(parts, name, m, cutters=(), voxel=0.012, target=6000, smooth=3):
    """Fuse parts into one soft seamless shell; optional cutters carve wells (cockpit) before the final fillet."""
    if cutters:
        o = C.join(list(parts), name)
        rm = o.modifiers.new("remesh", "REMESH")
        rm.mode = "VOXEL"
        rm.voxel_size = voxel
        C._apply_mod(o, rm)
        carve(o, list(cutters))
        return fuse([o], name, m, voxel=voxel, target=target, smooth=smooth)
    return fuse(list(parts), name, m, voxel=voxel, target=target, smooth=smooth)


def caliper(pos, r, w):
    inner_x = pos[0] - math.copysign(w * 0.5 + 0.01, pos[0])
    rbox((0.05, r * 0.35, r * 0.55), 0.02, T((inner_x, pos[1] + r * 0.25, pos[2] + r * 0.2), (-0.5, 0, 0)), M()["trim"], seg=2)
