# Dough shaping: plan

Design: `docs/specs/2026-11-30-dough-shaping-design.md` (approved on 2026-11-30).
Branch: `feat/dough-shaping`.

## Steps

```plaintext
1. SheetModel: a per-cell presence mask carried through create, roll (resample), fold,
   reverse_rows; empty cells have no thickness, do not break, and are skipped by the edge test
   for drying; create_hand_made() starts as an ellipse.
   -> Verify: check.sh sim. Existing cases pass with kneading means over cells with dough.
      New cases: round disc; first pass keeps round ends and width; empty cells have no dough;
      outline cells dry faster.
2. SheetModel.letter_fold() and turn(), end_fill() and width_spread(); RollerModel.ROLLER_WIDTH,
   fits(), and mean moisture over cells with dough.
   -> Verify: check.sh sim and roller. Cases: letter fold squares the ends and merges three
      layers; turn rotates, four turns give the same sheet, a sheet over 150 mm does not turn;
      a turn widens the sheet; every step keeps the volume; a wide sheet does not go in.
3. SagGrid and SheetVisual: a test_sag.gd case first (hole under the middle line, press on an
   empty corner); then corner height and node mass from cells with dough only; the mesh skips
   empty quads and puts walls on the outline; the state texture fills empty cells from a
   neighbor.
   -> Verify: check.sh sag and presentation; each new case seen to fail first.
4. Scenes: letter fold and turn controls in both scenes with the fold guards; capture options
   --shape and --top; CLAUDE.md play notes.
   -> Verify: check.sh experiment; capture.sh frames of the round start, first pass, letter
      fold, next pass, and turn, each read by eye.
5. Gates: trunk fmt, trunk check, check.sh all.
```

Headless Godot runs: one at a time, load average checked first.
