"""Bake the Sun Club cast in Godot axes (metres, forward = -Z).
git archive 94c7d69 assets/drivers assets/models/racers | tar -x -C /tmp/masters
blender -b -t 2 --python-exit-code 1 -P tools/drivers/sunclub.py -- /tmp/masters/assets
Optionally append first names to rebuild individual drivers.
"""

import json
import sys
import struct
from pathlib import Path
from math import sin, cos, pi
from collections import defaultdict
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mathutils.bvhtree import BVHTree
from portrait import Portrait, tint, unit
from finish import finish
from team_kit import KIT, PILOTS, fit_eyes, fit_royal_face, gear

CREAM = "fff0cc"
INK = "341f32"
GOLD = "ffb43a"
TURQ = "058c99"
CHERRY = "de3751"
SUITS = dict(
    zip(
        "juke vela brick riva sorrel pella marlo cedar pip mochi rook sol remy lumi bram zuzu manny lou princess duchess porto skids baron banana shelby boo axle hush pippa otto vince stella".split(),
        "ed5824 7355bc 452790 295abe 037e8c b92b54 0b8093 117552 f28b24 d54084 3649a7 ca3826 006977 594bab 006453 cf3144 c72839 167654 dc548e e26c22 2556b2 007d75 293756 b73724 188263 7164b8 326c85 c42345 b72c78 d47a0b 5a3090 168d9a".split(),
    )
)
CUSTOM = set("lou otto vince manny remy porto pippa skids baron banana boo hush shelby axle".split())
BIG = set("baron banana brick sol bram cedar otto".split())
SMALL = set("porto pippa boo hush shelby axle mochi pip riva pella vela lumi".split())


class Cast:
    def __init__(self, key):
        self.key = key
        self.nodes, self.materials, self.parts = [], [], {}
        self.doc = dict(
            asset=dict(version="2.0"),
            scenes=[dict(nodes=[0])],
            scene=0,
            meshes=[],
            nodes=self.nodes,
            materials=self.materials,
        )
        self.surface = defaultdict(list)
        self.palette = {}
        self.root = self.node("Racer", (0, 0, 0))
        self.jacket = self.node("Wob_Jacket", (0, 0.12, 0), self.root)
        self.head = self.node("Head", (0, 0.48 if key in BIG else 0.454, -0.01), self.jacket)
        self.active = self.head

    def node(self, name, location, parent=None):
        i = len(self.nodes)
        self.nodes.append(dict(name=name, translation=list(location)))
        if parent is not None:
            self.nodes[parent].setdefault("children", []).append(i)
        return i

    def add(self, kind, xyz, normals, triangles, rgb):
        # Merge by material response. The game packs these into a single draw per joint.
        if kind not in self.palette:
            self.palette[kind] = len(self.materials)
            self.materials.append(
                dict(
                    name=kind + "_club",
                    pbrMetallicRoughness=dict(
                        baseColorFactor=[1.0, 1.0, 1.0, 1.0],
                        metallicFactor=float(kind == "metal"),
                        roughnessFactor=0.23 if kind in ("metal", "paint", "eye") else 0.8,
                    ),
                )
            )
        self.surface[self.active, self.palette[kind]].append(
            (xyz, normals, triangles.astype(int), np.broadcast_to(rgb, xyz.shape))
        )

    def save(self, path):
        for (node, mat), groups in self.surface.items():
            if node not in self.parts:
                self.parts[node] = []
                self.nodes[node]["mesh"] = len(self.doc["meshes"])
                self.doc["meshes"].append({})
            offset = 0
            for pos, _, faces, _ in groups:
                faces += offset
                offset += len(pos)
            self.parts[node].append([mat, *map(np.vstack, zip(*groups))])
        finish(self)
        count = sum(len(g[3]) for parts in self.parts.values() for g in parts)
        print(self.key, count, "triangles", len(self.materials), "surfaces", flush=True)
        Portrait.write(self, path)

    def ball(
        self, center, size, color, kind="skin", n=16, rings=10, tilt=0.0, turn=0.0, power=1.0, taper=0.0
    ):
        # Superellipsoid with an optional narrower crown. Analytic normals
        # avoid a hard line at the cheek and pinching at the poles.
        a, b = np.meshgrid(np.arange(n) * 2 * pi / n, np.linspace(-pi / 2, pi / 2, rings + 1))
        v = np.stack((np.cos(a) * np.cos(b), np.sin(b), np.sin(a) * np.cos(b)), axis=-1).reshape(-1, 3)
        v[np.abs(v) < 1e-8] = 0.0
        p = np.sign(v) * np.abs(v) ** power
        normal = np.sign(v) * np.abs(v) ** (2 - power)
        width = 1.0 - taper * p[:, 1]
        normal[:, 0] /= width
        normal[:, 1] += normal[:, 0] * taper * p[:, 0]
        p[:, 0] *= width
        rot = np.array(Matrix.Rotation(tilt, 3, "Z") @ Matrix.Rotation(turn, 3, "Y"))
        xyz = (p * size) @ rot.T + center
        norm = unit((normal / size) @ rot.T)
        i = np.arange(rings * n)
        j = i - i % n + (i + 1) % n
        tris = np.vstack((np.stack([i, i + n, j], 1)[n:], np.stack([j, i + n, j + n], 1)[:-n]))
        rgb = tint(color) * (0.916 + 0.084 * p[:, 1:2]) + np.maximum(p[:, 1:2], 0) * [0.036, 0.023, 0.008]
        self.add(kind, xyz, norm, tris, rgb)

    def stroke(self, points, radius, color, kind="fabric", sides=8):
        pos = np.array(points)
        direction = unit(np.gradient(pos, axis=0))
        axis = np.eye(3)[np.argmin(np.max(np.abs(direction), axis=0))]
        side = unit(np.cross(direction, axis))
        up = np.cross(direction, side)
        t = np.arange(sides)[None, :, None] * 2 * pi / sides
        normals = side[:, None, :] * np.cos(t) + up[:, None, :] * np.sin(t)
        xyz = pos[:, None, :] + normals * np.broadcast_to(radius, len(pos))[:, None, None]
        i = np.arange((len(pos) - 1) * sides)
        j = i - i % sides + (i + 1) % sides
        triangles = np.vstack([np.stack([i, j, i + sides], 1), np.stack([j, j + sides, i + sides], 1)])
        self.add(kind, xyz.reshape(-1, 3), normals.reshape(-1, 3), triangles, tint(color))

    def inherit(self, path, head_only=False):
        # Reuse only the sculpted parts of the 94c7d69 masters, with their
        # original joint pivots, custom split normals and baked occlusion.
        raw = path.read_bytes()
        length = struct.unpack_from("<I", raw, 12)[0]
        doc = json.loads(raw[20 : 20 + length])

        def read(index):
            acc = doc["accessors"][index]
            buf = doc["bufferViews"][acc["bufferView"]]
            width = dict(VEC3=3, VEC4=4, SCALAR=1)[acc["type"]]
            offset = 28 + length + buf.get("byteOffset", 0) + acc.get("byteOffset", 0)
            dtype = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[acc["componentType"]]
            return np.frombuffer(raw, dtype, acc["count"] * width, offset).reshape(-1, width)

        def visit(i, parent, xf, in_head=False):
            node = doc["nodes"][i]
            name = node["name"]
            q = node.get("rotation", (0, 0, 0, 1))
            xf = xf @ Matrix.LocRotScale(
                Vector(node.get("translation", (0, 0, 0))),
                Quaternion((q[3], *q[:3])),
                Vector(node.get("scale", (1, 1, 1))),
            )
            if name == "Wob_Scarf_tail":
                return
            eye = name.startswith("Eye_")
            if name == "Head":
                in_head = True
                parent = self.head
                if not head_only:
                    self.nodes[parent]["translation"] = list(xf.translation)
                xf = Matrix.Identity(4)
            elif name == "Wob_Jacket":
                parent = self.jacket
                xf = Matrix.Identity(4)
            elif (eye or name.startswith("Wob_")) and (in_head or not head_only):
                parent = self.node(name, xf.translation, parent)
                xf.translation = Vector()
            if "mesh" in node and (in_head or not head_only):
                self.active = parent
                for prim in doc["meshes"][node["mesh"]]["primitives"]:
                    attr = prim["attributes"]
                    mat = doc["materials"][prim["material"]]
                    label = mat["name"]
                    kind = label.split("_")[0]
                    if "skin_fur" in label:
                        kind = "skin_fur"
                    p = read(attr["POSITION"]) @ np.array(xf.to_3x3()).T + list(xf.translation)
                    n = unit(read(attr["NORMAL"]) @ np.linalg.inv(np.array(xf.to_3x3())))
                    rgb = np.array(mat["pbrMetallicRoughness"].get("baseColorFactor", [1] * 4)[:3]) ** (
                        1 / 2.2
                    )
                    if "COLOR_0" in attr:
                        rgb = rgb * (read(attr["COLOR_0"])[:, :3] / 65535.0) ** (1 / 2.2)
                    if eye:
                        p *= [1.12, 1.105, 1.06]
                        p[:, 2] -= 0.002
                    elif in_head:
                        # Different enamel finishes distinguish the three tiaras.
                        if kind == "metal" and self.key in ("princess", "duchess", "stella"):
                            kind = "paint"
                            rgb = tint({"princess": "ffbb39", "duchess": "fa8543",
                                        "stella": "9ddcff"}[self.key])
                        rgb = np.asarray(rgb) * [1.04, 1.005, 0.988]
                        if kind in ("skin", "skin_fur", "hair", "fabric"):
                            rgb = rgb * (0.987 + 0.05 * n[:, 1:2])
                    elif kind == "fabric" and rgb.ndim == 1 and min(rgb) < 0.67 and max(rgb) > 0.25:
                        rgb = 0.28 * rgb + 0.72 * tint(SUITS[self.key])
                    faces = read(prim["indices"]).reshape(-1, 3)
                    self.add(kind, p, n, faces, rgb)
            for child in node.get("children", []):
                visit(child, parent, xf, in_head)

        for root in doc["scenes"][0]["nodes"]:
            visit(root, self.root, Matrix.Identity(4))

    def uniform(self):
        key = self.key
        suit = SUITS[key]
        wide = 1.16 if key in BIG else 0.91 if key in SMALL else 1.0
        self.active = self.root
        for s in (-1, 1):
            self.ball((s * 0.105, 0.108, -0.21), (0.105, 0.107, 0.25), "203358", "fabric", 12, 7)
            self.ball((s * 0.105, 0.1, -0.50), (0.099, 0.099, 0.14), suit, "fabric", 12, 7)
        self.active = self.jacket
        self.ball((0, 0.173, 0.014), (0.253 * wide, 0.292, 0.224), suit, "fabric", 24, 14, power=0.84)
        for s in (-1, 1):
            self.stroke(
                [
                    (s * x * wide, y, z)
                    for x, y, z in [
                        (0.096, 0.385, -0.125),
                        (0.128, 0.32, -0.172),
                        (0.125, 0.23, -0.195),
                        (0.103, 0.11, -0.19),
                        (0.089, 0.04, -0.169),
                    ]
                ],
                0.014,
                CREAM,
            )
            self.stroke(
                [
                    (s * x * wide, y, z)
                    for x, y, z in [
                        (0.105, 0.388, 0.155),
                        (0.15, 0.31, 0.19),
                        (0.144, 0.19, 0.212),
                        (0.125, 0.08, 0.196),
                    ]
                ],
                0.019,
                CREAM,
            )
        self.stroke(
            [(0, 0.05, -0.19), (0, 0.17, -0.213), (0, 0.28, -0.207), (0, 0.39, -0.16)], 0.009, GOLD, "metal"
        )
        for s, side in [(-1, "L"), (1, "R")]:
            self.active = self.node(
                "Wob_Upper" + side, (s * 0.19 * wide, 0.422, -0.03), self.root
            )
            sleeve = suit
            self.ball(
                (0, 0, -0.133), (0.087 * wide, 0.085 * wide, 0.21), sleeve, "fabric", 14, 9, power=0.84
            )
            for at in (0.074, 0.112):
                self.ball((0, 0, -at), (0.089 * wide, 0.087 * wide, 0.018), CREAM, "fabric", 14, 6)
            self.active = self.node("Wob_Lower" + side, (s * 0.19, 0.425, -0.30), self.root)
            self.ball(
                (0, 0, -0.103), (0.079 * wide, 0.077 * wide, 0.184), sleeve, "fabric", 14, 9, power=0.86
            )
            self.ball((0, 0, -0.202), (0.081 * wide, 0.078 * wide, 0.045), "243654", "fabric", 14, 6)
            self.ball((0, 0, -0.221), (0.081 * wide, 0.077 * wide, 0.016), GOLD, "metal", 14, 6)
            self.active = self.node("Wob_Palm" + side, (s * 0.13, 0.46, -0.50), self.root)

    def gloves(self):
        """Local Z follows the rim tangent, Y points back toward the wrist."""
        for node, item in enumerate(self.nodes):
            if not item["name"].startswith("Wob_Palm"):
                continue
            # Older drivers bring their palm meshes with the arm pivots.
            for k in [k for k in self.surface if k[0] == node]:
                del self.surface[k]
            self.active = node
            side = -1 if item["name"].endswith("L") else 1
            # On the densest inherited bodies, keep the same contour with
            # fewer samples underneath the glove and around the thumb.
            compact = self.key in ("riva", "marlo")
            self.ball((side*.018,.052,0), (.061,.038,.072), CREAM, "fabric", 10 if compact else 14, 6 if compact else 7, power=.82)
            self.ball((-side*.041,.018,-.032), (.031,.051,.033), CREAM, "fabric", 10 if compact else 12, 5 if self.key == "riva" else 6)
            # Three curled fingers wrap the front and tuck inside the rim.
            for index in (-1, 0, 1):
                z = .043 * index
                inset = .006 * index**2
                path = [(side*(x-inset),y,z) for x,y in [
                    (.035,.052),(.052,.034),(.055,.004),(.046,-.026),
                    (.022,-.044),(-.007,-.048),(-.030,-.041),(-.042,-.028),
                    (-.043,-.022)]]
                self.stroke(path, [.022,.028,.028,.027,.026,.025,.023,.016,.003],
                            CREAM, "fabric", 6 if compact else 8)

    def collar(self):
        key = self.key
        self.active = self.jacket
        cloth = "086b80" if key == "manny" else KIT[key][0]
        if key == "hush":
            cloth = "d61b31"
        w = 0.253 if key in BIG else 0.215
        self.ball((0, 0.406, 0), (w, 0.083, 0.213), cloth, "fabric", 20, 9, power=0.79)
        self.ball((0, 0.423, 0), (w + 0.003, 0.018, 0.215), CREAM, "fabric", 20, 6)
        self.ball((0, 0.392, -0.207), (0.039, 0.039, 0.014), GOLD, "metal", 12, 7)
        self.ball((0, 0.392, -0.221), (0.024, 0.024, 0.009), cloth, "paint", 12, 7)
        self.active = self.node("Wob_Scarf_tail", (-0.135, 0.401, 0.121), self.jacket)
        for height, angle in [(.018, -.63), (-.027, -.42)]:
            self.ball((-.097, height, .143), (.027, .058, .18),
                      cloth, "fabric", 12, 7, turn=angle, power=.73)

    def speedway(self):
        """Open-face racing helmet. Cut high over the brows, low at the nape."""
        b = self.ball
        shell, seal, leather = "d82440", "19233d", "542434"
        if self.key != "manny":
            shell = SUITS[self.key]
        if self.key in ("manny", "lou"):
            red = self.key == "manny"
            shell = "ed1930" if red else "049449"
            b((0,.274,.066), (.316,.304,.274), leather, "hair", 22, 12)
            for side in (-1, 1):
                b((side*.286,.226,-.043), (.072,.091,.062), "ffa66c", "skin", 16, 9)
                b((side*.269,.312,-.115), (.046,.111,.054), leather, "hair", 14, 8)
                if not red:
                    b((side*.294,.31,.025), (.086,.177,.18), shell, "paint", 18, 10)
                    b((side*.349,.31,.025), (.043,.12,.125), shell, "paint", 16, 9)
            # Deep domed crown and a separate curved peak with a shadow lip.
            b((0,.512,.009), (.352,.2,.351), shell,
              "fabric" if red else "paint", 36, 17, power=.91, taper=.08)
            b((0,.451,-.227), (.305,.036,.214), "94152b" if red else "065538", "fabric", 28, 7)
            b((0,.464,-.23), (.31,.04,.216), shell, "fabric", 30, 8)
        else:
            count = 48
            # Put the crown stripes directly in the shell to avoid z-fighting.
            a, v = np.meshgrid(np.arange(count) * 2 * pi / count, np.linspace(0, 1, 16))
            lip = .04 + .66 * np.cos(a)
            t = lip + (pi / 2 - lip) * v
            normals = np.stack([np.sin(a)*np.cos(t), np.sin(t), -np.cos(a)*np.cos(t)], axis=-1)
            xyz = normals * [.342, .364, .343] + [0, .261, .035]
            # Separate the four teammates even from a distant chase camera.
            x = xyz[:, :, 0:1]
            if self.key == "otto":
                stripe = np.clip((.042 - np.abs(np.abs(x) - .082)) / .026, 0., 1.)
            else:
                stripe = np.clip((.052 - np.abs(x + .27 * xyz[:, :, 2:3])) / .025, 0., 1.)
                stripe *= .92
            rgb = tint(shell) + stripe * (tint(CREAM) - tint(shell))
            i = np.arange(15 * count)
            j = i - i % count + (i + 1) % count
            tris = np.vstack((np.stack((i, i+count, j), 1),
                              np.stack((j, i+count, j+count), 1)[:-count]))
            self.add("paint", xyz.reshape(-1, 3), normals.reshape(-1, 3), tris, rgb.reshape(-1, 3))
            self.stroke(np.vstack((xyz[0], xyz[0, :1])), .017, seal, "rubber")
            b((0, .278, .054), (.315, .31, .296), leather, "hair", 20, 10)
            for s in (-1, 1):
                b((s*.285, .22, -.045), (.062, .087, .058), "ef915c", "skin", 14, 8)
                b((s*.278, .301, -.105), (.043, .112, .053), leather, "hair", 14, 8, tilt=s*.17)
                # Padded ear guards with concentric brass fasteners.
                for x, r, shade, kind in [(.319,.113,seal,"rubber"), (.349,.086,shell,"paint"),
                                          (.369,.053,GOLD,"metal"), (.381,.028,seal,"rubber")]:
                    b((s*x,.241,.014), (.031,r,r), shade, kind, 12, 7)
                # Tinted racing glass picks up a complementary team colour.
                glass = {"otto": "553081", "vince": "a24227"}[self.key]
                for z, radius, shade, kind in [(-.211,.116,seal,"rubber"), (-.231,.107,GOLD,"metal"),
                                               (-.247,.092,glass,"paint")]:
                    b((s*.122,.528,z), (radius,.78*radius,.048), shade, kind,
                      16, 8, turn=-s*.32, power=.81)
                b((s*.122-.019,.557,-.294), (.023,.009,.006), "90ebf7", "eye", 12, 5, tilt=.37)
            b((0,.527,-.243), (.049,.019,.021), seal, "rubber", 12, 6)
        if self.key != "manny":
            reach, curl, size = {
                "lou": (.165, .047, .03),
                "vince": (.184, .073, .019),
                "otto": (.164, .017, .038),
            }[self.key]
            for s in (-1, 1):
                path = [(s*t*reach, .166-.014*sin(pi*t)+curl*t**4, -.293+.062*t*t)
                        for t in np.linspace(0, 1, 14)]
                self.stroke(path, [size*(1.2-t**3*1.15) for t in np.linspace(0,1,14)],
                            "492035", "hair", 10)
            b((0,.216,-.285), (.069,.057,.08), "f7956b", "skin", 20, 11)
            return
        # Handlebar ends sweep up around the cheeks, clear of the smile.
        for s in (-1, 1):
            self.stroke([(s*x,y,z) for x,y,z in [
                (0,.16,-.299),(.033,.166,-.295),(.067,.159,-.284),(.101,.156,-.269),
                (.13,.166,-.253),(.15,.183,-.243),(.155,.2,-.236),(.15,.211,-.232)]],
                [.023,.039,.043,.041,.033,.023,.013,.002], "41212a", "hair", 12)
        b((0,.214,-.291), (.093,.077,.085), "ffab7a", "skin", 22, 12, taper=.17)

    def cheek_panel(self, color, kind):
        """Shape both cheeks on one continuous oval, with a dip under the nose."""
        skids = self.key == "skids"
        centre = (0,.149,-.216) if skids else (0,.345,-.227)
        radii = (.254,.123,.193) if skids else (.216,.135,.083)
        self.ball(centre, radii, color, kind, 36, 16, power=.91)
        pos, normal, _, _ = self.surface[self.head, self.palette[kind]][-1]
        # Offset a whole vertical slice. Transform the analytic normals with
        # the inverse transpose of that same deformation.
        width = .143 if skids else .102
        depth = .053 if skids else .024
        x = pos[:,0] / width
        bell = depth * np.exp(-x*x)
        pos[:,1] -= bell
        normal[:,0] -= 2*x*bell/width * normal[:,1]
        normal[:] = unit(normal)

    def face(self):
        key = self.key
        self.active = self.head
        b = self.ball
        # Sculpt in local neck space. The cheek mask is a separate, shallow
        # volume on the hood, with the inset eyes pivoting on its surface.
        color, iris = {
            "lou": ("ffc58d", "1275bb"),
            "otto": ("e59a6c", "98582b"),
            "vince": ("ed9969", "884bc2"),
            "manny": ("ffb680", "1463bc"),
            "remy": ("904f36", "087981"),
            "porto": ("ffb880", "ac511d"),
            "pippa": ("ffbe91", "7544a0"),
            "skids": ("54c87c", "086561"),
            "shelby": ("ffbd54", "416c42"),
            "axle": ("a7d6cf", "147c82"),
            "banana": ("804032", "944721"),
            "baron": ("31824c", "bb381a"),
            "boo": ("fff8fc", "523265"),
            "hush": ("e83653", "165565"),
        }[key]
        cap = key in ("porto", "pippa")
        reptile = key in ("skids", "shelby", "axle")
        heavy = key in BIG and key not in PILOTS
        fur = "skin_fur" if key == "banana" else "skin"
        w, h, depth = 0.298, 0.276, 0.276
        y = 0.25
        eye_x, eye_y = 0.112, 0.268
        mouth_y = 0.137
        if cap:
            w, h, depth = 0.266, 0.222, 0.246
            y = 0.207
            eye_x, eye_y = 0.097, 0.202
            mouth_y = 0.105
        if heavy:
            w, h, depth = 0.342, 0.308, 0.296
            y = 0.285
            eye_x, eye_y = 0.124, 0.328
            mouth_y = 0.124
        if reptile:
            eye_x, eye_y = 0.119, 0.305
            mouth_y = 0.114
        if key in PILOTS:
            w, h, depth = .303, .298, .281
            eye_x, eye_y, mouth_y = .106, .30, .118
            if key == "lou":
                w, h, eye_x = .279, .325, .099
            elif key == "vince":
                w, eye_x = .288, .112
            elif key == "otto":
                w, eye_x, mouth_y = .321, .119, .111
        if key == "remy":
            w, h, depth = 0.321, 0.286, 0.282
            eye_x, eye_y, mouth_y = 0.113, 0.277, 0.126
        if key == "boo":
            w, h, depth = .352, .342, .334
            eye_x, eye_y, mouth_y = .075, .323, .223
        if key == "banana":
            eye_x, eye_y = .095, .35
        if key == "skids":
            eye_x, eye_y = .104, .357
        if key == "shelby":
            eye_x, eye_y = .105, .324
        if key == "axle":
            eye_x, eye_y = .105, .324

        if key == "hush":
            w, h, depth = .313, .333, .305
            eye_x, eye_y = .101, .292

        b(
            (0, y, 0),
            (w, h, depth),
            color,
            fur if key != "hush" else "fabric",
            32,
            20,
            power=0.928,
            taper=0.09,
        )
        if cap:
            # Rounded bell, scalloped gills, a piping roll and embroidered
            # petal rosettes. Each sits on the curved dome tangent.
            pink = key == "pippa"
            crown = "ed5591" if pink else "fff9ed"
            b((0,.393,.01), (.376,.069,.352), CREAM, "fabric", 36, 10, power=.86)
            b((0,.499,.013), (.396,.222,.367), crown, "fabric", 40, 20, power=.9)
            # Curved inlays reach into the cap, including on the rear view.
            for i in range(6):
                a = 2*pi*i/6
                b((.379*sin(a),.51,.013-.35*cos(a)), (.122,.116,.047),
                  "fff6e8" if pink else "eb2339", "fabric", 18, 10, turn=-a)
            if pink:
                for s in (-1, 1):
                    self.active = self.node("Wob_Braid" + str(s), (s * 0.29, 0.345, 0.064), self.head)
                    for j in range(4):
                        b(
                            (s * (0.041 * j + 0.015 * (-1) ** j), -0.071 * j, 0.014 * j),
                            (0.072 - 0.005 * j, 0.072, 0.064),
                            "d33474" if j % 2 else "ff80ae",
                            "hair",
                            12,
                            7,
                        )
                    b((s * 0.123, -0.244, 0.044), (0.054, 0.028, 0.06), GOLD, "metal", 10, 6)
                    b((s * 0.134, -0.295, 0.05), (0.068, 0.065, 0.062), crown, "hair", 12, 7)
                self.active = self.head
            else:
                b((0,.7,.014), (.131,.028,.128), "eb2339", "fabric", 20, 8)
        if key == "boo":
            # White ghost with a trailing tip and two short floating fins.
            self.stroke([(0,.22,.24),(0,.23,.32),(0,.265,.40),(0,.327,.445)],
                        [.139,.118,.07,.004], color, "skin", 16)
            for side in (-1, 1):
                b((side*.325,.177,0), (.126,.071,.086), color, "skin", 18, 10, tilt=side*.44)
        if key == "hush":
            # Padded hood, russet strap and the porcelain mask.
            b((0,.251,0), (.323,.065,.31), "965235", "fabric", 36, 10, power=.72)
            b((0,.449,.173), (.223,.119,.204), color, "fabric", 26, 14, tilt=.16)
            b((0,.247,-.208), (.273,.308,.129), "942133", "fabric", 36, 20)
            b((0,.249,-.228), (.266,.302,.132), "fffaf5", "plastic", 44, 26)
        if reptile or heavy:
            cheek = {
                "banana": "f1b072",
                "skids": "cef1a1",
                "baron": "ffcc78",
                "axle": "fff4d9",
                "shelby": "ffdf92",
            }[key]
            if key == "skids":
                self.cheek_panel("fff6db", fur)
                b((0,.222,-.316), (.181,.109,.147), "49c875", fur, 32, 18)
            elif key == "banana":
                b((0,.163,-.255), (.267,.153,.169), cheek, fur, 32, 16, power=.91)
            else:
                b((0,.166,-.251), (.269 if heavy else .239,.142,.168), cheek, fur, 28, 15, power=.9)
            if key == "banana":
                self.cheek_panel(cheek, fur)
                for s in (-1, 1):
                    b((s * 0.334, 0.274, 0.01), (0.109, 0.113, 0.062), "884032", fur, 16, 10)
                    b((s * 0.351, 0.277, -0.03), (0.062, 0.069, 0.038), "ed9160", fur, 12, 8)
                    for j in range(3):
                        b(
                            (s * (0.268 + 0.012 * j), 0.185 + 0.045 * j, -0.071),
                            (0.089, 0.092, 0.113),
                            "7e3d2c",
                            fur,
                            12,
                            8,
                            tilt=s * 0.45,
                        )

                b((0, 0.248, -0.416), (0.093, 0.044, 0.033), cheek, fur, 18, 10)
                for s in (-1, 1):
                    b(
                        (s * 0.041, 0.246, -0.449),
                        (0.017, 0.012, 0.008),
                        INK,
                        "mouth",
                        10,
                        6,
                        tilt=-s * 0.37,
                    )
                for j in range(3):
                    b(
                        (0.062 * (j - 1), 0.557 - 0.019 * j, -0.036),
                        (0.083, 0.141 - 0.013 * j, 0.088),
                        "90442b",
                        "hair",
                        14,
                        9,
                        tilt=-0.79, taper=.52,
                    )
            elif key == "skids":
                for side in (-1, 1):
                    b((side*.057,.267,-.444), (.014,.018,.008), "176d48", "mouth", 10, 6)
            else:
                for s in (-1, 1):
                    b(
                        (s * 0.072, 0.217, -0.41),
                        (0.014, 0.01, 0.007),
                        "974b35" if heavy else "447757",
                        "mouth",
                        10,
                        6,
                        tilt=-s * 0.38,
                    )
            if key == "baron":
                for s in (-1, 1):
                    self.stroke(
                        [
                            (s * 0.238, 0.418, 0.02),
                            (s * 0.315, 0.478, 0.02),
                            (s * 0.361, 0.55, 0.033),
                            (s * 0.368, 0.623, 0.044),
                            (s * 0.347, 0.682, 0.04),
                        ],
                        [0.078, 0.073, 0.054, 0.032, 0.003],
                        CREAM,
                        "skin",
                        16,
                    )
                    b((s * 0.293, 0.466, 0.022), (0.09, 0.046, 0.098), GOLD, "metal", 16, 8, tilt=-s * 0.76)
                    for j in range(3):
                        b(
                            (s * (0.29 - 0.021 * j), 0.249 + 0.048 * j, -0.148),
                            (0.054 - 0.005 * j, 0.038, 0.046),
                            "ca5229",
                            "skin",
                            12,
                            7,
                            tilt=s * 0.43,
                        )
                    b(
                        (s * 0.157, 0.143, -0.389),
                        (0.029, 0.054, 0.025),
                        CREAM,
                        "skin",
                        12,
                        8,
                        tilt=-s * 0.12,
                        taper=0.44,
                    )
                for j in range(7):
                    a = j * 0.46 - 0.42
                    b(
                        (0, 0.31 + 0.276 * cos(a), 0.284 * sin(a)),
                        (0.125 - 0.008 * j, 0.124, 0.126),
                        "b83327" if j % 2 else "e64c21",
                        "hair",
                        14,
                        9,
                        tilt=-0.24,
                    )
            if key == "skids":
                for j in range(5):
                    b(
                        (0, 0.266 + 0.249 * cos(j * 0.55), 0.264 * sin(j * 0.55)),
                        (0.074, 0.122 - 0.009 * j, 0.08),
                        "008576" if j % 2 else "00aa8c",
                        "skin",
                        14,
                        9,
                    )
                for s in (-1, 1):
                    for j in range(3):
                        b(
                            (s * (0.245 + 0.017 * j), 0.278 - 0.039 * j, -0.16 + 0.034 * j),
                            (0.028, 0.019, 0.029),
                            "c9ed80",
                            "skin",
                            10,
                            6,
                        )
            if key in ("axle", "shelby"):
                # Coordinated terrapin caps and shells, distinguished by colour.
                b((0,.485,-.151), (.241,.023,.168), SUITS[key], "fabric", 30, 8)
                b((0,.498,-.047), (.248,.076,.211),
                  "529fd4" if key == "axle" else "41ac81", "fabric", 30, 10)
                self.active = self.jacket
                b((0, 0.231, 0.172), (0.29, 0.266, 0.105), CREAM, "skin", 20, 12)
                b((0, 0.231, 0.197), (0.272, 0.248, 0.113), SUITS[key], "paint", 20, 12)
                self.active = self.head
        if key == "remy":
            # A single ivory bib curls up around the nose. Keep the brow clear
            # of the flight goggles so the expression reads at thumbnail size.
            b((0, .142, -.207), (.251, .142, .131), "edc58b", "skin", 28, 16, power=.89)
            b((0, .203, -.338), (.059, .036, .031), "462337", "plastic", 18, 10, taper=-.25)
            b((-.016, .216, -.365), (.013, .005, .004), "ffd6b5", "eye", 10, 5)
            # A continuous elastic strap and brass clasp read from the chase cam.
            strap = []
            for angle in np.linspace(0, 2 * pi, 49):
                # Follow the head section, climbing towards the lens mounts.
                level = .392 + .064 * max(0., cos(angle))
                v = (level - y) / h
                radial = (1 - v ** (2 / .928)) ** (.928 / 2)
                x = w * (1 - .09 * v) * sin(angle)
                z = -depth * cos(angle)
                strap.append((x * radial, level, z * radial))
            self.stroke(strap, .033, "12415d", "fabric", 10)
            b((0, .392, .277), (.051, .037, .012), GOLD, "metal", 12, 6, power=.54)
            b((0, .392, .287), (.031, .019, .008), "126374", "paint", 12, 6, power=.54)
            for s in (-1, 1):
                b((s*.292, .327, -.006), (.076, .08, .054), color, "skin", 18, 10)
                b((s*.3, .328, -.039), (.046, .049, .028), "793934", "skin", 14, 8)
                # Lenses lean back along the crown, with a rolled gold rim.
                for dy, dz, radius, shade, kind in [
                    (0, 0, .1, "12384d", "fabric"),
                    (.01, -.015, .096, GOLD, "metal"),
                    (.019, -.026, .074, "126292", "paint"),
                ]:
                    b((s*.111, .474+dy, -.164+dz), (radius, radius*.85, .046),
                      shade, kind, 18, 10, turn=-s*.28)
                b((s*.111-.019, .52, -.232), (.022, .009, .005), "9beeff", "eye", 10, 5, tilt=.42)
            b((0, .476, -.187), (.036, .018, .023), GOLD, "metal", 12, 6)
            for i in range(2):
                b((-.029+i*.063, .535, .017), (.052, .107-i*.03, .081),
                  "995034" if i else "b76b3f", "hair", 14, 9, tilt=-.87, taper=.52)
        # Raycast against the finished head once at bake time. Use a
        # narrow contact offset so markings do not detach in profile.
        verts, triangles = [], []
        for (node, material), parts in self.surface.items():
            if node != self.head:
                continue
            for positions, _, indices, _ in parts:
                triangles.extend((indices + len(verts)).tolist())
                verts.extend(positions.tolist())
        skin = BVHTree.FromPolygons(verts, triangles, all_triangles=True)

        def surface(x, y):
            hit = skin.ray_cast(Vector((x, y, -1.0)), Vector((0, 0, 1)))[0]
            if hit is None:
                raise ValueError((key, x, y))
            return hit.z

        # Decorative fittings follow the actual curvature of the completed sculpt.
        if key in ("axle", "shelby"):
            # Fan of shell panels wrapping around the rear of the jacket.
            self.active = self.jacket
            for angle in np.arange(6) * pi / 3:
                path = [(r*.272*cos(angle), .231+r*.248*sin(angle),
                         .197+.113*np.sqrt(1-r*r)) for r in np.linspace(.34,.97,9)]
                self.stroke(path, .009, "ffbb40", "paint")
            b((0,.231,.304), (.103,.094,.021), GOLD, "metal", 16, 7)
            b((0,.231,.319), (.081,.076,.016), SUITS[key], "paint", 16, 7)
            self.active = self.head
        for s in (-1, 1):
            # Gentle arch instead of a scowl. Separate catchlights and
            # dark lash line stay together throughout the blink.
            x = eye_x * s
            z = surface(x, eye_y) - 0.004
            self.active = self.node("Eye_L" if s < 0 else "Eye_R", (x, eye_y, z), self.head)
            if key == "hush":
                # Project a bevel onto the curved mask. The inner lip is
                # shaded under the top edge, with ivory bounce at the base.
                count = 32
                angle = np.arange(count) * 2*pi/count
                rings, shades = [], []
                for radius, lift, shade in [
                    (1.,.001,"c8bdba"),(.96,.005,"a5a0a6"),
                    (.91,.006,"413844"),(.87,.005,"211a25"),
                    (.56,.004,"181420"),(.24,.004,"12101a")]:
                    u = .074 * radius * np.cos(angle)
                    v = .104 * radius * np.sin(angle)
                    depth = [surface(x+dx,eye_y+dy)-z-lift for dx,dy in zip(u,v)]
                    rings.append(np.column_stack((u,v,depth)))
                    shades.append(tint(shade)*(1.-.39*np.sin(angle[:,None])))
                rings = np.array(rings)
                tangents = np.roll(rings,-1,axis=1)-np.roll(rings,1,axis=1)
                normals = unit(np.cross(np.gradient(rings,axis=0),tangents))
                i = np.arange(count*(len(rings)-1))
                j = i-i%count+(i+1)%count
                last = count*(len(rings)-1)
                fan = np.arange(1,count-1)+last
                faces = np.vstack([np.stack([i,i+count,j],1),
                                   np.stack([j,i+count,j+count],1),
                                   np.stack([np.full_like(fan,last),fan+1,fan],1)])
                self.add("mouth", rings.reshape(-1,3), normals.reshape(-1,3), faces, np.vstack(shades))
                self.active = self.head
                continue
            if key == "boo":
                self.nodes[self.active]["scale"] = [1.11,1.02,1.]
                iris = "4e385f"
                b((-.009,.021,-.027), (.011,.014,.004), "fffefa", "eye", 14, 8)
            if cap or key == "boo":
                # A slender iris keeps the dark oval readable in daylight.
                b((0,0,0), (.031,.055,.017), INK, "eye", 18, 12)
                b((0,-.003,-.008), (.027,.048,.014), iris, "eye", 18, 12)
                b((0,.004,-.014), (.024,.041,.013), "17131b", "eye", 16, 10)
                if cap:
                    b((-.006,.024,-.026), (.008,.012,.004), "fffdf3", "eye", 10, 6)
                b((.009,-.017,-.025), (.004,.006,.003), "ffceab", "eye", 8, 5)
                self.active = self.head
                continue
            wide = 1.17 if reptile or heavy else 1.12
            b((0, 0.005, 0.003), (0.059 * wide, 0.077, 0.028), INK, "mouth", 20, 12, turn=-s * 0.26)
            b((0, 0, -0.002), (0.057 * wide, 0.074, 0.03), "fff8e7", "eye", 20, 12, turn=-s * 0.26)
            for y1, z1, r, c in [
                (0, -0.023, 0.046, INK),
                (-0.003, -0.028, 0.041, iris),
                (0.005, -0.034, 0.032, "231c35"),
            ]:
                b((-s * 0.007, y1, z1), (r * wide, r * 1.32, 0.016), c, "eye", 18, 10, turn=-s * 0.21)
            b((-0.015 - s * 0.006, 0.028, -0.05), (0.014, 0.016, 0.006), "fffefd", "eye", 10, 7)
            b((0.013 - s * 0.008, -0.024, -0.048), (0.006, 0.007, 0.004), "ffebb3", "eye", 8, 5)
            if key in ("banana","shelby","skids","axle"):
                self.nodes[self.active]["scale"] = [.97,1.07,1.]
            if key in PILOTS:
                self.nodes[self.active]["scale"] = [1., 1.045, 1.]
            self.active = self.head
            if key not in ("porto", "pippa"):
                slope = .034 if key == "baron" else .005 if key == "banana" else .009
                path = []
                for t in np.linspace(-1, 1, 9):
                    u = x + s * t * 0.061
                    v = eye_y + (.079 if key in ("manny", "lou") else .098) + slope * t + 0.016 * (1 - t * t)
                    path.append((u, v, surface(u, v) - 0.005))
                brow = np.array([.002, .01, .014, .016, .016, .016, .014, .01, .002])
                if key in ("baron", "manny", "lou"):
                    brow *= 1.55
                self.stroke(
                    path,
                    brow,
                    "c73320" if key == "baron" else "391f26" if key in ("manny", "lou") else "542337" if key in PILOTS else "763921" if heavy or cap or key == "remy" else "235548",
                    "mouth",
                )
            if key in ("skids", "banana", "shelby", "axle"):
                continue
            bx = 0.151 if cap else 0.173
            by = eye_y - (0.156 if heavy else 0.136 if reptile else 0.069)
            for j in range(3):
                u = s * (bx + 0.022 * j - 0.018)
                v = by + 0.008 * (j % 2)
                b(
                    (u, v, surface(u, v) - 0.002),
                    (0.0085, 0.007, 0.006),
                    "f68268" if not reptile else "f8be58",
                    "skin",
                    8,
                    5,
                )
        if key == "boo":
            for side in (-1, 1):
                path = []
                for t in np.linspace(-1,1,11):
                    x = side*(.085+.063*t)
                    y = .405+.018*(1-t*t)+.007*t
                    path.append((x,y,surface(x,y)-.004))
                self.stroke(path, .002+.011*np.sin(np.linspace(0,pi,11)), "45304d", "mouth")
                x = side*.104
                b((x,.216,surface(x,.216)-.009), (.021,.029,.012),
                  CREAM, "skin", 16, 10, taper=-.45)
        if key == "hush":
            b((0,.106,surface(0,.106)-.003), (.021,.026,.01), "1a1520", "mouth", 20, 12)
            return
        # Curved smile ribbon wrapped around the muzzle, with a coral tongue.
        span = 0.108 if heavy else 0.095 if reptile else 0.071
        if key == "boo":
            span = .137
        if key == "banana":
            span = .123
        if key in ("shelby", "axle"):
            span = 0.073
        if key == "baron":
            span = 0.108
        if key in PILOTS:
            span = .09
        if key == "remy":
            span = .105
        if key == "pippa":
            span = 0.067
        if key not in PILOTS:
            span *= 1.12
        # The lip curves upward at both corners. A fine strip of ivory
        # enamel and an inset tongue keep the grin legible at race scale.
        for part, r, c in [
            ("lip", span, "571d32"),
            ("tongue", span * 0.63, "fb7770"),
            ("teeth", span * 0.78, CREAM),
        ]:
            if part == "teeth" and key in ("pippa", "boo", "shelby", "axle"):
                continue
            x = np.linspace(-r, r, 21)
            t = x / span
            top = (
                mouth_y
                + (0.012 if key in ("pippa", "boo") else 0.021) * t * t
                + (0.012 * t if key in ("baron", "banana") else 0.0)
            )
            bottom = top - (.79 if key == "boo" else .62) * span * (1.0 - t * t)
            if part == "tongue":
                top = bottom + (.39 if key == "boo" else .224) * span * (1.0 - (x / r) ** 2)
            if part == "teeth":
                bottom = top - (.28 if key == "banana" else .12) * span * (1.0 - (x / r) ** 2)
            offset = 0.004 if part == "lip" else 0.007
            points = np.array(
                [
                    (u, v, surface(u, v) - offset)
                    for q in np.linspace(0, 1, 5)
                    for u, v in zip(x, top * (1 - q) + bottom * q)
                ]
            )
            i = np.arange(84)
            i = i[i % 21 != 20]
            faces = np.vstack([np.stack((i, i + 1, i + 21), 1), np.stack((i + 1, i + 22, i + 21), 1)])
            # Bow the lip and tongue away from the cheek. Follow the actual
            # curved muzzle with the normals rather than a flat forward normal.
            grid = points.reshape(5, 21, 3)
            arch = np.sin(np.linspace(0, pi, 5))[:, None] * (1 - (x / r) ** 2)
            grid[:, :, 2] -= arch * (.003 if part == "tongue" else .0015)
            dy, dx = np.gradient(grid, axis=(0, 1))
            normals = unit(np.cross(dx, dy))
            normals[:, 0] = normals[:, 1]
            normals[:, -1] = normals[:, -2]
            self.add("mouth", points, normals.reshape(-1, 3), faces, tint(c))


def enamel(path):
    """Paint warm bounce, cool occlusion and iris depth into glTF COLOR_0.

    This operates on the final local normals (after decimation). Only
    reflected colour is baked. Key, camera rim, fog and shadow response
    remain live on the game's packed material, including at night.
    """
    raw = bytearray(path.read_bytes())
    length = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20 : 20 + length])

    def array(index, dtype, components):
        a = doc["accessors"][index]
        offset = 28 + length + doc["bufferViews"][a["bufferView"]]["byteOffset"]
        return np.frombuffer(raw, dtype, a["count"] * components, offset).reshape(-1, components)

    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            kind = doc["materials"][prim["material"]]["name"].split("_")[0]
            attr = prim["attributes"]
            pigment = array(attr["COLOR_0"], "<u2", 4)[:, :3]
            n = array(attr["NORMAL"], "<f4", 3)
            xyz = array(attr["POSITION"], "<f4", 3)
            rgb = pigment / 65535.0
            rgb = np.where(rgb < 0.0031308, 12.92 * rgb, 1.055 * rgb ** (1 / 2.4) - 0.055)
            peak = rgb.max(axis=1, keepdims=True)
            floor = rgb.min(axis=1, keepdims=True)
            if node["name"].startswith("Eye_"):
                # A bright lower iris, ink pupil and cool upper eyelid.
                t = np.clip(0.49 - xyz[:, 1:2] * 9.0, 0.0, 1.0)
                chroma = np.clip((peak - floor - 0.06) * 7.0, 0.0, 1.0)
                ink = np.clip((0.32 - peak) * 6.0, 0.0, 1.0)
                rgb = rgb * (0.81 + 0.43 * t * chroma + 0.15 * (1.0 - chroma))
                rgb = rgb * (1.0 - 0.39 * ink) + np.array([0.005, 0.017, 0.066]) * ink
                rgb += np.array([0.01, 0.047, 0.078]) * t * chroma
                rgb += np.array([0.006, 0.022, 0.053]) * np.clip((floor - 0.54) * 3.0, 0.0, 1.0)
            elif kind in ("fabric", "skin", "hair", "plastic"):
                # Wide shadow planes with peach bounce around the chin.
                down = np.clip(-n[:, 1:2], 0.0, 1.0)
                edge = (1.0 - np.abs(n[:, 2:3])) ** 3
                rgb = peak + (rgb - peak) * (1.14 if kind == "fabric" else 1.085)
                rgb *= 1.0 - down * [0.145, 0.214, 0.112]
                rgb += down * [0.036, 0.005, 0.045]
                rgb += edge * np.clip(1.0 + n[:, 1:2], 0.0, 1.0) * [0.098, 0.054, 0.018]
                if node["name"] == "Head":
                    # Cool reflected sky underneath brows and hat brims.
                    high = np.clip((xyz[:, 1:2] - 0.255) * 6.0, 0.0, 1.0)
                    rgb *= 1.0 - high * down * [0.11, 0.055, 0.018]
                    if kind == "skin":
                        blush = np.exp(
                            -(((np.abs(xyz[:, 0:1]) - 0.163) / 0.071) ** 2)
                            - ((xyz[:, 1:2] - 0.165) / 0.047) ** 2
                        )
                        blush *= np.clip(-xyz[:, 2:3] * 6.0, 0.0, 1.0)
                        rgb = rgb * (1.0 - 0.17 * blush) + np.array([1.0, 0.38, 0.24]) * 0.17 * blush
            rgb = np.clip(rgb, 0.0, 1.0)
            pigment[:] = np.rint(
                np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4) * 65535
            )
    path.write_bytes(raw)


def original_faces(model):
    # Half-width, opening, and corner lift in neck space. Preserve the original
    # lip topology and wrap the expanded grin around the cheek surface.
    smiles = {
        "juke": (1.19, 1.36, -.007), "vela": (1.07, 1.32, .006),
        "brick": (1.10, 1.20, -.007), "riva": (1.16, 1.32, .006),
        "sorrel": (1.12, 1.35, .005), "pella": (1.13, 1.4, .009),
        "cedar": (1.03, 1.16, -.005), "pip": (1.17, 1.30, .006),
        "mochi": (1.09, 1.44, -.006), "rook": (1.15, 1.34, .011),
        "sol": (1.28, 1.25, -.004), "bram": (1.16, 1.23, .005),
    }
    if model.key not in smiles:
        return
    shells = []
    for (node, mat), parts in model.surface.items():
        if node == model.head and model.materials[mat]["name"].startswith("skin"):
            shells.extend(BVHTree.FromPolygons(p, f, all_triangles=True) for p, _, f, _ in parts)
    width, height, lift = smiles[model.key]
    for points, normals, _, _ in model.surface[model.head, model.palette["mouth"]]:
        top = points[:23, 1].copy()
        u = np.tile(np.linspace(-1., 1., 23), len(points)//23)
        points[:, 0] *= width
        points[:, 1] += (height-1.) * (points[:, 1] - np.resize(top, len(u))) + lift*u
        for pos, normal in zip(points, normals):
            hits = [tree.ray_cast(Vector((pos[0], pos[1], -1)), Vector((0,0,1))) for tree in shells]
            hit, n, _, _ = min((h for h in hits if h[0] is not None), key=lambda h:h[3])
            pos[2] = hit.z - .006
            normal[:] = unit(np.array(n)*.36 - [0.,0.,1.])


def bake(source):
    star = source.name != "pit.glb"
    key = source.stem.split()[0] if star else source.parent.name
    target = Path("assets/drivers") / (source.stem.replace(" ", "_") if star else key)
    target.mkdir(exist_ok=True)
    model = Cast(key)
    if key == "remy":
        model.uniform()
        model.face()
    elif star:
        if key != "boo":
            model.uniform()
        if key in CUSTOM:
            model.face()
            if key in PILOTS:
                model.speedway()
        else:
            model.inherit(source, True)
        scene = Path("assets/drivers/juke/driver.tscn").read_text().split("energy")[0]
        tempo = 0.94 if key in BIG else 1.09 if key in SMALL else 1.0
        (target / "driver.tscn").write_text(
            scene.replace("/juke/", f"/{target.name}/") + f"energy = {tempo}\ntempo = {tempo}\n"
        )
    else:
        model.inherit(source)
    if key not in CUSTOM:
        fit_eyes(model)
    if key in ("princess", "duchess", "stella"):
        fit_royal_face(model)
    original_faces(model)
    gear(model, SUITS[key])
    if key != "boo":
        model.gloves()
        model.collar()
    model.save(target / "pit.glb")
    enamel(target / "pit.glb")


if __name__ == "__main__":
    root, *names = sys.argv[sys.argv.index("--") + 1 :]
    for source in sorted(
        [*Path(root).glob("drivers/*/pit.glb"), *Path(root).glob("models/racers/* *.glb")]
    ):
        if not names or source.parent.name in names or source.stem.split()[0] in names:
            bake(source)
