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

## Correction (2026-11-28, step 4)

- The lifted sheet is a strip, not a 2D cloth. The mouse holds one whole edge, and the sheet bends only across it. One XPBD chain runs across the held edge through the middle of the sheet, and every parallel grid line takes its profile. The 2D cloth was tried first and dropped: lifting a patch in the middle crumpled the sheet, lifting part of an edge stretched it by about half, and lifting a long edge folded it over itself. Fixing those needs self-collision, which PRODUCT.md section 6 does not ask for. Lifting a corner or part of an edge waits for a later experiment.
- The render grid and the chain have a node spacing of 5 mm, not about 32 x 16 nodes. Node mass scales with thickness times spacing, and bending stiffness with (thickness / spacing)^3, so the shape does not depend on the spacing. The state texture carries the cell detail.
- Bending is a linear constraint that holds each node at the midpoint of its two neighbors. A distance constraint between every second node barely resisted small bends.
- The first two chain nodes are held at the same height, and only their height is held. One held node acted as a hinge, and holding the position along the bench as well left no shape without stretching.
- The hand rises at most 25 cm/s, and the held edge rises at most a third of the span across it, and never above 6 cm. A one-frame mouse yank stretched the held sheet by up to half, and 12 cm on a long rolled sheet stretched it by about 9%.
- Going out from the held edge, a chain node may not come back toward it, and near the bench neighbors keep half a spacing apart. Without this, a fast lift folded the strip back onto itself, and the two layers at the same height showed as stripes.
- The bench has Coulomb-like friction on the velocity a node carries into the next step. Without friction the resting part slid under the held edge. Friction that moved positions back froze a stretched sheet after release.
- Each frame runs 8 substeps of 20 iterations. On the longest sheet of experiment 1 (1241 render nodes), one held frame costs about 23 ms (10 ms chain, 13 ms mesh rebuild), so it drops below 60 fps while held. The preview runs the chain only while the sheet is held or settling.
- The step 4 check measures the lift-off length: how far along the sheet it stays off the bench when its edge is held 3 cm up. The compared pair is the one experiment 1 uses, same thickness, fresh and at the white-pattern stage.

## Correction (2026-11-29, step 5)

- The crank rolls the sheet progressively. `SheetModel.roll(gap, front)` rolls only the rows that start within `front` of row 0, and `RollerModel` passes the length fed so far (roller radius times crank angle). A sheet that only slid into the rollers and became longer when the pass ended would make the circular crank a progress bar, which PRODUCT.md section 1 rules out.
- The resample after a pass now puts the rounding error into `cell_length` and keeps thickness as sampled. Scaling thickness left cells slightly above the gap, so every later feed rolled them again and the sheet crept longer. This also corrects the step 2 description of the resample.
- The crank only turns forward, at most two turns a second. The dial does not move while a sheet is in the rollers. The dial gaps (2.6 mm down to 0.6 mm in nine settings) are unmeasured guesses.
- The sheet node moves so that row 0 is `fed` past the roller line, and the edge grab converts the pointer hit into the sheet's local space. A sheet in the rollers cannot be lifted, and the crank does not turn while the sheet is lifted.
- The step 5 check is `check.sh roller` and `check.sh sim`; the crank feel is judged by play.
