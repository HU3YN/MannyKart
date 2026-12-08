"""Sorrel: red panda mechanic from Redrock Canyon, medium weight. Rust fur with a cream face mask, cream brow
spots and dark tear marks, big round ears with cream rims, a bright open grin, a teal headset with a mic boom,
a teal work jacket with cream collar and tool pockets, dark brown gloves, and a huge ringed tail over the seat
(Wob_Tail).
Run: python3 tools/blender/racer_sorrel.py  ->  assets/models/racers/sorrel.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/sorrel.glb"

FUR = C.skin("fur_rust", "c9592a", 0.72)
CREAM = C.skin("fur_cream", "f5e8d2", 0.75)
BROWN = C.skin("fur_brown", "4a2216", 0.75)
JACKET = C.fabric("teal", "149c96", 0.8)
COLLAR = C.fabric("cream", "f3e6cf", 0.82)
PANTS = C.fabric("umber", "3b2a24", 0.85)
SET = C.plastic("headset", "1fb5a8", 0.38)
PAD = C.fabric("pad", "26282e", 0.9)
MOUTH = C.mat("mouth_in", "4a1424", 0.5)
TONGUE = C.skin("tongue", "ff7088", 0.6)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=JACKET, pants=PANTS, glove=BROWN, cuff=COLLAR, boot=PANTS, sole=COLLAR, skin=FUR)
B = T.seated_body(root, M, w=1.0, h=1.0, d=0.85, belly=0.4, arm_r=0.05, leg_r=0.064, boot_k=1.1, glove_k=1.08, top=0.47)
body, torso, tz = B["body"], B["torso"], B["top_z"]
col = T.collar(tz - 0.015, 0.1, COLLAR, "Collar", h=0.065, flare=1.2)
C.set_parent(col, body)
for i, s in enumerate((-1, 1)):   # chest tool pockets with cream flaps
    pp, pn = T.on_front(torso, s * 0.085, 0.27, 0.0)
    pk = C.sphere(pp, 1.0, (0.045, 0.02, 0.04), m=JACKET, seg=16, rings=8)
    T.conform_pad(pk, torso, lift=0.002, keep=0.7)
    fl = C.sphere(pp + V((0, 0.01, 0.035)), 1.0, (0.05, 0.016, 0.016), m=COLLAR, seg=16, rings=8)
    T.conform_pad(fl, torso, lift=0.006, keep=0.7)
    C.set_parent(pk, body)
    C.set_parent(fl, body)
# a cream gear-ring patch on the back (the crew emblem)
gp_, gn_ = T.on_back(torso, 0, 0.29, 0.004)
ring = C.torus(gp_, 0.06, 0.018, m=COLLAR, name="BackGear", seg=32, rseg=8,
               rot=V((0, 0, 1)).rotation_difference(gn_).to_euler())
teeth = [ring]
for k in range(8):
    a = 2 * math.pi * k / 8
    q = V((0, 0, 1)).rotation_difference(gn_)
    teeth.append(C.sphere(gp_ + q @ V((math.cos(a) * 0.082, math.sin(a) * 0.082, 0)), 1.0, (0.016, 0.016, 0.012),
                          m=COLLAR, seg=10, rings=5))
bg = C.join(teeth, "BackGear")
T.conform_pad(bg, torso, axis=V((0, -1, 0)), lift=0.002, keep=0.6)
C.set_parent(bg, body)

# the big ringed tail: rust with cream rings, rising over the right side of the seat (Wob)
TB = V((0.06, -0.15, 0.1))
tp = [TB, TB + V((0.1, -0.12, 0.02)), TB + V((0.24, -0.2, 0.14)), TB + V((0.3, -0.2, 0.34)), TB + V((0.27, -0.14, 0.55)),
      TB + V((0.2, -0.1, 0.64))]
P = T.catmull(tp, 6)
rad = [0.07 + 0.05 * math.sin(math.pi * min(1.0, i / (len(P) - 1) * 1.15)) for i in range(len(P))]
rad[-1] = 0.05
segs = []
nseg = 7
for k in range(nseg):
    a0 = int(k * (len(P) - 1) / nseg)
    a1 = int((k + 1) * (len(P) - 1) / nseg)
    sub = P[a0:a1 + 1]
    rr = rad[a0:a1 + 1]
    m = CREAM if k % 2 == 1 else FUR
    segs.append(T.tube_r(sub, rr, sides=16, sub=1, caps=2 if k in (0, nseg - 1) else 1, m=m))
tail = C.join(segs, "Wob_Tail")
C.pivot_to(tail, TB)
C.set_parent(tail, body)

# ------------------------------------------------------------------ head
PIV = V((0, 0.015, tz + 0.04))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.035, tz + 0.235))
hp = [C.sphere(HC, 1.0, (0.27, 0.235, 0.228), seg=40, rings=20)]
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.16, 0.04, -0.08)), 1.0, (0.13, 0.12, 0.11), seg=20, rings=10))
    hp.append(T.spike(HC + V((s * 0.2, 0.0, -0.1)), HC + V((s * 0.34, -0.02, -0.16)), 0.065, seg=12))   # cheek ruff
face = T.sculpt2(hp, "Face", FUR, target_tris=2500, smooth=8)
HP.append(face)
# cream muzzle and brow spots, dark tear marks
mz = [C.sphere(HC + V((s * 0.055, 0.19, -0.09)), 1.0, (0.075, 0.055, 0.058), seg=20, rings=10) for s in (-1, 1)]
mz.append(C.sphere(HC + V((0, 0.17, -0.13)), 1.0, (0.07, 0.05, 0.045), seg=16, rings=8))
muz = T.sculpt2(mz, "Muzzle", CREAM, target_tris=900, smooth=6)
HP.append(muz)
for s in (-1, 1):
    bp, bn = T.on_front(face, s * 0.1, HC.z + 0.115, 0.0)
    sp = C.sphere(bp, 1.0, (0.04, 0.02, 0.028), m=CREAM, seg=16, rings=8)
    T.conform_pad(sp, face, lift=0.002, keep=0.6)
    HP.append(sp)
    tp_ = [T.on_front(face, s * 0.11, HC.z - 0.02, 0.003)[0], T.on_front(face, s * 0.115, HC.z - 0.08, 0.003)[0],
           T.on_front(face, s * 0.1, HC.z - 0.13, 0.003)[0]]
    HP.append(T.tube_r(tp_, [0.022, 0.02, 0.012], sides=10, sub=3, m=BROWN, flat=0.35, up=V((0, 1, 0))))
np_, nn = T.on_front(muz, 0, HC.z - 0.05, 0.0)
HP.append(C.sphere(np_ + nn * 0.004, 1.0, (0.03, 0.02, 0.02), m=BROWN, name="Nose", seg=16, rings=8))

# big round ears with cream rims and dark inner
for s in (-1, 1):
    eb, en = T.on_dir(face, HC, (s * 0.62, -0.05, 0.78), -0.02)
    q = V((0, 1, 0)).rotation_difference((en + V((0, 0.6, 0))).normalized()).to_euler()
    ear = C.sphere(eb + en * 0.05, 1.0, (0.1, 0.045, 0.095), m=FUR, rot=q, seg=24, rings=12)
    inn = C.sphere(eb + en * 0.05 + V((0, 0.02, -0.006)), 1.0, (0.078, 0.032, 0.072), m=CREAM, rot=q, seg=20, rings=10)
    HP += [ear, inn]

EZ = HC.z + 0.025
HP += T.place_eyes(face, 0.1, EZ, 0.07, "6a3a1a", sink=0.45, toe=0.55, squash=(0.88, 0.52, 1.12), lid_m=FUR,
                   lid_drop=0.4, lid_angle=-0.05)
HP.append(T.brow(face, "Brow_L", -0.06, EZ + 0.1, -0.15, EZ + 0.115, 0.012, BROWN, arch=0.016))
HP.append(T.brow(face, "Brow_R", 0.06, EZ + 0.1, 0.15, EZ + 0.115, 0.012, BROWN, arch=0.016))
mz_ = HC.z - 0.105
HP.append(T.mouth_shape(muz, "Mouth", [(-0.06, mz_ + 0.018), (-0.035, mz_ - 0.004), (0.0, mz_ - 0.01), (0.035, mz_ - 0.004),
                                        (0.06, mz_ + 0.018)], BROWN, r=0.005,
                        open_pts=[(-0.04, mz_ - 0.004), (0.04, mz_ - 0.004), (0.0, mz_ - 0.05)], m_in=MOUTH,
                        m_tongue=TONGUE, inset=0.014))

# headset: band over the crown, ear cups just in front of the ears, mic boom to the left cheek
band_pts = []
for k in range(9):
    a = math.pi * k / 8
    d = V((-math.cos(a), -0.12, math.sin(a) * 1.05))
    band_pts.append(T.on_dir(face, HC, d, 0.016)[0])
HP.append(T.tube_r(band_pts, [0.018] * 3, sides=10, sub=3, m=SET, name="HeadBand", flat=0.55, up=V((0, 1, 0))))
for s in (-1, 1):
    cp, cn = T.on_dir(face, HC, (s * 1.0, 0.0, 0.05), 0.0)
    HP.append(C.puck(cp + cn * 0.02, cn, 0.062, 0.05, m=SET, seg=24, fillet=0.6, name="Cup"))
    HP.append(C.puck(cp + cn * 0.05, cn, 0.04, 0.02, m=PAD, seg=20, fillet=0.5, name="CupCap"))
    if s < 0:
        m0 = cp + cn * 0.03 + V((0, 0.03, -0.03))
        m1 = m0 + V((0.05, 0.12, -0.07))
        m2 = T.on_front(face, -0.07, HC.z - 0.12, 0.04)[0]
        HP.append(T.tube_r([m0, m1, m2], [0.009, 0.008, 0.008], sides=8, sub=4, m=PAD, name="Boom"))
        HP.append(C.sphere(m2, 0.02, m=SET, name="Mic", seg=14, rings=7))

T.finish([(face, 1800), (muz, 600), (torso, 860), (B["legs"], 560), (B["pelvis"], 360)], HP, head, OUT)
