"""Pip: mint wind-up tinker-bot. Compact barrel body, wide pillowy TV head with a cheerful screen face,
chrome ear bolts, tall spring antenna (Wob_Antenna) and a big gold wind-up key on the back of the head (Spin_Key).
Run: python3 tools/blender/racer_pip.py  ->  assets/models/racers/pip.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
import bmesh
from mathutils import Vector, Matrix
import common as C

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/pip.glb"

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
    n = folds * 3                      # round soft folds (cosine wave), no knife-edged ridges
    for i in range(n + 1):
        w = 0.5 - 0.5 * math.cos(2 * math.pi * folds * i / n)
        prof.append((r_in + (r_out - r_in) * w ** 0.8, L * i / n))
    prof.append((r_in * 0.9, L))
    o = C.lathe(prof, m=m, name=name, seg=14)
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


def glove(name, grip, side, m, cuff_m, fore):
    """Chunky toy glove closed round the wheel rim at `grip` (C.soft_glove: swelling back of the hand, four
    separate thick fingers with round tips, thumb on the driver side) and a soft rolled cuff flaring toward the
    hand. side = +1 right, -1 left. fore = forearm direction (wrist -> grip). Returns (glove, cuff)."""
    G = Vector(grip)
    rad = Vector((side, 0, 0))
    n = Vector((0, -math.cos(math.radians(25)), math.sin(math.radians(25))))
    g = C.soft_glove(name, G, side, m, k=1.0, tris=520)
    f = Vector(fore).normalized()
    wrist = G + rad * 0.04 + n * 0.06 - f * 0.05
    cuff = C.puck(wrist + f * 0.005, f, 0.044, 0.05, m=cuff_m, name=name + "_cuff", seg=16, fillet=0.5, r_top=0.056)
    return g, cuff


def foot_outline(cy, back, front, w_heel, w_toe, n=16):
    """Footprint (XY, centred on x = 0): broad round toe, narrower round heel."""
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        sy, cx = math.sin(a), math.cos(a)
        y = cy + (front if sy > 0 else back) * sy
        w = w_toe if sy > 0 else w_heel
        w *= 1.0 - 0.12 * max(0.0, -sy) ** 2
        pts.append((w * cx, y))
    return pts


def shoe(name, ankle, side, m_upper, m_sole):
    """Chunky sneaker: bulbous toe, rounded heel, thick sole that follows the footprint."""
    A = Vector(ankle)
    up = [C.sphere(A + Vector((side * 0.004, 0.075, -0.008)), 0.074, (1.0, 1.2, 0.8), seg=20, rings=10),
          C.sphere(A + Vector((0, -0.005, 0.0)), 0.058, seg=20, rings=10),
          C.sphere(A + Vector((0, 0.0, 0.045)), 0.045, seg=16, rings=8)]
    up.append(C.sphere(A + Vector((side * 0.004, 0.1, -0.03)), 0.07, (1.05, 1.1, 0.55), seg=20, rings=10))  # broad toe
    u = C.sculpt_fine(up, name, m_upper, voxel=0.004, target_tris=400, relax_iters=10, relax_factor=1.0)
    # thick sole: flat underneath, broad round toe, every rim filleted
    sole = C.round_slab(foot_outline(0.0, 0.072, 0.165, 0.062, 0.08), 0.04, m=m_sole, name=name + "_sole",
                        loc=(A.x + side * 0.004, A.y + 0.0, A.z - 0.058), segments=3, smooth_outline=2)
    return u, sole


# ------------------------------------------------------------------ materials (10)

MINT = C.paint("mint", "7be0b5", 0.3)
NAVY = C.plastic("navy", "2b2d42", 0.45)
ORANGE = C.plastic("orange", "ff8a2a", 0.35)
CHROME = C.metal("chrome")
GOLD = C.metal("gold", (1.0, 0.78, 0.3), 0.2)
GLASS = C.plastic("glass", "0c1620", 0.06)
SCREEN = C.mat("glow_screen", "5ffff0", 0.3, emit=2.2)
CHEEK = C.mat("glow_cheek", "ff7aa8", 0.3, emit=1.6)
BULB = C.mat("glow_bulb", "ffc14a", 0.3, emit=2.6)

root = C.node("Racer", (0, 0, 0))
body = C.node("Body", (0, 0, 0), root)

# ------------------------------------------------------------------ body: compact barrel, shell fused with shoulders, arms, thighs

GRIPS = [Vector((-0.13, 0.50, 0.46)), Vector((0.13, 0.50, 0.46))]
shell_parts = []
shell_parts.append(rbox((0, 0.0, 0.26), (0.195, 0.16, 0.2), e=0.8, cuts=10))        # compact barrel
shell_parts.append(C.sphere((0, 0.0, 0.12), 0.2, (1.05, 0.9, 0.5)))                # seat-pressed hips
elbows = []
for s in (-1, 1):
    S = Vector((s * 0.205, 0.01, 0.39))
    shell_parts.append(C.sphere(S, 0.066))                                           # shoulder
    E = Vector((s * 0.26, 0.2, 0.31))
    elbows.append(E)
    shell_parts.append(C.capsule(S, E, 0.053, 0.042))                               # upper arm tapering
    H = Vector((s * 0.1, 0.06, 0.1))
    K = Vector((s * 0.125, 0.33, 0.2))
    shell_parts.append(C.capsule(H, K, 0.085, 0.06))                                # thigh
shell = C.sculpt_fine(shell_parts, "Shell", MINT, voxel=0.006, target_tris=1400, relax_iters=14, relax_factor=1.0)
C.set_parent(shell, body)

# chest panel with a glowing gauge and three buttons
panel = rbox((0, 0.165, 0.29), (0.13, 0.03, 0.09), e=0.45, cuts=5, m=NAVY, name="ChestPanel")
C.lighten(panel, 320)
C.set_parent(panel, body)
gauge = rbox((0, 0.19, 0.3), (0.085, 0.012, 0.04), e=0.42, cuts=5, m=SCREEN, name="ChestGauge")
C.lighten(gauge, 300)
C.set_parent(gauge, body)
for i, mm in enumerate((CHEEK, BULB, SCREEN)):
    b = C.sphere(((i - 1) * 0.05, 0.19, 0.225), 0.018, (1, 0.6, 1), m=mm, name="Led%d" % i, seg=12, rings=6)
    C.set_parent(b, body)
# battery pack on the back in the kart colour
batt = rbox((0, -0.17, 0.28), (0.12, 0.035, 0.1), e=0.5, cuts=5, m=ORANGE, name="Battery")
C.lighten(batt, 320)
C.set_parent(batt, body)
# neck: chrome post in navy bellows
neck = bellows((0, 0, 0.4), (0, 0, 0.58), 0.075, 0.058, 3, m=NAVY, name="Neck")
C.set_parent(neck, body)
# forearms: navy bellows, then gloves
for i, s in enumerate((-1, 1)):
    E = elbows[i]
    G = GRIPS[i]
    W = G + Vector((s * 0.045, -0.035, -0.03))
    ej = C.shade_smooth(C.sphere(E, 0.05, m=CHROME, name="Elbow%d" % i, seg=16, rings=8))
    C.set_parent(ej, body)
    fa = bellows(E, W, 0.046, 0.034, 4, m=NAVY, name="Forearm%d" % i)
    C.set_parent(fa, body)
    g, cuff = glove("Glove_" + ("L" if s < 0 else "R"), G, s, ORANGE, MINT, W - E)
    C.set_parent(g, body)
    C.set_parent(cuff, body)
    # shins (chrome) and chunky boots
    K = Vector((s * 0.125, 0.33, 0.2))
    A = Vector((s * 0.135, 0.6, 0.11))
    kn = C.shade_smooth(C.sphere(K, 0.055, m=CHROME, name="Knee%d" % i, seg=16, rings=8))
    C.set_parent(kn, body)
    sh = bellows(K, A, 0.05, 0.038, 3, m=NAVY, name="Shin%d" % i)
    C.set_parent(sh, body)
    u, so = shoe("Shoe_" + ("L" if s < 0 else "R"), A, s, MINT, ORANGE)
    C.set_parent(u, body)
    C.set_parent(so, body)

# ------------------------------------------------------------------ head: pillowy TV box with a screen face

HEAD_PIVOT = Vector((0, 0.0, 0.5))
head = C.node("Head", HEAD_PIVOT, root)
HC = Vector((0, 0.01, 0.775))
hshell = rbox(HC, (0.34, 0.235, 0.235), e=0.42, cuts=11, taper=(0.9, 0.93), m=MINT, name="HeadShell")
C.lighten(hshell, 1450)
C.set_parent(hshell, head)
for s_ in (-1, 1):
    boss = C.puck((s_ * 0.335, 0.0, 0.77), (s_, 0, 0), 0.1, 0.05, m=MINT, name="EarBoss_%d" % s_, seg=16, fillet=0.6)
    C.set_parent(boss, head)
FY = HC.y + 0.235  # front face
bezel = rbox((0, FY - 0.01, 0.765), (0.29, 0.03, 0.185), e=0.4, cuts=7, m=NAVY, name="Bezel")
C.lighten(bezel, 560)
C.set_parent(bezel, head)
glass = rbox((0, FY + 0.006, 0.765), (0.262, 0.022, 0.16), e=0.42, cuts=7, m=GLASS, name="Screen")
C.lighten(glass, 560)
C.set_parent(glass, head)
SY = FY + 0.028  # screen surface

# eyes: big simple cute screen eyes. A bright glowing rim around a big deep-blue glowing centre (dark ~85% of the width),
# one big white sparkle and one small one on the upper side. Set low and wide on the screen.
HL = C.mat("glow_highlight", "ffffff", 0.1, emit=1.5)
IRIS = C.mat("glow_iris", "1868d0", 0.3, emit=1.0)
EZ = 0.772
for nm, s in (("Eye_L", -1), ("Eye_R", 1)):
    E = Vector((s * 0.122, SY, EZ))
    parts = [C.sphere(E, 0.066, (0.86, 0.2, 1.12), m=SCREEN, seg=20, rings=10)]
    parts.append(C.sphere(E + Vector((0, 0.006, -0.002)), 0.056, (0.86, 0.22, 1.1), m=IRIS, seg=20, rings=10))
    parts.append(C.sphere(E + Vector((0.016, 0.016, 0.026)), 0.02, (1, 0.3, 1.1), m=HL, seg=12, rings=6))
    parts.append(C.sphere(E + Vector((-0.018, 0.016, -0.03)), 0.009, (1, 0.3, 1), m=HL, seg=10, rings=5))
    eye = C.join(parts, nm)
    C.pivot_to(eye, E)
    C.set_parent(eye, head)
    # thin, soft, gently arched brows, raised high above the eyes (happy / curious)
    bpts = [Vector((s * (0.09 + 0.07 * i / 8), SY + 0.004, 0.872 + 0.016 * math.sin(math.pi * i / 8))) for i in range(9)]
    br = sweep(bpts, [0.004 + 0.003 * math.sin(math.pi * i / 8) for i in range(9)], sides=8, m=SCREEN, name="Brow_" + nm[-1])
    C.set_parent(br, head)
    ck = C.sphere((s * 0.2, SY + 0.002, 0.7), 0.032, (1.2, 0.2, 0.62), m=CHEEK, name="Cheek_" + nm[-1], seg=16, rings=8)
    C.set_parent(ck, head)

# small happy open smile: a little glowing D with a pink tongue
grin = C.round_slab([(math.cos(a) * 0.042, -math.sin(a) * 0.034) for a in
                     [i * math.pi / 8 for i in range(9)]], 0.008, m=SCREEN, name="Grin", fillet=0.45, segments=2,
                     loc=(0, SY, 0.69), rot=(math.pi / 2, 0, 0), smooth_outline=2)
C.set_parent(grin, head)
tongue = C.sphere((0, SY + 0.006, 0.669), 0.018, (1.15, 0.15, 0.5), m=CHEEK, name="Tongue", seg=16, rings=8)
C.set_parent(tongue, head)

# ear bolts: chrome hex nuts with orange domes (sharp hex edges as accents)
for s in (-1, 1):
    nut = C.cyl((s * 0.375, 0.0, 0.77), 0.078, 0.05, rot=(0, math.pi / 2, 0), m=CHROME, name="EarNut_" + str(s), seg=6)
    C.apply_xform(nut)
    C.soften_hard(nut, 0.013, segments=3, angle=40)   # hex nut keeps its six faces, every edge rounded
    C.set_parent(nut, head)
    dome = C.sphere((s * 0.4, 0.0, 0.77), 0.05, (0.6, 1, 1), m=ORANGE, name="EarDome_" + str(s), seg=16, rings=8)
    C.shade_smooth(dome)
    C.set_parent(dome, head)
    for k in (-1, 1):  # rivets on the top corners
        rv = C.sphere((s * 0.25, k * 0.13, 1.0), 0.016, m=CHROME, name="Rivet%d%d" % (s, k), seg=10, rings=5)
        C.shade_smooth(rv)
        C.set_parent(rv, head)

# back vents (what the chase camera sees)
for k in range(3):
    v = rbox((0, -0.218, 0.93 - k * 0.032), (0.13 - k * 0.02, 0.016, 0.01), e=0.5, cuts=3, m=NAVY, name="Vent%d" % k)
    C.set_parent(v, head)

# antenna: chrome base, navy spring, chrome rod, glowing bulb (Wob_)
AB = Vector((0.12, -0.01, 1.0))
ant_parts = [C.sphere(AB, 0.045, (1, 1, 0.55), m=CHROME, seg=16, rings=8)]
ant_parts.append(sweep(helix(AB + Vector((0, 0, 0.01)), AB + Vector((0, 0, 0.17)), 0.026, 5.5, n=40), 0.008, sides=5, m=NAVY))
ant_parts.append(C.capsule(AB + Vector((0, 0, 0.15)), AB + Vector((0.01, 0, 0.3)), 0.009, 0.007, m=CHROME, seg=8))
ant_parts.append(C.sphere(AB + Vector((0.012, 0, 0.34)), 0.05, (1, 1, 1.08), m=BULB, seg=16, rings=8))
ant = C.join(ant_parts, "Wob_Antenna")
C.shade_smooth(ant)
C.pivot_to(ant, AB)
C.set_parent(ant, head)

# wind-up key on the back of the head (Spin_, spins about local Y = the shaft)
KB = Vector((0, -0.235, 0.745))
kp = [C.capsule(KB + Vector((0, 0.02, 0)), KB + Vector((0, -0.12, 0)), 0.022, 0.022, seg=12),
      C.sphere(KB + Vector((0, -0.125, 0)), 0.045, (1, 0.7, 1))]
for s in (-1, 1):
    kp.append(C.torus(KB + Vector((s * 0.105, -0.13, 0)), 0.068, 0.03, rot=(math.pi / 2, 0, 0), scale=(1.1, 1, 0.9),
                      seg=32, rseg=10))
key = C.sculpt_fine(kp, "Spin_Key", GOLD, voxel=0.003, target_tris=640, relax_iters=10, relax_factor=1.0)
collar = C.puck(KB + Vector((0, 0.01, 0)), (0, -1, 0), 0.04, 0.03, m=CHROME, name="KeyCollar", seg=16, fillet=0.5)
C.set_parent(collar, head)
C.pivot_to(key, KB)
C.set_parent(key, head)

for o in bpy.context.scene.objects:
    if o.type == "MESH" and not o.name.startswith(("EarNut", "EarBoss", "Glove", "Shell", "Spin_Key", "Shoe", "HeadShell",
                                                  "Bezel", "Screen", "Chest", "Battery")):
        C.shade_smooth(o)   # (baked-normal sculpts and weighted-normal parts are already smooth)
C.export_glb(OUT)
if "--stats" in sys.argv:
    for o in sorted([o for o in bpy.context.scene.objects if o.type == "MESH"], key=lambda o: -C.tri_count(o)):
        print("TRIS", o.name, C.tri_count(o))
