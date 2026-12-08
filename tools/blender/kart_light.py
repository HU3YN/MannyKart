"""Light buggy (Vela, Riva, Pella): chassis + wing and exhaust variants.
python3 tools/blender/kart_light.py -> assets/models/karts/chassis_light.glb, light_wing_*.glb, light_exhaust_*.glb
Built in Godot space (see kart_lib)."""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import kart_lib as K
from kart_lib import T, TA, PI, TAU, V, bez, bez3, helix

SW = V(0, 0.86, -0.2)
WHEELS = [((-0.6, 0.27, -0.86), 0.27, 0.26), ((0.6, 0.27, -0.86), 0.27, 0.26), ((-0.62, 0.33, 0.8), 0.33, 0.36), ((0.62, 0.33, 0.8), 0.33, 0.36)]


def chassis():
    K.reset()
    M = K.M()
    tr = 0.036
    # floor pan + skid plate
    K.rbox((0.78, 0.07, 1.95), 0.03, T((0, 0.22, 0.0)), M["carbon"])
    K.rbox((0.5, 0.05, 0.4), 0.02, T((0, 0.2, -1.02), (0.35, 0, 0)), M["steel"])
    # nose cowl: one soft teardrop, centre stripe draped on it
    nose = K.shell([K.rbox((0.62, 0.3, 0.86), 0.13, T((0, 0.37, -0.8)), None, taper=(0.62, 0.6)),
                    K.sph(0.26, T((0, 0.36, -0.52), (0, 0, 0), (1.15, 0.62, 1.2)), None)],
                   "nose", M["paint"], voxel=0.01, target=1000)
    K.stripe_on(nose, -0.06, 0.06, -0.98, -0.38, M["second"], nz=20, nx=2)
    # grille
    K.rbox((0.3, 0.09, 0.05), 0.03, T((0, 0.3, -1.215)), M["dark"])
    for k in range(3):
        K.cyl(0.01, 0.01, 0.25, T((0, 0.275 + k * 0.025, -1.245), (0, 0, PI / 2)), M["chrome"], seg=6)
    for s in (-1.0, 1.0):
        K.tube([V(s * 0.28, 0.27, -1.18), V(s * 0.4, 0.28, -0.6), V(s * 0.42, 0.28, 0.4), V(s * 0.36, 0.32, 1.1)], tr, M["frame"], sides=8)
        K.tube(bez3(V(s * 0.42, 0.29, -0.5), V(s * 0.66, 0.33, -0.48), V(s * 0.66, 0.33, 0.38), V(s * 0.42, 0.29, 0.42), 7), 0.032, M["chrome"], sides=8)
        # front a-arms to a steering knuckle (kingpin block just inboard of the wheel) + coilover
        K.tube([V(s * 0.3, 0.25, -0.98), V(s * 0.44, 0.25, -0.86), V(s * 0.3, 0.25, -0.74)], 0.022, M["steel"], sides=8)
        K.rbox((0.05, 0.14, 0.07), 0.02, T((s * 0.445, 0.29, -0.86)), M["dark"], seg=2)
        K.tube(helix(V(s * 0.28, 0.53, -0.8), V(s * 0.41, 0.35, -0.86), 0.042, 3.5, 21), 0.01, M["brass"], sides=5, caps=False)
        K.tube([V(s * 0.27, 0.55, -0.8), V(s * 0.42, 0.33, -0.86)], 0.018, M["chrome"], sides=8)
        # rear trailing arm to the axle carrier + coilover in the gap between engine and tyre
        K.tube([V(s * 0.3, 0.3, 0.55), V(s * 0.4, 0.33, 0.8)], 0.026, M["steel"], sides=8)
        K.cyl(0.06, 0.06, 0.06, T((s * 0.41, 0.33, 0.8), (0, 0, PI / 2)), M["dark"], seg=14, bevel=0.012, bseg=1)
        K.coilover(V(s * 0.335, 0.8, 0.94), V(s * 0.4, 0.38, 0.84), 0.04, 5.0)
        # roll-hoop brace
        K.tube([V(s * 0.3, 1.12, 0.72), V(s * 0.34, 0.56, 1.1)], tr, M["frame"], sides=10)
        for p in (V(s * 0.42, 0.28, -0.5), V(s * 0.42, 0.28, 0.42)):
            K.sph(0.046, T(p), M["chrome"], seg=10, rings=5)
        K.hexbolt(V(s * 0.38, 0.3, 0.72), V(0, 1, 0), 0.03)
        # round tail lamps clamped to the brace ends
        K.round_light(V(s * 0.355, 0.6, 1.13), 0.048, (0, 0.15, 1))
    # roll hoop + dash hoop
    hoop, dash = [], []
    for i in range(15):
        a = PI * i / 14.0
        ca, sa = math.cos(a), math.sin(a)
        sx = math.copysign(abs(ca) ** 0.45, ca)
        sy = sa ** 0.45
        hoop.append(V(sx * 0.4, 0.3 + sy * 0.86, 0.72 + sy * 0.04))
        dash.append(V(sx * 0.32, 0.3 + sy * 0.36, -0.4))
    K.tube(hoop, 0.044, M["frame"], sides=10)
    K.tube(dash, tr, M["frame"], sides=8)
    # padded dash top between the hoop and the column
    K.rbox((0.42, 0.08, 0.14), 0.04, T((0, 0.64, -0.38), (-0.25, 0, 0)), M["dark"], seg=3)
    for s in (-1.0, 1.0):
        K.cyl(0.032, 0.032, 0.02, T((s * 0.12, 0.69, -0.34), (PI / 2 - 0.25, 0, 0)), M["white"], seg=16, bevel=0.006, bseg=1)
    # front bumper loop
    K.tube(bez3(V(-0.3, 0.27, -1.12), V(-0.3, 0.32, -1.38), V(0.3, 0.32, -1.38), V(0.3, 0.27, -1.12), 12), 0.032, M["chrome"], sides=8)
    for s in (-1.0, 1.0):
        K.headlight(V(s * 0.21, 0.67, -0.46), 0.065)
    # axle + steering column
    K.cyl(0.035, 0.035, 0.86, T((0, 0.33, 0.8), (0, 0, PI / 2)), M["steel"], seg=12, bevel=0.01, bseg=1)
    K.tube([V(0, 0.62, -0.43), SW], 0.03, M["chrome"], sides=10)
    K.cyl(0.045, 0.05, 0.08, TA(V(0, 0.64, -0.41), SW - V(0, 0.62, -0.43)), M["dark"], seg=14, bevel=0.012, bseg=2)
    # bucket seat: one sculpted shell with bolsters in the second colour
    seat = K.shell([K.rbox((0.48, 0.1, 0.46), 0.045, T((0, 0.37, 0.3)), None),
                    K.rbox((0.5, 0.6, 0.12), 0.06, T((0, 0.68, 0.58), (0.18, 0, 0)), None),
                    K.sph(0.13, T((0, 0.45, 0.48), (0, 0, 0), (1.6, 0.6, 0.8)), None)],
                   "seat", M["seat"], voxel=0.008, target=650)
    for s in (-1.0, 1.0):
        K.rbox((0.09, 0.5, 0.2), 0.042, T((s * 0.27, 0.64, 0.52), (0.18, 0, 0)), M["second"], seg=3)
    # exposed engine with chrome cooling fins
    K.rbox((0.5, 0.3, 0.38), 0.07, T((0, 0.44, 0.94)), M["steel"], seg=3)
    for s in (-1.0, 1.0):
        for k in range(2):
            K.rbox((0.02, 0.2, 0.3), 0.009, T((s * (0.262 + k * 0.03), 0.45, 0.94)), M["chrome"], seg=2)
    # engine cover: one soft hump that rolls over the top and down the back (the rear's centre panel),
    # one stripe running over it, hex fasteners at the corners
    cover = K.shell([K.rbox((0.46, 0.14, 0.44), 0.065, T((0, 0.66, 0.95)), None),
                     K.sph(0.2, T((0, 0.7, 0.95), (0, 0, 0), (1.05, 0.38, 1.05)), None),
                     K.rbox((0.42, 0.3, 0.12), 0.055, T((0, 0.56, 1.12)), None)], "cover", M["paint"], voxel=0.008, target=820)
    K.stripe_path(cover, [V(0, 0.8, 0.72), V(0, 0.8, 0.95), V(0, 0.76, 1.12), V(0, 0.68, 1.2), V(0, 0.62, 1.22)], 0.05, M["second"], n_per=4)
    for s in (-1.0, 1.0):
        for k in range(2):
            K.hexbolt(V(s * 0.17, 0.722, 0.8 + k * 0.28), V(0, 1, 0), 0.017)
        K.hexbolt(V(s * 0.16, 0.66, 1.18), V(0, 0, 1), 0.016)
    K.cyl(0.11, 0.11, 0.1, T((-0.32, 0.52, 0.94), (0, 0, PI / 2)), M["trim"], seg=20, bevel=0.02)
    K.cyl(0.08, 0.08, 0.12, T((-0.32, 0.52, 0.94), (0, 0, PI / 2)), M["chrome"], seg=16, bevel=0.015, bseg=1)
    K.cyl(0.07, 0.07, 0.05, T((0.28, 0.42, 0.94), (0, 0, PI / 2)), M["dark"], seg=14, bevel=0.012, bseg=1)
    # rear nerf-bar bumper with rubber corner pads
    K.tube(bez3(V(-0.36, 0.3, 1.1), V(-0.34, 0.33, 1.29), V(0.34, 0.33, 1.29), V(0.36, 0.3, 1.1), 12), 0.034, M["chrome"], sides=10)
    for s in (-1.0, 1.0):
        K.rbox((0.12, 0.09, 0.08), 0.035, T((s * 0.26, 0.325, 1.235), (0, -s * 0.5, 0)), M["dark"], seg=2)
    K.plate((0, 0.44, -1.08), (-0.62, PI, 0), 0.24, 0.14, 0)
    K.plate((0, 0.51, 1.19), (-0.05, 0, 0), 0.25, 0.14, 1)
    K.decal_marker(0.28, 0.39, -0.74, 0.55)
    for i in (2, 3):
        K.caliper(WHEELS[i][0], WHEELS[i][1], WHEELS[i][2])
    K.export(K.OUT + "chassis_light.glb")


def wing(kind):
    K.reset()
    M = K.M()
    if kind == "hoop":
        K.tube(bez3(V(-0.42, 0.55, 1.04), V(-0.5, 1.3, 1.12), V(0.5, 1.3, 1.12), V(0.42, 0.55, 1.04), 24), 0.042, M["paint"], sides=14)
        K.rbox((0.62, 0.05, 0.26), 0.022, T((0, 1.08, 1.12), (0.12, 0, 0)), M["second"], seg=3, sub=1)
        K.prism(K.poly_star(5, 0.12, 0.054), 0.04, T((0, 1.18, 1.12)), M["paint"], bevel=0.012, seg=3)
    elif kind == "fan":
        for k in range(5):
            a = (k - 2) * 0.32
            m = M["paint"] if k % 2 == 0 else M["second"]
            K.prism(K.poly_leaf(0.55, 0.17), 0.032, T((0, 0.6, 1.08), (0.35, 0, 0)) @ T((0, 0, 0), (0, 0, PI / 2 + a)) @ T((0.26, 0, -0.012 * k)), m, bevel=0.011, seg=2)
        K.sph(0.07, T((0, 0.6, 1.1), (0.35, 0, 0), (1, 1, 0.6)), M["gold"], seg=16, rings=8)
    else:
        for s in (-1.0, 1.0):
            K.tube([V(s * 0.18, 0.6, 0.98), V(s * 0.22, 0.98, 1.08)], 0.026, M["dark"], sides=10)
            K.rbox((0.035, 0.22, 0.34), 0.015, T((s * 0.5, 0.98, 1.1)), M["second"], seg=3)
        K.rbox((1.0, 0.055, 0.29), 0.025, T((0, 1.0, 1.1), (0.12, 0, 0)), M["paint"], seg=3, sub=1)
        K.rbox((1.0, 0.022, 0.05), 0.009, T((0, 1.04, 1.225), (0.12, 0, 0)), M["second"], seg=2)
    K.export(K.OUT + "light_wing_%s.glb" % kind)


def exhaust(kind):
    K.reset()
    M = K.M()
    if kind == "single":
        # single exhaust: a pair of upswept megaphones climbing out of the engine sides
        for i, s in enumerate((-1.0, 1.0)):
            pts = bez3(V(s * 0.22, 0.46, 0.98), V(s * 0.3, 0.5, 1.08), V(s * 0.3, 0.68, 1.12), V(s * 0.31, 0.77, 1.24), 12)
            K.tube(pts, [0.048 + 0.012 * k / 12 for k in range(13)], M["chrome"], sides=12, caps=False)
            d = (pts[-1] - pts[-2]).normalized()
            K.pipe_tip(pts[-1] + d * 0.01, d, 0.07)
            K.exhaust_marker(pts[-1] + d * 0.02, (-0.75, 0, 0), i)
    else:
        # twin: two fat pipes flanking the plate, angled a touch up so the chase camera sees into them
        for i, s in enumerate((-1.0, 1.0)):
            pts = bez(V(s * 0.2, 0.42, 0.98), V(s * 0.25, 0.43, 1.14), V(s * 0.255, 0.46, 1.27), 8)
            K.tube(pts, 0.056, M["chrome"], sides=12, caps=False)
            d = (pts[-1] - pts[-2]).normalized()
            K.pipe_tip(pts[-1] + d * 0.012, d, 0.072)
            K.exhaust_marker(pts[-1] + d * 0.02, (-0.2, 0, 0), i)
    K.export(K.OUT + "light_exhaust_%s.glb" % kind)


if __name__ == "__main__":
    chassis()
    for w in ("bar", "hoop", "fan"):
        wing(w)
    for e in ("single", "twin"):
        exhaust(e)
