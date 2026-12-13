# AGENTS.md: rules for AI agents in this repo

Starlight Circuit is an original kart racer in **Godot 4.7** (standard build, not .NET; tested with 4.7.2),
renderer Forward+. Three kinds of work share this repo, each on its own branches:

| Work | Owner | Where it lives |
|---|---|---|
| Driving, drifting, items, tracks, menus, kart bodies | racing/drifting work (Claude) | everything not listed below |
| Racer body models (`.glb`) and roster entries | character builder | see `ADDING_RACERS` notes kept with the project; branches `characters/*` |
| **Animated drivers** | **Astra** | `assets/drivers/`, `scripts/drivers/`, `tools/drivers/`; branches `drivers/*` |

## 1. Astra owns these folders (create them; everything for drivers goes here)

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

## 2. Read-only for Astra (do not edit, move, rename or delete)

Everything outside the three Astra folders is read-only. In particular these exact paths:

**Driver contract (read it, never change it):**
`scripts/driver_state.gd` (class `DriverState`), `scripts/driver_rig.gd` (class `DriverRig`),
`scripts/kart.gd` (class `Kart`), `scripts/kart_model.gd` (class `KartModel`).

**Game code:**
`scripts/ai_driver.gd`, `scripts/engine_audio.gd`, `scripts/game.gd`, `scripts/hud.gd`, `scripts/item_box.gd`,
`scripts/items.gd`, `scripts/menu_stage.gd`, `scripts/menu_transition.gd`, `scripts/menu_ui.gd`,
`scripts/mesh_builder.gd`, `scripts/projectiles.gd`, `scripts/race.gd`, `scripts/scenery_backdrop.gd`,
`scripts/scenery_props.gd`, `scripts/themes.gd`, `scripts/title.gd`, `scripts/track_builder.gd`,
`scripts/track_data.gd`, `scripts/tracks.gd`, `scripts/tracks_extra.gd`, `scripts/util.gd`,
`scripts/ui/branding.gd`, `scripts/ui/launch_overlay.gd`, `scripts/ui/menu_backdrop.gdshader`,
`scripts/ui/panel.gdshader`, `scripts/ui/wordmark.gd`, `scripts/ui/wordmark_foil.gdshader`,
and every `*.gd.uid` / `*.gdshader.uid` next to them.

**Scenes and shaders:** `scenes/race.tscn`, `scenes/title.tscn`, every file in `shaders/` (including `shaders/kart_model.gdshader`).

**Assets:** every file under `assets/models/` (kart parts in `assets/models/karts/`, racer bodies in
`assets/models/racers/`), `assets/audio/`, `assets/fonts/`, `assets/ui/`.

**Tools:** `tools/audio_check.gd`, `tools/audio_dsp.py`, `tools/audio_frontend.py`, `tools/audio_inst.py`,
`tools/char_shot.gd`, `tools/drive_replay_check.gd`, `tools/drive_replay_check.tscn`, `tools/fe_launch_frames.gd`,
`tools/fe_loading_shots.gd`, `tools/fe_menu_perf.gd`, `tools/fe_track_stills.gd`, `tools/fe_wordmark_test.gd`,
`tools/gem_shot.gd`, `tools/gen_audio.py`, `tools/gp_check.gd`, `tools/handling_check.gd`, `tools/handling_check.tscn`,
`tools/input_check.gd`, `tools/lineup.gd`, `tools/lineup.tscn`, `tools/mechanics_check.gd`, `tools/mechanics_check.tscn`,
`tools/model_preview.gd`, `tools/perf_probe.gd`, `tools/props_lineup.gd`, `tools/race_input_check.gd`,
`tools/race_watch.gd`, `tools/road_closeup.gd`, `tools/start_check.gd`, `tools/track_preview.py`,
and everything in `tools/blender/`.

**Project files:** `project.godot`, `export_presets.cfg`, `default_bus_layout.tres`, `icon.png`, `icon.png.import`,
`icon.ico`, `.gitignore`, `README.md`, `STATUS.md`, `LICENSES.md`, `AGENTS.md`, and `builds/` (release zips are made from `main` only).

If a driver needs something the contract doesn't give, stop and write down what is missing in the pull request;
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

## 4. Rules for driver code

- Only animate nodes inside your own rig. Never write to `Kart`, `KartModel`, `DriverState`, the race or any autoload.
- Never call the global `randf()`, `randi()`, `randf_range()`, `randomize()` or `seed()`: the races and checks depend on
  the global random sequence. Use your own `RandomNumberGenerator` for idle variation.
- No `_physics_process` in rigs. Animate in `driver_update()` (it runs after the kart body has moved this frame).
- Budget: about 20,000 triangles per driver, about 10 materials, frame cost under 0.2 ms per driver.
- Keep the hands on `grip_l` / `grip_r` while driving, the bottom on the seat, the head clear of the roll bar.
- All designs are original. No likeness to characters from other games (names, faces, outfits, silhouettes), including Nintendo's.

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
| Driving checks | `godot --headless --path . res://tools/mechanics_check.tscn` and `res://tools/handling_check.tscn` |

## 6. Before a pull request

1. `godot --headless --path . --import`, no errors for your files.
2. `drive_replay_check`: every `HASH` line must be identical on `main` and on your branch, and it must end with `0 failure(s)`.
3. `mechanics_check` and `handling_check`: all PASS.
4. 1-lap autotest on tracks 0 and 2: no `SCRIPT ERROR` lines. (A `resources still in use at exit` line also appears on `main`.)
5. `tools/char_shot.gd` sheets for every driver you added; attach them to the pull request.
6. `git diff --stat origin/main...HEAD` lists only files under `assets/drivers/`, `scripts/drivers/`, `tools/drivers/`.

Branch from the latest `main` as `drivers/<short-name>`, push it, and open a pull request into `main`.
Don't commit `.godot/`, build zips or anything in `builds/`.
