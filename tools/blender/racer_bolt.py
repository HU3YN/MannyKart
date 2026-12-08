"""Bolt (spark sprite, yellow): sunburst of seven spikes radiating round a big, round, smooth head,
small white racing suit with blue accents, big simple eyes, soft raised brows, a small happy smile and blush.

Run: python3 tools/blender/racer_bolt.py  ->  assets/models/racers/bolt.glb

This file also holds a small modelling kit (sweep tubes, oriented ellipsoids, surface ray casts,
gloves, shoes, cute eyes, soft brows, blush, smile decals) that racer_kiki.py and racer_ozzy.py import.
Importing it does not build anything; only running it as a script builds Bolt.
"""
import sys
import math
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import common as C
import bpy
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

ROOT = "/home/user/kart-racer"

# ------------------------------------------------------------------ steering wheel contract
WHEEL_C = Vector((0.0, 0.52, 0.44))
WHEEL_R = 0.15
TILT = math.radians(25.0)
V_UP = Vector((0.0, -math.sin(TILT), math.cos(TILT)))      # wheel plane "up" (top leans to driver)
N_DRV = Vector((1.0, 0.0, 0.0)).cross(V_UP).normalized()    # wheel plane normal, toward the driver


# ------------------------------------------------------------------ geometry kit

def vec(v):
    return Vector(v)


def basis_matrix(origin, z_axis, up_hint=(0, 0, 1)):
    """4x4 with local Z along z_axis and local Y as close to up_hint as possible (local X = Y x Z)."""
    z = vec(z_axis).normalized()
    u = vec(up_hint)
    if abs(u.normalized().dot(z)) > 0.98:
        u = Vector((0, 1, 0)) if abs(z.y) < 0.9 else Vector((1, 0, 0))
    y = (u - z * u.dot(z)).normalized()
    x = y.cross(z).normalized()
    R = Matrix((x, y, z)).transposed().to_4x4()
    return Matrix.Translation(vec(origin)) @ R


def place(obj, origin, z_axis, up_hint=(0, 0, 1), scale=(1, 1, 1)):
    obj.matrix_world = basis_matrix(origin, z_axis, up_hint) @ Matrix.Diagonal((*scale, 1.0))
    return obj


def ell(loc, radii, rot=(0, 0, 0), m=None, seg=32, rings=16):
    """Ellipsoid with semi-axes radii."""
    return C.sphere(loc, 1.0, radii, rot, m=m, seg=seg, rings=rings)


def ell_axes(center, axes, radii, m=None, seg=32, rings=16):
    """Ellipsoid whose semi-axes are radii[i] along the (orthonormal-ish) vectors axes[i]."""
    o = C.sphere((0, 0, 0), 1.0, m=m, seg=seg, rings=rings)
    cols = [vec(a).normalized() * r for a, r in zip(axes, radii)]
    M = Matrix((cols[0], cols[1], cols[2])).transposed().to_4x4()
    o.matrix_world = Matrix.Translation(vec(center)) @ M
    return o


def ell_dir(center, z_axis, radii, up_hint=(0, 0, 1), m=None, seg=32, rings=16):
    """Ellipsoid oriented with local Z along z_axis; radii = (x, y, z) in that frame."""
    o = C.sphere((0, 0, 0), 1.0, m=m, seg=seg, rings=rings)
    place(o, center, z_axis, up_hint, radii)
    return o


def _catmull(points, n):
    P = [vec(p) for p in points]
    if len(P) < 3 or n <= 1:
        return P, list(range(len(P)))
    out = []
    src = []
    ext = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
            src.append(i - 1 + t)
    out.append(P[-1])
    src.append(len(P) - 1)
    return out, src


def _interp(vals, s):
    i = int(math.floor(s))
    if i >= len(vals) - 1:
        return vals[-1]
    f = s - i
    return vals[i] * (1 - f) + vals[i + 1] * f


def sweep(points, radii, sides=16, flat=1.0, side_hint=(1, 0, 0), smooth=4, m=None, name="sweep", cap0=True,
          flats=None, soft=False):
    """One clean mesh tube through points (Catmull-Rom smoothed) with per-point radius.
    A last radius of 0 makes a real sharp tip. flat < 1 squashes the tube across side_hint
    (blade/feather/horn cross sections); flats gives a per-point flat factor. soft=True gives flattened sections
    fully rounded (stadium) edges instead of an ellipse's knife edge (C.section)."""
    import bmesh
    pts, src = _catmull(points, smooth)
    rr = [_interp(list(radii), s) for s in src]
    ff = [_interp(list(flats), s) for s in src] if flats is not None else [flat] * len(pts)
    S = vec(side_hint).normalized()
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        if i == 0:
            T = pts[1] - pts[0]
        elif i == n - 1:
            T = pts[-1] - pts[-2]
        else:
            T = pts[i + 1] - pts[i - 1]
        T.normalize()
        N = S - T * S.dot(T)
        if N.length < 1e-5:
            N = Vector((0, 0, 1)) - T * T.z
        N.normalize()
        B = T.cross(N)
        r = rr[i]
        if r < 1e-5:
            rings.append([bm.verts.new(p)])
            continue
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            if soft:
                ring.append(bm.verts.new(p + C.section(a, r, ff[i], N, B)))
            else:
                ring.append(bm.verts.new(p + N * (math.cos(a) * r * ff[i]) + B * (math.sin(a) * r)))
        rings.append(ring)
    for i in range(n - 1):
        a, b = rings[i], rings[i + 1]
        if len(a) == 1 and len(b) == 1:
            continue
        if len(b) == 1:
            for k in range(sides):
                bm.faces.new((a[k], a[(k + 1) % sides], b[0]))
        elif len(a) == 1:
            for k in range(sides):
                bm.faces.new((a[0], b[(k + 1) % sides], b[k]))
        else:
            for k in range(sides):
                bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    if cap0 and len(rings[0]) > 1:
        c = bm.verts.new(pts[0])
        for k in range(sides):
            bm.faces.new((rings[0][(k + 1) % sides], rings[0][k], c))
    if len(rings[-1]) > 1:
        c = bm.verts.new(pts[-1])
        for k in range(sides):
            bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], c))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    C.shade_smooth(o)
    if m is not None:
        C.set_mat(o, m)
    return o


def bez(p0, p1, p2, p3, n=6):
    p0, p1, p2, p3 = vec(p0), vec(p1), vec(p2), vec(p3)
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(p0 * u ** 3 + p1 * 3 * u * u * t + p2 * 3 * u * t * t + p3 * t ** 3)
    return out


def rbox(size, bevel=0.01, m=None):
    """Rounded box at the origin (size = full extents), transforms applied."""
    o = C.box((0, 0, 0), size)
    C.apply_xform(o)
    C.hard_surface(o, bevel=bevel, segments=3, subdiv=0)
    if m is not None:
        C.set_mat(o, m)
    return o


def mirror_x(p):
    p = vec(p)
    return Vector((-p.x, p.y, p.z))


# ------------------------------------------------------------------ sculpt / surface helpers

def remesh(obj, voxel):
    rm = obj.modifiers.new("rm", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    rm.adaptivity = 0.0
    C._apply_mod(obj, rm)
    return obj


def fuse(objs, name, voxel):
    """Join and voxel-union only (no retopo), for ray casting or carving before the final sculpt."""
    o = C.join(list(objs), name)
    return remesh(o, voxel)


def carve(obj, cutters, voxel=0.004):
    """Boolean-subtract cutters from obj (then the caller re-sculpts so the cut edge gets filleted).
    The cutters are voxel-fused first so the boolean always gets one clean closed solid."""
    c = fuse(list(cutters), "cutter", voxel)
    before = C.tri_count(obj)
    bm_ = obj.modifiers.new("cut", "BOOLEAN")
    bm_.operation = "DIFFERENCE"
    bm_.solver = "EXACT"
    bm_.object = c
    C._apply_mod(obj, bm_)
    bpy.data.objects.remove(c, do_unlink=True)
    if C.tri_count(obj) < before * 0.5:
        raise RuntimeError("carve failed: boolean removed most of " + obj.name)
    return obj


def bvh(obj):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(obj, dg)


def hit(tree, center, direction, far=3.0):
    """Surface point and normal of the mesh in direction `direction` from `center` (cast from outside in)."""
    d = vec(direction).normalized()
    o = vec(center) + d * far
    loc, nor, _i, _d = tree.ray_cast(o, -d)
    if loc is None:
        return vec(center), d
    return loc, nor.normalized()


def hit_ray(tree, origin, direction):
    loc, nor, _i, _d = tree.ray_cast(vec(origin), vec(direction).normalized())
    if loc is None:
        return None, None
    return loc, nor.normalized()


def remap(obj, prefix, new_mat):
    """Replace every material slot whose name starts with prefix by new_mat (keeps the material count down)."""
    for i, mm in enumerate(obj.data.materials):
        if mm is not None and mm.name.startswith(prefix) and mm != new_mat:
            old = mm
            obj.data.materials[i] = new_mat
            if old.users == 0:
                C._mats.pop(old.name, None)
                bpy.data.materials.remove(old)
    return obj


def eye(name, loc, r, iris_col, look, squash=(0.9, 0.6, 1.15), lid_mat=None, lid_cover=0.3, lid_tilt=0.0,
        side=1, parent=None, iris_k=0.68, pupil_k=0.42, white="fbfaf6", lower_lid=0.0):
    """C.make_eye (lighter spheres, smooth shaded) plus an optional upper eyelid shell trimmed so it
    covers the top `lid_cover` of the eye; lid_tilt > 0 drops the inner end (determined/angry),
    < 0 drops the outer end (sleepy/sad). lower_lid > 0 adds a cheek-lid pushing up from below (smug)."""
    import bmesh
    orig = C.sphere

    def low(loc=(0, 0, 0), r=1.0, scale=(1, 1, 1), rot=(0, 0, 0), m=None, name=None, seg=32, rings=16):
        if r < 0.012:
            seg, rings = 8, 4
        elif r < 0.055:
            seg, rings = 18, 9
        else:
            seg, rings = 24, 12
        return orig(loc, r, scale, rot, m, name, seg, rings)

    C.sphere = low
    try:
        e = C.make_eye(name, loc, r, iris_col, look=look, squash=squash, iris_k=iris_k, pupil_k=pupil_k, white=white)
    finally:
        C.sphere = orig
    C.shade_smooth(e)
    q = Vector((0, 1, 0)).rotation_difference(vec(look).normalized())
    M = Matrix.Translation(vec(loc)) @ q.to_matrix().to_4x4()
    lids = []
    for which, cover in (("up", lid_cover), ("low", lower_lid)):
        if lid_mat is None or cover <= 0:
            continue
        me = bpy.data.meshes.new("lid")
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=14, radius=1.0)
        sx, sy, sz = r * squash[0] * 1.05, r * squash[1] * 1.07, r * squash[2] * 1.05
        for v in bm.verts:
            v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz))
        tl = math.tan(lid_tilt) * side if which == "up" else -math.tan(lid_tilt * 0.5) * side
        if which == "up":
            h = sz * (1 - 2 * cover)
            nrm = Vector((-tl * sz / sx, 0, 1)).normalized()
            co = Vector((0, 0, h))
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=nrm,
                                   clear_inner=True)
        else:
            h = -sz * (1 - 2 * cover)
            nrm = Vector((0, 0, -1))
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector((0, 0, h)),
                                   plane_no=nrm, clear_inner=True)
        bm.to_mesh(me)
        bm.free()
        lo = bpy.data.objects.new("lid", me)
        bpy.context.scene.collection.objects.link(lo)
        sol = lo.modifiers.new("sol", "SOLIDIFY")
        sol.thickness = r * 0.07
        sol.offset = 1.0
        C._apply_mod(lo, sol)
        lo.matrix_world = M
        C.set_mat(lo, lid_mat)
        C.shade_smooth(lo)
        lids.append(lo)
    if lids:
        e = C.join([e] + lids, name)
        C.pivot_to(e, loc)
    if parent is not None:
        C.set_parent(e, parent)
    return e


# ------------------------------------------------------------------ cute face kit (round 6)

def cute_eye(name, loc, r, look, squash=(0.8, 0.5, 1.08), ring_col=None, dark="17121f", white="fbfaf6",
             dark_k=0.86, pupil_k=0.62, side=1, up=(0, 0, 1), parent=None, seg=28):
    """Toy-style eye: ONE ellipsoid shell whose faces are split by polar bands into a big dark centre
    (dark_k of the eye's width; or pupil_k dark + a ring_col iris ring out to dark_k) and a thin white rim.
    Ring vertices sit exactly on the band edges, so the edges are crisp and nothing is layered (no depth
    fighting at chase distance). One big and one small highlight bead on the upper side.
    Origin at the eye centre (Godot blinks it by scaling)."""
    import bmesh
    a, b, c = r * squash[0], r * squash[1], r * squash[2]
    lk = vec(look).normalized()
    upv = vec(up)
    zz = (upv - lk * upv.dot(lk)).normalized()          # eye-local up
    xx = lk.cross(zz).normalized()                      # eye-local right (x = look x up)
    L = Matrix.Translation(vec(loc)) @ Matrix((xx, lk, zz)).transposed().to_4x4()
    td = math.asin(min(0.999, dark_k))
    tp = math.asin(min(0.999, pupil_k)) if ring_col is not None else td
    th = [0.0, tp * 0.3, tp * 0.55, tp * 0.8, tp]
    if ring_col is not None:
        th += [tp + (td - tp) * 0.5, td]
    th += [td + 0.16, 1.45, 1.75, 2.0]
    bm = bmesh.new()
    rows = [[bm.verts.new((0.0, b, 0.0))]]
    for t in th[1:]:
        rows.append([bm.verts.new((a * math.sin(t) * math.cos(2 * math.pi * j / seg), b * math.cos(t),
                                   c * math.sin(t) * math.sin(2 * math.pi * j / seg))) for j in range(seg)])
    for k in range(len(rows) - 1):
        mid = 0.5 * (th[k] + th[k + 1])
        mi = 2 if mid < tp else (1 if mid < td else 0)
        A, B = rows[k], rows[k + 1]
        for j in range(seg):
            if len(A) == 1:
                f = bm.faces.new((A[0], B[j], B[(j + 1) % seg]))
            else:
                f = bm.faces.new((A[j], B[j], B[(j + 1) % seg], A[(j + 1) % seg]))
            f.material_index = mi
            f.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    m_dark = C.eye("pupil", "120e18") if ring_col is not None else C.eye("pupil", dark)
    m_ring = C.eye("iris_" + ring_col, ring_col) if ring_col is not None else m_dark
    for m in (C.eye("white_" + white, white), m_ring, m_dark):
        me.materials.append(m)
    eo = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(eo)
    eo.matrix_world = L
    parts = [eo]
    m_hl = C.mat("glow_highlight", "ffffff", 0.1, emit=1.5)
    for (u, w, hr) in ((0.3 * side, 0.32, 0.27), (-0.22 * side, 0.46, 0.12)):
        y = b * math.sqrt(max(0.0, 1.0 - u * u - w * w))
        o = C.sphere((0, 0, 0), 1.0, m=m_hl, seg=14, rings=7)
        o.matrix_world = L @ Matrix.Translation(Vector((u * a, y, w * c))) @ \
            Matrix.Diagonal((a * hr, b * 0.3, a * hr * 1.08, 1.0))
        parts.append(o)
    e = C.join(parts, name)
    C.pivot_to(e, loc)
    if parent is not None:
        C.set_parent(e, parent)
    return e


def soft_brow(tree, name, Hc, side, x0, z0, x1, z1, r, m, lift=0.012, arch=0.014, parent=None):
    """Thin, gently arched brow hugging the head surface, inner end (x0, z0) never lower than outer."""
    pts = []
    for i in range(5):
        u = i / 4
        x = x0 + (x1 - x0) * u
        z = z0 + (z1 - z0) * u + arch * math.sin(math.pi * u)
        p, n = hit(tree, Hc + Vector((side * x, 0, z)), (side * x * 3.0, 1, z * 1.2))
        pts.append(p + n * lift)
    o = sweep(pts, [r * 0.55, r * 0.9, r, r * 0.9, r * 0.55], sides=10, flat=0.7, side_hint=(0, 1, 0), smooth=3, m=m,
              name=name)
    if parent is not None:
        C.set_parent(o, parent)
    return o


def blush(tree, Hc, side, off, dirv, size, m, parent=None, name="Blush"):
    p, n = hit(tree, Hc + vec(off), dirv)
    o = ell_dir(p - n * size[2] * 0.55, n, size, up_hint=(0, 0, 1), m=m, seg=18, rings=9)
    o.name = name
    if parent is not None:
        C.set_parent(o, parent)
    return o


def smile_decal(tree, Hc, z, w, sag, thick, m_mouth, m_tongue=None, name="Mouth", lift=0.0, xoff=0.0,
                tongue_k=1.0, depth=0.007):
    """Small open smile sitting on the face: a crescent (fat in the middle, thin up-curled corners)
    hugging the surface, with a little tongue in its lower middle. z is the corner height relative
    to Hc, sag how far the middle dips below the corners, thick the crescent's full height."""
    pts, rad = [], []
    n_mid = None
    N = 9
    for i in range(N):
        u = i / (N - 1) * 2 - 1
        x = xoff + u * w * 0.5
        zz = z - sag * (1 - u * u) ** 1.0 + 0.0
        p, n = hit(tree, Hc + Vector((x, 0, zz)), (x * 2.5, 1, zz * 1.5))
        pts.append(p + n * lift)
        rad.append(max(0.0025, thick * 0.5 * (1 - abs(u) ** 2.2) ** 0.8))
        if i == N // 2:
            n_mid, p_mid = n, p
    # flatten across the surface normal: the sweep's side_hint is the normal, flat squashes it
    o = sweep(pts, rad, sides=10, flat=depth / max(rad), side_hint=n_mid, smooth=3, m=m_mouth, name=name)
    parts = [o]
    if m_tongue is not None:
        tu = p_mid - Vector((0, 0, thick * 0.17)) + n_mid * (lift + depth * 0.55)
        t = ell_dir(tu, n_mid, (w * 0.17 * tongue_k, thick * 0.24 * tongue_k, depth * 0.62), up_hint=(0, 0, 1),
                    m=m_tongue, seg=16, rings=8)
        parts.append(t)
    return C.join(parts, name)


# ------------------------------------------------------------------ hands and feet

def rim_frame(side, theta_deg=20.0):
    """Grip point on the wheel rim and its local frame (t along the rim upward, out radial, nd toward driver)."""
    th = math.radians(theta_deg)
    X = Vector((side, 0.0, 0.0))
    out = X * math.cos(th) + V_UP * math.sin(th)
    t = -X * math.sin(th) + V_UP * math.cos(th)
    g = WHEEL_C + out * WHEEL_R
    return g, t.normalized(), out.normalized(), N_DRV.copy()


def glove(name, side, m, k=1.0, cuff_m=None, cuff_r=0.05, theta=20.0, wrist_back=0.075, tris=520, extra=None):
    """Chunky toy glove gripping the rim (C.soft_glove: back of the hand swells, four separate thick fingers with
    round tips wrap the front of the rim, thumb on the driver side) plus an optional soft rolled cuff flaring
    toward the forearm. Returns (glove_object, wrist_point)."""
    g, t, out, nd = rim_frame(side, theta)
    ex = None
    if extra:
        wr0 = g + nd * wrist_back * k + out * 0.018 * k - t * 0.018 * k
        ex = lambda g_, t_, o_, n_: extra(g_, t_, o_, n_, wr0)
    o = C.soft_glove(name, g, side, m, k=k, tris=tris, extra=ex)
    wrist = g + nd * wrist_back * k + out * 0.018 * k - t * 0.018 * k
    if cuff_m is not None:
        d = (wrist - g).normalized()
        cuff = C.puck(wrist + d * 0.0165 * k, d, cuff_r * 0.86 * k, 0.057 * k, m=cuff_m, name=name + "_cuff", seg=20,
                      fillet=0.55, r_top=cuff_r * 1.06 * k)
        o = C.join([o, cuff], name)
    return o, wrist


def shoe(name, side, m_upper, m_sole, x=0.14, y0=0.55, y1=0.77, w=0.085, h=0.11, tris=380, toe_up=0.02):
    """Chunky toy shoe: wide round toe, flat rubber sole, ankle opening."""
    yl = y1 - y0
    xc = side * x
    up = [ell((xc, y0 + yl * 0.7, 0.03 + h * 0.42), (w, yl * 0.34, h * 0.48)),
          ell((xc, y0 + yl * 0.25, 0.03 + h * 0.5), (w * 0.85, yl * 0.3, h * 0.5)),
          ell((xc, y0 + yl * 0.3, 0.03 + h * 0.9), (w * 0.7, yl * 0.22, h * 0.35))]
    up.append(ell((xc, y0 + yl * 0.78, 0.03 + h * 0.3), (w * 1.04, yl * 0.26, h * 0.34)))   # broad, low toe
    u = C.sculpt_fine(up, name, m_upper, voxel=0.004, target_tris=tris, relax_iters=10, relax_factor=1.0)
    # thick sole: flat underneath, broad round toe, every rim filleted
    sole = C.round_slab(C.foot_outline(y0 + yl * 0.5, yl * 0.54, yl * 0.58, w * 0.9, w * 1.06), 0.046, m=m_sole,
                        name=name + "_sole", loc=(xc, 0, 0.025), segments=3, smooth_outline=2)
    return C.join([u, sole], name)


def debug_wheel(root):
    """RACER_DEBUG=1 adds the contract steering wheel and a seat slab (for seat checks only, never shipped)."""
    import os
    if not os.environ.get("RACER_DEBUG"):
        return
    w = C.torus(WHEEL_C, WHEEL_R, 0.017, seg=40, rseg=10, m=C.rubber("dbg", (0.2, 0.2, 0.2)), name="DBG_wheel")
    place(w, WHEEL_C, N_DRV, V_UP)
    C.set_parent(w, root)
    sb = C.box((0, 0, -0.03), (0.4, 0.4, 0.06), m=C.rubber("dbg", (0.2, 0.2, 0.2)), name="DBG_seat")
    C.set_parent(sb, root)


def finish_root(root, objs):
    for o in objs:
        if o.parent is None and o != root:
            C.set_parent(o, root)


def report(path):
    tot = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            n = C.tri_count(o)
            tot += n
            print(f"   {o.name:24s} {n:6d}")
    used = sorted({ms.material.name for o in bpy.context.scene.objects if o.type == "MESH" for ms in o.material_slots if ms.material})
    print(f"[racer] total tris {tot}, {len(used)} materials {used}")
    return tot


# ------------------------------------------------------------------ Bolt

YEL = "ffbf3f"
ORANGE = "ff8a1f"
BLUE = "2f6bff"


def build_bolt(out_path):
    C.reset()
    m_skin = C.skin("bolt", YEL, 0.6)
    m_tip = C.skin("bolt_tip", ORANGE, 0.55)
    m_suit = C.fabric("suit", "f6f6f8", 0.8)
    m_blue = C.plastic("blue", BLUE, 0.38)
    m_sole = C.rubber("sole", (0.1, 0.1, 0.12))
    m_mouth = C.mat("mouth_bolt", "3a1020", 0.5)
    m_tongue = C.skin("tongue", "ff8a8e", 0.6)
    m_blush = m_tongue   # one soft pink for tongue and cheeks (keeps materials at 10)

    root = C.node("Racer", (0, 0, 0))

    # ---------------- body: small, pear-ish white racing suit
    S = []
    S.append(ell((0, 0.02, 0.1), (0.165, 0.15, 0.11)))            # seat / hips, flattened where it sits
    S.append(ell((0, 0.04, 0.23), (0.155, 0.135, 0.15)))          # belly swells
    S.append(ell((0, 0.02, 0.36), (0.14, 0.11, 0.11)))            # chest, narrower
    for s in (-1, 1):
        S.append(ell((s * 0.13, 0.0, 0.41), (0.07, 0.065, 0.06)))  # round shoulders
    S.append(C.capsule((0, 0.0, 0.4), (0, 0.02, 0.6), 0.065, 0.058))  # neck stub (hidden under head)
    for s in (-1, 1):
        g, t, out, nd = rim_frame(s)
        wrist = g + nd * 0.075 + out * 0.018 - t * 0.018
        sh = Vector((s * 0.165, 0.0, 0.41))
        el = Vector((s * 0.235, 0.17, 0.3))
        S.append(sweep([sh, el, wrist], [0.066, 0.054, 0.046], sides=16, smooth=4))
        # legs reach forward into the kart nose
        hip = Vector((s * 0.085, 0.06, 0.08))
        kn = Vector((s * 0.125, 0.36, 0.2))
        an = Vector((s * 0.135, 0.58, 0.1))
        S.append(sweep([hip, kn, an], [0.085, 0.066, 0.05], sides=16, smooth=4))
    body = C.sculpt(S, "Body", m_suit, voxel=0.007, smooth=4, target_tris=2200)
    C.drop_islands(body)
    C.set_parent(body, root)

    # suit trim: collar ring, belt, chest and back lightning bolts
    collar = C.shade_smooth(C.torus((0, 0.012, 0.49), 0.078, 0.034, rot=(math.radians(-6), 0, 0), seg=28, rseg=14,
                                    m=m_blue, name="Collar"))
    belt = C.shade_smooth(C.torus((0, 0.035, 0.17), 0.15, 0.018, scale=(1.03, 0.92, 1), seg=36, rseg=12, m=m_blue,
                                  name="Belt"))
    bolt_poly = [(-0.035, 0.085), (0.03, 0.085), (0.002, 0.018), (0.04, 0.018), (-0.03, -0.09), (-0.004, -0.012),
                 (-0.042, -0.012)]
    tb = bvh(body)
    trims = [collar, belt]
    for nm, d, sc in (("ChestBolt", (0, 1, 0.12), 0.95), ("BackBolt", (0, -1, 0.2), 1.25)):
        p, n = hit(tb, (0, 0.03, 0.31 if d[1] > 0 else 0.3), d)
        e = C.extrude_poly(bolt_poly, 0.02, m=m_blue, name=nm)
        C.apply_xform(e)
        C.soften_hard(e, 0.0075, segments=3, angle=40)      # pillowy decal, no knife rims
        place(e, p + n * 0.002, n, (0, 0, 1), (sc, sc, 1))
        trims.append(e)
    for o in trims:
        C.set_parent(o, root)

    # ---------------- gloves and shoes
    for s, side in ((-1, "L"), (1, "R")):
        gl, _w = glove("Glove_" + side, s, m_blue, k=1.22, cuff_m=m_suit, cuff_r=0.046)
        C.set_parent(gl, root)
        sh = shoe("Shoe_" + side, s, m_blue, m_sole, x=0.14, y0=0.54, y1=0.78, w=0.08, h=0.11)
        C.set_parent(sh, root)

    # ---------------- head: big, round and smooth, chubby low cheeks, sun-spike crown behind
    head = C.node("Head", (0, 0.01, 0.53), root)
    Hc = Vector((0, 0.03, 0.8))
    H = []
    H.append(ell(Hc, (0.275, 0.25, 0.258)))                              # round head, a touch wide
    H.append(ell(Hc + Vector((0, -0.03, 0.03)), (0.25, 0.22, 0.23)))      # fuller back of the head
    for s in (-1, 1):
        H.append(ell(Hc + Vector((s * 0.12, 0.07, -0.1)), (0.14, 0.14, 0.13)))   # soft chubby cheeks
    H.append(ell(Hc + Vector((0, 0.04, -0.12)), (0.19, 0.18, 0.13)))     # round chin
    # seven sun spikes radiating round the back of the head, flattened like rays
    lens = [0.15, 0.21, 0.24, 0.26, 0.24, 0.21, 0.15]
    tips = []
    for kk in range(7):
        a = (kk - 3) / 3.0 * 1.68
        rad = Vector((math.sin(a), 0, math.cos(a)))
        back = Vector((0, -1, 0))
        L_ = lens[kk]
        base = Hc + rad * 0.13 + back * 0.06
        mid = Hc + rad * (0.23 + L_ * 0.42) + back * (0.09 + L_ * 0.1)
        tip = Hc + rad * (0.23 + L_) + back * (0.11 + L_ * 0.36)
        P, _s = _catmull([base, mid, tip], 8)
        n = len(P)
        # the whole ray in ONE sculpted surface: fat filleted base, smooth taper to a slightly rounded point
        ry, fy = [], []
        for j in range(n):
            u = j / (n - 1)
            r_ = 0.11 - 0.094 * u if u < 0.55 else (0.11 - 0.094 * 0.55) * ((1 - u) / 0.45) ** 0.72
            ry.append(max(0.0045, r_))
            fy.append(max(0.66, 0.8 - 0.14 * u / 0.75))
        H.append(sweep(P, ry, sides=18, side_hint=(0, 1, 0), flats=fy, smooth=1))
        tips.append(P)
    hd = C.sculpt(H, "HeadMesh", m_skin, voxel=0.005, smooth=3, target_tris=5000)
    C.drop_islands(hd)
    C.lighten(hd, 4700)      # fewer triangles on the smooth dome, the dense sculpt's shading baked on
    # orange tips: the same surface split by material along a clean cut ring (no sleeve, no lip)
    import bmesh
    hd.data.materials.append(m_tip)
    bm = bmesh.new()
    bm.from_mesh(hd.data)
    for P in tips:
        n = len(P)
        i0 = int((n - 1) * 0.58)
        pc = P[i0]
        pn = (P[i0 + 1] - P[i0 - 1]).normalized()
        near = [f for f in bm.faces if (f.calc_center_median() - pc).length < 0.1]
        geom = list({v for f in near for v in f.verts}) + list({e for f in near for e in f.edges}) + near
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=pc, plane_no=pn)
        for f in bm.faces:
            c = f.calc_center_median()
            if (c - pc).dot(pn) > 0 and (c - pc).length < 0.3:
                f.material_index = 1
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(hd.data)
    bm.free()
    C.shade_smooth(hd)
    C.set_parent(hd, head)
    th = bvh(hd)

    # small happy open smile with a little tongue
    mouth = smile_decal(th, Hc, -0.088, 0.11, 0.026, 0.044, m_mouth, m_tongue, tongue_k=1.3)
    C.set_parent(mouth, head)

    # big simple eyes, set a little below the middle of the face and wide apart
    for s, nm in ((-1, "Eye_L"), (1, "Eye_R")):
        p, n = hit(th, Hc + Vector((s * 0.095, 0, -0.01)), (s * 0.3, 1, 0.0))
        look = (n * 0.5 + Vector((0, 1.0, 0.0))).normalized()
        r = 0.085
        cute_eye(nm, p - n * r * 0.2, r, look, squash=(0.74, 0.5, 1.04), dark_k=0.88, side=1, parent=head)
    # thin, soft, raised orange brows (inner end a touch higher: happy, curious)
    for s, nm in ((-1, "Brow_L"), (1, "Brow_R")):
        soft_brow(th, nm, Hc, s, 0.065, 0.13, 0.155, 0.118, 0.012, m_tip, arch=0.016, parent=head)
    # soft blush on the cheeks
    for s in (-1, 1):
        blush(th, Hc, s, (s * 0.165, 0.06, -0.085), (s * 0.6, 1, -0.25), (0.048, 0.032, 0.01), m_blush,
              parent=head)
    debug_wheel(root)
    C.smooth_all()
    report(out_path)
    return C.export_glb(out_path)


if __name__ == "__main__":
    build_bolt(ROOT + "/assets/models/racers/bolt.glb")
