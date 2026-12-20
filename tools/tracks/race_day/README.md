# Race day

The start arch is a single Blender mesh. The first UV channel selects the enamel, metal or illuminated finish, and the colour channel stores local occlusion traced against the finished geometry. Godot supplies the paint scheme, five independent countdown lenses and a pair of moving flags. The mesh spans 30.4 metres between the column centres before scaling to the track.

The paper burst uses one MultiMesh and a local seed. It watches the fifth signal and releases its geometry after 3.2 seconds. Low skips it. Ultra uses the existing screen-space reflections on selected road surfaces on Forward+ desktops. The OpenGL lighting adjustments use the existing sun and environment. Starway and the first three Marquee courses keep their own lighting.

## Build the mesh

Run from the project root with Blender 4.3 and a Python environment containing NumPy and meshoptimizer 0.2.30a0. No Python package or native plugin is needed to play.

```sh
blender -b -P tools/tracks/race_day/gantry.py
python3 tools/tracks/race_day/optimize.py
godot --headless --path . --import
```

The Blender script accepts an optional absolute workshop path after `--`. It casts 40 short rays per distinct vertex and normal. The postprocessor checks that the oriented triangles are unchanged before saving the reordered indices.

## Build the cloth

Export `twill.ptex` from Material Maker 1.8 with the Godot 4 ORM preset. Place `twill_albedo.png` and `twill_orm.png` in one directory. The packing step stores the pattern and thread roughness in a single 128 × 128 texture.

```sh
godot --headless --path . -s tools/tracks/race_day/pack_twill.gd -- /absolute/export/directory
godot --headless --path . --import
```

## Checks

```sh
godot --headless --path . -s tools/tracks/race_day/check.gd
godot --headless --path . res://tools/track_check.tscn -- --laps=1
godot --headless --path . res://tools/tracks/starway_check.tscn
```

For a visual check, watch the first few seconds on Sunset Lagoon and Starlight Causeway with both OpenGL and Forward+. Watch for black pixels along the edges of firework trails at 4× MSAA. Check that the stands have coloured fans, the signal faces are visible from the grid, and the boost arrows travel forward.
