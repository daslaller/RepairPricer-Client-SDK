## Unreleased

- `OfferView.imageUrl`, from `offer_projection.image_url`: the supplier's own
  picture of the part. `listOffersForSlot` returns every offer in a slot, the
  losing ones too, each with `supplierName`, `productUrl` and `imageUrl`.

Server prerequisite (RepairPricer): that column, a supplier sync and a pricing
pass. Until then `imageUrl` is null.

## 0.5.0

Refurb offers can be read. `ProductCatalogClient.refurb()` returns every offer,
losers included, with supplier name, product link and picture link;
`RefurbCatalog.rank()` sorts them into slots.

Server prerequisites (RepairPricer): the tables `refurb_offers` and
`refurb_sources`, the `refurb_sync` Function, and the `refurb` action in
`product_catalog_read`. Until then the call answers "Invalid catalog request".

## 0.4.0

Refurb slots and ranking, re-exported from contract 0.3.0. No server reads yet:
the platform does not publish refurb offers until its tables exist.

## 0.3.0

Colours on parts and models (contract 0.2.0).

- `OfferView.colour` / `colourLabel`, from `offer_projection.colour` /
  `colour_label`. This is what a subscriber matches sourcing rows on.
- `CatalogSlotView.offeredColours`, from `catalog_projection.offered_colours`:
  the colours a slot's offers come in, across suppliers.
- `RepairPricerDevice.colours`, from `device_projection.colours` +
  `colour_labels`: the colours a model is sold in.

Server prerequisites (RepairPricer): those columns, and the pricing pass that
fills them. Until then every colour reads as absent.

