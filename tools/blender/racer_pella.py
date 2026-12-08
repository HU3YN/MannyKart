"""Pella: ermine from Frostpeak Pass, light weight. Snow-white fur, a neat tapered face with a black button
nose and a confident smirk, dark determined eyes, a berry-red knit beanie with a fold-up band and a big pom
(Wob_Pom), a glacier-blue scarf with two tails trailing in the wind (Wob_Scarf), a navy racing jacket with berry
trim and a long white tail with a black tip over the seat side (Wob_Tail).
Run: python3 tools/blender/racer_pella.py  ->  assets/models/racers/pella.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/pella.glb"

FUR = C.skin("fur_snow", "f6f3ec", 0.75)
BLACK = C.skin("fur_black", "1e1c22", 0.7)
PINK = C.skin("pink", "f2a0b0", 0.6)
KNIT = C.fabric("berry", "d8264a", 0.9)
SCARF = C.fabric("glacier", "6cc8f0", 0.88)
JACKET = C.fabric("navy", "24315e", 0.82)
WHITE = C.fabric("white", "f4f2ee", 0.8)
MOUTH = C.mat("mouth_in", "3a1424", 0.5)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=JACKET, pants=JACKET, glove=WHITE, cuff=KNIT, boot=WHITE, sole=KNIT, skin=FUR)
B = T.seated_body(root, M, w=0.86, h=1.0, d=0.82, arm_r=0.045, leg_r=0.056, boot_k=1.05, glove_k=1.0, top=0.47)
body, torso, tz = B["body"], B["torso"], B["top_z"]
for i, s in enumerate((-1, 1)):
    st = T.surface_line(torso, [(s * 0.03, 0.42), (s * 0.06, 0.25), (s * 0.06, 0.08)], 0.012, KNIT, "Trim%d" % i,
                        lift=0.001)
    C.set_parent(st, body)
    bs = T.surface_line(torso, [(s * 0.05, 0.43), (s * 0.08, 0.25), (s * 0.08, 0.08)], 0.014, KNIT, "BackTrim%d" % i,
                        lift=0.001, face="back")
    C.set_parent(bs, body)

# scarf: a thick soft roll round the neck, two tails trailing back over the left shoulder (Wob)
sc = []
for k in range(16):
    a = 2 * math.pi * k / 16
    sc.append(C.sphere(V((math.sin(a) * 0.105, math.cos(a) * 0.09 + 0.005, tz - 0.0 + 0.015 * math.cos(a))), 0.05,
                       seg=14, rings=7))
roll = T.sculpt2(sc, "ScarfRoll", SCARF, target_tris=1100, smooth=6)
C.set_parent(roll, body)
SB = V((-0.07, -0.08, tz - 0.01))
tails = []
for k, (dx, dz, L) in enumerate(((-0.02, 0.0, 1.0), (0.03, -0.03, 0.82))):
    pts = [SB + V((dx, 0, dz)), SB + V((dx - 0.05, -0.1, dz - 0.03)), SB + V((dx - 0.11, -0.2 * L, dz - 0.02)),
           SB + V((dx - 0.17, -0.29 * L, dz + 0.03))]
    tails.append(T.tube_r(pts, [0.04, 0.042, 0.042, 0.04], sides=12, sub=4, caps=2, m=SCARF, flat=0.32,
                          up=V((0, 0, 1))))
    fr = pts[-1] + (pts[-1] - pts[-2]).normalized() * 0.03
    for j in range(4):    # fringe
        off = V(((j - 1.5) * 0.017, 0, 0))
        tails.append(T.tube_r([fr - (pts[-1] - pts[-2]).normalized() * 0.02 + off, fr + off + (pts[-1] - pts[-2]).normalized() * 0.03],
                              [0.006, 0.005], sides=6, sub=1, caps=2, m=SCARF))
scarf = C.join(tails, "Wob_Scarf")
C.pivot_to(scarf, SB)
C.set_parent(scarf, body)

# tail: long, slim, white with a black tip, out over the right seat side and up
TB = V((0.05, -0.14, 0.1))
tp = [TB, TB + V((0.1, -0.1, 0.0)), TB + V((0.24, -0.15, 0.1)), TB + V((0.3, -0.16, 0.3)), TB + V((0.28, -0.12, 0.47))]
tl = T.tube_r(tp[:-1] + [tp[-2] * 0.4 + tp[-1] * 0.6], [0.04, 0.042, 0.04, 0.038, 0.036], sides=14, sub=4, m=FUR)
tip = T.tube_r([tp[-2] * 0.45 + tp[-1] * 0.55, tp[-1], tp[-1] + V((-0.02, 0.01, 0.06))], [0.045, 0.042, 0.02],
               sides=14, sub=3, m=BLACK)
tail = C.join([tl, tip], "Wob_Tail")
C.pivot_to(tail, TB)
C.set_parent(tail, body)

# ------------------------------------------------------------------ head: neat, tapered to the nose
PIV = V((0, 0.015, tz + 0.04))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.03, tz + 0.235))
hp = [C.sphere(HC, 1.0, (0.24, 0.23, 0.23), seg=40, rings=20),
      C.sphere(HC + V((0, 0.16, -0.075)), 1.0, (0.105, 0.14, 0.085), seg=24, rings=12)]   # tapered snout
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.14, 0.06, -0.08)), 1.0, (0.11, 0.1, 0.1), seg=20, rings=10))
    hp.append(T.spike(HC + V((s * 0.17, 0.02, -0.1)), HC + V((s * 0.31, -0.02, -0.15)), 0.06, seg=12))   # cheek tuft
face = T.sculpt2(hp, "Face", FUR, target_tris=2400, smooth=8)
HP.append(face)
np_, nn = T.on_front(face, 0, HC.z - 0.06, 0.0)
HP.append(C.sphere(np_ + nn * 0.006, 1.0, (0.04, 0.03, 0.028), m=BLACK, name="Nose", seg=18, rings=9))
for s in (-1, 1):   # round ears with pink inner pads, poking out through holes in the beanie
    eb, en = T.on_dir(face, HC, (s * 0.7, -0.05, 0.72), -0.01)
    ear = C.sphere(eb + en * 0.075, 1.0, (0.085, 0.038, 0.085), m=FUR, seg=20, rings=10)
    inn = C.sphere(eb + en * 0.09 + V((0, 0.016, 0)), 1.0, (0.055, 0.02, 0.055), m=PINK, seg=16, rings=8)
    HP += [ear, inn]

EZ = HC.z + 0.02
HP += T.place_eyes(face, 0.092, EZ, 0.068, "4a3020", sink=0.45, toe=0.55, squash=(0.86, 0.52, 1.1), lid_m=FUR,
                   lid_drop=0.3, lid_angle=0.2)
HP.append(T.brow(face, "Brow_L", -0.045, EZ + 0.075, -0.135, EZ + 0.095, 0.011, BLACK, arch=0.008))
HP.append(T.brow(face, "Brow_R", 0.045, EZ + 0.075, 0.135, EZ + 0.095, 0.011, BLACK, arch=0.008))
mz_ = HC.z - 0.095
HP.append(T.mouth_shape(face, "Mouth", [(-0.04, mz_ + 0.002), (-0.015, mz_ - 0.006), (0.012, mz_ - 0.006),
                                         (0.035, mz_ + 0.008), (0.055, mz_ + 0.026)], MOUTH, r=0.0055))

# beanie: knit crown hugging the head, rolled band above the brows, big pom (Wob)
cc = HC + V((0, -0.025, 0.075))
crown = T.cap_dome(face, cc, 0.25, KNIT, "Beanie", tilt=0.18, cut=0.08, scale=(1.0, 1.0, 1.12))
HP.append(crown)
band = C.torus(cc + V((0, 0.01, 0.04)), 0.245, 0.032, m=KNIT, name="BeanieBand", seg=40, rseg=10)
band.scale = (1.0, 1.0, 1.0)
band.rotation_euler = (0.18, 0, 0)
C.apply_xform(band)
HP.append(band)
for k in range(12):   # knit ribs on the band
    a = 2 * math.pi * k / 12
    p = cc + V((0, 0.01, 0.04)) + Matrix.Rotation(0.18, 3, "X") @ V((math.sin(a) * 0.272, math.cos(a) * 0.272, 0))
    HP.append(C.sphere(p, 0.012, (1, 1, 1.9), m=KNIT, seg=8, rings=6))
PT, _ = T.on_dir(crown, cc, (0, -0.25, 1), 0.0)
pom = []
for k in range(9):
    a = 2 * math.pi * k / 9
    pom.append(C.sphere(PT + V((math.cos(a) * 0.03, math.sin(a) * 0.03, 0.06 + 0.012 * (k % 3))), 0.045, seg=12, rings=6))
pom.append(C.sphere(PT + V((0, 0, 0.07)), 0.06, seg=16, rings=8))
pm = T.sculpt2(pom, "Wob_Pom", WHITE, target_tris=600, smooth=3)
C.pivot_to(pm, PT)
HP.append(pm)

T.finish([(face, 1800), (roll, 800), (torso, 760), (B["legs"], 520), (B["pelvis"], 340)], HP, head, OUT)
