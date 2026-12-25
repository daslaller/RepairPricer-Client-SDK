## 0.4.0

`RefurbOffer` says who sells the phone and where: `supplierName`, `productUrl`
and `imageUrl`, the names `OfferView` uses. Links are HTTPS or null.

- Breaking for `RefurbOffer` only, which no tag has shipped: `url` is now
  `productUrl`.

## 0.3.0

Refurbished phones, the third category beside repair slots and products.
Additive only: nothing existing changes and `catalogSnapshotVersion` stays.

- `RefurbGrade` (new, A to F), `RefurbPriceBasis`, `RefurbSlotKey` and
  `RefurbOffer`. A slot is model + storage + grade; colour is not part of it.
- `rankRefurbOffers`: the cheapest purchase wins, and every losing offer is
  returned with its cost, its distance to the winner and, when it could not
  compete, the reason (sold out, stale, no exchange rate, price only
  estimated).

## 0.2.0

Colours on parts and models. Additive only: no `catalogSnapshotVersion`
bump, and an older reader ignores every new field.

- `colourKeys`, `parseColourKey`, `parseColourKeys`, `ModelColour`: the shared
  colour vocabulary. A key is only ever added, never renamed; a reader drops
  keys it does not know. Lists parse from an Appwrite string array or the
  same list JSON-encoded in a text column.
- `ProductCatalogEntry` and `ShopProduct`: optional `colour` / `colourLabel`,
  omitted from JSON when absent, so existing records serialize unchanged.
- Snapshot columns: `colours`, `colour_labels` (devices), `offered_colours`
  (slots).

An absent colour means unplaced, never colourless: the platform leaves it
empty whenever it cannot read one with certainty.

