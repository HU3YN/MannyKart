"""Race-day fittings. Coordinates in the driver's own neck space (metres)."""
import numpy as np
from portrait import tint, unit

PILOTS = {"manny", "lou", "otto", "vince"}
# Scarf and iris colours. Only radio-equipped drivers get extra headgear.
KIT = {
    "juke": ("188eaa", "087492"),
    "vela": ("ff8e31", "613d99"),
    "brick": ("f19a20", "b25625"),
    "riva": ("f5544c", "167ead"),
    "sorrel": ("e68838", "108b86"),
    "pella": ("019782", "17845c"),
    "marlo": ("e96030", "187492"),
    "cedar": ("ffac30", "118576"),
    "pip": ("1d83a3", "85459c"),
    "mochi": ("246ab4", "853a8e"),
    "rook": ("ed5332", "227ab1"),
    "sol": ("178e9a", "a85819"),
    "lumi": ("f98432", "cb751d"),
    "bram": ("da4524", "289a89"),
    "zuzu": ("1b89ae", "963659"),
    "princess": ("ad255c", "136bbc"),
    "duchess": ("ac382d", "1b9190"),
    "stella": ("32619f", "177aad"),
    "porto": ("ea512e", "a4541c"),
    "pippa": ("a32362", "7740a2"),
    "boo": ("6050bb", "774cc7"),
    "skids": ("ff9123", "086561"),
    "banana": ("0a838e", "944721"),
    "baron": ("d94121", "a54a1b"),
    "shelby": ("eb5d24", "416c42"),
    "hush": ("008b99", "165565"),
    "axle": ("ea6032", "317285"),
    "remy": ("d83b32", "087981"),
    "lou": ("f58d24", "178651"),
    "otto": ("6140a4", "98582b"),
    "vince": ("eab331", "884bc2"),
}


def fit_eyes(model):
    """Replace the legacy eye shells inside the original moving blink pivots."""
    key = model.key
    iris = KIT[key][1]
    for node, item in enumerate(model.nodes):
        if not item["name"].startswith("Eye_"):
            continue
        keys = [k for k in model.surface if k[0] == node]
        points = np.vstack([part[0] for k in keys for part in model.surface[k]])
        width, height, _ = np.ptp(points, axis=0)
        if key == "sorrel":
            # The glass and frame share the blink pivot. Preserve their fit.
            continue
        if height < .06:
            # Keep the asymmetric wink and transform its normals with the lid.
            for k in keys:
                for part in model.surface[k]:
                    part[0][:] *= [1.08, 1.14, 1.]
                    part[1][:] = unit(part[1] / [1.08, 1.14, 1.])
            continue
        for k in keys:
            del model.surface[k]
        model.active = node
        side = -1 if item["name"] == "Eye_L" else 1
        scale = np.clip(width / .112, .88, 1.16)
        if key not in ("princess", "stella", "duchess"):
            # A larger white crescent around a single coloured iris reads at grid size.
            scale = .55 * scale + .52
            turn = -.31 * side
            for y, z, rx, ry, depth, shade, kind in [
                (.004, .004, .064, .085, .032, "3b2030", "mouth"),
                (0., -.002, .062, .081, .033, "fff9ec", "eye"),
                (.001, -.026, .044, .062, .019, "24152b", "eye"),
                (-.002, -.030, .041, .057, .018, iris, "eye"),
                (.005, -.037, .031, .043, .016, "19142b", "eye"),
            ]:
                offset = -side * .009 if rx < .05 else 0.
                model.ball((offset, y, z), (rx*scale, ry*scale, depth), shade,
                           kind, 16, 8, turn=turn)
            model.ball((-.012-side*.009, .025, -.051), (.013,.014,.005), "ffffff", "eye", 10, 6)
            continue
        tilt = -.27 * side
        if key in ("princess", "stella", "duchess"):
            tilt += -.16 if key == "duchess" else .16
        # Layer the dark lash, sclera, iris, pupil and paired reflections.
        for y, z, r, depth, shade, kind in [
            (.005, .003, .064, .030, "341f32", "mouth"),
            (0., -.002, .061, .031, "fff8e7", "eye"),
            (0., -.022, .049, .018, "291936", "eye"),
            (-.004, -.029, .044, .016, iris, "eye"),
            (.004, -.035, .034, .016, "231c35", "eye"),
        ]:
            offset = -side * .006 if r < .05 else 0.
            model.ball((offset, y, z), (r*scale, r*1.24*scale, depth), shade,
                       kind, 16 if r >= .05 else 12, 8 if r >= .05 else 7, turn=tilt)
        model.ball((-.015-side*.006, .027, -.05), (.014,.015,.006), "ffffff", "eye", 10, 6)
        model.ball((.011-side*.006, -.024, -.048), (.006,.007,.005), "fff5cb", "eye", 8, 5)


def fit_royal_face(model):
    """Open up the hairline and keep eyes, cheeks and lips on the same curve."""
    centre = np.array([0., .15, 0.])
    face = np.array([1.24, 1.15, 1.12])
    hair = np.array([1.09, 1.055, 1.055])
    # Scale around the cheeks, leaving the seat and neck pivots untouched.
    for node in model.nodes:
        if node["name"].startswith(("Eye_", "Wob_Layered_ends")):
            scale = face if node["name"].startswith("Eye_") else hair
            node["translation"] = (centre + (node["translation"] - centre) * scale).tolist()
    for (node, material), parts in model.surface.items():
        name = model.nodes[node]["name"]
        if node == model.head:
            kind = model.materials[material]["name"].split("_")[0]
            scale = face if kind in ("skin", "mouth") else hair
            pivot = centre
        elif name.startswith(("Eye_", "Wob_Layered_ends")):
            scale = face if name.startswith("Eye_") else hair
            pivot = 0.
        else:
            continue
        for pos, normal, _, _ in parts:
            pos[:] = pivot + (pos - pivot) * scale
            normal[:] = unit(normal / scale)


def gear(model, suit):
    """Radio cup height and distance from the centre of the head."""
    mounts = {
        "sorrel": (.274, .305), "pip": (.241, .292), "remy": (.239, .301),
        "princess": (.202, .271), "duchess": (.203, .274), "stella": (.202, .271),
    }
    if model.key not in mounts:
        return
    y, z = mounts[model.key]
    accent = KIT[model.key][0]
    ink, gold = "19233d", "ffb43a"
    model.active = model.head
    for s in (-1, 1):
        for offset, r, color, kind in [(0,.093,ink,"fabric"),(.022,.078,suit,"paint"),
                                       (.039,.052,gold,"metal"),(.050,.035,accent,"paint")]:
            model.ball((s*(z+offset),y,-.018), (.033,r,r), color, kind, 12, 7)
