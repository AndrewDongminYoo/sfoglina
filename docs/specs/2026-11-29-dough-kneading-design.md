# Dough kneading: design

Status: approved scope, 2026-11-29.
This is project 2 of 4 in `docs/specs/2026-11-29-pasta-machine-design.md` (section "Order of the four projects").
The product context is `PRODUCT.md` sections 1 to 3.

## Why

A hand-made pasta dough is very firm, so hand kneading leaves it uneven.
The first passes through the machine finish the kneading.
The player must see when the dough is ready from the dough itself, with no score or text (`PRODUCT.md` section 3: show the signals the material gives first).

## How kneading works (from the user)

- A lump that hand kneading did not finish shows white flour and yellow egg in a mottled pattern, flour that has not mixed in, and an uneven, lumpy surface.
- A rolling pin evens this out a little. The machine evens it out much faster.
- The first fold has two purposes: it turns the round lump toward a rectangle so less is trimmed away, and it kneads.
- Folding and rolling again makes the dough smooth and elastic and mixes the egg color. It kneads more because the thicker folded dough is pressed more. A pass without a fold kneads too, but less.
- For a properly made dough, one or two fold passes are enough. A properly made dough can also go 0, 2, 4, 6 with no fold at all and not tear; it then comes out as a long oval sheet.
- Nobody folds twice before one pass: the dough gets too thick to go through, or it forms layers.
- A wet dough can be dusted with flour and folded again and again to dry it. That is the maker's feel.
- Kneading does not change sag. A sheet sags more when it holds too much water; that is moisture, which the model already has.
- A well-kneaded sheet springs back a little after a pass: it gets slightly shorter.
- Dough that is not kneaded enough tears when rolled thin: a crumbly crack at the edge, or a hole where a pocket of flour stayed unmixed. The starting dough of the game is properly made, so this cannot happen in normal play yet.

## Goals

- `SheetModel` holds a kneading value per cell, from 0 (not kneaded) to 1 (fully kneaded). It is the only owner of this value, like thickness and moisture, and the value moves with its cell through roll, fold, and `reverse_rows`.
- A new sheet starts with a low kneading value and a few unmixed flour pockets: cells that start lower than the rest. The pockets use a fixed seed, so every run is the same.
- Each pass raises the kneading value of each rolled cell in proportion to how many millimeters thinner the pass makes it. The first pass (8 to 4.8 mm) and one or two fold passes at setting 0 or 1 (a folded 9.6 mm sheet to 4.8 mm) bring every cell, pockets included, to fully kneaded. The usual ladder without folds (0, 2, 4, 6) kneads less and may leave faint traces of the pattern.
- The dough shader shows a low kneading value as a mottled white and yellow pattern, flour specks at the pockets, and a lumpy surface. The pattern fades as the value rises and is gone at fully kneaded.
- A fully kneaded sheet gets 2% shorter after a pass and, since volume is kept, 2% thicker. A sheet that is not kneaded springs back almost not at all.

## Non-goals

- Tearing. It needs a starting dough that is not properly made, which a later project adds; a rule the player cannot reach in play is not added now.
- Moisture mixing between cells by folding, and drying a wet dough with flour. Both would change experiment 1's comparison of fresh and drying dough.
- Sag and crank load do not depend on kneading.
- Different dough recipes or a mixer upgrade.
- Shaping the round ends into a rectangle (project 3) and handling the dough on the table (project 4).
- Kneading by hand or with a rolling pin in the game.

## Anti-goals

- Text, numbers, or a meter that says how kneaded the dough is.
- No new pasta-making rule in code without the user's confirmation (project memory "Ask domain rules first").

## Decided by the user

- The facts in "How kneading works" above.
- Kneading grows with how much a pass presses the dough, so a fold pass kneads more.
- Springback: 2% shorter per pass for a fully kneaded sheet, almost none for an unkneaded one. A tuning value to adjust after play.
- Tearing is deferred.

## Decided by the agent (the user can override)

- The kneading value is per cell, so the flour pockets can be local.
- The gain uses the thickness a cell is pressed by, its thickness minus the gap, not the thickness it ends with after springback. The two differ by at most the 2% springback, about 0.01 in kneading.
- Known gaps from review: at the start, the unkneaded pattern is already at full strength, so the flour pockets look like the rest of the sheet until the first pass; and folding a sheet with an odd number of rows leaves one single-layer row that setting 0 does not press, so that row stays less kneaded. The usual order of work (even row counts) does not hit the second case.
- Folding combines two layers; the new cell value is the thickness-weighted mean of the two, and the fold pass then raises it.
- Springback is part of the pass in `SheetModel.roll`, applied to the rows the pass has rolled. The sheet comes out slightly thicker than the gap. Correction (2026-11-30, build): a second pass at the same setting would only press the sheet back to the same state and lock the dial for nothing, so the rollers press only cells more than the springback share (2%) above the gap, and a sheet within that share makes the crank spin idle, as for any sheet with nothing to press.
- Experiment 1 keeps its two samples, and both start equally unkneaded, so the comparison of fresh and drying dough is not changed.
- "Sag and crank load do not depend on kneading" is checked on two sheets of the same shape before a pass. After a pass, springback makes them differ in thickness, and the sag they then show follows that thickness, which is expected.

## Constraints

- The rules in `CLAUDE.md`: `SheetModel` is the only owner of dough state; code in `sim/`, `presentation/sheet_visual.gd`, and `presentation/sag_grid.gd` is `RefCounted` with no scene tree; a shader change is verified only by `scripts/capture.sh`.
- The state texture that the shader reads gets the kneading value as one more channel (`presentation/sheet_visual.gd`).

## Left to the builder

- The exact gain per millimeter, within the rule above.
- How many flour pockets, their size, and where they go.
- The look of the mottled pattern, the flour specks, and the lumpy surface.

## Verification

- `scripts/check.sh all` passes with new cases:
  - each pass raises kneading in proportion to the thickness it removes, so a fold pass raises it more than a pass of the ladder;
  - the first pass and one or two fold passes bring every cell, pockets included, to fully kneaded, and the ladder without folds does not;
  - kneading moves correctly through roll, fold, and `reverse_rows`;
  - a fully kneaded sheet is 2% shorter after a pass with its volume kept, and an unkneaded one is not;
  - sag and crank load are the same for two sheets of the same shape that differ only in kneading.
- `scripts/capture.sh` frames of a new sheet, after the first pass, after one fold pass, and after two, read by eye: the pattern is clear at first and gone at the end.
- The user plays the result before any commit plan.
