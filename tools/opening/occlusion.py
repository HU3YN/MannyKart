"""Trace a short cosine-weighted hemisphere for each vertex in the assembled pose."""
from array import array
from math import cos, sin, sqrt
from pathlib import Path
import sys

from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(sys.argv[sys.argv.index("--") + 1])
samples = 28
reach = 0.125
directions = []
for i in range(samples):
    r = sqrt((i + 0.5) / samples)
    phi = i * 2.399963229728653
    directions.append(Vector((cos(phi) * r, sin(phi) * r, sqrt(1 - r * r))))


def read_xyz(file, count):
    raw = array("f")
    raw.fromfile(file, count * 3)
    return [Vector(t) for t in zip(*[iter(raw)] * 3)]


def bake(file):
    vertices, faces, parts = [], [], []
    while header := file.readline():
        key, count, size = header.decode().split()
        offset = len(vertices)
        points = read_xyz(file, int(count))
        normals = read_xyz(file, int(count))
        vertices.extend(points)
        raw = array("i")
        raw.fromfile(file, int(size))
        faces.extend(zip(*[iter(index + offset for index in raw)] * 3))
        if key != "-":
            parts.append((key, points, normals))

    tree = BVHTree.FromPolygons(vertices, faces, all_triangles=True)
    for key, points, normals in parts:
        result = bytearray()
        for p, n in zip(points, normals):
            n.normalize()
            start = p + 0.002 * n
            rotation = n.to_track_quat("Z", "Y")
            shade = 0.0
            for direction in directions:
                distance = tree.ray_cast(start, rotation @ direction, reach)[3]
                if distance is not None:
                    shade += (1 - distance / reach) ** 2
            result.append(round(255 * shade / samples))
        (root / (key + ".ao")).write_bytes(result)


for mesh in sorted(root.glob("*.mesh")):
    with mesh.open("rb") as file:
        bake(file)
    print(mesh.name, flush=True)
