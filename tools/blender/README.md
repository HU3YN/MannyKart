# Starlight Circuit Blender models: the contract

Blender runs here as a Python module: `python3 your_script.py` with `import bpy` (bpy 5.3, no GUI).
`tools/blender/common.py` holds the shared helpers; start every script with:

```python
import sys; sys.path.insert(0, "/home/user/kart-racer/tools/blender")
import common as C
C.reset()
```

Key helpers: `sphere`, `box`, `cyl`, `torus`, `capsule(a, b, r0, r1)`, `tube(points, radii)`, `lathe(profile)`,
`extrude_poly`, `sculpt(objs, name, material, voxel, target_tris)` (fuses primitives into ONE seamless,
softly filleted surface; this is what makes things look sculpted instead of built from parts),
`hard_surface(obj, bevel, segments, subdiv)` (bevel + subdivision + weighted normals for kart panels),
`subdivide(obj, levels)`, `node(name, loc, parent)` (named empty), `set_parent`, `pivot_to`,
face kit `make_eye`, `make_brow`, `make_mouth`, and `export_glb(path)`.
`tools/model_preview.gd` renders any .glb in race-like daylight (see its header for the command).
Run `$G --headless --path . --import` after writing a new .glb so Godot imports it.

## Axes and units
Metres. Blender X = right, **+Y = forward** (driving direction), Z = up.
Godot receives (x, z, -y), so +Y forward becomes Godot's -Z forward.

## Racer files: `assets/models/racers/<lowercase name>.glb` (juke, vela, brick, riva, sorrel, pella, marlo, cedar; built by racer_<name>.py with the shared toykit.py)
- Root empty **`Racer`** at the world origin = the **seat contact point** (where the bottom sits on the seat).
- The kart's **steering wheel** centre is at Blender **(0, 0.52, 0.44)** relative to the seat, radius 0.15,
  tilted back about 25 degrees from vertical. Arms reach forward and the gloves grip the rim at about
  (+-0.13, 0.50, 0.46). Arms are part of the body; hands can be separate meshes.
- Legs go forward into the kart nose; feet around y 0.55-0.75, z 0.0-0.15 (mostly hidden; keep them chunky).
- Empty **`Head`** at the neck pivot; every head and face part is parented under it (Godot turns and tilts it).
- **`Eye_L` / `Eye_R`**: each eye one object with its origin at the eye centre (Godot blinks by scaling).
  Build them with `C.make_eye`.
- Soft parts that should trail and bounce (ears, scarf tails, ponytail, antenna, crest feathers, leaves):
  a separate object or empty named **`Wob_<anything>`** with its origin at the attachment point.
  Something that should spin (a wind-up key): **`Spin_<anything>`**, spinning about its local Blender Y axis.
- Everything else of the body under `Racer` (directly or via a `Body` empty).
- Materials: use the prefixes in common.py (`skin_`, `fabric_`, `paint_`, `plastic_`, `metal_`, `rubber_`,
  `eye_`, `glow_`, `mouth_`, `hair_`). Keep it to about 10 materials or fewer per racer.
- Budget: **about 20k triangles per racer** (all parts). Godot builds distance LODs automatically.
- Seated size: top of head 0.95-1.3 m above the seat.

## Kart files: `assets/models/karts/` (owned by the kart helper)
Chassis `light`, `medium`, `heavy`; wheel/tyre and rim meshes; per-racer add-ons as that helper decides.
The kart's own colour uses materials named `kpaint` / `kpaint2` so the game can recolour them.

## Art direction (applies to everything)
Read `/tmp/claude-0/-home-user/806d9ced-47d8-5bb5-b66b-397b77807fb0/scratchpad/art-brief.md` and the checklist
`/tmp/claude-0/-home-user/806d9ced-47d8-5bb5-b66b-397b77807fb0/scratchpad/art-checklist.md`. Principles only.
**Never** recreate or imitate the commercial characters the brief describes (red-capped mustached driver, green
dinosaur, mushroom rider, spiked-shell racer, ape, cloud official) or their items. Starlight Circuit's racers are its
own originals.

Proportions: toy-like and sculptural. **Big heads** (head about 40-50% of the seated height), chunky gloves and
shoes, one strong silhouette readable from behind, a few accent shapes, each racer a different body type.
Forms swell where they carry weight, narrow where they join, flatten where they press. Avoid plain spheres
everywhere: squash, taper and pinch. A few sharp accents (spikes, leaf tips, horn tips) against round forms.
Faces: big expressive eyes with highlights, readable brows and a mouth that show personality at chase distance.
Materials: skin/fur soft and matte, fabric soft with sheen, paint glossy with clearcoat, metal sharp, rubber matte.

## Scenery prop files: `assets/models/props/scenery.glb` (owned by the props helper)
Built by `python3 tools/blender/props_scenery.py`: one mesh per prop variant at the origin (broadleaf_0..3,
parasol_0..1, column, bush_0..3, boulder_0..3, rocks_0..1, spire_0..2, saguaro_0..3, pad_0..1, fan_0..1).
Each part group is fused with a fine voxel remesh, then collapse-decimated to the prop budget (instanced
hundreds of times, so a few hundred to ~1.3k triangles each). Vertex colour COLOR_0 carries DATA, not colour:
R = part id / 8, G = height gradient in the part, B = baked AO, A = pattern. `scripts/scenery_props.gd`
paints them with each track's palette and falls back to its procedural meshes if the .glb is missing.
