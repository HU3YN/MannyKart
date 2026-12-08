"""Shared helpers for Starlight Circuit's Blender model scripts (run with plain python3, `import bpy`).

Coordinates (Blender): X = right, Y = FORWARD (direction the kart drives), Z = up, metres.
The glTF exporter turns Blender (x, y, z) into Godot (x, z, -y), so Blender +Y becomes Godot -Z
(Godot's forward for karts). Model everything facing +Y.

Material naming contract (Godot's loader in kart_model.gd reads the prefix before the first "_"):
  skin_*    soft matte skin/fur       fabric_*  soft cloth (high roughness, sheen)
  paint_*   glossy lacquer + clearcoat   plastic_* semi-gloss plastic
  metal_*   chrome / steel            rubber_*  matte dark rubber
  eye_*     glossy eye white / iris / pupil   gloss_* tiny white highlight dots
  glow_*    emissive (lights)
  kpaint / kpaint2   (karts only) the racer's chosen kart colour; Godot recolours these.
"""
import bpy
import bmesh
import math
from mathutils import Vector, Matrix, Euler

# ------------------------------------------------------------------ scene

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _activate(obj):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)


# ------------------------------------------------------------------ materials

_mats = {}


def mat(name, color, rough=0.5, metal=0.0, coat=0.0, coat_rough=0.08, sheen=0.0, emit=0.0):
    """Principled material. color is (r, g, b) 0-1 sRGB-ish or a hex string like 'ff8a2a'."""
    if name in _mats:
        return _mats[name]
    if isinstance(color, str):
        h = color.lstrip('#')
        color = tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    lin = tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in color)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*lin, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if coat > 0:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = coat_rough
    if sheen > 0:
        b.inputs["Sheen Weight"].default_value = sheen
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*lin, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    _mats[name] = m
    return m


def skin(name, col, rough=0.62):
    return mat("skin_" + name, col, rough, sheen=0.3)


def fabric(name, col, rough=0.85):
    return mat("fabric_" + name, col, rough, sheen=0.5)


def paint(name, col, rough=0.3):
    return mat("paint_" + name, col, rough, coat=1.0)


def plastic(name, col, rough=0.4):
    return mat("plastic_" + name, col, rough)


def metal(name, col=(0.93, 0.94, 0.97), rough=0.15):
    return mat("metal_" + name, col, rough, metal=1.0)


def rubber(name="tyre", col=(0.075, 0.075, 0.085)):
    return mat("rubber_" + name, col, 0.95)


def eye(name, col, rough=0.08):
    return mat("eye_" + name, col, rough, coat=1.0, coat_rough=0.03)


def set_mat(obj, m):
    obj.data.materials.clear()
    obj.data.materials.append(m)
    return obj


# ------------------------------------------------------------------ primitives (all return the object)

def _finish(obj, loc, rot, scale, m, name):
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot)
    obj.scale = Vector(scale)
    if name:
        obj.name = name
    if m is not None:
        set_mat(obj, m)
    return obj


def sphere(loc=(0, 0, 0), r=1.0, scale=(1, 1, 1), rot=(0, 0, 0), m=None, name=None, seg=32, rings=16):
    me = bpy.data.meshes.new("sph")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
    bm.to_mesh(me)
    bm.free()
    return _finish(_link(bpy.data.objects.new("sph", me)), loc, rot, scale, m, name)


def box(loc=(0, 0, 0), size=(1, 1, 1), rot=(0, 0, 0), m=None, name=None):
    me = bpy.data.meshes.new("box")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(me)
    bm.free()
    return _finish(_link(bpy.data.objects.new("box", me)), loc, rot, size, m, name)


def cyl(loc=(0, 0, 0), r=0.5, depth=1.0, rot=(0, 0, 0), scale=(1, 1, 1), m=None, name=None, seg=32, r2=None):
    """Cylinder (or cone if r2 given) along local Z."""
    me = bpy.data.meshes.new("cyl")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=depth)
    bm.to_mesh(me)
    bm.free()
    return _finish(_link(bpy.data.objects.new("cyl", me)), loc, rot, scale, m, name)


def torus(loc=(0, 0, 0), R=0.5, r=0.1, rot=(0, 0, 0), scale=(1, 1, 1), m=None, name=None, seg=48, rseg=16):
    me = bpy.data.meshes.new("tor")
    bm = bmesh.new()
    for i in range(seg):
        a = 2 * math.pi * i / seg
        for j in range(rseg):
            b = 2 * math.pi * j / rseg
            bm.verts.new(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b)))
    bm.verts.ensure_lookup_table()
    for i in range(seg):
        for j in range(rseg):
            a = i * rseg + j
            b2 = ((i + 1) % seg) * rseg + j
            c = ((i + 1) % seg) * rseg + (j + 1) % rseg
            d = i * rseg + (j + 1) % rseg
            bm.faces.new((bm.verts[a], bm.verts[b2], bm.verts[c], bm.verts[d]))
    bm.to_mesh(me)
    bm.free()
    return _finish(_link(bpy.data.objects.new("tor", me)), loc, rot, scale, m, name)


def capsule(a, b, r0, r1=None, m=None, name=None, seg=24):
    """Rounded limb from point a to point b with radius r0 at a and r1 at b (a tapered capsule)."""
    r1 = r0 if r1 is None else r1
    a, b = Vector(a), Vector(b)
    d = b - a
    L = d.length
    me = bpy.data.meshes.new("cap")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=seg, radius1=r0, radius2=r1, depth=L)
    bm.to_mesh(me)
    bm.free()
    obj = _link(bpy.data.objects.new("cap", me))
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    obj.matrix_world = Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4()
    s0 = sphere(a, r0, seg=seg, rings=seg // 2)
    s1 = sphere(b, r1, seg=seg, rings=seg // 2)
    j = join([obj, s0, s1], name or "capsule")
    if m is not None:
        set_mat(j, m)
    return j


def tube(points, radii, m=None, name=None, sides=16):
    """Smooth tube through points (list of xyz) with per-point radius. Ends are rounded with spheres."""
    objs = []
    for i in range(len(points) - 1):
        objs.append(capsule(points[i], points[i + 1], radii[i], radii[i + 1], seg=sides))
    j = join(objs, name or "tube")
    if m is not None:
        set_mat(j, m)
    return j


def lathe(profile, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), m=None, name=None, seg=48):
    """Revolve a list of (radius, z) points around local Z."""
    me = bpy.data.meshes.new("lathe")
    bm = bmesh.new()
    rows = []
    for (rr, z) in profile:
        row = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            row.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), z)))
        rows.append(row)
    for k in range(len(rows) - 1):
        for i in range(seg):
            bm.faces.new((rows[k][i], rows[k][(i + 1) % seg], rows[k + 1][(i + 1) % seg], rows[k + 1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return _finish(_link(bpy.data.objects.new("lathe", me)), loc, rot, scale, m, name)


def extrude_poly(poly2d, depth, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), m=None, name=None):
    """Flat 2D outline (XY list) extruded along Z by depth, centred."""
    me = bpy.data.meshes.new("poly")
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, -depth / 2)) for (x, y) in poly2d]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return _finish(_link(bpy.data.objects.new("poly", me)), loc, rot, scale, m, name)


# ------------------------------------------------------------------ combining and smoothing

def apply_xform(obj):
    _activate(obj)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def join(objs, name="joined"):
    objs = [o for o in objs if o is not None]
    for o in objs:
        _activate(o)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    _activate(objs[0])
    for o in objs[1:]:
        o.select_set(True)
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def _apply_mod(obj, mod):
    _activate(obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def sculpt(objs, name, m=None, voxel=0.008, smooth=4, smooth_factor=0.5, target_tris=6000):
    """THE KEY TOOL for organic shapes: fuse primitives into one seamless sculpted surface.
    Joins the objects and voxel-remeshes them (melts every seam into a soft fillet), then
    remeshes again at the voxel size that gives about target_tris evenly sized triangles
    (even quads shade smoothly; decimation leaves facet bands), relaxes and shades smooth.
    voxel is the first-pass detail size: 0.006-0.012 m for racer parts."""
    obj = join(list(objs), name) if isinstance(objs, (list, tuple)) else objs
    obj.name = name
    rm = obj.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    rm.adaptivity = 0.0
    _apply_mod(obj, rm)
    area = sum(p.area for p in obj.data.polygons)
    v2 = max(voxel, math.sqrt(area / max(target_tris / 2.0, 1.0)))
    if v2 > voxel * 1.05:
        rm = obj.modifiers.new("remesh2", "REMESH")
        rm.mode = "VOXEL"
        rm.voxel_size = v2
        rm.adaptivity = 0.0
        _apply_mod(obj, rm)
    if smooth > 0:
        sm = obj.modifiers.new("smooth", "SMOOTH")
        sm.iterations = smooth
        sm.factor = smooth_factor
        _apply_mod(obj, sm)
    shade_smooth(obj)
    if m is not None:
        set_mat(obj, m)
    return obj


def decimate_to(obj, target_tris):
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris > target_tris:
        dm = obj.modifiers.new("dec", "DECIMATE")
        dm.ratio = target_tris / tris
        _apply_mod(obj, dm)
    return obj


def hard_surface(obj, bevel=0.015, segments=3, subdiv=1, angle=30.0):
    """Rounded hard-surface finish for kart parts: bevel the edges, optional subdivision,
    weighted normals so flat panels stay flat while edges read as soft highlights."""
    if bevel > 0:
        bv = obj.modifiers.new("bevel", "BEVEL")
        bv.width = bevel
        bv.segments = segments
        bv.limit_method = "ANGLE"
        bv.angle_limit = math.radians(angle)
        bv.harden_normals = False
        _apply_mod(obj, bv)
    if subdiv > 0:
        ss = obj.modifiers.new("subd", "SUBSURF")
        ss.levels = subdiv
        ss.render_levels = subdiv
        _apply_mod(obj, ss)
    shade_smooth(obj)
    wn = obj.modifiers.new("wn", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    _apply_mod(obj, wn)
    return obj


def subdivide(obj, levels=2):
    ss = obj.modifiers.new("subd", "SUBSURF")
    ss.levels = levels
    ss.render_levels = levels
    _apply_mod(obj, ss)
    shade_smooth(obj)
    return obj


def shade_smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


# ------------------------------------------------------------------ hierarchy

def node(name, loc=(0, 0, 0), parent=None):
    """Empty used as a named pivot/marker node (exported as a Node3D in Godot)."""
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.05
    _link(e)
    e.location = Vector(loc)
    if parent is not None:
        set_parent(e, parent)
    return e


def set_parent(child, parent):
    """Parent while keeping the child's world transform."""
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_world = mw
    return child


def pivot_to(obj, loc):
    """Move an object's origin to loc (world) without moving its geometry."""
    loc = Vector(loc)
    bpy.context.view_layer.update()
    mw = obj.matrix_world.copy()
    local = mw.inverted() @ loc
    obj.data.transform(Matrix.Translation(-local))
    obj.matrix_world = mw @ Matrix.Translation(local)
    return obj


# ------------------------------------------------------------------ export

def export_glb(path, root_names=None):
    """Export the whole scene to a .glb (modifiers applied, +Y up)."""
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
                              export_apply=True, export_texcoords=True, export_normals=True,
                              export_materials="EXPORT", export_cameras=False, export_lights=False,
                              export_animations=False)
    total = sum(tri_count(o) for o in bpy.context.scene.objects if o.type == "MESH")
    print(f"[blender] exported {path}: {total} tris, "
          f"{len([o for o in bpy.context.scene.objects if o.type == 'MESH'])} meshes, {len(bpy.data.materials)} materials")
    return total


# ------------------------------------------------------------------ face kit (shared so the cast reads as one family)

def make_eye(name, loc, r, iris_col, look=(0.0, 1.0, 0.0), squash=(0.9, 0.6, 1.15), iris_k=0.68, pupil_k=0.42,
             white="fbfaf6", lid_col=None, lid_angle=0.0, parent=None):
    """Big glossy cartoon eye centred at loc (eye faces along `look`, default +Y forward).
    squash = (width, depth, height) scale of the eyeball. Builds white + iris + pupil + two
    highlights (+ optional upper eyelid shell in lid_col tilted by lid_angle radians for attitude:
    positive = angry/determined inner-low, negative = sleepy/sad). Returns the eye object whose
    origin is the eye centre, named `name` (use Eye_L / Eye_R so Godot can blink it)."""
    loc = Vector(loc)
    lookv = Vector(look).normalized()
    q = Vector((0, 1, 0)).rotation_difference(lookv)
    def P(v):
        return loc + q @ Vector(v)
    parts = []
    w = sphere((0, 0, 0), r, squash, m=eye("white_" + white, white), seg=32, rings=16)
    w.matrix_world = Matrix.Translation(loc) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((*squash, 1))
    parts.append(w)
    fy = r * squash[1]
    ir = r * min(squash[0], squash[2]) * iris_k
    iris = sphere((0, 0, 0), ir, (1, 0.32, 1), m=eye("iris_" + (iris_col if isinstance(iris_col, str) else "c"), iris_col))
    iris.matrix_world = Matrix.Translation(P((0, fy * 0.93, 0))) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((1, 0.32, 1, 1))
    parts.append(iris)
    pu = sphere((0, 0, 0), ir * pupil_k / iris_k * 0.95, (1, 0.3, 1), m=eye("pupil", "120e18"))
    iris_front = fy * 0.93 + ir * 0.32
    pu.matrix_world = Matrix.Translation(P((0, iris_front - ir * 0.1, 0))) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((1, 0.3, 1, 1))
    parts.append(pu)
    for (hx, hz, hr) in ((0.32, 0.36, 0.26), (-0.22, -0.3, 0.12)):
        h = sphere((0, 0, 0), ir * hr, (1, 0.35, 1), m=mat("glow_highlight", "ffffff", 0.1, emit=1.5))
        h.matrix_world = Matrix.Translation(P((ir * hx, iris_front - ir * 0.04, ir * hz))) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((1, 0.35, 1, 1))
        parts.append(h)
    if lid_col is not None:
        lid = sphere((0, 0, 0), r * 1.07, (squash[0], squash[1], squash[2] * 0.62), m=skin("lid_" + str(lid_col), lid_col))
        lid.matrix_world = (Matrix.Translation(P((0, 0, r * squash[2] * 0.32))) @ q.to_matrix().to_4x4()
                            @ Matrix.Rotation(lid_angle, 4, "Y"))
        parts.append(lid)
    e = join(parts, name)
    pivot_to(e, loc)
    if parent is not None:
        set_parent(e, parent)
    return e


def make_brow(name, a, b, r, col, arch=0.015, parent=None):
    """Chunky rounded eyebrow from point a to point b, arched up by `arch` in the middle."""
    a, b = Vector(a), Vector(b)
    mid = (a + b) / 2 + Vector((0, 0, arch))
    o = tube([a, mid, b], [r * 0.7, r, r * 0.75], m=mat("hair_brow_" + str(col), col, 0.6), name=name, sides=12)
    shade_smooth(o)
    if parent is not None:
        set_parent(o, parent)
    return o


def make_mouth(name, center, width, curve=0.02, r=0.012, col="3a1020", open_h=0.0, tongue_col="ff7a8a",
               face_dir=(0, 1, 0), parent=None):
    """Smile line (curve > 0 smiles, < 0 frowns). open_h > 0 adds an open-mouth shape with a tongue."""
    c = Vector(center)
    hw = width / 2
    pts = [c + Vector((-hw, 0, curve * 0.6)), c + Vector((-hw * 0.5, 0.004, -curve * 0.2)), c + Vector((0, 0.006, -curve * 0.5)),
           c + Vector((hw * 0.5, 0.004, -curve * 0.2)), c + Vector((hw, 0, curve * 0.6))]
    parts = [tube(pts, [r * 0.8, r, r, r, r * 0.8], m=mat("mouth_" + col, col, 0.45), sides=10)]
    if open_h > 0:
        o = sphere(c + Vector((0, 0.0, -open_h * 0.45)), hw * 0.75, (1, 0.45, open_h / (hw * 0.75)), m=mat("mouth_" + col, col, 0.45))
        t = sphere(c + Vector((0, 0.012, -open_h * 0.75)), hw * 0.45, (1, 0.5, 0.45), m=skin("tongue", tongue_col))
        parts += [o, t]
    j = join(parts, name)
    shade_smooth(j)
    if parent is not None:
        set_parent(j, parent)
    return j


# ================================================================== round 8: soft, sculpted finish (added helpers;
# nothing above this line changed behaviour). Used by the racer scripts to remove hard / faceted edges.

def smooth_all(exclude=(), weighted=False):
    """Shade every mesh in the scene smooth (sphere/box/cyl primitives are created flat-shaded).
    exclude: name prefixes to leave alone. weighted=True also adds weighted normals."""
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH" or o.name.startswith(tuple(exclude)):
            continue
        shade_smooth(o)
        if weighted:
            wn = o.modifiers.new("wn", "WEIGHTED_NORMAL")
            wn.keep_sharp = False
            _apply_mod(o, wn)


def relax(obj, iterations=6, factor=0.6, volume=True):
    """Laplacian relax that keeps volume (no shrinking): irons out voxel steps and lumps."""
    if iterations <= 0:
        return obj
    if volume:
        ls = obj.modifiers.new("lap", "LAPLACIANSMOOTH")
        ls.iterations = iterations
        ls.lambda_factor = factor
        ls.lambda_border = 0.0
        ls.use_volume_preserve = True
        ls.use_normalized = True
        _apply_mod(obj, ls)
    else:
        sm = obj.modifiers.new("sm", "SMOOTH")
        sm.iterations = iterations
        sm.factor = factor
        _apply_mod(obj, sm)
    return obj


def sculpt_fine(objs, name, m=None, voxel=0.003, target_tris=1200, relax_iters=6, relax_factor=0.6, post=2):
    """Like sculpt() but for small, detailed forms (gloves, accessories): fuse at a FINE voxel so creases
    and finger grooves survive, relax the voxel steps away (volume kept), then collapse-decimate to the
    budget (triangles go where the curvature is) and give the result a light final relax. Smooth shaded."""
    obj = join(list(objs), name) if isinstance(objs, (list, tuple)) else objs
    obj.name = name
    rm = obj.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    rm.adaptivity = 0.0
    _apply_mod(obj, rm)
    relax(obj, relax_iters, relax_factor, True)
    shade_smooth(obj)
    hi = obj.copy()
    hi.data = obj.data.copy()
    _link(hi)
    decimate_to(obj, target_tris)
    relax(obj, post, 0.5, True)
    shade_smooth(obj)
    bake_normals(obj, hi)
    me = hi.data
    bpy.data.objects.remove(hi, do_unlink=True)
    bpy.data.meshes.remove(me)
    if m is not None:
        set_mat(obj, m)
    return obj


def bake_normals(obj, src):
    """Give obj (a decimated / low-poly mesh) the smooth shading normals of src (its dense smooth original),
    as custom split normals: the low-poly surface then lights like the sculpt it came from (no facet streaks)."""
    bpy.context.view_layer.update()
    dt = obj.modifiers.new("nrm", "DATA_TRANSFER")
    dt.object = src
    dt.use_loop_data = True
    dt.data_types_loops = {"CUSTOM_NORMAL"}
    dt.loop_mapping = "POLYINTERP_NEAREST"
    dt.mix_mode = "REPLACE"
    dt.mix_factor = 1.0
    _apply_mod(obj, dt)
    return obj


def _catmull_pts(points, sub):
    P = [Vector(p) for p in points]
    if len(P) < 3 or sub <= 1:
        return P
    ext = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(sub):
            t = k / sub
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(P[-1])
    return out


def section(a, r, flat, Nn, B):
    """Point of a tube cross-section at angle a: a circle (flat = 1) or, for flat < 1, a STADIUM of half-width r
    and half-thickness r*flat: flat faces with fully round (semicircular) edges instead of an ellipse's knife edge."""
    ca, sa = math.cos(a), math.sin(a)
    if flat >= 0.999:
        return Nn * (ca * r) + B * (sa * r)
    T = r * flat
    return Nn * (ca * T) + B * (sa * T + (r - T) * math.copysign(abs(sa) ** (1.0 / 3.0), sa))


def tube_round(points, radii, sides=12, sub=3, caps=3, m=None, name="tube", flat=1.0, side_hint=(0, 0, 1),
               tip=False):
    """Clean quad tube along a Catmull-Rom path with per-point radius and HEMISPHERICAL end caps (no flat cap
    disc, no hard rim). flat < 1 squashes the section across side_hint into a soft lozenge whose edges stay round
    (stadium section, see section()). tip=True ends in a point with a rounded shoulder instead of the end cap."""
    P = _catmull_pts(points, sub)
    n = len(P)
    rv = list(radii)
    R = []
    for i in range(n):
        u = i / (n - 1) * (len(rv) - 1)
        j = min(int(u), len(rv) - 2)
        f = u - j
        R.append(rv[j] * (1 - f) + rv[j + 1] * f)
    t0 = (P[1] - P[0]).normalized()
    t1 = (P[-1] - P[-2]).normalized()
    pre, prer, post, postr = [], [], [], []
    for j in range(caps, 0, -1):
        a = (j / (caps + 0.25)) * math.pi / 2
        pre.append(P[0] - t0 * R[0] * math.sin(a))
        prer.append(R[0] * math.cos(a))
    if not tip:
        for j in range(1, caps + 1):
            a = (j / (caps + 0.25)) * math.pi / 2
            post.append(P[-1] + t1 * R[-1] * math.sin(a))
            postr.append(R[-1] * math.cos(a))
    pts = pre + P + post
    rr = prer + R + postr
    S = Vector(side_hint).normalized()
    bm = bmesh.new()
    rings = []
    N = len(pts)
    prevN = None
    for i, p in enumerate(pts):
        T = (pts[min(i + 1, N - 1)] - pts[max(i - 1, 0)]).normalized()
        Nn = S - T * S.dot(T)
        if Nn.length < 1e-5:
            Nn = (prevN if prevN is not None else Vector((1, 0, 0))) - T * T.dot(prevN if prevN is not None else Vector((1, 0, 0)))
        Nn.normalize()
        prevN = Nn
        B = T.cross(Nn)
        r = rr[i]
        if r < 1e-6:
            rings.append([bm.verts.new(p)])
            continue
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            ring.append(bm.verts.new(p + section(a, r, flat, Nn, B)))
        rings.append(ring)
    if tip and len(rings[-1]) > 1:
        rings.append([bm.verts.new(P[-1] + t1 * rr[-1])])
    if len(rings[0]) > 1:
        rings.insert(0, [bm.verts.new(P[0] - t0 * R[0])])
    for i in range(len(rings) - 1):
        A, Bq = rings[i], rings[i + 1]
        if len(A) == 1 and len(Bq) == 1:
            continue
        if len(A) == 1:
            for k in range(sides):
                bm.faces.new((A[0], Bq[(k + 1) % sides], Bq[k]))
        elif len(Bq) == 1:
            for k in range(sides):
                bm.faces.new((A[k], A[(k + 1) % sides], Bq[0]))
        else:
            for k in range(sides):
                bm.faces.new((A[k], A[(k + 1) % sides], Bq[(k + 1) % sides], Bq[k]))
    if len(rings[-1]) > 1:
        last = bm.verts.new(P[-1] + t1 * R[-1])
        L = rings[-1]
        for k in range(sides):
            bm.faces.new((L[k], L[(k + 1) % sides], last))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = _link(bpy.data.objects.new(name, me))
    shade_smooth(o)
    if m is not None:
        set_mat(o, m)
    return o


def puck(center, axis, r, h, m=None, name="puck", seg=24, fillet=0.4, r_top=None, dome=0.0, up_hint=None):
    """Rounded cylinder (cuff, button, collar, boss, cup): a lathe whose two rims are filleted with radius
    fillet*min(r, h/2) (no hard 90-degree rims). axis = direction of the cylinder; r_top tapers the far end;
    dome > 0 bulges the far cap outward by dome*r."""
    rt = r if r_top is None else r_top
    f = fillet * min(r, rt, h * 0.5)
    prof = [(0.0, -h / 2)]
    for j in range(5):
        a = math.pi / 2 * j / 4
        prof.append((r - f + f * math.sin(a), -h / 2 + f - f * math.cos(a)))
    for j in range(5):
        a = math.pi / 2 * j / 4
        prof.append((rt - f + f * math.cos(a), h / 2 - f + f * math.sin(a)))
    if dome > 0:
        for j in (1, 2, 3):
            u = j / 4
            prof.append(((rt - f) * (1 - u), h / 2 + dome * rt * math.sin(math.pi / 2 * u)))
        prof.append((0.0, h / 2 + dome * rt))
    else:
        prof.append((0.0, h / 2))
    o = lathe(prof, m=m, name=name, seg=seg)
    # close the poles cleanly
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-7)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    z = Vector(axis).normalized()
    q = Vector((0, 0, 1)).rotation_difference(z)
    o.matrix_world = Matrix.Translation(Vector(center)) @ q.to_matrix().to_4x4()
    shade_smooth(o)
    return o


def round_slab(outline, thick, m=None, name="slab", fillet=0.48, segments=4, loc=(0, 0, 0), rot=(0, 0, 0),
               scale=(1, 1, 1), smooth_outline=3):
    """Flat outline (XY list, counter-clockwise) extruded by thick along local Z with BOTH rims fully rounded
    (bevel radius fillet*thick, round profile): soles, pads, straps, panels, decals. The outline is Catmull-Rom
    smoothed (closed) so its corners stay soft too."""
    P = [Vector((x, y, 0)) for (x, y) in outline]
    if smooth_outline > 1:
        n = len(P)
        Q = []
        for i in range(n):
            p0, p1, p2, p3 = P[i - 1], P[i], P[(i + 1) % n], P[(i + 2) % n]
            for k in range(smooth_outline):
                t = k / smooth_outline
                Q.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                                + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
        P = Q
    o = extrude_poly([(p.x, p.y) for p in P], thick)
    bv = o.modifiers.new("bevel", "BEVEL")
    bv.width = thick * fillet
    bv.segments = segments
    bv.limit_method = "ANGLE"
    bv.angle_limit = math.radians(50)
    bv.profile = 0.5
    bv.use_clamp_overlap = True
    _apply_mod(o, bv)
    shade_smooth(o)
    wn = o.modifiers.new("wn", "WEIGHTED_NORMAL")
    wn.keep_sharp = False
    _apply_mod(o, wn)
    _finish(o, loc, rot, scale, m, name)
    return o


def soften_hard(obj, width, segments=3, angle=40.0, subdiv=0):
    """Round off whatever hard edges a mesh has (bevel with a round profile, clamped), optional subdivision,
    then smooth shading with weighted normals so flat faces stay calm and every rim catches a soft highlight."""
    bv = obj.modifiers.new("bevel", "BEVEL")
    bv.width = width
    bv.segments = segments
    bv.limit_method = "ANGLE"
    bv.angle_limit = math.radians(angle)
    bv.profile = 0.5
    bv.use_clamp_overlap = True
    _apply_mod(obj, bv)
    if subdiv > 0:
        ss = obj.modifiers.new("subd", "SUBSURF")
        ss.levels = subdiv
        ss.render_levels = subdiv
        _apply_mod(obj, ss)
    shade_smooth(obj)
    wn = obj.modifiers.new("wn", "WEIGHTED_NORMAL")
    wn.keep_sharp = False
    _apply_mod(obj, wn)
    return obj


def lighten(obj, target_tris, post=1):
    """Spend fewer triangles on a big smooth sculpt (flat interiors) without visible facets: collapse-decimate
    to target_tris and bake the dense original's smooth normals back on (silhouette stays round)."""
    if tri_count(obj) <= target_tris:
        return obj
    shade_smooth(obj)
    hi = obj.copy()
    hi.data = obj.data.copy()
    _link(hi)
    decimate_to(obj, target_tris)
    relax(obj, post, 0.4, True)
    shade_smooth(obj)
    bake_normals(obj, hi)
    me = hi.data
    bpy.data.objects.remove(hi, do_unlink=True)
    bpy.data.meshes.remove(me)
    return obj


def foot_outline(cy, back, front, w_heel, w_toe, n=16, cx=0.0):
    """Footprint outline (XY): broad round toe (+y), narrower round heel; for round_slab soles."""
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        sy, c = math.sin(a), math.cos(a)
        y = cy + (front if sy > 0 else back) * sy
        w = (w_toe if sy > 0 else w_heel) * (1.0 - 0.12 * max(0.0, -sy) ** 2)
        pts.append((cx + w * c, y))
    return pts


def drop_islands(obj, min_frac=0.02):
    """Delete loose bits (voxel crumbs off thin tips etc.) smaller than min_frac of the mesh's vertices."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    seen = set()
    groups = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, grp = [v], []
        seen.add(v.index)
        while stack:
            x = stack.pop()
            grp.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        groups.append(grp)
    n = len(bm.verts)
    kill = [v for g in groups if len(g) < n * min_frac for v in g]
    if kill:
        bmesh.ops.delete(bm, geom=kill, context="VERTS")
        bm.to_mesh(obj.data)
    bm.free()
    return obj


WHEEL_CENTER = Vector((0.0, 0.52, 0.44))
WHEEL_TILT = math.radians(25.0)


def rim_frame_at(grip):
    """Frame of the steering-wheel rim at the grip point: (t along the rim, upward; out radial; nd toward driver)."""
    up = Vector((0.0, -math.sin(WHEEL_TILT), math.cos(WHEEL_TILT)))
    nd = Vector((1.0, 0.0, 0.0)).cross(up).normalized()
    d = Vector(grip) - WHEEL_CENTER
    d = d - nd * d.dot(nd)
    out = d.normalized()
    t = nd.cross(out).normalized()
    if t.dot(up) < 0:
        t = -t
    return t, out, nd


def soft_glove(name, grip, side, m, k=1.0, tris=700, finger_r=0.0175, palm=(0.056, 0.042, 0.044), thumb=True,
               spread=0.03, finger_sides=10, extra=None):
    """Chunky toy glove closed round the steering-wheel rim at `grip` (rim point). The back of the hand swells
    over the driver side and narrows into the wrist; the palm mass, knuckle ridge and thumb are fused at a fine
    voxel into one filleted surface (tris = its budget, shading baked from the dense sculpt); four separate
    thick fingers with fat ROUND tips wrap over the front of the rim (clean quad tubes, soft creases between
    them). side = -1 left, +1 right. Returns the glove object (no cuff)."""
    g = Vector(grip)
    t, out, nd = rim_frame_at(g)
    fwd = -nd
    parts = []

    def E(c, axes, radii, seg=20, rings=10):
        o = sphere((0, 0, 0), 1.0, seg=seg, rings=rings)
        cols = [a.normalized() * r for a, r in zip(axes, radii)]
        o.matrix_world = Matrix.Translation(c) @ Matrix((cols[0], cols[1], cols[2])).transposed().to_4x4()
        return o

    # back of the hand: swells on the outer driver side, flattens where it presses on the rim
    parts.append(E(g + out * 0.03 * k + nd * 0.03 * k, (t, out, nd), (palm[0] * k, palm[1] * k, palm[2] * k)))
    # palm heel toward the wrist (narrows where it joins the cuff)
    parts.append(E(g + out * 0.02 * k + nd * 0.064 * k, (t, out, nd), (0.044 * k, 0.034 * k, 0.03 * k)))
    # knuckle ridge over the top of the rim
    parts.append(E(g + out * 0.04 * k - nd * 0.002 * k, (t, out, nd), (0.058 * k, 0.025 * k, 0.026 * k)))
    if thumb:
        tb = g - t * 0.03 * k + nd * 0.05 * k + out * 0.02 * k
        tm = g + nd * 0.044 * k + out * 0.004 * k
        tt = g + t * 0.03 * k + nd * 0.032 * k - out * 0.012 * k
        parts.append(capsule(tb, tm, 0.021 * k, 0.019 * k, seg=16))
        parts.append(capsule(tm, tt, 0.019 * k, 0.0205 * k, seg=16))
    if extra:
        parts += extra(g, t, out, nd)
    hand = sculpt_fine(parts, name, m, voxel=0.0022 * k, target_tris=tris, relax_iters=12, relax_factor=1.0, post=3)
    Rf = 0.031 * k
    fingers = []
    for i in range(4):
        off = (i - 1.5) * spread * k
        fr = finger_r * k * (1.0 if i in (1, 2) else 0.9)
        c0 = g + t * off
        pts = []
        for ph in (-25, 25, 75, 120, 158):
            a = math.radians(ph)
            pts.append(c0 + (out * math.cos(a) + fwd * math.sin(a)) * Rf + t * off * 0.08 * (ph + 25) / 183)
        fingers.append(tube_round(pts, [fr * 0.95, fr, fr, fr * 1.06, fr * 1.12], sides=finger_sides, sub=2,
                                  caps=2, m=m, name="finger"))
    return join([hand] + fingers, name)
