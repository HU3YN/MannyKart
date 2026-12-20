# Opening sequence

The title camera follows the selected racer and three other drivers down Sunset Lagoon. The menu builds a separate scene. The race geometry and driving code do not use the rolling grid. Select an oversized chassis or a bike, leave the menu and return to the title to see the camera adapt to that vehicle.

## Rebuild the soft shading

Use Godot 4.7.2 and Blender 4.3. Run these commands from the project root after changing the geometry. Use a fresh staging directory so the packer only finds current meshes.

```sh
work=$(mktemp -d)
godot --headless --path . --import
godot --headless --path . -s tools/opening/bake.gd -- "$work"
blender -b -t 2 --python-exit-code 1 -P tools/opening/occlusion.py -- "$work"
godot --headless --path . -s tools/opening/bake.gd -- "$work" --pack
```

Godot exports the assembled meshes in their seated pose. Blender casts 28 short rays per vertex to measure local occlusion. Each shared part uses its first assembled pose, so the bake is approximate around moving joints. A changed vertex or index buffer falls back to live lighting until the next bake. The compressed resource stores one byte per vertex before compression. The menu applies it to its own meshes and keeps the original alpha for lamps. A separate contact patch uses the actual wheel positions and follows the vehicle. The Studio floor already draws its own wheel shadows.

## Verification

```sh
godot --headless --path . --fixed-fps 60 -s tools/opening/check.gd
godot --headless --path . --fixed-fps 60 -s tools/input_check.gd
godot --headless --path . --fixed-fps 60 -s tools/garage/showroom_check.gd
```

For a visual review run the game with OpenGL Compatibility and Forward+. Check the fade from the studio card, the sweep across the wordmark, the front wheels in all three shots, the transition into the mode menu and the return to the title. The camera loop lasts 28 seconds. The light goes from daylight to twilight and back in 112 seconds.
