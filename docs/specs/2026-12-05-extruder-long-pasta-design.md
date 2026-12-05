# Extruder and long pasta: design

Status: approved by the user on 2026-12-05; updated after local adversarial spec review.
Scope: Stage 3 of the [product brief](../../PRODUCT.md#2-제면-진행) — buying the extruder, swapping spaghetti and linguine dies, extruding and cutting long pasta bundles by length, and selling or naming them through the free-sale loop.

## Intent

Introduce the pasta extruder as a second machine that changes both output rate and player rhythm.
Rolling asks the player to fold, dial, and read a sheet; extruding asks the player to watch a steady stream of strands emerge and judge when to cut each bundle before it hits the bench and tangles.
Keep the workbench loop cohesive so rolled sheets and extruded bundles share the same free-sale bag, customer recognition, naming, and reorder flow.

## Confirmed domain rules

The user confirmed these rules on 2026-12-05:

1. **Unlock price:** The player buys the extruder with free-sale revenue for `1500`, which becomes affordable right after completing the first named reorder.
2. **Input dough simplification:** The extruder accepts the same fresh dough lump used by the roller (cost `100`, approximately `30 g`).
   A separate low-moisture semolina extrusion dough is deferred.
3. **Initial dies:** Start with two long-pasta dies: `spaghetti` (round strands) and `linguine` (flat oval strands).
4. **Motorized feed and manual cut:** The extruder feeds strands downward at a steady motorized pace while running.
   The player watches the hanging length and cuts bundles at a target length (roughly `22–28 cm`).
   Letting strands run too long until they reach the bench tangles the bundle.
5. **Drying, bagging, and sale:** Cut bundles rest on the bench, dry at the same 1x real-time rate as free-making sheets, and can be packed directly into the `20 g` free-sale bag without a separate post-cut drying rack.
   Anonymous buyers recognize `spaghetti` and `linguine` in dialogue, and named bags record the die and bundle length for reorders.

## Simulation model

Add a scene-tree-free `ExtruderModel` (`sim/extruder_model.gd`, extending `RefCounted`) so headless tests verify every state transition without rendering.

### Dies and throughput

Each die defines its strand geometry and linear mass density so one `30 g` dough lump yields roughly five to six `25 cm` bundles — visibly higher output than hand-rolling and cutting individual sheets:

| Die         | Strands | Cross-section            | Linear mass | Typical `25 cm` bundle |
| ----------- | ------- | ------------------------ | ----------- | ---------------------- |
| `spaghetti` | `8`     | `1.8 mm` diameter round  | `~20.4 g/m` | `~5.1 g`               |
| `linguine`  | `6`     | `3.2 × 1.2 mm` flat oval | `~23.0 g/m` | `~5.8 g`               |

### Extrusion and cutting rules

- **Loading:** `load_dough()` adds `30.0 g` of dough to the hopper up to `MAX_HOPPER_GRAMS = 60.0 g`, including mid-strand top-ups while strands are hanging so short tails can continue extruding cleanly.
  Switching dies is allowed only while `hanging_length <= 0.0` and the motor is stopped.
- **Motorized extrusion:** While `motor_on` is true and `hopper_grams > 1e-6`, strands extend downward at `FEED_SPEED = 0.07 m/s` (`7 cm/s`, roughly `3.5 s` for a `25 cm` bundle).
  Hopper mass decreases in exact proportion to `extruded_length * linear_mass`, clamped so hopper mass never goes negative.
- **Tangling threshold and auto-stop:** If `hanging_length` exceeds `MAX_HANG_LENGTH = 0.34 m` before cutting, `hanging_tangled` becomes `true`.
  At `TANGLE_STOP_LENGTH = 0.38 m`, the motor stops automatically so one lapse does not drain the entire `30 g` lump.
  Leaving the extruder view also stops the motor automatically.
- **Cutting and stub recovery:**
  - Normal cut: when `hanging_length >= MIN_CUT_LENGTH` (`0.03 m`), `cut()` detaches an `ExtrudedBundle` (`die`, `length`, `grams`, `moisture = 1.0`, `tangled`, `broken = false`) onto the bench and resets `hanging_length = 0.0` and `hanging_tangled = false`.
  - Exhausted-hopper stub: when `hopper_grams <= 1e-6` and `0.0 < hanging_length < MIN_CUT_LENGTH`, `cut()` clears the sub-3 cm stub cleanly (returning `null` and resetting `hanging_length = 0.0`) so the extruder never deadlocks and zero-mass/micro-stub bundles never enter the bench.
  - If the hopper runs out mid-strand, the motor stops automatically while keeping the hanging strands available to cut.
- **Bench drying:** Dough in the hopper and hanging strands do not dry.
  Resting bundles on the bench lose moisture at `SheetModel.DRY_RATE` (1x real-time) inside `_advance_free_drying()` during free making.
  Once a bundle's `moisture < SheetModel.BRITTLE_MOISTURE`, `broken` becomes `true` and the bundle fails sale quality.

## Sale, recognition, and reorder integration

Extend `SaleModel` (`sim/sale_model.gd`) without breaking existing sheet-based sales or tests:

- **Purchase and accounting:** `FreeSale.buy_extruder()` succeeds when `not extruder_owned and revenue >= EXTRUDER_PRICE` (`1500`), regardless of `delivered`.
  It sets `extruder_owned = true` and `extruder_cost = EXTRUDER_PRICE` without mutating `expenses` (`재료비`) or `revenue` (`판매 수입`).
- **Quality check:** Reject `tangled` bundles with `"tangled"` (`"바닥에 닿아 엉킨 면이에요. 깔끔하게 끊은 다발을 골라 주세요."`) and brittle bundles with `"broken"`.
- **Recognized pasta forms:** Add `SaleModel.recognize_bundle(bundle)`:
  - Must pass quality (`not tangled` and `not broken`).
  - Length must be within `0.179 - 1e-9` to `0.321 + 1e-9` m (`18–32 cm` with `1 mm` tolerance).
  - Returns `"spaghetti"` or `"linguine"` matching the die; shorter or longer sound bundles remain sellable anonymously without a recognized name.
  - Anonymous delivery reacts with `"이건 스파게티군요? 딱 좋네요!"` or `"이건 링귀니군요? 딱 좋네요!"` when every item in the bag shares that form.
- **Named products and reorders:**
  - Generalize `NamedProduct` / `FreeSale` references to hold either a sheet `PieceProfile` or an extruded `BundleProfile` (`die`, `length`).
  - Named bags require each bundle to be at least `0.10 m` long (`"too_short_bundle"` below that).
  - Additional bundles in a named bag or reorder must match the reference `die` (`"different_die"`) and stay within `±20%` of the reference `length` (`"too_short"` / `"too_long"`).
  - Mixing rolled sheets and extruded bundles in a named bag or reorder returns `"different_kind"` (never reusing `"mixed_bag"`, which remains reserved for typing a name on an already-mixed unnamed bag).
  - Anonymous bags may mix any sound cuts and bundles.
  - Reorder counter displays readable criteria: `"스파게티 · 길이 %.1f cm"` or `"링귀니 · 길이 %.1f cm"`.
  - Map `"different_kind"`, `"different_die"`, `"too_short_bundle"`, and `"tangled"` in `REASONS` and `REORDER_REASONS` in `scenes/play.gd`.
- **Continued free-sale loop after purchase:**
  - Before `extruder_owned` is `true`, `has_next_customer()` and `next_customer()` retain their exact existing first-play sequence (`FIRST -> ANONYMOUS -> REORDER`, ending after the first reorder).
  - Once `extruder_owned` is `true`, `has_next_customer()` returns `delivered` after any sale.
  - Advancing from a completed `REORDER` (or a completed anonymous-only `FIRST` bag when owned) transitions to a nameable `FIRST` bag with `_reference = null`, allowing the player to name an extruded pasta product and then serve `ANONYMOUS -> REORDER` for that new product.

## Player flow and presentation

1. **Explicit view gating:** Introduce `ViewMode { ROLLER, BENCH, EXTRUDER }` in `scenes/play.gd` (with `scenes/workbench.gd` querying whether roller input is active):
   - In `EXTRUDER`: disable roller crank, dial drag, wheel-scroll dial, sheet grab, and bench double-click; bind `Space` strictly to extruder cut.
   - In `ROLLER` / `BENCH`: preserve existing controls, `Space`/`Enter` quick pack, and double-click pack.
2. **Compact left panel (`900×600` safe):**
   - Keep `FreeBenchView` unchanged before purchase so existing tests keep their exact button contract.
   - Show `"압출기 구매 · 1500"` in free sale once `not extruder_owned` (enabled when `revenue >= 1500`).
   - Once `extruder_owned == true`, show view switching buttons (`FreeBenchView`, `"압출기 보기"`) compactly and swap machine-specific control groups: hide roller controls while in `EXTRUDER` view, and hide extruder controls while in `ROLLER` / `BENCH` views.
3. **Extruder rig (`presentation/extruder_rig.gd`):**
   - Sits on the bench beside a `30 cm` vertical reference ruler so the player judges hanging length visually.
   - Controls: die toggle (`스파게티` / `링귀니`), `반죽 넣기 · 100`, single `toggle_mode = true` motor button (`압출 시작` / `압출 멈춤`), and `면 끊기 (Space)` (button, `Space`, or clicking the hanging strands).
   - Visual strands lengthen smoothly from the die (round strands for spaghetti, wider flat ribbons for linguine) and visibly bunch/kink near the bench past `34 cm`.
4. **Bench bundles coexistence:**
   - Manage resting extruded bundles in a dedicated bench lane beside `CuttingPlace` so `CuttingPlace.lay_out()`, `CutLine`, and `_measure` never overlap or cut bundles.
   - Selecting a bundle clears `_cutting.selected` and vice versa; `_start_pack_flight()` accepts `Node3D` so both sheets and bundles animate into the bag.
   - Support single-click selection, `선택한 면 봉투에 담기`, `비슷한 면 모두 담기` (matching die and length), double-click / `Space` quick pack in `BENCH` view, and drag-off-bench discard.
5. **Audio (`presentation/workshop_audio.gd`):** Add a gentle motorized hum tick while extruding and a clean snip sound when cutting strands.

## Verification

- Add a dedicated headless suite `tests/test_extruder.gd` registered in `SUITES` in `tests/run_tests.gd`:
  - Hopper loading, mass conservation across multiple cuts, die switching lock, sub-3 cm exhausted-hopper stub recovery, tangling past `34 cm`, auto-stop at `38 cm`, and 1x drying to brittle state.
  - Bundle recognition (`spaghetti`, `linguine`, too short/long, tangled), named bag matching (`different_die`, `different_kind`, `too_short`, `too_long`, `too_short_bundle`), and batch-pack matching.
- Extend `tests/test_extruder.gd` and `tests/test_sale.gd` to cover extruder purchase at `revenue >= 1500` (including while `delivered == true`), view-mode input isolation (`Space`, wheel dial), extrude-cut-pack-deliver end-to-end flow in `scenes/play.tscn`, naming an extruded product, and hearing the returning customer reorder it.
- Run `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all` and `trunk fmt` / `trunk check`.
- Confirm feel, extrusion speed, and visual legibility in a real playtest before committing.

## Not included

- Stage 4 short pasta dies and specialized short-cut tools.
- Dedicated low-moisture extrusion dough formulation or mixing step.
- Post-extrusion drying rack or freezing workflow.
- Encyclopedia UI, shop decor, or save/load persistence.
