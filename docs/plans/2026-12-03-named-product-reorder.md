# Named Product and Reorder Rules Plan

**Goal.** Resolve the first-play product and reorder decisions in [issue #11](https://github.com/AndrewDongminYoo/sfoglina/issues/11).

**Spec.** [Named products and the first reorder](../specs/2026-12-03-named-product-reorder-design.md).

## Steps

- [x] Record the named-bag minimum, shape comparison, product record, and customer return event in the spec. Verify that each rule has a concrete passing or failing example.
- [x] Link the spec from `PRODUCT.md` and scope the open frequency decision to general play. Verify that the product brief still describes the current anonymous sale separately from the planned work.
- [x] Recheck area fixtures against Godot's actual cut geometry and the existing anonymous-sale behavior. Review the example measurements against the spec. These checks validate the design inputs and examples.
- [x] Run scoped Trunk formatting and lint checks and `git diff --check`. Review the complete documentation change against issue #11.
