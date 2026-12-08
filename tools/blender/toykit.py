"""Toy-figure kit for the round 9 racer cast (racer_vela.py ... racer_brick.py).

Builds on common.py. Everything here follows the racer contract in README.md: Blender X right, +Y forward,
Z up, origin = seat contact point, steering wheel rim gripped at about (+-0.13, 0.50, 0.46).

The kit gives every racer the same family of parts so the cast reads as one world:
  * seated_body()   pelvis, legs, chunky boots, torso shell (the outfit), sleeves, racing gloves, cuffs
  * head helpers    ray-cast placement on a sculpted head (on_front / on_dir), toon eyes with lids,
                    tapered brows, mouth lines and open grins, noses, ears
  * soft bits       tube_r / sausage tubes, flatten / conform_pad for pads, inlays and straps
Import:  import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender"); import toykit as T
"""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
import bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
import common as C

V = Vector
GRIPS = [V((-0.13, 0.50, 0.46)), V((0.13, 0.50, 0.46))]


# ------------------------------------------------------------------ geometry helpers

def orient(obj, a, b):
    """Place an object built along local +Z with its base at a, pointing to b."""
    a, b = V(a), V(b)
    q = V((0, 0, 1)).rotation_difference((b - a).normalized())
    obj.matrix_world = Matrix.Translation(a) @ q.to_matrix().to_4x4()
    return obj


def catmull(points, sub=3):
    P = [V(p) for p in points]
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


def sweep(points, radii, sides=8, m=None, name=None, flat=1.0, up=None):
    """Swept tube through points with per-point radius (no caps beyond the end discs).
    flat < 1 squashes the cross-section along the `up` side (ribbons, straps)."""
    pts = [V(p) for p in points]
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * len(pts)
    me = bpy.data.meshes.new("sweep")
    bm = bmesh.new()
    rings = []
    prev_n = None
    for i, p in enumerate(pts):
        tg = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev_n is None:
            ref = V(up) if up is not None else (V((0, 0, 1)) if abs(tg.z) < 0.9 else V((1, 0, 0)))
            nrm = tg.cross(ref).normalized()
        else:
            nrm = (prev_n - tg * prev_n.dot(tg)).normalized()
        prev_n = nrm
        bn = tg.cross(nrm)
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            ring.append(bm.verts.new(p + (nrm * math.cos(a) + bn * math.sin(a) * flat) * radii[i]))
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


def tube_r(points, radii, sides=12, sub=3, caps=3, m=None, name=None, flat=1.0, up=None):
    """Smooth capped tube along a Catmull-Rom path with a radius per control point (limbs, tails, ears)."""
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
    return sweep(pre + P + post, prer + R + postr, sides=sides, m=m, name=name, flat=flat, up=up)


def sausage(points, r0, r1=None, sides=10, sub=3, m=None, name=None):
    r1 = r0 if r1 is None else r1
    return tube_r(points, [r0, r1], sides=sides, sub=sub, m=m, name=name)


def sculpt2(objs, name, m=None, target_tris=3000, smooth=6, factor=0.5, probe=0.012):
    """Fuse primitives into ONE seamless filleted surface, remeshed once at the voxel size that meets the
    triangle budget (even quad grid), lightly smoothed."""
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
    v = max(0.0025, math.sqrt(area / (target_tris / 1.45 / 2.0)))
    rm = obj.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = v
    rm.adaptivity = 0.0
    C._apply_mod(obj, rm)
    if smooth > 0:
        C.relax(obj, smooth, factor, True)
    C.shade_smooth(obj)
    if m is not None:
        C.set_mat(obj, m)
    return obj


def flatten(obj, axis, k, center):
    """Squash an object to k of its thickness along a world axis through center."""
    ax = V(axis).normalized()
    q = ax.rotation_difference(V((0, 0, 1))).to_matrix().to_4x4()
    c = V(center)
    M = Matrix.Translation(c) @ q.inverted() @ Matrix.Diagonal((1, 1, k, 1)) @ q @ Matrix.Translation(-c)
    obj.data.transform(obj.matrix_world.inverted() @ M @ obj.matrix_world)
    obj.data.update()
    return obj


def scale_about(obj, center, k):
    C.pivot_to(obj, center)
    obj.scale = (k, k, k) if not isinstance(k, (tuple, list)) else k
    C.apply_xform(obj)
    return obj


def ell(c, r, scale=(1, 1, 1), rot=(0, 0, 0), seg=24, rings=12, m=None, name=None):
    """Ellipsoid (sphere scaled), rotation in radians."""
    o = C.sphere(c, r, scale, rot=rot, seg=seg, rings=rings, m=m, name=name)
    return o


def spike(base, tip, r, m=None, name=None, seg=10, belly=0.15, power=1.25):
    """Organic cone from a round base to a soft point: ear tips, horns, tufts, fins."""
    a, b = V(base), V(tip)
    L = (b - a).length
    prof = [(0.0, -r * 0.3)] + [(r * (1 - u) ** power * (1 + belly * math.sin(math.pi * u)), L * u)
                                 for u in [i / 10 for i in range(10)]] + [(r * 0.04, L * 0.995), (0.0, L)]
    o = C.lathe(prof, m=m, name=name, seg=seg)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(o.data)
    bm.free()
    C.shade_smooth(o)
    return orient(o, a, b)


def fur_shape(o, axis_up, squash):
    """Non-uniform scale an object about its own origin in world space (axis-aligned squash tuple)."""
    o.scale = squash
    C.apply_xform(o)
    return o


# ------------------------------------------------------------------ surface placement

def _tree(obj):
    bpy.context.view_layer.update()
    return BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())


def ray_hit(obj, origin, direction):
    """World-space hit (point, normal) of a ray against obj, or (None, None)."""
    t = _tree(obj)
    mw = obj.matrix_world
    o = mw.inverted() @ V(origin)
    d = (mw.inverted().to_3x3() @ V(direction)).normalized()
    hit = t.ray_cast(o, d)
    if hit[0] is None:
        return None, None
    return mw @ hit[0], (mw.to_3x3() @ hit[1]).normalized()


def on_front(obj, x, z, lift=0.0, y0=2.0):
    """Point on the front (+Y) surface of obj at side x and height z, lifted along the surface normal."""
    p, n = ray_hit(obj, (x, y0, z), (0, -1, 0))
    if p is None:
        return V((x, 0, z)), V((0, 1, 0))
    return p + n * lift, n


def on_back(obj, x, z, lift=0.0, y0=-2.0):
    p, n = ray_hit(obj, (x, y0, z), (0, 1, 0))
    if p is None:
        return V((x, 0, z)), V((0, -1, 0))
    return p + n * lift, n


def on_dir(obj, center, direction, lift=0.0):
    """Surface point of obj seen from outside along `direction` from center (ray cast back toward center)."""
    d = V(direction).normalized()
    p, n = ray_hit(obj, V(center) + d * 3.0, -d)
    if p is None:
        return V(center), d
    return p + n * lift, n


def conform_pad(pad, base, axis=V((0, 1, 0)), lift=0.003, keep=0.4):
    """Press a pad mesh onto the surface of `base` along +axis (both world space, transforms applied):
    the pad hugs curved surfaces like an inlay (muzzle patch, belly patch, chest stripe)."""
    tree = _tree(base)
    mw, bw = pad.matrix_world, base.matrix_world
    bwi = bw.inverted()
    ax = V(axis).normalized()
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
    pad.data.update()
    return pad


def surface_line(obj, pts_xz, r, m, name, lift=0.002, r1=None, sides=8, sub=3, face="front"):
    """A tube (mouth line, lash, stripe) running over the front/back surface of obj through (x, z) points."""
    f = on_front if face == "front" else on_back
    P = [f(obj, x, z, lift)[0] for (x, z) in pts_xz]
    return sausage(P, r, r if r1 is None else r1, sides=sides, sub=sub, m=m, name=name)


# ------------------------------------------------------------------ face kit

HL = None


def _hl():
    return C.mat("glow_highlight", "ffffff", 0.1, emit=1.5)


def eye(name, loc, r, iris_col, look=(0.0, 1.0, 0.0), squash=(0.9, 0.55, 1.15), iris_k=0.74, pupil_k=0.44,
        white="fbfaf6", lid_m=None, lid_angle=0.0, lid_drop=0.0, low_m=None, low_rise=-0.55, seg=24,
        pupil_col="140f1c", glint=1.0):
    """Toon eye: white ball, big coloured iris lens, dark pupil, two highlights; optional upper lid shell
    (lid_m material) cut at lid_drop (0 = half, 0.4 = only the top fifth covered, -0.2 = sleepy) and tilted
    by lid_angle (+ = inner corner down: determined / cocky), optional lower lid rising to low_rise.
    Origin at the eye centre (Godot blinks it by scaling)."""
    loc = V(loc)
    q = V((0, 1, 0)).rotation_difference(V(look).normalized())
    R = q.to_matrix().to_4x4()

    def P(v):
        return loc + q @ V(v)
    parts = []
    w = C.sphere((0, 0, 0), r, m=C.eye("white_" + white, white), seg=seg, rings=seg // 2)
    w.matrix_world = Matrix.Translation(loc) @ R @ Matrix.Diagonal((*squash, 1))
    parts.append(w)
    fy = r * squash[1]
    ir = r * min(squash[0], squash[2]) * iris_k
    iris = C.sphere((0, 0, 0), ir, m=C.eye("iris_" + iris_col, iris_col), seg=seg, rings=seg // 2)
    iris.matrix_world = Matrix.Translation(P((0, fy * 0.9, 0))) @ R @ Matrix.Diagonal((1, 0.3, 1.06, 1))
    parts.append(iris)
    ifront = fy * 0.9 + ir * 0.3
    pu = C.sphere((0, 0, 0), ir * pupil_k / iris_k, m=C.eye("pupil", pupil_col), seg=14, rings=7)
    pu.matrix_world = Matrix.Translation(P((0, ifront - ir * 0.08, 0))) @ R @ Matrix.Diagonal((1, 0.3, 1.08, 1))
    parts.append(pu)
    for (hx, hz, hr) in ((0.34, 0.38, 0.3 * glint), (-0.26, -0.32, 0.12 * glint)):
        h = C.sphere((0, 0, 0), ir * hr, m=_hl(), seg=10, rings=5)
        h.matrix_world = Matrix.Translation(P((ir * hx, ifront + ir * 0.03, ir * hz))) @ R @ Matrix.Diagonal((1, 0.35, 1, 1))
        parts.append(h)
    for (lm, drop, ang, upper) in ((lid_m, lid_drop, lid_angle, True), (low_m, low_rise, 0.0, False)):
        if lm is None:
            continue
        lid = C.sphere((0, 0, 0), r * 1.08, squash, m=lm, seg=seg, rings=seg // 2)
        C.apply_xform(lid)
        bm = bmesh.new()
        bm.from_mesh(lid.data)
        cut = r * squash[2] * 1.08 * drop
        if upper:
            kill = [v for v in bm.verts if v.co.z < cut]
        else:
            kill = [v for v in bm.verts if v.co.z > cut]
        bmesh.ops.delete(bm, geom=kill, context="VERTS")
        bm.to_mesh(lid.data)
        bm.free()
        lid.matrix_world = Matrix.Translation(loc) @ R @ Matrix.Rotation(ang, 4, "Y")
        parts.append(lid)
    e = C.join(parts, name)
    C.shade_smooth(e)
    C.pivot_to(e, loc)
    return e


def place_eyes(face, ex, ez, r, iris, sink=0.35, toe=0.55, squash=(0.9, 0.55, 1.15), mirror_lid=True, **kw):
    """Both eyes on the face surface at +-ex, height ez; returns [Eye_L, Eye_R]. lid_angle is mirrored so a
    positive angle tilts both inner corners down."""
    out = []
    for nm, s in (("Eye_L", -1), ("Eye_R", 1)):
        p, n = on_front(face, s * ex, ez)
        look = V((n.x * toe, 1.0, n.z * 0.4))
        k = dict(kw)
        if "lid_angle" in k and mirror_lid:
            k["lid_angle"] = s * k["lid_angle"]
        out.append(eye(nm, p - n * r * squash[1] * sink, r, iris, look=look, squash=squash, **k))
    return out


def brow(face, name, x0, z0, x1, z1, r, m, arch=0.012, lift=0.006, r_out=None):
    """Chunky tapered brow over the face surface: thick at (x0, z0) (inner), thin at (x1, z1)."""
    a, _ = on_front(face, x0, z0, lift)
    b, _ = on_front(face, x1, z1, lift)
    mid, _ = on_front(face, (x0 + x1) / 2, (z0 + z1) / 2 + arch, lift)
    return sausage([a, mid, b], r, r * 0.62 if r_out is None else r_out, sides=10, sub=4, m=m, name=name)


def mouth_shape(face, name, pts_xz, m_line, r=0.006, open_pts=None, m_in=None, m_tongue=None, m_teeth=None,
                lift=0.002, inset=0.012, teeth_band=None):
    """Mouth: a line over the face through pts_xz; optional open part: a closed outline (x, z) pushed into the
    face (dark inside) with a tongue at its bottom and an optional upper teeth band (x0, x1, z)."""
    parts = [surface_line(face, pts_xz, r, m_line, name + "_line", lift=lift)]
    if open_pts:
        cx = sum(p[0] for p in open_pts) / len(open_pts)
        cz = sum(p[1] for p in open_pts) / len(open_pts)
        c, n = on_front(face, cx, cz, 0.0)
        xs = [p[0] for p in open_pts]
        zs = [p[1] for p in open_pts]
        w = (max(xs) - min(xs)) / 2
        h = (max(zs) - min(zs)) / 2
        inner = C.sphere(c - n * inset * 0.2, 1.0, (w, inset, h), m=m_in, seg=20, rings=10)
        parts.append(inner)
        if m_tongue is not None:
            parts.append(C.sphere(c + V((0, inset * 0.15, -h * 0.45)), 1.0, (w * 0.6, inset * 0.6, h * 0.45),
                                  m=m_tongue, seg=16, rings=8))
        if m_teeth is not None:
            parts.append(C.sphere(c + V((0, inset * 0.35, h * 0.62)), 1.0, (w * 0.78, inset * 0.5, h * 0.24),
                                  m=m_teeth, seg=16, rings=8))
    o = C.join(parts, name)
    C.shade_smooth(o)
    return o


# ------------------------------------------------------------------ hands and feet

def glove(name, grip, side, m, cuff_m, fore, k=1.05, cuff_r=0.044, tris=440):
    """Chunky racing glove closed round the wheel rim plus a soft flared cuff. Returns (glove, cuff)."""
    G = V(grip)
    rad = V((side, 0, 0))
    n = V((0, -math.cos(math.radians(25)), math.sin(math.radians(25))))
    g = C.soft_glove(name, G, side, m, k=k, tris=tris)
    f = V(fore).normalized()
    wrist = G + (rad * 0.04 + n * 0.06 - f * 0.05) * k
    cuff = C.puck(wrist - f * 0.004 * k, f, cuff_r * k, 0.05 * k, m=cuff_m, name=name + "_cuff", seg=16,
                  fillet=0.5, r_top=cuff_r * 1.3 * k)
    return g, cuff


def boot(name, ankle, side, m_upper, m_sole, k=1.0, toe_m=None):
    """Chunky high-top racing boot: bulbous toe, padded collar, thick rounded sole."""
    A = V(ankle)
    up = [C.sphere(A + V((side * 0.004, 0.075, -0.008)) * 1.0, 0.074, (1.0, 1.2, 0.8), seg=20, rings=10),
          C.sphere(A + V((0, -0.005, 0.0)), 0.06, seg=20, rings=10),
          C.sphere(A + V((0, -0.004, 0.05)), 0.054, (1, 1, 0.9), seg=16, rings=8),
          C.sphere(A + V((side * 0.004, 0.1, -0.03)), 0.07, (1.05, 1.1, 0.55), seg=20, rings=10)]
    u = C.sculpt_fine(up, name, m_upper, voxel=0.004, target_tris=340, relax_iters=10, relax_factor=1.0)
    sole = C.round_slab(C.foot_outline(0.0, 0.074, 0.168, 0.064, 0.082), 0.04, m=m_sole, name=name + "_sole",
                        loc=(A.x + side * 0.004, A.y, A.z - 0.06), segments=2, smooth_outline=2)
    out = [u, sole]
    if toe_m is not None:
        cap = C.sphere(A + V((side * 0.004, 0.13, -0.03)), 0.05, (1.1, 0.8, 0.6), m=toe_m, seg=16, rings=8)
        conform_pad(cap, u, axis=V((0, 1, 0.4)), lift=0.001, keep=0.5)
        out.append(cap)
    for o in out:
        scale_about(o, A, k)
    return out


# ------------------------------------------------------------------ body

def torso_profile(w=1.0, h=1.0, belly=0.0, chest=0.0, top=0.47):
    """(r, z) lathe profile of a seated toy torso. w = width scale, h = height scale, belly / chest swell."""
    base = [(0.0, 0.02), (0.135, 0.03), (0.168 + belly * 0.05, 0.09), (0.17 + belly * 0.06, 0.18),
            (0.158 + chest * 0.03 + belly * 0.02, 0.29), (0.14 + chest * 0.04, 0.38), (0.105 + chest * 0.03, 0.44),
            (0.05, 0.465), (0.0, 0.47)]
    k = top / 0.47
    pts = [(r * w, z * h * k) for (r, z) in base]
    return [(p.x, p.y) for p in catmull([V((r_, z_, 0)) for r_, z_ in pts], 3)]


def seated_body(root, M, w=1.0, h=1.0, d=0.82, belly=0.0, chest=0.0, arm_r=0.05, leg_r=0.065, shoulder=None,
                boot_k=1.1, glove_k=1.05, top=0.47, neck=True, neck_r=0.05, sleeve_m=None, pants_m=None,
                elbow_out=0.0, hips=None):
    """Seated toy body under a `Body` empty. M = dict of materials: jacket, pants, glove, cuff, boot, sole, skin
    (neck). Returns dict(torso, pelvis, legs, sleeves, gloves, shoulders(list), top_z, ...)."""
    body = C.node("Body", (0, 0, 0), root)
    prof = torso_profile(w, h, belly, chest, top)
    torso = C.lathe(prof, scale=(1.0, d, 1.0), m=M["jacket"], name="Torso", seg=28)
    C.apply_xform(torso)
    C.shade_smooth(torso)
    C.set_parent(torso, body)
    top_z = prof[-1][1]
    pel = C.sphere((0, 0.04, 0.07), 0.14 * max(w, 0.9), (1.05, 0.9, 0.52), m=pants_m or M["pants"], name="Pelvis",
                   seg=24, rings=12)
    C.shade_smooth(pel)
    C.set_parent(pel, body)
    limbs, arms, gl, boots = [], [], [], []
    sh = []
    hx = hips if hips is not None else 0.085 * w
    for i, s in enumerate((-1, 1)):
        H = V((s * hx, 0.06, 0.08))
        K = V((s * (hx + 0.035), 0.36, 0.28))
        A = V((s * 0.125, 0.62, 0.11))
        limbs.append(tube_r([H, (H + K) / 2 + V((0, 0, 0.01)), K, A], [leg_r * 1.25, leg_r * 1.08, leg_r * 0.95, leg_r * 0.8],
                            sides=12, sub=3))
        bt = boot("Boot_" + ("L" if s < 0 else "R"), A + V((0, 0.01, -0.01)), s, M["boot"], M["sole"], k=boot_k,
                  toe_m=M.get("toe"))
        for o in bt:
            C.set_parent(o, body)
        boots += bt
        sz = top_z * 0.83
        S0 = V((s * 0.07 * w, 0.0, sz))
        S = V((s * (shoulder if shoulder is not None else 0.155 * w), 0.01, sz))
        sh.append(S)
        E = V((s * (0.225 * w + elbow_out), 0.18, sz - 0.06 * h))
        G = GRIPS[i]
        W = G + V((s * 0.04, -0.055, -0.03))
        arms.append(tube_r([S0, S, E, W], [arm_r * 1.6, arm_r * 1.25, arm_r * 1.05, arm_r * 0.9], sides=12, sub=4))
        arms.append(C.sphere(S + V((s * 0.005, 0, 0.0)), arm_r * 1.32, (1.0, 0.95, 0.9), seg=16, rings=8))
        g, cuff = glove("Glove_" + ("L" if s < 0 else "R"), G, s, M["glove"], M["cuff"], G - E, k=glove_k)
        C.set_parent(g, body)
        C.set_parent(cuff, body)
        gl += [g, cuff]
    lg = C.join(limbs, "Legs")
    C.set_mat(lg, pants_m or M["pants"])
    C.shade_smooth(lg)
    C.set_parent(lg, body)
    ar = C.join(arms, "Sleeves")
    C.set_mat(ar, sleeve_m or M["jacket"])
    C.shade_smooth(ar)
    C.set_parent(ar, body)
    nk = None
    if neck:
        nk = tube_r([V((0, 0.0, top_z - 0.05)), V((0, 0.01, top_z + 0.01)), V((0, 0.02, top_z + 0.06))],
                    [neck_r, neck_r * 0.96, neck_r], sides=14, sub=3, m=M["skin"], name="Neck")
        C.set_parent(nk, body)
    return dict(body=body, torso=torso, pelvis=pel, legs=lg, sleeves=ar, gloves=gl, boots=boots, shoulders=sh,
                top_z=top_z, neck=nk)


def collar(z, r, m, name="Collar", y=0.0, h=0.05, flare=1.1, d=0.85):
    """Soft rolled collar ring (jacket neck) at height z."""
    o = C.puck(V((0, y, z)), V((0, 0, 1)), r, h, m=m, name=name, seg=24, fillet=0.6, r_top=r * flare)
    o.scale = (1.0, d, 1.0)
    C.apply_xform(o)
    return o


def badge(base, center, normal, r, m, name="Badge", thick=0.012, ring_m=None):
    """Round chest / shoulder patch pressed onto base."""
    n = V(normal).normalized()
    o = C.puck(V(center), n, r, thick, m=m, name=name, seg=20, fillet=0.5)
    out = [o]
    if ring_m is not None:
        rg = C.torus(V(center) + n * thick * 0.3, r * 0.92, thick * 0.38, m=ring_m, seg=24, rseg=8)
        rg.rotation_euler = V((0, 0, 1)).rotation_difference(n).to_euler()
        C.apply_xform(rg)
        out.append(rg)
    return C.join(out, name)


def finish(objs_budget, head_parts, head_node, out_path, exclude=()):
    """Lighten the big sculpts, parent head parts under Head, smooth and export."""
    for o_, t_ in objs_budget:
        C.lighten(o_, t_)
    bpy.context.view_layer.update()
    for o in head_parts:
        C.set_parent(o, head_node)
    C.smooth_all(exclude=exclude)
    total = C.export_glb(out_path)
    if "--stats" in sys.argv:
        for o in sorted([o for o in bpy.context.scene.objects if o.type == "MESH"], key=lambda o: -C.tri_count(o)):
            print("TRIS", o.name, C.tri_count(o))
    return total


def cap_dome(head_obj, center, r, m, name="Cap", tilt=0.0, cut=-0.15, scale=(1.0, 1.0, 0.8), yaw=0.0):
    """Close-fitting cap crown: an ellipsoid shell around center cut below `cut` (fraction of r), tilted back by
    tilt radians (about X). Returns the crown object."""
    o = C.sphere((0, 0, 0), r, scale, seg=32, rings=16)
    C.apply_xform(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < cut * r], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    so = o.modifiers.new("sol", "SOLIDIFY")
    so.thickness = r * 0.06
    so.offset = 1.0
    C._apply_mod(o, so)
    o.matrix_world = Matrix.Translation(V(center)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
    C.apply_xform(o)
    C.set_mat(o, m)
    o.name = name
    return C.shade_smooth(o)


def brim(center, direction, w, l, thick, m, name="Brim", droop=0.2):
    """Cap brim: a rounded D-shaped slab from center reaching l along direction (horizontal), width w."""
    pts = []
    for i in range(17):
        a = math.pi * i / 16
        pts.append((math.cos(a) * w * 0.5, math.sin(a) * l))
    pts += [(-w * 0.5, -l * 0.08), (w * 0.5, -l * 0.08)]
    o = C.round_slab(pts, thick, m=m, name=name, segments=2, smooth_outline=2)
    d = V(direction).normalized()
    ang = math.atan2(d.x, d.y)
    o.matrix_world = Matrix.Translation(V(center)) @ Matrix.Rotation(-ang, 4, "Z") @ Matrix.Rotation(-droop, 4, "X")
    C.apply_xform(o)
    return o


def rbox(loc, half, e=0.4, cuts=8, rot=(0, 0, 0), m=None, name=None):
    """Rounded box (superellipsoid) with even quads. half = half sizes; e < 1 boxier, 1 = ellipsoid."""
    me = bpy.data.meshes.new("rbox")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        d = v.co.normalized()
        p = V([math.copysign(abs(c) ** e, c) for c in d])
        v.co = V((p.x * half[0], p.y * half[1], p.z * half[2]))
    bm.to_mesh(me)
    bm.free()
    o = C._link(bpy.data.objects.new(name or "rbox", me))
    o.location = V(loc)
    o.rotation_euler = rot
    C.apply_xform(o)
    if m is not None:
        C.set_mat(o, m)
    C.shade_smooth(o)
    return o
