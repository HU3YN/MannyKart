# AGENTS.md: rules for AI agents in this repo

Starlight Circuit is an original kart racer in **Godot 4.7** (standard build, not .NET; tested with 4.7.2),
renderer Forward+. Four kinds of work share this repo, each on its own branches:

| Work | Owner | Where it lives |
|---|---|---|
| Driving, drifting, items, karts, AI, race rules, menus, kart bodies | racing/drifting work (Claude) | everything not listed below |
| Racer body models (`.glb`) and roster entries | character builder | see `ADDING_RACERS` notes kept with the project; branches `characters/*` |
| **Animated drivers** | **Astra** | `assets/drivers/`, `scripts/drivers/`, `tools/drivers/`; branches `drivers/*` (section 1) |
| **Tracks**: layouts, road, scenery, sky and world look | **Astra** | the track files in section 1b; branches `tracks/*` |

Keep driver work and track work in separate pull requests.

## 1. What Astra owns

### 1a. Drivers (create these folders; everything for drivers goes here)

- `assets/drivers/<driver_key>/` one folder per racer:
  - `driver.tscn` (required): the driver scene. Its root node's script must `extends DriverRig`.
  - models (`.glb`), animation libraries (`.res` / `.tres`), textures, and the `.import` files Godot makes for them.
- `assets/drivers/shared/`: anything shared by several drivers (skeletons, shared animations, materials).
- `scripts/drivers/`: all driver GDScript (rig scripts, IK helpers, blend logic).
- `tools/drivers/`: preview, screenshot and check tools for drivers.

`<driver_key>` is `KartModel.driver_key(name)`: the racer's `"name"` from `Game.CHARACTERS` in
`scripts/game.gd`, lower case, spaces turned into underscores. `"Juke"` -> `juke`, a two-word name like `"Star Dust"` -> `star_dust`.

How it plugs in (already built, nothing to edit): `KartModel.build()` looks for
`res://assets/drivers/<driver_key>/driver.tscn`. If it exists, it instances it under the kart's seat anchor,
calls `DriverRig.rig_attached(model)`, and hides the built-in driver when `replaces_builtin_driver` is true.
Every rendered frame the rig gets `DriverRig.driver_update(state: DriverState, dt: float)`.
If the file is missing, the game uses its built-in driver exactly as before.

### 1b. Tracks (Astra may edit these existing files and add new ones)

- `scripts/tracks.gd` (class `Tracks`) and `scripts/tracks_extra.gd` (class `TracksExtra`): the four layouts
  (control points `Vector4(x, z, height, half_width)`, point 0 = start/finish), `item_rows`, `boost_pads`,
  landmark positions (`island_center`, `lagoon_center`, `hill_center`, `lighthouse`, ...) and `seed`.
- `scripts/track_builder.gd` (class `TrackBuilder`): road, curbs, verges, barriers, gantry, terrain, water and scenery.
- `scripts/track_data.gd` (class `TrackData`): how the racing line is sampled, smoothed and banked, within the limits in section 4b.
- `scripts/themes.gd` (class `Themes`), `scripts/scenery_props.gd`, `scripts/scenery_backdrop.gd`: track colours, sky, light, fog, props, far backdrop.
- Track shaders: `shaders/backdrop.gdshader`, `barrier`, `boost_pad`, `crowd`, `fence`, `foliage`, `glow_instance`, `grass`,
  `road`, `sky`, `spectator`, `terrain`, `water` (each `shaders/<name>.gdshader`).
- `assets/models/props/` (`scenery.glb`, `setpieces.glb`) and their Blender sources `tools/blender/props_scenery.py`,
  `tools/blender/props_setpieces.py`.
- `assets/ui/tracks/track_0.jpg` ... `track_3.jpg`: the track-select pictures (remake them with `tools/fe_track_stills.gd`
  when a track's look changes).
- New folders for anything new: `assets/tracks/`, `scripts/tracks/`, `tools/tracks/`.
- The `.uid` and `.import` files next to all of these.

The game has exactly four tracks, in this order: Sunset Lagoon, Redrock Canyon, Frostpeak Pass, Starlight Causeway
(`Game.TRACK_NAMES` in `scripts/game.gd`). Reshape, restyle and redecorate them freely. Adding a fifth track or renaming one
needs changes in read-only files (`game.gd`, the menus), so put a new layout in the pull request as a proposal (for example
a new function in `tracks_extra.gd` that nothing calls yet) and say what wiring it needs.

## 2. Read-only for Astra (do not edit, move, rename or delete)

Everything not listed in section 1 is read-only. In particular these exact paths:

**Driver contract (read it, never change it):**
`scripts/driver_state.gd` (class `DriverState`), `scripts/driver_rig.gd` (class `DriverRig`),
`scripts/kart.gd` (class `Kart`), `scripts/kart_model.gd` (class `KartModel`).

**Game code:**
`scripts/ai_driver.gd`, `scripts/engine_audio.gd`, `scripts/game.gd`, `scripts/hud.gd`, `scripts/item_box.gd`,
`scripts/items.gd`, `scripts/menu_stage.gd`, `scripts/menu_transition.gd`, `scripts/menu_ui.gd`,
`scripts/mesh_builder.gd`, `scripts/projectiles.gd`, `scripts/race.gd`, `scripts/title.gd`, `scripts/util.gd`,
`scripts/ui/branding.gd`, `scripts/ui/launch_overlay.gd`, `scripts/ui/menu_backdrop.gdshader`,
`scripts/ui/panel.gdshader`, `scripts/ui/wordmark.gd`, `scripts/ui/wordmark_foil.gdshader`,
and every `*.gd.uid` / `*.gdshader.uid` next to them.

**Scenes and shaders:** `scenes/race.tscn`, `scenes/title.tscn`, and every file in `shaders/` that is not a track shader
from section 1b: `burst`, `flame`, `fx_sprite`, `goo`, `hud_icon_mask`, `hud_pos`, `hud_slot`, `item_box`, `kart_model`,
`shard`, `shield`, `skid`, `spark_glow`, `speed_shell`, `speedblur`, `speedlines` (each `shaders/<name>.gdshader`).

**Assets:** `assets/models/karts/`, `assets/models/racers/`, `assets/audio/`, `assets/fonts/`, and `assets/ui/` except `assets/ui/tracks/`.

**Tools:** `tools/audio_check.gd`, `tools/audio_dsp.py`, `tools/audio_frontend.py`, `tools/audio_inst.py`,
`tools/char_shot.gd`, `tools/drive_replay_check.gd`, `tools/drive_replay_check.tscn`, `tools/fe_launch_frames.gd`,
`tools/fe_loading_shots.gd`, `tools/fe_menu_perf.gd`, `tools/fe_track_stills.gd`, `tools/fe_wordmark_test.gd`,
`tools/gem_shot.gd`, `tools/gen_audio.py`, `tools/gp_check.gd`, `tools/handling_check.gd`, `tools/handling_check.tscn`,
`tools/input_check.gd`, `tools/lineup.gd`, `tools/lineup.tscn`, `tools/mechanics_check.gd`, `tools/mechanics_check.tscn`,
`tools/model_preview.gd`, `tools/perf_probe.gd`, `tools/props_lineup.gd`, `tools/race_input_check.gd`,
`tools/race_watch.gd`, `tools/road_closeup.gd`, `tools/start_check.gd`, `tools/track_check.gd`, `tools/track_check.tscn`,
`tools/track_preview.py`, and everything in `tools/blender/` except the two props scripts in section 1b.

**Project files:** `project.godot`, `export_presets.cfg`, `default_bus_layout.tres`, `icon.png`, `icon.png.import`,
`icon.ico`, `.gitignore`, `README.md`, `STATUS.md`, `LICENSES.md`, `AGENTS.md`, and `builds/` (release zips are made from `main` only).

If a driver or a track needs something these files don't give, stop and write down what is missing in the pull request;
don't change the files above to get it.

## 3. The driver contract

**`DriverRig`** (`scripts/driver_rig.gd`, extends `Node3D`): base class for a driver scene's root.
- `@export var replaces_builtin_driver := true`
- `var kart_model: KartModel` (set before `_ready`), `var state: DriverState` (latest snapshot)
- `func rig_attached(model: KartModel) -> void` called once after it is added under the seat anchor
- `func driver_update(s: DriverState, dt: float) -> void` called every rendered frame; call `super(s, dt)` first

The rig's origin **is the seat contact point** (where the driver's bottom sits). Axes: -Z forward, +X right, +Y up, metres.

**Anchors on `KartModel`** (all `Marker3D`, created at the end of `KartModel.build()`):
- `seat_anchor` (node `SeatAnchor`, under `KartModel.body_root`): the rig's parent. Follows the rendered body:
  drift slide, roll, pitch, suspension, squash and spin-out.
- `wheel_anchor` (node `SteeringWheelAnchor`): steering wheel pivot, tilted back like the wheel, does not turn.
- `grip_l`, `grip_r` (nodes `HandGrip_L`, `HandGrip_R`): left and right hand grips on the wheel rim; they turn with the wheel.
  Read their `global_transform` each frame for hand IK.
- Also readable: `steering_wheel`, `steer_fl` / `steer_fr` (front wheel pivots), `body_root`, `racer_name`.
- Seat heights differ per chassis (light / medium / heavy), so always place by the anchors, never by fixed numbers.

**`DriverState`** (`scripts/driver_state.gd`, extends `RefCounted`): a read-only copy of the kart, made once per frame.
Writing a property only prints an error. Get it from `driver_update()`, or from `Kart.get_driver_state()`.
Angles in radians; sides are +1 right, -1 left, 0 none.

| Group | Properties |
|---|---|
| identity | `kart_name`, `is_player`, `frame`, `dt` |
| pose | `position`, `kart_transform`, `body_transform`, `seat_transform`, `yaw`, `body_yaw`, `roll`, `pitch`, `ground_up` |
| steering, speed | `steer_input` (-1..1, + right), `steering_angle` (front wheels, + left), `steering_wheel_angle`, `speed`, `velocity`, `top_speed`, `speed_ratio`, `slip_angle` (+ sliding right), `grounded`, `offroad` |
| drift | `drift_active`, `drift_direction`, `drift_tier` (0-3: none, green, pink, gold), `drift_charge`, `hop_active`, `hopped` (take-off frame) |
| boost | `boost_active`, `boost_kind` (0 mini-turbo/pad, 1 item), `boost_time` |
| impacts | `spinout_active`, `spinout_time`, `spinout_started` (first frame), `spin_angle`, `recovering`, `shield_active`, `wall_impact` (m/s, 0 = none), `wall_side`, `landing_speed` |
| race | `held_item`, `place`, `lap`, `finished`, `frozen`, `body_visible` |

In menus, lineups and `tools/char_shot.gd` there is no `Kart`; the rig gets `DriverState.showroom(...)`:
`frozen` is true, `speed` and `steer_input` are set, the rest are defaults. Idle animations should look good there.

## 4. Rules

### 4a. Driver code

- Only animate nodes inside your own rig. Never write to `Kart`, `KartModel`, `DriverState`, the race or any autoload.
- Never call the global `randf()`, `randi()`, `randf_range()`, `randomize()` or `seed()`: the races and checks depend on
  the global random sequence. Use your own `RandomNumberGenerator` for idle variation.
- No `_physics_process` in rigs. Animate in `driver_update()` (it runs after the kart body has moved this frame).
- Budget: about 20,000 triangles per driver, about 10 materials, frame cost under 0.2 ms per driver.
- Keep the hands on `grip_l` / `grip_r` while driving, the bottom on the seat, the head clear of the roll bar.
- All designs are original. No likeness to characters from other games (names, faces, outfits, silhouettes), including Nintendo's.

### 4b. Track code

Karts, AI, items and menus read the track files, so these must keep working exactly as they are named now:
- `Tracks.get_track(i)` for i = 0..3 returns a Dictionary with `name` (same as `Game.TRACK_NAMES[i]`), `control`,
  `item_rows`, `boost_pads`, `theme` and `seed`. The other keys are only read by the builder; change them freely.
- `TrackData`: keep the class, its fields (`pts`, `fwd`, `right`, `up`, `hw`, `curv`, `bank`, `n`, `length`), its functions
  (`build`, `widx`, `find_index`, `query` and the keys it returns, `point_at`, `basis_at`, `max_curv_ahead`, `avg_curv`)
  and the values of `STEP`, `SHOULDER` and `CURB`. The kart walls, off-road and AI are tuned to them.
- `TrackBuilder`: keep `build(parent, track, definition)`, the static `grid_index_for` / `grid_lat_for`, and the fields
  `item_spots`, `boost_pads`, `start_lights` (5 lamps) and `animated` that `race.gd` reads.
- `Themes`: keep `get_theme(i)`, `grade_lut(...)` and every existing theme key with its meaning; add new keys freely.
- Stay inside the limits `tools/track_check.gd` enforces: half width 7-12 m, lap 700-2600 m, tightest bend radius at least
  14 m, slope at most 16 %, the road never overlapping itself unless one part passes 6 m above the other, the starting grid
  on a near-straight, and boost pads fully on the road.
- Scenery uses its own `RandomNumberGenerator` seeded from the track's `seed`; never call the global `randf()`, `randi()`,
  `randf_range()`, `randomize()` or `seed()`.
- Karts don't collide with scenery: keep scenery off the road and its run-off, and keep the barriers where `TrackData` puts the walls
  (`hw + SHOULDER`).
- Budget: about 2.0 million triangles per track (`track_check` prints the count; today's tracks are 0.9-1.6M).
- All tracks are original. No recreation of courses from other games (layouts, landmarks, names, look), including Nintendo's.

## 5. Commands

There is no dev server: the game runs in the Godot binary. With `godot` on your PATH, from the repo root:

| What | Command |
|---|---|
| Import new assets (after adding any .glb or texture) | `godot --headless --path . --import` |
| Play the game (window; pick the racer in the menus) | `godot --path .` |
| Watch a race in a window (AI drives racer N, `N` = index in `Game.CHARACTERS`; quits at the end) | `godot --path . -- --autotest --track=0 --char=N --laps=1` |
| Open the editor | `godot --path . -e` |
| Driver screenshots (seated sheet: front 3/4, face, rear 3/4, chase cam) | `xvfb-run -a -s "-screen 0 1280x720x24" godot --path . -s tools/char_shot.gd -- --out=/abs/dir --names=Juke --views=sheet,hero` (drop `xvfb-run ...` on a desktop) |
| Headless 1-lap race (AI drives the player) | `godot --headless --path . -- --autotest --track=0 --laps=1` |
| Race screenshots | `xvfb-run -a -s "-screen 0 1280x720x24" godot --path . -- --shots=/abs/dir --track=0 --char=N` |
| Behaviour-unchanged proof | `godot --headless --path . res://tools/drive_replay_check.tscn` |
| Track checks (definition, racing line, build, 8-kart AI race; prints lap times and triangles) | `godot --headless --path . res://tools/track_check.tscn -- --tracks=0,1,2,3 --laps=2` |
| Track stills for the track-select pictures | `xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 -s tools/fe_track_stills.gd -- --autotest --track=N --stills=/abs/dir` |
| Driving checks | `godot --headless --path . res://tools/mechanics_check.tscn` and `res://tools/handling_check.tscn` |

## 6. Before a pull request

### 6a. Driver pull requests

1. `godot --headless --path . --import`, no errors for your files.
2. `drive_replay_check`: every `HASH` line must be identical on `main` and on your branch, and it must end with `0 failure(s)`.
3. `mechanics_check` and `handling_check`: all PASS.
4. 1-lap autotest on tracks 0 and 2: no `SCRIPT ERROR` lines. (A `resources still in use at exit` line also appears on `main`.)
5. `tools/char_shot.gd` sheets for every driver you added; attach them to the pull request.
6. `git diff --stat origin/main...HEAD` lists only files under `assets/drivers/`, `scripts/drivers/`, `tools/drivers/`.

Branch from the latest `main` as `drivers/<short-name>`, push it, and open a pull request into `main`.

### 6b. Track pull requests

A track change is meant to change the track, so the replay hashes are not required to match everywhere. Instead:
1. `godot --headless --path . --import`, no errors.
2. `track_check` on all four tracks ends with `0 failure(s)`. Run it on `main` too and put both sets of `INFO` lines
   (lap times, triangles, build time) in the pull request.
3. `drive_replay_check` ends with `0 failure(s)`. Its `HASH` lines must still match `main` for every track whose layout
   (`control`) you didn't change. If the pull request only changes looks (builder, scenery, themes, shaders, props), all
   four must match, because none of those reach the karts. If you changed `track_data.gd`, all four may change: say so.
4. `mechanics_check` and `handling_check`: all PASS.
5. 1-lap autotest on every track (`--track=0` to `--track=3`): the player finishes and there are no `SCRIPT ERROR` lines.
6. Before and after pictures of every track you changed: race screenshots (`--shots`) from `main` and from your branch.
   Remake `assets/ui/tracks/track_N.jpg` when the look changed.
7. `git diff --stat origin/main...HEAD` lists only the track files from section 1b.

Branch from the latest `main` as `tracks/<short-name>`, push it, and open a pull request into `main`.

For both kinds: don't merge your own pull request, and don't commit `.godot/`, build zips or anything in `builds/`.
