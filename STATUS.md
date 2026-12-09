# Status (paused Dec 9, 2026)

Development is paused. The code on `main` is round 10, and the zips in `builds/` match it.

## Where work stopped: round 11, racer redesign

New concepts for all 8 racers are designed but not built into the game yet. The game still uses the round 9/10 racers.

- **Juke:** approved, with hair C, a warm face and a smaller smile (concept v8).
- **The other 7:** concept round 2 is done:
  - Riva, Sorrel and Pella are stylised humans, each with their own colour scheme and quirks.
  - Vela is a red-and-white mushroom.
  - Marlo is a baby T. rex.
  - Cedar is a big turtle with no glasses.
  - Brick is a buff gorilla.
- **Concept round 3 started and is unfinished:** scripts were written, and only previews exist for Cedar, Marlo and Vela.
- The concept sources (Blender files and SDF builder scripts) and renders are kept outside this repo with the project files, because they are large high-poly concept models.

## What's next

1. Finish concept round 3:
   - Friendlier pass on all 8: open bright eyes, happy arched brows, warm smiles, livelier poses.
   - Vela's cap must stop reading like a Santa hat (no white bands or stripes, and no spots).
   - Remove the hook-shaped lid lines under Cedar's brows.
   - Make Marlo's arms reach the wheel.
   - Make Sorrel's grease mark and wrench read clearly.
   - Give Pella's hair more shape.
2. Show the concepts and get the OK.
3. Build all 8 into the game as roughly 20k-triangle models through `tools/blender/racer_<name>.py`, then `assets/models/racers/<name>.glb`, then `scripts/kart_model.gd`. Then fix the select-screen framing, run the checks, export Windows and Mac builds, and update `builds/`.

All designs stay original; no likeness to other games' characters.
