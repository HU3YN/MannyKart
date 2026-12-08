"""Kiki (songbird, pink): tiny round body, huge round head, a fan of five swept-back crest feathers
(Wob_Crest), tail fan (Wob_Tail), small soft beak, big simple dark eyes with light lashes, soft blush,
cream bib and ruff.

Run: python3 tools/blender/racer_kiki.py  ->  assets/models/racers/kiki.glb
Uses the modelling kit in racer_bolt.py (import only; it does not rebuild Bolt).
"""
import sys
import math
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import common as C
import racer_bolt as K
from mathutils import Vector

PINK = "ff97c0"
HOT = "ff3d8b"
CREAM = "fff1f4"
BEAK = "ffa22b"


def feather(base, pts_rel, radii, m, flat=0.34, side=(0, 1, 0), name="feather"):
    pts = [Vector(base) + Vector(p) for p in pts_rel]
    return K.sweep(pts, radii, sides=14, flat=flat, side_hint=side, smooth=4, m=m, name=name, soft=True)


def build_kiki(out_path):
    C.reset()
    m_pink = C.skin("kiki", PINK, 0.72)
    m_cream = C.skin("kiki_cream", CREAM, 0.78)
    m_hot = C.skin("kiki_hot", HOT, 0.65)
    m_beak = C.plastic("beak", BEAK, 0.35)
    m_glove = C.fabric("kiki_glove", HOT, 0.7)
    m_sole = C.plastic("sole", "fbf7ff", 0.45)
    m_lash = C.mat("mouth_kiki", "6a2a4a", 0.5)        # soft plum lashes (lighter than black)

    root = C.node("Racer", (0, 0, 0))

    # ---------------- tiny round body, a touch forward on the seat
    S = []
    S.append(K.ell((0, 0.04, 0.15), (0.165, 0.15, 0.15)))          # round little belly-seat
    S.append(K.ell((0, 0.06, 0.28), (0.13, 0.115, 0.12)))          # chest
    S.append(C.capsule((0, 0.05, 0.3), (0, 0.04, 0.46), 0.075, 0.06))  # neck under the ruff
    for s in (-1, 1):
        g, t, out, nd = K.rim_frame(s)
        wrist = g + nd * 0.075 * 1.1 + out * 0.018 - t * 0.018
        sh = Vector((s * 0.125, 0.06, 0.32))
        el = Vector((s * 0.2, 0.22, 0.25))
        S.append(K.sweep([sh, el, wrist], [0.048, 0.038, 0.034], sides=14, smooth=4))
        S.append(K.ell((s * 0.125, 0.06, 0.32), (0.055, 0.05, 0.05)))  # little shoulder pads of fluff
        # fluffy thighs
        S.append(K.sweep([(s * 0.07, 0.08, 0.07), (s * 0.1, 0.27, 0.13)], [0.072, 0.052], sides=14, smooth=1))
    body = C.sculpt_fine(S, "Body", m_pink, voxel=0.005, target_tris=1600, relax_iters=12, relax_factor=1.0)
    C.drop_islands(body)
    C.set_parent(body, root)
    tb = K.bvh(body)
    # cream bib on the belly
    p, n = K.hit(tb, (0, 0.05, 0.25), (0, 1, 0.15))
    bib = K.ell_dir(p - n * 0.034, n, (0.1, 0.115, 0.05), up_hint=(0, 0, 1), m=m_cream, seg=20, rings=10)
    bib.name = "Bib"
    C.set_parent(bib, root)
    # fluffy cream neck ruff: lobes fused into one collar
    R = []
    for kk in range(11):
        a = 2 * math.pi * kk / 11
        R.append(K.ell((math.sin(a) * 0.1, 0.045 + math.cos(a) * 0.09, 0.42 - 0.012 * math.cos(a)),
                       (0.058, 0.058, 0.045), rot=(0, 0, -a)))
    ruff = C.sculpt(R, "Ruff", m_cream, voxel=0.005, smooth=3, target_tris=650)
    C.set_parent(ruff, root)

    # ---------------- legs, gloves, shoes
    for s, side in ((-1, "L"), (1, "R")):
        shin = K.sweep([(s * 0.1, 0.27, 0.13), (s * 0.115, 0.44, 0.11), (s * 0.13, 0.58, 0.085)], [0.026, 0.022, 0.022],
                       sides=10, smooth=2, m=m_beak, name="Shin_" + side)
        C.set_parent(shin, root)
        gl, wr = K.glove("Glove_" + side, s, m_glove, k=1.1, cuff_m=None)
        C.set_parent(gl, root)
        # feather cuff: three little hot-pink feathers flaring back from the wrist
        d = (wr - (Vector((s * 0.2, 0.22, 0.25)))).normalized() * -1
        fl = []
        for j in range(3):
            a = (j - 1) * 0.6
            side_v = Vector((s, 0, 0)) * math.cos(a) + Vector((0, 0, 1)) * math.sin(a)
            b0 = wr + d * 0.0
            fl.append(K.sweep([b0, b0 + d * 0.04 + side_v * 0.025, b0 + d * 0.085 + side_v * 0.045],
                              [0.026, 0.024, 0.0], sides=12, flat=0.4, side_hint=side_v.cross(d), smooth=3, soft=True))
        fl.append(K.sweep([wr - d * 0.01, wr + d * 0.03], [0.04, 0.043], sides=16, smooth=1))
        cuff = C.sculpt(fl, "Cuff_" + side, m_hot, voxel=0.0035, smooth=2, target_tris=260)
        C.set_parent(cuff, root)
        sh = K.shoe("Shoe_" + side, s, m_glove, m_sole, x=0.14, y0=0.53, y1=0.77, w=0.078, h=0.1)
        C.set_parent(sh, root)

    # ---------------- tail fan (Wob_Tail): rises behind the seat
    tail_root = Vector((0, -0.14, 0.2))
    TF = []
    for kk in range(5):
        a = (kk - 2) * 0.36
        L = 0.4 - abs(kk - 2) * 0.04
        dirv = Vector((math.sin(a) * 1.1, -0.42, math.cos(a)))
        dirv.normalize()
        back = Vector((0, -1, 0))
        pts = [tail_root, tail_root + dirv * L * 0.35, tail_root + dirv * L * 0.75 + back * 0.03, tail_root + dirv * L + back * 0.07]
        TF.append(K.sweep(pts, [0.032, 0.062, 0.055, 0.0], sides=14, flat=0.35, side_hint=(0, 1, 0.4), smooth=3,
                          m=(m_hot if kk % 2 == 0 else m_pink), soft=True))
    tail = C.join(TF, "Wob_Tail")
    C.pivot_to(tail, tail_root)
    C.set_parent(tail, root)

    # ---------------- huge round head
    head = C.node("Head", (0, 0.04, 0.43), root)
    Hc = Vector((0, 0.02, 0.715))
    H = []
    H.append(K.ell(Hc, (0.3, 0.275, 0.285)))                                    # the big round head
    H.append(K.ell(Hc + Vector((0, -0.04, 0.05)), (0.27, 0.24, 0.25)))          # fuller crown at the back
    for s in (-1, 1):
        H.append(K.ell(Hc + Vector((s * 0.14, 0.09, -0.12)), (0.16, 0.15, 0.14)))  # chubby cheeks
    H.append(K.ell(Hc + Vector((0, 0.02, -0.2)), (0.17, 0.16, 0.09)))           # soft jowl into the ruff
    hd = C.sculpt(H, "HeadMesh", m_pink, voxel=0.006, smooth=3, target_tris=3100)
    C.lighten(hd, 4000)
    C.set_parent(hd, head)
    th = K.bvh(hd)

    # beak: small, soft and rounded (two soft pebbles), closed in a little smile
    bp, bn = K.hit(th, Hc + Vector((0, 0, -0.075)), (0, 1, -0.22))
    up = Vector((0, 0, 1))
    upper = K.ell_dir(bp + bn * 0.018 + up * 0.004, bn, (0.046, 0.03, 0.04), up_hint=(0, 0, 1), m=m_beak,
                      seg=20, rings=10)
    tipb = K.ell_dir(bp + bn * 0.044 - up * 0.006, bn, (0.026, 0.02, 0.022), up_hint=(0, 0, 1), m=m_beak,
                     seg=16, rings=8)
    lower = K.ell_dir(bp + bn * 0.008 - up * 0.04, bn, (0.032, 0.016, 0.026), up_hint=(0, 0, 1), m=m_beak,
                      seg=16, rings=8)
    beak = C.sculpt([upper, tipb, lower], "Beak", m_beak, voxel=0.0028, smooth=3, target_tris=600)
    C.set_parent(beak, head)

    # soft blush cheeks
    for s in (-1, 1):
        K.blush(th, Hc, s, (s * 0.19, 0.05, -0.1), (s * 0.6, 1, -0.25), (0.055, 0.036, 0.01), m_hot, parent=head)

    # big simple dark eyes, low and wide apart, with two light little lashes at the outer corner
    for s, nm in ((-1, "Eye_L"), (1, "Eye_R")):
        p, n = K.hit(th, Hc + Vector((s * 0.115, 0, -0.005)), (s * 0.3, 1, 0.0))
        look = (n * 0.6 + Vector((0, 1.0, 0.0))).normalized()
        r = 0.098
        ec = p - n * r * 0.2
        K.cute_eye(nm, ec, r, look, squash=(0.74, 0.5, 1.04), dark_k=0.93, side=1, parent=head)
        a_, c_ = r * 0.74, r * 1.04
        LS = []
        for j, ang in enumerate((28, 52)):
            ang = math.radians(ang)
            rim, rn = K.hit(th, ec + Vector((s * math.cos(ang) * a_ * 1.02, 0, math.sin(ang) * c_ * 1.02)),
                            (s * 0.5, 1, 0.2))
            o = Vector((s * math.cos(ang), -0.15, math.sin(ang) + 0.2)).normalized()
            Lh = 0.034 - j * 0.004
            LS.append(K.sweep([rim - o * 0.006, rim + o * Lh * 0.6 + rn * 0.004, rim + o * Lh + Vector((0, -0.006, 0.008))],
                              [0.0065, 0.005, 0.0], sides=8, smooth=3))
        lash = C.join(LS, "Lashes_" + ("L" if s < 0 else "R"))
        C.set_mat(lash, m_lash)
        C.set_parent(lash, head)
    # thin, soft, raised hot-pink brows
    for s, nm in ((-1, "Brow_L"), (1, "Brow_R")):
        K.soft_brow(th, nm, Hc, s, 0.075, 0.165, 0.175, 0.152, 0.011, m_hot, arch=0.016, parent=head)

    # side cheek tufts: three little swept-back feathers each side (silhouette from behind)
    TT = []
    for s in (-1, 1):
        tp, tn = K.hit(th, Hc + Vector((s * 0.2, -0.02, -0.05)), (s * 1, -0.2, -0.1))
        for j in range(2):
            d = Vector((s * 0.7, -0.7, 0.22 - j * 0.34)).normalized()
            b0 = tp - tn * 0.035 + Vector((0, 0, 0.025 - j * 0.05))
            TT.append(K.sweep([b0, b0 + d * 0.07, b0 + d * 0.13 + Vector((0, -0.025, 0.015))], [0.038, 0.032, 0.0],
                              sides=12, flat=0.5, side_hint=(0, 0, 1), smooth=3, soft=True))
    tufts = C.join(TT, "CheekTufts")
    C.set_mat(tufts, m_pink)
    C.set_parent(tufts, head)

    # ---------------- crest: a fan of five swept-back feathers (Wob_Crest)
    cp, cn = K.hit(th, Hc, (0, 0.05, 1))
    croot = cp - cn * 0.035
    CF = []
    for kk in range(5):
        a = (kk - 2) * 0.42
        L = 0.5 - abs(kk - 2) * 0.065
        dirv = Vector((math.sin(a) * 1.1, -0.22, math.cos(a))).normalized()
        back = Vector((0, -1, 0))
        base = croot + Vector(((kk - 2) * 0.03, -abs(kk - 2) * 0.025, -abs(kk - 2) * 0.012))
        pts = [base, base + dirv * L * 0.32 + back * 0.02, base + dirv * L * 0.64 + back * 0.09,
               base + dirv * L * 0.86 + back * 0.2, base + dirv * L * 0.9 + back * 0.32 - Vector((0, 0, 0.02))]
        CF.append(K.sweep(pts, [0.032, 0.054, 0.05, 0.032, 0.0], sides=14, flat=0.45,
                          side_hint=(0, 1, 0.6), smooth=3,
                          m=(m_hot if kk % 2 == 0 else m_pink), soft=True))
    # soft round cushion the feathers spring from (no raw feather roots stabbing into the head)
    CF.append(K.ell_dir(cp + cn * 0.004, cn, (0.062, 0.05, 0.03), up_hint=(0, 1, 0), m=m_hot, seg=24, rings=12))
    crest = C.join(CF, "Wob_Crest")
    C.pivot_to(crest, croot)
    C.set_parent(crest, head)

    K.debug_wheel(root)
    C.smooth_all()
    K.report(out_path)
    return C.export_glb(out_path)


if __name__ == "__main__":
    build_kiki(K.ROOT + "/assets/models/racers/kiki.glb")
