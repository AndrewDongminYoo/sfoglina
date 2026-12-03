# Sale Assessment Implementation Plan

**Goal.** Resolve the first prototype's sale rules and assess quality, order fit, and known form separately for issue #8.

**Contract.** Use the [product brief](../../PRODUCT.md#5-주문-판매-이름) and the [first lasagna order](../specs/2026-12-01-anonymous-bag-sale-design.md#confirmed-criteria).
The existing lasagna footprint is the only known form in this slice.
Keep the current lasagna packing and guidance behavior.

## Test and implement the assessment

- [x] Extend `tests/test_sale.gd` with an irregular ribbon, a valid lasagna outline with damage, and the existing strict thickness boundary.
- [x] Run the sale suite and confirm the distinct assessment assertions fail before the implementation.
- [x] Return a form identifier from `SaleModel.assess()` and make the lasagna thickness limit part of order fit.
- [x] Update `presentation/first_sale_guide.gd` so an irreversible thick sheet still receives recovery guidance after lay-out.
- [x] Record the approved sales rules in `PRODUCT.md` and link them from the first-sale design where it describes the original deferrals.
- [x] Run the complete Godot suite, including sale and guidance, and Trunk on the changed paths.
- [x] Review the diff against the existing play entry and the approved cases.

## Execution record

The first sale run failed 11 assertions about independent assessment.
The final Godot run passed all nine suites and 1,014 checks, including 90 sale checks and 133 guidance checks.
Independent review confirmed that the existing packing and recovery paths still apply.
A final test covers a piece with both a quality problem and an order mismatch.
