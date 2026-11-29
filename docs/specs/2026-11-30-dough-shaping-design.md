# Dough shaping: design

Status: approved scope, 2026-11-30.
This is project 3 of 4 in `docs/specs/2026-11-29-pasta-machine-design.md` (section "Order of the four projects").
The product context is `PRODUCT.md`, and the kneading work before it is `docs/specs/2026-11-29-dough-kneading-design.md`.

## Why

A sheet that comes out of the first pass has round ends.
When you cut a sheet with round ends into noodles, the noodles at the ends are short.
Thus the maker folds the sheet to make it rectangular before the sheet becomes thin.
The player must see the shape on the sheet itself, with no score or text (`PRODUCT.md` section 3).

## How shaping works (from the user)

- The starting lump is a round disc that the hand presses flat: an ellipse inside the current 80 x 60 mm, 8 mm thick.
- The rollers make the sheet longer only. The sheet does not spread to the sides. Round ends stay round as the sheet gets longer.
- After the first pass the sheet has round ends.
- The usual shaping fold is a letter fold: both ends fold to the middle, and the sheet lies in three layers. The round ends go inside, and the two fold lines become the new straight ends. Then the maker rolls the sheet again at the same setting or a nearby setting.
- Whether to turn the sheet 90 degrees before the next pass depends on the situation. The maker decides.
- A turn is possible only when the sheet is out of the machine and its new width is not more than the roller width (150 mm).
- The shaping is good when the ends are straight and the width is the same along the length.
- The fold in half stays.

## Goals

- `SheetModel` holds a presence mask per cell: the outline of the sheet. The mask moves with its cell through every row change that the other per-cell arrays follow: create, roll and its resampling (also for a partial feed), the fold in half, the letter fold, `reverse_rows`, and the turn.
- An empty cell has no dough. It has no thickness and no volume, the rollers do not press it, it does not break, and it is not drawn.
- `create_hand_made()` starts with an elliptical outline. `create()` stays a full rectangle, so the tests that use it do not change.
- `SheetModel.letter_fold()` folds both ends to the middle in three layers, a third of the length. The layers merge as in the fold in half: thickness adds, kneading and moisture are thickness-weighted means, and dry layers stay laminated. A fold edge goes into the machine first.
- `SheetModel.turn()` turns the sheet 90 degrees: rows become columns, and damage turns with its cells. The turn does not occur when the new width is more than 150 mm.
- The rollers do not take a sheet wider than 150 mm.
- Both scenes get a letter fold control and a turn control ("세 겹 접기" and "90° 돌리기" in experiment 1, English in the preview). They have the same guards as the fold and "feed again".
- A shape measure: end fill (how much the first and last rows with dough differ from the full width) and width spread (how much the width changes along the length).

## Non-goals

- Cutting the ends off with a knife.
- Spread to the sides in the rollers.
- Folding the sheet by dragging it by hand. The fold is a control.
- Showing a score, a number, or text for the shape.

## Anti-goals

- No new pasta-making rule in code without the user's confirmation (project memory "Ask domain rules first").

## Decided by the user

- The facts in "How shaping works" above.
- The letter fold is the standard shaping fold. The fold in half stays.
- The maker decides when to turn the sheet.

## Decided by the agent (the user can override)

- The mask is a byte per cell, like `laminated`. An empty cell keeps a thickness of 0. Its other values have no meaning, and every reader that takes a mean skips it: the grip of the rollers, the kneading tests, the sag grid, and the state texture.
- The hand-made ellipse fills each cell whose center is inside it. On the 16 x 12 grid, the rows hold 6, 10, 12, 14, 16, 16, 16, 16, 14, 12, 10, and 6 cells. The flour pockets go only in cells with dough.
- The fast edge drying follows the outline. A cell with dough is an edge cell when it is on the grid border or next to an empty cell.
- The letter fold is two folds in half, each at a third of the length. Thus the layers merge, bond, and break along the creases with the same code as the fold in half. Rows that do not divide by three stay in the middle part. Row 0 and the last row are both creases, so the sheet is not turned around after a letter fold.
- The turn is a rotation, not a mirror: the first column becomes row 0. The cell width and the cell length change places. Damage intervals run along rows, so a turn gives each damaged span the whole cells that it touches across the sheet. A break of whole cells keeps its size, and four turns give the same sheet.
- A turn is refused when the sheet is in the top of the machine. The fold and the letter fold take the sheet out of the machine first, as the fold in half did.
- The sag grid treats a grid line that is partly empty as lighter and less stiff by the share that has no dough. Where the middle line has no dough, a node reads the dough on the rest of its line. A press on an empty corner does not hold the sheet.
- The mesh draws a grid quad when any cell it covers has dough, so dough in cells smaller than a quad is not dropped, and it does not draw a quad over empty cells only. Thus the drawn outline can be up to one quad (5 mm) wider than the model's outline. Walls stand along the drawn outline. The shader is not changed. The state texture gives an empty cell the state of a neighbor with dough, so that the texture filter does not mix empty values into the outline.
- Known gap: the shader still cracks the edge by the distance to the grid border. On a round outline the crack pattern shows only where the outline touches the border. The walls along the outline still drop out where the dough cracks, because that depends on the moisture of each cell.
- Known gap: on the 5 mm grid, the fold lines lie where the disc is one cell narrower at each side. Thus after a letter fold and a pass, the ends hold 14 of 16 cells, and each corner loses one cell.

## Constraints

- The rules in `CLAUDE.md`: `SheetModel` is the only owner of dough state; code in `sim/`, `presentation/sheet_visual.gd`, and `presentation/sag_grid.gd` is `RefCounted` with no scene tree; `tests/test_sag.gd` gets a case before `SagGrid` changes.

## Verification

- `scripts/check.sh all` passes with new cases:
  - a hand-made sheet is a round disc, and after the first pass it still has round ends and the same width;
  - after a letter fold and a pass, the end fill is at least 0.85 (it was under 0.5) and the width spread is at most 0.15;
  - a turn and passes make the sheet wider;
  - every shaping step keeps the volume;
  - a turn is a rotation, four turns give the same sheet, and a sheet longer than 150 mm does not turn;
  - empty cells have no thickness after every change, and brittle dough breaks only where there is dough;
  - the rollers do not take a sheet wider than 150 mm, and grip reads only cells with dough;
  - the sag grid stays finite with a hole under its middle line, and a press on an empty corner misses;
  - the mesh draws no part of an empty corner and puts walls on the outline;
  - both scenes refuse the letter fold and the turn during a pass, refuse the turn in the machine, and finish a pass after each.
- Each new test fails once against the code without the change before it is trusted.
- `trunk fmt` and `trunk check` pass on the changed files.
- `scripts/capture.sh` frames, read by eye: the round start, after the first pass, after a letter fold, after the next pass, and after a turn.
  A letter-folded sheet is about square, so after a turn its width stays about the same. To see the turn make the sheet wider, turn it after the first pass (`--shape=pass,out,turn --top`).
