"""Fern (sprout, green): bud-headed plant sprite. Blender build for Bloop Rally.
Signature: crown of pointed leaves (Wob_Crown), yellow blossom on the side of the head,
fiddlehead curl at the back of the head (Wob_Curl), springy plant body with a leaf collar and leaf skirt,
cream gloves with leaf cuffs, terracotta flower-pot boots.
Round 6 (cute pass): smooth round bud head with chubby cheeks, big dark glossy eyes set low and wide,
thin soft raised brows, small open smile, pink blush; no nose, freckles or head ridges.
Run: python3 tools/blender/racer_fern.py  -> assets/models/racers/fern.glb
"""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import common as C
import bpy
import bmesh
import math
from mathutils import Vector, Matrix

V = Vector
C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/fern.glb"

# ------------------------------------------------------------------ materials (keep the count low)
M_SKIN = C.skin("fern", "9be15d", 0.66)
M_BLUSH = C.skin("blush", "ff8f86", 0.7)
M_LEAF = C.plastic("leaf", "2f8f3c", 0.42)
M_LEAF2 = C.plastic("leaf2", "5fc24a", 0.45)
M_CREAM = C.fabric("cream", "ffe27a", 0.78)
M_POT = C.paint("pot", "d8703c", 0.34)
M_SOLE = C.rubber("sole", (0.16, 0.12, 0.1))
M_MOUTH = C.mat("mouth_4a1424", "4a1424", 0.45)
M_BROW = C.mat("hair_brow_245f22", "245f22", 0.6)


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
         steps=14, ring=10, m=None, twist=0.0, soft=True):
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
    return loft(name, frames, ring, m, soft=soft)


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


def _bent_half_ellipsoid(loc, n, w, d, h, curve, m, seg=24, rings=12, keep_top=False):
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
        v.co.z += curve * h * (v.co.x / w) ** 2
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


def glove(name, P, s, wrist, m, cuff_m):
    """Chunky cartoon fist gripping the wheel rim at P (side s = +1 right / -1 left): C.soft_glove (swelling
    back of the hand, four separate thick round-tipped fingers, thumb over the top) with a leafy cuff."""
    P = V(P)
    O = V((s, 0, 0))                             # outward from the wheel centre
    g = C.soft_glove(name, P, s, m, k=1.18, tris=480)
    # leaf-shaped cuff around the wrist
    W = (V(wrist) - P).normalized()
    cuffs = []
    up = V((0, 0, 1))
    sd = W.cross(up).normalized()
    nm = sd.cross(W).normalized()
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        dirn = (sd * math.cos(a) + nm * math.sin(a))
        b = P + O * 0.04 + W * 0.06 + dirn * 0.035
        cuffs.append(leaf("cuff", b, (W * 0.55 + dirn * 0.45), dirn, 0.07, 0.05, bend=0.15, thick=0.006,
                          steps=7, ring=8))
    cf = C.join(cuffs, name + "_cuff")
    C.set_mat(cf, cuff_m)
    return g, cf


# ------------------------------------------------------------------ hierarchy
racer = C.node("Racer", (0, 0, 0))
body = C.node("Body", (0, 0, 0), racer)
NECK = V((0, 0.01, 0.58))
head = C.node("Head", NECK, racer)

# ------------------------------------------------------------------ body: pear-shaped springy plant body
torso = C.lathe([(0.0, 0.0), (0.13, 0.01), (0.19, 0.07), (0.215, 0.16), (0.2, 0.27), (0.16, 0.37),
                 (0.11, 0.45), (0.075, 0.52), (0.0, 0.56)], loc=(0, -0.03, 0.02), rot=(math.radians(8), 0, 0),
                scale=(1.0, 0.86, 1.0), seg=40)
neck = C.capsule((0, -0.0, 0.5), (0, 0.01, 0.64), 0.065, 0.06, seg=16)
belly = ellip((0, 0.1, 0.17), (0.15, 0.08, 0.13))
parts = [torso, neck, belly]
for s in (-1, 1):
    # vine arms: shoulder -> elbow (bent out) -> wrist
    parts.append(C.tube([(s * 0.15, -0.02, 0.42), (s * 0.22, 0.08, 0.36), (s * 0.255, 0.24, 0.34),
                         (s * 0.215, 0.38, 0.42)], [0.052, 0.042, 0.038, 0.04], sides=16))
    # legs: hip -> knee -> ankle
    parts.append(C.tube([(s * 0.09, 0.02, 0.11), (s * 0.115, 0.34, 0.23), (s * 0.125, 0.58, 0.13)],
                        [0.075, 0.058, 0.05], sides=16))
    # shoulder swell
    parts.append(C.sphere((s * 0.14, -0.02, 0.41), 0.065, (1, 0.9, 0.85), seg=16, rings=8))
bodym = C.sculpt_fine(parts, "BodyMesh", M_SKIN, voxel=0.005, target_tris=2500, relax_iters=10, relax_factor=0.8)
C.set_parent(bodym, body)

leaves_body = []
# leaf collar around the neck (alternating tones), drooping over the shoulders
for k in range(7):
    a = 2 * math.pi * k / 7 + math.pi / 2
    dirn = V((math.cos(a), math.sin(a) * 0.9, 0))
    b = V((0, 0.0, 0.53)) + dirn * 0.055
    lf = leaf("collar%d" % k, b, dirn + V((0, 0, -0.38)), V((0, 0, 1)) + dirn * 0.2, 0.17, 0.11,
              bend=-0.18, thick=0.009, fold=0.25, steps=9, ring=12, m=M_LEAF if k % 2 == 0 else M_LEAF2)
    leaves_body.append(lf)

# leaf skirt around the hips (sides and back only: the legs go forward)
for k in range(7):
    a = math.radians(-20 - k * 23.3)
    dirn = V((math.cos(a), math.sin(a) * 0.85, 0))
    b = V((0, -0.03, 0.22)) + dirn * 0.17
    lf = leaf("skirt%d" % k, b, dirn * 0.7 + V((0, 0, -0.75)), dirn + V((0, 0, 0.3)), 0.15, 0.12,
              bend=-0.12, thick=0.008, fold=0.18, steps=7, ring=8, m=M_LEAF if k % 2 else M_LEAF2)
    leaves_body.append(lf)
C.set_parent(C.join(leaves_body, "LeafCollar"), body)

# gloves on the rim
for s, nm in ((1, "R"), (-1, "L")):
    g, cf = glove("Glove_" + nm, (s * 0.13, 0.50, 0.46), s, (s * 0.215, 0.38, 0.42), M_CREAM, M_LEAF)
    C.set_parent(g, body)
    C.set_parent(cf, body)

# flower-pot boots: chunky terracotta with a rolled rim, wide toe, flat rubber sole
for s, nm in ((1, "R"), (-1, "L")):
    x = s * 0.125
    sp = [ellip((x + s * 0.005, 0.69, 0.065), (0.068, 0.085, 0.058)),      # toe
          ellip((x, 0.6, 0.075), (0.06, 0.06, 0.07)),                       # heel
          C.cyl((x, 0.6, 0.12), 0.058, 0.07, r2=0.064, seg=24),            # pot body (flares up)
          C.torus((x, 0.6, 0.16), 0.064, 0.02, seg=32, rseg=10)]           # rolled pot rim
    shoe = C.sculpt_fine(sp, "Shoe_" + nm, M_POT, voxel=0.004, target_tris=640, relax_iters=8, relax_factor=0.8)
    C.set_parent(shoe, body)
    # thick rubber sole: flat underneath, broad round toe, every rim filleted
    sole = C.round_slab(C.foot_outline(0.0, 0.125, 0.125, 0.064, 0.074), 0.04, m=M_SOLE, name="Sole_" + nm,
                        loc=(x + s * 0.004, 0.66, 0.016), segments=2, smooth_outline=2)
    C.set_parent(sole, body)

# ------------------------------------------------------------------ head: big round smooth bud, chubby low cheeks
HC = V((0, 0.02, 0.83))
hp = [C.lathe([(0.0, -0.26), (0.12, -0.25), (0.215, -0.2), (0.27, -0.11), (0.295, -0.01), (0.29, 0.08),
               (0.26, 0.16), (0.21, 0.225), (0.14, 0.275), (0.075, 0.305), (0.03, 0.322), (0.0, 0.33)],
              loc=HC, scale=(1.1, 0.95, 1.0), seg=40)]
for s in (-1, 1):
    hp.append(ellip(HC + V((s * 0.15, 0.15, -0.11)), (0.13, 0.1, 0.11)))    # soft chubby cheeks
hp.append(ellip(HC + V((0, 0.05, -0.19)), (0.18, 0.16, 0.09)))               # round chin fullness
headm = C.sculpt(hp, "HeadMesh", M_SKIN, voxel=0.006, smooth=6, target_tris=14000)
C.relax(headm, 24, 1.0)  # blend the cheek and chin swells softly into the bud (volume kept)
C.lighten(headm, 3100)   # decimate the dense sculpt; its smooth normals are baked back on

# face: big dark glossy eyes set low and wide, soft raised brows, small happy open smile, blush
IRIS = "6e4314"
EZ = HC.z + 0.0
for s, nm in ((1, "Eye_R"), (-1, "Eye_L")):
    ex = s * 0.124
    r = 0.097
    sq = (0.78, 0.5, 1.08)
    ey = surf_y(headm, ex, EZ) - 0.5 * r * sq[1]
    e = cute_eye(nm, (ex, ey, EZ), r, IRIS, look=(s * 0.16, 1, 0.04), squash=sq)
    C.set_parent(e, head)
for s, nm in ((1, "Brow_R"), (-1, "Brow_L")):
    C.set_parent(soft_brow(nm, headm, (s * 0.075, EZ + 0.148), (s * 0.172, EZ + 0.138), 0.0085, M_BROW,
                           arch=0.02), head)
MZ = HC.z - 0.118
mo = small_smile("Mouth", (0, surf_y(headm, 0, MZ) - 0.006, MZ), V((0, 1, -0.3)), 0.082, 0.046, 0.5, M_MOUTH,
                 M_BLUSH)
C.set_parent(mo, head)
cheek_parts = []
for s in (-1, 1):
    bx, bz = s * 0.205, HC.z - 0.1
    by = surf_y(headm, bx, bz) - 0.006
    nrm = V((s * 0.75, 1, 0)).normalized()
    bl = ellip((bx, by, bz), (0.042, 0.012, 0.028), m=M_BLUSH, seg=18, rings=8,
               axes=(V((1, -s * 0.75, 0)).normalized(), nrm, V((0, 0, 1))))
    cheek_parts.append(bl)
C.set_parent(C.join(cheek_parts, "Cheeks"), head)
C.set_parent(headm, head)

# blossom on the right side of the head
BC = HC + V((0.26, 0.04, 0.15))
bn = V((0.8, 0.35, 0.5)).normalized()
bu = V((0, 0, 1))
bs = bn.cross(bu).normalized()
bu = bs.cross(bn).normalized()
petals = []
for k in range(5):
    a = 2 * math.pi * k / 5 + 0.3
    dirn = bs * math.cos(a) + bu * math.sin(a)
    petals.append(leaf("pet", BC + dirn * 0.014, dirn + bn * 0.35, bn, 0.125, 0.1, bend=-0.12, thick=0.012,
                       fold=-0.12, p=0.45, q=0.3, steps=10, ring=8))
pet = C.sculpt_fine(petals, "Blossom", M_CREAM, voxel=0.0025, target_tris=760, relax_iters=4, relax_factor=0.5)
C.set_parent(pet, head)
ctr = ellip(BC + bn * 0.016, (0.036, 0.036, 0.024), (bs, bu, bn), m=M_POT, name="BlossomCentre", seg=16, rings=8)
C.set_parent(ctr, head)

# crown of pointed leaves (Wob_Crown), fanning up and back
CB = HC + V((0, -0.015, 0.32))
crown = C.node("Wob_Crown", CB, head)
cl = []
lens = [0.21, 0.27, 0.33, 0.27, 0.21]
for k in range(5):
    a = (k - 2) * 0.45
    d = V((math.sin(a), -0.32, math.cos(a)))
    cl.append(leaf("cr", CB + V((math.sin(a) * 0.02, 0, -0.02)), d, V((0, -1, 0.2)), lens[k], 0.1 + 0.01 * (k == 2),
                   bend=0.22, thick=0.011, fold=0.28, steps=11, ring=12,
                   m=M_LEAF if k % 2 == 0 else M_LEAF2, twist=-(k - 2) * 0.25))
for s in (-1, 1):
    cl.append(leaf("crb", CB + V((s * 0.02, -0.02, -0.02)), V((s * 0.5, -0.8, 0.4)), V((0, 0, 1)), 0.2, 0.085,
                   bend=0.2, thick=0.01, fold=0.25, steps=10, ring=12, m=M_LEAF2))
cl.append(ellip(CB + V((0, 0, -0.01)), (0.05, 0.045, 0.045), m=M_LEAF, seg=16, rings=8))
cr = C.join(cl, "CrownLeaves")
C.pivot_to(cr, CB)
C.set_parent(cr, crown)

# fiddlehead curl at the back of the head (Wob_Curl): the from-behind personality cue
FB = HC + V((-0.13, -0.19, 0.2))
curl_node = C.node("Wob_Curl", FB, head)
pts, rad = [], []
L, nseg = 0.42, 34
a_k = 2.9 * math.pi / (L * L)
p = V(FB)
for i in range(nseg + 1):
    s_ = L * i / nseg
    phi = a_k * s_ * s_ + 0.25
    pts.append(V(p))
    rad.append(0.03 * (1 - 0.5 * i / nseg))
    p = p + V((-math.sin(phi), -0.35, math.cos(phi))).normalized() * (L / nseg)
cu = sweep("CurlMesh", pts, rad, ring=10, m=M_LEAF2)
C.pivot_to(cu, FB)
C.set_parent(cu, curl_node)

# spend fewer triangles on the two big smooth sculpts (baked smooth normals keep them round)
C.lighten(bodym, 2500)
C.smooth_all()
import os
if os.environ.get("DBG"):
    for o in sorted(bpy.context.scene.objects, key=lambda o: -C.tri_count(o) if o.type == "MESH" else 0):
        if o.type == "MESH":
            print("  %-16s %6d  %s" % (o.name, C.tri_count(o), [m.name for m in o.data.materials]))
C.export_glb(OUT)
