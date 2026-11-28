# Experiment 1 structure: dough material and handling

Approved on 2026-11-28.
The product context is in `PRODUCT.md`, section 7, item 1.

## Goal

Two dough sheets come from the same roller.
One sheet is worked at once. The other sheet stays on the bench until the white pattern shows.
The player lifts and folds both sheets with no text and no score.
The experiment passes when the player can tell which sheet bends better and which sheet can be folded and rolled again.

## Decisions

- Platform: Steam (PC), mouse only. Gamepad is not in scope.
- Engine: Godot `4.7.2.stable.official.ed1daf0bf`, typed GDScript, Forward+ renderer.
- One source of dough state. `SheetModel` is a `RefCounted` object with no scene tree dependency. Each grid cell holds thickness, moisture, and a laminated flag. The mesh, the shader, the sag grid, and the fold result only read this model.
- Rolling keeps volume. Cell size stays constant. When the sheet gets thinner, the model adds rows along the length. Width stays constant.
- Folding is a discrete operation, not a physics simulation. One half mirrors onto the other half and the cells merge. Above a moisture threshold, the layers bond and the thickness adds. Below the threshold, the cell gets the laminated flag, and the cross-section shows layers. The screen shows only an animation of this result.
- Lift and sag use a small custom Verlet grid (about 32 x 16). Stiffness per vertex comes from thickness and moisture. The plan does not depend on `SoftBody3D`.
- The shader reads moisture and thickness from a small `ImageTexture` by UV. Simulation resolution and render resolution are independent.
- The roller and the bench are primitive meshes. Blender assets are not in scope.
- A debug panel gives a time scale, a "dry to white-pattern stage" control, and a dough cover toggle.

## Layout

```log
project.godot          Forward+
.godot-version
sim/                   SheetModel, roll, dry, fold (RefCounted only)
presentation/          sheet mesh, dough shader, sag grid, roller, dial, crank
scenes/experiment_1.tscn
debug/                 time scale, dry-to-stage, cover toggle
tests/run_tests.gd     suite registry, prints "PASS: <suite> checks=N failures=0"
scripts/check.sh       runs Godot headless through GODOT_BIN and greps the log
```

Godot exits with code 0 after a script error.
Thus `scripts/check.sh` fails when the log contains `SCRIPT ERROR:`, `ERROR:`, or `FAIL:`, and when the `PASS:` line is missing.

## Steps

```plaintext
1. Project skeleton, test runner, check.sh, trunk (gdformat, gdlint)
   -> Verify: bash scripts/check.sh sim prints "PASS: sim checks=1 failures=0".
      Before that, a deliberately failing check makes check.sh fail.
2. SheetModel: roll, dry, fold
   -> Verify: check.sh sim. Volume is the same before and after a pass.
      Moisture only goes down. The cover slows drying.
      A wet fold adds thickness. A dry fold sets the laminated flag.
3. Sheet mesh and dough shader
   -> Verify: manual. Lower moisture with a debug slider; the white pattern shows.
      Laminated cells show layers in the cross-section. Save a screenshot.
4. Lift and sag
   -> Verify: check.sh. At the same lift height, a thinner or wetter sheet tip drops more.
      Manual: lift an edge with the mouse.
5. Roller, dial, crank
   -> Verify: check.sh. One pass at gap g sets thickness to g and increases length by the same ratio.
      Manual: check the feel of the circular crank drag.
6. Two-sheet comparison scene
   -> Verify: PRODUCT.md section 7, item 1, judged by play.
```

Headless Godot runs follow the machine limit: at most 2 at the same time, and only when the load average is below 8.

## Correction (2026-11-28, step 2)

The cell size across the sheet (`cell_width`) is constant, but the cell size along the sheet (`cell_length`) is not.
After a pass, the row count is the new length divided by `cell_width`, rounded, so `cell_length` stays near `cell_width` but differs from it by the rounding.
When rows have different thicknesses, the resample scales thickness by the rounding error so that the volume stays exact.

## Correction (2026-11-28, step 3)

The main drying signal is a cracked, ragged edge, not layers in the cross-section.
Edges dry faster, so they crack first, and that is the warning to finish the sheet while folds in the center still bond.
`SheetModel.CRACK_MOISTURE` sets the stage, and a headless check keeps it before the center reaches `BOND_MOISTURE`.
The step 3 manual check is therefore the drying sequence from fresh dough (`--dry-seconds`), not the laminated cross-section.
The laminated seam stays in the shader, but it is not a signal that experiment 1 tests.
