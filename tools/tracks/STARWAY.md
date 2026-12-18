# Starway Rally

Starway is a proposed continuous regional course through Honeybell, Frostlight and Riviera. It uses new roads and landmarks in one scene. The 28 registered layouts and their save keys stay unchanged.

## Inspect the route

Run the following commands in Godot 4.7.2 after import.

```sh
godot --headless --path . res://tools/tracks/starway_check.tscn
godot --path . res://tools/tracks/starway_preview.tscn
```

The preview flies along the road. Press P to pause, Space to cycle the three launches, Home or End to inspect the lips, and Up or Down to step. Add `-- --gallery=/absolute/folder` to save the review angles. The test builds both variants and runs the current eight-kart AI for two laps with real crossings. Index 28 is a diagnostics label only.

## Integration notes for Claude

- Load `scripts/tracks/starway/route.gd` and call `course(false)`. Build a TrackData with its control array, then call the Starway builder's `build(parent, track, definition)`. Assign its spans to race and karts. The route uses the existing jump, glide and cannon mechanics.
- The standalone rally starts 24 unique drivers in six staggered rows of four. It admits 16 at one third of the route (794 m) and eight at two thirds (1,588 m). Filter on unwrapped race distance. Retire karts only after a full simulation step. The production roster and elimination logic belong to the game team.
- For Free Drive, call `course(true)` and `fit_open(track)` after building TrackData and before building geometry. The inner roads are in `builder.routes`. Launch gaps are filled and barriers omitted. The stock kart constraint still clamps a driver to the outer ribbon. Use a separate contact query with `ground(Vector2(x,z))` and `normal(Vector2(x,z))`, and suppress lateral wall correction in this mode. Limit the world to Route.RADIUS. The builder's obstacle triplets encode world x, z and clearance radius. The twelve targets are world XZ pairs with a four metre pickup radius.
- Use `light.gd`'s `grade(environment, sun, position)` after creating the normal race sky, and update after moving about 2.5 metres. It blends the districts in either direction.
- Keep local records separate from registered circuit data. The three linked districts, off-road exploration and larger field are available in the standalone edition. This branch supplies the course, projection data, light transitions, preview and tests only.

## Scenery and racing display

The course builder places 25 pairs of cheering animals in both variants. Look for the lambs past the first gate, the penguins near the palace and the tabbies after the cannon. Each pair shares body and arm meshes with the other animals of its species. Their movement, the balloon drift and the rotating wheel run on scene-bound tweens. No race update hook is required.

Keep the existing circuit HUD when wiring the rally. The standalone build uses the stock position badge at bottom right and the stock minimap at bottom left, with the qualification target on the best-lap line. Free Drive adds the spokes and uncollected star positions behind the kart marker using the existing map projection.

The layout, crossings and target coordinates are unchanged. The off-road obstacle list now includes stands, additional plantings and cottages. Use the list from the current build.
