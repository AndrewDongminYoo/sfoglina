# Pasta machine and crank: plan

Design: `docs/specs/2026-11-29-pasta-machine-design.md` (approved on 2026-11-29).
Branch: `fix/crank-screen-orbit`, which already holds the crank input change (pending turn, release stops the crank).

## Decisions made for this plan

- Blender 5.3.0 is pinned in `.blender-version`. `scripts/build_assets.sh` runs Blender headless through `BLENDER_BIN` and refuses another version, as `scripts/check.sh` does for Godot.
- The generated `.glb` is committed, so CI imports it with Godot and does not install Blender. Change `tools/blender/*.py`, then rebuild; do not edit the `.glb`.
- Parts that code moves (crank arm, knob, rollers, dial) are named nodes in the `.glb`. `presentation/roller_rig.gd` finds them by name and fails loudly when a name is missing.
- No direct precedent exists for these three points (oracle, 2026-11-29). They are new conventions for this repository.

## Values that wait for the user

The user confirms these before they go into code:

- The start thickness of the sheet (proposed: about 8 mm, a disc pressed by hand).
- Draft limits as a ratio of thickness: easy up to 45% thinner, heavy from 45% to 60%, slip above 60%; no limit at the widest setting (proposed).

## Steps

```plaintext
1. Asset pipeline: .blender-version, scripts/build_assets.sh, tools/blender/pasta_machine.py with
   the real dimensions (estimates marked), export assets/pasta_machine.glb with named parts.
   -> Verify: build_assets.sh from a clean checkout writes the .glb; a wrong BLENDER_BIN version
      fails; check.sh all passes after the first import (no bootstrap ERROR line).
2. Dial and roller size in sim/: 10 settings from the Atlas 150 table (approximate values), real
   roller radius, confirmed start thickness and ratio draft limits. Update tests that encode the
   old 9-setting dial, and PRODUCT.md section 2.
   -> Verify: check.sh roller and sim; a case per draft band (easy, heavy, slip) and the widest
      setting with a folded sheet.
3. Rig and layout: RollerRig loads the .glb, the machine sits clamped at the right bench edge, the
   crank orbit is above the bench top at every angle, camera option B.
   -> Verify: a test that samples the knob at 64 angles and finds it above the bench and on screen;
      capture.sh of the machine at rest, read by the agent.
4. Sheet path: the unfed part lies on the bench behind the machine and rises into the top of the
   rollers; the fed part hangs under the rollers on the front side and lies on the bench. The
   hanging part is one SagGrid chain held at the roller nip (strip rule). Add the hanging case to
   tests/test_sag.gd first.
   -> Verify: check.sh sag and experiment; capture.sh during a pass for samples A and B.
5. Crank input in the new camera: rerun the circle and knob-orbit tests from fix/crank-screen-orbit.
   -> Verify: one turn per circle within 5%, release stops the crank, in experiment 1 and the preview.
6. Feed again and fold: "feed again" animates the sheet from the front bench to the top of the
   machine, first-out end first; after "fold" the folded edge goes in first. SheetModel state and
   the loaded sheet's pass count do not change during the animation.
   -> Verify: an experiment test for both cases; capture.sh mid-animation.
7. Docs and play: CLAUDE.md commands (build_assets.sh), the play section, and a dated correction in
   the experiment 1 plan. The user plays.
   -> Verify: check.sh all, trunk check, then the user's play. No commit plan before the play.
```

Headless Godot and Blender runs follow `rules/mac-mini-resource-limits.md`: one heavy job at a time, load average checked first.

## Result after play (2026-11-29)

The user played the result and accepted it with one known limit.

- While a long sheet comes out at a thin setting, the part on the bench piles up in small crumpled ridges. When the player then lifts the sheet by its side, it changes at once into a straight, flat strip. The change is abrupt and looks wrong.
- The hanging feed chain and the lift chain do not continue each other's shape: the lift starts from a flat sheet on the bench, not from the piled shape.
- This belongs to project 4 (dough on the table: pulling the pile out straight and folding it in even lengths), which replaces both the pile and the edge lift.

Other limits that the build reported:

- The first pass at setting 0 (4.8 mm, about 10 cm) hangs straight down and does not reach the bench, so the two sheets show different sag only after the sheet is long enough to reach the bench.
- The bench in front of the machine is about 0.62 m long. A longer sheet lies past its end, in the air.
- The waiting sheet sits on the top of the machine more like a block than a sheet that rises from the bench behind it.
- The dial is small in camera option B.
- The frame time while a long sheet (about 190 rows) is fed was not measured.
