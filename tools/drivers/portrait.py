"""Bake the drivers in Blender 4.3.2. Run at the project root.

Supply unpainted GLBs (the originals are in commit 4387ee1).
  git archive 4387ee1 assets/drivers assets/models/racers | tar -x -C /tmp/base
  blender -b --python-exit-code 1 -P tools/drivers/portrait.py -- /tmp/base/assets
To rebuild a selection, append short lowercase names e.g. remy manny.
The glTF writer preserves the pivot hierarchy and original normals, even on
animated cloth. Only these unskinned, translation/rotation/scale rigs are supported.
"""

import json
import math
from pathlib import Path
import struct
import sys

import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-8)


def tint(hex_code):
    return np.array(list(bytes.fromhex(hex_code))) / 255.0


class Portrait:
    def __init__(self, path):
        file = path.read_bytes()
        (length,) = struct.unpack_from("<I", file, 12)
        self.doc = json.loads(file[20 : 20 + length])
        self.data = file[28 + length :]
        self.nodes = self.doc["nodes"]
        self.materials = self.doc["materials"]
        self.key = path.parent.name if path.name == "pit.glb" else path.stem.split()[0]
        self.parts = {}
        self.transforms = {}
        self.head = set()
        self.eyes = {}
        assert not any("_portrait" in m["name"] for m in self.materials), "Use an unpainted master"
        for node in self.doc["scenes"][0]["nodes"]:
            self.collect(node, Matrix.Identity(4), False)

    def array(self, index):
        accessor = self.doc["accessors"][index]
        view = self.doc["bufferViews"][accessor["bufferView"]]
        assert "byteStride" not in view
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        dtype = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[accessor["componentType"]]
        return (
            np.frombuffer(
                self.data,
                dtype,
                accessor["count"] * 3 if accessor["type"] == "VEC3" else accessor["count"],
                offset,
            )
            .reshape(-1, 3)
            .copy()
        )

    def collect(self, i, parent, head):
        node = self.nodes[i]
        assert "matrix" not in node
        q = node.get("rotation", (0, 0, 0, 1))
        local = Matrix.LocRotScale(
            Vector(node.get("translation", (0, 0, 0))),
            Quaternion((q[3], *q[:3])),
            Vector(node.get("scale", (1, 1, 1))),
        )
        xf = parent @ local
        if node["name"] == "Head":
            xf = Matrix.Identity(4)
            head = True
        if head:
            self.head.add(i)
        if node["name"] in ("Eye_L", "Eye_R"):
            self.eyes[node["name"]] = i
        if "mesh" in node:
            self.transforms[i] = np.array(xf)
            parts = []
            for part in self.doc["meshes"][node["mesh"]]["primitives"]:
                assert set(part["attributes"]) == {"POSITION", "NORMAL"}
                parts.append(
                    [
                        part["material"],
                        self.array(part["attributes"]["POSITION"]),
                        self.array(part["attributes"]["NORMAL"]),
                        self.array(part["indices"]),
                        None,
                    ]
                )
            self.parts[i] = parts
        for child in node.get("children", []):
            self.collect(child, xf, head)

    def paint(self):
        # A short cosine-weighted hemisphere keeps shadow in folds, behind
        # ears and under visors. Separate moving parts from the jacket and
        # ignore eyes so blinks never leave dark sockets on the face.
        pieces, coords, normals, faces = [], [], [], []
        count = 0
        for i in self.head.difference(self.eyes.values()):
            if i not in self.parts:
                continue
            xf = self.transforms[i]
            for part in self.parts[i]:
                _, pos, nrm, tris, _ = part
                coords.append(pos @ xf[:3, :3].T + xf[:3, 3])
                normals.append(unit(nrm @ np.linalg.inv(xf[:3, :3])))
                faces.append(tris.astype(int) + count)
                pieces.append(part)
                count += len(pos)
        xyz, nrm, tris = map(np.vstack, (coords, normals, faces))
        bvh = BVHTree.FromPolygons(xyz.tolist(), tris.tolist(), all_triangles=True)
        ns = 32
        j = np.arange(ns)
        a = j * (math.pi * (3 - math.sqrt(5)))
        r = np.sqrt((j + 0.5) / ns)
        samples = [
            Vector(v) for v in np.column_stack([np.cos(a) * r, np.sin(a) * r, np.sqrt(1 - r * r)])
        ]
        shade = np.zeros(count)
        for j, (x, n) in enumerate(zip(xyz, nrm)):
            up = Vector(n)
            if up.length < 0.1:
                continue
            tangent = up.to_track_quat("Z", "Y")
            start = Vector(x) + up * 0.0025
            for ray in samples:
                d = bvh.ray_cast(start, tangent @ ray, 0.155)[3]
                if d is not None:
                    shade[j] += (1 - d / 0.155) / ns
        src = tris.ravel()
        dst = np.roll(tris, 1, axis=1).ravel()
        # Smooth the sampling noise along each continuous surface.
        shade = 0.56 * shade + 0.44 * np.bincount(src, shade[dst], minlength=count) / np.maximum(
            1, np.bincount(src, minlength=count)
        )
        start = 0
        for part in pieces:
            end = start + len(part[1])
            name = self.materials[part[0]]["name"]
            value = shade[start:end, None]
            rgb = 1.0 - np.minimum(0.58, value * 0.8)
            rgb = rgb * np.array([1.0, 0.99, 0.99])
            if name.startswith("skin_") and "fur" not in name:
                rgb = 1.0 - np.minimum(0.56, value * np.array([0.64, 0.83, 0.88]))
            part[4] = rgb
            start = end

    def write(self, path):
        d = self.doc
        data = bytearray()
        d["accessors"], d["bufferViews"] = [], []

        def store(values, pos=False, colors=False):
            data.extend(bytes(-len(data) % 4))
            if colors:
                linear = np.where(values <= 0.04045, values / 12.92, ((values + 0.055) / 1.055) ** 2.4)
                values = np.column_stack([linear, np.ones(len(values))])
                raw, comp, kind = np.rint(values.clip(0, 1) * 65535).astype("<u2"), 5123, "VEC4"
            elif values.dtype.kind == "f":
                raw, comp, kind = values.astype("<f4"), 5126, "VEC3"
            else:
                assert values.max() < 65535
                raw, comp, kind = values.astype("<u2").ravel(), 5123, "SCALAR"
            acc = dict(bufferView=len(d["bufferViews"]), componentType=comp, count=len(raw), type=kind)
            if pos:
                acc.update(min=raw.min(axis=0).tolist(), max=raw.max(axis=0).tolist())
            if colors:
                acc["normalized"] = True
            d["accessors"].append(acc)
            d["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=raw.nbytes))
            data.extend(raw.tobytes())
            return len(d["accessors"]) - 1

        meshes = {}
        for i, parts in self.parts.items():
            idx = self.nodes[i]["mesh"]
            if idx in meshes:
                continue
            meshes[idx] = True
            out = []
            for mat, pos, nrm, tri, rgb in parts:
                attr = dict(POSITION=store(pos, pos=True), NORMAL=store(nrm))
                if rgb is not None:
                    attr["COLOR_0"] = store(rgb, colors=True)
                out.append(dict(attributes=attr, indices=store(tri), material=mat))
            d["meshes"][idx]["primitives"] = out
        assert len(meshes) == len(d["meshes"])
        for mat in self.materials:
            mat["name"] += "_portrait"
        data.extend(bytes(-len(data) % 4))
        d["buffers"] = [dict(byteLength=len(data))]
        hdr = json.dumps(d, separators=(",", ":")).encode()
        hdr += b" " * (-len(hdr) % 4)
        path.write_bytes(
            struct.pack("<4sIII4s", b"glTF", 2, 28 + len(hdr) + len(data), len(hdr), b"JSON")
            + hdr
            + struct.pack("<I4s", len(data), b"BIN\0")
            + data
        )


# Half-width and height in millimetres, iris colour, lid cant, face width/height.
# The fitted coordinates differ across the two groups of rigs.
STYLE = {
    "juke": (49, 53, "bd6629", 0.10, 0.98, 1.02),
    "vela": (51, 56, "495ccc", 0.13, 0.99, 1.01),
    "brick": (59, 62, "ee822a", 0.23, 1.02, 1.00),
    "riva": (49, 52, "348976", 0.14, 1.00, 1.02),
    "sorrel": (43, 49, "93802e", 0.09, 1.01, 1.00),
    "pella": (47, 54, "47814b", 0.06, 1.04, 1.06),
    "marlo": (58, 64, "36679b", 0.06, 1.00, 1.02),
    "cedar": (58, 61, "388955", 0.10, 1.01, 1.01),
    "pip": (51, 55, "b5572e", 0.02, 1.02, 1.05),
    "mochi": (49, 55, "80539c", 0.04, 1.06, 1.06),
    "rook": (61, 68, "289eab", 0.16, 1.01, 1.01),
    "sol": (54, 57, "c57329", 0.11, 1.03, 1.04),
    "remy": (68, 50, "bf6b27", 0.11, 0.97, 1.00),
    "lumi": (71, 73, "ae6620", 0.14, 1.01, 1.01),
    "bram": (54, 56, "84723c", 0.05, 1.04, 1.03),
    "zuzu": (55, 59, "ae6129", 0.07, 1.02, 1.06),
    "manny": (38, 40, "31668a", 0.11, 1.06, 1.07),
    "lou": (35, 43, "3a835a", 0.03, 1.05, 1.06),
    "princess": (39, 42, "3683bc", 0.14, 1.07, 1.06),
    "duchess": (38, 41, "399184", 0.12, 1.07, 1.06),
    "porto": (36, 42, "825433", 0.02, 1.13, 1.13),
    "skids": (57, 68, "227b7a", 0.09, 1.02, 1.01),
    "baron": (54, 52, "df7037", 0.25, 1.02, 1.02),
    "banana": (55, 57, "a2581f", 0.16, 1.02, 1.01),
    "shelby": (73, 98, "317e8b", 0.06, 1.00, 1.00),
    "boo": (50, 60, "8655ae", 0.02, 1.00, 1.00),
    "axle": (49, 56, "388c9f", 0.10, 1.02, 1.02),
    "hush": (54, 71, "257591", 0.07, 1.00, 1.00),
    "pippa": (36, 42, "875089", 0.06, 1.13, 1.13),
    "otto": (42, 43, "964525", 0.18, 1.06, 1.06),
    "vince": (37, 43, "697939", 0.19, 1.05, 1.06),
    "stella": (39, 44, "308795", 0.08, 1.07, 1.06),
}


def eye(key, side, axis, pivot, face):
    """Project curved eyes onto the actual face. The lower lid rises towards
    the iris as the cheek rounds, and the upper lid shades the pupil."""
    width, height, hue, cant, _, _ = STYLE[key]
    width, height = width * 0.00096, height * 0.00086
    if key in ("boo", "hush", "shelby", "lumi"):
        height *= 1.12
    angle = np.arange(24) * (-math.tau / 24)
    u, v = np.cos(angle), np.sin(angle)
    dark = tint("361f26")
    iris = tint(hue) * 0.92 + tint("764039") * 0.12
    gaze = 0.13
    spread = 0.69
    if key in ("boo", "hush", "pippa", "porto", "pella", "mochi"):
        spread, gaze = 0.82, 0.08
    if key in ("remy", "shelby"):
        spread = 0.63
        gaze = 0.105
    if key == "remy":
        height *= 1.19
        width *= 1.035
    turn = 0.36 if key not in ("shelby", "skids", "hush", "axle") else 0.22
    rotation = axis @ np.array(Matrix.Rotation(-side * turn, 3, "Y"))

    # Fit a local quadratic patch through samples on the face. Limit the
    # influence of nearby details like brows, glasses and the nose.
    def terms(x, y):
        return np.column_stack([np.ones_like(x), x, y, x * x, y * y, x * y])

    sample_x, sample_y = np.meshgrid(np.linspace(-1, 1, 7), np.linspace(-1, 1, 7))
    samples = terms(sample_x.ravel(), sample_y.ravel())
    distances = []
    for _, x, y, *_ in samples:
        start = pivot + rotation @ [width * x, height * y, -0.045]
        d = face.ray_cast(Vector(start), Vector(rotation[:, 2]), 0.11)[3]
        distances.append(0.016 if d is None else d - 0.045)
    mask = np.abs(np.array(distances) - 0.013) < 0.025
    fit = [0.012, 0.0, 0.0, 0.005, 0.005, 0.0]
    for tolerance in (0.009, 0.005):
        if mask.sum() > 15:
            fit = np.linalg.lstsq(samples[mask], np.array(distances)[mask], rcond=None)[0]
            mask = np.abs(samples @ fit - distances) < tolerance
    if key in ("shelby", "skids"):
        fit = [0.005, side * 0.008, 0.002, 0.014, 0.012, 0.0]
    coords, normals, triangles, colors = [], [], [], []
    depth = min(width * 0.34, 0.018)

    def ring(x, y, color, lift=0.0, rim=0.0):
        tilt = side * cant * x
        # A rounded upper arch, flatter lower edge and a short outer corner.
        amount = 0.31 if key not in ("hush", "boo", "shelby", "lumi") else 0.17
        y = y + amount * np.maximum(0.0, -y) ** 2 + tilt
        x = x * (1.0 + 0.11 * y * y)
        z = terms(x, y) @ fit - 0.004 - depth * (1.0 - x * x - y * y) - lift + rim
        coords.extend(np.column_stack([x * width, y * height, z]))
        normals.extend(np.column_stack([x * 0.63, y * 0.66, -np.ones_like(y)]))
        colors.extend(np.broadcast_to(color, (len(x), 3)))
        first = len(coords) - len(x)
        if len(x) > 1:
            for j in range(len(x)):
                a, b = first + j, first + (j + 1) % len(x)
                if first == 1 or lift:
                    triangles.append((first - 1, a, b))
                else:
                    triangles.extend(((a - 24, a, b), (a - 24, b, b - 24)))

    ring(np.zeros(1), np.zeros(1), tint("231924"))
    for radius, color in (
        (0.59, tint("281b24")),
        (0.63, iris * 0.75),
        (0.845, iris * 1.03),
        (0.97, dark),
        (1.0, dark),
    ):
        x = radius * spread * u - side * gaze
        y = radius * 0.95 * v
        shade = (0.87 - 0.42 * v + 0.046 * np.cos(11 * angle))[:, None] if 0.6 < radius < 0.95 else 1.0
        ring(x, y, color * shade)
    sclera = tint("fcedd9") if key not in ("hush", "boo") else tint("30263c")
    lid = np.maximum(v, 0.0)[:, None]
    for mix in (0.10, 0.66, 0.97):
        x = u * (spread * (1 - mix) + mix) - side * gaze * (1 - mix)
        y = v * (0.95 * (1 - mix) + mix)
        ring(x, y, sclera * (0.97 - 0.30 * lid**2))
    color = sclera * (1.0 - np.clip(lid * 6, 0, 1)) + dark * np.clip(lid * 6, 0, 1)
    ring(u, v, color)
    ring(u * 1.025, v * (1.024 + 0.155 * np.maximum(v, 0)), color)
    ring(u * 1.03, v * 1.06, color, rim=0.012)
    for x, y, radius, glint in ((0.234, 0.39, 0.198, "fff9ed"), (-0.24, -0.29, 0.076, "d4e7ee")):
        x -= side * gaze
        ring(np.array([x]), np.array([y]), tint(glint), 0.002)
        ring(x + radius * u[::2], y + radius * width / height * v[::2], tint(glint), 0.0016)
    return (
        np.array(coords) @ rotation.T,
        unit(np.array(normals) @ rotation.T),
        np.array(triangles),
        np.array(colors),
    )


def sculpt(obj, axis, origin):
    """Use a local frame through both eyes so the sculpt follows the posing
    of the seated heads. Warp adjoining surfaces together, including smiles."""
    key = obj.key
    mechanics = key in ("manny", "lou", "vince", "otto")
    people = mechanics or key in ("juke", "vela", "sorrel", "riva", "princess", "duchess", "stella")
    for i in obj.head.difference(obj.eyes.values()):
        if i not in obj.parts:
            continue
        xf = obj.transforms[i]
        for part in obj.parts[i]:
            mat, pos, normal, _, rgb = part
            name = obj.materials[mat]["name"]
            xyz = (pos @ xf[:3, :3].T + xf[:3, 3] - origin) @ axis
            x, y, z = xyz.T
            # Round the bridge into a smaller button nose. Only the projecting
            # skin vertices are moved, leaving the moustache and eye line fixed.
            if mechanics and name == "skin_ffc49f":
                amount = np.clip((-z - 0.005) / 0.058, 0.0, 1.0)
                x *= 1.0 - 0.14 * amount
                z += 0.027 * amount
                y += (-0.052 - y) * 0.19 * amount
            if people:
                # Fuller cheekbones blending into a narrower jaw.
                depth = np.clip((0.24 - z) / 0.21, 0.0, 1.0)
                x *= 1.0 + depth * (
                    0.028 * np.exp(-(((y + 0.06) / 0.045) ** 2))
                    - 0.09 * np.clip((-y - 0.10) / 0.16, 0.0, 1.0)
                )
            if key in ("skids", "axle", "banana", "baron"):
                # Shorten the projecting muzzle and lift the corners of the grin.
                z += np.clip(-z - 0.035, 0.0, 0.27) * 0.14
                y += np.clip(-z / 0.14, 0.0, 1.0) * np.minimum(x * x, 0.025) * 0.4
            if mechanics and (
                (name.startswith("fabric_") and name != "fabric_ed9674") or name == "metal_b69453"
            ):
                # Lower the peak of the crown and give the visor a rolled edge.
                y -= 0.21 * np.maximum(y - 0.13, 0)
                y += np.clip(-z / 0.13, 0, 1) * (0.011 - 0.032 * (x / 0.22) ** 2)
                z += 0.19 * np.minimum(-z, 0.22).clip(0)
            if key == "marlo" and z.min() < -0.09:
                amount = np.clip((-z + 0.01) / 0.08, 0, 1)
                y += amount * (0.029 * (x / 0.16) ** 2 - 0.005)
                z += amount * 0.018
            if key == "lumi" and name in ("paint_ffbe32", "fabric_ffbe32"):
                y += 0.009 * (x / 0.052) ** 2
                rgb *= [1, 0.76, 0.57] if name.startswith("fabric") else [1, 0.96, 0.92]
            if key == "hush" and name == "plastic_bisque":
                edge = np.clip((x / 0.26) ** 2 + (y / 0.25) ** 2, 0, 1)
                rgb *= 1 - edge[:, None] * np.array([0.054, 0.135, 0.154])
            if key == "zuzu" and name == "eye_372637":
                y += np.clip((-y - 0.078) / 0.025, 0, 1) * (0.012 * (x / 0.063) ** 2 - 0.003)
            part[1] = (xyz @ axis.T + origin - xf[:3, 3]) @ np.linalg.inv(xf[:3, :3]).T
            # Warm, localized cheek colour and soft bronze undertones.
            if name.startswith("skin_") and "fur" not in name:
                cheek = np.exp(
                    -(((np.abs(x) - 0.144) / 0.082) ** 2) - ((y + 0.078) / 0.069) ** 2 - (z / 0.16) ** 2
                )
                if people or key in ("porto", "pippa", "pella", "pip"):
                    rgb *= 1.0 - cheek[:, None] * np.array([0.012, 0.25, 0.24])
                    rgb *= [0.997, 0.955, 0.926]
            if name.startswith("hair_") or "fur" in name:
                # A darker root at the lower edge of each lock.
                light = np.clip(0.6 + 0.4 * normal[:, 1] + 0.62 * y, 0.0, 1.0)[:, None]
                rgb *= [0.68, 0.60, 0.64] + light * np.array([0.41, 0.45, 0.395])
            if name.startswith("fabric_"):
                rgb *= [0.95, 0.94, 0.94] + 0.07 * normal[:, 1, None]
                if mechanics and name not in ("fabric_ed9674", "fabric_fff1da"):
                    rgb *= 1.0 - np.exp(-(((y - 0.099) / 0.047) ** 2))[:, None] * np.array(
                        [0.19, 0.23, 0.19]
                    )
            if key == "boo" and name.startswith("fabric_fff8ee"):
                rgb *= 1.0 - np.clip(0.54 - y * 1.8, 0.0, 1.0)[:, None] * np.array([0.20, 0.17, 0.045])
            if key == "axle" and name.startswith("skin_fff1da"):
                rgb *= [0.93, 0.93, 0.99]
            if key == "lumi":
                rgb *= [0.92, 0.95, 0.98]
            if key == "remy" and name.startswith("skin_fur"):
                rgb *= [1.09, 1.02, 0.93]


def brows(obj, axis, face, material):
    """Follow each brow ridge with a tapered arc in the head mesh. This
    stays independent of the animated eyelids, including during a wink."""
    style = {
        "manny": ("56302a", 0.06),
        "lou": ("533026", -0.09),
        "vince": ("382134", 0.18),
        "otto": ("472430", 0.23),
        "princess": ("915337", -0.06),
        "duchess": ("913926", 0.03),
        "stella": ("7a655f", -0.08),
        "axle": ("635440", 0.07),
        "boo": ("8e6c8c", -0.13),
    }
    if obj.key not in style:
        return
    pigment, tilt = style[obj.key]
    width, height = np.array(STYLE[obj.key][:2]) * 0.001
    target = next(i for i in obj.head if obj.nodes[i]["name"] == "Geometry")
    for side, name in [(-1, "Eye_L"), (1, "Eye_R")]:
        pivot = obj.transforms[obj.eyes[name]][:3, 3]
        if side == -1 and obj.key == "duchess":
            pivot = pivot - axis[:, 1] * 0.015
        vertices, indices = [], []
        for j in range(11):
            t = j * 0.2 - 1
            x = width * side * t * 0.91
            y = height * (1.16 + 0.28 * (1 - t * t) + tilt * t)
            start = pivot + axis @ [x, y, -0.014]
            hit = face.ray_cast(Vector(start), Vector(axis[:, 2]), 0.15)[0]
            if hit is None:
                break
            radius = height * (0.2 if obj.key in ("manny", "lou", "vince", "otto") else 0.116)
            thick = radius * (1 - 0.9 * t * t) * (1.0 - 0.45 * t)
            for s in (-1, 0, 1):
                vertices.append(
                    np.array(hit) + axis @ [0, thick * s, -0.004 - 0.6 * thick * (1.0 - s * s)]
                )
            if j:
                for a in (3 * j - 3, 3 * j - 2):
                    indices += [(a, a + 1, a + 3), (a + 1, a + 4, a + 3)]
        if len(vertices) == 33:
            verts = np.array(vertices) - obj.transforms[target][:3, 3]
            triangles = np.array(indices)[:, ::side]
            normal = np.tile(-axis[:, 2], (33, 1))
            obj.parts[target].append(
                [material, verts, normal, triangles, np.tile(tint(pigment), (33, 1))]
            )


# Half width, jaw opening, lift at one corner and central lip height in mm.
# Negative openings are closed, asymmetric grins.
GRINS = {
    "remy": (119, 86, 5, -161),
    "axle": (133, -21, 11, -240),
    "banana": (132, 61, -9, -246),
    "baron": (111, -20, 11, -262),
    "boo": (86, 60, -3, -132),
    "bram": (74, 34, 4, -118),
    "brick": (122, 53, 6, -144),
    "cedar": (139, -21, 13, -140),
    "duchess": (49, 37, 6, -109),
    "juke": (74, 44, -4, -110),
    "lou": (60, 37, -5, -160),
    "manny": (62, 47, 3, -156),
    "mochi": (61, 38, 2, -73),
    "otto": (64, 37, 8, -171),
    "pella": (65, -17, 4, -82),
    "pip": (71, 48, 0, -74),
    "pippa": (47, 41, 2, -50),
    "porto": (49, 43, -3, -50),
    "princess": (46, 33, 0, -105),
    "riva": (77, 51, 11, -87),
    "rook": (83, -17, 8, -130),
    "shelby": (161, 64, 6, -204),
    "skids": (117, 56, -6, -271),
    "sol": (71, 40, -4, -102),
    "sorrel": (79, -19, 9, -98),
    "stella": (45, -15, -3, -114),
    "vela": (73, 41, 3, -85),
    "vince": (64, -17, 5, -171),
}


def islands(triangles):
    """Parts sharing a material can include the nose, smile and freckles."""
    edges = {}
    for a, b, c in triangles.tolist():
        edges.setdefault(a, []).extend((b, c))
        edges.setdefault(b, []).append(c)
        edges.setdefault(c, []).append(a)
    while edges:
        pending = [next(iter(edges))]
        found = []
        while pending:
            v = pending.pop()
            if v in edges:
                pending.extend(edges.pop(v))
                found.append(v)
        yield found


def clean_face(obj, axis, origin):
    key = obj.key
    for i in obj.head.difference(obj.eyes.values()):
        if i not in obj.parts or obj.nodes[i]["name"] not in ("Geometry", "Wob_Grin"):
            continue
        xf = obj.transforms[i]
        for part in obj.parts[i][:]:
            mat, pos, norm, tri, _ = part
            name = obj.materials[mat]["name"]
            if obj.nodes[i]["name"] == "Wob_Grin":
                obj.parts[i].remove(part)
                continue
            if name in ("mouth_86585b", "mouth_9a5551", "mouth_88624b"):
                obj.parts[i].remove(part)
                continue
            blush = name in (
                "skin_edac92",
                "fabric_ec8266",
                "fabric_ed6c2f",
                "fabric_cf813f",
                "fabric_f76d84",
                "fabric_ffbe32",
            )
            line = key in GRINS and name in ("eye_372637", "eye_453334")
            if not (line or blush):
                continue
            xyz = (pos @ xf[:3, :3].T + xf[:3, 3] - origin) @ axis
            keep = np.ones(len(pos), dtype=bool)
            for indices in islands(tri):
                points = xyz[indices]
                x, y, z = points.mean(axis=0)
                if blush and 20 < len(indices) < 45 and abs(x) > 0.1 and y < 0 and z < 0.09:
                    keep[indices] = False
                if (
                    line
                    and y < -0.065
                    and z < 0
                    and (np.ptp(points[:, 0]) > 0.13 or len(indices) <= 12)
                ):
                    keep[indices] = False
            if not keep.any():
                obj.parts[i].remove(part)
            elif not keep.all():
                part[1:] = [pos[keep], norm[keep], (keep.cumsum() - 1)[tri[keep[tri[:, 0]]]], None]


def grin(obj, axis, origin, face, mat):
    """Taper the lip into dimples and wrap the colour bands around the muzzle."""
    if obj.key not in GRINS:
        return
    anchor = "Wob_Grin" if obj.key == "remy" else "Geometry"
    target = next(i for i in obj.head if obj.nodes[i]["name"] == anchor)
    width, height, tilt, base = np.array(GRINS[obj.key]) * 0.001
    closed = height < 0
    teeth = obj.key in ("juke", "banana", "brick", "manny", "riva", "sol")
    rows = (
        [(0, "5e3238"), (0.35, "371d29"), (0.66, "41222d"), (1, "944a40")]
        if closed
        else [
            (0, "633036"),
            (0.095, "341824"),
            (0.11, "ffe7cd" if teeth else "351822"),
            (0.26, "efceb5" if teeth else "421826"),
            (0.305, "391623"),
            (0.70, "70232e"),
            (0.72, "d5595b"),
            (0.87, "fc8d77"),
            (0.9, "6b282c"),
            (1, "683332"),
        ]
    )
    count = 23
    vertices, normals, indices, colors = [], [], [], []
    for row, (v, col) in enumerate(rows):
        for j, t in enumerate(np.linspace(-1, 1, count)):
            falloff = 1 - t * t
            x = width * t
            top = base + tilt * t + width * (0.225 if closed else 0.134) * t * t
            y = top - abs(height) * (0.035 + 0.965 * falloff**0.89) * v
            if not closed and 0.68 < v < 0.75:
                y -= height * 0.10 * falloff * (t * t * 2 - 0.55)
            # Ray through the head in the same plane as the eyes.
            hit, n, _, _ = face.ray_cast(Vector(origin + axis @ [x, y, -0.4]), Vector(axis[:, 2]), 0.8)
            assert hit is not None, (obj.key, x, y)
            vertices.append(
                np.array(hit) - axis[:, 2] * ((0.009 if obj.key == "remy" else 0.004) + 0.002 * falloff)
            )
            normals.append(0.36 * np.array(n) - axis[:, 2])
            colors.append(tint(col) * (0.84 + 0.16 * falloff))
            if row and j:
                a = row * count + j
                indices.extend([(a - count - 1, a - count, a - 1), (a - 1, a - count, a)])
    obj.parts[target].append(
        [
            mat,
            np.array(vertices) - obj.transforms[target][:3, 3],
            unit(np.array(normals)),
            np.array(indices),
            np.array(colors),
        ]
    )


def finish(obj):
    key = obj.key
    left, right = [obj.eyes["Eye_" + s] for s in "LR"]
    l, r = (obj.transforms[i][:3, 3] for i in (left, right))
    across = unit(r - l)
    back = unit(np.cross(across, (0, 1, 0)))
    axis = np.column_stack((across, np.cross(back, across), back))
    clean_face(obj, axis, (l + r) * 0.5)
    obj.paint()
    sculpt(obj, axis, (l + r) * 0.5)
    coords, faces, cheeks = [], [], []
    for i in obj.head.difference(obj.eyes.values()):
        for material, pos, _, tris, _ in obj.parts.get(i, []):
            xf = obj.transforms[i]
            triangles = (tris.astype(int) + len(coords)).tolist()
            if obj.materials[material]["name"] in ("skin_ffc49f", "skin_f1ad78"):
                cheeks.extend(triangles)
            faces.extend(triangles)
            coords.extend((pos @ xf[:3, :3].T + xf[:3, 3]).tolist())
    face = BVHTree.FromPolygons(coords, faces, all_triangles=True)
    mat = len(obj.materials)
    obj.materials.append(
        dict(
            name="mouth_enamel",
            pbrMetallicRoughness=dict(
                baseColorFactor=[1, 1, 1, 1], metallicFactor=0.0, roughnessFactor=0.56
            ),
        )
    )
    for side, i in ((-1, left), (1, right)):
        if key in ("duchess", "riva") and i == left:
            continue
        obj.parts[i] = [[mat, *eye(key, side, axis, obj.transforms[i][:3, 3], face)]]
    # The tips of a moustache must occlude the lip, never carry it.
    lips = face
    if key in ("juke", "manny", "lou", "otto", "vince"):
        lips = BVHTree.FromPolygons(coords, cheeks, all_triangles=True)
    grin(obj, axis, (l + r) * 0.5, lips, mat)
    brows(obj, axis, face, mat)
    # Scale around the neck. Keep the rotation pivots and the two lids aligned.
    sx, sy = STYLE[key][-2:]
    for i in obj.head:
        node = obj.nodes[i]
        if node["name"] == "Head":
            continue
        scale = np.array([sx, sy, 1.0 + (sx - 1) * 0.65])
        node["translation"] = (np.array(node.get("translation", (0, 0, 0))) * scale).tolist()
        for part in obj.parts.get(i, []):
            part[1] *= scale
            part[2] = unit(part[2] / scale)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :]
    base = Path(args[0])
    for src in sorted([*base.glob("drivers/*/pit.glb"), *base.glob("models/racers/* *.glb")]):
        obj = Portrait(src)
        if len(args) == 1 or obj.key in args[1:]:
            finish(obj)
            obj.write(Path("assets") / src.relative_to(base))
            print(obj.key, flush=True)
