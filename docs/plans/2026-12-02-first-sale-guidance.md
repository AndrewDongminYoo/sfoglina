# First-sale Guidance Implementation Plan

> **For agentic workers:** Execute inline using superpowers:executing-plans and obtain one independent final review.

**Goal:** Guide the existing hand-made lump through the first lasagna sale and free cutting.

**Architecture:** Derive messages from the existing roller, sheet, cutting, and sale state without copying dough state or enforcing a fixed sequence.
Keep scene lifecycle and transient animation checks in the play scene; isolate reusable message decisions in a small presentation helper if needed.

**Tech Stack:** Godot 4.7.2, GDScript, existing headless test harness.

**Spec:** [First-sale guidance](../specs/2026-12-02-first-sale-guidance-design.md).

## Global Constraints

- Keep the existing lump, machine behavior, sale predicates, and drying pause.
- Completion requires both mixed dough and a rectangular outline before thinning guidance.
- Recommend about two dial settings, never a required sequence or count.
- Preserve free cutting and reset; add no second order, economy, dependencies, or assets.
- Use English documentation and Korean game text.
- Use the assigned checkout; do not commit or publish without separate authorization.

## Review Focus

- Fully mixed but rounded dough must still receive shaping guidance.
- An idle crank with too wide a gap needs the opposite recovery from excessive reduction.
- Animated feeding and an active pass must not suggest an unavailable action.
- Premature layout, invalid selection, and discarded dough must not leave impossible instructions.
- Long guidance must remain inside the viewport without hiding packaging or reset.

## Task 1: Contextual first-sale guidance

**Files:** Create `tests/test_guidance.gd`, optionally `presentation/first_sale_guide.gd`; modify `scenes/play.gd`, `tests/run_tests.gd`, and `CLAUDE.md`.

**Interfaces:** Consume `SheetModel` cell state, `RollerModel.in_pass()/can_feed()/slipping()`, `SaleModel.assess()/footprint()`, and the existing workbench action helpers.
Produce a visible `FirstSaleGuide` label updated with the real play state.

- [x] Write scene tests for the review cases, reset, unchanged moisture, and a real guided sale.
- [x] Run `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh guidance`; expect missing guidance assertions to fail before implementation.
- [x] Add contextual messages and refresh them through the play scene's existing refresh path.
- [x] Run the guidance suite; expect its completion marker with zero failures.
- [x] Update the play instructions and record the new scope without rewriting historical plans.
- [x] Run `scripts/check.sh all` with the declared Godot binary; expect all suites to pass.
- [x] Capture the real play scene and inspect initial, shaping, cutting, and completed-sale messages.
- [x] Run scoped `trunk fmt`, `trunk check`, and `git diff --check`; expect no outstanding errors.
- [x] Obtain independent review and address material findings before handing the playable result to the user.

## Execution notes

The initial guidance test failed 21 assertions before implementation and passed all 50 checks afterward.
Review identified missing recovery for unusable pieces and guidance that could suggest layout while a gesture was held.
Six regression assertions reproduced these problems; all 23 checks in the focused recovery run passed after the fixes.
Viewport coverage was extended to long initial, shaping, thinning, and minimum-gap instructions.
Rendered captures cover initial dough, the first folding prompt, cutting, a qualifying selected piece, and the completed sale.
The final full run passed all nine suites and 970 checks, including 108 guidance checks.
The actual play scene was rendered successfully for all five captures without script or shader errors.
At implementation handoff, direct user play remained the acceptance check for the guidance experience.

## Acceptance update: 2026-12-02

The user completed play testing and requested a pull request.
