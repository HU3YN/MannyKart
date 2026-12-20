"""Optimize Blender's indexed GLB for vertex reuse. Requires numpy and meshoptimizer 0.2.30a0."""
import json
import struct
from pathlib import Path

import meshoptimizer
import numpy as np

path = Path(__file__).resolve().parents[3] / 'assets/tracks/race_day/gantry.glb'
data = bytearray(path.read_bytes())
length, = struct.unpack_from('<I', data, 12)
doc = json.loads(data[20:20+length])
assert data[24+length:28+length] == b'BIN\0'
prim, = doc['meshes'][0]['primitives']
accessor = doc['accessors'][prim['indices']]
view = doc['bufferViews'][accessor['bufferView']]
assert accessor['componentType'] == 5123 and 'byteStride' not in view
offset = 28 + length + view.get('byteOffset', 0) + accessor.get('byteOffset', 0)
indices = np.frombuffer(data, '<u2', count=accessor['count'], offset=offset)
out = np.empty(len(indices), dtype=np.uint32)
meshoptimizer.optimize_vertex_cache(out, indices.astype(np.uint32))
assert sorted(map(tuple, out.reshape(-1,3))) == sorted(map(tuple, indices.reshape(-1,3)))
indices[:] = out
path.write_bytes(data)
