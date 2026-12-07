# Returning customers and customer rotation: design

Status: approved by the user on 2026-12-07.
Scope: free-sale customers who come back for an earlier named product, how often they come, and which customer portrait stands at the counter.
This is the piece of work that the [pasta book design](2026-12-06-pasta-book-design.md#non-goals) left for later.

## Intent

The [product brief](../../PRODUCT.md#5-주문-판매-이름) says that in normal play a customer can ask again for a product they bought before.
Until now only the product just named was reordered, once, and the free-sale counter showed the same two faces for every customer.

## Decided by the user

1. **When.** When the next customer would bring a nameable bag and at least one named product exists, a returning customer comes instead with a probability of 0.3. The cycle after a named delivery does not change: one anonymous customer, then the buyer reorders the product just named. No roll happens while that reorder is pending.
2. **Which product.** The product whose last sale is the oldest. A product's last sale is its named delivery, its reorder, or its latest returning delivery. A name registered again counts as one product, with the latest registered measurements.
3. **Dialogue.** The returning customer says "오랜만이에요. 예전에 샀던 ‘일요일 리본’, 아직 만들어요?" (with the product's name) and "한 봉투 주세요." on a second line. The counter shows the product's measurements as for a reorder.
4. **Rotation.** The same customer should not keep coming.

## Rules

- A returning bag uses the reorder piece and bag rules against the requested product's reference, with the same 20% tolerance. It takes no name.
- Each named product records its buyer, the portrait of the customer who bought it.
- A reorder or a returning visit is made by that product's buyer.
- A new customer, nameable or anonymous, takes the next portrait in rotation and is never the customer just served. The anonymous customer is never the buyer of the pending reorder.
- When a returning product is chosen, a product whose buyer is the customer just served is skipped. If every product is skipped, a nameable bag comes.
- The first-play lasagna orders keep their portraits.
- No system notice predicts a return, as the product brief requires.

## Builder's calls

- `SaleModel.FreeSale` owns the portrait, the requested product, the sale order, and the roll, so the rules stay headless-testable. The counter only reads `FreeSale.customer`.
- The roll uses an injected `RandomNumberGenerator`. Without one no customer returns, so tests and scenes built in tests keep a fixed cycle. `scenes/play.tscn` sets `return_visits`, and the scene then gives the sale a randomized generator.
- `FreeSale.product` stays the latest product for the named-delivery reaction. `FreeSale.requested` is the product that the current reorder or returning bag asks for.
- Ties in the last sale go to the product registered first.

## Save

The save goes to `schema_version` 2.
The shop adds `customer`, `requested` (an index into `products`, or -1), and `sale_sequence`; each product adds `buyer` and `last_sold`.
A version 1 save still loads with the values the game showed then: every buyer is the first free-sale portrait, the anonymous customer has portrait 1, products sold in registration order, and a reorder asks for the latest product.
Loading does not rewrite the file; the next save writes version 2.
A saved returning bag that was not delivered comes back with the same customer and product.
A save made right after a delivery picks the next customer on load with the game's roll, as 다음 손님 would.
A version 2 save is refused when a reorder or returning bag has no requested product, when its customer is not the requested product's buyer, when a reorder does not ask for the latest product, when a return comes before a pending reorder, when the anonymous customer before a pending reorder is its buyer, or when a portrait, index, or sale order is out of range.

## Out of scope

- New portraits or art.
- A list of named products in the game.
- Changing the return probability with game progress.
