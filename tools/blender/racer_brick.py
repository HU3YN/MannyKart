"""Brick: bulldog trucker, heavy weight. Huge shoulders and bare fawn-furred arms in a royal-purple trucker vest
over a white tee, gold sweatbands, a wide head with heavy jowls, a broad white muzzle, an underbite with two
little lower fangs in a big friendly grin, folded rose ears and a purple flat cap with a gold button.
Run: python3 tools/blender/racer_brick.py  ->  assets/models/racers/brick.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/brick.glb"

FUR = C.skin("fur_fawn", "d6ab78", 0.74)
WHITE = C.skin("fur_white", "f5efe4", 0.75)
EARS = C.skin("fur_brown", "7a4e30", 0.72)
NOSE = C.eye("nose", "2a1c18", 0.2)
VEST = C.fabric("royal", "4a26a8", 0.8)
TEE = C.fabric("tee", "f4f1ea", 0.82)
PANTS = C.fabric("denim", "2b3550", 0.86)
GOLD = C.fabric("gold", "ffc23a", 0.7)
MASK = C.skin("fur_mask", "9a6a3e", 0.74)
MOUTH = C.mat("mouth_in", "4a1420", 0.5)
TONGUE = C.skin("tongue", "ff7088", 0.6)
TEETH = C.plastic("teeth", "fbf8f0", 0.3)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=VEST, pants=PANTS, glove=WHITE, cuff=GOLD, boot=EARS, sole=TEE, skin=FUR)
B = T.seated_body(root, M, w=1.36, h=1.05, d=0.88, chest=1.4, belly=0.4, arm_r=0.072, leg_r=0.078, boot_k=1.25,
                  glove_k=1.25, top=0.5, sleeve_m=FUR, elbow_out=0.05, shoulder=0.215)
body, torso, tz = B["body"], B["torso"], B["top_z"]
# white tee showing at the open front of the vest, vest edges in gold piping
tee = C.sphere(V((0, 0.1, 0.3)), 1.0, (0.12, 0.08, 0.17), m=TEE, seg=24, rings=12)
T.conform_pad(tee, torso, lift=0.002, keep=0.4)
C.set_parent(tee, body)
for i, s in enumerate((-1, 1)):
    ed = T.surface_line(torso, [(s * 0.1, 0.46), (s * 0.12, 0.3), (s * 0.115, 0.12)], 0.012, GOLD, "Piping%d" % i,
                        lift=0.002)
    C.set_parent(ed, body)
# the round gold crew patch with a purple dot on the back
gp_, gn_ = T.on_back(torso, 0, 0.32, 0.004)
patch = T.badge(torso, gp_, gn_, 0.085, GOLD, "BackPatch", thick=0.014, ring_m=VEST)
C.set_parent(patch, body)
# sweatbands round the forearms
for i, s in enumerate((-1, 1)):
    G = T.GRIPS[i]
    sb = C.puck(G + V((s * 0.06, -0.13, -0.06)), V((s * 0.28, 1.0, 0.25)), 0.07, 0.05, m=GOLD, seg=20, fillet=0.5)
    C.set_parent(sb, body)
col = T.collar(tz - 0.01, 0.12, TEE, "Collar", h=0.05, flare=1.1)
C.set_parent(col, body)

# ------------------------------------------------------------------ head: wide, heavy jowls, underbite
PIV = V((0, 0.03, tz + 0.03))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.05, tz + 0.22))
hp = [C.sphere(HC, 1.0, (0.3, 0.24, 0.215), seg=40, rings=20),
      C.sphere(HC + V((0, 0.03, 0.08)), 1.0, (0.26, 0.2, 0.14), seg=24, rings=12)]    # broad flat brow
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.15, 0.08, -0.08)), 1.0, (0.15, 0.14, 0.13), seg=24, rings=12))   # cheeks
face = T.sculpt2(hp, "Face", FUR, target_tris=2600, smooth=8)
HP.append(face)
# short broad white muzzle, heavy fawn jowls and a jutting lower jaw (underbite)
mz = [C.sphere(HC + V((0, 0.195, -0.075)), 1.0, (0.155, 0.085, 0.1), seg=28, rings=14)]
muz = T.sculpt2(mz, "Muzzle", WHITE, target_tris=900, smooth=6)
for s in (-1, 1):   # heavy fawn jowls hanging either side of the muzzle
    hp2 = C.sphere(HC + V((s * 0.14, 0.15, -0.15)), 1.0, (0.075, 0.065, 0.075), m=FUR, name="Jowl", seg=20, rings=10)
    HP.append(hp2)
HP.append(muz)
jaw = C.sphere(HC + V((0, 0.22, -0.195)), 1.0, (0.12, 0.075, 0.055), m=WHITE, name="Jaw", seg=24, rings=12)
HP.append(jaw)
np_, nn = T.on_front(muz, 0, HC.z - 0.025, 0.0)
HP.append(C.sphere(np_ + nn * 0.006, 1.0, (0.07, 0.04, 0.042), m=NOSE, name="Nose", seg=20, rings=10))
# folded rose ears
for s in (-1, 1):
    eb, en = T.on_dir(face, HC, (s * 0.97, -0.05, 0.22), -0.01)
    ear = C.sphere(eb + en * 0.02 + V((0, 0.01, -0.02)), 1.0, (0.07, 0.03, 0.055), m=EARS, seg=20, rings=10,
                   rot=(0.3, s * 0.4, s * 0.6))
    HP.append(ear)

EZ = HC.z + 0.045
HP += T.place_eyes(face, 0.12, EZ, 0.056, "5a3418", sink=0.45, toe=0.55, squash=(0.88, 0.52, 1.05), lid_m=FUR,
                   lid_drop=0.3, lid_angle=0.25)
HP.append(T.brow(face, "Brow_L", -0.045, EZ + 0.058, -0.175, EZ + 0.092, 0.022, EARS, arch=0.002))
HP.append(T.brow(face, "Brow_R", 0.045, EZ + 0.058, 0.175, EZ + 0.092, 0.022, EARS, arch=0.002))
# big grin between the jowls, with an underbite: two little fangs rising from the lower jaw
mz_ = HC.z - 0.1
HP.append(T.mouth_shape(muz, "Mouth", [(-0.09, mz_ + 0.02), (-0.05, mz_ - 0.006), (0.0, mz_ - 0.012), (0.05, mz_ - 0.006),
                                        (0.09, mz_ + 0.02)], MOUTH, r=0.006,
                        open_pts=[(-0.06, mz_ - 0.006), (0.06, mz_ - 0.006), (0.0, mz_ - 0.035)], m_in=MOUTH,
                        m_tongue=TONGUE, inset=0.014))
for s in (-1, 1):
    b0, _ = T.on_front(jaw, s * 0.065, HC.z - 0.17, -0.004)
    HP.append(T.spike(b0, b0 + V((s * 0.004, 0.008, 0.045)), 0.015, m=TEETH, name="Fang", seg=8))

# flat cap: low crown with a short front bill and a gold button
cc = HC + V((0, -0.07, 0.135))
crown = T.cap_dome(face, cc, 0.25, VEST, "Cap", tilt=-0.1, cut=0.12, scale=(1.12, 1.05, 0.62))
HP.append(crown)
bf, _ = T.on_front(crown, 0, cc.z + 0.01, 0.0)
HP.append(T.brim(bf + V((0, -0.03, -0.005)), (0, 1, 0), 0.3, 0.1, 0.022, VEST, "CapBill", droop=0.3))
HP.append(C.sphere(T.on_dir(crown, cc, (0, 0.2, 1), 0.0)[0], 0.024, (1, 1, 0.55), m=GOLD, name="CapButton", seg=12,
                   rings=6))

T.finish([(face, 1900), (muz, 800), (torso, 1000), (B["legs"], 620), (B["pelvis"], 380)], HP, head, OUT)
