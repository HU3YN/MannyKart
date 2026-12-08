"""Ozzy (gentle ram-horned big friend, blue): big soft round body, big round head, cream ram
horns curling back and down round the ears, fluffy cream collar, caramel satchel strap,
big friendly amber-ringed eyes, soft raised brows, a small happy smile and a button nose.

Run: python3 tools/blender/racer_ozzy.py  ->  assets/models/racers/ozzy.glb
Uses the modelling kit in racer_bolt.py (import only; it does not rebuild Bolt).
"""
import sys
import math
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import common as C
import racer_bolt as K
from mathutils import Vector

BLUE = "5ab0ff"
LIGHT = "a9d6ff"
SHAG = "1c3d6e"
IVORY = "f3dcae"
FUR = "f1faee"
LEATHER = "a0643c"

GK = 1.45   # glove scale: big fists


def ram_horn(side, C0, turns=0.84, r0=0.09, r1=0.018, R0=0.16, R1=0.085, phi0=-0.75, xin=-0.1, xout=0.11,
             beta=0.5, yaw=0.12, n=52, ripple=0.11):
    """Ram horn: a tightening spiral that starts on the crown, sweeps up, curls back, down behind the ear
    and forward to a point beside the cheek, drifting outward as it turns. The spiral plane is rolled
    (beta) so the lower curl bulges out past the cheek, and yawed slightly; growth ridges are a radius ripple."""
    pts, rr = [], []
    phi1 = phi0 + turns * 2 * math.pi
    F = Vector((side * math.sin(yaw), math.cos(yaw), 0.0))
    U = Vector((-side * math.sin(beta), 0.0, math.cos(beta)))
    for i in range(n + 1):
        u = i / n
        phi = phi0 + (phi1 - phi0) * u
        R = R0 + (R1 - R0) * u ** 0.85
        x = xin + (xout - xin) * min(1.0, u * 1.5)
        p = Vector(C0) + Vector((side * x, 0, 0)) - F * (R * math.sin(phi)) + U * (R * math.cos(phi))
        pts.append(p)
        rad = r0 + (r1 - r0) * u ** 1.05
        if 0.06 < u < 0.88:
            rad *= 1.0 + ripple * math.sin(u * math.pi * 9.0) ** 2
        rr.append(rad)
    rr[-1] = 0.0
    return K.sweep(pts, rr, sides=14, smooth=1, side_hint=(1, 0, 0), name="horn")


def build_ozzy(out_path):
    C.reset()
    m_blue = C.skin("ozzy", BLUE, 0.72)
    m_light = C.skin("ozzy_light", LIGHT, 0.74)
    m_shag = C.mat("hair_ozzy", SHAG, 0.8, sheen=0.4)
    m_horn = C.skin("cream", IVORY, 0.7)          # horns, fluffy collar and buckle share one soft cream
    m_fur = m_horn
    m_leather = C.plastic("leather", LEATHER, 0.6)
    m_chrome = m_horn
    m_tongue = C.skin("tongue", "ff8a9a", 0.65)   # tongue and cheek blush
    m_mouth = m_shag

    root = C.node("Racer", (0, 0, 0))

    # ---------------- body: big soft round barrel body, gentle shoulders, thick arms
    S = []
    S.append(K.ell((0, 0.03, 0.13), (0.25, 0.21, 0.14)))             # heavy seat
    S.append(K.ell((0, 0.06, 0.33), (0.3, 0.23, 0.24)))              # barrel chest
    S.append(K.ell((0, -0.02, 0.46), (0.28, 0.19, 0.14)))            # soft rounded upper back
    S.append(K.ell((0, 0.06, 0.5), (0.2, 0.16, 0.12)))               # neck under the fluffy collar
    for s in (-1, 1):
        S.append(K.ell((s * 0.31, 0.02, 0.46), (0.13, 0.13, 0.12)))  # round, gentle shoulders
        g, t, out, nd = K.rim_frame(s)
        wrist = g + nd * 0.075 * GK + out * 0.018 * GK - t * 0.018 * GK
        sh = Vector((s * 0.34, 0.03, 0.44))
        el = Vector((s * 0.4, 0.2, 0.31))
        S.append(K.sweep([sh, el, wrist], [0.112, 0.094, 0.082], sides=18, smooth=4))
        S.append(K.ell((el + wrist) / 2 + Vector((s * 0.015, 0, 0.01)), (0.1, 0.13, 0.1)))  # forearm swell
        hip = Vector((s * 0.13, 0.08, 0.1))
        kn = Vector((s * 0.18, 0.36, 0.22))
        an = Vector((s * 0.18, 0.57, 0.11))
        S.append(K.sweep([hip, kn, an], [0.125, 0.1, 0.075], sides=16, smooth=4))
    body = C.sculpt_fine(S, "Body", m_blue, voxel=0.006, target_tris=1700, relax_iters=14, relax_factor=1.0)
    C.drop_islands(body)
    C.set_parent(body, root)
    tb = K.bvh(body)

    # lighter belly plate
    p, n = K.hit(tb, (0, 0.06, 0.3), (0, 1, 0.05))
    belly = K.ell_dir(p - n * 0.05, n, (0.2, 0.18, 0.065), up_hint=(0, 0, 1), m=m_light, seg=20, rings=10)
    belly.name = "Belly"
    C.set_parent(belly, root)

    # leather harness strap over the chest, chrome buckle
    a0 = Vector((-0.3, 0.0, 0.6))
    a1 = Vector((0.24, 0.1, 0.12))
    SP = []
    for i in range(9):
        u = i / 8
        q = a0.lerp(a1, u)
        hp, hn = K.hit(tb, Vector((q.x * 0.6, 0.02, q.z)), (q.x * 0.9, 1, 0.12 * (1 - u)))
        SP.append(hp + hn * 0.022)
    strap = K.sweep(SP, [0.045] * 9, sides=14, flat=0.3, side_hint=(0, 1, 0.1), smooth=3, m=m_leather, name="Strap",
                    soft=True)
    C.set_parent(strap, root)
    # the strap carries on over the back (a cue from the chase camera)
    SB = []
    for i in range(9):
        u = i / 8
        q = a0.lerp(Vector((0.26, -0.05, 0.14)), u)
        hp, hn = K.hit(tb, Vector((q.x * 0.6, 0.0, q.z)), (q.x * 0.9, -1, 0.12 * (1 - u)))
        SB.append(hp + hn * 0.022)
    SB = [SP[0]] + SB[1:]
    strap2 = K.sweep(SB, [0.045] * 9, sides=14, flat=0.3, side_hint=(0, -1, 0.1), smooth=3, m=m_leather,
                     name="StrapBack", soft=True)
    C.set_parent(strap2, root)
    bp_ = SP[4]
    bt = (SP[5] - SP[3]).normalized()
    _bp, bn_ = K.hit(tb, Vector((bp_.x * 0.6, 0.02, bp_.z)), (bp_.x * 0.9, 1, 0.06))
    buckle = K.rbox((0.075, 0.09, 0.024), 0.0105, m=m_chrome)
    K.place(buckle, bp_ + bn_ * 0.018, bn_, bt)
    buckle.name = "Buckle"
    C.set_parent(buckle, root)

    # fluffy collar: a ring of soft round puffs round the neck and over the shoulders
    F = []
    for kk in range(16):
        a = -math.pi + 2 * math.pi * kk / 16
        c = Vector((math.sin(a) * 0.26, 0.07 + math.cos(a) * 0.2, 0.585 - 0.03 * math.cos(a)))
        o = Vector((math.sin(a) * 1.0, math.cos(a) * 0.8, -0.45)).normalized()
        L = 0.06 + 0.02 * (kk % 2)
        F.append(K.sweep([c - o * 0.02, c + o * L * 0.5, c + o * L + Vector((0, 0, -0.01))], [0.065, 0.058, 0.035],
                         sides=10, smooth=2))
        F.append(K.ell(c, (0.07, 0.07, 0.06)))
    fur = C.sculpt(F, "FurCollar", m_fur, voxel=0.005, smooth=4, smooth_factor=0.45, target_tris=800)   # even grid, soft puffs
    C.set_parent(fur, root)

    # ---------------- gloves (big leather fists, fur cuffs) and boots
    for s, side in ((-1, "L"), (1, "R")):
        gl, _w = K.glove("Glove_" + side, s, m_leather, k=GK, cuff_m=m_fur, cuff_r=0.06, tris=560)
        C.set_parent(gl, root)
        bo = K.shoe("Boot_" + side, s, m_leather, m_leather, x=0.18, y0=0.5, y1=0.79, w=0.1, h=0.14)
        C.set_parent(bo, root)

    # ---------------- head: big, round and soft, sitting on top of the fluffy collar
    head = C.node("Head", (0, 0.08, 0.62), root)
    Hc = Vector((0, 0.1, 0.88))
    H = []
    H.append(K.ell(Hc, (0.3, 0.27, 0.275)))                                 # big round head, a touch wide
    H.append(K.ell(Hc + Vector((0, -0.03, 0.03)), (0.27, 0.24, 0.25)))      # fuller back of the head
    for s in (-1, 1):
        H.append(K.ell(Hc + Vector((s * 0.13, 0.08, -0.11)), (0.15, 0.15, 0.13)))  # soft chubby cheeks
    H.append(K.ell(Hc + Vector((0, 0.05, -0.13)), (0.2, 0.19, 0.13)))       # round chin
    for s in (-1, 1):
        H.append(K.ell(Hc + Vector((s * 0.285, -0.03, 0.0)), (0.05, 0.07, 0.075), rot=(0, 0, s * 0.35)))  # round ears
    hd = C.sculpt(H, "HeadMesh", m_blue, voxel=0.0058, smooth=3, target_tris=3000)
    C.lighten(hd, 3700)
    C.set_parent(hd, head)
    th = K.bvh(hd)


    # tiny button nose and a small happy smile with a little tongue
    np_, nn = K.hit(th, Hc + Vector((0, 0, -0.055)), (0, 1, -0.12))
    nose = K.ell_dir(np_ + nn * 0.006, nn, (0.026, 0.018, 0.016), up_hint=(0, 0, 1), m=m_shag, seg=18, rings=9)
    nose.name = "Nose"
    C.set_parent(nose, head)
    mouth = K.smile_decal(th, Hc, -0.1, 0.105, 0.024, 0.042, m_mouth, m_tongue, lift=0.006, tongue_k=1.25)
    C.set_parent(mouth, head)

    # big, simple, friendly eyes: warm amber ring round a big dark centre
    for s, nm in ((-1, "Eye_L"), (1, "Eye_R")):
        p, n = K.hit(th, Hc + Vector((s * 0.105, 0, 0.0)), (s * 0.3, 1, 0.02))
        look = (n * 0.6 + Vector((0, 1.0, 0.0))).normalized()
        r = 0.086
        K.cute_eye(nm, p - n * r * 0.2, r, look, squash=(0.76, 0.5, 1.02), dark_k=0.93, ring_col="e0862a",
                   pupil_k=0.7, side=1, parent=head)
    # soft, raised, gently arched brows
    for s, nm in ((-1, "Brow_L"), (1, "Brow_R")):
        K.soft_brow(th, nm, Hc, s, 0.065, 0.135, 0.165, 0.122, 0.015, m_shag, arch=0.018, parent=head)
    # soft blush
    for s in (-1, 1):
        K.blush(th, Hc, s, (s * 0.19, 0.05, -0.085), (s * 0.6, 1, -0.25), (0.05, 0.032, 0.01), m_tongue,
                parent=head)

    # fluffy tuft of shaggy hair on the crown, swept back
    LK = []
    for kk in range(3):
        cp, cn = K.hit(th, Hc, ((kk - 1) * 0.3, 0.25, 1))
        d = Vector(((kk - 1) * 0.3, -0.85, 0.55)).normalized()
        LK.append(K.sweep([cp - cn * 0.03, cp + d * 0.06 + cn * 0.03, cp + d * 0.13 + cn * 0.02],
                          [0.05, 0.042, 0.012], sides=14, flat=0.6, side_hint=cn, smooth=3, soft=True))
    locks = C.sculpt_fine(LK, "Locks", m_shag, voxel=0.003, target_tris=620, relax_iters=10, relax_factor=1.0)
    C.set_parent(locks, head)

    # ram horns curling back and down round the ears (rounder, smoother, a little smaller)
    for s, nm in ((-1, "Horn_L"), (1, "Horn_R")):
        hrn = ram_horn(s, Hc + Vector((s * 0.31, -0.04, 0.1)), turns=1.2, r0=0.075, r1=0.03, R0=0.12, R1=0.04,
                       xin=-0.06, xout=0.08, beta=0.35, yaw=0.5, ripple=0.025, n=40)
        C.set_mat(hrn, m_horn)
        hrn.name = nm
        C.set_parent(hrn, head)

    K.debug_wheel(root)
    C.smooth_all()
    K.report(out_path)
    return C.export_glb(out_path)


if __name__ == "__main__":
    build_ozzy(K.ROOT + "/assets/models/racers/ozzy.glb")
