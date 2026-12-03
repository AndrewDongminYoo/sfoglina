# First-sale guidance

Status: the user approved the flow and implementation scope on 2026-12-02.
This implements the first-order portion of issue #10 using the conditions discussed for issue #6.
The 2026-12-03 follow-up below extends the original scope to the second order.

## Intent

Help a new player finish one bag of lasagna from the existing hand-made lump, then leave the remaining dough available for free cutting.
Keep drying paused throughout this play session, including the first delivery.
The original scope ended with the first delivery and kept drying paused after it.

## Confirmed flow

- Begin with the existing lump and give direct, short instructions for the next action.
- Roll and letter-fold until the flour color has disappeared and the outline is rectangular.
- If mixing is complete but round corners remain, recommend another letter fold and pass.
- Recommend reducing the dial by about two settings per pass, without requiring a fixed sequence or pass count.
- Explain the existing 90-degree turn for width adjustment when that action is available.
- If the crank slips before the dough enters, tell the player to widen the gap without removing the dough.
- Once a pass has started, finish it before adjusting the dial.
- Use the existing sale criteria, cutting, packaging, delivery, and reset controls.

The user described difficult or slipping cranking for excessive reduction.
This change consumes the existing roller behavior; it does not retune its thresholds or implement new physics.
The sale criteria remain owned by [the sale design](2026-12-01-anonymous-bag-sale-design.md).

## Approach

The approved approach is to derive guidance from the current dough and workbench state.
A fixed sequence would penalize valid alternative actions and lose track after extra folds or dial changes.
New machine mechanics are unnecessary because the existing model already supports the agreed interactions.

Use the current play screen as the presentation reference, retaining its materials, typography, controls, and customer area.
Replace the fixed cutting hint with wrapped contextual guidance in the existing control column.
Do not add assets, modal dialogs, timers, required confirmation clicks, or a progress score.

Implementation decisions:

- Read every occupied cell for completed mixing and use the occupied rectangular footprint for shape readiness.
- Read actual thickness rather than treating a dial setting or pass count as completion.
- Prioritize ongoing manipulation, a packed bag, and a completed sale over machine instructions.
- Distinguish an unchanged gap from an excessive reduction; widening is only appropriate for the latter.
- Give actionable recovery guidance if a player lays out unsuitable dough or discards every piece.
- Recommend existing controls without disabling alternate valid play.

## Verification

Exercise the real play scene and model: initial lump, mixed but rounded sheet, unmixed rectangle, folded material, ready sheet, idle crank, slipping crank, active pass, cut selection, packaging, delivery, and reset.
Follow a bounded real sequence of letter folds and approximately two-setting reductions to a sale candidate.
Confirm that drying remains paused, scraps remain usable, and guidance fits the existing supported viewport.
Run the project test runner and scoped formatting/lint checks.
Inspect rendered guidance in the actual scene; automated tests do not establish player enjoyment or user approval.

## 2026-12-03 follow-up

After the first sale, leave the remaining dough on the bench for free cutting and discarding.
The player can start the next order with one button.
Tell the player before they use it that starting the next order clears the bench.
The second order starts with a fresh lump and uses the same lasagna specifications and paused drying.
Show the order specifications and collapse the contextual action guide by default.
Let the player open or close that guide at any point while the second order is active.
After the second sale, leave the scraps available for free cutting again.
The existing reset starts a new first order with the action guide visible.

Verify that the knife still works after the first delivery, then use pointer input to start the second order and open and close its guide.
Check that the guide follows the current dough, the second bag can be delivered once, and reset restores the first order.

## 2026-12-03 order recovery and leftover reuse

This update supersedes the earlier decision to clear the bench when starting the second order.
An intact sheet that has settled at the cutting place can return to the rollers.
The return uses the same sheet, dimensions, and dough state.
Cutting or discarding the sheet removes that route.
An unbagged order can be retried after lay-out with fresh dough while keeping the current order and guidance preference.
Starting the second order keeps the pieces from the first sheet available for that order.
When no pieces remain, starting the second order loads fresh dough.
