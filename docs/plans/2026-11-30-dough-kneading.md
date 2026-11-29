# Dough kneading: plan

Design: `docs/specs/2026-11-29-dough-kneading-design.md` (approved on 2026-11-30).
Branch: `feat/dough-kneading`.

## Steps

```plaintext
1. SheetModel: a per-cell kneading array, flour pockets from a fixed seed in create(), carried
   through roll (resample), fold (thickness-weighted mean), and reverse_rows; each rolled cell
   gains kneading in proportion to the millimeters the pass removes.
   -> Verify: check.sh sim. Cases: gain proportional to removed thickness; a fold pass gains more
      than a ladder pass; first pass + one or two fold passes reach 1.0 everywhere, pockets
      included; the 0-2-4-6 ladder without folds does not; values follow fold and reverse_rows.
2. Springback in SheetModel.roll: a rolled row shrinks by 2% x kneading in length and grows in
   thickness by the same share, volume kept.
   -> Verify: check.sh sim and roller. Cases: fully kneaded sheet 2% shorter with the same volume;
      unkneaded sheet unchanged; a second pass at the same setting still feeds; existing roller
      and experiment tests still pass (adjust only tests that encode exact lengths, and say why).
3. Shader: the state texture gets the kneading channel; low kneading shows a mottled white and
   yellow pattern, flour specks at the pockets, and a lumpy surface, fading to none at 1.0.
   -> Verify: check.sh presentation; capture.sh of a new sheet, after the first pass, after one
      and two fold passes; read each image.
4. Independence and docs: sag and crank load equal for two same-shape sheets that differ only in
   kneading; CLAUDE.md play notes; a dated correction in the experiment 1 plan.
   -> Verify: check.sh all, trunk check; the user plays.
```

Headless Godot runs: one at a time, load average checked first.
