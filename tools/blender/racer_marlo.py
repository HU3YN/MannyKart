"""Marlo: sea otter surfer from Sunset Lagoon, medium weight. Sleek cocoa fur with a cream face, small round
ears, a big glossy nose and whisker pads, relaxed half-lidded eyes and an easy toothy grin, a lagoon-cyan sun
visor, a cyan rash-guard jacket with a white wave stripe, a shell-bead necklace and a flat paddle tail over the
seat side (Wob_Tail).
Run: python3 tools/blender/racer_marlo.py  ->  assets/models/racers/marlo.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/marlo.glb"

FUR = C.skin("fur_cocoa", "7a4a2c", 0.72)
CREAM = C.skin("fur_cream", "efd9bb", 0.75)
DARK = C.skin("fur_dark", "3a2216", 0.7)
JACKET = C.fabric("cyan", "1fb8d0", 0.78)
WHITE = C.fabric("white", "f6f4ee", 0.8)
NAVY = C.fabric("navy", "1d2c50", 0.85)
VISOR = C.plastic("visor", "22c4dc", 0.35)
SHELL = C.plastic("shell", "ffd9c2", 0.4)
NOSE = C.eye("nose", "2a1a14", 0.2)
MOUTH = C.mat("mouth_in", "4a1424", 0.5)
TEETH = C.plastic("teeth", "fbf8f0", 0.3)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=JACKET, pants=NAVY, glove=WHITE, cuff=NAVY, boot=WHITE, sole=JACKET, skin=FUR)
B = T.seated_body(root, M, w=1.02, h=1.0, d=0.88, belly=0.6, arm_r=0.052, leg_r=0.065, boot_k=1.1, glove_k=1.08,
                  top=0.46)
body, torso, tz = B["body"], B["torso"], B["top_z"]
col = T.collar(tz - 0.02, 0.095, NAVY, "Collar", h=0.05, flare=1.12)
C.set_parent(col, body)
# white wave stripe across the chest and round the back
wave_f = [(-0.15, 0.22), (-0.09, 0.26), (-0.03, 0.21), (0.03, 0.25), (0.09, 0.2), (0.15, 0.24)]
for nm, face_ in (("WaveFront", "front"), ("WaveBack", "back")):
    w = T.surface_line(torso, wave_f, 0.018, WHITE, nm, lift=0.001, face=face_)
    C.set_parent(w, body)
# shell-bead necklace
beads = []
for k in range(11):
    a = math.radians(-70 + 140 * k / 10)
    p = V((math.sin(a) * 0.12, 0.02 + math.cos(a) * 0.105, tz - 0.035 - 0.03 * math.cos(a)))
    p, n = T.on_dir(torso, V((0, 0.0, p.z)), (p.x, p.y, 0.0), 0.012)
    if k % 2 == 0:
        beads.append(C.sphere(p, 1.0, (0.017, 0.012, 0.02), m=SHELL, seg=12, rings=6))
    else:
        beads.append(C.sphere(p, 0.011, m=VISOR, seg=10, rings=5))
neck_ = C.join(beads, "Necklace")
C.set_parent(neck_, body)

# flat paddle tail out over the left seat side
TB = V((-0.05, -0.15, 0.08))
tp = [TB, TB + V((-0.1, -0.1, 0.0)), TB + V((-0.22, -0.16, 0.12)), TB + V((-0.28, -0.16, 0.32)), TB + V((-0.26, -0.13, 0.5))]
tail = T.tube_r(tp, [0.06, 0.065, 0.062, 0.05, 0.03], sides=16, sub=4, m=FUR, name="Wob_Tail", flat=0.5,
                up=V((0, 1, 0)))
C.pivot_to(tail, TB)
C.set_parent(tail, body)

# ------------------------------------------------------------------ head: sleek and round, broad muzzle
PIV = V((0, 0.015, tz + 0.04))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.04, tz + 0.235))
hp = [C.sphere(HC, 1.0, (0.255, 0.235, 0.225), seg=40, rings=20)]
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.15, 0.05, -0.08)), 1.0, (0.13, 0.12, 0.11), seg=20, rings=10))
face = T.sculpt2(hp, "Face", FUR, target_tris=2400, smooth=8)
HP.append(face)
# cream face: forehead blaze round the eyes down to a broad muzzle and chin
fm = [C.sphere(HC + V((s * 0.065, 0.185, -0.085)), 1.0, (0.088, 0.07, 0.068), seg=20, rings=10) for s in (-1, 1)]
fm.append(C.sphere(HC + V((0, 0.15, -0.13)), 1.0, (0.1, 0.07, 0.055), seg=16, rings=8))
fm += [C.sphere(HC + V((s * 0.13, 0.12, -0.1)), 1.0, (0.08, 0.07, 0.06), seg=16, rings=8) for s in (-1, 1)]
mask = T.sculpt2(fm, "Mask", CREAM, target_tris=1000, smooth=6)
HP.append(mask)
np_, nn = T.on_front(mask, 0, HC.z - 0.045, 0.0)
HP.append(C.sphere(np_ + nn * 0.01, 1.0, (0.045, 0.03, 0.03), m=NOSE, name="Nose", seg=20, rings=10))
for s in (-1, 1):
    eb, en = T.on_dir(face, HC, (s * 0.85, -0.1, 0.55), -0.01)
    HP.append(C.sphere(eb + en * 0.02, 1.0, (0.045, 0.035, 0.042), m=FUR, seg=16, rings=8))
    HP.append(C.sphere(eb + en * 0.03 + V((0, 0.012, 0)), 1.0, (0.028, 0.02, 0.026), m=DARK, seg=12, rings=6))
    for (dx, dz) in ((0.07, -0.075), (0.09, -0.095), (0.065, -0.1)):
        p, _ = T.on_front(mask, s * dx, HC.z + dz, 0.0)
        HP.append(C.sphere(p, 0.006, m=DARK, seg=8, rings=4))

EZ = HC.z + 0.03
HP += T.place_eyes(face, 0.095, EZ, 0.066, "5a3420", sink=0.5, toe=0.5, squash=(0.88, 0.5, 1.1), lid_m=FUR,
                   lid_drop=0.08, lid_angle=-0.1)
HP.append(T.brow(face, "Brow_L", -0.05, EZ + 0.1, -0.14, EZ + 0.09, 0.012, DARK, arch=0.015))
HP.append(T.brow(face, "Brow_R", 0.05, EZ + 0.1, 0.14, EZ + 0.09, 0.012, DARK, arch=0.015))
mz_ = HC.z - 0.11
HP.append(T.mouth_shape(mask, "Mouth", [(-0.07, mz_ + 0.02), (-0.04, mz_ - 0.004), (0.0, mz_ - 0.01), (0.04, mz_ - 0.004),
                                         (0.07, mz_ + 0.02)], DARK, r=0.005,
                        open_pts=[(-0.045, mz_ - 0.004), (0.045, mz_ - 0.004), (0.0, mz_ - 0.045)], m_in=MOUTH,
                        m_teeth=TEETH, inset=0.014))

# sun visor: a band round the head and a wide curved bill in front
VZ = HC.z + 0.1
vb = C.torus(V((0, HC.y, VZ)), 0.232, 0.028, m=VISOR, name="VisorBand", seg=40, rseg=8)
vb.scale = (1.0, 0.93, 1.0)
C.apply_xform(vb)
HP.append(vb)
bf, _ = T.on_front(face, 0, VZ + 0.01, 0.0)
HP.append(T.brim(bf + V((0, -0.03, 0.0)), (0, 1, 0), 0.34, 0.16, 0.022, VISOR, "VisorBill", droop=0.22))

T.finish([(face, 1800), (mask, 800), (torso, 860), (B["legs"], 560), (B["pelvis"], 360)], HP, head, OUT)
