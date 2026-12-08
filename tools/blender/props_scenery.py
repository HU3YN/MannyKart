"""Starlight Circuit scenery props: sculpted trees, bushes, boulders, cacti and crowd figures.

Run:  python3 tools/blender/props_scenery.py   (then `$G --headless --path . --import`)
Writes assets/models/props/scenery.glb: one mesh object per prop variant at the origin.

The meshes carry DATA in their vertex colour (COLOR_0, linear floats), not final colours,
so scripts/scenery_props.gd can recolour each variant with the palette a track asks for:
  R = part id / 8   (0 wood/trunk, 1 foliage/body, 2 accent: blossoms/snow/hair, 3 skin,
                     4 trousers, 5 face dark, 6 eye white, 7 shoes)
  G = height gradient 0..1 inside that part (bottom -> top)
  B = baked ambient occlusion (1 open, 0 fully occluded): crevices between fused lumps
  A = pattern (cactus ribs: 0 groove .. 1 ridge; 1 elsewhere)
Each part group is fused with C.sculpt() into one smooth, softly filleted surface.
"""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
import common as C

OUT = "/home/user/kart-racer/assets/models/props/scenery.glb"


# ------------------------------------------------------------------ helpers

def ellipsoid(loc, r, scale=(1, 1, 1), seg=24, rings=12):
    return C.sphere(loc, r, scale=scale, seg=seg, rings=rings)


def group(objs, part, tris, voxel, smooth=3, factor=0.5, name="g", even=False):
    """Fuse objs into one smooth surface of about `tris` triangles, tagged with `part`.
    A fine voxel remesh melts the seams into soft fillets (voxel must stay well under the
    thinnest radius), then a collapse decimation brings it down to the game budget. A second
    coarse remesh would be more even but erases thin limbs and branches at prop budgets."""
    o = C.join(list(objs), name)
    rm = o.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    rm.adaptivity = 0.0
    C._apply_mod(o, rm)
    if even:
        # blobby forms with no thin limbs: a second coarse remesh at the size that gives
        # about `tris` triangles keeps them even, so they shade smoothly (no slivers)
        area = sum(p.area for p in o.data.polygons)
        v2 = math.sqrt(area / max(tris / 2.0, 1.0)) * 0.97
        if v2 > voxel * 1.05:
            rm = o.modifiers.new("remesh2", "REMESH")
            rm.mode = "VOXEL"
            rm.voxel_size = v2
            rm.adaptivity = 0.0
            C._apply_mod(o, rm)
    if smooth > 0:
        sm = o.modifiers.new("smooth", "SMOOTH")
        sm.iterations = smooth
        sm.factor = factor
        C._apply_mod(o, sm)
    C.decimate_to(o, tris)
    C.shade_smooth(o)
    o["part"] = part
    return o


def plain(obj, part, name="p"):
    """Keep an object's own topology (already smooth, e.g. a lathe), tagged with `part`."""
    C.apply_xform(obj)
    C.shade_smooth(obj)
    obj.name = name
    obj["part"] = part
    return obj


def finish(name, groups, ao_dist=1.5, ao_rays=24, pattern=None, snow_top=False, pdiv=8.0, pattern_nb=None):
    """Join the part groups into one object, bake the data vertex colours, and name it."""
    parts = {}
    for g in groups:
        C.apply_xform(g)
        C.shade_smooth(g)
        # triangulate so the exported topology is what we counted
        bm = bmesh.new()
        bm.from_mesh(g.data)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(g.data)
        bm.free()
        parts[g.name] = int(g["part"])
    # tag every vertex with its part in an attribute: join() does not keep the list order
    for g in groups:
        at = g.data.attributes.new("part_id", "INT", "POINT")
        for k in range(len(g.data.vertices)):
            at.data[k].value = int(g["part"])
    obj = C.join(groups, name)
    me = obj.data
    me.update()
    verts = me.vertices
    pa = me.attributes["part_id"]
    vpart = [pa.data[k].value for k in range(len(verts))]
    # gradient per part
    zr = {}
    for v, p in zip(verts, vpart):
        lo, hi = zr.get(p, (1e9, -1e9))
        zr[p] = (min(lo, v.co.z), max(hi, v.co.z))
    # ambient occlusion by ray casts against the whole prop
    bvh = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    rnd = random.Random(7)
    dirs = []
    for i in range(ao_rays):
        # cosine-ish hemisphere samples around +Z, rotated to the normal later
        u, w = rnd.random(), rnd.random()
        r = math.sqrt(u)
        a = 2 * math.pi * w
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1 - u)))))
    ao = []
    for v in verts:
        n = v.normal.normalized()
        q = Vector((0, 0, 1)).rotation_difference(n)
        o = v.co + n * 0.01
        hit = 0
        for d in dirs:
            loc, nrm, idx, dist = bvh.ray_cast(o, q @ d, ao_dist)
            if loc is not None:
                hit += 1
        ao.append(1.0 - hit / len(dirs))
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(verts):
        p = vpart[i]
        lo, hi = zr[p]
        g = (v.co.z - lo) / max(hi - lo, 1e-4)
        pat = pattern(v.co) if pattern is not None else 1.0
        if pattern_nb is not None:
            pat = pattern_nb(v.co, v.normal, bvh)
        attr.data[i].color = (p / pdiv, g, ao[i], pat)
    me.color_attributes.active_color = attr
    me.attributes.render_color_index = 0
    me.attributes.remove(me.attributes["part_id"])
    tris = C.tri_count(obj)
    print(f"[props] {name}: {tris} tris, {len(verts)} verts")
    obj.location = (0, 0, 0)
    return obj


def flared_trunk(base, top, r_base, r_mid, r_top, roots=4, rnd=None, root_len=0.8):
    """Trunk that flares at the ground, with a few root lumps."""
    base, top = Vector(base), Vector(top)
    pts = [base, base.lerp(top, 0.12), base.lerp(top, 0.35), top]
    rad = [r_base, r_mid * 1.15, r_mid, r_top]
    objs = [C.tube(pts, rad, sides=12)]
    for k in range(roots):
        a = 2 * math.pi * k / roots + (rnd.uniform(-0.4, 0.4) if rnd else 0)
        d = Vector((math.cos(a), math.sin(a), 0))
        objs.append(C.capsule(base + Vector((0, 0, 0.45)) + d * r_mid * 0.6,
                              base + d * (r_base + root_len) + Vector((0, 0, 0.05)),
                              r_mid * 0.55, r_mid * 0.2, seg=10))
    return objs


# ------------------------------------------------------------------ trees

def broadleaf(variant):
    rnd = random.Random(100 + variant)
    h = 3.8
    top = Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), h))
    wood = flared_trunk((0, 0, -0.3), top, 0.62, 0.34, 0.22, roots=4, rnd=rnd)
    for k in range(3):
        a = 2 * math.pi * k / 3 + rnd.uniform(0, 0.6)
        tip = top + Vector((math.cos(a) * 1.3, math.sin(a) * 1.3, rnd.uniform(0.8, 1.4)))
        wood.append(C.capsule(top - Vector((0, 0, 0.7)), tip, 0.19, 0.1, seg=10))
    trunk = group(wood, 0, 240, 0.035, smooth=3, name="trunk")
    # canopy: one big crown and 4-5 big lumps around it, fused
    cc = top + Vector((0, 0, 1.7))
    lumps = [ellipsoid(cc, 2.25, (1.0, 1.0, 0.82))]
    n = 4 + variant % 2
    for k in range(n):
        a = 2 * math.pi * k / n + rnd.uniform(-0.35, 0.35)
        rr = rnd.uniform(1.3, 1.8)
        r = rnd.uniform(1.25, 1.65)
        lumps.append(ellipsoid(cc + Vector((math.cos(a) * rr, math.sin(a) * rr, rnd.uniform(-0.7, 0.5))), r, (1, 1, 0.85)))
    lumps.append(ellipsoid(cc + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 1.4)), 1.35, (1, 1, 0.85)))
    crown = group(lumps, 1, 1100, 0.07, smooth=12, factor=0.6, name="crown")
    return finish(f"broadleaf_{variant}", [trunk, crown], ao_dist=2.2)


def parasol(variant):
    rnd = random.Random(200 + variant)
    h = 5.6
    lean = Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), 0))
    mid = Vector((0, 0, h * 0.55)) + lean * 0.4
    top = Vector((0, 0, h)) + lean
    wood = flared_trunk((0, 0, -0.3), mid, 0.55, 0.3, 0.24, roots=3, rnd=rnd)
    wood.append(C.capsule(mid, top, 0.24, 0.15, seg=10))
    b1 = mid + Vector((1.8, 0.4, 1.6))
    b2 = mid + Vector((-1.5, -0.8, 1.8))
    wood.append(C.capsule(mid, b1, 0.15, 0.08, seg=8))
    wood.append(C.capsule(mid, b2, 0.15, 0.08, seg=8))
    trunk = group(wood, 0, 240, 0.035, smooth=3, name="trunk")
    shelves = [ellipsoid(top + Vector((0, 0, 0.25)), 3.1, (1.0, 0.95, 0.3)),
               ellipsoid(top + Vector((0.6, 0.2, 0.95)), 2.3, (1.0, 0.95, 0.34)),
               ellipsoid(top + Vector((-0.4, -0.3, 1.55)), 1.5, (1.0, 1.0, 0.42)),
               ellipsoid(b1 + Vector((0, 0, 0.15)), 1.2, (1, 1, 0.48)),
               ellipsoid(b2 + Vector((0, 0, 0.15)), 1.1, (1, 1, 0.48))]
    crown = group(shelves, 1, 950, 0.06, smooth=10, name="crown")
    return finish(f"parasol_{variant}", [trunk, crown], ao_dist=1.6)


def column_tree():
    wood = flared_trunk((0, 0, -0.3), (0, 0, 2.2), 0.45, 0.24, 0.18, roots=3, rnd=random.Random(5), root_len=0.45)
    trunk = group(wood, 0, 130, 0.035, smooth=3, name="trunk")
    lumps = [ellipsoid((0, 0, 4.9), 1.5, (1, 1, 2.3)),
             ellipsoid((0.25, 0.1, 7.9), 1.05, (1, 1, 1.7)),
             ellipsoid((-0.35, 0.3, 3.4), 1.25, (1, 1, 1.2))]
    crown = group(lumps, 1, 440, 0.06, smooth=10, name="crown")
    return finish("column", [trunk, crown], ao_dist=1.5)


def bush(variant):
    rnd = random.Random(300 + variant)
    lumps = [ellipsoid((0, 0, 0.55), 0.9, (1, 1, 0.78))]
    n = 3 + variant % 2
    for k in range(n):
        a = 2 * math.pi * k / n + rnd.uniform(0, 0.7)
        rr = rnd.uniform(0.75, 0.95)
        r = rnd.uniform(0.5, 0.66)
        lumps.append(ellipsoid((math.cos(a) * rr, math.sin(a) * rr, r * 0.6), r, (1, 1, 0.85)))
    lumps.append(ellipsoid((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), 1.05), 0.5, (1, 1, 0.85)))
    # sink the base into the ground a little (flatten where it presses)
    b = group(lumps, 1, 440, 0.035, smooth=10, factor=0.6, name="bush")
    return finish(f"bush_{variant}", [b], ao_dist=0.8)


# ------------------------------------------------------------------ rocks

def _rock_obj(rnd, loc, size, squash):
    """Chunky polyhedron (random plane cuts) that the sculpt pass rounds into a soft boulder."""
    me = bpy.data.meshes.new("rock")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    for k in range(rnd.randint(6, 9)):
        n = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.6, 1))).normalized()
        d = rnd.uniform(0.62, 0.85)
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=n * d, plane_no=n, clear_outer=True)
        edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.holes_fill(bm, edges=edges)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("rock", me)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    o.scale = (size * squash[0], size * squash[1], size * squash[2])
    o.rotation_euler = (0, 0, rnd.uniform(0, 6.28))
    return o


def boulder(variant):
    rnd = random.Random(400 + variant)
    r = _rock_obj(rnd, (0, 0, 0.25), 1.0, (1.0, 1.0, 0.8))
    # light remesh keeps the planes but rounds every edge into a soft bevel
    g = group([r], 1, 260, 0.04, smooth=9, factor=0.5, name="rock")
    return finish(f"boulder_{variant}", [g], ao_dist=0.6)


def rock_cluster(variant):
    rnd = random.Random(450 + variant)
    gs = []
    for k in range(4):
        s = 1.0 if k == 0 else rnd.uniform(0.38, 0.62)
        a = rnd.uniform(0, 6.28)
        o = Vector((0, 0, 0)) if k == 0 else Vector((math.cos(a), math.sin(a), 0)) * rnd.uniform(1.05, 1.5)
        r = _rock_obj(rnd, o + Vector((0, 0, s * 0.3)), s, (1.15, 1.0, rnd.uniform(0.65, 1.0)))
        gs.append(group([r], 1, 240 if k == 0 else 110, 0.03 * s + 0.01, smooth=9, name=f"r{k}"))
    return finish(f"rocks_{variant}", gs, ao_dist=0.8)


def spire(variant):
    rnd = random.Random(500 + variant)
    objs = []
    z = 0.0
    r = rnd.uniform(2.2, 2.7)
    for k in range(5):
        h = rnd.uniform(2.4, 3.4)
        objs.append(ellipsoid((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), z + h * 0.5), 1.0, (r, r * 0.9, h * 0.62)))
        z += h * 0.82
        r *= rnd.uniform(0.74, 0.88)
    objs.append(ellipsoid((0, 0, z + 0.4), 1.0, (r * 1.7, r * 1.55, 0.95)))
    g = group(objs, 1, 900, 0.1, smooth=10, name="spire")
    # banding: alternate shelves -> pattern from height
    return finish(f"spire_{variant}", [g], ao_dist=2.0,
                  pattern=lambda co: 0.5 + 0.5 * math.cos(co.z * 2.2))


# ------------------------------------------------------------------ cacti

def saguaro(variant):
    rnd = random.Random(600 + variant)
    h = rnd.uniform(3.8, 5.0)
    segs = [((0, 0, -0.2), (0, 0, h), 0.46)]
    objs = [C.capsule((0, 0, -0.2), (0, 0, h), 0.47, 0.44, seg=20)]
    arms = 1 + variant % 3
    for k in range(arms):
        s = -1.0 if k % 2 == 0 else 1.0
        ay = rnd.uniform(1.4, h - 1.4)
        a = rnd.uniform(-0.5, 0.5) + (0.0 if s > 0 else math.pi)
        d = Vector((math.cos(a), math.sin(a), 0))
        out = rnd.uniform(0.85, 1.1)
        up = rnd.uniform(1.0, 1.7)
        p0 = Vector((0, 0, ay))
        p1 = p0 + d * out * 0.75 + Vector((0, 0, -0.05))
        p2 = p0 + d * out + Vector((0, 0, 0.35))
        p3 = p0 + d * out + Vector((0, 0, up))
        objs.append(C.tube([p0, p1, p2, p3], [0.3, 0.3, 0.3, 0.29], sides=14))
        segs += [(p0, p1, 0.3), (p1, p2, 0.3), (p2, p3, 0.3)]
    body = group(objs, 1, 760, 0.035, smooth=6, name="body")
    fl = []
    for k in range(3):
        a = 2 * math.pi * k / 3
        fl.append(ellipsoid((math.cos(a) * 0.2, math.sin(a) * 0.2, h + 0.4), 0.11, (1, 1, 0.8), seg=10, rings=6))
    blossoms = group(fl, 2, 90, 0.025, smooth=2, name="fl")
    return finish(f"saguaro_{variant}", [body, blossoms], ao_dist=0.7, pattern=_ribs(segs, 12))


def _ribs(segs, n):
    segs = [(Vector(a), Vector(b), r) for a, b, r in segs]

    def f(co):
        best, ang = 1e9, 0.0
        for a, b, r in segs:
            ab = b - a
            t = max(0.0, min(1.0, (co - a).dot(ab) / ab.length_squared))
            p = a + ab * t
            dist = (co - p).length
            if dist < best:
                best = dist
                ax = ab.normalized()
                ref = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((1, 0, 0))
                x = ax.cross(ref).normalized()
                y = ax.cross(x)
                v = co - p
                ang = math.atan2(v.dot(y), v.dot(x))
        return 0.5 + 0.5 * math.cos(ang * n)
    return f


def pad_cactus(variant):
    rnd = random.Random(700 + variant)
    pads = [(Vector((0, 0, 0.55)), 0.0, 0.0)]
    for k in range(5):
        parent = pads[rnd.randint(0, len(pads) - 1)]
        a = rnd.uniform(-0.9, 0.9)
        p = parent[0] + Vector((math.sin(a) * 0.5, math.cos(a) * 0.12, 0.65))
        pads.append((p, a, rnd.uniform(0, 6.28)))
    objs = []
    fl = []
    for p, tilt, rot in pads:
        o = ellipsoid(p, 0.45, (1.0, 0.3, 1.25), seg=16, rings=10)
        o.rotation_euler = (0, tilt, rot)
        objs.append(o)
        top = p + (Matrix.Rotation(rot, 3, "Z") @ Matrix.Rotation(tilt, 3, "Y") @ Vector((0, 0, 0.58)))
        fl.append(ellipsoid(top, 0.075, seg=8, rings=5))
    body = group(objs, 1, 640, 0.025, smooth=6, name="body")
    blossoms = group(fl, 2, 110, 0.02, smooth=1, name="fl")
    return finish(f"pad_{variant}", [body, blossoms], ao_dist=0.5)


# ------------------------------------------------------------------ conifers, palms, desert plants

def _scallop(obj, r_from, lobes, depth, droop, phase, z_of=None):
    """Push the rim of a lathe outward in `lobes` soft lobes that droop at their tips."""
    C.apply_xform(obj)
    me = obj.data
    for v in me.vertices:
        x, y, z = v.co
        r = math.hypot(x, y)
        if r < r_from:
            continue
        a = math.atan2(y, x)
        k = (r - r_from) / max(r, 1e-4)
        s = 0.5 + 0.5 * math.cos(lobes * a + phase)
        f = 1.0 - depth * (1.0 - s) * k * 2.0
        v.co.x = x * f
        v.co.y = y * f
        v.co.z = z - droop * s * k * 2.0
    me.update()
    return obj


def _snow_mask(co, n, bvh):
    """Where snow would settle: upward-facing and open to the sky (A channel of pines)."""
    up = max(0.0, min(1.0, (n.z - 0.12) / 0.45))
    if up <= 0.0:
        return 0.0
    hit = bvh.ray_cast(co + n * 0.03 + Vector((0, 0, 0.02)), Vector((0, 0, 1)), 12.0)
    open_sky = 0.25 if hit[0] is not None else 1.0
    return up * up * (3 - 2 * up) * open_sky


def pine(variant):
    """Conifer: flared trunk and stacked soft skirts whose rims fall in drooping lobes.
    Parts: 0 trunk, 1 needles. Pattern A = snow mask (upward and open to the sky), so one
    mesh serves green and snowy forests: scenery_props.gd paints the snow."""
    rnd = random.Random(800 + variant)
    tiers = [5, 4, 6][variant]
    trunk = group(flared_trunk((0, 0, -0.3), (0, 0, 3.4), 0.42, 0.24, 0.16, roots=3, rnd=rnd, root_len=0.35),
                  0, 90, 0.035, smooth=3, name="trunk")
    skirts = []
    z = 1.5
    for t in range(tiers):
        f = t / max(tiers - 1, 1)
        R = (2.75 - 1.75 * f) * rnd.uniform(0.94, 1.06)
        h = (2.5 - 0.8 * f) * (5.0 / tiers) ** 0.5
        prof = [(0.0, z + h), (0.2 * R, z + h * 0.78), (0.52 * R, z + h * 0.4), (0.86 * R, z + 0.06),
                (R, z - 0.16), (0.9 * R, z - 0.32), (0.55 * R, z - 0.16), (0.2 * R, z + 0.12), (0.0, z + 0.2)]
        ph = rnd.uniform(0, 6.28)
        lobes = 7 if t < tiers - 1 else 5
        sk = C.lathe(prof, seg=28)
        skirts.append(_scallop(sk, R * 0.5, lobes, 0.12, 0.2, ph))
        z += h * 0.6
    needles = group(skirts, 1, {4: 400, 5: 460, 6: 520}[tiers], 0.05, smooth=6, factor=0.5, name="needles")
    return finish(f"pine_{variant}", [trunk, needles], ao_dist=1.4, pattern_nb=_snow_mask)


PALM_SHAPES = [(7.5, 1.6), (9.0, 2.4), (6.5, 0.9)]


def palm(variant):
    """Curved palm: ringed trunk that swells at each node, chunky arching fronds with a few
    soft lobes per side, coconuts. Parts: 0 trunk, 1 fronds, 2 coconuts.
    Pattern A = 0 at a trunk ring's groove, 1 on its swell."""
    rnd = random.Random(850 + variant)
    H, bend = PALM_SHAPES[variant]

    def centre(t):
        return Vector((bend * t * t, 0, H * t - 0.3))

    rings = 13
    tr = []
    for k in range(rings):
        t0, t1 = k / rings, (k + 1) / rings
        a, b = centre(t0), centre(t1)
        r = 0.36 - 0.15 * t0
        mid = (a + b) / 2
        d = (b - a)
        o = ellipsoid((0, 0, 0), 1.0, seg=12, rings=6)
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        o.matrix_world = Matrix.Translation(mid + d * 0.08) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((r * 1.08, r * 1.08, d.length * 0.62, 1))
        tr.append(o)
    tr.append(C.capsule(centre(0.0) + Vector((0, 0, -0.1)), centre(0.12), 0.45, 0.34, seg=12))
    trunk = group(tr, 0, 240, 0.035, smooth=3, name="trunk")
    top = centre(1.0) + Vector((0, 0, 0.1))
    fr = []
    n = 9 + variant % 2
    for f in range(n):
        a = 2 * math.pi * f / n + rnd.uniform(-0.15, 0.15)
        fr.append(_frond(top, a, rnd.uniform(3.3, 4.1), rnd.uniform(0.7, 1.3), rnd.uniform(2.1, 3.0)))
    fronds = _join_plain(fr, 1, "fronds")
    nuts = []
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.3
        nuts.append(ellipsoid(top + Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, -0.42)), 0.21, seg=10, rings=6))
    cn = group(nuts, 2, 90, 0.025, smooth=2, name="nuts")

    def pat(co):
        # rings along the trunk: phase from the height along the curve
        t = max(0.0, min(1.0, (co.z + 0.3) / H))
        return 0.5 + 0.5 * math.cos(t * rings * 2 * math.pi)
    return finish(f"palm_{variant}", [trunk, fronds, cn], ao_dist=1.0, pattern=pat)


def _frond(top, a, L, lift, droop, rows=7):
    """One chunky palm frond: a thick leaf with a raised rib, a V cross-section and soft
    notched lobes along both edges (alternate rows tuck in). Explicit low-poly shell."""
    d = Vector((math.cos(a), math.sin(a), 0))
    side = Vector((-d.y, d.x, 0))
    me = bpy.data.meshes.new("frond")
    bm = bmesh.new()
    top_rows, bot_rows = [], []
    for i in range(rows + 1):
        t = i / rows
        p = top + d * L * t + Vector((0, 0, lift * t - droop * t * t))
        tang = (d * L + Vector((0, 0, lift - 2 * droop * t))).normalized()
        up = tang.cross(side).normalized()
        if up.z < 0:
            up = -up
        w = (math.sin(min(t * 1.15, 1.0) * math.pi) * 0.62 + 0.05) * (1.0 if i % 2 == 0 or i == rows else 0.72)
        th = 0.06 * (1 - t) + 0.02
        fold = w * 0.32
        pts = [p + side * w - up * fold, p + up * 0.06, p - side * w - up * fold]
        top_rows.append([bm.verts.new(q + up * th) for q in pts])
        bot_rows.append([bm.verts.new(q - up * th) for q in pts])
    for i in range(rows):
        for j in range(2):
            bm.faces.new((top_rows[i][j], top_rows[i][j + 1], top_rows[i + 1][j + 1], top_rows[i + 1][j]))
            bm.faces.new((bot_rows[i][j + 1], bot_rows[i][j], bot_rows[i + 1][j], bot_rows[i + 1][j + 1]))
        for j in (0, 2):
            bm.faces.new((top_rows[i][j], top_rows[i + 1][j], bot_rows[i + 1][j], bot_rows[i][j]))
    bm.faces.new([top_rows[0][j] for j in range(3)] + [bot_rows[0][j] for j in range(2, -1, -1)])
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("frond", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _join_plain(objs, part, name):
    o = C.join(objs, name)
    C.shade_smooth(o)
    o["part"] = part
    return o


def barrel_cactus(variant):
    """Squat barrel with soft ribs (pattern A ridge 1 / groove 0) and a crown of blossoms."""
    ribs = 14
    prof = [(0.0, 1.0), (0.22, 0.97), (0.43, 0.82), (0.53, 0.55), (0.52, 0.24), (0.44, -0.08), (0.0, -0.1)]
    o = C.lathe(prof, seg=ribs * 3)
    C.apply_xform(o)
    for v in o.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        k = 1.0 - 0.09 * (0.5 - 0.5 * math.cos(ribs * a))
        v.co.x *= k
        v.co.y *= k
    body = group([o], 1, 360, 0.02, smooth=2, name="body")
    fl = []
    for k in range(6):
        a = 2 * math.pi * k / 6 + variant
        fl.append(ellipsoid((math.cos(a) * 0.15, math.sin(a) * 0.15, 0.98), 0.085, (1, 1, 0.75), seg=8, rings=5))
    blossoms = group(fl, 2, 70, 0.02, smooth=1, name="fl")
    return finish(f"barrel_{variant}", [body, blossoms], ao_dist=0.5,
                  pattern=lambda co: 0.5 + 0.5 * math.cos(ribs * math.atan2(co.y, co.x)))


def desert_shrub(variant):
    """Dry desert shrub: a few twiggy stems carrying soft fused puffs. 0 twigs, 1 puffs."""
    rnd = random.Random(870 + variant)
    tw = []
    pf = []
    for k in range(6):
        a = 2 * math.pi * k / 6 + rnd.uniform(-0.4, 0.4)
        rr = rnd.uniform(0.35, 0.8)
        tip = Vector((math.cos(a) * rr, math.sin(a) * rr, rnd.uniform(0.45, 0.9)))
        tw.append(C.capsule((0, 0, -0.05), tip, 0.06, 0.03, seg=6))
        r = rnd.uniform(0.2, 0.28)
        pf.append(ellipsoid(tip + Vector((0, 0, 0.06)), r, (1, 1, 0.85), seg=10, rings=6))
    pf.append(ellipsoid((0, 0, 0.42), 0.3, (1, 1, 0.8), seg=10, rings=6))
    twigs = group(tw, 0, 90, 0.018, smooth=2, name="twigs")
    puffs = group(pf, 1, 340, 0.025, smooth=4, name="puffs")
    return finish(f"shrub_{variant}", [twigs, puffs], ao_dist=0.6)


def _veg_builders():
    out = []
    out += [("pine", lambda v=v: pine(v)) for v in range(3)]
    out += [("palm", lambda v=v: palm(v)) for v in range(3)]
    out += [("barrel", lambda v=v: barrel_cactus(v)) for v in range(2)]
    out += [("shrub", lambda v=v: desert_shrub(v)) for v in range(2)]
    return out


# ------------------------------------------------------------------ crowd

def _disc(center, normal, rx, ry, bulge, sides=6, up=(0, 0, 1)):
    """Low-poly domed disc lying on a surface (eyes, highlights): `sides` triangles."""
    n = Vector(normal).normalized()
    x = Vector(up).cross(n).normalized()
    y = n.cross(x)
    me = bpy.data.meshes.new("disc")
    bm = bmesh.new()
    c = bm.verts.new(Vector(center) + n * bulge)
    ring = []
    for i in range(sides):
        a = 2 * math.pi * i / sides
        ring.append(bm.verts.new(Vector(center) + x * math.cos(a) * rx + y * math.sin(a) * ry))
    for i in range(sides):
        bm.faces.new((c, ring[i], ring[(i + 1) % sides]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("disc", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _arc(center, normal, radius, width, a0, a1, steps=6, up=(0, 0, 1)):
    """Thin curved strip on a surface (a smile)."""
    n = Vector(normal).normalized()
    x = Vector(up).cross(n).normalized()
    y = n.cross(x)
    me = bpy.data.meshes.new("arc")
    bm = bmesh.new()
    prev = None
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        d = x * math.cos(a) + y * math.sin(a)
        w = width * (0.55 + 0.45 * math.sin(math.pi * i / steps))
        p_in = Vector(center) + d * (radius - w)
        p_out = Vector(center) + d * (radius + w)
        vi, vo = bm.verts.new(p_in), bm.verts.new(p_out)
        if prev:
            bm.faces.new((prev[0], prev[1], vo, vi))
        prev = (vi, vo)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("arc", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _on_ell(c, r, sc, d):
    """Point and normal on the ellipsoid (centre c, radius r, axis scales sc) along direction d."""
    c = Vector(c)
    d = Vector(d).normalized()
    ax = (r * sc[0], r * sc[1], r * sc[2])
    t = 1.0 / math.sqrt((d.x / ax[0]) ** 2 + (d.y / ax[1]) ** 2 + (d.z / ax[2]) ** 2)
    p = c + d * t
    q = p - c
    n = Vector((q.x / ax[0] ** 2, q.y / ax[1] ** 2, q.z / ax[2] ** 2)).normalized()
    return p, n


def _half_disc(center, normal, rx, ry, bulge, sides=6, up=(0, 0, 1)):
    """Open cheering mouth: a D shape (flat top, round bottom) lying on a surface."""
    n = Vector(normal).normalized()
    x = Vector(up).cross(n).normalized()
    y = n.cross(x)
    me = bpy.data.meshes.new("hdisc")
    bm = bmesh.new()
    c = bm.verts.new(Vector(center) + n * bulge - y * ry * 0.35)
    ring = []
    for i in range(sides + 1):
        a = math.pi + math.pi * i / sides
        ring.append(bm.verts.new(Vector(center) + x * math.cos(a) * rx + y * math.sin(a) * ry))
    for i in range(sides):
        bm.faces.new((c, ring[i], ring[i + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("hdisc", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _shell(c, r, sc, plane_co, plane_no, seg=14, rings=8):
    """Part of an ellipsoid kept on one side of a plane (hair caps, hats)."""
    o = ellipsoid(c, r, sc, seg=seg, rings=rings)
    C.apply_xform(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                                 plane_co=Vector(plane_co) - o.location, plane_no=Vector(plane_no).normalized(), clear_outer=True)
    # close the cut so the voxel remesh sees a solid
    edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    if edges:
        bmesh.ops.holes_fill(bm, edges=edges)
    bm.to_mesh(o.data)
    bm.free()
    return o


def _star(center, normal, r_out, r_in, depth, up=(0, 0, 1)):
    """Flat five-pointed star badge lying on a surface."""
    pts = []
    for i in range(10):
        a = math.pi / 2 + math.pi * i / 5
        rr = r_out if i % 2 == 0 else r_in
        pts.append((math.cos(a) * rr, math.sin(a) * rr))
    o = C.extrude_poly(pts, depth)
    n = Vector(normal).normalized()
    x = Vector(up).cross(n).normalized()
    y = n.cross(x)
    m = Matrix((x, y, n)).transposed().to_4x4()
    o.matrix_world = Matrix.Translation(Vector(center) + n * depth * 0.5) @ m
    return o


# Fan poses: hands, elbows (None = straight arm) and accessories. Blender +Y is the front.
FAN_POSES = [
    # 0 cheer: both arms up in a V, spiky tuft, open mouth
    dict(hands=[(-0.44, 0.06, 1.64), (0.44, 0.06, 1.64)], elbows=[None, None], hair="tuft", mouth="open"),
    # 1 wave: one arm high and bent, the other down, ponytail, smile
    dict(hands=[(-0.5, 0.1, 1.58), (0.34, 0.06, 0.6)], elbows=[(-0.46, 0.04, 1.12), None], hair="pony", mouth="smile"),
    # 2 clap: hands together in front, bobble hat and scarf (winter fan)
    dict(hands=[(-0.06, 0.34, 1.0), (0.06, 0.34, 1.0)], elbows=[(-0.32, 0.16, 0.82), (0.32, 0.16, 0.82)], hair="beanie", mouth="open"),
    # 3 round-eared critter waving a pennant
    dict(hands=[(-0.34, 0.06, 0.6), (0.42, 0.1, 1.42)], elbows=[None, (0.44, 0.02, 1.0)], hair="ears", mouth="open", pennant=True),
    # 4 holds a star sign above the head
    dict(hands=[(-0.33, 0.1, 1.9), (0.33, 0.1, 1.9)], elbows=[(-0.4, 0.06, 1.38), (0.4, 0.06, 1.38)], hair="bob", mouth="smile", sign=True),
    # 5 fist pump in a cap, other hand on the hip
    dict(hands=[(-0.36, 0.0, 0.74), (0.3, 0.06, 1.78)], elbows=[(-0.46, -0.04, 0.95), (0.4, 0.04, 1.3)], hair="cap", mouth="open"),
]


def spectator(variant):
    """Chibi fan, about 1.7 m: big round head (about 40% of the height) with a simple face
    that reads at a distance, soft pear body, mitten hands, one of six poses.
    Parts: 0 cheek blush / inner ear, 1 shirt + sleeves (tinted per instance), 2 hair / hat,
    3 skin, 4 trousers, 5 face dark, 6 white (eye shine, sign), 7 shoes / sticks."""
    pose = FAN_POSES[variant]
    rnd = random.Random(900 + variant)
    sh_z = 0.98
    # legs and hips (trousers)
    legs = [C.capsule((-0.12, 0, 0.14), (-0.115, 0, 0.5), 0.1, 0.11, seg=10),
            C.capsule((0.12, 0, 0.14), (0.115, 0, 0.5), 0.1, 0.11, seg=10),
            ellipsoid((0, 0, 0.56), 0.25, (1.02, 0.82, 0.55), seg=12, rings=6)]
    pants = group(legs, 4, 70, 0.02, smooth=4, name="pants")
    shoes = group([ellipsoid((-0.13, 0.05, 0.07), 0.12, (1, 1.45, 0.68), seg=10, rings=6),
                   ellipsoid((0.13, 0.05, 0.07), 0.12, (1, 1.45, 0.68), seg=10, rings=6)], 7, 40, 0.02, smooth=3, name="shoes")
    # pear-shaped torso, arms as sleeves to the wrists
    torso = [ellipsoid((0, 0, 0.83), 0.26, (1.0, 0.82, 1.05), seg=14, rings=8),
             ellipsoid((0, 0.01, 0.7), 0.28, (1.08, 0.9, 0.72), seg=14, rings=8)]
    hands = []
    for k, s in enumerate((-1, 1)):
        sh = Vector((0.2 * s, 0, sh_z))
        hand = Vector(pose["hands"][k])
        el = pose["elbows"][k]
        wrist = hand + (sh - hand).normalized() * 0.07
        if el is None:
            torso.append(C.capsule(sh, wrist, 0.082, 0.068, seg=8))
        else:
            el = Vector(el)
            torso.append(C.capsule(sh, el, 0.082, 0.074, seg=8))
            torso.append(C.capsule(el, wrist, 0.074, 0.066, seg=8))
        hands.append(ellipsoid(hand, 0.082, (1, 0.9, 1), seg=8, rings=5))
    groups = [pants, shoes]
    head_c = Vector((0, 0.01, 1.36))
    hr = 0.31
    hsc = (1.0, 0.94, 0.96)
    extra_skin = []
    acc = []        # part 2 pieces
    if pose["hair"] == "beanie":
        # chunky scarf with a hanging tail
        acc.append(C.torus((0, 0.01, 1.07), R=0.17, r=0.075, scale=(1.05, 0.95, 1.0), seg=16, rseg=8))
        acc.append(C.capsule((0.12, 0.17, 1.04), (0.17, 0.22, 0.8), 0.06, 0.05, seg=8))
    shirt = group(torso, 1, 190, 0.022, smooth=3, name="shirt")
    groups.append(shirt)
    # head: one smooth ellipsoid kept exact so the face sits on it
    head = plain(ellipsoid(head_c, hr, hsc, seg=14, rings=9), 3, "head")
    groups.append(head)
    groups.append(group(hands, 3, 44, 0.015, smooth=2, name="hands"))
    hair = pose["hair"]
    if hair in ("tuft", "pony", "bob"):
        cap = _shell(head_c + Vector((0, -0.02, 0.03)), hr * 1.04, (1.02, 0.98, 0.94),
                     head_c + Vector((0, 0.06, 0.02)), (0, 0.7, -0.72), seg=14, rings=8)
        acc.append(cap)
        if hair == "tuft":
            for k in range(3):
                a = (k - 1) * 0.45
                base = head_c + Vector((math.sin(a) * 0.08, -0.04, hr * 0.9))
                tip = base + Vector((math.sin(a) * 0.12, 0.05 + k * 0.02, 0.17 - abs(k - 1) * 0.05))
                acc.append(C.capsule(base, tip, 0.075, 0.02, seg=8))
        elif hair == "pony":
            acc.append(ellipsoid(head_c + Vector((0, -0.36, -0.02)), 0.13, (0.85, 0.9, 1.35), seg=10, rings=6))
            acc.append(C.capsule(head_c + Vector((0, -0.25, 0.1)), head_c + Vector((0, -0.34, 0.02)), 0.07, 0.08, seg=8))
        else:
            # rounded bob that hangs to the jaw at the sides and back
            acc.append(_shell(head_c + Vector((0, -0.07, -0.03)), hr * 1.05, (1.07, 0.96, 0.95),
                              head_c + Vector((0, 0.04, 0)), (0, 1.0, -0.35), seg=14, rings=8))
    elif hair == "beanie":
        acc.append(_shell(head_c + Vector((0, -0.01, 0.02)), hr * 1.06, (1.02, 1.0, 1.0),
                          head_c + Vector((0, 0, 0.1)), (0, 0.1, -1.0), seg=14, rings=8))
        acc.append(C.torus(head_c + Vector((0, -0.01, 0.12)), R=hr * 0.98, r=0.06, scale=(1.02, 0.97, 1.0), seg=18, rseg=8))
        acc.append(ellipsoid(head_c + Vector((0, -0.02, hr * 1.12)), 0.09, seg=10, rings=6))
    elif hair == "cap":
        acc.append(_shell(head_c + Vector((0, -0.01, 0.02)), hr * 1.05, (1.02, 1.0, 0.98),
                          head_c + Vector((0, 0, 0.13)), (0, 0.15, -1.0), seg=14, rings=8))
        visor = ellipsoid(head_c + Vector((0, hr * 0.78, 0.15)), 0.2, (1.0, 1.0, 0.16), seg=12, rings=5)
        visor.rotation_euler = (math.radians(-12), 0, 0)
        acc.append(visor)
    elif hair == "ears":
        for s in (-1, 1):
            ear = ellipsoid(head_c + Vector((s * 0.21, -0.02, hr * 0.86)), 0.11, (1.0, 0.55, 1.0), seg=10, rings=6)
            ear.rotation_euler = (0, s * math.radians(-22), 0)
            extra_skin.append(ear)
    if acc:
        groups.append(group(acc, 2, {"beanie": 230, "pony": 150}.get(hair, 120), 0.018, smooth=3, name="hair"))
    if extra_skin:
        groups.append(group(extra_skin, 3, 70, 0.015, smooth=2, name="ears"))
        for s in (-1, 1):
            c = head_c + Vector((s * 0.215, 0.028, hr * 0.88))
            groups.append(plain(_disc(c, (s * 0.35, 1, 0.1), 0.055, 0.06, 0.008, sides=6), 0, "inner_ear"))
    # face: big dark eyes with a white shine, pink cheeks, mouth
    for s in (-1, 1):
        p, n = _on_ell(head_c, hr, hsc, (s * 0.34, 0.93, 0.06))
        groups.append(plain(_disc(p, n, 0.052, 0.074, 0.012, sides=8), 5, "eye"))
        groups.append(plain(_disc(p + n * 0.013 + Vector((-0.012 * s, 0, 0.024)), n, 0.018, 0.02, 0.003, sides=5), 6, "shine"))
        pc, nc = _on_ell(head_c, hr, hsc, (s * 0.6, 0.78, -0.2))
        groups.append(plain(_disc(pc, nc, 0.055, 0.032, 0.004, sides=6), 0, "cheek"))
    pm, nm = _on_ell(head_c, hr, hsc, (0, 0.97, -0.24))
    if pose["mouth"] == "open":
        groups.append(plain(_half_disc(pm + Vector((0, 0, 0.02)), nm, 0.07, 0.065, 0.008, sides=6), 5, "mouth"))
    else:
        groups.append(plain(_arc(pm + Vector((0, 0, 0.04)), nm, 0.07, 0.013, math.radians(205), math.radians(335), steps=5), 5, "mouth"))
    if pose.get("pennant"):
        hand = Vector(pose["hands"][1])
        groups.append(group([C.capsule(hand - Vector((0, 0, 0.2)), hand + Vector((0.02, 0, 0.75)), 0.022, 0.02, seg=6)], 7, 30, 0.012, smooth=1, name="stick"))
        flag = C.extrude_poly([(0, 0), (0, 0.32), (0.5, 0.17)], 0.03)
        flag.rotation_euler = (math.radians(90), 0, 0)
        flag.location = hand + Vector((0.03, 0.0, 0.38))
        groups.append(plain(flag, 1, "flag"))
    if pose.get("sign"):
        board = C.box((0, 0.12, 2.12), (1.0, 0.05, 0.5))
        C.hard_surface(board, bevel=0.06, segments=2, subdiv=0)
        groups.append(plain(board, 6, "sign"))
        frame = C.box((0, 0.1, 2.12), (1.08, 0.04, 0.58))
        C.hard_surface(frame, bevel=0.08, segments=2, subdiv=0)
        groups.append(plain(frame, 1, "sign_frame"))
        groups.append(plain(_star((0, 0.15, 2.12), (0, 1, 0), 0.2, 0.085, 0.02), 1, "sign_star"))
    return finish(f"fan_{variant}", groups, ao_dist=0.3, ao_rays=16)


# ------------------------------------------------------------------ main

def _want(name):
    only = [a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--only=")]
    return not only or any(name.startswith(o) for o in only[0].split(","))


def builders():
    """(name prefix, function) for every prop in the library, in export order."""
    out = []
    out += [("broadleaf", lambda v=v: broadleaf(v)) for v in range(4)]
    out += [("parasol", lambda v=v: parasol(v)) for v in range(2)]
    out += [("column", column_tree)]
    out += [("bush", lambda v=v: bush(v)) for v in range(4)]
    out += [("boulder", lambda v=v: boulder(v)) for v in range(4)]
    out += [("rocks", lambda v=v: rock_cluster(v)) for v in range(2)]
    out += [("spire", lambda v=v: spire(v)) for v in range(3)]
    out += [("saguaro", lambda v=v: saguaro(v)) for v in range(4)]
    out += [("pad", lambda v=v: pad_cactus(v)) for v in range(2)]
    out += [("fan", lambda v=v: spectator(v)) for v in range(len(FAN_POSES))]
    for extra in EXTRA_BUILDERS:
        out += extra()
    return out


EXTRA_BUILDERS = [_veg_builders]


def export(made, out):
    keep = {o.name for o in made}
    for o in list(bpy.context.scene.objects):
        if o.name not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    import os
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True,
                              export_normals=True, export_texcoords=False, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_cameras=False, export_lights=False, export_animations=False)
    print("[props] exported", out, sum(C.tri_count(o) for o in made), "tris total")


def main():
    """python3 props_scenery.py [--only=fan,pine] [--out=/path/test.glb]"""
    C.reset()
    out = OUT
    for a in sys.argv[1:]:
        if a.startswith("--out="):
            out = a.split("=", 1)[1]
    made = [fn() for name, fn in builders() if _want(name)]
    export(made, out)


if __name__ == "__main__":
    main()
