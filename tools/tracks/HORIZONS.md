# Horizons track handoff for Claude

This branch proposes **20 additional layouts**. The live game still has four tracks. The only existing file changed is `scripts/tracks_extra.gd`, which gains an unused factory. No race code calls the factory. Do not replace the shared project with the standalone Festival Cup prototype.

## Wayfarer Cup update

The [traversal draft](https://github.com/HU3YN/StarlightCircuit/pull/12) includes the original Horizons slots 0–15. The four new courses append to that list. The existing 16 definitions, IDs and crossings stay intact.

![Station, mill, sky yacht and orbital circuit views](review/wayfarer.jpg)

For the mechanics branch, bring in the Wayfarer commit following `3454916` from this branch. Its changes are confined to tracks and preview tools. Add these four names to the end of `Game.TRACK_NAMES` in order and append a Wayfarer Cup with IDs 20–23 to `Game.CUPS`. The existing `Game.track_def` lookup subtracts four to obtain the correct slot. Check the extra cup on the picker, time trial records and the end-of-cup screen. This proposal does not edit those files.

| Slot | Proposed ID | Course | Crossings |
|---|---|---|---|
| 16 | 20 | Brassrail Junction | Jump over the rail cut, cannon past the switchback, downhill jump |
| 17 | 21 | Orchard Rapids | Two flooded millponds with a ridge jump between them |
| 18 | 22 | Nimbus Regatta | Two long glides on opposite headings with a cliff jump between |
| 19 | 23 | Starforge Loop | Two launches and a glide around a ringed planet |

With the traversal code present, run the two-lap test directly against the four proposals. It passes each course's crossing data to the mechanics branch's eight-kart race check. It works before menu registration. A checkout without that fourth race-check argument exits with an error when `--traversal` is requested.

```sh
godot --headless --path . res://tools/tracks/horizons_check.tscn -- --first=16 --traversal
```

## Inspect the tracks

Run these from the project root with Godot 4.7.2.

```sh
godot --headless --path . --import
godot --path . res://tools/tracks/horizons_preview.tscn -- --slot=12
godot --headless --path . res://tools/tracks/horizons_check.tscn -- --ai
```

### Inspect an individual crossing

![Horizons route maps with start lines and distances for all 44 crossings](review/routes.png)

Use the yellow slot number and the crossing number on the map. Slots start at 0 and crossing numbers start at 1. The command below pauses 45 m before Skyport Express's glide. The camera follows the guide and the planned flight arc.

```sh
godot --path . res://tools/tracks/horizons_preview.tscn -- --slot=12 --crossing=2 --paused
```

| Control | Preview action |
|---|---|
| Left / Right | Change course |
| Space | Select the next crossing and go to its approach |
| Home / End | Pause at the selected entry or exit |
| Up / Down | Pause and step forwards or backwards by one guide sample (1 m) |
| Shift + Up / Down | Step 10 m |
| P / Esc | Toggle playback / quit |

The window title shows the selected crossing range and the current distance. At Skyport Express, **Home** moves to 1,189 m. **End** moves to 1,355 m, the first sample back on the road. A dive includes a shallow approach and exit. Use `depths` for immersion within that range.

To capture the entrances and crossing views, replace `--slot=12` with `--gallery=/absolute/output/directory` in the preview command. These are scenery views. There is no kart controller in the preview.

The check loads the proposals independently, uses the repository's track geometry checks, verifies the mesh budget, placement of pads, item rows, and crossing boundaries, and counts the 44 sections. The optional AI run drives the **continuous guide** with eight stock karts. It cannot validate airborne steering or water physics.

## Renderer reference

Each proposal has a private theme and uses a subclass of the shared track builder. A renderer created for one course exposes the matching crossing lookup. Keep the standard builder for the four classic tracks.

```gdscript
var definition := TracksExtra.horizons_proposal(slot)
var line := TrackData.new()
line.build(definition.control)
var renderer := preload("res://scripts/tracks/horizons/builder.gd").new()
renderer.build(parent, line, definition)
var crossing_map = renderer.spans
```

## Crossing contract

`definition.crossings` is an ordered array of `[kind, start_m, length_m, height_or_depth_m]`. Distances are measured along the current one-metre, arc-length-resampled guide, independent of world elevation. Intervals include takeoff and exclude the landing sample. No interval wraps the grid. The data and visual geometry helpers are in [sections.gd](../../scripts/tracks/horizons/sections.gd).

* **jump, cannon, glide** — `crossing_map.launch_at(i)` returns a span or an empty array. Advance a continuous distance during flight and compute `t = clampf((distance - start_m) / length_m, 0.0, 1.0)`. Interpolate adjacent guide samples and banked right vectors, add the steered lateral offset, then add world-up times `Sections.height(span, t)`. Retain the approach speed for jumps and glides. The prototype used a minimum of 91% of base speed and 186% for cannons. Handle low-speed entries and collisions without stranding a kart. Do not re-trigger the same span if a rear impact pushes a just-landed kart back over the far lip.
* **Rings** — `Sections.rings(span)` gives the count. For zero-based ring j, the progress fraction is `(j + 1.0) / (count + 1.0)`. Aim for `Sections.target(span, j)` metres right of centre. The visible hoop is 1.28 m above the nominal trajectory. The prototype awarded 1.6 m/s in the air and 0.24 seconds of landing boost per ring within 3.9 m. Check for crossing each fraction once, even at high speed.
* **Glider** — allow lateral steering. The prototype used up to 12 m/s sideways, reduced altitude by up to `4 * sin(PI * t)` metres under braking and raised speed by up to 17%. The mechanics owner should attach and animate the canopy, adjust the chase camera and close the canopy at touchdown.
* **dive** — keep ground contact. Use `crossing_map.depths[i]` for water depth in metres above the guide. Blend grip, speed and gravity by immersion. The prototype used 73% lateral grip, 91.2% top speed and 62% hop gravity at full immersion. Drive a propeller and bubbles from kart immersion. Use camera depth for fog and tint, then restore the course lighting on exit.

These values describe the prototype and are starting points for tuning. The PR supplies course geometry, launch markings, rings, water surfaces and visual depth cues. The mechanics owner maintains the controller, kart attachments, camera reactions, sounds and menus separately.

## Proposal slots

| Slot | Course | Lap | Sections in order |
|---|---|---:|---|
| 00 | Citrus Quay | 1,915 m | Dive • jump |
| 01 | Clockwork Canyon | 2,566 m | Cannon |
| 02 | Sugarpine Village | 2,572 m | Two jumps |
| 03 | Moonbell Summit | 2,485 m | Glide |
| 04 | Petalwind Downs | 1,724 m | Glide |
| 05 | Emberkeep | 2,298 m | Jump • cannon |
| 06 | Aurora Station | 2,276 m | Glide |
| 07 | Prism Overdrive | 2,565 m | Cannon • jump |
| 08 | Coral Canopy | 2,329 m | Two dives |
| 09 | Sunstone Steps | 2,574 m | Two jumps |
| 10 | Lantern Hollow | 1,967 m | Dive • glide |
| 11 | Encore Avenue | 2,571 m | Cannon |
| 12 | Skyport Express | 2,529 m | Cannon • glide • cannon |
| 13 | Fossil Falls | 2,531 m | Four cliff jumps |
| 14 | Tideglass Ruins | 2,344 m | Dive • jump • dive |
| 15 | Kitepeak Ridge | 2,547 m | Glide • jump • glide |
| 16 | Brassrail Junction | 2,324 m | Jump • cannon • jump |
| 17 | Orchard Rapids | 2,281 m | Dive • jump • dive |
| 18 | Nimbus Regatta | 2,530 m | Glide • jump • glide |
| 19 | Starforge Loop | 2,559 m | Cannon • glide • cannon |
