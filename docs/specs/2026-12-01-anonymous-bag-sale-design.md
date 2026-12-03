# Anonymous bag sale: design

Status: approved by the user on 2026-12-01, with a centimeter ruler requested in the approval reply.
Scope: GitHub issue #9, using the minimum first-sale criteria from #7.
Issue #10 guidance and later-order guidance reduction remain deferred.

## Intent

Let the player roll and cut a lasagna sheet, put it in a bag, and hand it to a customer once.
Keep experiment 1 as the A/B comparison tool and put the customer flow in a separate play scene.
Preserve the pleasure of working the dough and keep packaging simple.

## Confirmed criteria

The user specified these criteria in this conversation:

- Thickness must be strictly below 1 mm.
- The dough must be evenly mixed.
- The piece must be rectangular and sized to fit the bag.
- Approximate piece dimensions are 24–25 cm by 5.5–8 cm.

These criteria describe the piece, not a required number of roller passes or cuts.
Do not add a pass counter requirement or require cutting an already rectangular edge.
The existing cutting design remains the source for knife behavior: [cutting design](2026-12-01-lasagna-cutting-design.md).

## Proposed first-sale simplifications

- One accepted sheet is enough for the first bag; this is a playable baseline, not a real retail portion claim.
- Record a completed sale and customer acceptance, with no currency balance, price, or ingredient-cost calculation in this change.
- Do not require drying, freezing, flour, or separator paper before packaging.
- Start with the existing hand-made lump and preserve the current machine and dough behavior.
- Keep automatic drying paused in this first play scene until the deferred guidance and drying flow is designed; do not add the experiment's clock control to play.
- After delivery, leave the scraps on the bench for free cutting and discarding; do not spawn a second customer or named reorder.

The user approved these simplifications in this conversation.
The wider rules from issue #7 were settled on 2026-12-03 and are recorded in the [product brief](../../PRODUCT.md#5-주문-판매-이름).

## Predicate mapping

Read the existing `SheetModel`; do not copy dough state into scene controls.
Inspect only cells that contain dough for thickness and mixing.
Every present cell must be below 1 mm and fully kneaded according to the existing model's completed-mixing state.
Reject broken or unbonded layered material, consistent with `PRODUCT.md` section 5.
Rectangular means a filled rectangular cell footprint with no missing corner or hole.
Use the actual piece dimensions in either orientation: the long side is approximately 240–250 mm and the short side 55–80 mm.
Allow 1 mm at dimension boundaries for the existing cross-cut precision; do not apply that tolerance to the strict thickness boundary.
Keep quality and order suitability as separate results, and never require a pasta name or classification.
The thickness limit belongs to the lasagna order.
The known lasagna form comes from the size and outline of the piece.
The renderer's cosmetic cut gap must not change measured dimensions.

## Player flow

1. A customer requests one bag of lasagna in the new play scene.
2. The player uses the shared machine, folding, laying-out, and cutting controls.
3. With the knife put down, the player selects a resting piece at the cutting place and uses a packaging control.
4. An invalid piece stays on the bench; a short result explains whether its quality or its dimensions prevent the sale.
   If both fail, the result explains the quality problem first.
5. A valid piece moves from the cutting place into one bag and can no longer be cut, discarded, or packaged again.
6. The player hands the bag to the customer using one delivery control.
7. The customer acknowledges the sale once; the bag cannot be delivered again, and remaining pieces stay usable.

Packaging must refuse while cutting, dragging, laying out, or otherwise manipulating the candidate piece.
A whole sheet laid out at the cutting place is also eligible if it already satisfies the criteria; having used the knife is not a prerequisite.
The sale state owns the bag contents and transition; UI enablement alone cannot prevent duplicate sales.
A fresh-session action resets the whole sale and dough together.
There is no save/load persistence requirement in this change.

## Approach

Extract the shared workbench behavior from `sheet_preview.gd` before adding sale behavior.
Keep the preview's command-line setup and capture behavior in a preview adapter, and keep the A/B selection and timing in experiment 1.
The play scene uses the shared workbench plus a small sale model that has no scene-tree dependency.
Reuse `CuttingPlace` for cutting and extend only its piece-selection and transfer boundary as needed.
Avoid duplicating the machine code into the new scene or making play inherit the experiment's comparison controls.
Do not split files merely into arbitrary line chunks; each extracted file has one responsibility and stays below the existing lint limit.

The main project entry becomes the play scene; experiment 1 and the preview remain directly runnable.
Preserve existing test and capture entry points, with adapters where necessary.
Update the existing project instructions to explain both entry points.

## Presentation boundary

The scene needs a visible customer, a bag, a selected-piece indication, and the packaging and delivery controls.
The user approved the existing workbench capture as the visual reference, with simple customer and bag forms.
Retain the workbench materials and existing Godot typography; add only the customer, bag, selection, and order controls.
The final playable result needs operator approval before a commit plan and before merge.
Add centimeter markings and numbers to the existing ruler, as requested in the approval reply.
Place a 30 cm ruler beside the selected resting piece to make measurement possible before cutting.
This supersedes the earlier cutting design’s no-marks rule for the ruler; do not add target cut guides.
Do not introduce step-by-step tutorial prompts, a countdown, or a scoring HUD.

## Verification

- Run `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all` after extraction and after sale integration.
- Test thickness below, at, and above 1 mm, incomplete mixing, missing corners, damage, separated layers, and dimension boundaries in both orientations.
- Reuse the existing pointer-driven 75 by 250 mm cutting scenario to produce a sale candidate from the hand-made lump.
- Test invalid packaging without consuming the piece, valid packaging with ownership transfer, and duplicate packaging and delivery attempts.
- Test packaging an already qualifying whole sheet without requiring an unnecessary cut.
- Verify one accepted delivery changes the sale result exactly once and leaves other pieces available.
- Verify no product, encyclopedia entry, or named reorder is created by the anonymous-sale path.
- Verify experiment 1 retains its A/B operation and preview captures retain their existing command-line behavior.
- Run scoped formatting and lint checks before committing.
- Capture the real customer, packaging, and delivery flow and have the user play it; automated checks do not establish visual approval.

## Not included

- The deferred #10 tutorial and later-order guidance.
- Free-cut noodle orders, naming, the encyclopedia, and reorders.
- New dough, machine, drying, or storage mechanics.
- A shop economy, a queue of customers, or saved progress.
- Changes to unrelated assets, shaders, or tool configuration.
