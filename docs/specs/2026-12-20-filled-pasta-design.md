# Filled pasta and the third book chapter: design

Status: the decisions under "Confirmed decisions" were confirmed on 2026-12-19, and rule 3 about dry dough on 2026-12-20.
Part 1 of the implementation order is implemented.
The first play changed some of them; see the [2026-12-23 correction](#2026-12-23-correction-three-ways-to-make-a-piece-and-no-required-pressing).
Scope: ravioli stamps, one filling, the action that joins two sheets, and book chapter 3 with three forms: round ravioli, square ravioli, and mezzelune.
Issue: [#50](https://github.com/AndrewDongminYoo/sfoglina/issues/50).

This design follows the [cutting tools design](2026-12-12-cutting-tools-design.md), which left the ravioli stamps as the next piece of work.

## Intent

Until now the player makes pasta from one sheet.
Filled pasta adds a new kind of handwork: put filling on a sheet, cover it, press the air out with a finger, and stamp the piece out.
The work is done one piece at a time, as farfalle are.
The stamps are the reward for filling chapter 2 of the recipe book.

## Confirmed decisions

1. **Joining.** Lay a sheet and put filling on it one dollop at a time.
   Cover it with a second sheet.
   Press around each dollop with a finger to push the air out and seal.
   Then stamp the pieces out one at a time.
2. **One filling.** The only filling is ricotta and spinach.
   A choice of fillings, and prices per filling, come later.
3. **Three forms, two stamps.** Chapter 3 has round ravioli, square ravioli, and mezzelune (half moons).
   A round stamp and a square stamp make all three.
4. **From the cutting tools design.** Recording all of chapter 2 (farfalle, lasagne ricce, reginette) opens the ravioli stamps.
   Tools open from the book, not by purchase.
   The game uses only names in real use.

### Confirmed rules

1. Sheets are rolled thinner than 1 mm.
   The lower limit is about 0.5 mm, because the filling shows through a thinner sheet and tears it.
2. The two sheets have about the same thickness, and the cover is large enough to cover the lower sheet.
3. Fresh dough sticks when pressed, without water or egg.
   Dough dries in free sale as now, and dough that is too dry does not stick; the game says why.
   There is no step for wetting it: the player starts again with fresh dough.
4. Each click puts down one dollop of the same size.
   The player decides the spacing.
5. After covering, pressing around the filling with a finger pushes the air out and seals.
   A place that is not sealed can be pressed again until the piece is stamped.
6. Air left inside, or a stamp that cuts into the filling, opens the seam.
   That piece cannot be sold, and the game says why.
7. The stamps have toothed edges.
   The round one is 6 cm across; the square one is 5 cm on a side.
8. For mezzelune, stamp a disc out of one sheet with the round stamp, put filling on it, fold it in half, and press the edge.
9. Dough left over after stamping is thrown away.
   It is not kneaded again.
10. Weight and price count only the dough, as now, and filling costs nothing.
    At 0.8 mm, a 20 g bag holds about 5 ravioli or about 9 mezzelune.
11. Filled pasta does not share a bag with other pasta.
    A named product can be sold again only with the same form.

## Drying during the work

This section describes the current build, which this design does not change.
`_advance_free_drying()` in `scenes/play.gd` dries the dough on the bench in real time in free sale, except during a roller pass.
`SheetModel.fold()` does not bond two layers when either is below `BOND_MOISTURE` (0.7).
At `DRY_RATE`, fresh dough reaches that value after about 18 minutes on the bench, and after about 12 minutes at the edge of a sheet, where `EDGE_FACTOR` applies.

## Builder's calls

These are not confirmed.
The builder may change them and says so in the plan.

### Filling and joining

- **Dollop:** about 2 cm across, one size for all forms.
  In the middle of a piece it leaves about 2 cm of rim in the round one and 1.5 cm in the square one.
  It also fits in a folded 6 cm disc: against the fold, it leaves about 1 cm to the round edge.
- **About the same thickness:** within 20%, the existing size tolerance (`DIMENSION_TOLERANCE`), measured against the thicker sheet.
- **Where the sheets come from:** two cuts of one long sheet, or two lumps.
- **Moisture:** a place seals only when both layers there have at least `BOND_MOISTURE`, the limit that a fold uses.
  A place that sealed stays sealed when the dough dries later.
- **Refused cover:** a cover that is too small, or whose thickness differs too much, is not laid.
  The game says why, and the lower sheet and its filling stay as they are.
- **Mezzelune seal:** no stamp comes after the press, so an edge that is not sealed can be pressed again until the piece is in the bag.
  Until it is sealed, it cannot be sold.
- **Finished pieces:** a filled piece cannot be cut, pinched, or rolled again.

### Book

- Chapter 3 is on the next spread.
  It stays hidden until the stamps open, as chapter 2 does until the pinking wheel opens.
- The delivery that records the last chapter 2 form says in one line that the stamps are open.
- The names below and the ids become reserved product names.
  Products saved with such a name before stay valid, as for chapter 2.

| Form               | Book name       | Made with                                                  |
| ------------------ | --------------- | ---------------------------------------------------------- |
| `ravioli_tondi`    | 둥근 라비올리   | Two sheets, filling, and the round stamp                   |
| `ravioli_quadrati` | 네모난 라비올리 | Two sheets, filling, and the square stamp                  |
| `mezzelune`        | 메첼루네        | One disc from the round stamp, filling, and a fold in half |

The cook's notes follow the style of `PastaBook.NOTES` and have no numbers.
They are drafts; their wording is still to be confirmed.

| Form               | Note (draft)                                                                                                                                                  |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ravioli_tondi`    | 리코타와 시금치를 품은 둥근 면. 얇게 민 시트에 속을 띄엄띄엄 올리고 다른 시트로 덮는다. 속 둘레를 손가락으로 꼭꼭 눌러 공기를 뺀 뒤 둥근 스탬프로 찍는다.     |
| `ravioli_quadrati` | 리코타와 시금치를 품은 네모난 면. 얇게 민 시트에 속을 띄엄띄엄 올리고 다른 시트로 덮는다. 속 둘레를 손가락으로 꼭꼭 눌러 공기를 뺀 뒤 네모난 스탬프로 찍는다. |
| `mezzelune`        | ‘반달’이라는 뜻의 속을 채운 면. 얇게 민 시트를 둥근 스탬프로 찍어 내고 속을 올린다. 반으로 접은 뒤 가장자리를 손가락으로 꼭꼭 눌러 붙인다.                    |

### Sale

- A bag with two different filled forms is allowed for an anonymous sale.
  It is recognized as no form and cannot take a name.
- A toothed stamp edge does not trigger the customer line about the pinking wheel's wavy edge.
- The three recognition lines follow the current ones: "이건 둥근 라비올리군요? 딱 좋네요!", "이건 네모난 라비올리군요? 딱 좋네요!", and "이건 메첼루네군요? 딱 좋네요!".
- A named filled product keeps its form and the mean thickness of one dough layer.
  The stamp fixes the other dimensions.
  A reorder uses the existing 20% tolerance for the thickness.

### State and save

- The dough state stays owned by the simulation in `sim/`.
  It holds the two layers, the filling, the seal, and whether the seam is open.
  The presentation derives the bulge and the teeth from it.
- Today `SheetModel` holds one sheet and has no filling, seal, or second layer.
  The implementation plan decides the class.
- `SaleModel` refuses a folded or laminated sheet as `layers`, so a sound filled piece needs its own quality check.
- The sheet grid is too coarse for a round edge: a new lump has 5 mm cells.
  The plan decides how a stamped piece gets the weight of its real outline.
- The new forms and the new kind of named product need a `schema_version` above the current 5.
  The bench and unfinished pieces stay unsaved.

## Acceptance examples

A test or a play check can use these.
The examples assume kneaded, moist dough.
Where a result comes from a builder's call, it changes with that call.

| Case                                | Given                                                                                  | Expected                                                                                                                            |
| ----------------------------------- | -------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| A good round piece                  | Two 0.8 mm sheets, one dollop, pressed all around, round stamp centered on the dollop  | The piece is sound and weighs about 4.5 g. A bag of 5 can be sold, and its delivery records `ravioli_tondi`.                        |
| Air left inside                     | The same, but a part of the ring around the dollop is not pressed before the stamp     | The seam opens. The piece cannot be packed, and the game names the air as the reason.                                               |
| A missed place pressed again        | The same gap, pressed before the stamp                                                 | The piece is sound.                                                                                                                 |
| A sheet that is too dry             | The same two sheets, but the dough around the dollop is below `BOND_MOISTURE`          | Pressing does not seal it, and the game names the dry dough as the reason.                                                          |
| A stamp that cuts the filling       | A sealed dollop, round stamp with its center 2.5 cm from the center of the dollop      | The edge of the stamp crosses the filling and the seam opens. The piece cannot be packed, and the game names the cut as the reason. |
| A cover that is too small           | A lower sheet of 8 × 20 cm and a cover of 8 × 15 cm                                    | The cover is refused with a reason. The lower sheet and its filling do not change.                                                  |
| Sheets of different thickness       | Sheets of 0.8 mm and 0.6 mm (25% thinner)                                              | The cover is refused with a reason.                                                                                                 |
| Sheets of nearly the same thickness | Sheets of 0.6 mm and 0.5 mm (about 17% thinner)                                        | The cover is accepted.                                                                                                              |
| A mezzaluna                         | One disc from a 0.8 mm sheet, one dollop, folded in half, pressed along the round edge | The piece is sound and weighs about 2.3 g. A bag of 9 can be sold, and its delivery records `mezzelune`.                            |
| A bag with filled and other pasta   | A bag that holds a round ravioli, then a tagliatelle ribbon, or the other way around   | The second piece is refused with a reason. The bag does not change.                                                                 |
| A bag with two filled forms         | Round and square ravioli, 20 g or more, no name                                        | The bag can be sold. No form is recorded. With a name typed, the second form is refused.                                            |
| A reorder with the wrong form       | A reorder for a product made of round ravioli, and a sound square ravioli              | The piece is refused, and the reason names the form.                                                                                |

## Numbers and points to check in play

These numbers are computed from the code and the shapes of the stamps.
They are not decisions.

- **One lump is about 29.6 g.** It is a disc of 148 cells of 5 × 5 mm, 8 mm thick, at 1.00 g/cm³ (`COLUMNS`, `ROWS`, `CELL`, and `START_THICKNESS` in `scenes/workbench.gd`).
- **Dough weight at 0.8 mm:** round 4.5 g, square 4.0 g, mezzaluna 2.3 g.
- **Dial settings:** kneaded dough comes out about 2% thicker than the gap, so setting 6 (1.0 mm) gives a sheet that is too thick.
  Settings 7, 8, and 9 (0.8, 0.6, and 0.5 mm) can be used.
  Setting 9 is the thinnest, so the roller does not make a sheet clearly below the lower limit.
- **A bag of round ravioli normally takes two lumps.** Five pieces hold about 23 g of stamped dough, and the dough between the circles is waste.
  One lump makes about 370 cm² of sheet at 0.8 mm, or 185 cm² in two layers, which holds at most 4 round pieces.
  This follows from rule 10.
  Check in play that two lumps for one bag feels right.
- **One lump can fill a bag of square ravioli or mezzelune, but the width of the sheet decides it.** The sheet from a lump is 8 cm wide, and turning it can make it up to 15 cm wide, the length of the rollers.
  At 8 cm, one lump gives about 4 square pieces or 7 discs, which is less than a bag.
  At 12 cm, it gives about 6 square pieces or 10 discs, if the ends are straight.
  Check in play that this difference is easy to see.
- **Time before the dough dries.** A bag of round ravioli takes two lumps, so the first sheet waits while the second lump is rolled.
  Check that a player who does not hurry still finishes before the edges stop sticking.
- **Pressing.** Check that pressing around 5 to 9 dollops for one bag stays pleasant.

## Implementation order

Each part below can be reviewed and played on its own.

1. **Round ravioli on the bench.** The round stamp opens from the book; put filling, cover, press, and stamp.
   The stamped piece is sound, or its seam is open and the game says why.
   This part adds the dough state in `sim/` that the bench needs: two layers, dollops, the seal, the opened seam and its reason, and the dough weight, with headless tests.
   A filled piece cannot be packed yet.
2. **Sell round ravioli.** Pack sound pieces in an unnamed bag and sell them by dough weight.
   Filled pasta and other pasta do not share a bag from this part on.
3. **Square ravioli.** Add the square stamp.
4. **Mezzelune.** Stamp one sheet, fill, fold, and press the edge.
5. **Chapter 3.** The spread, illustrations, notes, reserved names, recognition lines, records, and the save version.
6. **Named filled products.** The name, the reorder, the returning customer, and their saved form and thickness.
   Until this part, a bag of filled pasta cannot take a name.

A part that changes what a save can hold raises `schema_version`.

## Names

- **Ravioli:** usually square, with circular and semi-circular ones also made ([Wikipedia, Ravioli](https://en.wikipedia.org/wiki/Ravioli)).
  A [Dissapore recipe](https://www.dissapore.com/ricette/ravioli-ricotta-spinaci/) folds one sheet over a ricotta and spinach filling and cuts squares of about 5 cm.
  A [Giallo Zafferano blog recipe](https://blog.giallozafferano.it/dulcisinforno/ravioli-ricotta-e-spinaci/) calls that filling a classic choice.
- **Mezzelune:** "half moons", a semi-circular stuffed pasta, also called Schlutzkrapfen ([Wikipedia, Mezzelune](https://en.wikipedia.org/wiki/Mezzelune)).
  A [South Tyrol recipe](https://www.altoadige-tirolo.com/ricette-tirolese/schlutzkrapfen/) cuts circles of dough, fills them, folds them, and presses the edge.
  That recipe uses 7 cm circles and wets the edge with water; the 6 cm stamp and the dry seal are choices of this game.
- **"Tondi" and "quadrati"** are plain Italian adjectives for round and square.
  No source was found that treats them as two separate pasta names.

## Out of scope

- Other fillings and their prices.
- Tortellini and other filled forms.
- Batch tools, such as a ravioli tray or a rolling cutter.
- Cooking.
- Kneading scraps again.
- A change to free-sale drying.
- The look of the workshop ([#51](https://github.com/AndrewDongminYoo/sfoglina/issues/51)).

## 2026-12-23 correction: three ways to make a piece, and no required pressing

The first play of part 1 (2026-12-22) showed three problems:

- The game made the round stamp the only right way, although cutting a grid is also a real way.
- A piece could not be finished without pressing before the stamp. The game did not make that clear, and it is not true of real dough.
- The work was hard to discover, and a finished piece could not be put in a bag.

This section replaces confirmed decisions 1 and 3, confirmed rules 5 to 7, the acceptance example "Air left inside", and the implementation order.
Everything else above still holds.

### Changed rules

1. **An edge that a tool cuts through both layers is joined.**
   This is true of the stamp, the knife, the pinking wheel, and the multi-wheel cutter.
   A finger press is not needed.
2. **Pressing pushes the air out.**
   Air left inside does not spoil a piece; the piece is only a little puffy.
3. **Two things open a seam:** a cut through the filling, and dough too dry to join.
   The game says which.
4. **Cover, then cut.** Put filling on a sheet, cover it, and cut between the dollops with any cutter.
5. **Cut, then cover.** Cut a sheet into a grid first, put filling on one piece, and cover it with a piece of the same size.
   No tool cuts this edge, so the player presses around the filling to join it.
6. **Stamp.** Stamp round pieces out of a covered sheet, as before.
7. **The book goes by the finished shape and not by the tool.**
   A round piece is 둥근 라비올리.
   A rectangular piece with sides of 3 to 6 cm is 네모난 라비올리.
   There is no square stamp.

### Builder's calls for the changed rules

These are not confirmed.

- **Outer edges:** the original edge of a covered sheet was not cut through both layers.
  It is open until the player presses around the filling or trims it.
- **Dry dough:** a cut joins an edge where both layers have at least `BOND_MOISTURE` along it.
  A place that a finger sealed stays sealed.
- **Overhang:** a cover may reach up to one cell (5 mm) over a neighboring piece, because pieces of a cut grid lie edge to edge.
- **A finished piece** has two layers, filling, a seam that is joined all around, no stamp hole, and no side longer than 10 cm.
- **Bag:** filled pasta and other pasta do not share a bag.
  A bag of filled pasta cannot take a name, and a reorder does not take filled pasta, until part 4 below.
- **Guidance:** while a filling tool is in hand or filled work is on the bench, the left column shows the next step for the current state.
  It names the choices and does not require one of them.

### Implementation order after the correction

1. **Round and square ravioli, from the filling to the sale.** The three ways above, the guidance, and an unnamed bag sold by dough weight.
   Selecting a piece shows its form, but a delivery does not record it yet.
2. **Mezzelune.** As in the original part 4.
3. **Chapter 3.** As in the original part 5, with the forms of rule 7.
4. **Named filled products.** As in the original part 6.
