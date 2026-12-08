"""Rook (mech, grey + blue): stone mechanic. Blender build for Bloop Rally.
Signature: big round smooth pebble head (round 6 cute pass: big dark glossy eyes, soft raised brows,
button nose, small open smile, blush), lime cap worn backwards (peak points back),
brass goggles pushed up on the cap, big chrome wrench slung across the back on a tool belt,
blue overalls with lime straps, thick stone arms, orange work gloves, heavy work boots.
Heavy, wide, round pebble-bellied body type.
Run: python3 tools/blender/racer_rook.py  -> assets/models/racers/rook.glb
"""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import common as C
import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix

V = Vector
C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/rook.glb"

# ------------------------------------------------------------------ materials (15 incl. the shared eye set)
M_STONE = C.skin("stone", "a09c95", 0.82)
M_OVER = C.fabric("overall", "33508a", 0.82)
M_CAP = C.fabric("cap", "b6ff3b", 0.72)
M_GLOVE = C.fabric("glove", "ff8c1f", 0.75)
M_CHROME = C.metal("chrome", (0.93, 0.94, 0.97), 0.12)
M_BRASS = C.metal("brass", "e0a948", 0.22)
M_BOOT = C.plastic("leather", "5b3b26", 0.55)
M_SOLE = C.rubber("sole", (0.08, 0.08, 0.09))
M_MOUTH = C.mat("mouth_3a1020", "3a1020", 0.45)
M_BLUSH = C.skin("blush", "ff8f9a", 0.7)
IRIS = "f29a2e"
M_LENS = C.eye("lens", "49c6f0")

# ------------------------------------------------------------------ own helpers

def _mesh_obj(name, bm, m=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if m is not None:
        C.set_mat(o, m)
    C.shade_smooth(o)
    return o


def _soft_ring(w, th, n_ring):
    """Round-rimmed leaf section (round 8): a thin lens grown outward by a rim radius rho, sampled by NORMAL
    angle at the rim, so the leaf keeps its full centre thickness and dish but its edges are rounded instead
    of knife-thin. Returns [(x, y)] for n_ring = 8 or 12 points, counter-clockwise from the +side edge."""
    rho = min(0.8 * th, 0.45 * w)
    W, H = w - rho, max(th - rho, 0.15 * th)
    a45 = math.atan2(H, W)
    mid = (a45 + math.pi / 2) / 2
    half = [0.0, a45, mid, math.pi / 2, math.pi - mid, math.pi - a45] if n_ring >= 12 else \
        [0.0, a45, math.pi / 2, math.pi - a45]
    pts = []
    for a in half + [math.pi + a for a in half]:
        ca, sa = math.cos(a), math.sin(a)
        nx, ny = H * ca, W * sa
        nl = math.hypot(nx, ny) or 1.0
        pts.append((W * ca + rho * nx / nl, H * sa + rho * ny / nl))
    return pts


def loft(name, frames, ring=10, m=None, cap_start=True, soft=False):
    """frames: list of (center, side_unit, normal_unit, half_width, half_thick, fold).
    Builds a lofted lens cross-section; a frame with half_width 0 becomes a sharp tip.
    soft=True: round-rimmed section (_soft_ring, 8 or 12 points) instead of the knife-edged lens."""
    bm = bmesh.new()
    rows = []
    if soft:
        ring = 12 if ring >= 12 else 8
    for (c, sd, nm, w, th, fold) in frames:
        if w <= 1e-5:
            rows.append([bm.verts.new(c)])
            continue
        row = []
        if soft:
            for x, y in _soft_ring(w, th, ring):
                cx = max(-1.0, min(1.0, x / w))
                row.append(bm.verts.new(c + sd * x + nm * (y + fold * w * (1 - cx * cx))))
            rows.append(row)
            continue
        for j in range(ring):
            a = 2 * math.pi * j / ring
            ca, sa = math.cos(a), math.sin(a)
            off = sd * (w * ca) + nm * (th * sa + fold * w * (1 - ca * ca))
            row.append(bm.verts.new(c + off))
        rows.append(row)
    for k in range(len(rows) - 1):
        A, B = rows[k], rows[k + 1]
        if len(B) == 1:
            for j in range(ring):
                bm.faces.new((A[j], A[(j + 1) % ring], B[0]))
        elif len(A) == 1:
            for j in range(ring):
                bm.faces.new((A[0], B[(j + 1) % ring], B[j]))
        else:
            for j in range(ring):
                bm.faces.new((A[j], A[(j + 1) % ring], B[(j + 1) % ring], B[j]))
    if cap_start and len(rows[0]) > 1:
        bm.faces.new(list(reversed(rows[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _mesh_obj(name, bm, m)


def leaf(name, base, d, n, length, width, bend=0.25, thick=0.008, fold=0.22, p=0.55, q=0.85,
         steps=14, ring=10, m=None, twist=0.0):
    """Pointed leaf from base along d, face normal n, midrib curling toward n by bend*length."""
    base, d, n = V(base), V(d).normalized(), V(n)
    n = (n - d * n.dot(d)).normalized()
    sd = d.cross(n).normalized()
    fmax = max((t ** p) * ((1 - t) ** q) for t in [i / 200 for i in range(201)])
    frames = []
    for i in range(steps + 1):
        t = i / steps
        c = base + d * (length * t) + n * (bend * length * t * t)
        tan = (d + n * (2 * bend * t)).normalized()
        nn = (n - tan * n.dot(tan)).normalized()
        ss = tan.cross(nn).normalized()
        if twist:
            q_ = Matrix.Rotation(twist * t, 3, tan)
            ss, nn = q_ @ ss, q_ @ nn
        w = width * 0.5 * ((t ** p) * ((1 - t) ** q) / fmax + 0.18 * (1 - t) ** 2)
        if i == steps:
            w = 0.0
        frames.append((c, ss, nn, w, thick * (1 - 0.75 * t) + 0.002, fold))
    return loft(name, frames, ring, m)


def sweep(name, pts, radii, ring=10, m=None):
    """Round tube along pts with per-point radius; both ends closed with a rounded tip."""
    pts = [V(p) for p in pts]
    frames = []
    ref = V((0.0, 0.0, 1.0))
    # rounded start
    t0 = (pts[1] - pts[0]).normalized()
    frames_pts = [(pts[0] - t0 * radii[0], 0.0)]
    frames_pts += [(pts[0] - t0 * radii[0] * 0.7, radii[0] * 0.71)]
    frames_pts += list(zip(pts, radii))
    t1 = (pts[-1] - pts[-2]).normalized()
    frames_pts += [(pts[-1] + t1 * radii[-1] * 0.7, radii[-1] * 0.71), (pts[-1] + t1 * radii[-1], 0.0)]
    P = [f[0] for f in frames_pts]
    for i, (c, r) in enumerate(frames_pts):
        a = P[max(i - 1, 0)]
        b = P[min(i + 1, len(P) - 1)]
        tan = (b - a).normalized()
        if abs(tan.dot(ref)) > 0.95:
            ref = V((1.0, 0.0, 0.0))
        sd = tan.cross(ref).normalized()
        nm = sd.cross(tan).normalized()
        frames.append((c, sd, nm, r, r, 0.0))
    return loft(name, frames, ring, m, cap_start=False)


def ellip(loc, radii, axes=None, m=None, name=None, seg=24, rings=12):
    """Ellipsoid with radii along the given axes (3 unit vectors) or world axes."""
    s = C.sphere((0, 0, 0), 1.0, m=m, name=name, seg=seg, rings=rings)
    R = Matrix.Identity(3)
    if axes is not None:
        R = Matrix((axes[0], axes[1], axes[2])).transposed()
    s.matrix_world = Matrix.Translation(V(loc)) @ R.to_4x4() @ Matrix.Diagonal((*radii, 1.0))
    return s


def _bent_half_ellipsoid(loc, n, w, d, h, curve, m, seg=24, rings=12, keep_top=False, skew=0.0):
    """Half ellipsoid cut flat at its equator, then bent so the cut edge smiles (corners up by curve*h)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    bmesh.ops.scale(bm, vec=(w, d, h), verts=bm.verts)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    res = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=(0, 0, 0), plane_no=(0, 0, 1),
                                 clear_outer=not keep_top, clear_inner=keep_top)
    cut = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    bmesh.ops.edgenet_fill(bm, edges=cut)
    for v in bm.verts:
        v.co.z += curve * h * (v.co.x / w) ** 2 + skew * h * (v.co.x / w)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _mesh_obj("half", bm, m)
    n = V(n).normalized()
    sd = V((1, 0, 0))
    up = sd.cross(n).normalized()
    o.matrix_world = Matrix.Translation(V(loc)) @ Matrix((sd, n, up)).transposed().to_4x4()
    return o




# ------------------------------------------------------------------ cute face kit (round 6: chibi toy faces)

def surf_y(obj, x, z, y0=2.0):
    """Front surface of a (world-space) head mesh at (x, z): ray cast from the front toward -Y."""
    bpy.context.view_layer.update()
    mi = obj.matrix_world.inverted()
    o = mi @ V((x, y0, z))
    d = (mi.to_3x3() @ V((0, -1, 0))).normalized()
    ok, loc, nrm, _ = obj.ray_cast(o, d)
    if not ok:
        return None
    return (obj.matrix_world @ loc).y


def cute_eye(name, loc, r, iris_col, look=(0, 1, 0), squash=(0.8, 0.5, 1.1), pupil_k=0.72, iris_k=0.93,
             seg=32, hi=0.34):
    """Big glossy toy eye as ONE smooth ellipsoid cap whose faces are split into a big dark pupil, a coloured
    iris ring and white by polar bands (rings sit exactly on the pupil/iris/white boundaries, so the edges are
    crisp ellipses and nothing is layered: no depth fighting at chase distance). Pupil spans pupil_k of the
    eye's width, iris ring out to iris_k. One big highlight up-outside and a small one on the other upper side,
    both small raised beads."""
    loc = V(loc)
    q = V((0, 1, 0)).rotation_difference(V(look).normalized())
    w, d, h = r * squash[0], r * squash[1], r * squash[2]
    tp, ti = math.asin(pupil_k), math.asin(iris_k)
    thetas = [0.0, tp * 0.3, tp * 0.55, tp * 0.78, tp, tp + (ti - tp) * 0.5, ti, ti + 0.17, 1.62, 1.85, 2.05]
    bm = bmesh.new()
    pole = bm.verts.new((0.0, d, 0.0))
    rows = [[pole]]
    for th in thetas[1:]:
        row = []
        for j in range(seg):
            ph = 2 * math.pi * j / seg
            row.append(bm.verts.new((w * math.sin(th) * math.cos(ph), d * math.cos(th), h * math.sin(th) * math.sin(ph))))
        rows.append(row)
    for k in range(len(rows) - 1):
        mid = 0.5 * (thetas[k] + thetas[k + 1])
        mi = 2 if mid < tp else (1 if mid < ti else 0)
        A, B = rows[k], rows[k + 1]
        for j in range(seg):
            if len(A) == 1:
                fc = bm.faces.new((A[0], B[j], B[(j + 1) % seg]))
            else:
                fc = bm.faces.new((A[j], B[j], B[(j + 1) % seg], A[(j + 1) % seg]))
            fc.material_index = mi
            fc.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in (C.eye("white_fbfaf6", "fbfaf6"), C.eye("iris_" + iris_col, iris_col), C.eye("pupil", "120e18")):
        me.materials.append(m)
    eo = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(eo)
    eo.matrix_world = Matrix.Translation(loc) @ q.to_matrix().to_4x4()
    parts = [eo]
    m_hi = C.mat("glow_highlight", "ffffff", 0.1, emit=1.5)
    for (hx, hz, hr) in ((0.26, 0.3, hi), (-0.26, 0.36, hi * 0.42)):
        yy = d * math.sqrt(max(0.0, 1.0 - hx * hx - hz * hz))
        rr = hr * w
        o = C.sphere((0, 0, 0), 1.0, m=m_hi, seg=12, rings=6)
        o.matrix_world = Matrix.Translation(loc) @ q.to_matrix().to_4x4() @ \
            Matrix.Translation(V((hx * w, yy, hz * h))) @ Matrix.Diagonal((rr, rr * 0.4, rr * 1.1, 1))
        parts.append(o)
    e = C.join(parts, name)
    C.pivot_to(e, loc)
    return e


def soft_brow(name, head_obj, a, b, r, m, arch=0.02, lift=0.004, n=7):
    """Thin softly arched brow that hugs the head surface from a=(x,z) to b=(x,z)."""
    pts, rad = [], []
    for i in range(n):
        t = i / (n - 1)
        x = a[0] + (b[0] - a[0]) * t
        z = a[1] + (b[1] - a[1]) * t + arch * 4 * t * (1 - t)
        y = surf_y(head_obj, x, z) + lift
        pts.append(V((x, y, z)))
        rad.append(r * (0.55 + 0.45 * math.sin(math.pi * t)))
    return sweep(name, pts, rad, ring=8, m=m)


def small_smile(name, center, n, width, height, curve, m_in, m_tongue):
    """Small open 'D' smile: dark bowl cut flat on top (corners turned up) with a little tongue. No teeth."""
    n = V(n).normalized()
    c = V(center)
    up = V((1, 0, 0)).cross(n).normalized()
    bowl = _bent_half_ellipsoid(c, n, width / 2, 0.016, height, curve, m_in)
    tongue = ellip(c + n * 0.008 - up * height * 0.6, (width * 0.27, 0.014, height * 0.32), (V((1, 0, 0)), n, up),
                   m=m_tongue, seg=16, rings=8)
    j = C.join([bowl, tongue], name)
    C.pivot_to(j, c)
    return j


def flat_strap(name, pts, width, thick, side, m):
    """Flat band through pts; width measured along `side` (kept perpendicular to the path)."""
    pts = [V(p) for p in pts]
    frames = []
    for i, c in enumerate(pts):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        tan = (b - a).normalized()
        sd = (V(side) - tan * V(side).dot(tan)).normalized()
        nm = tan.cross(sd).normalized()
        frames.append((c, sd, nm, width / 2, thick / 2, 0.0))
    return loft(name, frames, 8, m, soft=True)          # flat band with fully rounded edges


def big_glove(name, P, s, wrist, m, cuff_m, k=1.2):
    """Chunky work glove gripping the wheel rim at P (C.soft_glove: swelling back of the hand, four separate
    thick round-tipped fingers, thumb over the top) with a flared gauntlet cuff with rolled, filleted rims."""
    P = V(P)
    O = V((s, 0, 0))
    W = (V(wrist) - P).normalized()
    g = C.soft_glove(name, P, s, m, k=k, tris=400)
    cb = P + O * 0.045 * k + W * 0.085 * k
    cuff = C.puck(cb + W * 0.0075 * k, W, 0.06 * k, 0.085 * k, m=cuff_m, name=name + "_cuff", seg=16, fillet=0.55,
                  r_top=0.072 * k)
    return g, cuff


# ------------------------------------------------------------------ hierarchy
racer = C.node("Racer", (0, 0, 0))
body = C.node("Body", (0, 0, 0), racer)
NECK = V((0, 0.0, 0.62))
head = C.node("Head", NECK, racer)

# ------------------------------------------------------------------ body: round, soft pebble belly in overalls, stone shoulders
tb = [C.lathe([(0.0, 0.0), (0.17, 0.01), (0.25, 0.06), (0.285, 0.15), (0.28, 0.25), (0.25, 0.34), (0.2, 0.42),
               (0.14, 0.49), (0.0, 0.52)], loc=(0, -0.02, 0.02), scale=(1.0, 0.78, 1.0), seg=40),
      ellip((0, 0.07, 0.2), (0.23, 0.16, 0.16)),                     # round belly swell
      ellip((0, 0.09, 0.4), (0.16, 0.08, 0.11)),                     # soft bib front
      ellip((0, -0.13, 0.4), (0.15, 0.07, 0.1))]                     # soft back panel
for s in (-1, 1):
    tb.append(C.tube([(s * 0.12, 0.02, 0.12), (s * 0.155, 0.34, 0.24), (s * 0.165, 0.58, 0.14)],
                     [0.1, 0.085, 0.075], sides=16))                # trouser legs
torso = C.sculpt(tb, "Overalls", M_OVER, voxel=0.009, smooth=6, target_tris=1150)
C.set_parent(torso, body)
# rounded patch pocket on the bib
pocket = C.sculpt([ellip((0, 0.165, 0.405), (0.075, 0.018, 0.05))], "Pocket", M_OVER, voxel=0.006, smooth=3,
                  target_tris=160)
C.set_parent(pocket, body)

su = [ellip((0, -0.02, 0.43), (0.3, 0.16, 0.14)),
      C.capsule((0, -0.02, 0.48), (0, 0.0, 0.68), 0.12, 0.11, seg=16)]
for s in (-1, 1):
    su.append(ellip((s * 0.285, -0.02, 0.45), (0.12, 0.12, 0.11)))                     # shoulder boulders
    su.append(C.tube([(s * 0.3, -0.02, 0.42), (s * 0.36, 0.1, 0.32), (s * 0.34, 0.25, 0.32),
                      (s * 0.24, 0.39, 0.42)], [0.085, 0.07, 0.08, 0.075], sides=16))   # thick arms, swollen forearms
    su.append(ellip((s * 0.33, 0.22, 0.33), (0.075, 0.1, 0.075)))                       # forearm swell
stone = C.sculpt(su, "StoneBody", M_STONE, voxel=0.009, smooth=4, target_tris=1400)
C.set_parent(stone, body)

# overall straps over the shoulders (lime) + chrome buttons
straps = []
for s in (-1, 1):
    straps.append(flat_strap("strap", [(s * 0.11, 0.17, 0.49), (s * 0.13, 0.13, 0.56), (s * 0.14, 0.02, 0.585),
                                       (s * 0.13, -0.12, 0.56), (s * 0.11, -0.19, 0.48)],
                             0.06, 0.016, (1, 0, 0), M_CAP))
    straps.append(ellip((s * 0.11, 0.175, 0.49), (0.022, 0.011, 0.022), m=M_CHROME, seg=14, rings=8))  # domed button
strp = C.join(straps, "Straps")
C.set_parent(strp, body)

# tool belt: a diagonal leather band around the barrel holding the wrench on the back
band = []
for i in range(31):
    th = 2 * math.pi * i / 30
    band.append((0.282 * math.cos(th), -0.02 + 0.215 * math.sin(th), 0.3 + 0.09 * math.cos(th)))
bl = sweep("Belt", band, [0.017] * len(band), ring=10, m=M_BOOT)
C.set_parent(bl, body)

# big chrome wrench across the back
t = math.radians(-38)
A = V((math.cos(t), 0, math.sin(t)))
B = V((-math.sin(t), 0, math.cos(t)))
Cn = V((0, -1, 0))
WC = V((0.0, -0.255, 0.38))
jaw = []
for i in range(15):
    a = math.radians(40 + 280 * i / 14)
    jaw.append((0.3 + 0.085 * math.cos(a), 0.085 * math.sin(a)))
for i in range(9):
    a = math.radians(320 - 280 * i / 8)
    jaw.append((0.3 + 0.045 * math.cos(a) + 0.02, 0.045 * math.sin(a)))
wj = C.extrude_poly(jaw, 0.035)
wh = C.extrude_poly([(-0.24, -0.026), (0.23, -0.03), (0.23, 0.03), (-0.24, 0.026)], 0.028)
wr = C.torus((-0.29, 0, 0), 0.05, 0.02, seg=28, rseg=10)
C.shade_smooth(wr)
for o_ in (wj, wh):
    C.soften_hard(o_, 0.0105, segments=2, angle=30)      # fully rounded rims on the flat jaw and handle
wrench = C.join([wj, wh, wr], "Wrench")
wrench.matrix_world = Matrix.Translation(WC) @ Matrix((A, B, Cn)).transposed().to_4x4()
C.set_mat(wrench, M_CHROME)
C.set_parent(wrench, body)

# gloves
for s, nm in ((1, "R"), (-1, "L")):
    g, cf = big_glove("Glove_" + nm, (s * 0.13, 0.5, 0.46), s, (s * 0.24, 0.39, 0.42), M_GLOVE, M_GLOVE, k=1.2)
    C.set_parent(g, body)
    C.set_parent(cf, body)

# chunky work boots: bulbous toe, thick lugged sole
for s, nm in ((1, "R"), (-1, "L")):
    x = s * 0.17
    bp = [ellip((x + s * 0.005, 0.71, 0.075), (0.09, 0.1, 0.07)),
          ellip((x, 0.6, 0.095), (0.08, 0.08, 0.09)),
          C.cyl((x, 0.6, 0.15), 0.078, 0.08, seg=24)]
    bp.append(ellip((x + s * 0.005, 0.735, 0.058), (0.092, 0.08, 0.045)))   # broad, low toe box
    boot = C.sculpt_fine(bp, "Boot_" + nm, M_BOOT, voxel=0.0045, target_tris=460, relax_iters=10, relax_factor=0.9)
    C.set_parent(boot, body)
    # thick rubber sole: flat underneath, broad round toe, every rim filleted
    sole = C.round_slab(C.foot_outline(0.0, 0.145, 0.15, 0.084, 0.094), 0.048, m=M_SOLE, name="Sole_" + nm,
                        loc=(x + s * 0.004, 0.665, 0.022), segments=2, smooth_outline=2)
    C.set_parent(sole, body)

# ------------------------------------------------------------------ head: big round smooth pebble, chubby low cheeks
HC = V((0, 0.03, 0.85))
hp = [ellip(HC, (0.31, 0.255, 0.275), seg=40, rings=20),
      ellip(HC + V((0, 0.025, -0.1)), (0.29, 0.235, 0.17), seg=32, rings=16)]   # soft pebble bottom
for s in (-1, 1):
    hp.append(ellip(HC + V((s * 0.15, 0.14, -0.1)), (0.13, 0.1, 0.1)))         # chubby cheeks
headm = C.sculpt(hp, "HeadMesh", M_STONE, voxel=0.007, smooth=8, target_tris=1800)

# face: big dark glossy eyes set low and wide, soft raised brows, button nose, small happy smile, blush
EZ = HC.z - 0.01
for s, nm in ((1, "Eye_R"), (-1, "Eye_L")):
    ex = s * 0.13
    r = 0.1
    sq = (0.78, 0.5, 1.06)
    ey = surf_y(headm, ex, EZ) - 0.5 * r * sq[1]
    e = cute_eye(nm, (ex, ey, EZ), r, IRIS, look=(s * 0.16, 1, 0.04), squash=sq)
    C.set_parent(e, head)
brows = [soft_brow("bR", headm, (0.08, EZ + 0.148), (0.18, EZ + 0.138), 0.0095, M_MOUTH, arch=0.02),
         soft_brow("bL", headm, (-0.08, EZ + 0.148), (-0.18, EZ + 0.138), 0.0095, M_MOUTH, arch=0.02)]
br = C.join(brows, "Brows")
C.set_parent(br, head)
NZ = HC.z - 0.07
nose = ellip((0, surf_y(headm, 0, NZ) - 0.006, NZ), (0.026, 0.018, 0.02), m=M_MOUTH, name="Nose", seg=16, rings=8)
C.set_parent(nose, head)
MZ = HC.z - 0.125
mo = small_smile("Mouth", (0, surf_y(headm, 0, MZ) - 0.006, MZ), V((0, 1, -0.3)), 0.1, 0.044, 0.55, M_MOUTH, M_BLUSH)
C.set_parent(mo, head)
cheek_parts = []
for s in (-1, 1):
    bx, bz = s * 0.215, HC.z - 0.1
    by = surf_y(headm, bx, bz) - 0.006
    nrm = V((s * 0.8, 1, 0)).normalized()
    cheek_parts.append(ellip((bx, by, bz), (0.042, 0.012, 0.028), m=M_BLUSH, seg=18, rings=8,
                             axes=(V((1, -s * 0.8, 0)).normalized(), nrm, V((0, 0, 1)))))
C.set_parent(C.join(cheek_parts, "Cheeks"), head)
C.set_parent(headm, head)

# lime cap worn backwards, tipped back a little: dome over the crown, peak pointing back, top button
TILT = Matrix.Rotation(math.radians(10), 4, "X")
CT = HC + V((0, -0.02, 0.135))
CS = 0.9
cap = C.lathe([(0.0, 0.19), (0.07 * CS, 0.189), (0.14 * CS, 0.184), (0.19 * CS, 0.176), (0.23 * CS, 0.163),
               (0.265 * CS, 0.143), (0.29 * CS, 0.118), (0.31 * CS, 0.085), (0.325 * CS, 0.045), (0.333 * CS, 0.012),
               (0.3345 * CS, -0.001), (0.3325 * CS, -0.011), (0.326 * CS, -0.018), (0.316 * CS, -0.021), (0.0, -0.02)],
              seg=32)                                     # rolled, rounded lower rim (no hard lip)
cap.matrix_world = Matrix.Translation(CT) @ TILT @ Matrix.Diagonal((1.0, 0.83, 1.0, 1.0))
capm = C.join([cap, C.sphere(CT + TILT.to_3x3() @ V((0, 0, 0.19)), 0.03, (1, 1, 0.6), seg=16, rings=8)], "Cap")
C.set_mat(capm, M_CAP)
pf = []
nst = 14
for i in range(nst + 1):
    t = i / nst
    c = V((0, -0.165 - 0.26 * t, 0.012 - 0.05 * t * t))
    w = 0.225 * math.sqrt(max(0.0, 1.0 - t ** 2.2)) if i < nst else 0.0
    pf.append((CT + TILT.to_3x3() @ c, V((1, 0, 0)), TILT.to_3x3() @ V((0, 0.17 * t, 1)).normalized(), w, 0.011, 0.13))
peak = loft("Peak", pf, 12, M_CAP, soft=True)        # round-rimmed peak (no knife edge)
capm = C.join([capm, peak], "Cap")
C.set_parent(capm, head)

# goggles pushed up on the cap's front, leather strap around the cap
gp = []
for s in (-1, 1):
    gc = CT + TILT.to_3x3() @ V((s * 0.1, 0.226, 0.085))
    gn = (TILT.to_3x3() @ V((s * 0.2, 1, 0.45))).normalized()
    q = V((0, 0, 1)).rotation_difference(gn)
    rim = C.torus((0, 0, 0), 0.056, 0.018, seg=24, rseg=10)
    rim.matrix_world = Matrix.Translation(gc) @ q.to_matrix().to_4x4()
    cupb = C.puck(gc - gn * 0.022, gn, 0.063, 0.045, seg=18, fillet=0.5, r_top=0.056)
    g1 = C.join([rim, cupb], "gog")
    C.set_mat(g1, M_BRASS)
    gp.append(g1)
    lens = C.sphere((0, 0, 0), 0.052, m=M_LENS, seg=18, rings=8)
    lens.matrix_world = Matrix.Translation(gc + gn * 0.004) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((1, 1, 0.3, 1))
    gp.append(lens)
bc = CT + TILT.to_3x3() @ V((0, 0.235, 0.08))
gp.append(C.capsule(bc - V((0.045, 0, 0)), bc + V((0.045, 0, 0)), 0.013, seg=14, m=M_BRASS))
gog = C.join(gp, "Goggles")
C.set_parent(gog, head)
ring = []
for i in range(32):
    th = 2 * math.pi * i / 32
    ring.append(CT + TILT.to_3x3() @ V((0.284 * math.sin(th), 0.236 * math.cos(th), 0.075)))
ring.append(ring[0])
gs = flat_strap("GoggleStrap", ring, 0.03, 0.012, TILT.to_3x3() @ V((0, 0, 1)), M_BOOT)
C.set_parent(gs, head)

# spend fewer triangles on the big smooth sculpts (their smooth normals are baked back on)
C.lighten(headm, 2350)
C.lighten(stone, 1750)
C.lighten(torso, 1300)
C.smooth_all(exclude=("Wrench",))
for m_ in list(bpy.data.materials):
    if m_.users == 0:
        bpy.data.materials.remove(m_)
if os.environ.get("DBG"):
    for o in sorted(bpy.context.scene.objects, key=lambda o: -C.tri_count(o) if o.type == "MESH" else 0):
        if o.type == "MESH":
            print("  %-16s %6d  %s" % (o.name, C.tri_count(o), [m.name for m in o.data.materials]))
C.export_glb(OUT)
