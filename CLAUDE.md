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
trunk check
```

Godot is not on PATH on this Mac, so set `GODOT_BIN`.
`check.sh all` runs every suite registered in `SUITES` in `tests/run_tests.gd`, and CI runs it on Linux with the pinned Godot version.
`capture.sh` opens a window and saves one frame. Scene options are listed at the top of `scenes/sheet_preview.gd`.

## Play experiment 1

Run the project (F6 for `scenes/experiment_1.tscn`, or F5 for the main scene).
Use the A/B buttons to load either sheet into the same roller; the other rests on the left.
Drag an edge upward to lift, drag clockwise around the crank to feed, and turn the dial in either direction to change the gap.
The panel shows the current roller gap in millimeters, marked as a provisional value.
Use Fold to fold the active sheet in half and Reset to restore both samples.
Finish a pass before switching sheets or folding.
The clock is frozen by default for repeatable comparison; the clock toggle enables real-time bench drying between passes.
A is fresh and B has 840 seconds of simulated bench drying; the experiment hides these state labels.
Both must still fold and roll, while B resists cranking and sags less.
Moisture grip and load values are experimental tuning, not measurements.

## Rules

- The result of `scripts/check.sh` is the test result. Godot prints the `PASS:` line and exits 0 even after a runtime `SCRIPT ERROR:`, and `check.sh` fails the run by reading the log.
- `check.sh` runs headless and does not compile shaders. A shader change is verified only by `capture.sh`, which fails on `SHADER ERROR:` in its log while Godot exits 0.
- `sim/SheetModel` is the only owner of dough state (thickness, moisture, laminated). Rendering, sag, and fold animation read it and keep no copy.
- Code in `sim/` extends `RefCounted` and does not use the scene tree, so that `check.sh` can test it headless. `presentation/sheet_visual.gd` and `presentation/sag_grid.gd` follow the same rule.
- A lifted sheet is a strip: `SagGrid` holds one whole edge, solves one chain across it, and copies that profile to every parallel line. A 2D cloth crumpled, stretched, and folded over itself without self-collision. Lifting a corner or part of an edge waits for a later experiment.
- `tests/test_sag.gd` checks each lift case that once broke in the preview, at the preview's step length. Add a case there before changing `SagGrid`.
- A new test suite is registered in `SUITES` in `tests/run_tests.gd`.
