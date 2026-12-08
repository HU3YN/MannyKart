"""Juke: charcoal alley cat from the harbour town, medium weight. Showboat in a tangerine varsity bomber with
cream sleeves, white muzzle and chest, tall pointed ears (gold hoop in the left one), cocky half-lidded green eyes,
one brow up, lopsided grin with a fang, a long curling tail (Wob_Tail) and a big star crest on the back.
Run: python3 tools/blender/racer_juke.py  ->  assets/models/racers/juke.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/juke.glb"

FUR = C.skin("fur_charcoal", "3c3f4a", 0.7)
WHITE = C.skin("fur_white", "f3efe6", 0.72)
JACKET = C.fabric("tangerine", "ff7a1c", 0.78)
CREAM = C.fabric("cream", "f6eedc", 0.8)
DARK = C.fabric("ink", "23252e", 0.85)
PINK = C.skin("pink", "f08aa0", 0.6)
GOLD = C.metal("gold", (1.0, 0.78, 0.3), 0.18)
MOUTH = C.mat("mouth_in", "3a1424", 0.5)
TEETH = C.plastic("teeth", "fbf8f0", 0.3)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=JACKET, pants=DARK, glove=DARK, cuff=JACKET, boot=CREAM, sole=JACKET, skin=FUR)
B = T.seated_body(root, M, w=1.05, h=1.02, d=0.84, chest=0.6, arm_r=0.052, leg_r=0.064, sleeve_m=JACKET,
                  boot_k=1.12, glove_k=1.08, top=0.47)
body = B["body"]
torso = B["torso"]
tz = B["top_z"]

# ribbed collar and waist band in ink with a tangerine stripe; cream chest panel (white fur showing at the V)
col = T.collar(tz - 0.01, 0.1, DARK, "Collar", h=0.07, flare=1.12)
C.set_parent(col, body)
band = C.torus(V((0, 0.02, 0.05)), 0.165, 0.028, m=DARK, name="WaistBand", seg=32, rseg=10)
band.scale = (1.06, 0.86, 1.0)
C.apply_xform(band)
C.set_parent(band, body)
vee = C.sphere(V((0, 0.12, tz - 0.07)), 1.0, (0.065, 0.03, 0.08), m=WHITE, seg=20, rings=10)
T.conform_pad(vee, torso, lift=0.002, keep=0.5)
C.set_parent(vee, body)
# sleeve stripes near the cuffs and the shoulder seam
for i, s in enumerate((-1, 1)):
    G = T.GRIPS[i]
    st = C.torus(G + V((s * 0.05, -0.12, -0.06)), 0.056, 0.013, m=CREAM, seg=20, rseg=8)
    st.rotation_euler = V((0, 0, 1)).rotation_difference(V((s * 0.25, 1.0, 0.3))).to_euler()
    C.apply_xform(st)
    C.set_parent(st, body)
# chest badge (left) and a big cream star crest across the back: reads from the chase camera
bp, bn = T.on_front(torso, -0.08, 0.3, 0.004)
bd = T.badge(torso, bp, bn, 0.034, CREAM, "ChestBadge", ring_m=DARK)
C.set_parent(bd, body)
star = []
for k in range(10):
    a = math.pi / 2 + k * math.pi / 5
    rr = 0.105 if k % 2 == 0 else 0.048
    star.append((math.cos(a) * rr, math.sin(a) * rr))
crest = C.extrude_poly(star, 0.02, m=CREAM, name="BackStar")
crest.rotation_euler = (math.radians(90), 0, 0)
crest.location = V((0, -0.16, 0.25))
C.apply_xform(crest)
C.soften_hard(crest, 0.006, segments=2)
T.conform_pad(crest, torso, axis=V((0, -1, 0)), lift=0.002, keep=0.35)
C.set_parent(crest, body)

# tail: from the lower back, out over the seat side and up into a curl (Wob)
TB = V((0.05, -0.15, 0.1))
tail = T.tube_r([TB, TB + V((0.1, -0.1, 0.0)), TB + V((0.25, -0.16, 0.1)), TB + V((0.32, -0.16, 0.3)),
                 TB + V((0.31, -0.12, 0.5)), TB + V((0.23, -0.1, 0.58))], [0.042, 0.045, 0.045, 0.043, 0.04, 0.034],
                sides=14, sub=4, m=FUR)
tip = T.tube_r([TB + V((0.3, -0.12, 0.52)), TB + V((0.23, -0.1, 0.58)), TB + V((0.18, -0.1, 0.55))],
               [0.044, 0.037, 0.028], sides=14, sub=3, m=WHITE)
wt = C.join([tail, tip], "Wob_Tail")
C.pivot_to(wt, TB)
C.set_parent(wt, body)

# ------------------------------------------------------------------ head
PIV = V((0, 0.015, tz + 0.04))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.035, tz + 0.235))
hp = [C.sphere(HC, 1.0, (0.265, 0.235, 0.232), seg=40, rings=20),
      C.sphere(HC + V((0, -0.02, 0.06)), 1.0, (0.22, 0.2, 0.17), seg=24, rings=12)]
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.17, 0.04, -0.075)), 1.0, (0.135, 0.12, 0.115), seg=20, rings=10))   # cheek fluff
    hp.append(C.sphere(HC + V((0, 0.03, -0.12)), 1.0, (0.17, 0.15, 0.1), seg=20, rings=10)) if s > 0 else None   # jaw
    hp.append(T.spike(HC + V((s * 0.22, 0.02, -0.09)), HC + V((s * 0.355, 0.0, -0.15)), 0.065, seg=12))   # cheek tuft
face = T.sculpt2(hp, "Face", FUR, target_tris=2600, smooth=8)
HP.append(face)
# white muzzle: two puffy whisker pads and a chin, fused, pressed onto the face
mz = [C.sphere(HC + V((s * 0.05, 0.18, -0.085)), 1.0, (0.068, 0.055, 0.052), seg=20, rings=10) for s in (-1, 1)]
mz.append(C.sphere(HC + V((0, 0.16, -0.13)), 1.0, (0.06, 0.05, 0.04), seg=16, rings=8))
mz.append(C.sphere(HC + V((0, 0.17, -0.02)), 1.0, (0.035, 0.05, 0.06), seg=16, rings=8))   # bridge stripe
muz = T.sculpt2(mz, "Muzzle", WHITE, target_tris=900, smooth=6)
HP.append(muz)
# nose: soft rounded triangle
np_, nn = T.on_front(muz, 0, HC.z - 0.04, 0.0)
nose = C.sphere(np_ + V((0, 0.005, 0)), 1.0, (0.03, 0.02, 0.02), m=PINK, name="Nose", seg=16, rings=8)
HP.append(nose)

# ears: tall soft cones leaning out, pink inner pads, a gold hoop in the left one
for s in (-1, 1):
    eb, en = T.on_dir(face, HC, (s * 0.6, -0.05, 0.8), -0.04)
    tipp = eb + V((s * 0.1, -0.01, 0.23))
    ear = T.spike(eb, tipp, 0.115, seg=16, belly=0.3, power=1.05)
    T.flatten(ear, (0, 1, 0), 0.45, eb)
    inner = T.spike(eb + V((0, 0.025, 0.03)), tipp + V((-s * 0.015, 0.025, -0.05)), 0.072, seg=12, belly=0.25)
    T.flatten(inner, (0, 1, 0), 0.35, eb + V((0, 0.035, 0)))
    C.set_mat(ear, FUR)
    C.set_mat(inner, PINK)
    HP += [ear, inner]
    if s < 0:
        ring = C.torus(eb + V((-0.05, 0.0, 0.03)), 0.022, 0.0045, rot=(0, math.radians(90), 0), m=GOLD, seg=20, rseg=8,
                       name="Hoop")
        HP.append(ring)

# backwards snapback between the ears: ink crown, tangerine brim pointing back
cc = HC + V((0, -0.05, 0.085))
crown = T.cap_dome(face, cc, 0.215, JACKET, "CapCrown", tilt=0.35, cut=0.0, scale=(1.06, 1.05, 0.95))
HP.append(crown)
HP.append(T.brim(cc + V((0, -0.17, -0.07)), (0, -1, 0), 0.21, 0.15, 0.022, DARK, "CapBrim", droop=0.45))
HP.append(C.sphere(T.on_dir(crown, cc, (0, -0.25, 1), 0.0)[0], 0.022, (1, 1, 0.6), m=DARK, name="CapButton", seg=12, rings=6))
# eyes: big, green, half-lidded cocky look; one brow up
EZ = HC.z + 0.02
HP += T.place_eyes(face, 0.1, EZ, 0.068, "6fcf4a", sink=0.45, toe=0.5, squash=(0.85, 0.5, 1.12), lid_m=DARK,
                   lid_drop=0.3, lid_angle=0.0)
HP.append(T.brow(face, "Brow_L", -0.045, EZ + 0.07, -0.15, EZ + 0.092, 0.015, DARK, arch=0.01))
HP.append(T.brow(face, "Brow_R", 0.045, EZ + 0.1, 0.15, EZ + 0.13, 0.015, DARK, arch=0.02))
# lopsided grin: higher on his left (viewer right) with a little fang
mz_ = HC.z - 0.1
HP.append(T.mouth_shape(muz, "Mouth", [(-0.045, mz_ + 0.006), (-0.022, mz_ - 0.006), (0.0, mz_ - 0.008), (0.026, mz_ - 0.002),
                                        (0.05, mz_ + 0.018)], MOUTH, r=0.005,
                        open_pts=[(-0.012, mz_ - 0.006), (0.036, mz_ - 0.002), (0.014, mz_ - 0.032)], m_in=MOUTH,
                        m_tongue=PINK, m_teeth=None, inset=0.014))
fang = T.spike(T.on_front(muz, 0.028, mz_ - 0.004, -0.004)[0], T.on_front(muz, 0.026, mz_ - 0.03, 0.002)[0], 0.009,
               m=TEETH, name="Fang", seg=8)
HP.append(fang)
for s in (-1, 1):   # whisker dots
    for k, (dx, dz) in enumerate(((0.06, -0.06), (0.075, -0.085), (0.05, -0.09))):
        p, _ = T.on_front(muz, s * dx, HC.z + dz, 0.0)
        HP.append(C.sphere(p, 0.0055, m=DARK, seg=8, rings=4))

T.finish([(face, 1900), (muz, 600), (torso, 900), (B["legs"], 600), (B["pelvis"], 360)], HP, head, OUT,
         exclude=("BackStar",))
