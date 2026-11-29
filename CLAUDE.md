# CLAUDE.md

Sfoglina is a Godot 4.7.2 game about making fresh pasta by hand.
The product brief is `PRODUCT.md`. The current work is experiment 1, planned in `docs/plans/2026-11-28-experiment-1-structure.md`.

## Commands

```bash
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh experiment
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh sim
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh roller
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh presentation
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh sag
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/capture.sh res://scenes/sheet_preview.tscn build/capture/fresh.png --moisture=1.0
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/capture.sh res://scenes/sheet_preview.tscn build/capture/shaped.png --shape=pass,letter,pass,out --top
BLENDER_BIN=/Applications/Blender.app/Contents/MacOS/Blender bash scripts/build_assets.sh
trunk check
```

Godot is not on PATH on this Mac, so set `GODOT_BIN`.
`check.sh all` runs every suite registered in `SUITES` in `tests/run_tests.gd`, and CI runs it on Linux with the pinned Godot version.
`capture.sh` opens a window and saves one frame. Scene options are listed at the top of `scenes/sheet_preview.gd`.
`build_assets.sh` rebuilds `assets/pasta_machine.glb` from `tools/blender/pasta_machine.py` with the Blender version in `.blender-version`. The `.glb` is committed so that CI does not need Blender; change the script and rebuild, and do not edit the `.glb`.

## Play experiment 1

Run the project (F6 for `scenes/experiment_1.tscn`, or F5 for the main scene).
The pasta machine is clamped at the right edge of the bench, and the crank turns in the air beside it.
Use the A/B buttons to put either sheet into the top of the machine; the other rests on the left.
Drag clockwise around the crank to feed the sheet down through the rollers; it hangs and lies down on the bench in front.
Turn the dial in either direction to change the gap between passes.
The panel shows the dial setting and its gap in millimeters, from the manufacturer's approximate chart.
After a pass the sheet is out on the bench: drag its edge upward to lift it, use 반으로 접기 to fold it in half, and use 다시 넣기 to carry it back into the top of the machine.
Use 세 겹 접기 to fold both ends to the middle in three layers, which puts the round ends of the hand-made disc inside and makes the ends straight.
Use 90° 돌리기 to turn a sheet that is out on the bench, so its length becomes its width; a sheet longer than the 150 mm rollers does not turn.
Reset restores both samples.
Finish a pass before switching sheets, folding, or turning.
The clock is frozen by default for repeatable comparison; the clock toggle enables real-time bench drying between passes.
A is fresh and B has 840 seconds of simulated bench drying; the experiment hides these state labels.
Both must still fold and roll, while B resists cranking and sags less.
Both start as a hand-made lump, a round disc: mottled white and yellow, with flour specks and a lumpy surface. The first pass and one or two fold passes at setting 0 or 1 knead the sheet; the pattern fades and is gone when it is fully kneaded. A kneaded sheet springs back about 2% shorter after a pass. Kneading does not change sag or crank load.
Moisture grip and load values are experimental tuning, not measurements.

## Rules

- The result of `scripts/check.sh` is the test result. Godot prints the `PASS:` line and exits 0 even after a runtime `SCRIPT ERROR:`, and `check.sh` fails the run by reading the log.
- `check.sh` runs headless and does not compile shaders. A shader change is verified only by `capture.sh`, which fails on `SHADER ERROR:` in its log while Godot exits 0.
- `sim/SheetModel` is the only owner of dough state (thickness, moisture, laminated). Rendering, sag, and fold animation read it and keep no copy.
- Code in `sim/` extends `RefCounted` and does not use the scene tree, so that `check.sh` can test it headless. `presentation/sheet_visual.gd` and `presentation/sag_grid.gd` follow the same rule.
- A lifted sheet is a strip: `SagGrid` holds one whole edge, solves one chain across it, and copies that profile to every parallel line. A 2D cloth crumpled, stretched, and folded over itself without self-collision. Lifting a corner or part of an edge waits for a later experiment.
- `tests/test_sag.gd` checks each lift case that once broke in the preview, at the preview's step length. Add a case there before changing `SagGrid`.
- A new test suite is registered in `SUITES` in `tests/run_tests.gd`.
