"""Medium kart (Juke, Sorrel, Marlo): chassis + wing and exhaust variants.
python3 tools/blender/kart_medium.py -> assets/models/karts/chassis_medium.glb, medium_wing_*.glb, medium_exhaust_*.glb
Built in Godot space (see kart_lib)."""
import sys
sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import math
import kart_lib as K
from kart_lib import T, TA, PI, TAU, V, bez, bez3, helix

SW = V(0, 0.98, -0.22)
WHEELS = [((-0.61, 0.29, -0.88), 0.29, 0.29), ((0.61, 0.29, -0.88), 0.29, 0.29), ((-0.64, 0.35, 0.86), 0.35, 0.38), ((0.64, 0.35, 0.86), 0.35, 0.38)]


def chassis():
    K.reset()
    M = K.M()
    K.rbox((1.0, 0.08, 2.2), 0.035, T((0, 0.2, 0.0)), M["carbon"])
    # one soft lacquered body: tub, hood and engine cowl fused, cockpit scooped out
    # the tub narrows behind the cockpit so the rear springs, axle and fittings show in the gaps
    body = K.shell([K.rbox((0.95, 0.34, 1.75), 0.16, T((0, 0.38, -0.3)), None, taper=(0.74, 0.8)),
                    K.rbox((0.74, 0.34, 0.9), 0.15, T((0, 0.38, 0.7)), None),
                    K.rbox((0.78, 0.3, 1.0), 0.15, T((0, 0.58, -0.68)), None, taper=(0.7, 0.62)),
                    K.rbox((0.72, 0.34, 0.62), 0.15, T((0, 0.6, 0.86)), None),
                    K.sph(0.3, T((0, 0.62, 0.62), (0, 0, 0), (1.35, 0.55, 0.7)), None)],
                   "body", M["paint"],
                   cutters=[K.sph(0.3, T((0, 0.66, 0.22), (0, 0, 0), (1.0, 0.75, 1.25)), None)],
                   voxel=0.014, target=2600)
    for s in (-1.0, 1.0):
        K.stripe_on(body, s * 0.1 - 0.035, s * 0.1 + 0.035, -1.08, -0.3, M["second"], nz=22, nx=2)
    # engine hatch on the rear cowl: the rear's centre panel, one stripe over it and down the back
    hatch = K.rbox((0.34, 0.05, 0.46), 0.024, T((0, 0.775, 0.88)), M["paint2"], seg=3)
    K.stripe_path(body, [V(0, 0.8, 0.5), V(0, 0.8, 0.62), V(0, 0.82, 1.08), V(0, 0.76, 1.17), V(0, 0.66, 1.2)], 0.055, M["second"], n_per=4, off=0.006)
    for s in (-1.0, 1.0):
        for k in (0, 1):
            K.hexbolt(V(s * 0.14, 0.8, 0.68 + k * 0.4), V(0, 1, 0), 0.014)
    # cockpit padding ring and seat
    K.tor(0.27, 0.36, T((0, 0.57, 0.24), (0, 0, 0), (1.1, 0.7, 1.3)), M["dark"], rings=28, rs=8)
    K.rbox((0.44, 0.09, 0.4), 0.04, T((0, 0.5, 0.3)), M["seat"], seg=3)
    seatback = K.shell([K.rbox((0.56, 0.5, 0.12), 0.06, T((0, 0.8, 0.52), (0.2, 0, 0)), None),
                        K.sph(0.12, T((0, 0.95, 0.54), (0.2, 0, 0), (2.2, 0.8, 0.7)), None)], "seatback", M["seat"], voxel=0.008, target=600)
    for s in (-1.0, 1.0):
        # front: coil spring on a damper down to the steering knuckle
        K.tube(helix(V(s * 0.29, 0.6, -0.86), V(s * 0.44, 0.35, -0.88), 0.044, 3.5, 21), 0.011, M["brass"], sides=5, caps=False)
        K.tube([V(s * 0.28, 0.62, -0.86), V(s * 0.45, 0.33, -0.88)], 0.019, M["chrome"], sides=8)
        K.rbox((0.05, 0.15, 0.08), 0.02, T((s * 0.455, 0.29, -0.88)), M["dark"], seg=2)
        # rear: coil-overs from the cowl side down to the axle carriers, in the gap by the tyre
        K.coilover(V(s * 0.37, 0.86, 0.98), V(s * 0.42, 0.4, 0.88), 0.044, 5.0)
        K.rbox((0.05, 0.08, 0.1), 0.022, T((s * 0.355, 0.86, 0.98)), M["dark"], seg=2)
        K.hexbolt(V(s * 0.33, 0.86, 0.98), V(-s, 0, 0), 0.014)
        K.cyl(0.065, 0.065, 0.07, T((s * 0.42, 0.35, 0.86), (0, 0, PI / 2)), M["dark"], seg=14, bevel=0.014, bseg=1)
        # round tail lamps in chrome bezels
        K.round_light(V(s * 0.25, 0.66, 1.175), 0.05, (0, 0.1, 1))
    # side pods with intakes
    for s in (-1.0, 1.0):
        K.rbox((0.3, 0.3, 1.0), 0.13, T((s * 0.56, 0.38, -0.02)), M["paint2"], taper=(0.75, 0.85), seg=4)
        K.rbox((0.2, 0.16, 0.06), 0.055, T((s * 0.56, 0.38, -0.51)), M["dark"], seg=3)
        K.rbox((0.035, 0.055, 0.8), 0.016, T((s * 0.705, 0.3, -0.02)), M["second"], seg=2)
        # mirror
        K.tube([V(s * 0.38, 0.66, -0.3), V(s * 0.52, 0.82, -0.3)], 0.019, M["dark"], sides=8)
        K.rbox((0.15, 0.095, 0.075), 0.034, T((s * 0.56, 0.84, -0.3)), M["paint"], seg=3)
        K.rbox((0.12, 0.068, 0.02), 0.02, T((s * 0.56, 0.84, -0.262)), M["chrome"], seg=2)
        K.headlight(V(s * 0.24, 0.53, -1.16), 0.07)
    # grille + bumpers
    K.rbox((0.24, 0.1, 0.05), 0.035, T((0, 0.5, -1.165)), M["dark"], seg=3)
    for k in range(3):
        K.cyl(0.008, 0.008, 0.2, T((0, 0.475 + k * 0.025, -1.195), (0, 0, PI / 2)), M["chrome"], seg=6)
    K.rbox((1.2, 0.17, 0.2), 0.08, T((0, 0.27, -1.24)), M["dark"], seg=4)
    K.tube([V(-0.48, 0.34, -1.335), V(0.48, 0.34, -1.335)], 0.016, M["chrome"], sides=8)
    # rear bumper: a fat rounded bar on two chrome brackets, amber reflectors at the ends
    K.rbox((0.98, 0.13, 0.16), 0.06, T((0, 0.25, 1.24)), M["dark"], seg=3)
    for s in (-1.0, 1.0):
        K.rbox((0.06, 0.08, 0.14), 0.024, T((s * 0.22, 0.3, 1.13)), M["chrome"], seg=2)
        K.hexbolt(V(s * 0.22, 0.315, 1.32), V(0, 0, 1), 0.014)
        K.round_light(V(s * 0.44, 0.25, 1.322), 0.03, (0, 0, 1), M["amber"], bezel=False)
    # dashboard + gauges + column
    K.rbox((0.5, 0.12, 0.14), 0.05, T((0, 0.78, -0.24), (-0.3, 0, 0)), M["dark"], seg=3)
    for s in (-1.0, 1.0):
        K.cyl(0.035, 0.035, 0.02, T((s * 0.14, 0.82, -0.18), (PI / 2 - 0.3, 0, 0)), M["white"], seg=16, bevel=0.006, bseg=1)
    K.tube([V(0, 0.74, -0.32), SW], 0.03, M["chrome"], sides=10)
    K.plate((0, 0.65, -1.08), (-0.55, PI, 0), 0.24, 0.14, 0)
    K.plate((0, 0.52, 1.19), (0, 0, 0), 0.26, 0.15, 1)
    K.decal_marker(0.71, 0.42, 0.0, 0.62)
    for i in (2, 3):
        K.caliper(WHEELS[i][0], WHEELS[i][1], WHEELS[i][2])
    K.cyl(0.035, 0.035, 0.94, T((0, 0.35, 0.86), (0, 0, PI / 2)), M["steel"], seg=12, bevel=0.01, bseg=1)
    K.export(K.OUT + "chassis_medium.glb")


def wing(kind):
    K.reset()
    M = K.M()
    if kind == "duck":
        K.rbox((0.86, 0.07, 0.3), 0.032, T((0, 0.82, 1.12), (0.4, 0, 0)), M["paint"], seg=3, sub=1)
        K.rbox((0.86, 0.03, 0.05), 0.012, T((0, 0.89, 1.25), (0.4, 0, 0)), M["second"], seg=2)
        for s in (-1.0, 1.0):
            K.rbox((0.04, 0.2, 0.3), 0.017, T((s * 0.44, 0.84, 1.1)), M["second"], seg=3)
    elif kind == "leaf":
        K.prism(K.poly_leaf(1.25, 0.38), 0.045, T((0, 0.98, 1.06), (PI / 2 - 0.12, 0, 0)), M["leaf"], bevel=0.016, seg=3)
        K.rbox((1.1, 0.02, 0.025), 0.008, T((0, 1.008, 1.06)), M["second"], seg=1)
        for k in range(4):
            x = -0.36 + k * 0.24
            K.rbox((0.02, 0.012, 0.15), 0.005, T((x, 1.003, 1.06), (0, 0.6 if x < 0 else -0.6, 0)), M["second"], seg=1)
        K.tube(bez3(V(0, 0.76, 0.98), V(0.12, 0.85, 1.12), V(-0.12, 0.9, 0.98), V(0, 0.97, 1.06), 14), 0.035, M["leafdark"], sides=10)
    else:
        for s in (-1.0, 1.0):
            K.rbox((0.05, 0.24, 0.16), 0.02, T((s * 0.25, 0.86, 1.04), (-0.15, 0, 0)), M["second"], seg=3)
            K.rbox((0.045, 0.27, 0.43), 0.018, T((s * 0.66, 0.95, 1.06)), M["second"], seg=3)
        K.rbox((1.32, 0.06, 0.34), 0.026, T((0, 0.96, 1.06), (0.14, 0, 0)), M["paint2"], seg=3, sub=1)
        K.rbox((1.32, 0.04, 0.12), 0.016, T((0, 1.03, 1.2), (0.5, 0, 0)), M["paint"], seg=3)
    K.export(K.OUT + "medium_wing_%s.glb" % kind)


def exhaust(kind):
    K.reset()
    M = K.M()
    if kind == "triple":
        # triple exhaust: three pipes in a row under the plate, angled a touch up
        for k in range(3):
            x = (k - 1) * 0.165
            pts = bez(V(x * 0.8, 0.37, 1.04), V(x, 0.37, 1.2), V(x, 0.39, 1.3), 6)
            K.tube(pts, 0.048, M["chrome"], sides=12, caps=False)
            d = (pts[-1] - pts[-2]).normalized()
            K.pipe_tip(pts[-1] + d * 0.01, d, 0.058, segs=16)
            K.exhaust_marker(pts[-1] + d * 0.02, (-0.2, 0, 0), k)
    elif kind == "curly":
        pts = []
        for i in range(25):
            t = i / 24.0
            a = t * TAU * 1.1
            pts.append(V(0.29 + math.sin(a) * 0.07 * (1 - t), 0.46 + t * 0.2 + (1 - math.cos(a)) * 0.07 * (1 - t), 1.08 + t * 0.2))
        K.tube(pts, 0.042, M["chrome"], sides=12, caps=False)
        d = (pts[24] - pts[23]).normalized()
        K.pipe_tip(pts[24] + d * 0.01, d, 0.064)
        K.exhaust_marker(pts[24] + d * 0.02, (-0.3, 0, 0), 0)
        pts = bez(V(-0.24, 0.42, 1.04), V(-0.27, 0.42, 1.2), V(-0.27, 0.44, 1.3), 6)
        K.tube(pts, 0.056, M["chrome"], sides=12, caps=False)
        d = (pts[-1] - pts[-2]).normalized()
        K.pipe_tip(pts[-1] + d * 0.012, d, 0.072)
        K.exhaust_marker(pts[-1] + d * 0.02, (-0.2, 0, 0), 1)
    else:
        # twin: two fat pipes flanking the plate
        for i, s in enumerate((-1.0, 1.0)):
            pts = bez(V(s * 0.24, 0.42, 1.04), V(s * 0.27, 0.42, 1.2), V(s * 0.27, 0.44, 1.3), 6)
            K.tube(pts, 0.058, M["chrome"], sides=12, caps=False)
            d = (pts[-1] - pts[-2]).normalized()
            K.pipe_tip(pts[-1] + d * 0.012, d, 0.075)
            K.exhaust_marker(pts[-1] + d * 0.02, (-0.2, 0, 0), i)
    K.export(K.OUT + "medium_exhaust_%s.glb" % kind)


if __name__ == "__main__":
    chassis()
    for w in ("wing", "duck", "leaf"):
        wing(w)
    for e in ("twin", "triple", "curly"):
        exhaust(e)
