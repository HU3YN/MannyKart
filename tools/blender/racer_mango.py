"""Mango: orange lop-eared puffball. Round pear body pressed into the seat, big round head with full cheeks,
small cream snout, button nose, big dark eyes, small open smile with one buck tooth, wide floppy ears (Wob_Ear_L/R), red knitted scarf with
trailing tails (Wob_Scarf), fluffy cream-tipped tail (Wob_Tail), cream paw gloves with teal wristbands.
Run: python3 tools/blender/racer_mango.py  ->  assets/models/racers/mango.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
import bmesh
from mathutils import Vector, Matrix
import common as C

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/mango.glb"


# ------------------------------------------------------------------ local helpers


def rbox(loc, half, e=0.4, cuts=8, taper=None, rot=(0, 0, 0), m=None, name=None):
    """Rounded box (superellipsoid) with even quads. half = half sizes; e < 1 boxier, 1 = ellipsoid.
    taper = (ky_back, kz_back): x/z scale factor at the back face (-y), 1 at the front."""
    me = bpy.data.meshes.new("rbox")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        d = v.co.normalized()
        p = Vector([math.copysign(abs(c) ** e, c) for c in d])
        x, y, z = p.x * half[0], p.y * half[1], p.z * half[2]
        if taper is not None:
            t = (1.0 - p.y) * 0.5  # 0 front, 1 back
            x *= 1.0 + (taper[0] - 1.0) * t
            z *= 1.0 + (taper[1] - 1.0) * t
        v.co = Vector((x, y, z))
    bm.to_mesh(me)
    bm.free()
    o = C._link(bpy.data.objects.new("rbox", me))
    o.location = Vector(loc)
    o.rotation_euler = rot
    if name:
        o.name = name
    if m is not None:
        C.set_mat(o, m)
    C.shade_smooth(o)
    return o


def orient(obj, a, b):
    """Place an object built along local +Z with its base at a, pointing to b (length preserved)."""
    a, b = Vector(a), Vector(b)
    q = Vector((0, 0, 1)).rotation_difference((b - a).normalized())
    obj.matrix_world = Matrix.Translation(a) @ q.to_matrix().to_4x4()
    return obj


def bellows(a, b, r_out, r_in, folds, m=None, name=None):
    L = (Vector(b) - Vector(a)).length
    prof = [(r_in * 0.9, 0.0)]
    n = folds * 2
    for i in range(n + 1):
        prof.append((r_out if i % 2 else r_in, L * i / n))
    prof.append((r_in * 0.9, L))
    o = C.lathe(prof, m=m, name=name, seg=20)
    C.shade_smooth(o)
    return orient(o, a, b)


def helix(a, b, radius, turns, n=60):
    a, b = Vector(a), Vector(b)
    pts = []
    for i in range(n + 1):
        t = i / n
        ang = t * turns * 2 * math.pi
        pts.append(a + (b - a) * t + Vector((math.cos(ang) * radius, math.sin(ang) * radius, 0)))
    return pts


def sweep(points, radii, sides=8, m=None, name=None):
    """Plain swept tube (no sphere caps) through points with per-point radius; cheap for springs."""
    pts = [Vector(p) for p in points]
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * len(pts)
    me = bpy.data.meshes.new("sweep")
    bm = bmesh.new()
    rings = []
    prev_n = None
    for i, p in enumerate(pts):
        tg = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev_n is None:
            ref = Vector((0, 0, 1)) if abs(tg.z) < 0.9 else Vector((1, 0, 0))
            nrm = tg.cross(ref).normalized()
        else:
            nrm = (prev_n - tg * prev_n.dot(tg)).normalized()
        prev_n = nrm
        bn = tg.cross(nrm)
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            ring.append(bm.verts.new(p + (nrm * math.cos(a) + bn * math.sin(a)) * radii[i]))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(sides):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = C._link(bpy.data.objects.new(name or "sweep", me))
    if m is not None:
        C.set_mat(o, m)
    return C.shade_smooth(o)


def catmull(points, sub=3):
    P = [Vector(p) for p in points]
    if len(P) < 3:
        return P
    out = []
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(sub):
            t = k / sub
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(P[-1])
    return out


def sausage(points, r0, r1=None, sides=10, sub=3, caps=3, m=None, name=None, bulge=0.0):
    """Smooth tube along a Catmull-Rom path with hemispherical caps (cheap rounded finger / limb / tail).
    Radius goes r0 -> r1; bulge adds a mid-length swell (fraction of radius)."""
    r1 = r0 if r1 is None else r1
    P = catmull(points, sub)
    n = len(P)
    R = [(r0 + (r1 - r0) * i / (n - 1)) * (1 + bulge * math.sin(math.pi * i / (n - 1))) for i in range(n)]
    t0 = (P[1] - P[0]).normalized()
    t1 = (P[-1] - P[-2]).normalized()
    pre, prer, post, postr = [], [], [], []
    for j in range(caps, 0, -1):
        a = (j / (caps + 0.35)) * math.pi / 2
        pre.append(P[0] - t0 * R[0] * math.sin(a))
        prer.append(R[0] * math.cos(a))
    for j in range(1, caps + 1):
        a = (j / (caps + 0.35)) * math.pi / 2
        post.append(P[-1] + t1 * R[-1] * math.sin(a))
        postr.append(R[-1] * math.cos(a))
    return sweep(pre + P + post, prer + R + postr, sides=sides, m=m, name=name)


def glove(name, grip, side, m, cuff_m, fore, k=1.12):
    """Chunky toy paw-glove closed round the wheel rim at `grip` (C.soft_glove: swelling back of the hand, four
    separate thick fingers with round tips, thumb on the driver side) and a soft rolled wristband flaring toward
    the hand. side = +1 right, -1 left. fore = forearm direction (wrist -> grip). Returns (glove, cuff)."""
    G = Vector(grip)
    rad = Vector((side, 0, 0))
    n = Vector((0, -math.cos(math.radians(25)), math.sin(math.radians(25))))
    g = C.soft_glove(name, G, side, m, k=k, tris=480)
    f = Vector(fore).normalized()
    wrist = G + (rad * 0.04 + n * 0.06 - f * 0.05) * k
    cuff = C.puck(wrist + f * 0.005 * k, f, 0.044 * k, 0.05 * k, m=cuff_m, name=name + "_cuff", seg=16, fillet=0.5,
                  r_top=0.056 * k)
    return g, cuff


def shoe(name, ankle, side, m_upper, m_sole):
    """Chunky sneaker: bulbous toe, rounded heel, thick sole that follows the footprint."""
    A = Vector(ankle)
    up = [C.sphere(A + Vector((side * 0.004, 0.075, -0.008)), 0.074, (1.0, 1.2, 0.8), seg=20, rings=10),
          C.sphere(A + Vector((0, -0.005, 0.0)), 0.058, seg=20, rings=10),
          C.sphere(A + Vector((0, 0.0, 0.045)), 0.045, seg=16, rings=8)]
    up.append(C.sphere(A + Vector((side * 0.004, 0.1, -0.03)), 0.07, (1.05, 1.1, 0.55), seg=20, rings=10))  # broad toe
    u = C.sculpt_fine(up, name, m_upper, voxel=0.004, target_tris=380, relax_iters=10, relax_factor=1.0)
    # thick sole: flat underneath, broad round toe, every rim filleted
    sole = C.round_slab(C.foot_outline(0.0, 0.072, 0.165, 0.062, 0.08), 0.04, m=m_sole, name=name + "_sole",
                        loc=(A.x + side * 0.004, A.y, A.z - 0.058), segments=3, smooth_outline=2)
    return u, sole


def spike(base, tip, r, m=None, name=None, seg=8, bend=0.0):
    """Organic cone from a wide base to a real point (convex profile), e.g. fur tufts, leaf tips, horns."""
    a, b = Vector(base), Vector(tip)
    L = (b - a).length
    prof = [(0.0, -r * 0.3)] + [(r * (1 - u) ** 1.25 * (1 + 0.15 * math.sin(math.pi * u)), L * u) for u in [i / 8 for i in range(8)]] + [(0.0, L)]
    o = C.lathe(prof, m=m, name=name, seg=seg)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(o.data)
    bm.free()
    C.shade_smooth(o)
    return orient(o, a, b)


def chain(points, radii, flat=(1, 1, 1), sub=3):
    """Spheres along a smooth path (for sculpt input): flat = per-sphere scale (local x, y, z)."""
    P = catmull(points, sub)
    n = len(P)
    out = []
    for i, p in enumerate(P):
        f = i / (n - 1)
        k = f * (len(radii) - 1)
        j = min(int(k), len(radii) - 2)
        r = radii[j] + (radii[j + 1] - radii[j]) * (k - j)
        out.append(C.sphere(p, r, flat, seg=16, rings=8))
    return out


def sculpt2(objs, name, m=None, voxel=None, target_tris=3000, smooth=6, factor=0.5, probe=0.012):
    """Like C.sculpt (fuse primitives into one seamless filleted surface) but remeshes the original primitives
    only once, straight at the voxel size that meets the triangle budget: an even quad grid with no wobble
    from re-remeshing an already voxelised surface. `voxel` is ignored (kept for call compatibility)."""
    obj = C.join(list(objs), name) if isinstance(objs, (list, tuple)) else objs
    obj.name = name
    cp = obj.copy()
    cp.data = obj.data.copy()
    C._link(cp)
    rm = cp.modifiers.new("probe", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = probe
    rm.adaptivity = 0.0
    C._apply_mod(cp, rm)
    area = sum(p.area for p in cp.data.polygons)
    me = cp.data
    bpy.data.objects.remove(cp, do_unlink=True)
    bpy.data.meshes.remove(me)
    bpy.context.view_layer.update()
    # coarse even quad grid, relaxed, then one Catmull-Clark level: smooth curvature, no voxel wobble
    v = max(0.0025, math.sqrt(area / (target_tris / 1.45 / 2.0)))
    rm = obj.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = v
    rm.adaptivity = 0.0
    C._apply_mod(obj, rm)
    if smooth > 0:
        sm = obj.modifiers.new("smooth", "SMOOTH")
        sm.iterations = smooth
        sm.factor = factor
        C._apply_mod(obj, sm)
    C.shade_smooth(obj)
    if m is not None:
        C.set_mat(obj, m)
    return obj


def eye2(name, loc, r, iris_col, look=(0.0, 1.0, 0.0), squash=(0.9, 0.6, 1.15), iris_k=0.68, pupil_k=0.42,
         white="fbfaf6", lid_m=None, lid_angle=0.0, lid_drop=0.0, parent=None, seg=24):
    """C.make_eye with a lighter mesh (seg) and an optional upper lid in any material: lid_angle tilts the lid
    (+ = determined, inner corner low), lid_drop lowers it over the eye (0 open .. 0.5 half closed)."""
    loc = Vector(loc)
    q = Vector((0, 1, 0)).rotation_difference(Vector(look).normalized())
    R = q.to_matrix().to_4x4()

    def P(v):
        return loc + q @ Vector(v)
    parts = []
    w = C.sphere((0, 0, 0), r, m=C.eye("white_" + white, white), seg=seg, rings=seg // 2)
    w.matrix_world = Matrix.Translation(loc) @ R @ Matrix.Diagonal((*squash, 1))
    parts.append(w)
    fy = r * squash[1]
    ir = r * min(squash[0], squash[2]) * iris_k
    iris = C.sphere((0, 0, 0), ir, (1, 0.32, 1), m=C.eye("iris_" + iris_col, iris_col), seg=seg - 6, rings=(seg - 6) // 2)
    iris.matrix_world = Matrix.Translation(P((0, fy * 0.93, 0))) @ R @ Matrix.Diagonal((1, 0.32, 1, 1))
    parts.append(iris)
    pu = C.sphere((0, 0, 0), ir * pupil_k / iris_k * 0.95, (1, 0.3, 1), m=C.eye("pupil", "120e18"), seg=12, rings=6)
    ifront = fy * 0.93 + ir * 0.32              # front of the iris lens: pupil and glints sit on it, never inside
    pu.matrix_world = Matrix.Translation(P((0, ifront - ir * 0.1, 0))) @ R @ Matrix.Diagonal((1, 0.3, 1, 1))
    parts.append(pu)
    for (hx, hz, hr) in ((0.32, 0.36, 0.28), (-0.22, -0.3, 0.13)):
        h = C.sphere((0, 0, 0), ir * hr, (1, 0.35, 1), m=C.mat("glow_highlight", "ffffff", 0.1, emit=1.5), seg=10, rings=5)
        h.matrix_world = Matrix.Translation(P((ir * hx, ifront + ir * 0.02, ir * hz))) @ R @ Matrix.Diagonal((1, 0.35, 1, 1))
        parts.append(h)
    if lid_m is not None:
        lid = C.sphere((0, 0, 0), r * 1.08, (squash[0], squash[1], squash[2] * 0.62), m=lid_m, seg=seg, rings=seg // 2)
        lid.matrix_world = (Matrix.Translation(P((0, 0, r * squash[2] * (0.34 - lid_drop)))) @ R
                            @ Matrix.Rotation(lid_angle, 4, "Y"))
        parts.append(lid)
    e = C.join(parts, name)
    C.shade_smooth(e)
    C.pivot_to(e, loc)
    if parent is not None:
        C.set_parent(e, parent)
    return e


def brow2(name, a, b, r, m, arch=0.015, parent=None):
    """Chunky tapered brow (cheap sweep): thick at the inner end a, thinner at the outer end b."""
    a, b = Vector(a), Vector(b)
    mid = (a + b) / 2 + Vector((0, 0, arch))
    o = sausage([a, mid, b], r, r * 0.7, sides=8, sub=3, bulge=0.15, m=m, name=name)
    if parent is not None:
        C.set_parent(o, parent)
    return o


def tube_r(points, radii, sides=12, sub=3, caps=3, m=None, name=None):
    """Smooth capped tube along a Catmull-Rom path with a radius per control point (ears, tails, ribbons)."""
    P = catmull(points, sub)
    n = len(P)
    R = []
    for i in range(n):
        k = i / (n - 1) * (len(radii) - 1)
        j = min(int(k), len(radii) - 2)
        R.append(radii[j] + (radii[j + 1] - radii[j]) * (k - j))
    t0 = (P[1] - P[0]).normalized()
    t1 = (P[-1] - P[-2]).normalized()
    pre, prer, post, postr = [], [], [], []
    for j in range(caps, 0, -1):
        a = (j / (caps + 0.35)) * math.pi / 2
        pre.append(P[0] - t0 * R[0] * math.sin(a))
        prer.append(R[0] * math.cos(a))
    for j in range(1, caps + 1):
        a = (j / (caps + 0.35)) * math.pi / 2
        post.append(P[-1] + t1 * R[-1] * math.sin(a))
        postr.append(R[-1] * math.cos(a))
    return sweep(pre + P + post, prer + R + postr, sides=sides, m=m, name=name)


def conform_pad(pad, base, axis=Vector((0, 1, 0)), lift=0.003, keep=0.4):
    """Press a pad mesh onto the surface of `base` along +axis (both in world space, transforms applied):
    every pad vertex moves to just above the base surface hit by a ray cast back along -axis, keeping
    `keep` of its own thickness, so the pad hugs curved surfaces like an inlay (inner ear, belly patch)."""
    from mathutils.bvhtree import BVHTree
    bpy.context.view_layer.update()
    tree = BVHTree.FromObject(base, bpy.context.evaluated_depsgraph_get())
    mw, bw = pad.matrix_world, base.matrix_world
    bwi = bw.inverted()
    ax = Vector(axis).normalized()
    lo = min((mw @ v.co).dot(ax) for v in pad.data.vertices)
    for v in pad.data.vertices:
        w = mw @ v.co
        o = bwi @ (w + ax * 2.0)
        d = (bwi.to_3x3() @ (-ax)).normalized()
        hit = tree.ray_cast(o, d)
        if hit[0] is None:
            continue
        h = bw @ hit[0]
        hy = h.dot(ax)
        nw = w + ax * ((hy + lift + (w.dot(ax) - lo) * keep) - w.dot(ax))
        v.co = mw.inverted() @ nw
    return pad


def flatten(obj, axis, k, center):
    """Squash an object to k of its thickness along a world axis through center (makes ribbons, ears, pads)."""
    ax = Vector(axis).normalized()
    q = ax.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4()
    c = Vector(center)
    M = Matrix.Translation(c) @ q.inverted() @ Matrix.Diagonal((1, 1, k, 1)) @ q @ Matrix.Translation(-c)
    obj.data.transform(obj.matrix_world.inverted() @ M @ obj.matrix_world)
    return obj


def scale_about(obj, center, k):
    C.pivot_to(obj, center)
    obj.scale = (k, k, k) if not isinstance(k, (tuple, list)) else k
    C.apply_xform(obj)
    return obj


# ------------------------------------------------------------------ materials (10)

FUR = C.skin("fur", "ff9530", 0.78)
CREAM = C.skin("cream", "ffe6bd", 0.8)
PINK = C.skin("pink", "ffb3a6", 0.75)
SCARF = C.fabric("scarf", "e63d52", 0.8)
TEAL = C.plastic("teal", "1fb5a8", 0.35)
COCOA = C.mat("mouth_cocoa", "4a2216", 0.35, coat=0.6)

root = C.node("Racer", (0, 0, 0))
body = C.node("Body", (0, 0, 0), root)
GRIPS = [Vector((-0.13, 0.50, 0.46)), Vector((0.13, 0.50, 0.46))]

# ------------------------------------------------------------------ body: soft pear pressed into the seat, chubby limbs fused in

# pear body as one smooth lathe (heavy, wide bottom pressed on the seat, narrow shoulders)
prof = [(0.0, -0.02), (0.2, -0.016), (0.29, 0.03), (0.325, 0.12), (0.315, 0.23), (0.27, 0.33), (0.215, 0.42),
        (0.18, 0.5), (0.13, 0.56), (0.0, 0.585)]
prof = [(p.x, p.y) for p in catmull([Vector((r_, z_, 0)) for r_, z_ in prof], 3)]
fur = C.lathe(prof, scale=(1.08, 0.92, 1.0), m=FUR, name="BodyFur", seg=32)
C.apply_xform(fur)
C.shade_smooth(fur)
C.lighten(fur, 1300)
C.set_parent(fur, body)
elbows = []
limbs = []
for s in (-1, 1):
    S0 = Vector((s * 0.14, 0.0, 0.43))
    S = Vector((s * 0.24, 0.04, 0.42))
    E = Vector((s * 0.31, 0.23, 0.36))
    W = GRIPS[(s + 1) // 2] + Vector((s * 0.045, -0.06, -0.03))
    elbows.append((E, W))
    # chubby arm flaring into the shoulder (soft fillet instead of a seam)
    limbs.append(tube_r([S0, S, E, W], [0.13, 0.085, 0.068, 0.056], sides=12, sub=4))
    H = Vector((s * 0.13, 0.08, 0.13))
    K = Vector((s * 0.15, 0.32, 0.18))
    A = Vector((s * 0.15, 0.55, 0.12))
    limbs.append(tube_r([H, K, A], [0.1, 0.075, 0.058], sides=12, sub=3))   # stubby legs (mostly in the kart nose)
lg = C.join(limbs, "Limbs")
C.set_mat(lg, FUR)
C.shade_smooth(lg)
C.lighten(lg, 1150)
C.set_parent(lg, body)
belly = rbox((0, 0.2, 0.27), (0.17, 0.05, 0.19), e=1.0, cuts=6, m=CREAM, name="Belly")
conform_pad(belly, fur, lift=0.004, keep=0.25)
C.lighten(belly, 420)
C.set_parent(belly, body)

for i, s in enumerate((-1, 1)):
    E, W = elbows[i]
    g, cuff = glove("Glove_" + ("L" if s < 0 else "R"), GRIPS[i], s, CREAM, TEAL, GRIPS[i] - E)
    C.set_parent(g, body)
    C.set_parent(cuff, body)
    A = Vector((s * 0.15, 0.56, 0.11))
    u, so = shoe("Shoe_" + ("L" if s < 0 else "R"), A, s, TEAL, CREAM)
    scale_about(u, A, 1.1)
    scale_about(so, A, 1.1)
    C.set_parent(u, body)
    C.set_parent(so, body)

# knitted scarf: chunky ring with a knot at the back-right
sc = [C.torus((0, 0.0, 0.53), 0.19, 0.064, scale=(1.12, 1.02, 1.0), seg=32, rseg=12),
      C.sphere((0.16, -0.17, 0.53), 0.078, (0.9, 0.85, 0.9), seg=16, rings=8)]
scarf = C.join(sc, "Scarf")
C.set_mat(scarf, SCARF)
C.shade_smooth(scarf)
C.set_parent(scarf, body)
KN = Vector((0.17, -0.2, 0.52))
tails = []
for k, (dx, dz, ln) in enumerate(((0.035, 0.01, 1.0), (-0.05, -0.03, 0.78))):
    pts = [KN + Vector((dx, 0.0, dz)), KN + Vector((dx + 0.04, -0.12, dz - 0.02)),
           KN + Vector((dx + 0.02, -0.25 * ln, dz - 0.05)), KN + Vector((dx + 0.06, -0.36 * ln, dz - 0.1 * ln))]
    # knitted ribbon: flat stadium section (soft rounded edges, no knife rims)
    rb = C.tube_round(pts, [0.04, 0.056, 0.062, 0.066], sides=14, sub=3, caps=3, flat=0.34, side_hint=(0, -0.3, 1.0))
    tails.append(rb)
    for s_ in (-1, 0, 1):      # soft round-ended fringe tassels
        b0 = pts[-1] + Vector((s_ * 0.035, -0.02, -0.004))
        b1 = pts[-1] + Vector((s_ * 0.04, -0.065, -0.024))
        tails.append(C.tube_round([b0, (b0 + b1) / 2, b1], [0.021, 0.02, 0.019], sides=8, sub=1, caps=2,
                                  flat=0.75, side_hint=(0, -0.3, 1.0)))
wsc = C.join(tails, "Wob_Scarf")
C.set_mat(wsc, SCARF)
C.shade_smooth(wsc)
C.pivot_to(wsc, KN)
C.set_parent(wsc, body)

# fluffy pom-pom tail: a cloud of fur puffs round a cream heart, sticking out behind the seat
TB = Vector((0.0, -0.27, 0.2))
TC = TB + Vector((0, -0.1, 0.05))
puffs = [C.sphere(TC, 0.11, seg=20, rings=10)]
for k in range(7):
    a_ = k * 2 * math.pi / 7 + 0.3
    puffs.append(C.sphere(TC + Vector((math.cos(a_) * 0.1, -0.01, math.sin(a_) * 0.09)), 0.068, seg=16, rings=8))
puffs.append(C.capsule(TB, TC, 0.07, 0.09, seg=16))
tail = sculpt2(puffs, "TailFur", FUR, target_tris=800)
C.lighten(tail, 680)
tip = C.sphere(TC + Vector((0, -0.085, 0.0)), 0.07, (1.0, 0.55, 0.95), m=CREAM, name="TailTip", seg=16, rings=8)
wt = C.join([tail, tip], "Wob_Tail")
C.shade_smooth(wt)
C.pivot_to(wt, TB)
C.set_parent(wt, body)

# ------------------------------------------------------------------ head: big round smooth puppy head, chubby cheeks


def cute_eye(name, loc, r, iris_col, look=(0.0, 1.0, 0.0), squash=(0.86, 0.5, 1.12), pupil_k=0.72, parent=None, seg=20):
    """Cute toy eye: a glossy coloured ball (the iris, no white showing) with a big dark centre filling most
    of it, one big white sparkle and one small one on the upper side. Origin at the eye centre."""
    loc = Vector(loc)
    q = Vector((0, 1, 0)).rotation_difference(Vector(look).normalized())
    R = q.to_matrix().to_4x4()

    def P(v):
        return loc + q @ Vector(v)
    parts = []
    ball = C.sphere((0, 0, 0), r, m=C.eye("iris_" + iris_col, iris_col), seg=seg, rings=seg // 2)
    ball.matrix_world = Matrix.Translation(loc) @ R @ Matrix.Diagonal((*squash, 1))
    parts.append(ball)
    fy = r * squash[1]
    pr = r * pupil_k
    pu = C.sphere((0, 0, 0), pr, m=C.eye("pupil", "120e18"), seg=seg, rings=seg // 2)
    pu.matrix_world = Matrix.Translation(P((0, fy - pr * 0.22, -r * 0.03))) @ R @ Matrix.Diagonal((squash[0], 0.3, squash[2], 1))
    parts.append(pu)
    hm = C.mat("glow_highlight", "ffffff", 0.1, emit=1.5)
    for (hx, hz, hr) in ((0.3, 0.38, 0.3), (-0.28, -0.32, 0.13)):
        h = C.sphere((0, 0, 0), r * hr, m=hm, seg=12, rings=6)
        h.matrix_world = Matrix.Translation(P((r * hx * squash[0], fy + r * 0.04, r * hz * squash[2]))) @ R @ Matrix.Diagonal((1, 0.35, 1.1, 1))
        parts.append(h)
    e = C.join(parts, name)
    C.shade_smooth(e)
    C.pivot_to(e, loc)
    if parent is not None:
        C.set_parent(e, parent)
    return e


head = C.node("Head", (0, 0, 0.5), root)
HC = Vector((0, 0.0, 0.79))
HR = (0.345, 0.29, 0.285)     # head half sizes: slightly wider than tall, soft and smooth
hp = [C.sphere(HC, 1.0, HR, seg=40, rings=20)]
for s in (-1, 1):
    hp.append(C.sphere(HC + Vector((s * 0.15, 0.12, -0.11)), 0.16, (1.05, 0.95, 0.85), seg=24, rings=12))  # chubby cheeks
hshell = sculpt2(hp, "HeadFur", FUR, target_tris=2600, smooth=8)
C.lighten(hshell, 2200)
C.set_parent(hshell, head)


def on_face(x, z, lift=0.0, obj=None):
    """Point on the front of the head (or obj) surface (cast a ray backwards) at height z, side x."""
    from mathutils.bvhtree import BVHTree
    obj = obj or hshell
    bpy.context.view_layer.update()
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    mw = obj.matrix_world
    o = mw.inverted() @ Vector((x, 1.5, z))
    hit = tree.ray_cast(o, Vector((0, -1, 0)))
    return (mw @ hit[0]) + Vector((0, lift, 0)), (mw.to_3x3() @ hit[1]).normalized()


# small soft cream snout patch, pressed flat onto the lower face (no big muzzle)
snout = sculpt2([C.sphere(HC + Vector((0, 0.24, -0.115)), 0.1, (1.25, 0.6, 0.78))] +
                [C.sphere(HC + Vector((s * 0.045, 0.245, -0.135)), 0.07, (1.1, 0.6, 0.8)) for s in (-1, 1)],
                "Snout", CREAM, target_tris=500, smooth=6)
conform_pad(snout, hshell, lift=0.002, keep=0.22)
C.set_parent(snout, head)
# tiny cocoa button nose
NP, _ = on_face(0, HC.z - 0.075, 0.03)
nose = C.sphere(NP, 0.026, (1.35, 0.8, 0.85), m=COCOA, name="Nose", seg=16, rings=8)
C.shade_smooth(nose)
C.set_parent(nose, head)
# small happy open "D" smile on the snout, a little pink tongue and one tiny buck tooth
MZ = HC.z - 0.142
MP, MN = on_face(0, MZ, 0.0, snout)
mo = []
pts = []
for i in range(9):
    u = -1 + 2 * i / 8
    q_, _ = on_face(u * 0.046, MZ + 0.015 * u * u, 0.003, snout)
    pts.append(q_)
mo.append(sausage(pts, 0.0065, 0.0065, sides=8, sub=2, m=COCOA))          # smile line with upturned corners
mo.append(C.sphere(MP + Vector((0, -0.008, -0.004)), 0.032, (1.15, 0.5, 0.85), m=COCOA, seg=16, rings=8))  # open mouth
mo.append(C.sphere(MP + Vector((0, 0.0, -0.02)), 0.021, (1.15, 0.5, 0.6), m=PINK, seg=14, rings=7))      # tongue
mo.append(rbox(MP + Vector((0, 0.006, 0.006)), (0.0085, 0.004, 0.0095), e=0.55, cuts=3, m=C.eye("white_fbfaf6", "fbfaf6")))
mouth = C.join(mo, "Mouth")
C.shade_smooth(mouth)
C.set_parent(mouth, head)
# soft blush dots on the cheeks
for s in (-1, 1):
    BP, BN = on_face(s * 0.205, HC.z - 0.08, 0.004)
    b = C.sphere(BP, 0.042, (1.3, 0.3, 0.75), m=PINK, name="Blush_%d" % s, seg=16, rings=8)
    C.shade_smooth(b)
    C.set_parent(b, head)
# eyes: big, low and wide, dark shiny brown filling almost all of the eye, big sparkles
for nm, s in (("Eye_L", -1), ("Eye_R", 1)):
    EP, EN = on_face(s * 0.13, HC.z + 0.0, 0.0)
    cute_eye(nm, EP - EN * 0.012, 0.074, "8a4a1e", look=(EN.x * 0.6, 1.0, EN.z * 0.6), parent=head)
    # thin soft brows, gently arched and raised (happy / curious)
    B0, _ = on_face(s * 0.085, HC.z + 0.135, 0.008)
    B1, _ = on_face(s * 0.17, HC.z + 0.13, 0.008)
    brow2("Brow_" + nm[-1], B0, B1, 0.0085, COCOA, arch=0.018, parent=head)
# one soft rounded curl of fur on top (not spikes)
curl = tube_r([HC + Vector((0, 0.02, 0.26)), HC + Vector((0.0, 0.07, 0.33)), HC + Vector((0.04, 0.12, 0.34)),
               HC + Vector((0.055, 0.12, 0.3))], [0.045, 0.036, 0.026, 0.018], sides=12, sub=4, m=FUR, name="Curl")
C.set_parent(curl, head)

# wide floppy lop ears (Wob_): smooth flattened tubes built flat in a local frame, then hung beside the head;
# a pink pad pressed onto the front face
for nm, s in (("Wob_Ear_L", -1), ("Wob_Ear_R", 1)):
    A = HC + Vector((s * 0.24, -0.03, 0.17))
    loc = [Vector((0, 0, 0)), Vector((s * 0.12, 0, 0.0)), Vector((s * 0.22, 0, -0.09)), Vector((s * 0.26, 0, -0.22)),
           Vector((s * 0.25, 0, -0.33))]
    # flat floppy ear with a fully rounded rim (stadium section instead of a squashed ellipse's knife edge)
    outer = C.tube_round(loc, [0.06, 0.092, 0.115, 0.11, 0.08], sides=14, sub=3, caps=3, flat=0.42, side_hint=(0, 1, 0))
    pad = C.tube_round(loc[1:], [0.05, 0.072, 0.068, 0.045], sides=14, sub=3, caps=3, flat=0.24, side_hint=(0, 1, 0))
    conform_pad(pad, outer, lift=0.003, keep=0.5)
    C.set_mat(outer, FUR)
    C.set_mat(pad, PINK)
    ear = C.join([outer, pad], nm)
    C.shade_smooth(ear)
    ear.rotation_euler = (math.radians(-8), 0, math.radians(-s * 18))
    ear.location = A
    C.set_parent(ear, head)

C.smooth_all()
C.export_glb(OUT)
if "--stats" in sys.argv:
    for o in sorted([o for o in bpy.context.scene.objects if o.type == "MESH"], key=lambda o: -C.tri_count(o)):
        print("TRIS", o.name, C.tri_count(o))
