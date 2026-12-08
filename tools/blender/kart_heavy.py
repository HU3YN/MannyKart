"""Heavy kart, two variants: the hot-rod bruiser (Brick) and the work truck (Cedar).
python3 tools/blender/kart_heavy.py -> assets/models/karts/chassis_heavy_hotrod.glb, chassis_heavy_truck.glb
Built in Godot space (see kart_lib)."""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import kart_lib as K
from kart_lib import T, TA, PI, TAU, V, bez, bez3, helix

SW = V(0, 1.05, -0.24)
WHEELS = [((-0.66, 0.31, -0.98), 0.31, 0.32), ((0.66, 0.31, -0.98), 0.31, 0.32), ((-0.68, 0.42, 0.92), 0.42, 0.44), ((0.68, 0.42, 0.92), 0.42, 0.44)]


def fender(c, r, w, a0, a1, m):
    th = 0.075
    cr = 0.032
    hw = w * 0.5
    prof = []
    corners = [((r + th - cr, -hw + cr), -PI / 2), ((r + th - cr, hw - cr), 0.0), ((r + cr, hw - cr), PI / 2), ((r + cr, -hw + cr), PI)]
    for (cc, st) in corners:
        for k in range(3):
            a = st + PI / 2 * k / 2.0
            prof.append((cc[0] + math.cos(a) * cr, cc[1] + math.sin(a) * cr))
    K.lathe(prof, T(c, (0, 0, PI / 2)), m, segs=16, a0=a0, a1=a1, closed=True, cap=True)


def base(truck):
    M = K.M()
    K.rbox((1.2, 0.1, 2.5), 0.045, T((0, 0.22, 0.0)), M["carbon"])
    # full-width tub up to the seat, then a narrower tail so the rear springs and axle show beside it
    parts = [K.rbox((1.12, 0.44, 2.1), 0.18, T((0, 0.47, -0.27)), None, taper=(0.86, 0.75)),
             K.rbox((0.76, 0.44, 0.9), 0.17, T((0, 0.47, 0.85)), None),
             K.rbox((0.98, 0.3, 1.05), 0.15, T((0, 0.72, -0.74)), None, taper=(0.85, 0.7)),
             K.rbox((0.76, 0.36, 0.72), 0.16, T((0, 0.72, 0.94)), None)]
    body = K.shell(parts, "body", M["paint"],
                   cutters=[K.sph(0.33, T((0, 0.86, 0.24), (0, 0, 0), (1.0, 0.75, 1.2)), None)],
                   voxel=0.016, target=1600)
    for s in (-1.0, 1.0):
        K.rbox((0.17, 0.17, 1.0), 0.065, T((s * 0.55, 0.3, -0.02)), M["paint2"], seg=3)
        for k in range(3):
            K.hexbolt(V(s * 0.64, 0.33, -0.34 + k * 0.3), V(s, 0, 0), 0.018)
        # rear fender stops short behind so the tyre shows from the chase camera; two stays hold it
        fender((s * 0.68, 0.42, 0.92), 0.48, 0.48, -1.75, 1.15, M["paint"])
        for z, y in ((0.7, 0.86), (1.12, 0.84)):
            K.tube([V(s * 0.36, y - 0.06, z), V(s * 0.47, y, z)], 0.022, M["dark"], sides=6)
        fender((s * 0.66, 0.31, -0.98), 0.37, 0.36, -1.6, 1.8, M["paint2"])
        # front knuckle and rear coil-over + axle carrier
        K.rbox((0.06, 0.16, 0.09), 0.024, T((s * 0.47, 0.31, -0.98)), M["dark"], seg=2)
        K.coilover(V(s * 0.385, 0.96, 1.02), V(s * 0.41, 0.46, 0.92), 0.05, 5.0)
        K.hexbolt(V(s * 0.375, 0.9, 1.1), V(0, 0, 1), 0.016)
        K.cyl(0.075, 0.075, 0.08, T((s * 0.42, 0.42, 0.92), (0, 0, PI / 2)), M["dark"], seg=14, bevel=0.016, bseg=1)
        K.tube([V(s * 0.42, 0.8, -0.32), V(s * 0.56, 0.95, -0.32)], 0.02, M["dark"], sides=8)
        K.rbox((0.16, 0.1, 0.08), 0.036, T((s * 0.6, 0.97, -0.32)), M["paint"], seg=3)
        K.rbox((0.13, 0.075, 0.02), 0.02, T((s * 0.6, 0.97, -0.28)), M["chrome"], seg=2)
        K.round_light(V(s * (0.33 if truck else 0.27), 0.66 if truck else 0.8, 1.305), 0.052, (0, 0.1, 1))
    K.decal_marker(0.555, 0.52, -0.05, 0.72)
    K.tor(0.3, 0.41, T((0, 0.69, 0.26), (0, 0, 0), (1.15, 0.7, 1.3)), M["dark"], rings=18, rs=6)
    K.rbox((0.5, 0.1, 0.42), 0.045, T((0, 0.58, 0.32)), M["seat"], seg=3)
    K.rbox((0.56, 0.14, 0.15), 0.05, T((0, 0.88, -0.26), (-0.3, 0, 0)), M["dark"], seg=2)
    for s in (-1.0, 1.0):
        K.cyl(0.04, 0.04, 0.02, T((s * 0.16, 0.92, -0.2), (PI / 2 - 0.3, 0, 0)), M["white"], seg=16, bevel=0.006, bseg=1)
    K.tube([V(0, 0.84, -0.36), SW], 0.032, M["chrome"], sides=10)
    K.shell([K.rbox((0.62, 0.5, 0.14), 0.06, T((0, 0.9, 0.58), (0.2, 0, 0)), None),
             K.sph(0.13, T((0, 1.06, 0.6), (0.2, 0, 0), (2.3, 0.8, 0.7)), None)], "seatback", M["seat"], voxel=0.008, target=380)
    K.rbox((1.3, 0.2, 0.22), 0.09, T((0, 0.3, -1.3)), M["dark"], seg=3)
    K.rbox((1.06, 0.16, 0.18), 0.07, T((0, 0.27, 1.34)), M["dark"], seg=3)
    for s in (-1.0, 1.0):
        K.rbox((0.07, 0.09, 0.16), 0.026, T((s * 0.26, 0.31, 1.24)), M["chrome"], seg=2)
        K.hexbolt(V(s * 0.26, 0.31, 1.43), V(0, 0, 1), 0.016)
        K.round_light(V(s * 0.49, 0.27, 1.432), 0.032, (0, 0, 1), M["amber"], bezel=False)
    K.plate((0, 0.8, -1.15), (-0.6, PI, 0), 0.26, 0.15, 0)
    for i in (2, 3):
        K.caliper(WHEELS[i][0], WHEELS[i][1], WHEELS[i][2])
    K.cyl(0.04, 0.04, 1.0, T((0, 0.42, 0.92), (0, 0, PI / 2)), M["steel"], seg=12, bevel=0.012, bseg=1)
    return body


def hotrod():
    K.reset()
    M = K.M()
    body = base(False)
    for s in (-1.0, 1.0):
        K.tube(bez(V(s * 0.48, 0.28, -1.32), V(s * 0.5, 0.72, -1.38), V(s * 0.38, 0.74, -1.3), 8), 0.042, M["chrome"], sides=10)
        K.headlight(V(s * 0.2, 0.62, -1.28), 0.07)
    K.tube([V(-0.38, 0.74, -1.3), V(0.38, 0.74, -1.3)], 0.042, M["chrome"], sides=10)
    K.tube([V(-0.49, 0.42, -1.35), V(0.49, 0.42, -1.35)], 0.037, M["chrome"], sides=10)
    # supercharger on the hood
    K.rbox((0.4, 0.2, 0.46), 0.055, T((0, 0.95, -0.72)), M["chrome"], seg=3)
    for k in range(3):
        K.rbox((0.44, 0.022, 0.03), 0.009, T((0, 0.9 + k * 0.04, -0.95)), M["steel"], seg=2)
    K.shell([K.rbox((0.36, 0.16, 0.34), 0.06, T((0, 1.12, -0.74)), None, taper=(0.9, 0.8)),
             K.sph(0.15, T((0, 1.15, -0.7), (0, 0, 0), (1.1, 0.6, 1.1)), None)], "scoop", M["second"], voxel=0.008, target=400)
    K.rbox((0.28, 0.1, 0.05), 0.03, T((0, 1.13, -0.915)), M["dark"], seg=3)
    for s in (-1.0, 1.0):
        K.stripe_on(body, s * 0.32 - 0.05, s * 0.32 + 0.05, -1.22, -0.3, M["second"], nz=22, nx=2)
    # big wing on swan-neck struts
    for s in (-1.0, 1.0):
        K.tube(bez(V(s * 0.3, 0.88, 1.16), V(s * 0.3, 1.02, 1.32), V(s * 0.3, 1.06, 1.12), 8), 0.036, M["dark"], sides=8)
        K.rbox((0.05, 0.3, 0.5), 0.022, T((s * 0.78, 1.02, 1.12)), M["paint2"], seg=3)
        K.prism(K.poly_flame(0.38), 0.07, T((s * 0.78, 1.02, 1.12), (0, PI * 0.5 * s, 0), (s, 1, 1)), M["gold"], bevel=0.012)
    K.rbox((1.56, 0.07, 0.42), 0.032, T((0, 1.07, 1.12), (0.12, 0, 0)), M["paint"], seg=3)
    K.rbox((1.56, 0.03, 0.08), 0.012, T((0, 1.11, 1.3), (0.12, 0, 0)), M["second"], seg=2)
    # raised engine cover: rolls over the top of the tail and down its back, one stripe the whole way
    cover = K.shell([K.rbox((0.4, 0.12, 0.62), 0.05, T((0, 0.93, 0.94)), None, taper=(0.85, 1.0)),
                     K.rbox((0.36, 0.26, 0.1), 0.045, T((0, 0.84, 1.27)), None)], "cover", M["paint2"], voxel=0.008, target=560)
    K.stripe_path(cover, [V(0, 1.0, 0.62), V(0, 1.0, 0.94), V(0, 0.99, 1.2), V(0, 0.9, 1.33), V(0, 0.74, 1.33)], 0.055, M["second"], n_per=4)
    for s in (-1.0, 1.0):
        for k in range(2):
            K.hexbolt(V(s * 0.15, 0.99, 0.72 + k * 0.42), V(0, 1, 0), 0.016)
    # two fat side-pipes sweeping out of the tail flanking the plate, mouths aimed back at the chaser
    for i, s in enumerate((-1.0, 1.0)):
        pts = bez3(V(s * 0.3, 0.36, 0.95), V(s * 0.33, 0.4, 1.25), V(s * 0.33, 0.47, 1.36), V(s * 0.34, 0.5, 1.46), 8)
        K.tube(pts, 0.072, M["chrome"], sides=12, caps=False)
        d = (pts[-1] - pts[-2]).normalized()
        K.pipe_tip(pts[-1] + d * 0.012, d, 0.092)
        K.exhaust_marker(pts[-1] + d * 0.02, (-0.25, 0, 0), i)
    K.plate((0, 0.6, 1.33), (0, 0, 0), 0.28, 0.16, 1)
    K.export(K.OUT + "chassis_heavy_hotrod.glb")


def truck():
    K.reset()
    M = K.M()
    base(True)
    for (z, y, n) in ((-1.414, 0.3, 5), (1.434, 0.27, 4)):
        for k in range(n):
            K.rbox((0.06, 0.11, 0.02), 0.007, T((-0.09 * (n - 1) + k * 0.18, y, z), (0, 0, 0.6)), M["hazard"], seg=1)
    # winch
    K.cyl(0.07, 0.07, 0.34, T((0, 0.48, -1.32), (0, 0, PI / 2)), M["steel"], seg=16, bevel=0.015)
    K.cyl(0.076, 0.076, 0.26, T((0, 0.48, -1.32), (0, 0, PI / 2)), M["rope"], seg=16)
    K.tor(0.025, 0.05, T((0, 0.36, -1.43), (PI / 2, 0, 0)), M["chrome"], rings=14, rs=6)
    for s in (-1.0, 1.0):
        K.rbox((0.16, 0.11, 0.05), 0.03, T((s * 0.32, 0.6, -1.25)), M["hl"], seg=2)
        K.rbox((0.19, 0.14, 0.04), 0.035, T((s * 0.32, 0.6, -1.23)), M["chrome"], seg=2)
    cage = []
    for i in range(13):
        a = PI * i / 12.0
        ca = math.cos(a)
        cage.append(V(math.copysign(abs(ca) ** 0.35, ca) * 0.5, 0.8 + math.sin(a) ** 0.35 * 0.42, 0.72))
    K.tube(cage, 0.046, M["dark"], sides=9)
    for s in (-1.0, 1.0):
        K.tube([V(s * 0.45, 1.16, 0.74), V(s * 0.34, 0.9, 1.2)], 0.04, M["dark"], sides=10)
    K.rbox((0.7, 0.09, 0.11), 0.035, T((0, 1.26, 0.74)), M["dark"], seg=2)
    for k in range(3):
        K.rbox((0.16, 0.06, 0.035), 0.022, T((-0.22 + k * 0.22, 1.26, 0.685)), M["amber"], seg=2)
    # toolbox
    K.rbox((0.6, 0.2, 0.3), 0.045, T((0, 1.0, 1.0)), M["redbox"], seg=2)
    K.rbox((0.62, 0.026, 0.32), 0.011, T((0, 1.04, 1.0)), M["dark"], seg=2)
    K.tube([V(-0.12, 1.1, 1.0), V(-0.1, 1.15, 1.0), V(0.1, 1.15, 1.0), V(0.12, 1.1, 1.0)], 0.015, M["chrome"], sides=8)
    # spare tyre on the tailgate with a painted hub
    r, w = 0.27, 0.16
    prof = []
    for k in range(9):
        a = -PI / 2 + PI * k / 8
        prof.append((r - 0.06 + math.cos(a) * 0.06 + 0.0, math.sin(a) * w * 0.5))
    prof = [(r * 0.56, -w * 0.42)] + prof + [(r * 0.56, w * 0.42)]
    K.lathe(prof, T((0, 0.78, 1.36), (PI / 2, 0, 0)), M["tyre"], segs=28)
    for k in range(9):
        a = TAU * k / 9
        K.rbox((0.06, 0.035, w * 0.8), 0.0075, T((0, 0.78, 1.36)) @ T((0, 0, 0), (0, 0, a)) @ T((0, r - 0.005, 0)), M["tyre"], seg=1)
    K.cyl(0.17, 0.17, 0.12, T((0, 0.78, 1.36), (PI / 2, 0, 0)), M["paint2"], seg=28, bevel=0.02)
    K.cyl(0.05, 0.05, 0.1, T((0, 0.78, 1.33), (PI / 2, 0, 0)), M["steel"], seg=6)
    K.plate((0, 0.78, 1.43), (0, 0, 0), 0.2, 0.13, 1)
    for i, s in enumerate((-1.0, 1.0)):
        pts = bez(V(s * 0.3, 0.42, 1.12), V(s * 0.33, 0.43, 1.32), V(s * 0.34, 0.46, 1.44), 6)
        K.tube(pts, 0.064, M["chrome"], sides=12, caps=False)
        d = (pts[-1] - pts[-2]).normalized()
        K.pipe_tip(pts[-1] + d * 0.012, d, 0.082)
        K.exhaust_marker(pts[-1] + d * 0.02, (-0.2, 0, 0), i)
    K.tube([V(0.5, 0.82, 0.46), V(0.52, 1.25, 0.48)], 0.05, M["chrome"], sides=10)
    K.cyl(0.085, 0.07, 0.04, T((0.52, 1.3, 0.5), (-0.4, 0, 0)), M["dark"], seg=16, bevel=0.01)
    K.export(K.OUT + "chassis_heavy_truck.glb")


if __name__ == "__main__":
    hotrod()
    truck()
