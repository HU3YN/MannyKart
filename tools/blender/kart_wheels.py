"""Starlight Circuit kart parts shared by every chassis: tyres, rims, steering wheel, side decals.
python3 tools/blender/kart_wheels.py   -> assets/models/karts/{tyre_*,rim_*,steering_wheel,decal_*}.glb

Wheel parts are modelled at a reference size (radius 0.33, width 0.33, rim radius 0.185) around
the Godot X axis with the detailed face pointing +X (the right wheels' outside); the game scales
them to each chassis' wheel and mirrors them for the left side.
"""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import kart_lib as K
from mathutils import Vector, Matrix
from kart_lib import T, TA, PI, TAU, V

R0 = 0.33
W0 = 0.33
RI = R0 * 0.56


# tread layouts (toy-chunky, shallow): circumferential cross-section across the tread face as
# (yn in -1..1, groove 0/1), lateral pitches round the tyre and the fraction of each pitch that is block
TREAD = {
    # two fat ribs either side of a wide centre channel
    "rib": {"cross": [(-1.0, 0), (-0.46, 0), (-0.33, 1), (-0.13, 1)], "pitches": 0, "segs": 48, "depth": 0.03},
    # two columns of chunky lugs either side of a centre channel, lugs wrap onto the shoulder
    "block": {"cross": [(-1.0, 0), (-0.2, 0), (-0.09, 1), (0.0, 1)], "pitches": 12, "segs": 48, "depth": 0.032},
    # fewer, bigger, deeper lugs for the heavy karts
    "knobby": {"cross": [(-1.0, 0), (-0.16, 0), (-0.07, 1), (0.0, 1)], "pitches": 10, "segs": 50, "depth": 0.042},
}


def _tread_angles(st):
    """Angles round the tyre (fractions of a turn) and a lateral-groove flag per angle."""
    n = st["pitches"]
    if n == 0:
        k = st["segs"]
        return [(i / k, 0.0) for i in range(k)]
    # per pitch: block top start, block middle, block end, groove floor start, groove floor end
    fr = [(0.0, 0.0), (0.29, 0.0), (0.58, 0.0), (0.68, 1.0), (0.9, 1.0)] if st["segs"] // n >= 5 else \
         [(0.0, 0.0), (0.6, 0.0), (0.69, 1.0), (0.91, 1.0)]
    out = []
    for i in range(n):
        for (f, g) in fr:
            out.append(((i + f) / n, g))
    return out


def tyre(style):
    K.reset()
    M = K.M()
    wall = K.C.rubber("wall", (0.12, 0.118, 0.115))
    tread_m = K.C.rubber("tread", (0.105, 0.1, 0.098))
    st = TREAD[style]
    hw = W0 * 0.5
    r = R0
    ri = RI
    s = r * 0.3                      # generous rounded shoulder
    fl = hw - s                      # half-width of the flat tread face
    # half profile (radius, x, kind, lateral-groove weight) from the inner bead (-x) to the tread centre;
    # kind 0 = sidewall/bead (rubber_tyre / rubber_wall), 1 = tread (rubber_tread)
    prof = [(ri + 0.004, -hw * 0.9, 0, 0.0)]
    # sidewall: balloons out past the shoulder width (the rim's lip hides the bead)
    for t, bul in ((0.42, 0.13), (0.78, 0.13)):
        rr = ri + 0.012 + (r - s - ri - 0.012) * t
        prof.append((rr, -hw - bul * hw, 0, 0.0))
    for k, a in enumerate((0.25, 0.55, 0.85)):
        ang = a * PI * 0.5
        prof.append((r - s + s * math.sin(ang), -hw + s - s * math.cos(ang) - 0.06 * hw * (1 - a), 1 if a > 0.5 else 0,
                     0.0 if a < 0.5 else (0.45 if a < 0.8 else 0.8)))
    for (yn, g) in st["cross"]:
        prof.append((r + 0.002 * (1 - abs(yn)), yn * fl, 1, 1.0, g))
    prof = [q if len(q) == 5 else q + (0,) for q in prof]
    # mirror to the outer side (skip the centre row)
    mid = prof if prof[-1][1] != 0.0 else prof[:-1]
    # the inner (axle-side) half faces the chassis: drop its middle sidewall row and first shoulder row
    inner = [q for i, q in enumerate(prof) if i not in (2, 3)]
    full = inner + [(q[0], -q[1], q[2], q[3], q[4]) for q in reversed(mid)]
    angles = _tread_angles(st)
    depth = r * st["depth"]
    import bmesh
    bm = bmesh.new()
    rows = []
    for (f, glat) in angles:
        ang = TAU * f
        ca, sa = math.cos(ang), math.sin(ang)
        row = []
        for (rad, x, kind, wlat, gcirc) in full:
            g = max(gcirc if kind == 1 else 0.0, glat * wlat)
            rr = rad - depth * g
            row.append(bm.verts.new((x, rr * ca, rr * sa)))
        rows.append(row)
    n = len(full)
    na = len(rows)
    for sg in range(na):
        a, b = rows[sg], rows[(sg + 1) % na]
        for i in range(n - 1):
            f = bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
            kind = 1 if (full[i][2] == 1 and full[i + 1][2] == 1) else 0
            outer_wall = full[i][0] > ri + (r - ri) * 0.45
            f.material_index = 2 if kind == 1 else (1 if outer_wall else 0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = K._obj(bm, "tyre", M["tyre"], None)
    o.data.materials.append(wall)
    o.data.materials.append(tread_m)
    K._smooth(o, False)
    print("[tyre] %s rows=%d angles=%d tris=%d" % (style, n, na, K.C.tri_count(o)))
    return K.export(K.OUT + "tyre_%s.glb" % style)


def face(xf):
    """Rim face frame: old KartModel convention, +Y out of the wheel -> +X."""
    return Matrix.Translation((W0 * 0.43, 0, 0)) @ Matrix.Rotation(-PI / 2, 4, "Z") @ xf


def lug(x, z, y, r, m=None):
    """Hex lug nut on the rim face (face-frame coordinates, +y out of the wheel)."""
    K.cyl(r, r, r * 0.8, face(T((x, y + r * 0.4, z))), m or K.M()["chrome"], seg=6, bevel=r * 0.3, bseg=1)


def lugs(n, rad, y, r, a0=0.0, m=None):
    for k in range(n):
        a = a0 + TAU * k / n
        lug(math.cos(a) * rad, math.sin(a) * rad, y, r, m)


def rim(style):
    K.reset()
    M = K.M()
    ri = RI
    # barrel with a rolled outer lip (lathe around X)
    prof = [(ri * 0.35, -W0 * 0.43), (ri * 0.9, -W0 * 0.42), (ri * 1.0, -W0 * 0.41), (ri * 1.01, -W0 * 0.3), (ri * 0.97, 0.0),
            (ri * 1.01, W0 * 0.32), (ri * 1.0, W0 * 0.4)]
    K.lathe([(a, b) for (a, b) in prof], T((0, 0, 0), (0, 0, -PI / 2)), M["rim"], segs=16)
    K.tor(ri * 0.84, ri * 1.08, face(T((0, 0.0, 0), (0, 0, 0), (1, 0.8, 1))), M["chrome"], rings=24, rs=6)
    # inner side: dish + hub stub on the axle side (round, so it can spin with the wheel)
    K.cyl(ri * 0.46, ri * 0.68, 0.06, T((-W0 * 0.46, 0, 0), (0, 0, PI / 2)), M["steel"], seg=12, bevel=0.012, bseg=1)
    if style == "spokes5":
        K.cyl(ri * 0.9, ri * 0.9, 0.02, face(T((0, -0.025, 0))), M["dark"], seg=20)
        for k in range(5):
            a = TAU * k / 5.0
            K.rbox((ri * 0.85, 0.04, 0.075), 0.017, face(T(V(math.cos(a), 0, math.sin(a)) * ri * 0.45 + V(0, 0.0, 0), (0, -a, 0))), M["rim"], seg=2)
        K.cyl(ri * 0.3, ri * 0.34, 0.04, face(T((0, 0.01, 0))), M["chrome"], seg=16, bevel=0.012, bseg=1)
        lugs(5, ri * 0.2, 0.03, 0.013, TAU / 10)
    elif style == "six":
        K.cyl(ri * 0.9, ri * 0.9, 0.02, face(T((0, -0.02, 0))), M["rim"], seg=20)
        for k in range(6):
            a = TAU * k / 6.0
            K.rbox((ri * 0.8, 0.032, 0.038), 0.014, face(T(V(math.cos(a), 0, math.sin(a)) * ri * 0.45 + V(0, 0.004, 0), (0, -a, 0))), M["chrome"], seg=2)
        K.cyl(ri * 0.3, ri * 0.34, 0.045, face(T((0, 0.015, 0))), M["paint"], seg=18, bevel=0.012, bseg=1)
        lugs(3, ri * 0.17, 0.037, 0.013, PI / 6)
    elif style == "star":
        K.sph(ri * 0.92, face(T((0, -0.015, 0), (0, 0, 0), (1, 0.22, 1))), M["rim"], seg=20, rings=6)
        K.prism(K.poly_star(5, ri * 0.75, ri * 0.33), 0.03, face(T((0, 0.02, 0), (-PI / 2, 0, 0))), M["paint"], bevel=0.01, seg=2)
        K.cyl(ri * 0.15, ri * 0.17, 0.03, face(T((0, 0.035, 0))), M["chrome"], seg=16, bevel=0.008, bseg=2)
        lugs(5, ri * 0.3, 0.02, 0.012, PI / 5)
    elif style == "flower":
        K.cyl(ri * 0.92, ri * 0.92, 0.02, face(T((0, -0.02, 0))), M["white"], seg=20)
        for k in range(6):
            a = TAU * k / 6.0
            K.sph(ri * 0.3, face(T(V(math.cos(a), 0, math.sin(a)) * ri * 0.48, (0, -a, 0), (1.25, 0.2, 0.75))), M["rim"], seg=10, rings=5)
        K.sph(ri * 0.22, face(T((0, 0.01, 0), (0, 0, 0), (1, 0.5, 1))), M["gold"], seg=14, rings=6)
        lugs(3, ri * 0.11, 0.032, 0.011, PI / 2)
    elif style == "turbine":
        K.cyl(ri * 0.9, ri * 0.9, 0.02, face(T((0, -0.025, 0))), M["dark"], seg=20)
        for k in range(7):
            a = TAU * k / 7.0
            K.rbox((ri * 0.8, 0.026, 0.09), 0.011, face(T(V(math.cos(a), 0, math.sin(a)) * ri * 0.48, (0.55, -a, 0))), M["rim"], seg=2)
        K.cyl(0.006, ri * 0.3, ri * 0.24, face(T((0, 0.03, 0))), M["paint"], seg=24, bevel=0.006, bseg=1)
        lugs(5, ri * 0.36, 0.0, 0.012)
    elif style == "leaf":
        K.cyl(ri * 0.9, ri * 0.9, 0.02, face(T((0, -0.02, 0))), M["rim"], seg=20)
        for k in range(4):
            a = TAU * k / 4.0
            K.prism(K.poly_leaf(ri * 0.95, ri * 0.4), 0.025, face(T(V(math.cos(a), 0, math.sin(a)) * ri * 0.45 + V(0, 0.004, 0), (-PI / 2, -a, 0))), M["leaf"], bevel=0.008, seg=2)
        K.sph(ri * 0.16, face(T((0, 0.015, 0), (0, 0, 0), (1, 0.8, 1))), M["paint"], seg=14, rings=6)
        lugs(3, ri * 0.27, 0.0, 0.012, PI / 4)
    elif style == "deepdish":
        K.tor(ri * 0.72, ri * 1.06, face(T((0, 0.0, 0), (0, 0, 0), (1, 1.5, 1))), M["chrome"], rings=36, rs=6)
        K.cyl(ri * 0.78, ri * 0.78, 0.02, face(T((0, -0.05, 0))), M["rim"], seg=24)
        lugs(6, ri * 0.5, -0.04, 0.016)
        K.sph(ri * 0.26, face(T((0, -0.025, 0), (0, 0, 0), (1, 0.65, 1))), M["chrome"], seg=14, rings=7)
    elif style == "steel":
        K.sph(ri * 0.95, face(T((0, -0.018, 0), (0, 0, 0), (1, 0.17, 1))), M["rim"], seg=20, rings=6)
        for k in range(6):
            a = TAU * k / 6.0 + 0.3
            K.cyl(ri * 0.11, ri * 0.11, 0.03, face(T(V(math.cos(a), 0, math.sin(a)) * ri * 0.62)), M["dark"], seg=10, bevel=0.005, bseg=1)
        lugs(5, ri * 0.32, 0.0, 0.017)
        K.cyl(ri * 0.16, ri * 0.2, 0.05, face(T((0, 0.015, 0))), M["hazard"], seg=24, bevel=0.01)
    else:
        K.sph(ri * 0.9, face(T((0, 0, 0), (0, 0, 0), (1, 0.25, 1))), M["rim"], seg=28, rings=10)
        lugs(4, ri * 0.3, 0.02, 0.014)
    print("[rim] %s tris=%d" % (style, K.tris()))
    return K.export(K.OUT + "rim_%s.glb" % style)


def steering_wheel():
    K.reset()
    M = K.M()
    R = 0.15
    K.tor(R - 0.027, R + 0.027, T(), M["dark"], rings=24, rs=8)
    K.tor(R - 0.02, R + 0.02, T((0, 0.006, 0), (0, 0, 0), (0.985, 1.25, 0.985)), M["trim"], rings=24, rs=6)
    for k in range(3):
        a = PI * 0.5 + TAU * k / 3.0
        K.rbox((R * 1.0, 0.024, 0.042), 0.011, T(V(math.cos(a), 0, math.sin(a)) * R * 0.5, (0, -a, 0)), M["dark"])
    K.cyl(0.05, 0.058, 0.05, T((0, 0.012, 0)), M["paint"], seg=22, bevel=0.016)
    K.sph(0.026, T((0, 0.04, 0), (0, 0, 0), (1, 0.7, 1)), M["chrome"], seg=12, rings=6)
    return K.export(K.OUT + "steering_wheel.glb")


def decal(kind):
    K.reset()
    M = K.M()
    d = 0.036
    t = T()
    if kind == "chevron":
        K.prism(K.poly_chevron(1), d, t, M["second"], bevel=0.008)
        K.prism(K.poly_chevron(0.8), d * 1.2, t @ T((-0.17, 0, 0)), M["white"], bevel=0.008)
    elif kind == "paw":
        K.cyl(0.11, 0.11, d, t @ T((0, -0.04, 0), (PI / 2, 0, 0), (1.15, 1, 0.9)), M["second"], seg=20, bevel=0.008)
        for k in range(4):
            a = 0.55 + 0.68 * k
            K.cyl(0.045, 0.045, d, t @ T((math.cos(a) * 0.17, 0.03 + math.sin(a) * 0.12, 0), (PI / 2, 0, 0)), M["second"], seg=12, bevel=0.008)
    elif kind == "star":
        K.prism(K.poly_star(5, 0.17, 0.075), d, t, M["second"], bevel=0.008)
        K.prism(K.poly_star(5, 0.1, 0.045), d * 1.25, t, M["white"], bevel=0.007)
    elif kind == "bolt":
        K.prism(K.poly_bolt(0.42), d, t, M["white"], bevel=0.008)
    elif kind == "heart":
        K.prism(K.poly_heart(0.17), d, t, M["second"], bevel=0.009)
        K.prism(K.poly_heart(0.09), d * 1.25, t @ T((0.04, 0.035, 0)), M["white"], bevel=0.007)
    elif kind == "flame":
        K.prism(K.poly_flame(0.9), d, t, M["gold"], bevel=0.008)
        K.prism(K.poly_flame(0.6), d * 1.25, t @ T((0.08, 0, 0)), M["cream"], bevel=0.007)
    elif kind == "leaf":
        K.prism(K.poly_leaf(0.42, 0.17), d, t @ T((0, 0, 0), (0, 0, 0.25)), M["second"], bevel=0.008)
        K.rbox((0.36, 0.012, d * 1.3), 0.005, t @ T((0, 0, 0), (0, 0, 0.25)), M["paint2"], seg=2)
    elif kind == "gear":
        K.prism(K.poly_gear(9, 0.16, 0.12), d, t, M["hazard"], bevel=0.008, seg=1)
        K.cyl(0.055, 0.055, d * 1.3, t @ T((0, 0, 0), (PI / 2, 0, 0)), M["paint"], seg=24, bevel=0.008)
    return K.export(K.OUT + "decal_%s.glb" % kind)


if __name__ == "__main__":
    import os
    os.makedirs(K.OUT, exist_ok=True)
    which = sys.argv[1:] or ["all"]
    if "all" in which or "tyre" in which:
        for s in ("rib", "block", "knobby"):
            tyre(s)
    if "all" in which or "rim" in which:
        for s in ("spokes5", "six", "star", "flower", "turbine", "leaf", "deepdish", "steel", "plain"):
            rim(s)
    if "all" in which or "sw" in which:
        steering_wheel()
    if "all" in which or "decal" in which:
        for s in ("chevron", "paw", "star", "bolt", "heart", "flame", "leaf", "gear"):
            decal(s)
