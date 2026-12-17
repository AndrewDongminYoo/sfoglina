# Cutting tools and the second book chapter: design

Status: decisions confirmed by the user on 2026-12-12.
Scope: book chapters that unlock tools, a multi-wheel cutter, a pinking wheel, and three new forms: farfalle, lasagne ricce, and reginette.
This is the first part of the next milestone. Filled pasta (ravioli) and the look of the workshop are separate pieces of work that come after it.

## Intent

The user wants more ways to cut the sheet, as cooks do in a real pasta workshop.
In a real workshop, long ribbons are not cut one at a time with a knife: a multi-wheel cutter with adjustable spacing cuts many at once.
A fluted pastry wheel (pinking wheel) cuts a wavy edge. It makes forms that a straight knife cannot make, such as farfalle and wavy-edged ribbons.
New tools come as a reward for filling the recipe book, not as a purchase.

## Decided by the user

1. **Tools open from the book.** Each time the player fills one group of book entries, a new tool opens.
2. **Unlock order.**

   | Group that the player fills                                                                   | Tool that opens                                            |
   | --------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
   | The cut forms: lasagna, tagliatelle, pappardelle                                              | Multi-wheel cutter                                         |
   | All five basic forms: the cut forms plus spaghetti and linguine (after the extruder purchase) | Pinking wheel                                              |
   | The second chapter: farfalle, lasagne ricce, reginette                                        | Ravioli stamps (the next piece of work; out of scope here) |

   The extruder purchase for `1500` does not change.

3. **The wavy edge is real.** A pinking-wheel cut makes a zigzag edge that the screen shows as cut, not only a line of dialogue.
4. **Customers react to wavy edges.** They say the pasta looks unusual and pretty, that sauce will soak in well, and that it looks tasty. That is enough; no price or quality rule changes for a wavy edge.
5. **Real Italian names, no made-up names.** Do not call a form "pinking lasagna". The second chapter has these forms:

   | Form            | Book name   | Recognized when                                                                           |
   | --------------- | ----------- | ----------------------------------------------------------------------------------------- |
   | `farfalle`      | 파르팔레    | A small rectangle, both short edges wavy, both long edges straight, pinched in the middle |
   | `lasagne_ricce` | 라자녜 리체 | A lasagna-size sheet with both long edges wavy                                            |
   | `reginette`     | 레지네테    | A tagliatelle-width ribbon with both long edges wavy                                      |

   An edge that the pinking wheel did not cut stays straight. For lasagne ricce and reginette, straight short edges are accepted.
   Names checked against sources: lasagne ricce (also doppio festone) and reginette (also mafaldine) are names in use for wavy-edged sheets and ribbons. No source names a pappardelle-width ribbon with wavy edges, so that is not a form; the user chose reginette in its place.

6. **Farfalle are made by hand, one at a time.** Cut a rectangle: the long edges straight, the short edges wavy. Then press the middle of the long edges together with a finger so that it pleats and sticks. The pinch must feel like pressing dough with a finger until the pleats form. Do not add a way to pinch many pieces at once: the effort is part of this form.
7. **A wavy edge never blocks a basic form.** A piece that is not one of the second-chapter forms is recognized by its size as now, whatever its edges. A pappardelle-width ribbon with two wavy long edges is `pappardelle`. A lasagna, tagliatelle, or pappardelle with only wavy short edges is that basic form. The wavy edge adds only the customer reaction.
8. **A farfalle bag needs 10 g.** A bag that holds only farfalle is complete at 10 g, not at the usual 20 g, so that one bag takes about 10 to 17 pinches. The price stays proportional to weight from the current rule.
9. **Tool rules.**
   1. The pinking wheel cuts across and along the sheet.
   2. A farfalle rectangle is 40 to 50 mm on the long side and 20 to 25 mm on the short side.
   3. If free-sale drying is turned on later, a piece too dry to fold cannot be pinched.
   4. The multi-wheel cutter cuts only along the sheet.

## Rules

### Book

- The book has two chapters. Chapter 1 is the current five forms in the current order. Chapter 2 is `farfalle`, `lasagne_ricce`, `reginette`.
- A form is recorded when a customer recognizes it at delivery, as now.
- Tools are derived from the recorded forms. A save that already records the three cut forms opens the multi-wheel cutter on load.
- The book shows chapter 2 only after the pinking wheel opens. Before that, the book shows no hint of chapter 2. (Builder's call; see below.)
- The book names of the new forms are reserved product names, as the current book names are.

### Tools

- Tools are used only in free sale. The first-play orders do not change.
- **Knife:** as now.
- **Multi-wheel cutter:** cuts several parallel lines along the sheet in one drag. The player sets the spacing before the cut. Each line follows the rules of a knife cut along the sheet. The wheels are straight, so the cutter never makes a wavy edge.
- **Pinking wheel:** cuts like the knife, across or along the sheet, and leaves a wavy edge on both sides of the cut.
- Each side of a piece records whether it is wavy. The original sheet edge and a straight cut are the same kind: straight. (Builder's call: three kinds would make the outer ribbons of a multi-wheel cut fail every reorder.)

### Recognition

- Recognition uses the current size and thickness rules for the matching basic form, plus the edge and pinch rules in the table above.
- A lasagna-size sheet with only one wavy long edge is recognized as `lasagna`, not as `lasagne_ricce`. A tagliatelle-width ribbon with one wavy long edge is `tagliatelle`. Other edge combinations follow decision 7.
- A pinched piece that does not meet the farfalle rules is not recognized as any form.
- An unpinched farfalle rectangle is not recognized as any form.

### Named products and reorders

- The edge kind of each side and the pinch are part of a named product's reference. A reorder or a returning bag refuses a piece whose edges or pinch differ from the reference, with a reason that names the difference.
- The same 20% size tolerance applies.
- Edges are compared as long sides and short sides, not by direction, as the current piece profile compares sizes.
- Older named products keep their saved edges and default to no pinch.
  Versions before edge storage default to straight edges.
- A nameable bag whose pieces differ from the first piece in edges or pinch cannot take a name, as for a size difference now. (Builder's call.)
- A pinched piece cannot be cut again. (Builder's call.)

### Customer dialogue

- A delivery that contains a wavy edge adds one reaction line about the edge.
- Recognition lines for the three new forms follow the current recognition lines.

## Builder's calls

These are not decided by the user. The builder may change them and says so in the plan.

- **Farfalle thickness:** the ribbon limit (`RIBBON_THICKNESS_LIMIT`).
- **Pinch condition.** In free sale, each piece can be pinched once while its mean moisture is at or above the existing brittleness threshold.
  A completed pinch is permanent.
- **Pinch input:** a press and hold on the selected piece, with the pleats forming while the press lasts; releasing early leaves no pinch.
- **Multi-wheel cutter:** five wheels; spacing from one cell to eight cells (5 to 40 mm), in steps of one cell; the cuts snap to cell boundaries as a knife cut along does.
- **Pinking wheel:** one wheel. A wavy edge removes no dough volume; the zigzag is drawn on the edge cells.
- **Edge data:** `SheetModel` owns the edge kinds and the pinch, as it owns all dough state. Pieces made by a cut copy the edge kinds of the sides they keep.
- **Book layout:** chapter 2 on the next spread of the same hardcover book, reached by turning the page. New illustrations and silhouettes in the existing style for the three forms.
- **Unlock notice:** one line at delivery when a group is filled, in the style of the current discovery line, and the new tool appears on the bench.
- **Save:** recorded forms are saved as now. The book list grows, so a save from this build does not load in an older build; raise `schema_version` so the older build keeps it aside as a newer save.

## Out of scope

- Ravioli, filling, and ravioli stamps.
- The look of the workshop.
- A double pinking wheel and the grooved rolling cutter.
- Other pinched or folded forms.
- Saving the workbench, cut pieces, or pinch state.
