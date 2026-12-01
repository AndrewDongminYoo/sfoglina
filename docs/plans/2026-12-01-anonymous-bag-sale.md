# Anonymous Bag Sale Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans for inline execution under the authorized pr-loop.

**Goal:** Sell one qualifying lasagna sheet once in a customer scene with a readable centimeter ruler.

**Architecture:** Extract a shared workbench from the preview, retain preview automation and experiment adapters, and add an independent sale model plus a play scene.
The cutting place owns bench pieces until packaging transfers one to the sale.

**Tech Stack:** Existing Godot 4.7.2 and GDScript; no new dependency.

**Spec:** [Approved design](../specs/2026-12-01-anonymous-bag-sale-design.md).

## Global Constraints

- Thickness is strictly below 1 mm, all dough cells are fully mixed, and the footprint is rectangular.
- Long side 240–250 mm and short side 55–80 mm, with 1 mm dimension tolerance only.
- One sheet per first bag; no currency, storage process, tutorial, or automatic drying.
- Preserve comparison and capture tools; keep scripts below 1000 lines.
- User requested a ruler; centimeter ticks measure actual world distance without target cut guides.
- User plays before commit planning; visual approval remains a merge gate.

## Review Focus

- Input released over UI must not leave a stale drag or allow packaging a moving piece.
- An exact 1 mm sheet must fail despite float32 storage.
- Reset, stale selection, and repeated clicks must not duplicate a bag or sale.
- Rotated pieces and cosmetic cut gaps must not change the physical measurements.
- A qualifying uncut sheet must not require a meaningless cut.

## Task 1: Shared workbench

**Files:** Create `scenes/workbench.gd`; modify `scenes/sheet_preview.gd`; preserve `scenes/experiment_1.gd` adapter behavior.
**Interfaces:** Workbench owns `_build_world`, `_reset`, `_frame`, pointer input, folding and machine state; preview owns CLI setup, debug panel, and capture helpers.

- [x] Run the existing `scripts/check.sh all` baseline.
- [x] Extract behavior without changing the model, gestures, or existing preview helper names.
- [x] Run `scripts/check.sh all`; expect every registered suite to pass.

## Task 2: Sale contract

**Files:** Create `sim/sale_model.gd`, `tests/test_sale.gd`; register `sale` in `tests/run_tests.gd`.
**Interfaces:** `SaleModel.assess(sheet: SheetModel) -> Dictionary` returns separate quality and order reasons; `pack(sheet) -> bool`, `deliver() -> bool`, and `reset()` own the one-bag state.

- [x] Add tests for the approved boundaries, incomplete mixing, broken/layered material, shape, orientation, and repeated delivery; observe failure against a minimal unimplemented contract.
- [x] Implement predicate and bag transitions; retain the packed model and sale count without product or reorder state.
- [x] Run `scripts/check.sh sale`; expect all cases to pass.

## Task 3: Piece transfer and measurement

**Files:** Modify `scenes/cutting_place.gd`; create `presentation/measuring_ruler.gd`; extend `tests/test_sale.gd`.
**Interfaces:** Cutting place exposes resting selection and `take_piece(piece: SheetMesh) -> bool`; a ruler draws ticks at world centimeter spacing along the existing cut line.

- [x] Test selection, refused transfer while busy, removal exactly once, and centimeter positions before implementation.
- [x] Implement selection and transfer without changing existing drag-to-discard and knife behavior.
- [x] Add world-scale centimeter markings and numbers to the existing ruler.
- [x] Run `scripts/check.sh sale` and `scripts/check.sh cutting`; expect both to pass.

## Task 4: Play scene and verification

**Files:** Create `scenes/play.gd`, `scenes/play.tscn`; modify `project.godot`, `CLAUDE.md`, and the affected design statements; extend `tests/test_sale.gd`.
**Interfaces:** Play extends workbench; `_pack_selected() -> bool` transfers a validated piece; `_deliver() -> bool` delegates to sale state; `_reset()` clears both.

- [x] Establish the visual reference before styling customer and bag output.
- [x] Add integration cases for invalid packaging, busy input, reset, repeated delivery, and the existing pointer-made 75 by 250 mm sheet.
- [x] Build the customer order, packaging and delivery controls, selected piece indication, and result; preserve free cutting after delivery.
- [x] Set the new main scene and update affected instructions, including the new ruler exception to the old no-marks rule.
- [x] Run `scripts/check.sh all`, scoped `trunk fmt`, and `trunk check`; expect no failures.
- [x] Perform one independent whole-change review and bounded repairs.
- [ ] Prepare visible motion evidence and let the user play before committing; then continue the authorized PR lifecycle and gated merge.
