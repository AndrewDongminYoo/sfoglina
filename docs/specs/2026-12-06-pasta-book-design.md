# Pasta book and saved shop: design

Status: approved by the user on 2026-12-06, including the cook's note wording.
Scope: a pasta book that lists the five pasta forms the game already recognizes, a save that keeps the shop between launches, and a free-sale customer loop that does not need the extruder.

## Intent

The player can already make three pasta forms with the roller and the knife (lasagna, tagliatelle, pappardelle) and two more with the extruder (spaghetti, linguine).
Today the only way to learn that tagliatelle or pappardelle exist is to cut that width by chance and hear an anonymous buyer say "이건 파파르델레군요?".
The user wants to grow the set of pasta the player can make, and the first step is to make the pasta that already exists discoverable.

The book gives the player a self-chosen goal after the first-play orders: open the book, read the page of a pasta not made yet, cut it, and hear a customer recognize it.
This follows the [product brief](../../PRODUCT.md#5-주문-판매-이름): the real pasta encyclopedia is a record of discovered forms and stays separate from the shop's named products.
It also settles the brief's open item "도감 등록 시점": a form is recorded when a customer recognizes it.

## Goals

- The player can open a book from free making and see all five forms.
- A form not yet recorded shows its name, a faded picture, and a short cook's note with no numbers.
- A form is recorded when a customer recognizes it at delivery, and its picture becomes clear.
- The book, the shop ledger, extruder ownership, and named products survive a restart of the game.
- Free sale keeps sending customers after every delivery, with or without the extruder.

## Non-goals

- Returning customers who ask for any earlier named product, and the frequency of return visits. These are the next piece of work, now in the [returning customers design](2026-12-07-returning-customers-design.md), which also replaces this design's rule that a reorder always asks for `FreeSale.product`.
- New pasta forms, new dies, or new tools (product brief stage 4).
- Saving the workbench: dough, cut pieces, extruded bundles, the open bag, drying state.
- A challenge mode, a per-form guide, or any order that the book creates.
- A way to erase saved progress from inside the game.

## Anti-goals

- The book must not turn into a measurement sheet. The user chose the page with a name, a faded picture, and a cook's note over a page with exact dimensions. The player reads the rulers on the bench and guesses.
- A note must not mislead. A player who follows a note in good faith must produce a piece that the recognizer accepts.
- The first-play orders must not change for a new player.

## Decided by the user

1. **Page design (option B of the mockups).** An unrecorded page shows the pasta name, a faded and desaturated picture, and the cook's note. There are no numbers and no challenge button.
2. **When a page is recorded.** When a customer recognizes the form at delivery, not when the player cuts it.
3. **Named bags also record.** A named bag whose pieces all share one recognized form records that form. The customer says both the name reaction and the form reaction.
4. **Recognition rules stay as they are.** A ribbon that is at least 18 cm long and thinner than 1.2 mm is judged by width only. `SaleModel.recognize_pasta()` and `SaleModel.recognize_bundle()` do not change.
5. **Saved between launches.** The book, the ledger (revenue, material costs, extruder cost), extruder ownership, and named products.
6. **Restart skips the first-play orders.** When a save shows that the first-play orders are complete, the game starts in free making.
7. **Customers keep coming without the extruder.** After any free-sale delivery, the next customer can be called, whether or not the extruder is owned. Hand-cut pasta stays sellable without the extruder.
8. **Customer cycle.** Keep the current cycle and repeat it: a nameable bag; after a named delivery, one anonymous customer; then the original buyer reorders the product just named. After the reorder, the cycle starts again with a nameable bag. A delivery without a name is followed by another nameable bag.
9. **Book names are reserved.** A custom product cannot take the name of a pasta in the book. The book and the shop's named products stay separate, as the product brief requires.

## The book

### Entries

The book has five entries in this order: lasagna, tagliatelle, pappardelle, spaghetti, linguine.
Hand-cut forms come first, then extruded forms.
Each entry has a form id equal to the recognizer's return value (`lasagna`, `tagliatelle`, `pappardelle`, `spaghetti`, `linguine`).

### Cook's notes

The notes below are drafts for the user to correct as a cook; the user owns their wording.
Pick a body measure whose ordinary reading sits near the middle of the range, not at an edge: "손가락 두 개 폭" can measure 3.5 cm or more, past the pappardelle maximum of 3.55 cm, so the pappardelle note uses the thumb width instead.
Each note has an intended reading, and that reading must fall inside the recognizer's range.
`tests/` checks each intended reading against the recognizer constants, so a later change to a constant that breaks a note fails a test.

| Form          | Note (draft)                                                                        | Intended reading                  | Recognizer range                                         |
| ------------- | ----------------------------------------------------------------------------------- | --------------------------------- | -------------------------------------------------------- |
| `lasagna`     | 오븐에 켜켜이 쌓는 넓은 판. 얇게 민 시트를 손바닥 폭, 한 뼘 길이로 네모나게 자른다. | 7 cm × 20 cm, thinner than 1.0 mm | 5.4–8.1 cm × 18.9–24.1 cm, thinner than 1.0 mm           |
| `tagliatelle` | 라구와 짝을 이루는 리본. 얇게 민 시트를 새끼손가락 폭으로, 한 뼘보다 길게 썬다.     | 1.0 cm wide, 20 cm long           | 0.45–1.25 cm wide, at least 17.9 cm, thinner than 1.2 mm |
| `pappardelle` | 진한 소스를 잘 붙잡는 넓은 리본. 엄지손가락 폭쯤으로, 한 뼘보다 길게 썬다.          | 2.2 cm wide, 20 cm long           | 1.45–3.55 cm wide, at least 17.9 cm, thinner than 1.2 mm |
| `spaghetti`   | 가장 친숙한 둥근 국수. 둥근 틀로 뽑아 한 뼘 남짓에서 끊는다.                        | spaghetti die, 22 cm              | spaghetti die, 17.9–32.1 cm, not tangled or broken       |
| `linguine`    | 조개 소스와 어울리는 납작한 국수. 납작한 틀로 뽑아 한 뼘 남짓에서 끊는다.           | linguine die, 22 cm               | linguine die, 17.9–32.1 cm, not tangled or broken        |

While the extruder is not owned, the spaghetti and linguine pages add one line under the note: "압출기가 있어야 뽑을 수 있다."

### Recording

Record a form when a customer receives a bag and that bag has a recognized form:

- In free sale, the existing `FreeSale.recognized_shape` is the form when it is not empty. This covers anonymous, named, and reorder bags.
- In the first-play lasagna orders, record `lasagna` when the customer receives the first accepted lasagna bag.

Recording an already recorded form changes nothing.
When a delivery records a form for the first time, show a short line on screen, for example "면 책에 파파르델레가 기록되었어요.", next to the customer's reaction.
This line reports a discovery that already happened; it does not predict a reorder, so it does not conflict with the brief's rule against reorder notices.

### Reserved names

Refuse a product name that is the name of a book entry, whether or not that entry is recorded yet.
Compare after `FreeSale.normalized_name()`, ignoring case and spaces inside the name, against the five Korean names (라자냐, 탈리아텔레, 파파르델레, 스파게티, 링귀니) and the five form ids (`lasagna`, `tagliatelle`, `pappardelle`, `spaghetti`, `linguine`).
A name that only contains a book name, such as "일요일 파파르델레", is allowed.
Use a new refusal reason `reserved_name` with the copy "면 책에 있는 이름이에요. 다른 이름을 붙여 주세요.", and keep the bag deliverable as an anonymous sale when the name field is cleared.
The check belongs in `FreeSale` so it is tested headless.

### Customer reaction to a named bag

Today `SaleCopy` shows only the name reaction ("‘%s’? 처음 듣는 이름인데, 맛있겠네요.") for a named delivery.
When the named bag also has a recognized form, the customer says both, name reaction first, for example "‘일요일 리본’? 처음 듣는 이름인데, 맛있겠네요. 파파르델레군요?".
The exact joined wording is the builder's call, kept short enough for the counter label.

### Opening the book

Add a "면 책" button to the free-sale panel in `scenes/play.gd`, visible in every free-sale view.
Hide it during the first-play lasagna orders.
Opening the book shows it over the workbench and pauses no simulation state other than what the current views already pause; closing it returns to the same view.
Drying continues while the book is open.
The book covers the extruder's motor button, so opening it stops the motor, as leaving the extruder view does (correction made during implementation on 2026-12-06).
The book must fit the `900×600` safe area that the [extruder design](2026-12-05-extruder-long-pasta-design.md) keeps.
While the book is open, bench and machine input are ignored.

## The saved shop

### What is saved

- Recorded book forms.
- `FreeSale.revenue`, `FreeSale.expenses`, `FreeSale.extruder_cost`, `FreeSale.extruder_owned`.
- Every named product the player has registered, in order, with its reference (`PieceProfile` fields or `BundleProfile` fields).
- The customer cycle position (builder's call made during the design review): the current bag kind (`FIRST`, `ANONYMOUS`, `REORDER`), whether it was delivered, and `_pending_reorder`. A single pending flag is not enough, because `next_customer()` clears `_pending_reorder` when the reorder customer arrives, before that bag is delivered.
- Named products: when a name is registered again, append a new entry; do not overwrite or refuse (builder's call). The list is ordered by registration, and `FreeSale.product` is the latest entry.
- Whether the first-play orders are complete.

This replaces the [named product design](2026-12-03-named-product-reorder-design.md) rule "Keep one named product for the current play session and clear the record on a full restart."
`FreeSale.product` stays the product that the current cycle reorders; the saved list keeps all products for the next piece of work.

### When it is saved

Save after each change to a saved value: each delivery, each `next_customer()`, each dough purchase, the extruder purchase, and the completion of the first-play orders.
A save failure must not stop play; log it with `push_warning` and keep the in-memory state.

### Start and restart

- No save, or a save that shows the first-play orders incomplete: start the first lasagna order as today.
- A save that shows the first-play orders complete: start in free sale with the saved values, an empty bench, and one fresh lump at the rollers charged as a normal dough purchase.
  If the saved bag was delivered, advance to the next customer with `next_customer()`. Otherwise the saved customer comes back with an empty bag: the same bag kind, and for a reorder the same product reference.
- "처음부터" clears the workbench and the open bag. It keeps every saved value. After the first-play orders are complete, it returns to free sale as in the case above; before that, it restarts the first lasagna order as today.

### Format and writing

Follow the save precedent of the personal Godot game chef-al-mando (`persistence/campaign_store.gd`), reduced to what this shop needs:

- One JSON document under `user://`, written with `JSON.stringify` and read with `JSON.new().parse`.
- The document has a top-level `schema_version`, starting at `1`.
- Write to `<path>.tmp`, read it back and validate it, then replace the primary file. A failed write leaves the previous primary file in place.
- The save store is a `RefCounted` class in `sim/` that takes its file path as a constructor argument. Tests pass a unique `user://` path per run, so they never touch the real save.
- When a later change to sale or product rules changes what a valid save is, gate the old rule by `schema_version` and keep the stored record as it is. Do not rewrite or clamp saved values on load. (In chef-al-mando, tightening validation without a version gate made old saves load as corrupt.)

Backup rotation, several version axes, and an in-game recovery screen are not needed now.

### Damaged or unknown saves

A save that does not parse, fails validation, or has a `schema_version` newer than the game knows must not crash the game and must not be reset silently.
Rename the file to `<path>.unreadable` (do not overwrite an earlier `.unreadable` file; add a number), start as if there were no save, and show one line at start: "저장된 기록을 읽지 못해 새로 시작해요."
Never write over a file from a newer `schema_version`.

Validation accepts every save the game writes and refuses data that breaks a type, range, or product rule.
It is not a defense against a hand-edited save: a file that passes these rules but describes a shop the game could not reach is out of scope.
JSON keeps about 15 significant digits, so the first load may round a profile number far below the 20% reorder tolerance; after that load, reading and writing again leaves the file unchanged.

## Customer loop change

`FreeSale.has_next_customer()` returns `delivered` in every case.
`FreeSale.next_customer()` keeps its current transitions.
Find every test that expects the free-sale sequence to end after the first reorder without the extruder, and change it so the loop continues; keep the tests in `tests/test_extruder.gd` that check the loop with the extruder.
The counter's `customer_present = not (is_reorder() and sold)` rule and the "다음 손님" button keep working, because a next customer now always exists after a delivery.

## Constraints

- Follow the repository rules in `CLAUDE.md`: code in `sim/` extends `RefCounted` and does not use the scene tree, so save and book state must be testable headless.
- Register any new suite in `SUITES` in `tests/run_tests.gd`.
- `scripts/check.sh all` is the test result.
- Keep the existing sale and extruder test contracts except where this design changes them (the customer loop and the named-bag reaction).

## Left to the builder

- The save file name under `user://` and the JSON field names.
- The book's art: how the five pictures are made, and how the faded state is drawn (desaturated and low opacity is the reference from the mockup).
- The book's layout inside `900×600`, page turning, and the open and close animation.
- How `PieceProfile` and `BundleProfile` are rebuilt from saved numbers, since both are built from a live sheet or bundle today.

## Verification

- Headless tests: recording rules (anonymous, named, reorder, mixed bag records nothing, repeat records nothing), each note's intended reading against the recognizer, reserved names (exact, case and inner spaces, and an allowed name that only contains a book name), save round trip of every saved value, damaged and newer-version saves, and the customer loop without the extruder.
- Scene test in `scenes/play.tscn`: with a completed save, the game starts in free sale; selling a pappardelle bag records the page and shows the discovery line; "처음부터" keeps the record.
- `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash scripts/check.sh all`, then `trunk fmt` and `trunk check`.
- A playtest by the user: from a fresh save, finish the first-play orders, open the book, and try to make tagliatelle from its note alone.

## 2026-12-06 correction: recipe book name and look

The user renamed the book from "면 책" to "레시피북" and approved a new look from a rendered mock.
Where this document gives Korean copy with "면 책", read "레시피북": the button is "레시피북", the refusal is "레시피북에 있는 이름이에요. 다른 이름을 붙여 주세요.", and the discovery line is "레시피북에 %s가 기록되었어요.".

The approved look replaces the single page with a faded picture:

- The book is an open hardcover spread over the workbench: a generated book image with a leather cover, metal corners, a red ribbon, and two parchment pages (`assets/recipe_book/book_spread.png`).
- The left page shows the title "레시피북", the progress "손님이 알아본 면 N / 5", and five slots in two groups, "손으로 써는 면" and "압출기로 뽑는 면". Clicking a slot opens that form on the right page; keyboard focus stays on 이전, 다음, and 닫기.
- The right page shows the name, a status line, the picture, the cook's note, and 이전/다음.
- A recorded form: the color illustration, a light paper slot with a gold border, a red seal "기록", and the status "손님이 알아봤어요" in red.
- A form not yet recorded: a brown silhouette with "?", a darker dashed slot, a faded slot name, and the status "아직 손님이 알아보지 못했어요" in faded ink. This replaces the faded color picture of option B; the name and the note stay visible, and the note keeps full ink because it is the player's guide to that form.
- The book art is transparent outside the book, so the dimmed workbench shows around it.
- While the extruder is not owned, the extruded slots carry a padlock and the right page keeps the locked line.
- The illustrations were generated in one hand-drawn vintage cookbook style so the five forms match; each is about 150 px, so the right page shows it at about half the page width.
- Colors, sampled from the book art: page `#F9D69C`, ink `#4A2A14`, faded ink `#8A6A4A`, leather `#60270D`, gold `#C8923A`, seal and ribbon `#7B0E0B`.
- Typeface: Nanum Myeongjo Regular and Bold (SIL Open Font License), bundled in `assets/fonts/` with `OFL.txt`. Noto Serif KR was not used because the variable font is about 24 MB.

## 2026-12-07 correction: save failure notice and retry

This replaces "A save failure must not stop play; log it with `push_warning` and keep the in-memory state" with a visible notice ([issue #36](https://github.com/AndrewDongminYoo/sfoglina/issues/36)):

- While the latest save attempt failed, for any reason, the screen shows "기록을 저장하지 못하고 있어요. 지금 게임을 끄면 이번 진행이 사라질 수 있어요." It stays until a later save succeeds. Play continues.
- When an unreadable file could not be moved aside, each later save first tries the move again. If the move succeeds, the save proceeds; if not, the file is still not overwritten.
- Out of scope: another program changing the save file while the game runs, such as a second game instance, a sync tool, or a hand-restored file. `ShopSave` refuses to move or overwrite a file at the save path that this session did not load, but it does not try to coordinate with other writers; there is no file lock and Godot has no atomic no-overwrite rename.

## 2026-12-12 correction: save replace on Windows

"A failed write leaves the previous primary file in place" is true on macOS and Linux only.
On Windows a failed replace can leave only the copy at `<path>.bak`, which the next launch reads.
The [Windows save replace design](2026-12-12-windows-save-replace-design.md) owns this rule.
