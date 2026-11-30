# Dough on the table: design

Status: approved by the user, 2026-11-30.
This is project 4 of 4 in `docs/specs/2026-11-29-pasta-machine-design.md` (section "Order of the four projects").
The product context is `PRODUCT.md` sections 1 to 3.

## Why

At thin settings the sheet gets very long.
In play, the part that came out piled up on the bench in small crumpled ridges, and lifting it by its side turned it at once into a straight strip (`docs/plans/2026-11-29-pasta-machine.md`, "Result after play").
The bench in front of the machine is about 0.62 m, and a longer sheet lay past its end in the air.
A real maker lays a long sheet in even folds as it comes out, so the sheet stays tidy, does not stick to itself, and keeps an even thickness and length.

## How the real work goes (from the user)

- Up to the middle settings the sheet lies straight on the table and needs no folding. From about 0.6 mm the sheet is so long that it must be folded.
- The maker turns the crank with one hand and lays the sheet with the other.
- The free hand holds the sheet under its middle part and opens the arm a little at a time, so the sheet lies down in an even zigzag (a "ㄹ" shape).
- A fold comes at about every 30 cm. One hand presses the part that is down while the other lifts the next part and lays it back over.
- The result is a stack of layers of about the same length, not a crumpled pile.
- It is enough to see the sheet start to fold or pile up and correct it then; the maker does not have to tend it all the time.
- A thin sheet laid over the hand lets the hand show through, which shows the thickness.

## Goals

- The part of the sheet that comes out of the rollers hangs from the gap, reaches the bench, and is laid along the bench in the current lay direction. At first the lay direction is away from the machine, toward the front.
- The laid sheet is a path on the bench that starts at the first-out end, which stays at the bottom. New sheet from the rollers extends the path at its tip, the point where the hanging part meets the bench.
- To fold, the player stops the crank, presses the part that hangs down from the rollers, and drags it the other way. The tip at that moment becomes a fold, and the lay direction reverses.
- Cranking again lays the new part on top of the last layer, in the reversed direction. The next fold reverses it again. Thus folds come alternately at the front and at the machine side, and the sheet builds a zigzag.
- A layer is the length laid between two folds. Layers of about 30 cm make a tidy stack; the player judges the length by eye.
- If the player does not fold, the sheet is laid to the front end of the bench and then hangs over that edge. It does not crumple; the overhang is the cue to fold.
- The laid layers keep their shape: they are not a cloth simulation and do not crumple or snap straight. Only the part that hangs from the gap is solved as one chain (`CLAUDE.md`, the strip rule).
- A thin sheet is translucent where it hangs or is lifted: the bench or the machine behind it shows through more as the sheet gets thinner.
- When the pass ends, the zigzag stays as it is. "Feed again" moves the stack, as it is, to the bench behind the machine, and the sheet goes in from the first-out end. Which face of the sheet is up does not matter (from the user).

## Non-goals

- Dusting flour between the layers.
- Cutting the sheet (the knife and noodles are later work).
- Two-handed play or a gamepad.
- Folds anywhere other than across the length of the sheet.

## Anti-goals

- Text, numbers, or guides that say where to fold. The player judges the 30 cm by eye.
- A pile that changes shape on its own when the player touches it.
- No new pasta-making rule in code without the user's confirmation (project memory "Ask domain rules first").

## Decided by the user

- The facts in "How the real work goes".
- The game alternates the two hands: crank, stop, lay a fold, crank again. Seeing the sheet start to fold and correcting it then is enough.
- The fold gesture: the player takes the part that comes down from the rollers and lays it the other way. The first-out end stays at the bottom. Which face is up does not matter.

## Decided by the agent (the user can override)

- While the player drags the hanging part, it follows the pointer without a solve (kinematic), so the strip rule keeps one chain and no second held end is needed.
- The stack is presentation state for each sheet, built from the fold positions the player chose and the sheet length from `SheetModel`. A/B switching keeps it; reset clears it. Fold in half, letter fold, and turn lay the sheet straight first and then act, as they do now.
- Inner layers of a stack dry at the same rate as the rest; covering by layers is not a new rule here.
- Translucency is in this project: a thin sheet shows what is behind it where it hangs or is lifted. There is no hand in the scene, so the bench or the machine shows through instead.
- Dusting flour is out of scope.
- Layer lengths that are close to equal make a tidy stack; the stack shows uneven layers as uneven, with no score.
- The edge lift of a sheet lying straight on the bench stays for experiment 1. A sheet in a zigzag stack is handled through the fold interaction, not the edge lift.

## Constraints

- The rules in `CLAUDE.md`: `SheetModel` is the only owner of dough state, and the laid path is presentation state derived from it; code in `sim/`, `presentation/sheet_visual.gd`, and `presentation/sag_grid.gd` is `RefCounted` with no scene tree; `SagGrid` changes start with a case in `tests/test_sag.gd`; a shader change is verified only by `scripts/capture.sh`.
- Frame cost: the mesh rebuild of a long sheet is already near a 60 fps frame (PR #19, "Known limits"). The laid layers must not add a per-frame solve.

## Left to the builder

- How the laid path is stored and drawn (for example a polyline of layers along the bench), and how the hanging chain joins it.
- The look of a fold edge and of a layer on top of another.
- The translucency strength per thickness.

## Verification

- `scripts/check.sh all` passes with new cases: a long sheet lays toward the front and hangs over the bench edge if not folded; a fold gesture puts a fold at the tip and reverses the lay direction; cranking again lays the next part on top in the other direction; the first-out end stays at the bottom; the laid layers do not move during the pass or when the player presses them; volume and the sheet state do not change by laying or folding; "feed again" from a stack works, starts at the first-out end, and keeps the pass count.
- `scripts/capture.sh` frames of a long sheet at 0.6 mm laid in an even zigzag, of an uneven zigzag, and of a thin sheet hanging with the bench showing through.
- The user plays the result.
