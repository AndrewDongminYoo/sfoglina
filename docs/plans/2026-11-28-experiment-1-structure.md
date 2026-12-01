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

## Correction (2026-11-29, brittle dough, before step 6)

- Experiment 1 asks which sheet can be folded and rolled again. The signal is breakage, not layers in the cross-section: dough past `SheetModel.BRITTLE_MOISTURE` (0.55, unmeasured) breaks when folded (along the crease), lifted (next to the fingers), or rolled (where the rollers press it). A broken cell stays broken, and a broken line has almost no bending stiffness, so the sheet folds there.
- The signals come in this order on a sheet left open: edge cracks (about 10 minutes), white pattern (12), folds stop bonding (18), brittle (about 27 at the center). A headless check keeps brittle after bonding.
- A bend breaks brittle dough when its strain, curvature times half the thickness, exceeds `BREAK_STRAIN` (5%). A curvature limit did not work: dry dough is so stiff that a lift never bent it past one.
- The sheet is not split into pieces; a break shows as a ragged crack through the broken cells. Splitting the mesh and the sag grid is out of scope.
- Roller controls after play: the crank is grabbed anywhere on the circle it sweeps, because the knob swings behind the side plate and into the bench at some angles, and with a sheet in the rollers nothing else could be pressed. With nothing thicker than the gap, the crank spins idle instead of starting a pass; cranking past the end of a pass started a pass that changed nothing but locked the dial.
- The dial turns by a drag around it, not by taps. A pass that thins the sheet by more than `RollerModel.EASY_DRAFT` (0.75 mm) makes the crank heavy: it turns less than the hand drags, down to a quarter at `MAX_DRAFT` (1.3 mm). Beyond that the rollers slip and nothing goes in. Both values are unmeasured; they keep the usual two settings at a time easy all the way down, and they stop 2.6 mm to 0.6 mm in one pass. The widest setting has no draft limit: dough is folded and rolled again and again there, so dough folded two or three times (12 to 24 mm) goes through it.
- On a sheet this dry the edges are already ragged, so a crease crack along the near edge is hard to tell from the edge cracks in a top view. Step 6 framing should show the crease away from the outline.

## Correction (2026-11-29, playable comparison)

The operator confirmed that moderately dry dough sags less and needs more crank effort, but still rolls normally.
Severely dry dough is not gripped: the crank spins and the sheet does not advance.
The first comparison uses fresh and moderately dry sheets, not a success/failure pair.

1. Add moisture-dependent crank load and slipping in `sim/roller_model.gd`.
   Verify identical sheets feed different distances for the same pointer motion, both complete a pass, and severe dryness spins without feed even at the widest gap.
2. Add `scenes/experiment_1.tscn` and its script, reusing preview handling with two independent sheets and one roller.
   Keep A/B state labels hidden, allow selecting, lifting, folding, cranking, and resetting; freeze drying by default for a controlled comparison, with an optional clock toggle.
   Register a scene integration suite covering switching, input release, reset, and both complete passes.
3. Set the experiment as the main scene and document its controls in `CLAUDE.md`.
   Run all headless suites and real rendered captures, then inspect the image and perform an independent diff review.

Moisture thresholds, load strength, and sample age are tuning values, not measured pasta-making facts.
Use the existing primitive tools; new assets are unnecessary for this comparison.
Do not commit until the operator has played and approved a commit plan.

### Review corrections

Grip is checked when a pass starts, so resampling dry edge rows cannot strand a sheet mid-pass.
The optional clock advances bench drying between passes only.
A released, parked sheet settles over subsequent frames instead of blocking the selection callback.

The crank input is read on the knob's rotation plane, and the display direction follows the camera side.
This keeps the visible knob following a clockwise pointer in both scenes and avoids grabbing the adjacent sheet edge as a crank gesture.
Broken cells transfer to every overlapping resampled row so a narrow crack cannot disappear between sample centers.

## Correction (2026-11-29, damage transport)

Repeated overlap-OR resampling expanded a narrow crack into intact material during progressive rolling.
The model now retains continuous damage intervals per column in row coordinates, transforms their endpoints through rolling and folding, and derives the cell mask for rendering and sag.
Rasterized flags never become the source of the next damage transform.
The regression checks progressive feed sizes, volume correction, uneven folds, and newly registered damage after rolling.

## Correction (2026-11-29, pasta machine)

The flat-on-bench roller is replaced by a clamped pasta machine, as designed in `docs/specs/2026-11-29-pasta-machine-design.md` and planned in `docs/plans/2026-11-29-pasta-machine.md`.

- The machine is `assets/pasta_machine.glb`, built by `tools/blender/pasta_machine.py`. The two rollers sit side by side with a vertical gap 105 mm above the bench, so the sheet goes in from the top and comes out at the bottom. The crank turns the front roller. Dimensions other than the 150 mm roller width are estimates from photos.
- The dial follows the Marcato Atlas 150 chart: 10 settings, 4.8 mm to 0.5 mm. The draft limits are shares of the thickness: easy up to 45% thinner, heavy up to 60%, slip above. Settings 0 and 1 have no draft limit, so folded dough goes through them. A sheet starts 8 mm thick. The user confirmed these values by feel; they are not measurements.
- `RollerModel.loaded` is true while the sheet sits in the top of the machine. A finished pass leaves the sheet out on the bench in front, and the crank spins idle until "feed again" (다시 넣기) puts it back, row 0 first. Fold takes the sheet out, folds it, and turns it end for end (`SheetModel.reverse_rows`) so the folded edge goes in first.
- While a sheet is in the machine, `SagGrid` runs in feed mode: the part not yet fed lies on a fixed entry path over the back of the machine, the rollers guide the fed part straight down for 12 mm, and the rest hangs free, reaches the bench, and lies down in front. It is still one chain (the strip rule). A stiffer sheet lands further in front of the gap.
- Lifting is allowed only when the sheet is out of the machine.
- The camera looks at the machine from the front on the crank side, so the crank orbit shows as a wide ellipse and the knob never goes under the bench.

## Correction (2026-11-30, kneading)

The dough now has a kneading state, as designed in `docs/specs/2026-11-29-dough-kneading-design.md` and planned in `docs/plans/2026-11-30-dough-kneading.md`.

- `SheetModel.kneading` is a per-cell value from 0 to 1 that moves with its cell through roll, fold (thickness-weighted mean), and `reverse_rows`. Both samples start with `SheetModel.create_hand_made`: kneading 0.25 and a few flour pockets at 0, placed by a fixed seed.
- A pressed cell gains `KNEAD_PER_METER` (100 per meter, 0.1 per millimeter) times the thickness pressed out of it. The first pass and one or two fold passes at setting 0 knead every cell fully; the ladder 0, 2, 4, 6 without a fold leaves faint traces.
- A pressed cell springs back by 2% times its kneading, so a kneaded sheet comes out slightly thicker than the gap and shorter, with its volume kept. A cell is pressed only when it is thicker than the gap by more than this margin, so a row already through is not pressed again, and the crank still spins idle when nothing is thick enough to press.
- The shader shows low kneading as white and yellow blotches, flour specks, and a lumpy surface that fade to none at full kneading. Sag and crank load do not read kneading.
- The two samples start equally unkneaded, so the comparison of fresh and drying dough does not change.

## Correction (2026-11-30, dough on the table)

The sheet that comes out of the machine is now laid on the bench, as designed in `docs/specs/2026-11-30-dough-on-the-table-design.md` and planned in `docs/plans/2026-11-30-dough-on-the-table.md`.

- Row 0 stays where it first touches the bench, and the sheet is laid from it toward the front. The laid part is placed on a path (`LaidPath`) and is not solved; only the part between the tip and the roller exit is one chain. The free hand is a support line under that part.
- The player folds by stopping the crank and dragging the hanging part back toward the machine. The lay direction then reverses, and the next part lies on top. With no fold, the end of a long sheet hangs over the front edge of the bench in a loop.
- At the end of a pass the hand lays the rest down in the same direction, with no fold. A sheet laid straight is taken by the edge lift where it lies. A stack is not lifted by an edge. "Feed again" turns a stack over the machine as it is and feeds row 0 first; the layers under the top one stay behind the machine until the crank pulls them in, and the next pass lays the sheet anew.
- A thin sheet in the air is translucent, so the bench or the machine shows through it.
- While a sheet is laid, where it lands is set mostly by the tip of the laid part, not by stiffness. The drying sample keeps less slack in the part that hangs (`LAID_SAG` falls with the cube root of its stiffening, a tuning value), so it hangs in a wider bend: in the test case it passes 1.6 cm above the bench 16 mm in front of the gap, against 8 mm for the fresh sample. The samples still differ in the edge lift between passes and in crank load.
- Switching samples keeps a laid sheet: a selected sample that a pass laid on the bench, straight or in a stack, waits in front of the machine until "feed again".

## Correction (2026-12-01, lasagna cutting)

The finished sheet can now be cut, as designed in `docs/specs/2026-12-01-lasagna-cutting-design.md` and planned in `docs/plans/2026-12-01-lasagna-cutting.md`.

- 펼치기 moves the selected sample, when it is out on the bench, to the cutting place beside the machine on the dial side and lays it straight at its full length. That sample does not come back to the machine, and its selection button stays disabled; the other sample is still rolled as before, and 펼치기 lays it out beside the first one's pieces, on the side away from the machine.
- The knife and the cutting place take input only while the selected sample is laid out, so the sample at the machine keeps its edge lift and its fold in a pass. The camera looks at the cutting place while the selected sample is there.
- A sheet folded with 반으로 접기 or 세 겹 접기 is not laid out until a pass presses it (`SheetModel.folded`), because several layers are not cut at once.
- With 칼, a drag on the bench lays a plain ruler and cuts the piece under it from edge to edge on release. Without the knife, a piece dragged off the bench is gone.
- `SheetModel.cut_across` and `cut_along` return two new sheets; every cell keeps its state, and the volumes add up to the sheet.
- The bench clock also dries the pieces at the cutting place.
