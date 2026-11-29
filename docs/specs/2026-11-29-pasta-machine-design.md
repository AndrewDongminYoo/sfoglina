# Pasta machine and crank: design

Status: draft for review, 2026-11-29.
This is project 1 of 4 that replace the flat-on-bench roller of experiment 1.
The product context is `PRODUCT.md` sections 1 to 3 and 6.
The current experiment is in `docs/plans/2026-11-28-experiment-1-structure.md`.

## Why

The roller in experiment 1 sits flat on the bench.
The crank hub is at the roller radius (15 mm) above the bench and the crank arm is 35 mm, so the knob goes under the bench for about 130 degrees of each turn.
A player does not know what to do when the knob is under the bench.
Also, the dough moves across the bench into the rollers by itself, and a real machine does not work like that.

The user makes fresh pasta by hand and is the source for how the machine is used.
The user's success criterion for this project: the player must feel the hand work of a firm, springy dough and a hand-cranked machine.
A machine that only looks real does not pass.

## How the real machine is used (from the user)

- The table is clean and dry, and it is dusted with flour.
- The machine is a Marcato Atlas style machine. It is clamped to the table. The rollers are held well above the table by the machine body.
- The end of the dough goes into the gap between the two rollers from above. When the crank turns, the dough comes out under the rollers and falls toward the table.
- One hand is enough. The player turns the crank, stops from time to time, and arranges the dough that came out. While arranging, the player looks at the thickness and the moisture.
- Turning the hand crank is the main work. Arranging the dough is secondary. (An electric machine removes the crank work.)
- Arranging means pulling the dough that piled up under the rollers out onto the table and laying it straight. When the dough is long, it is folded back and forth in even lengths of 30 to 40 cm, not left in random overlaps. Flour keeps the layers from sticking.
- A thin sheet over the hand lets the hand show through, which shows the thickness.
- Pasta dough is very firm (eggs and water), not soft like bread dough and with no gas in it. The machine makes it into an elastic sheet. A good sheet is thin, has the same thickness everywhere, and when it is lifted on the palm, the lifted part holds a soft arch and does not hang limp.
- Folding the dough and rolling it again at the widest setting makes it smoother and more elastic. It also mixes moisture and egg color that hand kneading of such a firm dough leaves uneven.
- The first pass gives a sheet with round ends. The ends are folded in (two or three layers where they overlap) to get closer to a rectangle, and the sheet is rolled again at the same setting, once or twice. Then the gap is made smaller, pass by pass. For lasagna or ravioli, 0.5 to 1 mm is usual.

## Order of the four projects

The user approved this order.

1. Pasta machine and crank (this document).
2. Dough elasticity and kneading: folding and rolling makes the sheet smooth, elastic, and even in color, and this changes sag and crank load.
3. Shaping: a sheet with round ends, and folding the ends in to make a rectangle.
4. Dough on the table: pulling the pile out straight, folding it back and forth in 30 to 40 cm lengths, and a translucent thin sheet that shows the hand.

## Goals

- A pasta machine model at real proportions, made with a Blender Python script and exported as `.glb`.
- The machine is clamped at the right edge of the bench. The crank turns in the air beside the bench and never goes into the bench.
- The camera looks down at an angle from the front, on the crank side (the user picked option B). The crank orbit shows as a wide ellipse, and the face of the dough that came out is visible.
- The sheet starts with its end in the top of the rollers. Cranking moves it through the rollers, and it comes out under the rollers on the front side, hangs, reaches the bench, and lies on it.
- Moving a sheet that came out back to the top of the machine is visible. The player chooses "feed again", and an animation plays.
- The crank is the main control. While the player holds the crank, only the crank moves. After release, the player can handle the dough.

## Non-goals

- Pulling the dough straight, folding it back and forth on the table, and translucency (project 4). In this project the dough that comes out lies on the bench in a simple way.
- Elasticity and kneading state (project 2) and round sheet ends (project 3).
- A cutter attachment, a drying rack, an electric machine.
- Dragging the sheet by hand back to the top of the machine. The user said this would be too complex.
- A full cloth simulation with self-collision (CLAUDE.md, the strip rule).

## Anti-goals

- The crank must not lose the hand's motion. A player who turns the crank in a steady circle must see a steady crank. The branch `fix/crank-screen-orbit` measured that the old input dropped more than half of a one-turn-a-second circle.
- The knob must not go into the bench or behind a part of the machine where the player cannot press it.
- No new pasta-making rule goes into code without the user's confirmation (project memory "Ask domain rules first"). Unmeasured values stay marked as unmeasured.

## Decided by the user

- Order of the four projects, as above.
- Realistic machine at the bench edge, not a ghost circle on the old layout.
- Modeling is delegated to the agent, as a Blender Python script. A project-scoped Blender skill may be added if it helps.
- Camera option B: angled from the front on the crank side.
- The sheet starts with its end already in the rollers. Inserting is not part of the hand work.
- Feeding the sheet again is an automatic animation that the player starts.
- One-handed control: crank, stop, then handle the dough.
- Sag and springiness show when the dough is bent while it is arranged.
- Dough that waits to be fed lies on the bench behind the machine. In a real kitchen each piece is wrapped in plastic film or covered with a damp linen cloth. Covering is not in this project; the waiting part of the sheet lies on the bench behind the machine and rises into the top of the rollers.
- When a sheet is fed again, the end that came out first goes in first, so the sheet is not turned around and `SheetModel` row order does not change. After a fold, the folded edge goes in first. This is the usual way, not a fixed rule.
- The rollers and the crank use the real size of the machine, in the mesh and in `sim/`. `RollerModel.ROLLER_RADIUS` changes to the real roller radius, so the number of crank turns per pass changes with it.
- The dial follows the real Atlas 150 table: 10 settings, 0 (thickest) to 9 (thinnest). This replaces the 9-setting dial (2.6 to 0.6 mm) of experiment 1 and the "9단계" line in `PRODUCT.md` section 2, which this project updates.

  | Setting        | 0   | 1   | 2   | 3   | 4   | 5   | 6   | 7   | 8   | 9   |
  | -------------- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
  | Thickness (mm) | 4.8 | 3.7 | 3.1 | 2.4 | 1.8 | 1.5 | 1.0 | 0.8 | 0.6 | 0.5 |

  The values are the manufacturer's approximate chart values, not measurements. A web search summary gave them first; the user read the chart and confirmed every value on 2026-11-29. Mark them in code as approximate values from the manufacturer's chart.

  The user's table also gives the usual use of each setting. It is reference for later noodle-type checks, not a rule in this project:
  0 first pass of the dough lump; 1 first folding passes (lamination); 2 gradual thinning; 3 thick hand-cut noodles; 4 thick fettuccine, pappardelle; 5 fettuccine; 6 lasagna sheets, tagliatelle; 7 tagliolini; 8 thin ravioli, capellini; 9 the thinnest (two passes at 9 for very fine noodles).

- The start thickness of the sheet (now 3 mm) and the draft limits (`EASY_DRAFT` 0.75 mm, `MAX_DRAFT` 1.3 mm) were tuned to the old dial. The builder proposes new values that fit the new table and the user's usual use (skip about two settings at a time, fold and roll at the widest setting), and the user confirms them before they go into code.

## Decided by the agent (the user can override)

- Dimensions come from the published specification of the Marcato Atlas 150 (roller width 150 mm and the others the builder finds). Values that cannot be found are estimated from the reference photos and marked as estimates in the script.
- The dial is on the side opposite the crank, as in the reference photos.
- Folding stays a button with a result animation, as now.
- Until project 4 exists, the dough on the bench can still be lifted by its edge with the current lift (drag up), so that experiment 1 can still compare sag. The part of the sheet that hangs from the rollers uses the same sag and stiffness calculation, so the two sheets also look different while they come out.
- The two-sheet comparison of experiment 1 stays: one machine, sheets A and B, the same buttons.
- The reference photos are the web photos the user showed in the design conversation (Marcato Atlas and similar machines). They are copyrighted, so they are not added to the repository. Values that the public specification does not give are estimated from photos of the machine and marked as estimates.
- In this project the sheet can be lifted only between passes, as now (`scenes/sheet_preview.gd`, `_press`). Lifting a sheet that is still in the rollers needs two held ends, which the strip rule does not allow; handling dough during a pass belongs to project 4.
- "The crank must not lose the hand's motion" means no turn is dropped. A heavy crank (`RollerModel.HEAVY_GAIN`, a large draft or dry dough) still turns less than the hand drags; the user confirmed that rule in experiment 1. The steady-circle tests use a sheet with no load.
- `_select_sample` keeps one `RollerModel` for both sheets, so `passes` is shared. The "feed again" test checks the pass count of the sheet that is loaded.
- After "fold", the folded sheet stays on the bench in front of the machine, and the player chooses "feed again", which feeds the folded edge first.
- The crank input change on `fix/crank-screen-orbit` (turn above the speed cap waits up to half a turn; release drops it) is kept and measured again with the new camera. That branch is not committed yet; this project continues on it or on a branch made from it.

## Constraints

- Godot 4.7.2, typed GDScript, Forward+ (CLAUDE.md, `.godot-version`).
- `sim/SheetModel` is the only owner of dough state. Rendering, sag, and fold animation read it and keep no copy.
- Code in `sim/`, `presentation/sheet_visual.gd`, and `presentation/sag_grid.gd` extends `RefCounted` and does not use the scene tree.
- A lifted sheet is a strip: `SagGrid` holds one whole edge and solves one chain. A change to `SagGrid` needs a case in `tests/test_sag.gd` first.
- `scripts/check.sh all` is the test result. A shader change is verified only by `scripts/capture.sh`.
- Blender is installed at `/Applications/Blender.app` and is not on PATH. The script must run headless (`--background --python`) so that the asset can be rebuilt from the repository. The exported `.glb` is generated output: change the script, not the file.
- Pointer only (mouse), designed so that it can move to landscape touch later (PRODUCT.md section 7).
- Headless Godot runs on this Mac: at most 2 at a time, load average below 8.

## Left to the builder

- The script layout, the parts of the model, materials, and how the `.glb` is imported and placed.
- Exact camera position and field of view for option B.
- How the sheet path (above the rollers, through the gap, hanging, on the bench) is computed from `SheetModel.fed` and rendered, within the strip rule.
- How the crank, the dial, and the sheet are hit-tested with the new model.
- The look and timing of the "feed again" animation.
- Whether a project-scoped Blender skill is worth adding.

## Verification

- `scripts/check.sh all` passes, with new cases for: the crank orbit never below the bench top, a steady one-turn-a-second circle and a knob-following path both turning the crank one turn in the new camera, release stopping the crank, and "feed again" putting the sheet back at the top with the pass count and dough state unchanged.
- The Blender script runs headless from a clean checkout and produces the `.glb` that the scene loads.
- `scripts/capture.sh` frames of: the machine at rest, a sheet hanging during a pass, and both samples after one pass. The agent reads each image.
- The user plays the result. There is no commit plan before the user has played it.
