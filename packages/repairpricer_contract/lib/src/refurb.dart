/// Refurbished phones: the third category beside repair slots and products.
///
/// A refurb **slot** is one model in one storage size and one condition
/// ("iPhone 13, 128 GB, grade C"). Suppliers compete for it the way they do
/// for a repair slot, and the cheapest purchase wins. Unlike a repair slot,
/// the losing offers are part of the answer: [rankRefurbOffers] returns every
/// offer, in order, each with what it costs and why it did not win.
///
/// How a supplier's page or feed becomes a [RefurbOffer] is platform ingest
/// and is not part of this contract.
library;

import 'colour.dart';
import 'pricing_config.dart';
import 'product_catalog.dart';
import 'winner_selector.dart';

/// Condition on one shared scale, best first. Every grade is a working phone
/// with at least 80 % battery health.
///
/// Suppliers' own letters are not comparable (one shop's A is another's B), so
/// the platform translates each supplier's grade to this scale and keeps the
/// original beside it in [RefurbOffer.sourceGrade].
enum RefurbGrade {
  /// Unused, in its box.
  brandNew('new'),

  /// As new: no marks to be found. Battery at least 95 %.
  a('A'),

  /// No marks visible on screen, back or frame. Battery at least 90 %.
  b('B'),

  /// No scratches visible with the screen on, a few light marks on the frame.
  c('C'),

  /// A few clear scratches on the glass and clear marks on the frame.
  d('D'),

  /// Lightly worn glass and frame.
  e('E'),

  /// Worn: clear marks on frame, screen and back, fully working.
  f('F');

  const RefurbGrade(this.key);

  final String key;

  /// Null for anything unknown. Condition is what the customer pays for, so an
  /// unreadable one is never defaulted to a grade.
  static RefurbGrade? parse(Object? value) {
    if (value is! String) return null;
    final wanted = value.trim().toLowerCase();
    for (final grade in values) {
      if (grade.key.toLowerCase() == wanted) return grade;
    }
    return null;
  }
}

/// What kind of price a source quotes. Both are what the shop would pay for
/// the phone, so both compete; the difference is shown, because a consumer
/// price leaves less margin and usually comes with no trade terms.
enum RefurbPriceBasis {
  /// A wholesale price on the shop's (or the platform's) trade account.
  trade,

  /// The price any consumer pays in the source's own web shop.
  retail;

  /// Unknown reads as [retail], the claim that promises less.
  static RefurbPriceBasis parse(Object? value) =>
      value == trade.name ? trade : retail;
}

/// What makes two offers the same slot. Colour is deliberately not part of
/// it: colours compete with each other and the winner says which one it is.
class RefurbSlotKey {
  RefurbSlotKey({
    required this.modelId,
    required this.storageGb,
    required this.grade,
  }) {
    if (modelId.trim().isEmpty || modelId.contains('|')) {
      throw ArgumentError.value(modelId, 'modelId', 'Blank or contains "|"');
    }
    if (storageGb <= 0) {
      throw ArgumentError.value(storageGb, 'storageGb', 'Must be positive');
    }
  }

  final String modelId;
  final int storageGb;
  final RefurbGrade grade;

  /// Stable text form, `<modelId>|<storageGb>|<grade key>`.
  String get id => '$modelId|$storageGb|${grade.key}';

  @override
  bool operator ==(Object other) => other is RefurbSlotKey && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => id;
}

/// One supplier's offer for a slot. Includes purchase price and source, so it
/// MUST NOT be serialized into a public shop widget.
class RefurbOffer {
  RefurbOffer({
    required this.offerId,
    required this.sourceId,
    required this.slot,
    required this.title,
    required this.priceMinor,
    required this.currency,
    required this.vatIncluded,
    required this.priceBasis,
    required this.observedAt,
    this.sourceGrade,
    this.availability = ProductAvailability.unknown,
    this.quantity,
    this.shippingMinor,
    this.approximate = false,
    this.colour,
    this.colourLabel,
    this.supplierSku,
    this.supplierName,
    String? productUrl,
    String? imageUrl,
  })  : productUrl = _https(productUrl),
        imageUrl = _https(imageUrl) {
    if (offerId.trim().isEmpty || sourceId.trim().isEmpty) {
      throw ArgumentError('Offer and source IDs must not be blank');
    }
    validateProductCurrency(currency);
    validateProductAmount(priceMinor);
    if (priceMinor == 0) {
      throw ArgumentError('A free phone is a misread price, not an offer');
    }
    if (shippingMinor != null) validateProductAmount(shippingMinor!);
    if (quantity != null && quantity! < 0) {
      throw ArgumentError('Quantity cannot be negative');
    }
    if (colour != null) validateColourKey(colour!);
  }

  final String offerId;

  /// `dcs`, `inrego`, … stable, unlike [supplierName].
  final String sourceId;
  final RefurbSlotKey slot;

  /// The source's own name for the phone.
  final String title;
  final int priceMinor;
  final String currency;
  final bool vatIncluded;
  final RefurbPriceBasis priceBasis;
  final DateTime observedAt;

  /// The source's own grade, untranslated ("Klass A", "Mycket bra skick").
  final String? sourceGrade;
  final ProductAvailability availability;
  final int? quantity;

  /// Shipping to the shop on the same VAT basis as [priceMinor]. Null when
  /// the source does not say, which is counted as zero but not claimed as
  /// free.
  final int? shippingMinor;

  /// The price was worked out from the source's price differences rather than
  /// read off the phone's own page. Shown, but never a winner: such sums have
  /// been hundreds of kronor off, and the phone may not exist at all.
  final bool approximate;

  /// A key from [colourKeys], or null when unread.
  final String? colour;
  final String? colourLabel;
  final String? supplierSku;

  /// The source's name as shown to a person. Null in offers stored before it
  /// was; fall back to [sourceId].
  final String? supplierName;

  /// The phone's page at the source. HTTPS or null.
  final String? productUrl;

  /// A picture at the source: of the model in this colour, not of the very
  /// phone. HTTPS or null. It is the source's own file, so link to it or ask
  /// them before republishing it.
  final String? imageUrl;

  /// These become links in someone's browser, so nothing but HTTPS gets in.
  /// A bad one is dropped: it is no reason to lose the offer.
  static String? _https(String? value) {
    final uri = value == null ? null : Uri.tryParse(value);
    return uri != null && uri.isScheme('https') && uri.host.isNotEmpty && uri.userInfo.isEmpty
        ? value
        : null;
  }

  /// Purchase cost including shipping and VAT, in [currency].
  ///
  /// Including VAT is the fair basis between a wholesaler quoting without it
  /// and a shop selling second-hand goods under the margin scheme: in both
  /// cases VAT ends up being paid on sale price minus this figure.
  int costMinor({required double vatRatePercent}) {
    final net = priceMinor + (shippingMinor ?? 0);
    return vatIncluded ? net : (net * (1 + vatRatePercent / 100)).round();
  }

  /// Null when [json] has a slot this reader cannot place (a grade added
  /// later): a list reader skips it instead of failing the whole list.
  static RefurbOffer? tryFromJson(Map<String, dynamic> json) {
    final grade = RefurbGrade.parse(json['grade']);
    if (grade == null) return null;
    final colour = parseColourKey(json['colour']);
    return RefurbOffer(
      offerId: json['offerId'] as String,
      sourceId: json['sourceId'] as String,
      slot: RefurbSlotKey(
        modelId: json['modelId'] as String,
        storageGb: json['storageGb'] as int,
        grade: grade,
      ),
      title: json['title'] as String,
      priceMinor: json['priceMinor'] as int,
      currency: json['currency'] as String,
      vatIncluded: json['vatIncluded'] as bool,
      priceBasis: RefurbPriceBasis.parse(json['priceBasis']),
      observedAt: DateTime.parse(json['observedAt'] as String),
      sourceGrade: json['sourceGrade'] as String?,
      availability: ProductAvailability.parse(json['availability']),
      quantity: json['quantity'] as int?,
      shippingMinor: json['shippingMinor'] as int?,
      approximate: json['approximate'] as bool? ?? false,
      colour: colour,
      colourLabel: colour == null ? null : json['colourLabel'] as String?,
      supplierSku: json['supplierSku'] as String?,
      supplierName: json['supplierName'] as String?,
      productUrl: json['productUrl'] as String?,
      imageUrl: json['imageUrl'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'offerId': offerId,
        'sourceId': sourceId,
        'modelId': slot.modelId,
        'storageGb': slot.storageGb,
        'grade': slot.grade.key,
        'title': title,
        'priceMinor': priceMinor,
        'currency': currency,
        'vatIncluded': vatIncluded,
        'priceBasis': priceBasis.name,
        'observedAt': observedAt.toUtc().toIso8601String(),
        'availability': availability.name,
        if (sourceGrade != null) 'sourceGrade': sourceGrade,
        if (quantity != null) 'quantity': quantity,
        if (shippingMinor != null) 'shippingMinor': shippingMinor,
        if (approximate) 'approximate': true,
        if (colour != null) 'colour': colour,
        if (colour != null && colourLabel != null) 'colourLabel': colourLabel,
        if (supplierSku != null) 'supplierSku': supplierSku,
        if (supplierName != null) 'supplierName': supplierName,
        if (productUrl != null) 'productUrl': productUrl,
        if (imageUrl != null) 'imageUrl': imageUrl,
      };
}

/// Why an offer could not win, whatever it costs.
enum RefurbExclusion {
  outOfStock,
  stockUnknown,

  /// Last seen longer ago than the allowed age.
  stale,

  /// No usable exchange rate into the shop's currency.
  noRate,

  /// [RefurbOffer.approximate]: the price has not been read, only estimated.
  unconfirmed,
}

class RankedRefurbOffer {
  const RankedRefurbOffer({
    required this.offer,
    required this.costMinor,
    required this.isWinner,
    required this.aboveWinnerMinor,
    required this.exclusion,
  });

  final RefurbOffer offer;

  /// [RefurbOffer.costMinor] in the shop's currency. Null only for
  /// [RefurbExclusion.noRate].
  final int? costMinor;
  final bool isWinner;

  /// How much more than the winner this costs. Null without a winner or cost.
  /// Negative for an excluded offer that would have been cheaper.
  final int? aboveWinnerMinor;

  /// Null when the offer was allowed to compete.
  final RefurbExclusion? exclusion;
}

class RefurbSlotRanking {
  RefurbSlotRanking({
    required this.slot,
    required this.currency,
    required List<RankedRefurbOffer> offers,
    required this.marketAverageMinor,
  }) : offers = List.unmodifiable(offers);

  final RefurbSlotKey slot;
  final String currency;

  /// Every offer: the winner, then the other competitors by cost, then those
  /// that could not compete.
  final List<RankedRefurbOffer> offers;

  /// Mean of each competing source's cheapest cost. Null with fewer than two
  /// sources, where an average would only compare a price with itself.
  final int? marketAverageMinor;

  /// Null when nothing can be bought right now.
  RankedRefurbOffer? get winner =>
      offers.isNotEmpty && offers.first.isWinner ? offers.first : null;

  Iterable<RankedRefurbOffer> get losers => offers.where((o) => !o.isWinner);
}

/// Ranks every offer for one slot.
///
/// Unlike a repair slot, nothing sold out ever wins: a part can be ordered
/// later, but a specific second-hand phone that is gone is gone.
///
/// Equal costs are settled by trade price before consumer price, then offer ID,
/// so the winner never flips between two reads of the same data.
///
/// [convertMinor] turns an amount into [currency] and returns null when it has
/// no usable rate. It is only called for offers in another currency; without
/// it those offers are excluded rather than compared unconverted.
RefurbSlotRanking rankRefurbOffers(
  List<RefurbOffer> offers, {
  required String currency,
  required double vatRatePercent,
  required DateTime now,
  WinnerStrategy strategy = WinnerStrategy.cheapest,
  Duration maxAge = const Duration(days: 3),
  int? Function(int minor, String fromCurrency)? convertMinor,
}) {
  if (offers.isEmpty) throw ArgumentError('A slot needs at least one offer');
  final slot = offers.first.slot;
  if (offers.any((o) => o.slot != slot)) {
    throw ArgumentError('All offers must belong to the same slot');
  }
  if (offers.map((o) => o.offerId).toSet().length != offers.length) {
    throw ArgumentError('Offer IDs must be unique within a slot');
  }

  final rows = [
    for (final offer in offers)
      () {
        final own = offer.costMinor(vatRatePercent: vatRatePercent);
        final cost = offer.currency == currency
            ? own
            : convertMinor?.call(own, offer.currency);
        final exclusion = switch (offer.availability) {
          _ when cost == null => RefurbExclusion.noRate,
          ProductAvailability.outOfStock => RefurbExclusion.outOfStock,
          _ when offer.quantity == 0 => RefurbExclusion.outOfStock,
          _ when now.difference(offer.observedAt) > maxAge =>
            RefurbExclusion.stale,
          ProductAvailability.unknown => RefurbExclusion.stockUnknown,
          _ when offer.approximate => RefurbExclusion.unconfirmed,
          ProductAvailability.inStock => null,
        };
        return (offer: offer, cost: cost, exclusion: exclusion);
      }(),
  ]..sort((a, b) {
      int flag(bool x, bool y) => (x ? 1 : 0) - (y ? 1 : 0);
      final steps = [
        flag(a.exclusion != null, b.exclusion != null),
        flag(a.cost == null, b.cost == null),
        (a.cost ?? 0).compareTo(b.cost ?? 0),
        flag(a.offer.priceBasis == RefurbPriceBasis.retail,
            b.offer.priceBasis == RefurbPriceBasis.retail),
      ];
      return steps.firstWhere((s) => s != 0,
          orElse: () => a.offer.offerId.compareTo(b.offer.offerId));
    });

  final competing = rows.where((r) => r.exclusion == null).toList();
  // selectWinner keeps the first of equals, so the order above decides ties.
  final winnerId = selectWinner([
    for (final r in competing)
      WinnerCandidate(
          offerId: r.offer.offerId, stockPriceMinor: r.cost!, inStock: true),
  ], strategy)
      ?.offerId;
  final winnerCost = winnerId == null
      ? null
      : competing.firstWhere((r) => r.offer.offerId == winnerId).cost;

  // Already sorted by cost, so the first per source is its cheapest.
  final perSource = <String, int>{};
  for (final r in competing) {
    perSource.putIfAbsent(r.offer.sourceId, () => r.cost!);
  }

  final ranked = [
    for (final r in rows)
      RankedRefurbOffer(
        offer: r.offer,
        costMinor: r.cost,
        isWinner: r.offer.offerId == winnerId,
        aboveWinnerMinor:
            r.cost == null || winnerCost == null ? null : r.cost! - winnerCost,
        exclusion: r.exclusion,
      ),
  ];
  return RefurbSlotRanking(
    slot: slot,
    currency: currency,
    offers: [
      ...ranked.where((o) => o.isWinner),
      ...ranked.where((o) => !o.isWinner),
    ],
    marketAverageMinor: perSource.length < 2
        ? null
        : (perSource.values.reduce((a, b) => a + b) / perSource.length).round(),
  );
}
