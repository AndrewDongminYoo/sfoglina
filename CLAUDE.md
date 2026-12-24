# CLAUDE.md

Sfoglina is a Godot 4.7.2 game about making fresh pasta by hand.
The product brief is `PRODUCT.md`.
The first sale is described in `docs/specs/2026-12-01-anonymous-bag-sale-design.md`; experiment 1 remains the comparison tool.
The first two orders are described in `docs/specs/2026-12-02-first-sale-guidance-design.md`.
The extruder and long pasta are described in `docs/specs/2026-12-05-extruder-long-pasta-design.md`.
The pasta book and the saved shop are described in `docs/specs/2026-12-06-pasta-book-design.md`.
Returning customers and customer rotation are described in `docs/specs/2026-12-07-returning-customers-design.md`.
The second book chapter and the tools that the book opens are described in `docs/specs/2026-12-12-cutting-tools-design.md`.
Filled pasta and the third book chapter are described in `docs/specs/2026-12-20-filled-pasta-design.md`; part 1 of the order in its 2026-12-23 correction, round and square ravioli up to the sale, is implemented.

## Commands

```bash
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh book
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh entry
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh experiment
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh extruder
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh farfalle
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh filled
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh filled_bench
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh filled_sale
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh guidance
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh multi_wheel
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh pinking
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh sim
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh roller
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh presentation
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh sag
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh sale
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh save
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh cutting
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh wavy_edge
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/capture.sh res://scenes/sheet_preview.tscn build/capture/fresh.png --moisture=1.0
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/capture.sh res://scenes/sheet_preview.tscn build/capture/shaped.png --shape=pass,letter,pass,out --top
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/capture.sh res://scenes/sheet_preview.tscn build/capture/zigzag.png --thin=8 --lay=0.25,0.25,end --table
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/capture.sh res://scenes/sheet_preview.tscn build/capture/pinking.png --thin=6 --shape=out --lay-out --pinked-cuts=along:0.02,along:0.03 --cut-closeup
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/capture.sh res://scenes/sheet_preview.tscn build/capture/filled_open.png --filled=open
BLENDER_BIN=/Applications/Blender.app/Contents/MacOS/Blender bash scripts/build_assets.sh
BLENDER_BIN=/Applications/Blender.app/Contents/MacOS/Blender bash scripts/build_assets.sh workshop_props
BLENDER_BIN=/Applications/Blender.app/Contents/MacOS/Blender bash scripts/build_assets.sh pasta_extruder
trunk check
```

Godot is not on PATH on this Mac, so set `GODOT_BIN`.
`check.sh all` runs every suite registered in `SUITES` in `tests/run_tests.gd`.
CI runs the same suites on Linux with the pinned Godot version, in parallel jobs that each call `check.sh part <name>`.
The parts are defined in `check.sh`, and the `rest` part runs every registered suite that no other part names; add a new part to the matrix in `.github/workflows/check.yml` too.
`capture.sh` opens a window and saves one frame. Scene options are listed at the top of `scenes/sheet_preview.gd`.
`build_assets.sh` rebuilds the pasta machine by default, the workbench and knife with the `workshop_props` target, and the extruder with the `pasta_extruder` target.
The scripts in `tools/blender/` generate the checked-in GLBs with the version pinned in `.blender-version` so CI can import them without Blender.
Keep the worktop at the cutting plane and the knife tip at its local origin when editing the models.
The Play counter uses transparent customer and bag textures in `assets/`, generated from the roller view's lighting reference.

## Play the first two orders and free sale

Run the project with F5, or run `scenes/play.tscn` directly.
Contextual guidance follows the current dough from the hand-made lump through folding, thinning, cutting, packaging, and delivery.
It recommends actions without enforcing a pass count or dial sequence.
Drying stays paused for both orders.
The scene shares the machine and cutting controls with experiment 1 through `scenes/workbench.gd`.
Roll, fold, lay out, and cut the sheet when needed; with the knife put down, click a piece to select it.
After a whole sheet has settled at the cutting place, use 다시 넣기 to return it to the rollers before cutting.
Use 이번 주문 다시 만들기 to clear the current attempt and load fresh dough while keeping your place in the order sequence.
An outline marks the selected piece, with a 30 cm ruler beside the group; the cutting ruler also has centimeter markings.
Use 선택한 면 봉투에 담기 to package the selected sheet and 손님에게 건네기 to complete the current sale.
A refused piece remains on the bench with a reason.
Keep cutting the remaining dough after a sale.
After the first sale, 다음 주문 opens another lasagna order and keeps the remaining cuts.
If the cutting place is empty, it loads fresh dough.
Use 동작 안내 보기 to reopen the contextual guide during the second order.
After the second delivery, select and pack sound cuts to fill a free-sale bag.
Use 상품 이름 to name the bag and check each cut against the first piece.
The name and the first piece's measurements become a shop product when the customer receives the bag.
A blank name uses the anonymous sale rules.
After a named delivery, use 다음 손님 to serve an anonymous buyer and then again to hear the original buyer order the saved product.
Use the displayed measurements to fill the reorder bag or pack matching pieces already on the bench.
After the reorder the cycle starts again with a nameable bag, and an unnamed delivery is followed by another nameable bag; customers keep coming with or without the extruder.
Where a nameable bag would come, a customer sometimes comes back instead for the earlier product sold longest ago; the counter shows its measurements.
Customers rotate through three faces, a new customer is never the one just served, and a reorder or a return is made by the product's buyer.
A product name equal to a book entry, such as 파파르델레, is refused.
In free sale, 레시피북 opens the recipe book over the workbench; bench input waits until it is closed.
The book is an open hardcover spread: the left page lists the forms of one chapter in slots with the progress, and the right page shows the selected form; click a slot to open it.
A recorded form shows its illustration and a red seal; a form not yet recorded shows a brown silhouette in a dashed slot.
Filled groups of forms open tools: `PastaBook` derives them from the recorded forms, and the save does not store them.
In free sale, put down the cutter and hold a piece to pinch its middle.
Release early or drag to flatten the unfinished pleats.
A completed pinch stays on the piece and prevents further cuts.
Customers recognize 파르팔레 when the pinched rectangle is 40–50 × 20–25 mm, thinner than 1.2 mm, and has two wavy short edges and two straight long edges.
The [product brief](PRODUCT.md#5-주문-판매-이름) owns the portion and price rules.
When the three cut forms are recorded, free sale shows 다중 휠 커터 under 파스타 커터, with − and + for the spacing of its wheels: 5 to 40 mm in steps of 5 mm, which is one cell.
The multi-wheel cutter cuts only along the sheet: one drag cuts a straight line under each of its five wheels, with the middle wheel where the drag starts, and makes up to four ribbons as wide as the spacing.
Each line follows the rules of a knife cut along the sheet, so a wheel beside the dough cuts nothing; the tracks behind the wheels show the lines before the release.
The spacing is not saved.
When the five chapter 1 forms are recorded, free sale shows 핑킹 휠 beside 파스타 커터, and the delivery that records the fifth form says so; one line names both tools when that form opens both.
The pinking wheel cuts as the knife does and leaves a wavy edge on both pieces; only one tool is in hand at a time, and the next customer, a view change, or a reset puts it down.
Neither tool makes a cut that would run through the teeth of a wavy edge, less than about 1.8 mm from it; a pinking cut beside a pinking cut is allowed because the teeth are parallel.
A lasagna-size sheet with both long sides wavy is 라자녜 리체, and a tagliatelle-width ribbon with both long sides wavy is 레지네테; any other wavy side leaves the basic form as it is.
A wavy edge changes no weight or price; a customer who gets a piece with one adds a line about it.
A named product keeps how many of its long sides and of its short sides are wavy: the counter shows them, and a piece that differs is refused with the sides named.
When the pinking wheel opens, 다음 on the last chapter 1 form turns to the chapter 2 spread (파르팔레, 라자녜 리체, 레지네테); before that, the book shows no sign of chapter 2.
When the three chapter 2 forms are recorded, free sale shows a row for filled pasta under 다중 휠 커터: 속 올리기, 누르기, and 둥근 스탬프; the delivery that records the last form says so.
They are tools as the cutters are: one is in hand at a time, and the next customer, a view change, or a reset puts it down.
Filled pasta takes sheets thinner than 1 mm and at least 0.5 mm thick; outside that range a sheet takes no filling and covers nothing, with a reason.
With 속 올리기, a click on a flat piece puts a 2 cm dollop of ricotta and spinach on it, and a click on a dollop takes it away until the sheet is covered.
With empty hands, drag another piece and let go of it over a sheet with filling to cover it.
A cover that is too small, or more than 20% thinner or thicker, goes back with a reason; the two halves of a sheet cut in the middle fit, because the cover is turned end for end when it only fits that way.
An edge that any tool cuts through both layers is joined, so a piece needs no press; air left inside only makes it puffy.
With 누르기, drag around a dollop to push the air out: the pressed part of the ring goes flat and darker, and the edge there is joined too.
Dough below `SheetModel.BOND_MOISTURE` does not join by a press or a cut, and the game says so; a sealed place stays sealed.
With 둥근 스탬프, each click cuts a 6 cm piece with a toothed edge out of the two layers and leaves a hole.
파스타 커터, 핑킹 휠, and 다중 휠 커터 cut a covered sheet through both layers, and each part stays where it was cut.
A piece can also be made from two cut pieces of the same size: put filling on one, cover it with the other, and press around the filling, because no tool cuts that edge.
The seam opens only where a tool cut the filling or the dough was too dry, and the game says which.
Select a piece to see its form, its dough weight, about 4.5 g for a round one at 0.8 mm, and its seam; a rectangular piece with sides of 3 to 6 cm is 네모난 라비올리.
A finished piece is packed and sold by its dough weight in a bag without a name; filled pasta and other pasta do not share a bag, a reorder takes none, and a delivery does not record it in the book yet.
`pack_reason()` of `FilledSheet` and `StampedPiece` owns what is finished.
While a filling tool is in hand or filled work is on the bench, the left column shows the next step (`presentation/filled_guide.gd`).
A piece with filling cannot be pinched or rolled, and a stamped piece cannot be cut; drag one off the bench to throw it away.
The work stays on the bench when the customer changes, and it is not saved.
The book art, illustrations, and silhouettes are in `assets/recipe_book/`, and the Nanum Myeongjo fonts (OFL) are in `assets/fonts/`.
A form is recorded when a customer recognizes it at delivery, and the first lasagna order records lasagna.
See the [named product design](docs/specs/2026-12-03-named-product-reorder-design.md) for the bag rules and exact order sequence.
The counter shows the bag weight and the sale accounts.
Use 새 반죽 꺼내기 to load another lump while keeping cuts already on the bench.
Use 작업대 보기 to reach cuts while another sheet is at the rollers, then 롤러 보기 to return.
In free sale, 압출기 구매 buys the extruder once the sale revenue reaches 1500; then 압출기 switches to the extruder view.
There, choose 스파게티 or 링귀니 while the feed is stopped and no strands hang, add dough with 반죽 넣기, start and stop the feed with 압출 시작, and cut a bundle with 면 끊기 (Space).
Strands left hanging too long tangle, and the feed stops by itself.
Cut bundles rest on the bench and are packed, named, and sold like cut pieces, but one bag holds either sheet pieces or bundles; the extruder design owns the bundle rules.
The workbench view hides the extruder, which would cover the sheet, but not the bundles on the bench; it keeps the roller in frame, and the customer counter stays in place across views and orders.
The ready bag gets a SFOGLINA sticker when the delivery button becomes available.
The sale criteria and first-session simplifications are owned by the linked sale design, not by a required pass count.
The book, the ledger, the extruder, the named products, and the customer cycle are saved to `user://sfoglina_shop.json`; the workbench and the open bag are not.
A piece product is saved with its wavy sides since `schema_version` 4; a product from an older save has four straight sides.
A piece product also keeps whether it was pinched since `schema_version` 5.
After the first-play orders, a launch or 처음부터 returns to free sale with an empty bench and one fresh lump charged as a dough purchase.
Before that, 처음부터 resets both the workbench and the sale.
Preview-only setup and capture helpers remain in `scenes/sheet_preview.gd`.

## Play experiment 1

Run `scenes/experiment_1.tscn` directly with F6.
The pasta machine is clamped at the right edge of the bench, and the crank turns in the air beside it.
Use the A/B buttons to put either sheet into the top of the machine; the other rests on the left.
A sheet that a pass laid on the bench, straight or in a stack, stays as it is when switched: it waits in front of the machine until 다시 넣기.
Drag clockwise around the crank to feed the sheet down through the rollers; it hangs and is laid on the bench from its first-out end toward the front.
To lay a long sheet in a zigzag, stop the crank, press the part that hangs from the rollers, and drag it against the way it is laid (toward the machine first; the panel says which way): once the drag is 2 cm long the sheet folds where it meets the bench, and cranking again lays the next part on top the other way. The hanging part follows the hand but does not stretch.
With no fold, a sheet of about 1.6 m or more reaches the front edge of the bench while it is laid and hangs over it; a shorter sheet does not reach it.
At the end of a pass the hand lays the rest of the sheet down in the same direction; a layer that goes to the machine stops at the first-out end, and the rest falls onto the stack.
다시 넣기 on a stack turns it over the machine onto the bench behind it; the top layer goes up into the machine, and the layers under it stay there until cranking pulls them in.
A thin sheet in the air lets the bench or the machine show through it.
Turn the dial in either direction to change the gap between passes.
The panel shows the dial setting and its gap in millimeters, from the manufacturer's approximate chart.
After a pass the sheet is out on the bench: drag the edge of a sheet that lies straight upward to lift it (a folded stack is not lifted), use 반으로 접기 to fold it in half, and use 다시 넣기 to carry it back into the top of the machine.
Use 세 겹 접기 to fold both ends to the middle in three layers, which puts the round ends of the hand-made disc inside and makes the ends straight.
Use 90° 돌리기 to turn a sheet that is out on the bench, so its length becomes its width; a sheet longer than the 150 mm rollers does not turn.
Use 펼치기 when the rolling is done: the sheet that is out on the bench, also a zigzag stack, moves to the cutting place beside the machine and lies straight at its full length. It does not go back into the machine.
A sheet folded with 반으로 접기 or 세 겹 접기 is several layers and is laid out only after a pass presses it.
The second sample is laid out beside the first one's pieces. The knife works while the selected sample is at the cutting place.
Take the knife with 칼, then press on the bench, drag, and let go: a centimeter ruler lies from the press toward the pointer, snapped across or along the sheet, and the knife cuts the piece under it from edge to edge. A cut along snaps to the 5 mm cell boundary, and the ruler is drawn there. The pieces stay where they were cut; a thin gap shows the cut. With the knife taken, the knife follows the pointer over the bench.
Without the knife, drag a piece off the bench to throw it away.
Reset restores both samples.
Finish a pass before switching sheets, folding, or turning; a stack fed again stays in the machine until it is cranked through, and 다시 넣기 waits until the hand has laid the rest down.
The clock is frozen by default for repeatable comparison; the clock toggle enables real-time bench drying between passes.
A is fresh and B has 840 seconds of simulated bench drying; the experiment hides these state labels.
Both must still fold and roll, while B resists cranking and sags less.
Both start as a hand-made lump, a round disc: mottled white and yellow, with flour specks and a lumpy surface. The first pass and one or two fold passes at setting 0 or 1 knead the sheet; the pattern fades and is gone when it is fully kneaded. A kneaded sheet springs back about 2% shorter after a pass. Kneading does not change sag or crank load.
Moisture grip and load values are experimental tuning, not measurements.

## Rules

- The result of `scripts/check.sh` is the test result. Godot prints the `PASS:` line and exits 0 even after a runtime `SCRIPT ERROR:`, and `check.sh` fails the run by reading the log.
- `check.sh` runs headless and does not compile shaders. A shader change is verified only by `capture.sh`, which fails on `SHADER ERROR:` in its log while Godot exits 0.
- `sim/SheetModel` is the only owner of dough state (thickness, moisture, laminated, wavy sides). Rendering, sag, and fold animation read it and keep no copy.
- `FilledSheet` and `StampedPiece` in `sim/` hold the two layers of filled pasta as `SheetModel`s, with the dollops, their sealed rings, the holes, and the seam. `SheetMesh.filled` points to them, and `presentation/filled_visual.gd` derives the bulges, the holes, and the open seam.
- `SheetModel.wavy` records which sides the pinking wheel cut. `presentation/wavy_edge.gd` derives the zigzag from it; a wavy edge takes no dough, so nothing in `sim/` reads the zigzag.
- Code in `sim/` extends `RefCounted` and does not use the scene tree, so that `check.sh` can test it headless. `presentation/sheet_visual.gd` and `presentation/sag_grid.gd` follow the same rule.
- A lifted sheet is a strip: `SagGrid` holds one whole edge, solves one chain across it, and copies that profile to every parallel line. A 2D cloth crumpled, stretched, and folded over itself without self-collision. Lifting a corner or part of an edge waits for a later experiment.
- `tests/test_sag.gd` checks each lift case that once broke in the preview, at the preview's step length. Add a case there before changing `SagGrid`.
- A new test suite is registered in `SUITES` in `tests/run_tests.gd`.
- The laid sheet (`presentation/laid_path.gd`) is presentation state in `SagGrid`, kept in meters of sheet from row 0. Laid nodes are placed, not solved; only the part between the tip and the roller exit is one chain.
