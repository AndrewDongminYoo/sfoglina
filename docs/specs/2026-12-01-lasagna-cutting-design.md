# Cutting lasagna sheets: design

Status: approved by the user, 2026-12-01.
This is the first cutting work after the four pasta machine projects (`docs/specs/2026-11-29-pasta-machine-design.md`).
It covers GitHub issues #4 (the knife and the cut rules) and #5 (cutting the sheet), for lasagna only.
The product context is `PRODUCT.md` sections 2, 4, and 6.

## Why

The first order in `PRODUCT.md` section 4 is one bag of lasagna: roll the sheet, then cut the ends clean and bag it.
The machine work is done: the sheet is rolled, folded, laid in a zigzag, and fed again.
The player cannot cut yet, so no lasagna exists.
`PRODUCT.md` section 6: where the knife is drawn must be the real cut line.

## How the real work goes (from the user)

This is how the user made pasta for sale. It is a reference, not a spec to copy: the game may simplify it for play, and the user says when a simplification feels unreal.

- The edges of a sheet can be trimmed with a bench scraper, not only with a knife. While the machine is in use there is little room for a cutting board, so many makers cut with a scraper on the table. A pizza wheel is also used.
- For parallel lines (ravioli), there is a special cutter with several adjustable wheels.
- Ribbon noodles are cut with a small chef's knife on a floured board.
- The user cuts a finished sheet with a knife against a ruler, exactly.
- All sheets are rolled first and kept under a linen cloth. Then they are cut one after another.
- The user never cuts several layers at once, because the shapes come out uneven.
- In the early, thick stage, pieces cut off while shaping are put on the sheet and rolled with it; they are moist and join in the rollers. Scraps from a sheet rolled to 0.6 mm are dry and cannot be used again: they are cooked that day or thrown away.
- The play space is a wooden bench, so the sheet need not move to a board.
- Lasagna sheets are cut to about the middle size between the top and the bottom of the pan. A usual pan is 9 x 13 inches; a small one is 5 x 7 inches.
- A factory lasagna sheet is about 7.5 cm x 25 cm. Three or four of them lie side by side in a 9 x 13 inch pan. They need not cover all of it, and an overlap is not wrong.
- A sheet 15 cm wide is cut in half along its length and then into lengths of about 25 cm.
- For freezing, cut sheets are stacked with paper between them. To sell dry pasta, the sheets are spread out to dry and then gathered into the bag. A little flour on each layer keeps it from sticking to the paper.
- For ribbon noodles, nobody has fixed whether a ruler is used; a result that is about right is enough.

## Goals

- The player cuts a sheet that lies straight on the bench, out of the machine, with a knife against a ruler. The cut is a straight line, and the sheet separates exactly where the line is drawn.
- A cut runs across the sheet (to set a length) or along it (to halve it or trim a side), from edge to edge.
- Each cut makes two pieces. Each piece keeps the state of its cells (thickness, moisture, kneading, laminated, breaks), and the volume of all pieces is the volume of the sheet before the cut.
- The pieces lie on the bench where they were cut, with a visible gap between them.
- The player can throw a piece away.
- The player moves a finished sheet, also a zigzag stack, to a free place on the bench and lays it out straight at its full length, to cut it there.
- With the current hand-made disc (about 30 g, 29.6 cm³), a sheet at 0.6 mm has about 480 cm² of dough with round ends, so it gives one or two pieces of about 7.5 x 25 cm. With a sheet made wider by a turn, the player can halve it along its length.

## Non-goals

- Ribbon noodles and cutting them (next work).
- The scraper, the pizza wheel, and the multi-wheel cutter.
- Cutting a folded or stacked sheet.
- Putting early scraps back on the sheet to roll them in.
- The linen cloth over waiting sheets.
- Flour, paper, drying, and the bag (issue #9 and later).
- A pan, an order, or a check of the size.

## Anti-goals

- Numbers, marks, or guides that tell the player where to cut. The player judges 7.5 cm and 25 cm by eye.
- A cut that lands somewhere other than where it was drawn.
- No new pasta-making rule in code without the user's confirmation (project memory "Ask domain rules first").

## Decided by the user

- The facts in "How the real work goes".
- This work is lasagna only; ribbon noodles come next.
- A finished sheet is cut against a ruler, on the wooden bench.
- Dry scraps from a thin sheet are not used again.
- The starting lump keeps its size. One lump gives one or two lasagna pieces; a pan takes more than one lump.
- A finished sheet is moved to a free place on the bench and laid out straight before it is cut.

## Decided by the agent (the user can override)

- The tool is a knife with a ruler. The player presses on the bench, drags, and lets go: the ruler lies along the line from the press to the pointer, and the cut is made along it on release. A drag that is too short cuts nothing.
- The ruler snaps to the nearer of the two directions of the sheet (across or along), because lasagna pieces are rectangles. A cut at another angle is not possible in this work.
- A cut goes from edge to edge of the piece under the line. A line that misses the sheet cuts nothing.
- A control ("펼치기" in experiment 1, "Lay out" in the preview) moves the sheet that is out of the machine to the cutting place and lays it straight at its full length, as one move with no input from the player. A stack is unfolded by it.
- A sheet can be cut only when it lies straight at the cutting place: not in the machine, not lifted, and not while it moves.
- A cut piece does not go back into the machine. Cutting comes after the rolling.
- A piece is thrown away by dragging it off the bench.
- Cutting is in both scenes: in experiment 1 for the selected sample, with a control to take the knife ("칼"), and in the preview with English labels.

## Constraints

- The rules in `CLAUDE.md`: `SheetModel` is the only owner of dough state; code in `sim/`, `presentation/sheet_visual.gd`, and `presentation/sag_grid.gd` is `RefCounted` with no scene tree; `SagGrid` changes start with a case in `tests/test_sag.gd`; a shader change is verified only by `scripts/capture.sh`.
- `presentation/sag_grid.gd` is at the gdlint limit of 1000 lines. New code goes in other files.
- The grid of `SheetModel` has cells 5 mm wide, and a pass resamples the rows to about 5 mm long (`_resample_rows`). A cut across the sheet within 1 mm of the line needs the row that the line crosses split or resampled.
- The bench is 1.4 m along the machine axis and 0.5 m across. In front of the machine there is about 0.70 m. The cutting place must hold a sheet of about 1 m straight, stay in view of the fixed camera, and not overlap the other sample in experiment 1.

## Left to the builder

- How a cut splits `SheetModel`: for example a split of the rows or columns into two new sheets, with the row that the line crosses resampled so that the cut is at the line. A cut across the sheet must be within 1 mm of the drawn line along the length. A cut along the sheet may snap to the 5 mm cell boundary; say so in "Known limits" if it does.
- How the pieces are held and drawn (for example one `SheetMesh` per piece), and how the scene chooses which piece a press acts on.
- Where the cutting place is, and whether the camera moves to it.
- The look of the ruler and the knife while dragging, and of the cut edge.

## Verification

- `scripts/check.sh all` passes with new cases:
  - a cut across the sheet makes two pieces that meet at the drawn line, within 1 mm;
  - a cut along the sheet halves it;
  - the volume of the pieces is the volume of the sheet, and each cell keeps its thickness, moisture, kneading, laminated state, and breaks;
  - a zigzag stack is laid out straight at the cutting place at its full length, with its volume and state kept;
  - the hand-made disc at 0.6 mm, laid out, can be cut into a piece of 75 x 250 mm with the scene input;
  - no cut is made in a pass, on a lifted sheet, on a stack, or by a short drag, and a line that misses the sheet cuts nothing;
  - a piece dragged off the bench is gone, and the others stay.
- Each new test fails once against the code without the change before it is trusted.
- `scripts/capture.sh` frames, read by eye: a sheet laid out at the cutting place, the ruler in place, the sheet after a cut across, after a cut along, and the lasagna pieces with the scraps.
- The user plays the result.

## 2026-12-02 correction: centimeter ruler

The user requested a visible measuring ruler while approving the first-sale design.
The earlier no-marks rule is superseded for centimeter graduations and numbers; automatic target cut guides remain excluded.
The sale scene also places a 30 cm ruler beside the selected piece.
See [the sale design](2026-12-01-anonymous-bag-sale-design.md) for the approved size criteria.
