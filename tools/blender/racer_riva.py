"""Riva: axolotl from Sunset Lagoon, light weight. Smooth coral-pink skin, a wide soft head with a huge open
grin, big dark glossy eyes, round white sunglasses pushed up on top, three magenta gill fronds on each side of
the head (Wob_GillL / Wob_GillR), a sunshine-yellow windbreaker with teal zip and white chest stripes, and a
little finned tail over the seat side (Wob_Tail).
Run: python3 tools/blender/racer_riva.py  ->  assets/models/racers/riva.glb"""
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import bpy
from mathutils import Vector as V, Matrix
import common as C
import toykit as T

C.reset()
OUT = "/home/user/kart-racer/assets/models/racers/riva.glb"

SKIN = C.skin("coral", "ff9fb6", 0.6)
GILL = C.skin("magenta", "e8457f", 0.62)
JACKET = C.fabric("sunshine", "ffcf2e", 0.75)
TEAL = C.fabric("teal", "18a9a0", 0.8)
WHITE = C.plastic("white", "f8f6f0", 0.4)
FRAME = C.plastic("frame", "18a9a0", 0.35)
LENS = C.plastic("glass_teal", "2fc6c0", 0.06)
MOUTH = C.mat("mouth_in", "5a1430", 0.5)
TONGUE = C.skin("tongue", "ff5f7e", 0.6)
DARK = C.fabric("plum", "3a1a3a", 0.85)

root = C.node("Racer", (0, 0, 0))
M = dict(jacket=JACKET, pants=TEAL, glove=WHITE, cuff=TEAL, boot=TEAL, sole=WHITE, skin=SKIN)
B = T.seated_body(root, M, w=0.92, h=0.95, d=0.85, belly=0.3, arm_r=0.047, leg_r=0.06, boot_k=1.05, glove_k=1.0,
                  top=0.45)
body, torso, tz = B["body"], B["torso"], B["top_z"]
col = T.collar(tz - 0.02, 0.095, TEAL, "Collar", h=0.06, flare=1.15)
C.set_parent(col, body)
zp = T.surface_line(torso, [(0.0, 0.08), (0.0, 0.2), (0.0, 0.33)], 0.012, TEAL, "Zip", lift=0.001)
C.set_parent(zp, body)
for i, s in enumerate((-1, 1)):
    st = T.surface_line(torso, [(s * 0.05, 0.36), (s * 0.1, 0.3), (s * 0.13, 0.22)], 0.014, WHITE, "Stripe%d" % i,
                        lift=0.001)
    C.set_parent(st, body)
# white chevron across the back of the jacket
chev = T.surface_line(torso, [(-0.11, 0.36), (0.0, 0.26), (0.11, 0.36)], 0.022, WHITE, "BackChevron", lift=0.001,
                      face="back")
C.set_parent(chev, body)

# finned tail over the seat side
TB = V((0.06, -0.14, 0.08))
tp = [TB, TB + V((0.1, -0.1, 0.02)), TB + V((0.2, -0.14, 0.14)), TB + V((0.24, -0.12, 0.3))]
tl = T.tube_r(tp, [0.05, 0.045, 0.032, 0.01], sides=14, sub=4, m=SKIN)
fin = T.tube_r([p + V((0.0, -0.03, 0.03)) for p in tp[1:]], [0.045, 0.05, 0.02], sides=12, sub=3, m=GILL, flat=0.18,
               up=V((0, 1, 0)))
tail = C.join([tl, fin], "Wob_Tail")
C.pivot_to(tail, TB)
C.set_parent(tail, body)

# ------------------------------------------------------------------ head: wide and soft
PIV = V((0, 0.015, tz + 0.04))
head = C.node("Head", PIV, root)
HP = []
HC = V((0, 0.04, tz + 0.235))
hp = [C.sphere(HC, 1.0, (0.29, 0.24, 0.225), seg=40, rings=20)]
for s in (-1, 1):
    hp.append(C.sphere(HC + V((s * 0.15, 0.06, -0.07)), 1.0, (0.14, 0.13, 0.12), seg=20, rings=10))
hp.append(C.sphere(HC + V((0, 0.09, -0.08)), 1.0, (0.2, 0.15, 0.12), seg=20, rings=10))   # broad lower face
face = T.sculpt2(hp, "Face", SKIN, target_tris=2600, smooth=8)
HP.append(face)

EZ = HC.z + 0.03
HP += T.place_eyes(face, 0.135, EZ, 0.068, "3a1d4a", sink=0.45, toe=0.7, squash=(0.9, 0.52, 1.05), iris_k=0.82,
                   pupil_k=0.5, lid_m=SKIN, lid_drop=0.35, lid_angle=-0.06)
HP.append(T.brow(face, "Brow_L", -0.09, EZ + 0.095, -0.18, EZ + 0.085, 0.011, GILL, arch=0.018))
HP.append(T.brow(face, "Brow_R", 0.09, EZ + 0.095, 0.18, EZ + 0.085, 0.011, GILL, arch=0.018))
# huge happy grin
mz_ = HC.z - 0.075
mpts = [(-0.12, mz_ + 0.025), (-0.08, mz_ - 0.01), (-0.03, mz_ - 0.022), (0.03, mz_ - 0.022), (0.08, mz_ - 0.01),
        (0.12, mz_ + 0.025)]
HP.append(T.mouth_shape(face, "Mouth", mpts, MOUTH, r=0.0055,
                        open_pts=[(-0.07, mz_ - 0.012), (0.07, mz_ - 0.012), (0.0, mz_ - 0.07)], m_in=MOUTH,
                        m_tongue=TONGUE, inset=0.016))
for s in (-1, 1):
    bp, _ = T.on_front(face, s * 0.2, HC.z - 0.06, 0.002)
    HP.append(C.sphere(bp, 1.0, (0.03, 0.01, 0.018), m=GILL, name="Cheek", seg=14, rings=7))

# round white sunglasses pushed up on the head
for s in (-1, 1):
    gp, gn = T.on_dir(face, HC, (s * 0.34, 0.55, 0.76), 0.014)
    HP.append(C.torus(gp, 0.06, 0.014, m=FRAME, name="ShadeRim", seg=28, rseg=8,
                      rot=V((0, 0, 1)).rotation_difference(gn).to_euler()))
    HP.append(C.puck(gp, gn, 0.056, 0.01, m=LENS, seg=20, fillet=0.5, name="ShadeLens"))
bl, _ = T.on_dir(face, HC, (-0.1, 0.55, 0.83), 0.026)
br, _ = T.on_dir(face, HC, (0.1, 0.55, 0.83), 0.026)
HP.append(T.sausage([bl, (bl + br) / 2 + V((0, 0.0, 0.012)), br], 0.011, m=FRAME, name="ShadeBridge"))

# gills: three feathery fronds per side sweeping up and back (one Wob per side)
for nm, s in (("Wob_GillL", -1), ("Wob_GillR", 1)):
    G0, _ = T.on_dir(face, HC, (s * 1.0, -0.35, 0.15), -0.02)
    parts = []
    for k, (up, out, back, L) in enumerate(((0.75, 0.55, 0.2, 0.17), (0.25, 0.9, 0.25, 0.2), (-0.25, 0.85, 0.35, 0.16))):
        d = V((s * out, -back, up)).normalized()
        b0 = G0 + V((0, -0.01 * k, 0.04 - 0.045 * k))
        pts = [b0, b0 + d * L * 0.5 + V((0, -0.02, 0.015)), b0 + d * L + V((0, -0.05, 0.03))]
        parts.append(T.tube_r(pts, [0.03, 0.028, 0.018], sides=12, sub=4, m=GILL))
        P = T.catmull(pts, 4)
        for i in range(2, len(P) - 1, 2):
            tg = (P[i + 1] - P[i - 1]).normalized()
            side = tg.cross(V((0, 1, 0.2))).normalized()
            for sd in (-1, 1):
                L = 0.03 + 0.008 * math.sin(math.pi * i / (len(P) - 1))
                parts.append(T.tube_r([P[i], P[i] + side * sd * L * 0.6 + tg * 0.012, P[i] + side * sd * L + tg * 0.03],
                                      [0.011, 0.01, 0.007], sides=6, sub=2, caps=2, m=GILL))
    g = C.join(parts, nm)
    C.pivot_to(g, G0)
    HP.append(g)

T.finish([(face, 2000), (torso, 760), (B["legs"], 520), (B["pelvis"], 340)], HP, head, OUT)
