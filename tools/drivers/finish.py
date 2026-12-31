"""Offline surface refinement for the Sun Club Blender bake. No runtime dependencies."""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from portrait import unit


def round_edges(parts, budget):
    """Bisect selected paired edges and project onto the two tangent planes.

    Pick at most one edge per face. Leave seams and creases alone. Prioritise
    broad, curved areas with the largest silhouette error.
    """
    candidates = []
    for k, (_, p, n, faces, _) in enumerate(parts):
        edges = np.stack((faces, np.roll(faces, -1, axis=1)), axis=-1).reshape(-1, 2)
        pairs, inverse, count = np.unique(np.sort(edges, axis=1), axis=0,
                                          return_inverse=True, return_counts=True)
        order = np.argsort(inverse.ravel())
        starts = np.cumsum(count) - count
        a, b = pairs.T
        delta = p[b] - p[a]
        bend = np.sum((n[b] - n[a]) * delta, axis=1)
        smooth = np.sum(n[a] * n[b], axis=1) > .78
        for j in np.flatnonzero((count == 2) & smooth & (bend > .003)):
            i = starts[j]
            candidates.append((bend[j], k, order[i], order[i + 1]))

    used = [set() for _ in parts]
    chosen = [[] for _ in parts]
    for _, k, left, right in sorted(candidates, reverse=True):
        if budget < 2:
            break
        if left // 3 in used[k] or right // 3 in used[k]:
            continue
        used[k].update((left // 3, right // 3))
        chosen[k].append((left, right))
        budget -= 2

    for group, selection in zip(parts, chosen):
        if not selection:
            continue
        _, p, n, faces, colors = group
        edges = np.asarray(selection).ravel()
        row, col = divmod(edges, 3)
        x, y, z = (faces[row, (col + j) % 3] for j in range(3))
        a, b = x[::2], y[::2]
        normal = unit(n[a] + n[b])
        sag = np.sum((n[b] - n[a]) * (p[b] - p[a]), axis=1, keepdims=True) / 8
        mid = (p[a] + p[b]) * .5 + normal * np.minimum(sag, .0025)
        ids = np.repeat(np.arange(len(mid)) + len(p), 2)
        faces[row] = np.column_stack((x, ids, z))
        group[1] = np.vstack((p, mid))
        group[2] = np.vstack((n, normal))
        group[3] = np.vstack((faces, np.column_stack((ids, y, z))))
        group[4] = np.vstack((colors, (colors[a] + colors[b]) * .5))


def shade(parts):
    """Cosine-weighted short rays inside one rigid pivot. No frozen arm shadows."""
    vertices, faces = [], []
    for _, p, _, f, _ in parts:
        faces.extend((f + len(vertices)).tolist())
        vertices.extend(p.tolist())
    tree = BVHTree.FromPolygons(vertices, faces, all_triangles=True)
    k = np.arange(32) + .5
    radius = np.sqrt(k / len(k))
    theta = k * 2.39996323
    rays = np.column_stack((radius * np.cos(theta), radius * np.sin(theta),
                            np.sqrt(1 - radius**2)))
    for group in parts:
        _, p, normal, f, rgb = group
        up = np.eye(3)[np.argmin(np.abs(normal), axis=1)]
        side = unit(np.cross(up, normal))
        frame = np.stack((side, np.cross(normal, side), normal), axis=1)
        directions = rays @ frame
        shade = np.zeros(len(p))
        for i, v in enumerate(p + normal * .0018):
            origin = Vector(v)
            for direction in directions[i]:
                dist = tree.ray_cast(origin, Vector(direction), .115)[3]
                if dist is not None:
                    shade[i] += (1 - dist / .115) / len(k)
        # Diffuse over adjacent vertices to prevent speckles on curved faces.
        src, dst = f.ravel(), np.roll(f, 1, axis=1).ravel()
        degree = np.maximum(1, np.bincount(src, minlength=len(p)))
        for _ in range(2):
            avg = np.bincount(src, weights=shade[dst], minlength=len(p)) / degree
            shade = .62 * shade + .38 * avg
        contact = np.minimum(.56, shade[:, None])
        under = np.maximum(-normal[:, 1:2], 0)
        group[4] = rgb * (1 - contact * [.78, .87, .71]) * (1 - under * [.10, .14, .08])


def finish(model):
    count = sum(len(g[3]) for parts in model.parts.values() for g in parts)
    head = model.parts[model.head]
    round_edges(head, min(2300, 19900 - count))
    for node, parts in model.parts.items():
        if not model.nodes[node]["name"].startswith("Eye_"):
            shade(parts)
    # The ends of each curved mouth strip converge at a single point.
    # Drop the zero-area halves of the end quads after the colour bake so
    # this cleanup cannot alter the smoothing weights of adjacent vertices.
    for group in head:
        if not model.materials[group[0]]["name"].startswith("mouth_"):
            continue
        a, b, c = group[1][group[3]].transpose(1, 0, 2)
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        group[3] = group[3][area > 1e-11]
