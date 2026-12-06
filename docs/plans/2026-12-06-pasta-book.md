# Pasta Book and Saved Shop Implementation Plan

> **For agentic workers:** Implement this plan task-by-task; `/pr-loop <this file>` takes it from brief to PR. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a pasta book that records the five recognized forms when a customer recognizes them, save the shop between launches, and keep free-sale customers coming without the extruder.

**Architecture:** Two new scene-tree-free classes in `sim/` own the new state: `PastaBook` (entries, notes, recorded forms, reserved names) and `ShopSave` (one JSON document under `user://`). `SaleModel.FreeSale` gains save and restore of its ledger, products, and customer cycle. `scenes/play.gd` wires them together and shows a new `presentation/pasta_book_panel.gd`.

**Tech Stack:** Godot 4.7.2, GDScript, headless suites run by `scripts/check.sh`.

**Spec:** `docs/specs/2026-12-06-pasta-book-design.md`

## Global Constraints

- Code in `sim/` extends `RefCounted` and does not use the scene tree.
- Register every new suite in `SUITES` in `tests/run_tests.gd`.
- The result of `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all` is the test result; run `trunk fmt` and `trunk check` before each commit.
- Book order: `lasagna`, `tagliatelle`, `pappardelle`, `spaghetti`, `linguine`. Form ids equal the recognizer return values.
- `SaleModel.recognize_pasta()` and `SaleModel.recognize_bundle()` do not change.
- Save format: one JSON document, top-level `schema_version` = `1`, write `<path>.tmp`, read it back and validate, then replace `<path>`.
- A damaged or newer save is renamed to `<path>.unreadable` (then `.unreadable.1`, `.unreadable.2`, …), never overwritten, and play starts fresh with the line "저장된 기록을 읽지 못해 새로 시작해요."
- A save failure logs `push_warning` and play continues.
- Copy, verbatim from the spec:
  - Locked extruder line: "압출기가 있어야 뽑을 수 있다."
  - Reserved name refusal: "면 책에 있는 이름이에요. 다른 이름을 붙여 주세요."
  - Discovery line pattern: "면 책에 %s가 기록되었어요." (all five Korean names end in a vowel, so "가" is always right).
- The book fits the `900×600` safe area.

## Review Focus

1. A developer runs `check.sh` on a machine that has a real save: no existing test may read or write it. `Play.new()` without `save_path` must do no file I/O (Task 4 test `no_save_path_touches_no_file`).
2. The player quits while filling the reorder bag: on relaunch the same returning customer asks again with an empty bag (Task 3 test `restores_undelivered_reorder`).
3. A save written by a newer build: it is renamed, not overwritten, and the next write goes to a fresh `<path>` (Task 3 test `newer_schema_is_kept`).
4. The player types a book name with other spacing or case, such as " Pappardelle " or "파파 르델레": it is refused, and "일요일 파파르델레" is accepted (Task 2 test `reserved_names`).
5. The book is open and the player presses `Space` or clicks the bench: nothing is cut, packed, or picked up (Task 5 test `book_blocks_bench_input`).

---

### Task 1: PastaBook

**Files:**

- Create: `sim/pasta_book.gd`
- Create: `tests/test_book.gd`
- Modify: `tests/run_tests.gd` (add `"book": "res://tests/test_book.gd"` in alphabetical order)

**Interfaces:**

- Produces:
  - `class_name PastaBook extends RefCounted`
  - `const FORMS: Array[String]` in book order
  - `const NAMES := {"lasagna": "라자냐", "tagliatelle": "탈리아텔레", "pappardelle": "파파르델레", "spaghetti": "스파게티", "linguine": "링귀니"}`
  - `const NOTES: Dictionary` — the five notes from the spec table, verbatim
  - `const EXTRUDED := ["spaghetti", "linguine"]`
  - `const LOCKED_LINE := "압출기가 있어야 뽑을 수 있다."`
  - `func record(form: String) -> bool` — `true` only when `form` is in `FORMS` and was not recorded
  - `func is_recorded(form: String) -> bool`
  - `func recorded_forms() -> Array[String]` — in book order
  - `func restore(forms: Array) -> bool` — replaces the recorded set; `false` (and no change) if any item is not a `String` in `FORMS`
  - `static func is_reserved_name(product_name: String) -> bool`

- [ ] **Step 1: Write the failing tests in `tests/test_book.gd`**

```gdscript
func _recording() -> void:
	var book := PastaBook.new()
	expect(not book.is_recorded("pappardelle"), "new book has no records")
	expect(book.record("pappardelle"), "first recognition records")
	expect(not book.record("pappardelle"), "repeat records nothing")
	expect(not book.record("") and not book.record("ravioli"), "unknown forms are ignored")
	expect(book.recorded_forms() == ["pappardelle"], "records listed in book order")
	expect(not book.restore(["pappardelle", 3]) and book.is_recorded("pappardelle"), "bad restore changes nothing")

func _notes_match_recognizer() -> void:
	# Intended readings from the spec table; a constant change that breaks a note fails here.
	expect(SaleModel.recognize_pasta(_sheet(0.07, 0.20, 0.0006)) == "lasagna", "lasagna note")
	expect(SaleModel.recognize_pasta(_sheet(0.010, 0.20, 0.0006)) == "tagliatelle", "tagliatelle note")
	expect(SaleModel.recognize_pasta(_sheet(0.022, 0.20, 0.0006)) == "pappardelle", "pappardelle note")
	var spaghetti := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.22, 4.5)
	var linguine := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.LINGUINE, 0.22, 5.0)
	expect(SaleModel.recognize_bundle(spaghetti) == "spaghetti", "spaghetti note")
	expect(SaleModel.recognize_bundle(linguine) == "linguine", "linguine note")
	expect(PastaBook.NOTES.size() == 5 and PastaBook.FORMS.size() == 5, "five entries with notes")

func _reserved_names() -> void:
	for name in ["파파르델레", " Pappardelle ", "파파 르델레", "LASAGNA", "링귀니"]:
		expect(PastaBook.is_reserved_name(name), "reserved: %s" % name)
	for name in ["일요일 파파르델레", "Sunday ribbon", ""]:
		expect(not PastaBook.is_reserved_name(name), "allowed: %s" % name)
```

`_sheet(width, length, thickness)` builds a fully present, kneaded sheet the way `tests/test_sale.gd` `_sheet()` does (`SheetModel.create(...)`, then set `cell_width` and `cell_length`).

- [ ] **Step 2: Run and see it fail**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh book`
Expected: FAIL (`PastaBook` is not defined).

- [ ] **Step 3: Implement `sim/pasta_book.gd`**

`is_reserved_name` normalizes with `SaleModel.FreeSale.normalized_name()`, removes every whitespace character, lowercases, and compares with the five `NAMES` values and the five `FORMS` ids normalized the same way.

- [ ] **Step 4: Run and see it pass**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh book`
Expected: `PASS: book`.

- [ ] **Step 5: Commit**

```bash
git add sim/pasta_book.gd tests/test_book.gd tests/run_tests.gd
git commit -m "feat(book): add pasta book entries, notes, and reserved names"
```

### Task 2: FreeSale customer loop, product history, reserved names

**Files:**

- Modify: `sim/sale_model.gd` (`PieceProfile`, `BundleProfile`, `FreeSale`)
- Modify: `tests/test_sale.gd` (end of `_returning_customer`, new sim checks)

**Interfaces:**

- Consumes: `PastaBook.is_reserved_name(product_name: String) -> bool`
- Produces:
  - `FreeSale.products: Array[NamedProduct]` — every registered product in order; `product` stays the latest one
  - `FreeSale.has_next_customer() -> bool` returns `delivered`
  - `FreeSale.pack_reason()`, `pack_bundle_reason()` return `"reserved_name"` and `pack()`, `pack_bundle()`, `can_deliver()`, `deliver()` refuse when the bag is a first bag and `PastaBook.is_reserved_name(product_name)`
  - `PieceProfile._init(sheet: SheetModel = null)` and `BundleProfile._init(bundle: ExtrudedBundle = null)`; a `null` argument leaves the fields at their defaults so a restore can set them

- [ ] **Step 1: Write the failing tests**

In `tests/test_sale.gd`:

- Change the last check of `_returning_customer` from `"first-play return is spent once"` to: after the reorder delivery `next.visible` is `true`, and clicking it gives `bag.is_first_bag()` with `bag.product == product`.
- Add `_loop_without_extruder()`: a `FreeSale` without the extruder goes FIRST (named "A") → ANONYMOUS → REORDER → FIRST (named "A") → ANONYMOUS; `products.size() == 2`, both named "A", `product == products[1]`; an unnamed FIRST delivery is followed by another FIRST.
- Add `_reserved_name_bag()`: on a first bag, `pack_reason(sheet, "파파르델레") == "reserved_name"`, `pack(sheet, "파파르델레")` is `false`; after `pack(sheet, "")`, `can_deliver("Pappardelle")` is `false` and `can_deliver("")` is `true`.

- [ ] **Step 2: Run and see it fail**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh sale`
Expected: FAIL on the three new or changed checks.

- [ ] **Step 3: Implement the changes in `sim/sale_model.gd`**

Add `"reserved_name"` to the start of `_requires_named_piece` callers' checks, not inside `_requires_named_piece`, so a reorder bag (which never takes a typed name) is unaffected. `deliver()` appends the new `NamedProduct` to `products`.

- [ ] **Step 4: Run and see it pass, then run every suite**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all`
Expected: every suite `PASS`. `tests/test_extruder.gd` keeps its owned-extruder loop checks unchanged.

- [ ] **Step 5: Commit**

```bash
git add sim/sale_model.gd tests/test_sale.gd
git commit -m "feat(sale): keep free-sale customers coming and reserve book names"
```

### Task 3: ShopSave and FreeSale save state

**Files:**

- Create: `sim/shop_save.gd`
- Modify: `sim/sale_model.gd` (`FreeSale.to_save()`, `FreeSale.restore()`)
- Create: `tests/test_save.gd`
- Modify: `tests/run_tests.gd` (add `"save": "res://tests/test_save.gd"`)

**Interfaces:**

- Consumes: `PastaBook.recorded_forms()`, `PastaBook.restore()`, `FreeSale.products`
- Produces:
  - `FreeSale.to_save() -> Dictionary` with keys `revenue`, `expenses`, `extruder_cost`, `extruder_owned`, `products` (array of `{"name", "piece": {area, coverage, length, mean_thickness, width}}` or `{"name", "bundle": {die, length}}`), `bag_kind` (`"first"`, `"anonymous"`, `"reorder"`), `delivered`, `pending_reorder`
  - `FreeSale.restore(data: Dictionary) -> bool` — validates every type (JSON numbers arrive as `float`; cast integers with `int()` after checking they are whole); on success sets the ledger, `products`, `product = products.back()` (or `null`), the bag kind and `_pending_reorder`, an empty bag, and the reorder references exactly as `next_customer()` does; if the saved bag was delivered, it sets `delivered = true` and calls `next_customer()`. On failure it changes nothing and returns `false`.
  - `class_name ShopSave extends RefCounted`
    - `const SCHEMA_VERSION := 1`
    - `const UNREADABLE_LINE := "저장된 기록을 읽지 못해 새로 시작해요."`
    - `func _init(save_path: String)`
    - `func write(first_play_done: bool, book: PastaBook, sale: SaleModel.FreeSale) -> bool`
    - `func read_into(book: PastaBook, sale: SaleModel.FreeSale) -> Dictionary` — returns `{"status": "none" | "ok" | "unreadable", "first_play_done": bool}`; on `"ok"` it has restored `book` and `sale`; on `"unreadable"` it has renamed the file and left `book` and `sale` unchanged

- [ ] **Step 1: Write the failing tests in `tests/test_save.gd`**

Each test uses its own path: `"user://test_save_%d_%s.json" % [Time.get_ticks_usec(), label]`, and deletes its files at the end.

- `_round_trip`: a sale with revenue, expenses, owned extruder, one piece product and one bundle product, at ANONYMOUS with a pending reorder; a book with `pappardelle`; `write(true, …)` then `read_into` fresh objects gives `"ok"`, `first_play_done == true`, equal ledger, equal product names and profile numbers, `is_first_bag() == false`, and the book record.
- `restores_undelivered_reorder`: saved at REORDER, not delivered → restored `is_reorder()`, `packed_grams == 0.0`, and `pack_reason` against the reference matches the saved product.
- `restores_delivered_bag`: saved at FIRST after a named delivery → restored at ANONYMOUS, `delivered == false`.
- `missing_file`: `read_into` gives `"none"` and creates no file.
- `damaged_file`: write `"{not json"` to the path → `"unreadable"`, `<path>.unreadable` exists with the same text, `<path>` is gone; a second damaged file becomes `<path>.unreadable.1`.
- `newer_schema_is_kept`: write a valid document with `schema_version: 2` → `"unreadable"`, the file content is kept under `.unreadable`, and a following `write()` creates a new `<path>` with `schema_version: 1`.
- `bad_types`: `revenue: "lots"` → `"unreadable"`, the sale passed in is unchanged.

- [ ] **Step 2: Run and see it fail**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh save`
Expected: FAIL (`ShopSave` is not defined).

- [ ] **Step 3: Implement `sim/shop_save.gd` and the `FreeSale` methods**

`write` serializes `{"schema_version": 1, "first_play_done": …, "book": book.recorded_forms(), "shop": sale.to_save()}` with `JSON.stringify`, writes `<path>.tmp`, reads it back with `JSON.new().parse` and checks it parses, then removes `<path>` if present and renames the temporary file with `DirAccess.rename_absolute`. `read_into` restores into fresh `PastaBook` and `FreeSale` objects first and copies into the arguments only when both restores succeed, so a half-valid file changes nothing.

- [ ] **Step 4: Run and see it pass**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh save`
Expected: `PASS: save`.

- [ ] **Step 5: Commit**

```bash
git add sim/shop_save.gd sim/sale_model.gd tests/test_save.gd tests/run_tests.gd
git commit -m "feat(save): persist the shop ledger, products, and book as versioned JSON"
```

### Task 4: Play scene records, saves, and restarts

**Files:**

- Modify: `scenes/play.gd`
- Modify: `scenes/play.tscn` (set `save_path = "user://sfoglina_shop.json"`)
- Modify: `presentation/sale_copy.gd`
- Modify: `tests/test_book.gd` (scene tests)

**Interfaces:**

- Consumes: Tasks 1–3.
- Produces:
  - `@export var save_path := ""` in `scenes/play.gd`; an empty path means no file I/O at all
  - `var _book := PastaBook.new()`, `var _first_play_done := false`
  - `func _save_shop() -> void` — no-op when `save_path` is empty
  - `SaleCopy.REASONS["reserved_name"]` with the spec copy
  - `static func SaleCopy.discovery_line(form: String) -> String`
  - The free counter reaction for a named bag with a recognized form joins the name reaction and `"%s군요?" % PastaBook.NAMES[form]`

- [ ] **Step 1: Write the failing scene tests in `tests/test_book.gd`**

- `no_save_path_touches_no_file`: `Play.new()` without `save_path`, play the first two lasagna orders through `_deliver()` as `tests/test_sale.gd` does; no file matching the default name is created under `user://`.
- `records_on_recognition`: with a temporary `save_path`, after the first order `_book.is_recorded("lasagna")`; in free sale, deliver an unnamed bag of two 2.2 × 20 cm ribbons → `_book.is_recorded("pappardelle")` and `_result.text` contains `"면 책에 파파르델레가 기록되었어요."`; deliver another → the line does not appear again.
- `named_bag_records_and_reacts`: a named bag of tagliatelle records `tagliatelle`, and the counter reaction contains both the name reaction and `"탈리아텔레군요?"`. A bag mixing tagliatelle and pappardelle records nothing.
- `restart_skips_first_play`: write a save with `first_play_done = true` and revenue 900 to a temporary path, set it as `save_path` before `add_child`; the scene starts in free sale (`_is_free_sale()`), `expenses` grew by one dough cost, the roller has a fresh sheet, and the book button is visible.
- `reset_keeps_records`: in that scene, `_reset()` keeps revenue, products, and records, and stays in free sale.
- `unreadable_save_line`: a damaged file at `save_path` → the scene starts the first lasagna order and `_result.text` is `ShopSave.UNREADABLE_LINE`.
- `reserved_name_field`: typing "파파르델레" in the name field shows the reserved-name refusal and disables delivery.

- [ ] **Step 2: Run and see it fail**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh book`
Expected: FAIL on the new scene checks.

- [ ] **Step 3: Implement in `scenes/play.gd` and `presentation/sale_copy.gd`**

- Load before the first `_reset()`: when `save_path` is set, `ShopSave.read_into(_book, _free_sale)`; on `"ok"` with `first_play_done`, enter free sale.
- `_is_free_sale()` returns `true` when `_first_play_done`, besides its current condition. Set `_first_play_done` when the second lasagna order is delivered.
- Entering free sale from a save, and `_reset()` after `_first_play_done`: clear the workbench and the open bag, keep `_free_sale`'s saved values, and load one fresh lump through the dough purchase path. Before `_first_play_done`, `_reset()` keeps today's behavior and does not touch `_book`.
- Record: in the order path, `_book.record("lasagna")` on the first accepted lasagna delivery; in the free path, `_book.record(_free_sale.recognized_shape)` after `deliver()`, and append `SaleCopy.discovery_line()` to `_result.text` when it returns `true`.
- Call `_save_shop()` after each delivery, each `_advance_free_customer()`, `_buy_dough()`, `_buy_extruder()`, the extruder dough load, and when `_first_play_done` becomes `true`.
- `_product_name_changed` shows `REASONS["reserved_name"]` the same way it shows `mixed_bag`.

- [ ] **Step 4: Run and see it pass**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all`
Expected: every suite `PASS`.

- [ ] **Step 5: Commit**

```bash
git add scenes/play.gd scenes/play.tscn presentation/sale_copy.gd tests/test_book.gd
git commit -m "feat(play): record recognized pasta, save the shop, and resume in free sale"
```

### Task 5: Book panel

**Files:**

- Create: `presentation/pasta_book_panel.gd`
- Modify: `scenes/play.gd` (button, panel, input guard)
- Modify: `tests/test_book.gd`

**Interfaces:**

- Consumes: `PastaBook.FORMS`, `NAMES`, `NOTES`, `EXTRUDED`, `LOCKED_LINE`, `is_recorded()`; `FreeSale.extruder_owned`
- Produces:
  - `class_name PastaBookPanel extends PanelContainer` with `func show_book(book: PastaBook, extruder_owned: bool) -> void`, `var page: int`, `func next_page() -> void`, `func previous_page() -> void`, `signal closed`
  - A picture child `PastaPicture extends Control` that draws the form in `_draw()` (lasagna: one wide rectangle; tagliatelle and pappardelle: three long strips of matching relative width; spaghetti: thin lines; linguine: slightly wider flat lines), drawn at full color when recorded and with `modulate = Color(0.6, 0.6, 0.6, 0.35)` when not
  - In `scenes/play.gd`: `var _book_button := Button.new()` named `"PastaBook"` with text "면 책", visible exactly when `_is_free_sale()`

- [ ] **Step 1: Write the failing tests**

- `book_pages`: open the panel; page 0 shows "라자냐"; `next_page()` four times reaches "링귀니" and a fifth call stays there; an unrecorded page shows its name and its note verbatim and its picture `modulate.a < 1.0`; a recorded page shows `modulate.a == 1.0`.
- `locked_line`: spaghetti page contains `PastaBook.LOCKED_LINE` when `extruder_owned == false`, and does not when it is `true`.
- `book_fits`: with `tree.root.size = Vector2i(900, 600)`, the open panel's global rect is inside the visible rect.
- `book_hidden_in_first_play`: `_book_button.visible` is `false` during the lasagna orders.
- `book_blocks_bench_input`: in free sale with a selected piece, open the book, send a `Space` key event and a left click on the bench through `_unhandled_input`; the piece is still on the bench, still selected, and `packed_grams` is unchanged. After closing, the same view is active.

- [ ] **Step 2: Run and see it fail**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh book`
Expected: FAIL (`PastaBookPanel` is not defined).

- [ ] **Step 3: Implement the panel and wire it in `scenes/play.gd`**

One entry per page with "이전", "다음", and "닫기" buttons. The panel covers the screen with `mouse_filter = MOUSE_FILTER_STOP` so clicks do not reach the bench, and `_unhandled_input` in `scenes/play.gd` returns at once while the panel is visible. Opening the book does not change any view flag.

- [ ] **Step 4: Run and see it pass, then check the look**

Run: `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all`
Expected: every suite `PASS`.
Then run the game (`scenes/play.tscn`) once, open the book, and check that the faded and recorded pages read clearly; `check.sh` does not render.

- [ ] **Step 5: Commit**

```bash
git add presentation/pasta_book_panel.gd scenes/play.gd tests/test_book.gd
git commit -m "feat(book): show the pasta book from free sale"
```

### Task 6: Documentation

**Files:**

- Modify: `CLAUDE.md` (the "Play the first two orders and free sale" section and the command list)

- [ ] **Step 1: Update `CLAUDE.md`**

Add one line that links the spec, `check.sh book` and `check.sh save` to the command list, and replace the sentences that say the reorder and anonymous-only delivery "end the prototype's sale sequence" with the continuing loop, the 면 책 button, and that the shop is saved to `user://sfoglina_shop.json`.

- [ ] **Step 2: Verify**

Run: `trunk fmt CLAUDE.md` and `trunk check -n CLAUDE.md`
Expected: no issues.

- [ ] **Step 3: Commit**

```bash
git add CLAUDE.md
git commit -m "docs: describe the pasta book and saved shop"
```

## Final verification

- `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all` — every suite `PASS`.
- `trunk check` — no issues.
- The user's playtest from the spec: from a fresh save, finish the first-play orders, open the book, and try to make tagliatelle from its note alone.
