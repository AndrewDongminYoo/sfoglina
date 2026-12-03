# Named products and the first reorder

[Issue #11](https://github.com/AndrewDongminYoo/sfoglina/issues/11) defines the rules that [product registration](https://github.com/AndrewDongminYoo/sfoglina/issues/12) and [customer reorders](https://github.com/AndrewDongminYoo/sfoglina/issues/13) will implement.
The first play session should let the player cut a recognizable batch, name it, and hear the buyer later ask for it again.

## Filling the first named bag

Each piece must pass the existing quality check and occupy at least **5 cm²** before it can go into a named bag.
Measure the area covered by the dough, including its edges, by multiplying the number of occupied cells by the area of one cell.
For prototype measurements, use the shorter and longer sides of the occupied bounds and the fraction of those bounds covered by dough.
The covered fraction provides a simple outline check for the shapes that the current hand-cutting tools produce.
Calculate mean thickness over occupied cells.

The first eligible piece qualifies on its own and provides the reference for that bag.
For each additional piece, compare width, length, and mean thickness with the reference piece, using an inclusive tolerance of 20% in either direction on each measurement.
The covered fraction must be within 10 percentage points of the reference.
Piece orientation on the bench has no effect on the measurements.
The 20% and 10-point tolerances are starting values for the prototype and should be checked in first-play testing.
Keep a refused piece available on the bench and give the player the reason before transferring it.
Sum only the pieces admitted to the bag when applying the existing minimum bag weight.

Anonymous sales use the existing quality and bag weight checks.
They can combine sound offcuts of different shapes.
The named-bag rules work with the shapes the player cuts, including cuts that have no recognized pasta name.

## Naming and registration

Trim surrounding whitespace and use the remaining text as the product name.
Treat a blank name as an anonymous sale and use the anonymous bag rules for it.
Create the first-play product record when the customer actually receives the qualifying named bag.
Keep one named product for the current play session and clear the record on a full restart.
Store the name with the reference piece's width, length, mean thickness, and covered fraction.
Keep this record in the shop's product history, separate from the encyclopedia of real pasta shapes.

## Returning customer

After the first named sale, let the player finish one intervening anonymous sale.
The next customer is the original buyer, who asks for one bag using the exact saved product name in dialogue.
That request is the first indication that the buyer will return.
Show the saved width, length, thickness, and how fully the original cut filled its outline bounds when the order arrives so the player can make the product again.
Keep the workbench as it is when the customer changes.
Use the original reference and the same piece and bag rules to judge the reorder.
Only this first-play event is scheduled.
The general frequency of return visits is a separate product decision.

## Acceptance examples

- A 5 mm × 100 mm rectangular ribbon meets the minimum area at either 0.6 or 1.2 mm thick. A 5 mm × 95 mm ribbon falls below it. A rounded piece that occupies 4.75 cm² inside a 6 cm² bounding rectangle also falls below it.
- With a 10 mm × 200 mm rectangular ribbon at 0.8 mm thick as the reference, an 11 mm × 190 mm rectangular ribbon at 0.85 mm fits. A 10 mm × 90 mm ribbon meets the area threshold but misses the length tolerance.
- A piece with the same dimensions and thickness as the reference but 85% coverage misses the outline tolerance. Good offcuts that miss the named bag criteria can still contribute to an anonymous bag.
- A 12 mm width and 90% coverage meet their inclusive limits against the same reference. A refused addition leaves the qualifying weight unchanged, and a bag that weighs less than the minimum cannot be delivered.
- After anonymous sales only, the player has no named product record. The first named delivery records the name, an intervening anonymous sale brings the buyer back, and completing that reorder spends the first-play return event.
- The buyer accepts the same qualifying cuts whether they were made for the reorder or were already on the bench.
