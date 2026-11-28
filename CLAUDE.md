# CLAUDE.md

Sfoglina is a Godot 4.7.2 game about making fresh pasta by hand.
The product brief is `PRODUCT.md`. The current work is experiment 1, planned in `docs/plans/2026-11-28-experiment-1-structure.md`.

## Commands

```bash
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh sim
trunk check
```

Godot is not on PATH on this Mac, so set `GODOT_BIN`.

## Rules

- The result of `scripts/check.sh` is the test result. Godot prints the `PASS:` line and exits 0 even after a runtime `SCRIPT ERROR:`, and `check.sh` fails the run by reading the log.
- `sim/SheetModel` is the only owner of dough state (thickness, moisture, laminated). Rendering, sag, and fold animation read it and keep no copy.
- Code in `sim/` extends `RefCounted` and does not use the scene tree, so that `check.sh` can test it headless.
- A new test suite is registered in `SUITES` in `tests/run_tests.gd`.
