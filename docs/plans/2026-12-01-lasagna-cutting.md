# Lasagna cutting: plan

Design: `docs/specs/2026-12-01-lasagna-cutting-design.md` (approved on 2026-12-01).
Branch: `feat/lasagna-cutting`.
Refs #4 and #5.

## Steps

```plaintext
1. Suite first: tests/test_cutting.gd, registered in SUITES as "cutting", with stubs for the
   new methods so that every new case fails on its assertion, not on a parse error.
   -> Verify: check.sh cutting prints FAIL lines for the new cases.
2. SheetModel.cut_across(at) and cut_along(at_column): each returns two new sheets, or none
   when the line misses the dough. A cut across keeps every whole row as it is and gives the
   row that the line crosses to the piece where the cut lands nearer the line. Each piece
   takes its cell length from its exact volume, so the volumes add up to the sheet.
   A cut along snaps to the nearest 5 mm column boundary.
   -> Verify: check.sh cutting. Cases: across cuts meet the line within 1 mm over a sweep of
      a rolled sheet; along cut halves it; volumes add up; each cell keeps thickness,
      moisture, kneading, laminated and breaks; a line off the dough cuts nothing.
3. presentation/cut_line.gd (RefCounted): snap a drag to across or along, reject a short
   drag, measure how much of a piece the line covers, and cut a piece in its own frame.
   -> Verify: check.sh cutting. Cases: snap, short drag, a line that misses.
4. scenes/cutting_place.gd (Node3D): the cutting place beside the machine; "Lay out" moves
   the sheet that is out of the machine there and lays it straight at full length in one
   move; the knife with a plain ruler (no marks); pieces with a gap after each cut; a piece
   dragged off the bench is gone. Hooks in sheet_preview.gd and experiment_1.gd, with the
   controls "Lay out" and "Knife" in the preview and "펼치기" and "칼" in experiment 1.
   -> Verify: check.sh cutting and experiment. Cases: a zigzag stack lays out straight with
      its state; the disc at 0.6 mm gives a 75 x 250 mm piece by scene input; no cut in a
      pass, on a lifted sheet, on a stack, while it moves, or by a short drag; a piece
      dragged off the bench is gone and the others stay; the laid-out sheet is in view.
5. Capture options --lay-out, --ruler and --cuts; frames of the laid-out sheet, the ruler,
   a cut across, a cut along, and the pieces with the scraps, each read by eye.
   -> Verify: capture.sh exits 0 and each PNG shows the step.
6. CLAUDE.md play notes; a dated correction section in the experiment 1 plan.
   -> Verify: trunk fmt, trunk check, check.sh all.
```

Headless Godot runs: one at a time, load average checked first.

## Known limits

- A cut along the sheet snaps to the nearest 5 mm column boundary. The ruler is drawn on that boundary, so the drawn line is still where the sheet separates.
- A piece keeps its cells and takes its length from its volume. Where the row that the line crosses holds more or less dough than the rows of its piece (a round end), the piece's far end can move by up to half a row (2.5 mm). The cut edge of each piece is put on the drawn line.
- A piece at the cutting place is not lifted or moved on the bench; only dragging it off the bench takes it away.
- A sheet laid out while pieces lie at the cutting place goes beside them, 3 cm away on the side away from the machine. When the bench has no room left there, "Lay out" does nothing.
- A sheet folded on the bench stays folded (`SheetModel.folded`) until a pass presses it. A pass at a gap wider than the folded sheet does not press it, so the sheet is still not laid out.

## Correction (2026-12-01, review)

- "Lay out" no longer waits for an empty cutting place; in experiment 1 the second sample lies beside the first one's pieces.
- The knife and presses at the cutting place act only while the selected sheet is laid out.
- A line counts as over a piece only where it lies over cells with dough.
- "Lay out" waits after a fold until a pass presses the sheet.
- In the preview, Dry and the moisture slider act on the pieces once the sheet is laid out.

## Correction (2026-12-01, local review after the build)

- The knife tried only the piece that the line lay over most. When that piece could not be cut there (a single row), nothing was cut, though another piece under the line could be. `CuttingPlace.cut()` now tries the pieces under the line in order of overlap.
- The gap of a cut pushed the pieces past the line on with no check of the bench, so a piece near its edge could be pushed off it. When the far side has no room, the near side moves instead; when neither has room, the cut opens no gap.
- `CutLine.overlap()` counted a row along the line when dough lay on either side of it, so a line along the outline of a round end cut the sheet from edge to edge. Now only rows with dough on both sides count.
- Each of the three has a check in `tests/test_cutting.gd` that failed before the change.

## Correction (2026-12-01, after the first play)

- In play, every cut moved pieces: the gap of each cut (`PIECE_GAP`, 1 cm) pushed all pieces past the line on, and over many cuts the pieces spread across the bench. A cut now moves no piece. The two new pieces meet at the line, and each piece is drawn `CuttingPlace.SEAM` (1 mm) shorter and narrower about its center, so a cut shows as a thin gap. Lines are measured on the pieces without that scale. The bench check for a pushed piece is gone with the push.
- The knife was a thin upright plate, seen from the camera above the bench as a line, and it showed only during a drag. It is now a blade and a wooden handle, tilted about its length so the blade shows, and it follows the pointer over the bench while it is taken. The scene updates it in `_input()`, before the panel can take the motion, and it stays at the pointer after a cut.
