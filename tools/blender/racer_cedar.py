"""Cedar: capybara from the hot springs, heavy weight. A broad barrel body in a jade track jacket with white
stripes, a big boxy head with a long blunt muzzle and dark nose pad, small round ears set high, calm half-closed
eyes and a tiny content smile, a striped towel round his neck, and a pomelo balanced on his head with a stem and
a leaf (Wob_Leaf).
Run: python3 tools/blender/racer_cedar.py  ->  assets/models/racers/cedar.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/cedar.glb"

FUR = C.skin("fur_caramel", "b07a4c", 0.75)
SNOUT = C.skin("fur_umber", "8a5a3a", 0.72)
LID = C.skin("fur_lid", "7a5034", 0.72)
DARK = C.skin("fur_dark", "33221a", 0.7)
JACKET = C.fabric("jade", "1e9a62", 0.8)
WHITE = C.fabric("white", "f6f3ec", 0.82)
PANTS = C.fabric("charcoal", "2b2e36", 0.86)
FRUIT = C.skin("pomelo", "d9e24a", 0.55)
LEAF = C.skin("leaf", "3aa24a", 0.6)
MOUTH = C.mat("mouth_in", "3a1a1a", 0.5)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=JACKET, pants=PANTS, glove=WHITE, cuff=JACKET, boot=PANTS, sole=WHITE, skin=FUR)
B = T.seated_body(root, M, w=1.28, h=1.05, d=0.9, belly=1.0, chest=0.4, arm_r=0.062, leg_r=0.075, boot_k=1.22,
                  glove_k=1.18, top=0.5, elbow_out=0.03)
body, torso, tz = B["body"], B["torso"], B["top_z"]
for i, s in enumerate((-1, 1)):    # twin white stripes down each sleeve and the jacket sides
    for k in range(2):
        d = 0.025 * k
        st = T.surface_line(torso, [(s * (0.19 + d), 0.4), (s * (0.21 + d), 0.25), (s * (0.2 + d), 0.08)], 0.011, WHITE,
                            "Stripe%d%d" % (i, k), lift=0.001)
        C.set_parent(st, body)
zp = T.surface_line(torso, [(0.0, 0.08), (0.0, 0.22), (0.0, 0.36)], 0.012, WHITE, "Zip", lift=0.001)
C.set_parent(zp, body)
# towel round the neck: a soft white roll with jade stripes, ends hanging on the chest
tw = []
for k in range(16):
    a = 2 * math.pi * k / 16
    tw.append(C.sphere(V((math.sin(a) * 0.15, math.cos(a) * 0.12 + 0.0, tz - 0.01 + 0.02 * math.cos(a))), 0.06,
                       seg=14, rings=7))
for s in (-1, 1):
    tw.append(C.capsule(V((s * 0.08, 0.13, tz - 0.02)), V((s * 0.09, 0.17, tz - 0.17)), 0.05, 0.045, seg=14))
towel = T.sculpt2(tw, "Towel", WHITE, target_tris=1300, smooth=6)
C.set_parent(towel, body)
for s in (-1, 1):
    for dz in (-0.1, -0.13):
        p, n = T.on_front(towel, s * 0.088, tz + dz, 0.0)
        bnd = C.sphere(p, 1.0, (0.05, 0.012, 0.008), m=JACKET, seg=12, rings=6)
        C.set_parent(bnd, body)

# ------------------------------------------------------------------ head: boxy, long blunt muzzle
PIV = V((0, 0.02, tz + 0.04))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.03, tz + 0.235))
hp = [T.rbox(HC, (0.25, 0.22, 0.2), e=0.55, cuts=10),
      T.rbox(HC + V((0, 0.13, -0.05)), (0.19, 0.17, 0.15), e=0.6, cuts=8)]
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.15, 0.04, -0.07)), 1.0, (0.12, 0.13, 0.12), seg=20, rings=10))
face = T.sculpt2(hp, "Face", FUR, target_tris=2400, smooth=10)
HP.append(face)
# darker snout pad at the front of the muzzle, big nostrils
sp_ = T.rbox(HC + V((0, 0.27, -0.06)), (0.14, 0.05, 0.1), e=0.6, cuts=6)
T.conform_pad(sp_, face, lift=0.001, keep=0.5)
C.set_mat(sp_, SNOUT)
HP.append(sp_)
for s in (-1, 1):
    p, n = T.on_front(sp_, s * 0.055, HC.z - 0.015, 0.0)
    HP.append(C.sphere(p, 1.0, (0.016, 0.008, 0.008), m=DARK, seg=12, rings=6))
mz_ = HC.z - 0.105
HP.append(T.mouth_shape(sp_, "Mouth", [(-0.04, mz_ + 0.01), (-0.015, mz_ - 0.003), (0.015, mz_ - 0.003), (0.04, mz_ + 0.01)],
                        DARK, r=0.005))
for s in (-1, 1):   # small round ears set high and back
    eb, en = T.on_dir(face, HC, (s * 0.7, -0.45, 0.55), -0.01)
    HP.append(C.sphere(eb + en * 0.025, 1.0, (0.055, 0.04, 0.05), m=FUR, seg=16, rings=8))
    HP.append(C.sphere(eb + en * 0.035 + V((0, 0.01, 0)), 1.0, (0.035, 0.022, 0.032), m=SNOUT, seg=12, rings=6))

# eyes: set high on the head, calm and content (lids well down)
EZ = HC.z + 0.075
HP += T.place_eyes(face, 0.11, EZ, 0.058, "4a2c1a", sink=0.5, toe=0.7, squash=(0.9, 0.5, 1.0), lid_m=LID,
                   lid_drop=-0.05, lid_angle=-0.08)
HP.append(T.brow(face, "Brow_L", -0.07, EZ + 0.075, -0.16, EZ + 0.07, 0.013, DARK, arch=0.008))
HP.append(T.brow(face, "Brow_R", 0.07, EZ + 0.075, 0.16, EZ + 0.07, 0.013, DARK, arch=0.008))

# the pomelo on top: slightly squashed citrus with a dimpled top, stem and a leaf (Wob)
PT, _ = T.on_dir(face, HC, (0, -0.05, 1), 0.0)
fr = C.sphere(PT + V((0, 0, 0.085)), 1.0, (0.11, 0.105, 0.095), m=FRUIT, name="Pomelo", seg=32, rings=16)
HP.append(fr)
top = PT + V((0, 0, 0.18))
stem = T.tube_r([top - V((0, 0, 0.01)), top + V((0.005, 0, 0.025))], [0.009, 0.007], sides=8, sub=2, m=LEAF)
lf = T.tube_r([top + V((0.005, 0, 0.02)), top + V((0.05, 0.03, 0.05)), top + V((0.12, 0.05, 0.05)),
               top + V((0.17, 0.05, 0.02))], [0.012, 0.038, 0.032, 0.004], sides=12, sub=4, m=LEAF, flat=0.18,
              up=V((0, 0, 1)))
leaf = C.join([stem, lf], "Wob_Leaf")
C.pivot_to(leaf, top)
HP.append(leaf)

T.finish([(face, 1900), (towel, 900), (torso, 960), (B["legs"], 600), (B["pelvis"], 380)], HP, head, OUT)
