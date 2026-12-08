"""Starlight Circuit track-side set pieces: grandstand, pit bay, tyre stack, tent, umbrella, lamps,
billboard frame, snowman, hut, cabin, windmill, lighthouse, boat, balloon, rock arch.

Run:  python3 tools/blender/props_setpieces.py [--only=tyre,tent] [--out=/abs/test.glb]
      then `$G --headless --path . --import`
Writes assets/models/props/setpieces.glb: one mesh object per piece at the origin.

Like scenery.glb, the vertex colour COLOR_0 carries DATA, not colour:
  R = part id / 16   (each piece lists its parts; scripts/scenery_props.gd paints them from
                      a palette, so pieces take track colours, per-bay door colours and so on)
  G = height gradient 0..1 inside the part, B = baked ambient occlusion, A = pattern (1 if unused)
Every piece is built chunky and toy-like: bevelled, rounded, smooth shaded.

Axes: modelled in GODOT space through gz(): gz(x, y, z) with Godot x right, y up, z toward the
viewer maps to Blender (x, -z, y), so pieces land in Godot exactly as the old procedural ones.
"""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix
import common as C
import props_scenery as S

OUT = "/home/user/kart-racer/assets/models/props/setpieces.glb"


def gz(x, y, z):
    """Godot coordinates -> Blender coordinates."""
    return Vector((x, -z, y))


def rbox(center_g, size_g, bevel, segs=3):
    """Rounded box given in Godot space (centre, full size), bevelled, smooth."""
    sx, sy, sz = size_g
    o = C.box(gz(*center_g), (sx, sz, sy))
    C.apply_xform(o)
    bv = o.modifiers.new("bevel", "BEVEL")
    bv.width = min(bevel, min(size_g) * 0.49)
    bv.segments = segs
    bv.limit_method = "NONE"
    C._apply_mod(o, bv)
    C.shade_smooth(o)
    return o


def rod(a_g, b_g, r0, r1=None, seg=10):
    return C.capsule(gz(*a_g), gz(*b_g), r0, r0 if r1 is None else r1, seg=seg)


def cylg(center_g, r, h, seg=16, r2=None, axis="y"):
    """Cylinder along a Godot axis (default up), smooth sides."""
    rot = {"y": (0, 0, 0), "x": (0, math.pi / 2, 0), "z": (math.pi / 2, 0, 0)}[axis]
    o = C.cyl(gz(*center_g), r, h, rot=rot, seg=seg, r2=r2)
    return o


def soft(objs, part, tris, voxel, smooth=3, name="g", even=False):
    return S.group(objs if isinstance(objs, list) else [objs], part, tris, voxel, smooth=smooth, name=name, even=even)


def keep(obj, part, name="k", bevel=0.0, segs=2):
    """Keep an object's own topology (lathes, bevelled boxes) as one part."""
    if bevel > 0:
        C.apply_xform(obj)
        bv = obj.modifiers.new("bevel", "BEVEL")
        bv.width = bevel
        bv.segments = segs
        bv.limit_method = "ANGLE"
        bv.angle_limit = math.radians(40)
        C._apply_mod(obj, bv)
    return S.plain(obj, part, name)


def lathe_g(profile, center_g=(0, 0, 0), seg=24):
    """Revolve (radius, godot_y) points around the Godot up axis."""
    o = C.lathe(profile, seg=seg)
    o.location = gz(*center_g)
    return o


def _outward(o, centre):
    """Orient an open surface's faces away from `centre` (gores, panels)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.005)
    for f in bm.faces:
        if f.calc_area() > 1e-9 and f.normal.dot(f.calc_center_median() - Vector(centre)) < 0:
            f.normal_flip()
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def done(name, groups, ao_dist=1.0, ao_rays=20, pattern=None):
    return S.finish(name, groups, ao_dist=ao_dist, ao_rays=ao_rays, pattern=pattern, pdiv=16.0)


# ------------------------------------------------------------------ small props

def tyre_stack():
    """Four fat rounded tyres; parts 0 black rubber / 1 white band (tinted per instance)."""
    groups = []
    for k in range(4):
        yc = 0.02 + k * 0.4 + 0.2
        # rounded-rectangle (superellipse) cross-section of the tyre
        cx, hw, hh = 0.645, 0.29, 0.2
        prof = []
        for i in range(16):
            a = 2 * math.pi * i / 16
            c, s_ = math.cos(a), math.sin(a)
            prof.append((cx + hw * math.copysign(abs(c) ** 0.55, c), yc + hh * math.copysign(abs(s_) ** 0.55, s_)))
        prof.append(prof[0])
        o = lathe_g(prof, seg=18)
        groups.append(soft([o], k % 2, 170, 0.02, smooth=2, name=f"tyre{k}"))
    return done("tyre_stack", groups, ao_dist=0.5)


def umbrella():
    """Beach umbrella: scalloped striped dome (parts 0 white / 1 grey, tinted per instance),
    pole (2), finial (3), towel (0, tinted)."""
    groups = []
    segs = 8
    for s in range(segs):
        me = bpy.data.meshes.new("panel")
        bm = bmesh.new()
        rows = []
        for i in range(5):
            t = i / 4
            row = []
            for j in range(5):
                u = j / 4
                a = 2 * math.pi * (s + u) / segs
                sag = math.sin(u * math.pi) * 0.09 * t
                r = 1.48 * math.sin(t * math.pi * 0.47) / math.sin(math.pi * 0.47)
                y = 2.58 - 0.6 * (1 - math.cos(t * math.pi * 0.5)) - sag - math.sin(u * math.pi) * 0.1 * t ** 3
                r *= 1.0 - math.sin(u * math.pi) * 0.04 * t
                row.append(bm.verts.new(gz(math.cos(a) * r, y, math.sin(a) * r)))
            rows.append(row)
        for i in range(4):
            for j in range(4):
                bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("panel", me)
        bpy.context.scene.collection.objects.link(o)
        sol = o.modifiers.new("sol", "SOLIDIFY")
        sol.thickness = 0.05
        sol.offset = -1
        C._apply_mod(o, sol)
        groups.append(keep(o, s % 2, f"panel{s}"))
    groups.append(soft([rod((0, -0.1, 0), (0, 2.5, 0), 0.04)], 2, 40, 0.012, smooth=1, name="pole"))
    groups.append(soft([S.ellipsoid(gz(0, 2.66, 0), 0.09, seg=8, rings=5)], 3, 30, 0.012, smooth=1, name="tip"))
    towel = rbox((0.9, 0.03, 0.4), (0.85, 0.05, 1.7), 0.02, 2)
    towel.rotation_euler = (0, 0, -0.4)
    groups.append(keep(towel, 0, "towel"))
    return done("umbrella", groups, ao_dist=0.6)


def tent():
    """Pop-up gazebo: puffy square canopy (0, the tent colour) with a scalloped valance
    alternating colour / white (0 / 1), rounded legs (2) with weighted feet (3)."""
    size, h = 3.0, 2.3
    half = size * 0.55
    groups = []
    # canopy: a squarish dome made from a lathe pushed out to a rounded square
    prof = [(0.0, h + 1.05), (half * 0.25, h + 0.98), (half * 0.6, h + 0.66), (half * 0.92, h + 0.2),
            (half * 1.02, h + 0.02), (half * 1.0, h - 0.04), (half * 0.3, h + 0.5), (0.0, h + 0.62)]
    cap = C.lathe(prof, seg=32)
    C.apply_xform(cap)
    for v in cap.data.vertices:
        a = math.atan2(v.co.y, v.co.x) + math.pi / 4
        k = 1.0 / max(abs(math.cos(a)), abs(math.sin(a))) ** 0.85
        r = math.hypot(v.co.x, v.co.y)
        f = 1.0 + (k - 1.0) * min(1.0, r / half)
        v.co.x *= f
        v.co.y *= f
    cap.rotation_euler = (0, 0, math.pi / 4)
    groups.append(soft([cap], 0, 360, 0.03, smooth=3, name="canopy"))
    # valance: rounded flaps along each side, alternating colours
    for side in range(4):
        for k in range(5):
            u = (k + 0.5) / 5 * 2 - 1
            if side == 0:
                c = (u * half * 1.02, h - 0.12, half * 1.04)
            elif side == 1:
                c = (u * half * 1.02, h - 0.12, -half * 1.04)
            elif side == 2:
                c = (half * 1.04, h - 0.12, u * half * 1.02)
            else:
                c = (-half * 1.04, h - 0.12, u * half * 1.02)
            sz = (half * 0.4, 0.42, 0.06) if side < 2 else (0.06, 0.42, half * 0.4)
            flap = S.ellipsoid(gz(*c), 1.0, seg=10, rings=6)
            flap.scale = (sz[0] * 1.05, sz[2] * 1.05, sz[1] * 0.55)
            groups.append(soft([flap], (k + side) % 2, 24, 0.02, smooth=1, name="flap"))
    legs = []
    feet = []
    for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        legs.append(rod((sx * size * 0.5, 0.05, sz * size * 0.5), (sx * size * 0.5, h + 0.05, sz * size * 0.5), 0.055))
        feet.append(cylg((sx * size * 0.5, 0.08, sz * size * 0.5), 0.2, 0.16, seg=12, r2=0.15))
    groups.append(soft(legs, 2, 120, 0.015, smooth=1, name="legs"))
    groups.append(soft(feet, 3, 120, 0.02, smooth=2, name="feet"))
    return done("tent", groups, ao_dist=1.2)


def snowman():
    """Three fused snowballs (0), carrot nose (1), knitted scarf (2), bobble hat (3),
    coal eyes / buttons (4), twig arms (5)."""
    body = [S.ellipsoid(gz(0, 0.7, 0), 0.8, (1, 1, 0.92)), S.ellipsoid(gz(0, 1.72, 0), 0.58),
            S.ellipsoid(gz(0, 2.46, 0), 0.42)]
    groups = [soft(body, 0, 520, 0.03, smooth=4, name="snow", even=True)]
    groups.append(soft([C.capsule(gz(0, 2.47, 0.36), gz(0, 2.43, 0.78), 0.08, 0.012, seg=10)], 1, 40, 0.01, smooth=1, name="nose"))
    scarf = [C.torus(gz(0, 2.1, 0), R=0.4, r=0.1, scale=(1, 1, 1.2), seg=18, rseg=8),
             C.capsule(gz(0.25, 2.05, 0.3), gz(0.36, 1.6, 0.42), 0.09, 0.075, seg=8)]
    groups.append(soft(scarf, 2, 160, 0.02, smooth=3, name="scarf"))
    hat = [S._shell(gz(0, 2.5, 0), 0.45, (1, 1, 1), gz(0, 2.68, 0), (0, 0, -1)),
           C.torus(gz(0, 2.7, 0), R=0.4, r=0.08, seg=18, rseg=8),
           S.ellipsoid(gz(0, 3.0, 0), 0.12)]
    groups.append(soft(hat, 3, 180, 0.02, smooth=3, name="hat"))
    coal = []
    for s in (-1, 1):
        p, n = S._on_ell(gz(0, 2.46, 0), 0.42, (1, 1, 1), gz(s * 0.36, 0.25, 0.9))
        coal.append(S.ellipsoid(p, 0.055, seg=8, rings=5))
    for k in range(3):
        p, n = S._on_ell(gz(0, 1.72, 0), 0.58, (1, 1, 1), gz(0, 0.45 - k * 0.38, 1))
        coal.append(S.ellipsoid(p, 0.065, seg=8, rings=5))
    groups.append(soft(coal, 4, 90, 0.012, smooth=1, name="coal"))
    arms = []
    for s in (-1, 1):
        a, b = gz(s * 0.5, 1.85, 0), gz(s * 1.15, 2.3, 0.1)
        arms.append(C.capsule(a, b, 0.045, 0.03, seg=6))
        arms.append(C.capsule(b.lerp(a, 0.25), b.lerp(a, 0.25) + gz(s * 0.12, 0.25, 0.05), 0.03, 0.018, seg=6))
    groups.append(soft(arms, 5, 80, 0.012, smooth=1, name="arms"))
    return done("snowman", groups, ao_dist=0.6)


def hut():
    """Village hut: rounded walls (0), puffy overhanging roof (1), door (2), window (3),
    plinth / sill trim (4). Door and window face Godot +Z."""
    groups = [keep(rbox((0, 1.4, 0), (4.0, 2.8, 3.4), 0.32, 4), 0, "walls")]
    roof = lathe_g([(0.0, 5.05), (0.6, 4.8), (2.0, 3.6), (3.0, 2.86), (3.12, 2.7), (2.9, 2.62), (0.0, 3.0)], seg=4)
    roof.rotation_euler = (0, 0, math.pi / 4)
    roof.scale = (1.05, 0.9, 1.0)
    C.apply_xform(roof)
    bv = roof.modifiers.new("bevel", "BEVEL")
    bv.width = 0.25
    bv.segments = 3
    bv.limit_method = "ANGLE"
    C._apply_mod(roof, bv)
    groups.append(soft([roof], 1, 500, 0.05, smooth=3, name="roof"))
    groups.append(keep(rbox((0, 0.85, 1.72), (0.95, 1.7, 0.12), 0.06, 2), 2, "door"))
    groups.append(keep(rbox((1.2, 1.75, 1.72), (0.72, 0.72, 0.1), 0.06, 2), 3, "win"))
    groups.append(keep(rbox((-1.2, 1.75, 1.72), (0.72, 0.72, 0.1), 0.06, 2), 3, "win2"))
    groups.append(keep(rbox((0, 0.08, 0), (4.25, 0.16, 3.65), 0.07, 2), 4, "plinth"))
    for x in (-1.2, 1.2):
        groups.append(keep(rbox((x, 1.36, 1.8), (0.9, 0.1, 0.16), 0.04, 2), 4, "sill"))
    return done("hut", groups, ao_dist=1.5)


def cabin():
    """Log cabin: round logs (0) with lighter log ends (6), chunky roof slabs (1) under a soft
    snow blanket (2), stone chimney (3), glowing windows (4), door (5). Front is Godot +Z."""
    logs = []
    ends = []
    for k in range(7):
        y = 0.25 + k * 0.42
        for zf in (2.2, -2.2):
            logs.append(rod((-3.25, y, zf), (3.25, y, zf), 0.25, seg=12))
        for xf in (3.0, -3.0):
            logs.append(rod((xf, y + 0.21, -2.45), (xf, y + 0.21, 2.45), 0.25, seg=12))
        for xs in (-3.25, 3.25):
            for zf in (2.2, -2.2):
                ends.append(cylg((xs + (0.05 if xs > 0 else -0.05), y, zf), 0.22, 0.06, seg=10, axis="x"))
    groups = [soft(logs, 0, 1300, 0.04, smooth=2, name="logs")]
    groups.append(soft(ends, 6, 160, 0.02, smooth=1, name="ends"))
    # gable walls filled in behind the logs
    gable = C.extrude_poly([(-2.3, 0), (2.3, 0), (0, 1.6)], 5.9)
    # poly x -> Blender y (Godot z), poly y -> up, extrusion -> Blender x (along the ridge)
    gable.matrix_world = Matrix.Translation(gz(0, 3.0, 0)) @ Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    groups.append(keep(gable, 0, "gable"))
    groups.append(keep(rbox((0, 1.5, 0), (5.8, 2.9, 4.1), 0.1, 1), 0, "core"))
    roof = []
    snow = []
    for s in (-1, 1):
        slab = rbox((0, 0, 0), (7.6, 0.34, 3.45), 0.14, 3)
        slab.matrix_world = Matrix.Translation(gz(0, 4.05, s * 1.3)) @ Matrix.Rotation(s * 0.62, 4, gz(1, 0, 0).normalized())
        roof.append(slab)
        blanket = rbox((0, 0, 0), (7.7, 0.3, 3.4), 0.15, 3)
        blanket.matrix_world = Matrix.Translation(gz(0, 4.3, s * 1.34)) @ Matrix.Rotation(s * 0.62, 4, gz(1, 0, 0).normalized())
        snow.append(blanket)
    for k in range(6):
        # soft snow drips along the eaves
        x = -3.3 + k * 1.3
        for s in (-1, 1):
            snow.append(S.ellipsoid(gz(x, 3.25, s * 2.78), 0.2, (1.6, 0.9, 1.0), seg=8, rings=5))
    groups.append(soft(roof, 1, 360, 0.05, smooth=2, name="roof"))
    groups.append(soft(snow, 2, 500, 0.05, smooth=4, name="snow"))
    groups.append(keep(rbox((2.0, 4.8, -0.8), (0.85, 2.3, 0.85), 0.12, 2), 3, "chimney"))
    groups.append(soft([S.ellipsoid(gz(2.0, 5.98, -0.8), 0.5, (1.0, 1.0, 0.4), seg=10, rings=5)], 2, 50, 0.04, smooth=2, name="chimsnow"))
    for x in (-1.6, 1.6):
        groups.append(keep(rbox((x, 1.7, 2.48), (1.0, 0.9, 0.1), 0.06, 2), 4, "win"))
        groups.append(keep(rbox((x, 1.7, 2.44), (1.2, 1.1, 0.08), 0.06, 2), 5, "winframe"))
    groups.append(keep(rbox((0, 1.0, 2.48), (1.1, 2.0, 0.1), 0.06, 2), 5, "door"))
    return done("cabin", groups, ao_dist=2.0)


def windmill():
    """Ranch wind pump: rounded lattice tower (0), wheel of blades alternating white / red (1 / 2),
    water tank (3), red tail vane (2). Wheel faces Godot +Z."""
    tower = []
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for sx, sz in corners:
        tower.append(rod((sx * 1.6, 0, sz * 1.6), (sx * 0.25, 11.0, sz * 0.25), 0.1, 0.07, seg=8))
    for k in range(4):
        y = 2.0 + k * 2.4
        r = 1.6 + (0.25 - 1.6) * y / 11.0
        for i in range(4):
            a = corners[i]
            b = corners[(i + 1) % 4]
            tower.append(rod((a[0] * r, y, a[1] * r), (b[0] * r, y, b[1] * r), 0.055, seg=6))
    tower.append(rod((0, 11.3, -0.1), (0, 11.3, 0.55), 0.18, seg=10))
    tower.append(rod((0, 11.3, 0.0), (0, 11.3, -2.6), 0.08, seg=8))
    tower.append(cylg((0, 11.0, 0), 0.32, 0.5, seg=12))
    groups = [soft(tower, 0, 1100, 0.035, smooth=2, name="tower")]
    blades_w, blades_r = [], []
    hub = Vector((0, 11.3, 0.6))
    for k in range(14):
        a = 2 * math.pi * k / 14
        c = hub + Vector((math.cos(a + math.pi / 2), math.sin(a + math.pi / 2), 0)) * 1.25
        bl = rbox((0, 0, 0), (0.38, 1.9, 0.06), 0.03, 1)
        bl.matrix_world = Matrix.Translation(gz(*c)) @ Matrix.Rotation(a, 4, gz(0, 0, 1).normalized()) @ Matrix.Rotation(0.3, 4, gz(0, 1, 0).normalized())
        (blades_w if k % 2 == 0 else blades_r).append(bl)
    groups.append(soft(blades_w, 1, 260, 0.02, smooth=1, name="bw"))
    groups.append(soft(blades_r, 2, 260, 0.02, smooth=1, name="br"))
    groups.append(soft([S.ellipsoid(gz(0, 11.3, 0.72), 0.26, seg=10, rings=6), C.torus(gz(0, 11.3, 0.62), R=0.55, r=0.06, rot=(0, 0, 0), seg=16, rseg=6)], 0, 90, 0.02, smooth=1, name="hub"))
    vane = rbox((0, 11.5, -2.7), (0.08, 1.4, 1.6), 0.06, 2)
    groups.append(keep(vane, 2, "vane"))
    tank = lathe_g([(0.0, 2.15), (1.55, 2.12), (1.8, 2.0), (1.84, 1.0), (1.8, 0.06), (1.6, 0.0), (0.0, 0.0)], (3.6, 0, 0), seg=24)
    groups.append(keep(tank, 3, "tank"))
    ribs = [C.torus(gz(3.6, y, 0), R=1.85, r=0.05, seg=24, rseg=6) for y in (0.5, 1.5)]
    groups.append(soft(ribs, 0, 120, 0.015, smooth=1, name="ribs"))
    return done("windmill", groups, ao_dist=1.5)


# ------------------------------------------------------------------ track furniture

def lamp():
    """Street lamp in three meshes: lamp_pole (unit height, scaled to reach the ground: 0 metal,
    1 collar), lamp_arm (arm curving out along Godot +X from the pole top at the origin: 0),
    lamp_head (the light housing at the arm end: 0 housing, 1 lens)."""
    pole = [cylg((0, 0.5, 0), 0.13, 1.0, seg=12)]
    pole_g = [keep(pole[0], 0, "pole")]
    out = [done("lamp_pole", pole_g, ao_dist=0.2)]
    arm = [rod((0, -0.4, 0), (0, 0.05, 0), 0.13, 0.11, seg=12),
           rod((0, 0.05, 0), (0.5, 0.3, 0), 0.1, 0.085, seg=10),
           rod((0.5, 0.3, 0), (1.6, 0.36, 0), 0.085, 0.07, seg=10),
           rod((1.6, 0.36, 0), (2.5, 0.2, 0), 0.07, 0.06, seg=10),
           S.ellipsoid(gz(0, 0.12, 0), 0.17, seg=10, rings=6)]
    out.append(done("lamp_arm", [soft(arm, 0, 260, 0.02, smooth=2, name="arm")], ao_dist=0.3))
    housing = S.ellipsoid(gz(2.6, 0.12, 0), 1.0, seg=14, rings=8)
    housing.scale = (0.55, 0.26, 0.2)
    lens = S.ellipsoid(gz(2.6, 0.02, 0), 1.0, seg=12, rings=6)
    lens.scale = (0.44, 0.2, 0.1)
    out.append(done("lamp_head", [soft([housing], 0, 160, 0.015, smooth=2, name="hous"),
                                  soft([lens], 1, 90, 0.012, smooth=1, name="lens")], ao_dist=0.2))
    return out


def billboard_frame():
    """Frame for a sponsor board (the board itself stays a separate coloured mesh): rounded
    top and bottom rails (0), legs with feet (0 / 2), a white stripe (1). Board centre is at
    Godot (0, 3.6, 0), 11 x 3 m."""
    rails = [rbox((0, 5.2, 0), (11.6, 0.3, 0.6), 0.13, 3), rbox((0, 2.0, 0), (11.6, 0.3, 0.6), 0.13, 3)]
    for x in (-5.65, 5.65):
        rails.append(rbox((x, 3.6, 0), (0.32, 3.4, 0.6), 0.13, 3))
    legs = [rod((x, -0.4, 0), (x, 2.05, 0), 0.16, seg=12) for x in (-4.5, 4.5)]
    groups = [keep(r, 0, "rail") for r in rails] + [soft(legs, 0, 120, 0.02, smooth=1, name="legs")]
    groups.append(keep(rbox((0, 2.42, 0), (11.0, 0.36, 0.5), 0.14, 3), 1, "stripe"))
    feet = [cylg((x, 0.05, 0), 0.38, 0.3, seg=14, r2=0.3) for x in (-4.5, 4.5)]
    groups.append(soft(feet, 2, 100, 0.02, smooth=2, name="feet"))
    return done("billboard_frame", groups, ao_dist=0.6)


def grandstand():
    """Covered grandstand in the frame _build_grandstand uses (Godot local: +X toward the track,
    tiers step up toward -X, length along Z = 54 m). Bevelled concrete steps (0), rounded seat
    benches alternating colours (1 / 2), roof top (3), pillars (4), roof underside and fascia (5),
    end walls (6)."""
    L = 54.0
    tiers = 6
    groups = []
    steps = []
    for t in range(tiers):
        depth = 1.6
        x = -t * depth - depth * 0.5
        h = t * 0.9 + 0.5
        steps.append(rbox((x, (h - 4.0) * 0.5, 0), (depth + 0.02, h + 4.0, L), 0.12, 2))
        bench = rbox((x - 0.3, h + 0.2, 0), (0.55, 0.36, L - 0.6), 0.14, 3)
        groups.append(keep(bench, 1 + t % 2, f"bench{t}"))
    for s in steps:
        groups.append(keep(s, 0, "step"))
    back_x = -tiers * 1.6
    groups.append(keep(rbox((back_x - 0.25, 3.0, 0), (0.5, 10.0, L), 0.15, 2), 0, "back"))
    for zs in (-1, 1):
        wall = C.extrude_poly([(0.3, -2.0), (0.3, 1.0), (back_x - 0.5, 6.0), (back_x - 0.5, -2.0)], 0.5)
        wall.rotation_euler = (math.pi / 2, 0, 0)
        wall.location = gz(0, 0, zs * (L * 0.5 + 0.25))
        C.apply_xform(wall)
        groups.append(keep(wall, 6, "end", bevel=0.12, segs=2))
    roof = rbox((0, 0, 0), (12.4, 0.5, L + 2.4), 0.24, 3)
    roof.matrix_world = Matrix.Translation(gz(-5.5, 9.8, 0)) @ Matrix.Rotation(-0.1, 4, gz(0, 0, 1).normalized())
    groups.append(keep(roof, 3, "roof"))
    fascia = rbox((0, 0, 0), (0.5, 0.9, L + 2.4), 0.2, 3)
    fascia.matrix_world = Matrix.Translation(gz(0.6, 10.25, 0)) @ Matrix.Rotation(-0.1, 4, gz(0, 0, 1).normalized())
    groups.append(keep(fascia, 5, "fascia"))
    pil = []
    for z in range(-24, 25, 8):
        pil.append(rod((-10.5, 0.4, z), (-10.5, 9.6, z), 0.2, seg=12))
        pil.append(cylg((-10.5, 0.25, z), 0.42, 0.5, seg=12, r2=0.3))
    groups.append(soft(pil, 4, 700, 0.03, smooth=1, name="pillars"))
    return done("grandstand", groups, ao_dist=3.0, ao_rays=16)


def pit_bay():
    """One pit garage bay in its own frame (Godot local): front face at x = 0 facing -X (the
    track), depth 8 m toward +X, width 7 m along Z, 5 m tall. Walls (0), roller door (1, its
    own colour per bay), glass band (2), roof fascia (3, track colour), pillar (4), door slats (5)."""
    depth, w, hgt = 8.0, 7.0, 5.0
    groups = [keep(rbox((depth * 0.5, hgt * 0.5, 0), (depth, hgt, w), 0.18, 3), 0, "box")]
    groups.append(keep(rbox((depth * 0.5 - 0.6, hgt + 0.3, 0), (depth + 1.2, 0.6, w + 0.02), 0.2, 3), 3, "fascia"))
    groups.append(keep(rbox((-0.12, hgt * 0.5, w * 0.5 - 0.15), (0.5, hgt + 0.1, 0.6), 0.16, 3), 4, "pillar"))
    groups.append(keep(rbox((-0.03, 1.65, 0), (0.14, 3.2, w * 0.76), 0.06, 2), 1, "door"))
    slats = [rbox((-0.1, 0.4 + k * 0.42, 0), (0.06, 0.08, w * 0.74), 0.03, 1) for k in range(7)]
    groups.append(soft(slats, 5, 200, 0.015, smooth=0, name="slats"))
    groups.append(keep(rbox((-0.03, 4.05, 0), (0.12, 0.9, w * 0.92), 0.08, 2), 2, "glass"))
    return done("pit_bay", groups, ao_dist=1.0)


# ------------------------------------------------------------------ landmarks

def lighthouse():
    """Lighthouse in two meshes. lighthouse: rocky base (2), tower with white / red bands
    (0 / 1), gallery deck and rail (3), door and windows (4), red dome (1).
    lighthouse_lamp: the lantern glass (one part; drawn emissive)."""
    rocks = [S.ellipsoid(gz(0, -3.0, 0), 9.0, (1, 1, 0.6), seg=20, rings=10)]
    rnd = random.Random(31)
    for k in range(7):
        a = 2 * math.pi * k / 7 + rnd.uniform(-0.3, 0.3)
        rocks.append(S._rock_obj(rnd, gz(math.cos(a) * 6.5, -0.6, math.sin(a) * 6.5), rnd.uniform(1.8, 2.8), (1.2, 1.0, 0.8)))
    groups = [soft(rocks, 2, 900, 0.12, smooth=6, name="rocks")]
    bands = 6
    for b in range(bands):
        r0 = 2.2 + (1.5 - 2.2) * b / bands
        r1 = 2.2 + (1.5 - 2.2) * (b + 1) / bands
        y0 = b * 3.0
        prof = [(r0 + 0.02, y0), (r0 * 0.5 + r1 * 0.5 + 0.03, y0 + 1.5), (r1 + 0.02, y0 + 3.0)]
        if b == 0:
            prof = [(0.0, y0 - 0.6), (r0 + 0.25, y0 - 0.6), (r0 + 0.3, y0 - 0.2)] + prof
        if b == bands - 1:
            prof = prof + [(0.0, y0 + 3.0)]
        o = lathe_g(prof, seg=24)
        groups.append(keep(o, b % 2, f"band{b}"))
    top = bands * 3.0
    deck = lathe_g([(0.0, top), (2.05, top), (2.15, top + 0.12), (2.1, top + 0.38), (1.9, top + 0.45), (0.0, top + 0.45)], seg=24)
    groups.append(keep(deck, 3, "deck"))
    rail = [C.torus(gz(0, top + 1.2, 0), R=2.0, r=0.06, seg=28, rseg=6)]
    for k in range(12):
        a = 2 * math.pi * k / 12
        rail.append(rod((math.cos(a) * 2.0, top + 0.4, math.sin(a) * 2.0), (math.cos(a) * 2.0, top + 1.2, math.sin(a) * 2.0), 0.045, seg=6))
    groups.append(soft(rail, 3, 300, 0.02, smooth=1, name="rail"))
    dome = lathe_g([(0.0, top + 4.4), (0.5, top + 4.2), (1.1, top + 3.5), (1.45, top + 2.75), (1.5, top + 2.55), (0.0, top + 2.55)], seg=24)
    groups.append(keep(dome, 1, "dome"))
    groups.append(soft([S.ellipsoid(gz(0, top + 4.55, 0), 0.25, seg=10, rings=6)], 3, 40, 0.02, smooth=1, name="knob"))
    groups.append(keep(rbox((0, 1.1, 2.18), (1.1, 2.1, 0.3), 0.12, 2), 4, "door"))
    for k, y in enumerate((7.5, 12.5)):
        r = 2.2 + (1.5 - 2.2) * y / top
        groups.append(keep(rbox((0, y, r + 0.02), (0.6, 0.9, 0.2), 0.1, 2), 4, f"win{k}"))
    out = [done("lighthouse", groups, ao_dist=2.0, ao_rays=16)]
    lamp_room = lathe_g([(0.0, top + 2.6), (1.2, top + 2.6), (1.25, top + 2.4), (1.25, top + 0.5), (1.2, top + 0.4), (0.0, top + 0.4)], seg=20)
    out.append(done("lighthouse_lamp", [keep(lamp_room, 0, "glass")], ao_dist=0.1, ao_rays=4))
    return out


def boat():
    """Small sailing boat along Godot Z: rounded hull (0) with a coloured stripe (2), wooden
    deck (1), mast and boom (3), billowing sail (4, its own colour per boat)."""
    hull = S.ellipsoid(gz(0, 0.25, 0), 1.0, seg=20, rings=10)
    hull.scale = (0.95, 3.2, 0.7)
    C.apply_xform(hull)
    bm = bmesh.new()
    bm.from_mesh(hull.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector((0, 0, 0.25 - hull.location.z + 0.3)),
                           plane_no=Vector((0, 0, 1)), clear_outer=True)
    res = [e for e in bm.edges if not e.is_manifold]
    if res:
        bmesh.ops.holes_fill(bm, edges=res)
    bm.to_mesh(hull.data)
    bm.free()
    groups = [soft([hull], 0, 520, 0.03, smooth=3, name="hull", even=True)]
    stripe = C.torus(gz(0, 0.42, 0), R=1.0, r=0.07, scale=(0.97, 3.15, 1.0), seg=32, rseg=6)
    groups.append(soft([stripe], 2, 200, 0.015, smooth=1, name="stripe"))
    groups.append(keep(rbox((0, 0.58, 0.1), (1.4, 0.14, 4.2), 0.07, 2), 1, "deck"))
    mast = [rod((0, 0.5, -0.4), (0, 6.5, -0.4), 0.07, 0.05, seg=8), rod((0, 1.1, -0.4), (0, 1.1, 2.7), 0.05, seg=8)]
    groups.append(soft(mast, 3, 90, 0.015, smooth=1, name="mast"))
    # sail: a thin billowing triangle (a small grid bent out to the side)
    me = bpy.data.meshes.new("sail")
    bm = bmesh.new()
    rows = []
    for i in range(7):
        t = i / 6
        row = []
        for j in range(5):
            u = j / 4
            y = 1.15 + (6.3 - 1.15) * t
            z = -0.32 + (2.6 + 0.32) * u * (1 - t)
            x = 0.35 * math.sin(math.pi * u) * math.sin(math.pi * min(1.0, t * 1.1 + 0.05)) * (1 - t * 0.6)
            row.append(bm.verts.new(gz(x, y, z)))
        rows.append(row)
    for i in range(6):
        for j in range(4):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    bm.to_mesh(me)
    bm.free()
    sail = bpy.data.objects.new("sail", me)
    bpy.context.scene.collection.objects.link(sail)
    sol = sail.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = 0.05
    C._apply_mod(sail, sol)
    groups.append(keep(sail, 4, "sail"))
    return done("boat", groups, ao_dist=0.8)


def balloon():
    """Hot-air balloon: envelope of soft gores alternating two colours (0 / 1) with a dark
    mouth band (2), ropes (3), wicker basket (4) with a padded rim (5). Godot units as before:
    envelope centre at the origin, basket about 9.5 m below."""
    gores = 12
    groups = []
    for g in range(gores):
        me = bpy.data.meshes.new("gore")
        bm = bmesh.new()
        rows = []
        steps = 12
        for r in range(steps + 1):
            t = r / steps
            ang = t * math.pi
            y = math.cos(ang) * 6.5
            rad = math.sin(ang) * 5.6
            if t > 0.7:
                rad *= 1.0 + (0.35 - 1.0) * ((t - 0.7) / 0.3) ** 1.5
            row = []
            for j in range(4):
                u = j / 3
                a = 2 * math.pi * (g + u) / gores
                bulge = 1.0 + 0.045 * math.sin(math.pi * u) * math.sin(ang)
                row.append(bm.verts.new(gz(math.cos(a) * rad * bulge, y, math.sin(a) * rad * bulge)))
            rows.append(row)
        for r in range(steps):
            for j in range(3):
                bm.faces.new((rows[r][j], rows[r][j + 1], rows[r + 1][j + 1], rows[r + 1][j]))
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("gore", me)
        bpy.context.scene.collection.objects.link(o)
        _outward(o, gz(0, 0, 0))
        C.shade_smooth(o)
        groups.append(S.plain(o, g % 2, f"gore{g}"))
    groups.append(keep(lathe_g([(1.95, -5.55), (2.05, -5.9), (1.7, -6.5), (1.55, -6.45), (1.85, -5.6)], seg=20), 2, "mouth"))
    ropes = []
    for c in range(4):
        a = 2 * math.pi * c / 4 + math.pi / 4
        ropes.append(rod((math.cos(a) * 1.9, -6.2, math.sin(a) * 1.9), (math.cos(a) * 0.72, -8.85, math.sin(a) * 0.72), 0.035, seg=6))
    groups.append(soft(ropes, 3, 80, 0.012, smooth=1, name="ropes"))
    groups.append(keep(lathe_g([(0.0, -10.15), (0.72, -10.15), (0.82, -10.05), (0.88, -8.95), (0.0, -8.95)], seg=4), 4, "basket", bevel=0.12, segs=3))
    groups.append(soft([C.torus(gz(0, -8.92, 0), R=0.85, r=0.1, scale=(1, 1, 1), seg=4, rseg=8)], 5, 120, 0.03, smooth=4, name="rim"))
    return done("balloon", groups, ao_dist=1.5, ao_rays=16)


def rock_arch():
    """Natural sandstone arch spanning a road: legs at Godot x = +-15, crown about 15 m up,
    sculpted from fused boulders with rounded shelves. One part (0); A = strata pattern."""
    rnd = random.Random(77)
    radius = 15.0
    lumps = []
    seg = 18
    for a in range(seg + 1):
        t = a / seg
        ang = math.pi * t
        p = (math.cos(ang) * radius, math.sin(ang) * radius * 1.05 - 1.0, 0.0)
        thick = 4.2 + (2.6 - 4.2) * math.sin(ang)
        o = S.ellipsoid(gz(*p), 1.0, seg=14, rings=8)
        o.scale = (thick * rnd.uniform(0.9, 1.1), thick * 1.25 * rnd.uniform(0.9, 1.05), thick * 0.92)
        o.rotation_euler = (0, 0, rnd.uniform(-0.4, 0.4))
        lumps.append(o)
    for s in (-1, 1):
        lumps.append(S.ellipsoid(gz(s * radius, -1.0, 0), 1.0, (5.5, 6.0, 4.0), seg=16, rings=8))
        lumps.append(S._rock_obj(rnd, gz(s * (radius + 4.0), -0.5, 3.0), 3.0, (1.2, 1.0, 0.8)))
    g = soft(lumps, 0, 2600, 0.18, smooth=8, name="arch", even=True)
    return done("rock_arch", [g], ao_dist=4.0, ao_rays=16, pattern=lambda co: 0.5 + 0.5 * math.cos(co.z * 1.6))


# ------------------------------------------------------------------ main

def builders():
    return [("tyre", tyre_stack), ("umbrella", umbrella), ("tent", tent), ("snowman", snowman),
            ("hut", hut), ("cabin", cabin), ("windmill", windmill), ("lamp", lamp),
            ("billboard", billboard_frame), ("grandstand", grandstand), ("pit", pit_bay),
            ("lighthouse", lighthouse), ("boat", boat), ("balloon", balloon), ("rock_arch", rock_arch)]


def main():
    C.reset()
    out = OUT
    for a in sys.argv[1:]:
        if a.startswith("--out="):
            out = a.split("=", 1)[1]
    made = []
    for name, fn in builders():
        if S._want(name):
            r = fn()
            made += r if isinstance(r, list) else [r]
    S.export(made, out)


if __name__ == "__main__":
    main()
