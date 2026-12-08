"""Juno: lavender comet runner, a stylized cute toy figure. Small soft body in a white racing jacket, big round
head with chubby cheeks, big simple dark eyes, no nose, a small smile and pink blush; simple indigo hair: a
smooth cap with soft rounded bangs, a round bun pinned with a big gold crescent, and a short ponytail
(Wob_Ponytail). Sporty, no tiara, no star ornament.
Run: python3 tools/blender/racer_juno.py  ->  assets/models/racers/juno.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
import bmesh
from mathutils import Vector, Matrix
import common as C

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/juno.glb"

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


def glove(name, grip, side, m, cuff_m, fore, k=1.05):
    """Chunky glove closed round the wheel rim at `grip` (C.soft_glove: swelling back of the hand, four separate
    thick fingers with round tips, thumb hooked over the top) and a soft rolled cuff flaring toward the hand.
    side = +1 right, -1 left. fore = forearm direction (wrist -> grip). Returns (glove, cuff)."""
    G = Vector(grip)
    rad = Vector((side, 0, 0))
    n = Vector((0, -math.cos(math.radians(25)), math.sin(math.radians(25))))
    g = C.soft_glove(name, G, side, m, k=k, tris=430)
    f = Vector(fore).normalized()
    wrist = G + (rad * 0.04 + n * 0.06 - f * 0.05) * k
    cuff = C.puck(wrist - f * 0.004 * k, f, 0.042 * k, 0.05 * k, m=cuff_m, name=name + "_cuff", seg=16, fillet=0.5,
                  r_top=0.056 * k)
    return g, cuff


def shoe(name, ankle, side, m_upper, m_sole):
    """Chunky sneaker: broad bulbous toe, rounded heel pinched at the ankle, thick filleted sole flat underneath."""
    A = Vector(ankle)
    up = [C.sphere(A + Vector((side * 0.004, 0.075, -0.008)), 0.074, (1.0, 1.2, 0.8), seg=20, rings=10),
          C.sphere(A + Vector((0, -0.005, 0.0)), 0.058, seg=20, rings=10),
          C.sphere(A + Vector((0, 0.0, 0.045)), 0.045, seg=16, rings=8)]
    up.append(C.sphere(A + Vector((side * 0.004, 0.1, -0.03)), 0.07, (1.05, 1.1, 0.55), seg=20, rings=10))  # broad toe
    u = C.sculpt_fine(up, name, m_upper, voxel=0.004, target_tris=360, relax_iters=10, relax_factor=1.0)
    sole = C.round_slab(C.foot_outline(0.0, 0.072, 0.165, 0.062, 0.08), 0.04, m=m_sole, name=name + "_sole",
                        loc=(A.x + side * 0.004, A.y, A.z - 0.058), segments=2, smooth_outline=2)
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
        # upper lid: a shell hugging the eyeball, open below a cut line (lid_drop: 0 = cut through the centre,
        # 0.3 = only the top third covered), tilted by lid_angle about the look axis
        lid = C.sphere((0, 0, 0), r * 1.07, squash, m=lid_m, seg=seg, rings=seg // 2)
        C.apply_xform(lid)
        bm = bmesh.new()
        bm.from_mesh(lid.data)
        cut = r * squash[2] * 1.07 * lid_drop
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < cut], context="VERTS")
        bm.to_mesh(lid.data)
        bm.free()
        lid.matrix_world = Matrix.Translation(loc) @ R @ Matrix.Rotation(lid_angle, 4, "Y")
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

SKIN = C.skin("lavender", "dcb6f7", 0.62)
HAIR = C.mat("hair_indigo", "421c66", 0.42, coat=0.25, coat_rough=0.25)
JACKET = C.fabric("white", "f4f2fb", 0.72)
PANTS = C.fabric("indigo", "4a2a7a", 0.82)
YELLOW = C.plastic("yellow", "ffd23f", 0.35)
GOLD = C.metal("gold", (1.0, 0.8, 0.32), 0.15)
BLUSH = C.skin("blush", "ff8fb8", 0.7)

root = C.node("Racer", (0, 0, 0))
body = C.node("Body", (0, 0, 0), root)
GRIPS = [Vector((-0.13, 0.50, 0.46)), Vector((0.13, 0.50, 0.46))]

# ------------------------------------------------------------------ body: small soft bean in a racing jacket, short limbs

prof = [(0.0, 0.02), (0.135, 0.03), (0.165, 0.09), (0.165, 0.19), (0.152, 0.3), (0.132, 0.39), (0.098, 0.445),
        (0.05, 0.468), (0.0, 0.472)]
prof = [(p.x, p.y) for p in catmull([Vector((r_, z_, 0)) for r_, z_ in prof], 3)]
torso = C.lathe(prof, scale=(1.0, 0.82, 1.0), m=JACKET, name="Jacket", seg=28)
C.apply_xform(torso)
C.shade_smooth(torso)
C.set_parent(torso, body)
# collar, zip stripe, back stripes in the kart yellow
cpr = [(0.0, 0.0), (0.066, 0.0), (0.079, 0.012), (0.08, 0.034), (0.074, 0.054), (0.063, 0.062), (0.055, 0.056),
       (0.0, 0.05)]
cpr = [cpr[0]] + [(p.x, p.y) for p in catmull([Vector((r_, z_, 0)) for r_, z_ in cpr[1:-1]], 2)] + [cpr[-1]]
collar = C.lathe(cpr, loc=(0, 0.0, 0.43), m=YELLOW, name="Collar", seg=20)
C.shade_smooth(collar)
C.set_parent(collar, body)
zp = sausage([Vector((0.0, 0.14, 0.09)), Vector((0.0, 0.14, 0.2)), Vector((0.0, 0.13, 0.3)), Vector((0.0, 0.11, 0.4))],
             0.011, sides=10, sub=3, m=YELLOW, name="Zip")
conform_pad(zp, torso, lift=0.001, keep=0.6)
C.set_parent(zp, body)
for k, s in enumerate((-1, 1)):
    bs = sausage([Vector((s * 0.055, 0.03, 0.465)), Vector((s * 0.062, -0.06, 0.44)), Vector((s * 0.06, -0.12, 0.34)),
                  Vector((s * 0.055, -0.13, 0.22)), Vector((s * 0.06, -0.13, 0.1))], 0.016, sides=10, sub=3, m=YELLOW,
                 name="BackStripe%d" % k)
    flatten(bs, (0, -1, 0), 0.5, Vector((0, -0.1, 0.3)))
    conform_pad(bs, torso, axis=Vector((0, -1, 0)), lift=0.001, keep=0.5)
    C.set_parent(bs, body)
pel = C.sphere((0, 0.04, 0.07), 0.14, (1.05, 0.88, 0.52), m=PANTS, name="Pelvis", seg=24, rings=12)
C.shade_smooth(pel)
C.set_parent(pel, body)
limbs = []
arms = []
for i, s in enumerate((-1, 1)):
    H = Vector((s * 0.085, 0.06, 0.08))
    K = Vector((s * 0.12, 0.36, 0.28))
    A = Vector((s * 0.125, 0.62, 0.11))
    limbs.append(tube_r([H, (H + K) / 2 + Vector((0, 0, 0.01)), K, A], [0.08, 0.07, 0.06, 0.05], sides=12, sub=3))
    u, so = shoe("Shoe_" + ("L" if s < 0 else "R"), A + Vector((0, 0.01, -0.01)), s, JACKET, YELLOW)
    scale_about(u, A, (1.1, 1.15, 1.1))
    scale_about(so, A, (1.1, 1.15, 1.1))
    C.set_parent(u, body)
    C.set_parent(so, body)
    # short chubby arms from round shoulders
    S0 = Vector((s * 0.09, 0.0, 0.39))
    S = Vector((s * 0.165, 0.01, 0.39))
    E = Vector((s * 0.235, 0.18, 0.33))
    G = GRIPS[i]
    W = G + Vector((s * 0.04, -0.055, -0.03))
    arms.append(tube_r([S0, S, E, W], [0.085, 0.062, 0.052, 0.045], sides=12, sub=4))
    arms.append(C.sphere(S + Vector((s * 0.005, 0, 0.0)), 0.066, (1.0, 0.95, 0.9), seg=16, rings=8))   # shoulder cap
    st = sausage([S + Vector((s * 0.05, 0, 0.035)), E + Vector((s * 0.04, 0, 0.02)), W + Vector((s * 0.035, 0, 0.012))],
                 0.01, sides=10, sub=3, m=YELLOW, name="SleeveStripe%d" % i)
    C.set_parent(st, body)
    g, cuff = glove("Glove_" + ("L" if s < 0 else "R"), G, s, YELLOW, PANTS, G - E)
    C.set_parent(g, body)
    C.set_parent(cuff, body)
lg = C.join(limbs, "Legs")
C.set_mat(lg, PANTS)
C.shade_smooth(lg)
C.set_parent(lg, body)
ar = C.join(arms, "Sleeves")
C.set_mat(ar, JACKET)
C.shade_smooth(ar)
C.set_parent(ar, body)
neck = tube_r([Vector((0, 0.0, 0.42)), Vector((0, 0.01, 0.5)), Vector((0, 0.02, 0.56))], [0.05, 0.048, 0.05], sides=14,
              sub=3, m=SKIN, name="Neck")
C.set_parent(neck, body)

# ------------------------------------------------------------------ head: big round toy head


def cute_eye(name, loc, r, iris_col, look=(0.0, 1.0, 0.0), squash=(0.82, 0.45, 1.15), pupil_k=0.74, parent=None, seg=20):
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
    pu.matrix_world = Matrix.Translation(P((0, fy - pr * 0.22, -r * 0.04))) @ R @ Matrix.Diagonal((squash[0], 0.3, squash[2], 1))
    parts.append(pu)
    hm = C.mat("glow_highlight", "ffffff", 0.1, emit=1.5)
    for (hx, hz, hr) in ((0.3, 0.4, 0.3), (-0.28, -0.34, 0.13)):
        h = C.sphere((0, 0, 0), r * hr, m=hm, seg=12, rings=6)
        h.matrix_world = Matrix.Translation(P((r * hx * squash[0], fy + r * 0.04, r * hz * squash[2]))) @ R @ Matrix.Diagonal((1, 0.35, 1.1, 1))
        parts.append(h)
    e = C.join(parts, name)
    C.shade_smooth(e)
    C.pivot_to(e, loc)
    if parent is not None:
        C.set_parent(e, parent)
    return e


PIV = Vector((0, 0.015, 0.53))
head = C.node("Head", PIV, root)
HP = []


def hpar(o):
    HP.append(o)
    return o


HC = Vector((0, 0.03, 0.765))
HR = (0.255, 0.235, 0.24)
hp = [C.sphere(HC, 1.0, HR, seg=40, rings=20)]
for s in (-1, 1):
    hp.append(C.sphere(HC + Vector((s * 0.115, 0.1, -0.095)), 0.12, (1.0, 0.9, 0.85), seg=24, rings=12))  # chubby cheeks
    hp.append(C.sphere(HC + Vector((s * 0.25, -0.01, -0.03)), 0.042, (0.6, 0.9, 1.1), seg=12, rings=6))   # little ears
face = hpar(sculpt2(hp, "Face", SKIN, target_tris=2400, smooth=8))


def on_face(x, z, lift=0.0, obj=None):
    """Point on the front surface of the face (or obj): cast a ray backwards at side x, height z."""
    from mathutils.bvhtree import BVHTree
    obj = obj or face
    bpy.context.view_layer.update()
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    mw = obj.matrix_world
    hit = tree.ray_cast(mw.inverted() @ Vector((x, 1.5, z)), Vector((0, -1, 0)))
    return (mw @ hit[0]) + Vector((0, lift, 0)), (mw.to_3x3() @ hit[1]).normalized()


# hair: one smooth cap over the top and back, soft rounded bangs across the forehead swept to her left,
# two short rounded side locks framing the cheeks
hair = [C.sphere(HC + Vector((0, -0.085, 0.06)), 1.0, (0.272, 0.255, 0.25), seg=32, rings=16),
        C.sphere(HC + Vector((0, -0.1, -0.06)), 1.0, (0.25, 0.2, 0.2), seg=24, rings=12)]
for k, (x, z, rx, rz, tilt) in enumerate(((-0.155, 0.12, 0.075, 0.085, 0.5), (-0.075, 0.135, 0.085, 0.08, 0.35),
                                          (0.01, 0.15, 0.085, 0.075, 0.25), (0.095, 0.155, 0.08, 0.07, 0.15),
                                          (0.17, 0.13, 0.065, 0.075, 0.0))):
    P_, N_ = on_face(x, HC.z + z, 0.002)     # soft rounded bang lobes, swept to her right, scalloped lower edge
    lobe = C.sphere((0, 0, 0), 1.0, seg=20, rings=10)
    q_ = Vector((0, 1, 0)).rotation_difference(N_)
    lobe.matrix_world = Matrix.Translation(P_) @ q_.to_matrix().to_4x4() @ Matrix.Rotation(tilt, 4, "Y") @ Matrix.Diagonal((rx, 0.045, rz, 1))
    hair.append(lobe)
for s in (-1, 1):
    hair.append(tube_r([HC + Vector((s * 0.2, 0.07, 0.1)), HC + Vector((s * 0.225, 0.09, 0.0)),
                        HC + Vector((s * 0.215, 0.1, -0.09))], [0.06, 0.052, 0.04], sides=12, sub=3))
cap = hpar(sculpt2(hair, "HairCap", HAIR, target_tris=2450, smooth=8))
# round bun on the crown with a yellow band
BB = HC + Vector((0, -0.07, 0.25))
bun = hpar(sculpt2([C.sphere(BB + Vector((0, -0.01, 0.07)), 0.1, (1.0, 0.95, 0.92), seg=24, rings=12),
                    C.capsule(BB + Vector((0, 0.02, -0.04)), BB + Vector((0, -0.005, 0.04)), 0.07, 0.072, seg=16)],
                   "Bun", HAIR, target_tris=900, smooth=6))
band = hpar(C.torus(BB + Vector((0, 0.0, 0.0)), 0.074, 0.017, m=YELLOW, name="BunBand", seg=28, rseg=10))
C.shade_smooth(band)
# big gold crescent pin on the front of the bun, facing forward
cres = []                       # a real crescent moon: outer circle minus a lower, smaller circle
R_o, r_i, d_ = 0.085, 0.075, 0.03
for i in range(29):
    a_ = math.radians(-29 + 238 * i / 28)
    cres.append((math.cos(a_) * R_o, math.sin(a_) * R_o))
for i in range(27, 0, -1):
    a_ = math.radians(-9 + 198 * i / 28)
    cres.append((math.cos(a_) * r_i, math.sin(a_) * r_i - d_))
cres = [(x * 1.15, y * 1.15) for x, y in cres]
pin = C.extrude_poly(cres, 0.026, m=GOLD, name="CrescentPin")
pin.location = BB + Vector((0.012, 0.09, 0.03))
pin.rotation_euler = (math.radians(90), math.radians(-28), math.radians(-10))
C.apply_xform(pin)
C.soften_hard(pin, 0.0085, segments=2)
hpar(pin)

# short chunky ponytail from the back of the bun (Wob_), yellow tie, soft rounded tip
PR = BB + Vector((0, -0.1, 0.03))
pt = tube_r([PR, PR + Vector((0.0, -0.07, -0.01)), PR + Vector((0.01, -0.13, -0.08)), PR + Vector((0.03, -0.16, -0.18)),
             PR + Vector((0.05, -0.17, -0.26))], [0.05, 0.068, 0.066, 0.05, 0.022], sides=14, sub=4)
flatten(pt, (0, 1, 0.3), 0.82, PR)
tie = C.torus(PR + Vector((0, -0.02, 0.0)), 0.048, 0.014, rot=(math.radians(90), 0, 0), m=YELLOW, seg=24, rseg=12)
C.set_mat(pt, HAIR)
ponytail = C.join([pt, tie], "Wob_Ponytail")
C.shade_smooth(ponytail)
C.pivot_to(ponytail, PR)
hpar(ponytail)

# face: big simple eyes set low and wide, thin raised brows, a small smile, pink blush, no nose
EZ = HC.z - 0.03
for nm, s in (("Eye_L", -1), ("Eye_R", 1)):
    EP, EN = on_face(s * 0.098, EZ, 0.0)
    hpar(cute_eye(nm, EP - EN * 0.008, 0.062, "b8741c", look=(EN.x * 0.6, 1.0, EN.z * 0.5)))
    # a soft upper lash line hugging the top of the eye with a tiny outward flick
    lp = []
    for i in range(7):
        a_ = math.pi * (0.12 + 0.76 * i / 6)
        L_, _ = on_face(s * 0.098 + math.cos(a_) * 0.054 * (-s), EZ + math.sin(a_) * 0.072, 0.004)
        lp.append(L_)
    lp.append(lp[-1] + Vector((s * 0.014, -0.004, 0.008)))
    hpar(sausage(lp[::-1] if s < 0 else lp, 0.0045, 0.003, sides=8, sub=2, m=HAIR, name="Lash_" + nm[-1]))
    B0, _ = on_face(s * 0.06, EZ + 0.105, 0.006)
    B1, _ = on_face(s * 0.135, EZ + 0.1, 0.006)
    hpar(brow2("Brow_" + nm[-1], B0, B1, 0.0075, HAIR, arch=0.014))
    BP, _ = on_face(s * 0.165, HC.z - 0.105, 0.003)
    hpar(C.sphere(BP, 0.036, (1.3, 0.3, 0.75), m=BLUSH, name="Blush_" + nm[-1], seg=16, rings=8))
# small happy smile: a soft curve with upturned ends and a little open centre
MZ = HC.z - 0.135
mp = []
for i in range(9):
    u = -1 + 2 * i / 8
    q_, _ = on_face(u * 0.042, MZ + 0.014 * u * u, 0.002)
    mp.append(q_)
mo = [sausage(mp, 0.0055, 0.0055, sides=8, sub=2, m=HAIR)]
MP, _ = on_face(0, MZ - 0.006, -0.004)
mo.append(C.sphere(MP, 0.02, (1.1, 0.45, 0.62), m=HAIR, seg=14, rings=7))
mo.append(C.sphere(MP + Vector((0, 0.006, -0.006)), 0.011, (1.15, 0.45, 0.55), m=BLUSH, seg=12, rings=6))
mouth = C.join(mo, "Mouth")
C.shade_smooth(mouth)
hpar(mouth)

# spend fewer triangles on the big smooth sculpts (baked smooth normals keep them round) so the softer gloves,
# shoes and trims fit the budget
for o_, t_ in ((face, 1600), (cap, 1560), (bun, 640), (ponytail, 900), (torso, 860), (lg, 600), (pel, 400)):
    C.lighten(o_, t_)
bpy.context.view_layer.update()
for o in HP:
    C.set_parent(o, head)

C.smooth_all(exclude=("CrescentPin",))
C.export_glb(OUT)
if "--stats" in sys.argv:
    for o in sorted([o for o in bpy.context.scene.objects if o.type == "MESH"], key=lambda o: -C.tri_count(o)):
        print("TRIS", o.name, C.tri_count(o))
