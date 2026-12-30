# Manny Kart: mechanics handoff

This is for whoever picks up the driving code next, human or AI. It says how the
racing works, which files own what, why the numbers are what they are, which bugs
were fixed and how to check that nothing broke. Read `AGENTS.md` first for who owns
which files: Astra (another AI) owns tracks, driver models and visuals; the
mechanics owner (this document) owns `scripts/kart.gd`, `scripts/ai_driver.gd`,
`scripts/race.gd`, the mode logic in `scripts/game.gd`, and the checks in `tools/`.

Ground rules that held for the whole project:

- Never imitate Nintendo's look, names or characters. A "Sunday Cup" roster of
  renamed Mario Kart racers was merged in PRs 3 to 8 and reverted in `d77ac87`.
  Do not bring it back.
- Don't change Astra's tracks, characters, models or visuals to make the mechanics
  fit. Fit the mechanics to them.
- The classic four tracks (0 to 3) must drive exactly as before any change:
  `tools/drive_replay_check.tscn` prints a SHA-256 per track; compare it before and
  after.

## 1. The simulation loop

- Godot 4.7, GDScript. No rigid bodies: every kart is a custom arcade model in
  `scripts/kart.gd`, stepped by `race.gd` at a fixed **120 Hz** substep
  (`Race.SUBSTEP`). Rendering interpolates; physics never depends on frame rate.
  Fixed steps are what make the replay hashes reproducible.
- `race.gd::_sim_step(dt, t)` per substep: read inputs (player keys,
  `AIDriver.update`, or the Free Drive test pilot), apply rubber banding, call
  `Kart.step` on every kart, then bumps, items, places, Starway rally cuts and star
  pick-ups.
- Rubber banding (in `_sim_step`): an AI ahead of the player loses up to 10% top
  speed (over 450 m), one behind gains up to 10% (over 300 m). Gentle on purpose:
  races stay close without the leader being dragged back visibly.
- The track is a ribbon (`scripts/track_data.gd`): samples every 1 m (`STEP`) with
  centre point, right vector, up vector and half width. `TrackData.query(pos, hint)`
  gives the nearest sample, sideways offset `lat`, half width `hw` and ground point.
  It searches near the hint and falls back to a full search when the kart is more
  than 30 m off the line.

## 2. Driving (`kart.gd::step`)

- **Top speed**: `top_base` (the speed class: Chill 23, Fast 28, Wild 33 m/s) times
  the weight class (`Game.WEIGHT_STATS`: light 0.975, medium 1.0, heavy 1.025) times
  rubber banding. Grass is 0.55x (0.82x in Free Drive, where off-road is the point).
  A boost is 1.32x, an item boost (jelly, mega) 1.42x. Water is down to 0.912x.
- **Acceleration** eases toward top speed; above top speed the kart sheds only
  4 m/s each second (12 on grass). That slow shed is why boost tails feel good, and
  also why uncapped landings felt like a "huge launch" (section 5).
- **Steering** scales with speed (full lock by 7 m/s) and is 32% calmer at top
  speed; 0.7x in the air.
- **Walls**: a hit costs speed once, scaled by how hard it was, then turns the nose
  along the wall so the kart glances off instead of grinding (`bump_cd` 0.35 s stops
  repeat hits).
- **Hits** (rocket, goo): `spin_out` spins the kart; afterwards `hit_guard` protects
  it for 1 s past recovery (it blinks) so the next item passes by.

## 3. Drifting and mini-turbos

- Press drift with speed above 6 m/s: the kart hops (`vup` 4.2) and the drift starts
  on touch-down if a direction is held and speed is above 8 m/s.
- While drifting the turn rate is `1.25 ± tight`; steering out opens the drift past
  a straight line, so drifts follow gentle sweepers too (fixed in PR 2: drifts used
  to cut into the inside wall).
- Charge only builds with wheels on the ground, half rate on grass. Tiers at
  `TIER_TIMES` 0.85 / 1.8 / 2.9 s give boosts `TIER_BOOST` 0.55 / 1.0 / 1.6 s
  (green, pink, gold sparks). Release with speed above 7 m/s fires the boost.
- `add_boost(t, kind)`: `kind` 1 is an item boost. A mini-turbo or pad never cuts an
  item boost short (`boost_hi_time`), fixed in PR 1.

## 4. Items

Roulette 1.4 s from a box (`give_item_from_box`, `race.roll_item` weights by
place). `rocket` and `goo` are spawned by `race.gd`; `jelly` boosts 1.3 s, `mega`
2.6 s (both kind 1); `shield` blocks one hit.

## 5. Crossings: jumps, cannons, glides, rings and water

Astra's Horizons-style courses describe crossings as `[kind, start_m, length_m,
height_or_depth]` (`scripts/tracks/horizons/sections.gd`). `kart.spans` holds the
lookup; it is `null` on the classic four, which is why they are untouched.

- **Launch** (`_crossing_check`, `_launch`): reaching the take-off side of a jump,
  cannon or glide starts a flight along the guide. Flight speed is clamped between
  `AIR_MIN` and `AIR_MAX` times the kart's own top speed: jump and glide 0.91x to
  1.15x, cannon exactly 1.86x. The floor means a slow kart is never stranded in a
  gap; the ceiling (added Dec 18) means a kart that hits the lip on an item boost
  flies no faster than anyone else.
- **Flight** (`_fly_step`): position is carried along the track guide, height comes
  from `Sections.height` (a parabola, flattened for glides), sideways speed steers
  up to `AIR_LAT` (jump 6.5, cannon 7.5, glide 12 m/s). Holding brake on a glide
  dives: up to 4 m lower and 17% faster.
- **Rings** (`_ring_check`): glides have 3, cannons 2, at even spacing, alternating
  sides (`Sections.target`). Each ring is checked once, as the kart passes its spot,
  so a fast kart can't skip the check. Reach 3.9 m. Each ring adds 1.6 m/s in the
  air and 0.24 s of boost on landing.
- **Landing** (`_land`): the kart is put on the far side at its flight offset. Since
  Dec 18 touch-down speed is capped at `LAND_MAX` 1.25x top speed for every kind,
  then rings pay out as boost (a cannon without rings gives 0.5 s).
  - The bug this fixes (Huey: "sometimes a normal boost, other times a huge boost"):
    flight speed used to keep whatever the kart arrived with. A dived glide entered
    on a mega boost landed at 52 m/s against a top of 28. With ring boost active the
    ground code snapped that back down within a fraction of a second, but with no
    rings it shed only 4 m/s each second, so the kart rolled on fast for seconds.
    Same code for bots, so they got it too. Now every glide lands between 26 and
    35 m/s and carries the same distance after (82 to 84 m with no rings, 92 m with
    three). `tools/mechanics_check.tscn` group 14 checks this.
- **Landing guard**: `_land_span` and `_land_guard` (0.75 s) stop a kart that is
  nudged back over the far lip of the jump it just landed on from being thrown into
  the same jump again (Astra's "far-edge re-trigger" report).
- **Water** (`_update_water`): dive sections have a depth per sample. `immersion`
  0..1 lowers top speed to 0.912x, grip to 0.73x and gravity to 0.62x (hops hang
  longer). Splash and propeller visuals are in `scripts/kart_gear.gd`.
- **AI in the air** (`ai_driver.gd::_fly`): steers toward the next ring with an aim
  error that shrinks with skill, dives on glides after the last ring when skill is
  above 0.6.

## 6. AI and difficulty

- `AIDriver` follows its own lane on the racing line, brakes for corners by
  curvature, drifts long bends and uses items with simple tactics. `skill` (0.6 to
  1.0) scales cornering grip (26 to 34) and ring aim.
- Speed and bot difficulty are separate since Dec 18: the speed screen has two
  rows. `Game.BOT_LEVELS` Easy (skill 0.84, pace 0.95), Normal (0.95, 1.0), Hard
  (1.0, 1.0); `pace` scales the bots' top speed. `Game.bot_skill(slot)` adds a
  small spread by grid slot. Saved as `bot_level`; `--bots=N` on the command line.
  Normal matches the old Fast class feel; Hard matches the old Wild class AI.

## 7. Racers and fields

- Saved driver IDs 0–7 belong to the original eight. IDs 8–11 are Pip, Mochi,
  Rook and Sol. Their animated rigs load from `assets/drivers/<driver_key>/driver.tscn`.
- The owner requested the 16 drivers from the All Stars screenshot for this release.
  IDs 12–27 come from `scripts/drivers/all_stars.gd` and use the seated models
  in `assets/models/racers/`. The picker shows these first, then the four guests
  and the original eight. Keep saved IDs independent of the display order.
- Portraits in `assets/ui/roster/` use the lower-case driver key with underscores.
  The menu renders a fallback for a driver with no portrait.
- A race is still 8 karts: the player plus `Game.race_rivals()`, 7 drawn at random.
  A Grand Prix keeps one field for the whole cup (`Game.cup_field`); standings and
  points only count that field. The first race's grid is random with the player
  sixth; after that the grid is the last race's finishing order (`Game.cup_grid`,
  set in `cup_apply_results`, used in `race.gd::_spawn_karts`; `tools/gp_check.gd`
  checks it every round).

## 8. Starway: elimination rally and Free Drive

Astra built the Starway course (`scripts/tracks/starway/`, track 28) and asked for
both modes. Track 29 is the same world as Free Drive (`Game.FREE_DRIVE_TRACK`).

- **Elimination** (its own Arcade mode, `Game.mode == "elimination"`,
  `Game.is_rally()`, always track 28 via `Game.FIXED_COURSE`): 24 karts in six
  staggered rows, three laps (`Game.ELIMINATION_LAPS`). At the end of lap 1 the
  first 16 across the line survive; at the end of lap 2 the first 8. Everyone else
  retires with a place by how far round they got (`race.gd::_rally_cut`, `_retire`).
  When two karts cross in the same step and the count goes past 16 (or 8), the one
  further back is cut too, so exactly 16 and 8 go on (before Dec 30 one run let 17
  through). If the player is out, the camera keeps
  watching with AI driving the player's kart. Astra's telemetry reads `race.stage`
  and `race.markers` (via `_get`).
- **Free Drive** (its own Arcade mode, `Game.mode == "free_drive"`, track 29):
  `kart.roam = true`. Neither Starway course is in a cup or the track picker any
  more; the menu goes straight from the paint shop to the start. The kart rides the Starway hills
  (`StarwayRoute.ground/normal`) instead of the road ribbon; the five inner roads
  count as road (`_on_spoke`), buildings and trees are circles from the builder's
  `obstacles` (`_roam_bounds`, `_glance`), and the world edge is a circle of radius
  446 m. Twelve stars sit at `StarwayRoute.TARGETS`; picking up all twelve ends the
  run. Laps are locked (Elimination 3, Free Drive 1, `Game.lock_laps`) and restored after.
- The autotest pilot for Free Drive (`_roam_pilot`) steers to the nearest star and
  around obstacles. It used to circle a star for good because its turning circle at
  roaming speed was wider than the 4 m pick-up; it now brakes when a star is close
  and off to the side, judges "stuck" by distance covered (not speed), and after
  backing out swings wide to alternating sides. 6 of 6 test runs found all 12
  stars (130 to 133 s).
- Road crossings are switched off while roaming (`kart.step`: `spans != null and
  not roam`). Before that, a roaming kart near a jump or cannon on the road was
  grabbed by its guide or snapped back to its lip every step, which froze it in
  place, and could throw it out at 70 to 110 m/s.
- Pressed into a pocket between two obstacles, the kart's speed now follows the
  distance it really covers (`_roam_bounds`, `_roam_prev`), so the speedometer
  reads near zero and reversing works; sliding along one obstacle keeps speed.

## 9. Performance on laptops

- `Game.apply_graphics` sets the presets. `Game.light_gpu()` is true on the OpenGL
  (compatibility) renderer and on integrated GPUs (Intel Iris). There, High uses
  FXAA instead of 2x MSAA: on the OpenGL path MSAA more than doubled the frame.
  Measured with `tools/perf_probe.gd` on Sunset Lagoon at 1280x720 on the software
  OpenGL renderer: 723 ms a frame before, 312 ms after (p95 906 to 365); on
  Astra's Horizons track 24, 811 ms before, 302 ms after (p95 906 to 339). Absolute
  numbers are from a software renderer, not a real GPU; the ratio is the point.
- `Game.scaling_mode()`: FSR only exists on Forward+. On OpenGL the Low preset's 80%
  3D resolution and the slow-frame guard (`race.gd::_frame_guard`, drops 3D
  resolution in 10% steps to 60% when frames run over 20 ms) were silently ignored;
  they now use bilinear scaling there.
- Ideas not done yet: shadows cost about 12% on the same test (`noshadow` run),
  a lower 3D scale only about 5%, so the next win is fewer draw calls in the
  scenery (Astra's area) rather than resolution.

## 10. Checks and builds

Run from the project folder (`godot` = Godot 4.7.2):

| What | Command |
| --- | --- |
| Driving, drifting, crossings, rings, water | `godot --headless --path . res://tools/mechanics_check.tscn` |
| Handling regressions | `godot --headless --path . res://tools/handling_check.tscn` |
| Classic tracks unchanged (compare hashes) | `godot --headless --path . res://tools/drive_replay_check.tscn` |
| Every course drivable by AI | `godot --headless --path . res://tools/track_check.tscn -- --laps=1` |
| All 28 selections, portraits and race grids | `godot --headless --path . -s tools/drivers/garage_check.gd` |
| Astra's driver fit | `godot --headless --path . -s tools/drivers/fit_check.gd` |
| Rival picker, new fields and records | `godot --headless --path . --fixed-fps 60 -s tools/opening/modes.gd` |
| Duel with a chosen opponent | `godot --headless --path . -- --autotest --mode=duel --char=12 --opponent=9 --laps=1` |
| Full grid without items | `godot --headless --path . -- --autotest --mode=pure --laps=1` |
| A full race | `godot --headless --path . -- --autotest --track=N --mode=single [--char=N] [--bots=N]` |
| Frame timing | `xvfb-run -a godot --path . --resolution 1280x720 -s tools/perf_probe.gd -- --track=N --race-only` |
| Menu screenshots | `MENU_SHOTS_ONLY=class,racer xvfb-run -a godot --path . -- --menu-shots=/tmp/shots` |

Builds: `godot --headless --path . --export-release "Windows Desktop" build/MannyKart.exe`
and `--export-release "macOS" build/MannyKart.zip`, then add `README.md` and
`LICENSES.md` to each zip and copy them into `builds/`. Builds only come from `main`.
Don't commit `.godot/`.

## 11. Bugs fixed, with causes

| Bug | Cause | Fix |
| --- | --- | --- |
| Reversing over the line counted a lap | lap counter took any forward crossing | only a lap never reached before counts (`lap_high`) |
| Karts finishing in one frame tied | finish time was the frame time | each 120 Hz substep uses its own time |
| Mini-turbo cut an item boost short | one boost timer | separate `boost_hi_time` |
| Early gas locked out the rocket start | input latched too early | reset per countdown step |
| Wrong-way warning came too soon | timer ran twice | single timer, about 1.5 s |
| Drifts cut into the inside on sweepers | drift turn rate had a fixed floor | steering out opens the drift |
| Drift charged in the air | charge ignored ground contact | ground only, half on grass |
| Grinding along walls | speed loss every frame in contact | one hit, then glance |
| Double hits from items | no protection after recovery | `hit_guard` 1 s |
| Relaunch off a jump's far lip | crossing check didn't know the last landing | landing guard |
| Huge launches after jumps and glides | flight and landing speed uncapped | `AIR_MAX`, `LAND_MAX` |
| Free Drive test pilot circling a star | turning circle wider than pick-up | brake when close and off-angle |
| Free Drive kart frozen in place, or flung at 70+ m/s | road jumps and cannons still grabbed the off-road kart | crossings only when racing |
| Free Drive kart wedged at full speed between obstacles | speed never reflected the pinned kart | speed follows distance covered |
| Low preset and frame guard did nothing on OpenGL | FSR mode only exists on Forward+ | bilinear on other renderers |
| Grand Prix grid reshuffled every race | grid was shuffled each race | grid follows the last finish (`cup_grid`) |
| Elimination let 17 (or 9) through | two karts crossing in one step both counted | cut back to exactly 16 and 8 |
| "LAP 2" banner over "ELIMINATED" | lap banner ignored retired karts | no banner once out |

## 12. Still open

- The Mac build is not notarized; macOS will warn on first open.
- Nothing has been run on a real Windows or Mac machine by the mechanics owner;
  every check above runs headless or on a software renderer.
- Performance numbers come from a software OpenGL renderer; confirm on the Intel
  Iris laptop with F3 (frame time and 3D resolution overlay, `show_fps`).
- More racers: Astra can design new original ones; add them to `marquee.gd`-style
  lists and they appear in `Game.CHARACTERS`.
