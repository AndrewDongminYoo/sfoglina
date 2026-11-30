# Dough on the table: plan

Design: `docs/specs/2026-11-30-dough-on-the-table-design.md` (approved on 2026-11-30).
Branch: `feat/dough-on-the-table`.

## Model

- `presentation/laid_path.gd` (`LaidPath`, `RefCounted`) is the laid sheet: a path on the bench in sheet-local Z and Y. It holds the Z where row 0 lies, the fold arcs, and the tip arc, all in meters of sheet from row 0. Arcs survive the row resampling of `SheetModel.roll`; row indices do not.
- Layer `n` runs from fold `n - 1` (or row 0) to fold `n` (or the tip). Even layers go to the front (-Z), odd layers go to the machine (+Z). A layer that reaches the front edge of the bench goes over it in a loop that hangs down. A layer that goes to the machine stops at the Z of row 0, and the sheet after it hangs from the gap until the player folds.
- Layers lie flat on each other. The grid nodes lie at the bottom of each layer, and `SheetVisual` draws the thickness upward on the bench.
- In feed mode, `SagGrid` places every chain node with an arc below the tip on the path, the same way it places the entry path. Only the chain nodes between the tip and the roller exit are solved, as one chain. The chain does not go below the top of the stack.
- The free hand holds the hanging part under its middle: it is a support line from the tip up to half the height of the roller exit, under the gap. The hanging part rests on it or arches over it.
- The tip arc `s` comes from `s + (length of the support path from tip(s) to the exit) + sag = fed - EXIT_GUIDE`, found by bisection once a frame. `sag` is the slack that the hanging part had when row 0 first touched the bench, and at least `LAID_SAG`. This is not a solve, and the laid nodes do not move.
- While a layer goes to the front, the sheet after the tip turns up toward the gap on a placed curl, so a node goes round the turn instead of jumping over the tip.
- The fold gesture: while the crank is stopped in a pass, the player presses the hanging part and drags it the other way. While dragging, the hanging nodes follow the pointer on a curve with no solve. On release, the tip becomes a fold and the lay direction reverses.
- At the end of the pass, the part that still hangs is laid in the current direction. A straight sheet with no fold and no overhang becomes a plain sheet on the bench, so the edge lift still works on it.
- "Feed again" on a stack turns it over the machine onto the bench behind it, as it is. Row 0, which was at the bottom near the machine, is then on top near the machine. Then the sheet goes in, row 0 first, and the rest lies straight behind the machine as before.
- Translucency: `SheetVisual` writes an opacity per vertex in `COLOR.a`. Nodes in the air (hanging, lifted, or over the bench edge) of a thin sheet get an opacity below 1. The values are tuning values.

## Steps

```plaintext
1. LaidPath and SagGrid laying. Cases in tests/test_sag.gd first, each seen to fail:
   a long sheet lays to the front and hangs over the bench edge with no fold; a fold at the tip
   reverses the direction; the next part lies on top in the other direction; row 0 stays at the
   bottom; laid nodes do not move during the pass or a drag; laying and folding do not change
   the volume or the sheet state; the hanging part is translucent only when thin.
   Rewrite _fed_sheet_hangs_and_lands: row 0 now stays where it landed, and the sheet is laid
   toward the front from it.
   -> Verify: check.sh sag and presentation.
2. Scenes: fold drag in sheet_preview.gd (hit test on the hanging nodes only), end of pass,
   no edge lift on a stack, feed again from a stack (turned over behind the machine), clear the
   stack in fold, letter fold, turn, and reset. Capture options --lay and --thin.
   Cases in tests/test_experiment.gd first: the drag folds at the tip; feed again from a stack
   puts row 0 at the gap and keeps the pass count; A/B switching keeps a parked stack.
   -> Verify: check.sh experiment.
3. Shader: translucency from COLOR.a.
   -> Verify: capture.sh frames: an even zigzag at 0.6 mm, an uneven zigzag, an overhang with no
      fold, a thin sheet hanging with the bench behind it; an existing flat capture for
      regressions. Read each image.
4. Docs: CLAUDE.md play notes; a dated correction in docs/plans/2026-11-28-experiment-1-structure.md.
5. Gates: trunk fmt, trunk check, check.sh all.
```

Headless Godot runs: one at a time, load average checked first and below 8.

## Correction (2026-11-30, during the build)

- A stack that waits behind the machine through the next pass needs the pulled layer to slide or a fold to roll; a fixed stack cannot be reached from the entry path. The stack is carried over as it is and then goes in straight.
- Without a hand, the part between the tip and the gap fell back onto the stack, and each newly laid node jumped over the tip. The support line and the curl were added for that. `_progressive_feed_does_not_kick` leaves out the 3 cm past the tip, where the sheet turns.
- At the end of a pass, the rest of a layer that goes to the machine is folded back at the machine end instead of laid under the machine.
- Layers stack at least 2 mm apart, so that a stack of 0.6 mm layers shows its folds.
- A laid layer has its rows the other way round from a flat sheet, so `SheetVisual` turns the normal of a node on the bench upward.
- Captures: `--thin`, `--lay`, `--table`, `--front` in `scenes/sheet_preview.gd`.

## Correction (2026-11-30, after the first review)

This replaces the second and third items of the correction above, and the model item on the end of the pass.

- At the end of a pass no fold is made that the player did not make. The laid part stays as it is, and over `SagGrid.REST_FRAMES` the hand lays the part that still hangs down in the current direction, with no jump. A layer that goes to the machine is laid only up to the Z of row 0; the rest of the sheet then falls onto the stack by the solve.
- A straight laid sheet stays where it lies. The edge lift takes it there: `hold_edge` turns it into a plain sheet with its rows reversed and moves no node. `SheetVisual.thickness_up` reverses the thickness of such a sheet in the air too.
- `_progressive_feed_does_not_kick` again measures every chain node. The stretch sweep back from the roller exit runs on every other iteration, so the hanging chain still converges for a 1.8 m sheet and no node near the tip moves 1 cm in a step.
- With the hand holding the hanging part from the tip to the gap, the tip moves forward about half as fast as the sheet comes out. The laid part reaches the front edge of the preview bench, 0.74 m in front of row 0, only for a sheet of about 1.6 m or more (in the test, from 1.57 m fed); `_long_sheet_lays_to_the_front_and_over_the_edge` uses a 1.8 m sheet and the preview bench.
- `_drying_sheet_hangs_stiffer` is back to its first form (5 mm). It fails: both samples lie on the support line of the hand, and they land 0.6 mm apart. This waits for a decision from the user.
- "Feed again" from a stack still goes in straight after the turn over the machine; the spec asks for the stack to stay behind the machine. This is open.

## Correction (2026-11-30, after the second review)

- The landing point of a laid sheet comes from the length budget of `SagGrid._lay()`, which did not read stiffness, and the old check read it only to the 5 mm node spacing. The least slack of the hanging part now falls with the cube root of the stiffening of the dough (`LAID_SAG`, a tuning value; fresh dough is unchanged). `_drying_sheet_hangs_stiffer` now reads where the hanging part passes 2 × `LAID_CURL` above the bench: 8.0 and 8.8 mm in front of the gap before the change (fails), 8.0 and 16.4 mm after it. The 5 mm threshold is kept.
- Switching samples no longer puts a sheet that a pass laid on the bench into the machine: it waits in front of the machine, as it is, until "feed again", and it goes on settling. `_fold_on_the_table` switches A to B to A, and `_switch_back_while_laying` switches back while the hand lays the rest down.

## Correction (2026-11-30, after the third review)

This closes the open item on "feed again" from a stack in the correction after the first review, and replaces the first item of the correction during the build.

- `SagGrid.feed()` takes the turned stack when a pass starts. `EntryFeed` (`presentation/entry_feed.gd`) now places every chain node that is not yet through the gap: on the straight entry path as before, or, from a stack, taut along the entry path, over the near end of the stack, and down to the point in the stack that the sheet just reaches. The chain nodes after that point stay where they lie, so the top layer is pulled off and the layers under it wait behind the machine. This is placed once per `feed()` call, with no solve.
- The end of the taut part is interpolated between two chain nodes. With the end on a node, the part on the line moved about 9 mm each time the end moved on by one node.
- A roll lengthens only the part through the gap, so `SagGrid.rebuild()` keeps the stack in place counted from the far end of the sheet.
- How a real stack is pulled in (the top layer slides, the fold rolls) is not in the spec. The taut line is a placeholder for that rule.
- `SagGrid` and `tests/test_sag.gd` are at the gdlint limit of 1000 lines a file. The entry path placement moved out of `SagGrid` into `EntryFeed`, and the new case is in its own suite, `entry` (`tests/test_entry_feed.gd`).
- Tests: `_feed_from_a_stack_keeps_it_behind_the_machine` in `tests/test_entry_feed.gd`, and `_feed_again_from_a_stack` in `tests/test_experiment.gd` now reads the drawn positions behind the machine after the move and while cranking. Both failed before the change.

## Decisions by the user (2026-11-30, after the build)

- The user accepts the tuning rule that a stiffer sheet hangs with less slack, so its hanging part arches further in front of the gap (`LAID_SAG`). This closes the open item on `_drying_sheet_hangs_stiffer` in the correction after the first review.
- The user confirms how a stack goes in on "feed again": the top layer is pulled up over the machine, and the layers under it wait behind the machine until their turn. The taut line in `EntryFeed.place()` is no longer a placeholder.

## Correction (2026-11-30, after the local review that followed)

- "Feed again" waits until the hand has laid the rest of the sheet down (`SagGrid.resting`). Before, it took the sheet in mid-pose.
- Experiment 1 does not switch samples while a stack fed again waits in the machine (`SagGrid.fed_from_stack`). Before, the switch laid the stack flat. A pass already refuses the switch; this extends the same rule to the time before the first crank. A stack that the rollers cannot press even at the thinnest setting, or that dried below `RollerModel.GRIP_MOISTURE` while it waited, does not hold the samples, so the switch can still take it out. Right after a pass the sheet is as thin as the gap, so the current setting is not the test: the player turns the dial thinner first.
- "Feed again" on a sheet laid over the front edge of the bench (`LaidPath.overhangs()`) takes it in straight, as before this project. Turned over, the loop over the edge would rise into the air past the bench behind the machine.
- `dough.gdshader` writes `ALPHA`, which sent the whole sheet through the transparent pass with no shadow. The `depth_prepass_alpha` render mode brings the shadows back. Checked by capture (`--thin=7 --lay=0.05`): with the change, no bench pixel differs from the shader without `ALPHA`; without it, 1,685 bench pixels were about 51 levels brighter. The thin hanging sheet still shows the bench through it (`--thin=8 --lay=0.05 --closeup`).

## Correction (2026-11-30, after the first play)

- In play, the hanging part stretched like a rubber band while it was dragged, and no fold came. The curve in `SagGrid._follow_drag()` was not limited to the length of the hanging part, so a far pointer stretched the sheet up to about 13 times (measured in `tests/test_experiment.gd`). `HandSupport.drag_points()` now draws a hand beyond reach back toward the middle of the tip and the exit until the curve is as long as the hanging part, and spaces the nodes by distance along the curve. The curve ends at the exit guide, so its length is `_fed - EXIT_GUIDE` less the arc of the tip. Where the curve runs under the bench or the stack, it is lifted onto them before its length is measured; lifting each node afterwards stretched a low drag about 1.3 times. While the hand drags the part, the support line of the free hand does not apply. `presentation/sag_grid.gd` is now at the gdlint limit of 1000 lines.
- The fold came only when the hand let go, and only for a drag against the lay direction, with nothing to show which way that is. With the user's agreement, the fold now comes as soon as the drag against the lay direction is `FOLD_DRAG` long, once per drag, and the panel says during a pass which way to drag (toward the machine or toward the front).
