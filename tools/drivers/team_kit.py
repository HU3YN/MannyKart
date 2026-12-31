"""Race-day fittings. Coordinates in the driver's own neck space (metres)."""
import numpy as np
from portrait import tint, unit

PILOTS = {"manny", "lou", "otto", "vince"}
# Scarf, iris, raised lens centre height and depth, lens half-width.
# A zero lens width reserves room for glasses, crowns or existing goggles.
KIT = {
    "juke": ("188eaa", "087492", .485, -.266, .105),
    "vela": ("ff8e31", "613d99", .469, -.264, .091),
    "brick": ("f19a20", "b25625", .508, -.231, .115),
    "riva": ("f5544c", "167ead", .478, -.298, .096),
    "sorrel": ("e68838", "108b86", .274, .305, 0),
    "pella": ("019782", "17845c", .441, -.235, .092),
    "marlo": ("e96030", "187492", .222, .298, 0),
    "cedar": ("ffac30", "118576", .438, -.203, .104),
    "pip": ("1d83a3", "85459c", .241, .292, 0),
    "mochi": ("246ab4", "853a8e", .393, -.251, .094),
    "rook": ("ed5332", "227ab1", .477, -.348, .110),
    "sol": ("178e9a", "a85819", .451, -.229, .109),
    "lumi": ("f98432", "cb751d", .215, .308, 0),
    "bram": ("da4524", "289a89", .407, -.216, .098),
    "zuzu": ("1b89ae", "963659", .397, -.207, .099),
    "princess": ("ad255c", "136bbc", .202, .271, 0),
    "duchess": ("ac382d", "1b9190", .203, .274, 0),
    "stella": ("32619f", "177aad", .202, .271, 0),
    "porto": ("ea512e", "a4541c", 0, 0, 0),
    "pippa": ("a32362", "7740a2", 0, 0, 0),
    "boo": ("6050bb", "774cc7", 0, 0, 0),
    "skids": ("ff9123", "086561", 0, 0, 0),
    "banana": ("0a838e", "944721", 0, 0, 0),
    "baron": ("d94121", "a54a1b", 0, 0, 0),
    "shelby": ("eb5d24", "416c42", 0, 0, 0),
    "hush": ("008b99", "165565", 0, 0, 0),
    "axle": ("ea6032", "317285", 0, 0, 0),
    "remy": ("d83b32", "087981", .239, .301, 0),
    "lou": ("f58d24", "178651", 0, 0, 0),
    "otto": ("6140a4", "98582b", 0, 0, 0),
    "vince": ("eab331", "884bc2", 0, 0, 0),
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
    """Small raised goggles or side-mounted radio cups, using the same enamel trim."""
    # Let the distinctive headgear, crests and ear pieces read at grid size.
    if model.key in PILOTS:
        return
    accent, _, y, z, width = KIT[model.key]
    if not (y or z or width):
        return
    ink, gold = "19233d", "ffb43a"
    model.active = model.head
    b = model.ball
    for s in (-1, 1):
        if width == 0:
            # Here y and z denote the headset height and distance from centre.
            for offset, r, color, kind in [(0,.093,ink,"fabric"),(.022,.078,suit,"paint"),
                                            (.039,.052,gold,"metal"),(.050,.035,accent,"paint")]:
                b((s*(z+offset),y,-.018), (.033,r,r), color, kind, 12, 7)
            continue
        glass = "126085" if model.key != "vela" else "564398"
        # A short temple band dives under the hat or hair. The curved
        # mounts keep the lenses attached when viewed from the side.
        model.stroke([(s*x, y-drop, z+back) for x,drop,back in [
            (1.65*width,0,.024), (1.95*width,.003,.051),
            (2.20*width,.012,.087), (2.32*width,.033,.135),
            (2.23*width,.063,.186), (1.70*width,.092,.233),
        ]], [.023,.025,.025,.024,.023,.012], ink, "fabric", 8)
        # A continuous bezel profile avoids hidden intersecting spheres.
        # Each ring is a step from the back seal to the glass centre.
        profile = [(0.,.086,ink),(.84,.057,ink),(1.,.018,ink),(1.,0.,ink),
                   (.94,-.016,gold),(.85,-.024,gold),(.79,-.023,ink),
                   (.76,-.03,glass),(.55,-.048,glass),(0.,-.061,glass)]
        count = 12 if model.key == "riva" else 16
        angle = 2 * np.pi * np.arange(count) / count
        ellipse = np.stack((width*np.cos(angle), width*.78*np.sin(angle)), 1)
        rings = np.array([np.column_stack((ellipse*r, np.full(count,dz)))
                          for r,dz,_ in profile])
        across = np.roll(rings,-1,axis=1) - np.roll(rings,1,axis=1)
        across[[0,-1]] = across[[1,-2]]
        normal = unit(np.cross(np.gradient(rings, axis=0), across))
        normal[0] = (0,0,1)
        normal[-1] = (0,0,-1)
        t = -s*.30
        rot = np.array([[np.cos(t),0,np.sin(t)],[0,1,0],[-np.sin(t),0,np.cos(t)]])
        xyz = rings.reshape(-1,3) @ rot.T + [s*width*1.04,y,z]
        i = np.arange(count*(len(profile)-1))
        j = i - i % count + (i+1) % count
        tri = np.vstack((np.stack((i,i+count,j),1)[count:],
                         np.stack((j,i+count,j+count),1)[:-count]))
        # Winding around the two collapsed poles leaves one fan at each end.
        colors = np.repeat([tint(c) for _,_,c in profile],count,axis=0)
        model.add("paint", xyz, normal.reshape(-1,3) @ rot.T, tri, colors)
        b((s*width*1.04-.014,y+.025,z-.059), (.018,.007,.005), "aceaff", "eye", 8, 5, tilt=.4)
    if width:
        b((0,y,z-.019), (.042,.018,.026), ink, "fabric", 10, 6)
