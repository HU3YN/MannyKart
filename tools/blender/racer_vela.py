"""Vela: moth night-courier from Starlight Causeway, light weight. Small fuzzy lilac body in an indigo flight
jacket, a big cream fur ruff round the neck, a round fuzzy head with big gold eyes under cool half lids, amber
aviator goggles up on the brow, two feathery antennae with glowing lime tips (Wob_AntL / Wob_AntR) and a pair of
indigo wings with lime eye-spots on the back (Wob_Wings).
Run: python3 tools/blender/racer_vela.py  ->  assets/models/racers/vela.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/vela.glb"

FUR = C.skin("fur_lilac", "b9b1e6", 0.75)
RUFF = C.skin("fur_cream", "f6efdd", 0.8)
JACKET = C.fabric("indigo", "2e3270", 0.8)
LIME = C.fabric("lime", "c6f23a", 0.7)
GLOW = C.mat("glow_lime", "d8ff6a", 0.3, emit=2.2)
DARK = C.fabric("ink", "1c1d3a", 0.85)
AMBER = C.plastic("glass_amber", "ffb43a", 0.08)
BRASS = C.metal("brass", (0.95, 0.74, 0.36), 0.2)
MOUTH = C.mat("mouth_in", "3a1430", 0.5)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=JACKET, pants=DARK, glove=RUFF, cuff=LIME, boot=JACKET, sole=LIME, skin=FUR)
B = T.seated_body(root, M, w=0.9, h=0.95, d=0.84, arm_r=0.046, leg_r=0.058, boot_k=1.05, glove_k=1.0, top=0.45)
body, torso, tz = B["body"], B["torso"], B["top_z"]
# lime piping down the jacket front and round the hem
zp = T.surface_line(torso, [(0.0, 0.08), (0.0, 0.2), (0.0, 0.32)], 0.012, LIME, "Zip", lift=0.001)
C.set_parent(zp, body)
hem = C.torus(V((0, 0.02, 0.05)), 0.15, 0.022, m=LIME, name="Hem", seg=32, rseg=10)
hem.scale = (1.0, 0.86, 1.0)
C.apply_xform(hem)
C.set_parent(hem, body)

# big fluffy ruff: a ring of soft lobes round the neck, fused into one cloud
lobes = []
for k in range(14):
    a = 2 * math.pi * k / 14
    r = 0.13 + 0.02 * (k % 2)
    c = V((math.sin(a) * r, math.cos(a) * r * 0.85 + 0.01, tz - 0.02 + 0.02 * math.cos(a)))
    lobes.append(C.sphere(c, 0.065 + 0.01 * (k % 2), seg=16, rings=8))
lobes.append(C.sphere(V((0, 0.1, tz - 0.08)), 1.0, (0.1, 0.06, 0.08), seg=16, rings=8))   # chest tuft
ruff = T.sculpt2(lobes, "Ruff", RUFF, target_tris=1700, smooth=6)
C.set_parent(ruff, body)

# wings: two rounded upper wings and two small lower ones, thin, out of the upper back, lime eye-spots
WB = V((0, -0.13, tz - 0.02))
wparts = []
for s in (-1, 1):
    up = C.round_slab([(x * 1.4, z * 1.4) for x, z in ((0.0, 0.0), (0.15, 0.07), (0.27, 0.18), (0.28, 0.28), (0.2, 0.32),
                                                     (0.08, 0.25), (0.0, 0.08))],
                      0.016, m=JACKET, segments=2)
    up.matrix_world = Matrix.Translation(WB + V((s * 0.04, 0, 0))) @ Matrix.Rotation(math.radians(90), 4, "X") @ \
        Matrix.Diagonal((s, 1, 1, 1))
    C.apply_xform(up)
    up.rotation_euler = (math.radians(-20), 0, math.radians(-s * 25))
    C.pivot_to(up, WB)
    C.apply_xform(up)
    lo = C.round_slab([(0.0, 0.0), (0.1, -0.03), (0.14, -0.08), (0.1, -0.12), (0.04, -0.08)], 0.014, m=JACKET, segments=2)
    lo.matrix_world = Matrix.Translation(WB + V((s * 0.04, 0, 0))) @ Matrix.Rotation(math.radians(90), 4, "X") @ \
        Matrix.Diagonal((s, 1, 1, 1))
    C.apply_xform(lo)
    lo.rotation_euler = (math.radians(-20), 0, math.radians(-s * 25))
    C.pivot_to(lo, WB)
    C.apply_xform(lo)
    wparts += [up, lo]
    sp, sn = T.on_back(up, s * 0.28, WB.z + 0.27, 0.0)
    spot = C.puck(sp + sn * 0.002, sn, 0.062, 0.008, m=LIME, seg=16, fillet=0.5)
    dot = C.puck(sp + sn * 0.006, sn, 0.026, 0.006, m=DARK, seg=12, fillet=0.5)
    wparts += [spot, dot]
wings = C.join(wparts, "Wob_Wings")
C.pivot_to(wings, WB)
C.set_parent(wings, body)

# ------------------------------------------------------------------ head
PIV = V((0, 0.015, tz + 0.04))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.035, tz + 0.245))
hp = [C.sphere(HC, 1.0, (0.262, 0.24, 0.245), seg=40, rings=20)]
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.13, 0.08, -0.1)), 1.0, (0.12, 0.11, 0.1), seg=20, rings=10))       # soft cheeks
hp.append(C.sphere(HC + V((0, 0.05, 0.16)), 1.0, (0.07, 0.06, 0.06), seg=16, rings=8))                # little forelock
face = T.sculpt2(hp, "Face", FUR, target_tris=2600, smooth=8)
HP.append(face)
# pale face mask round the eyes and mouth
fm = [C.sphere(HC + V((s * 0.085, 0.17, -0.02)), 1.0, (0.1, 0.06, 0.11), seg=20, rings=10) for s in (-1, 1)]
fm.append(C.sphere(HC + V((0, 0.19, -0.1)), 1.0, (0.08, 0.05, 0.06), seg=16, rings=8))
mask = T.sculpt2(fm, "Mask", RUFF, target_tris=800, smooth=6)
HP.append(mask)

EZ = HC.z - 0.005
HP += T.place_eyes(mask, 0.092, EZ, 0.07, "f2b544", sink=0.5, toe=0.55, squash=(0.88, 0.5, 1.12), lid_m=FUR,
                   lid_drop=0.22, lid_angle=0.08)
HP.append(T.brow(face, "Brow_L", -0.045, EZ + 0.1, -0.14, EZ + 0.115, 0.012, DARK, arch=0.012))
HP.append(T.brow(face, "Brow_R", 0.045, EZ + 0.1, 0.14, EZ + 0.115, 0.012, DARK, arch=0.012))
mz_ = HC.z - 0.105
HP.append(T.mouth_shape(mask, "Mouth", [(-0.035, mz_ + 0.004), (-0.01, mz_ - 0.004), (0.015, mz_ - 0.004),
                                         (0.04, mz_ + 0.014)], MOUTH, r=0.0048))
HP.append(C.sphere(T.on_front(mask, 0, HC.z - 0.06, 0.0)[0], 1.0, (0.014, 0.008, 0.009), m=DARK, name="Nose",
                   seg=12, rings=6))

# aviator goggles pushed up on the brow: strap round the head, brass rims, amber lenses
GZ = HC.z + 0.13
strap = C.torus(V((0, HC.y - 0.005, HC.z + 0.05)), 0.25, 0.012, m=DARK, name="Strap", seg=40, rseg=8)
strap.scale = (1.0, 0.96, 1.0)
strap.rotation_euler = (math.radians(-44), 0, 0)
C.apply_xform(strap)
HP.append(strap)
for s in (-1, 1):
    gp, gn = T.on_dir(face, HC, (s * 0.3, 0.62, 0.72), 0.016)
    HP.append(C.puck(gp, gn, 0.052, 0.03, m=BRASS, seg=24, fillet=0.5, name="GogRim"))
    HP.append(C.puck(gp + gn * 0.014, gn, 0.04, 0.014, m=AMBER, seg=20, fillet=0.5, dome=0.25, name="GogLens"))

bl, _ = T.on_dir(face, HC, (-0.12, 0.62, 0.77), 0.03)
br, _ = T.on_dir(face, HC, (0.12, 0.62, 0.77), 0.03)
HP.append(T.sausage([bl, (bl + br) / 2 + V((0, 0.012, 0.006)), br], 0.01, m=BRASS, name="GogBridge"))
# antennae: feathery combs curving up and back from the crown, glowing tips (one Wob each)
for nm, s in (("Wob_AntL", -1), ("Wob_AntR", 1)):
    A0, _ = T.on_dir(face, HC, (s * 0.25, 0.15, 1.0), -0.01)
    pts = [A0, A0 + V((s * 0.04, 0.02, 0.1)), A0 + V((s * 0.11, -0.01, 0.2)), A0 + V((s * 0.2, -0.07, 0.26))]
    stalk = T.tube_r(pts, [0.012, 0.011, 0.009, 0.007], sides=8, sub=4, m=DARK)
    P = T.catmull(pts, 4)
    n_ = len(P)
    rad = [0.006 + 0.034 * math.sin(math.pi * min(1.0, max(0.0, (i / (n_ - 1) - 0.2) / 0.8))) for i in range(n_)]
    plume = T.sweep(P, rad, sides=12, m=DARK, flat=0.22, up=V((0, -1, 0.3)))
    combs = [stalk, plume]
    tipc = P[-1] + (P[-1] - P[-2]).normalized() * 0.014
    combs.append(C.sphere(tipc, 0.027, m=GLOW, seg=16, rings=8))
    ant = C.join(combs, nm)
    C.pivot_to(ant, A0)
    HP.append(ant)

T.finish([(face, 1900), (mask, 600), (ruff, 1300), (torso, 760), (B["legs"], 520), (B["pelvis"], 340)], HP, head, OUT)
