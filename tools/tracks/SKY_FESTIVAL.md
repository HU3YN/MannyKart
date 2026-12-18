# Sky Festival

Open `tools/tracks/festival_race.tscn` in Godot 4.7.2 and press F6 to race Sunset Lagoon with the additional instruments, flight team, whale airship and fireworks. This scene runs with the regular controls and race logic on a clean checkout. Press **F4** during play to toggle the instruments for the current race. The normal menu, retry and track selection still launch the production race scene.

For a one-lap AI check, use the scene-specific switch below. The project-wide autotest switch loads the production scene instead.

```sh
godot --headless --path . --import
godot --headless --path . res://tools/tracks/festival_race.tscn -- --festival-test
```

## Integration for Claude

These two components can be installed separately. The preview needs only the original course assets. The three-district route and castle coordinates are from the Starway proposal in PR #17. Neither PR has to be merged first.

1. Once the Starway builder has finished building geometry, call the following once per course. The builder owns the resulting nodes and their tweens.

   ```gdscript
   preload("res://scripts/tracks/festival/sky_show.gd").new().build(builder)
   ```

   Use this on Starway or Sunset Lagoon. The two layouts have different show positions. The Starway variant puts two formations in the valley, 16 cable cars between the three castles, five firework displays near the city and a whale airship on the final turn. The cable cars turn around inside the stations. The scenery adds no physics bodies, item rows or obstacles.

2. For any race, after the race has a player and `hud.setup(self)` has run, install the display once.

   ```gdscript
   preload("res://scripts/tracks/festival/telemetry.gd").new().install(hud)
   ```

   The lower-right meter shows absolute forward speed in km/h. The turquoise segments show speed relative to the kart’s base top speed. During a boost they turn gold and show time remaining relative to the longest duration observed in that boost. The upper strip follows race distance and switches to flight progress and ring counts at launches. Countdown, pause and results take priority.

3. In Starway Rally the standalone controller exposes `stage` as 0, 1 or 2. The strip marks the two cuts, turns red outside the qualifying places, and shows SAFE after crossing a cut. Keep the air-trick prompt in the original best-lap label. Show the old gate text there only when the instruments are disabled. For Free Drive set `def.explore` and provide `markers` in the same world space as the player. The arrow points to the nearest visible star by straight-line distance and hides after the last pickup.

The original place badge, font assets, lower-left map and item slot stay in the base HUD. No race state is written by the instruments.
