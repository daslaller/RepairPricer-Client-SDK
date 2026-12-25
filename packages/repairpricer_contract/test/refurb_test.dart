import 'dart:convert';

import 'package:repairpricer_contract/repairpricer_contract.dart';
import 'package:test/test.dart';

final _now = DateTime.utc(2026, 12, 23, 12);
final _slot =
    RefurbSlotKey(modelId: 'iphone 13', storageGb: 128, grade: RefurbGrade.c);

RefurbOffer _offer(
  String id,
  int price, {
  String? source,
  bool vatIncluded = true,
  RefurbPriceBasis basis = RefurbPriceBasis.retail,
  ProductAvailability availability = ProductAvailability.inStock,
  String currency = 'SEK',
  int? shipping,
  int? quantity,
  bool approximate = false,
  Duration age = Duration.zero,
  RefurbSlotKey? slot,
}) =>
    RefurbOffer(
      offerId: id,
      sourceId: source ?? id,
      slot: slot ?? _slot,
      title: 'iPhone 13',
      priceMinor: price,
      currency: currency,
      vatIncluded: vatIncluded,
      priceBasis: basis,
      observedAt: _now.subtract(age),
      availability: availability,
      shippingMinor: shipping,
      quantity: quantity,
      approximate: approximate,
    );

RefurbSlotRanking _rank(
  List<RefurbOffer> offers, {
  WinnerStrategy strategy = WinnerStrategy.cheapest,
  int? Function(int, String)? convert,
}) =>
    rankRefurbOffers(offers,
        currency: 'SEK',
        vatRatePercent: 25,
        now: _now,
        strategy: strategy,
        convertMinor: convert);

List<String> _ids(RefurbSlotRanking r) =>
    [for (final o in r.offers) o.offer.offerId];

void main() {
  test('the cheapest wins and every loser is kept, in order', () {
    final r =
        _rank([_offer('b', 300000), _offer('a', 250000), _offer('c', 280000)]);
    expect(_ids(r), ['a', 'c', 'b']);
    expect(r.winner!.offer.offerId, 'a');
    expect([for (final o in r.losers) o.aboveWinnerMinor], [30000, 50000]);
  });

  test('a price without VAT is compared with VAT added', () {
    // 2,400 ex VAT is 3,000 incl: dearer than a shop's 2,899.
    final r = _rank([
      _offer('dcs', 240000, vatIncluded: false, basis: RefurbPriceBasis.trade),
      _offer('shop', 289900),
    ]);
    expect(r.winner!.offer.offerId, 'shop');
    expect(r.losers.single.costMinor, 300000);
  });

  test('shipping counts towards the cost', () {
    final r = _rank([_offer('a', 250000, shipping: 9900), _offer('b', 255000)]);
    expect(r.winner!.offer.offerId, 'b');
  });

  test('sold out, unknown stock and stale offers are shown but never win', () {
    final r = _rank([
      _offer('gone', 100000, availability: ProductAvailability.outOfStock),
      _offer('zero', 110000, quantity: 0),
      _offer('unknown', 120000, availability: ProductAvailability.unknown),
      _offer('old', 130000, age: const Duration(days: 4)),
      _offer('live', 250000),
    ]);
    expect(_ids(r), ['live', 'gone', 'zero', 'unknown', 'old']);
    expect([
      for (final o in r.losers) o.exclusion
    ], [
      RefurbExclusion.outOfStock,
      RefurbExclusion.outOfStock,
      RefurbExclusion.stockUnknown,
      RefurbExclusion.stale,
    ]);
    expect(r.offers[1].aboveWinnerMinor, -150000);
  });

  test('a slot with nothing in stock has no winner', () {
    final r = _rank(
        [_offer('a', 100000, availability: ProductAvailability.outOfStock)]);
    expect(r.winner, isNull);
    expect(r.offers.single.aboveWinnerMinor, isNull);
    expect(r.marketAverageMinor, isNull);
  });

  test('equal costs: trade before retail, then id, in any input order', () {
    final offers = [
      _offer('b-retail', 250000),
      _offer('c-retail', 250000),
      _offer('z-trade', 250000, basis: RefurbPriceBasis.trade),
    ];
    const want = ['z-trade', 'b-retail', 'c-retail'];
    expect(_ids(_rank(offers)), want);
    expect(_ids(_rank(offers.reversed.toList())), want);
  });

  test('an estimated price is shown but neither wins nor moves the average',
      () {
    final r = _rank([
      _offer('sum', 200000, approximate: true),
      _offer('read', 250000),
      _offer('other', 270000),
    ]);
    expect(r.winner!.offer.offerId, 'read');
    expect(r.offers.last.exclusion, RefurbExclusion.unconfirmed);
    expect(r.marketAverageMinor, 260000);
  });

  test('a foreign offer needs a rate to compete', () {
    final offers = [
      _offer('eu', 20000, currency: 'EUR'),
      _offer('se', 250000),
    ];
    final without = _rank(offers);
    expect(without.winner!.offer.offerId, 'se');
    expect(without.losers.single.exclusion, RefurbExclusion.noRate);
    expect(without.losers.single.costMinor, isNull);

    final withRate = _rank(offers, convert: (minor, from) => minor * 11);
    expect(withRate.winner!.offer.offerId, 'eu');
    expect(withRate.winner!.costMinor, 220000);
  });

  test('another strategy still puts its winner first', () {
    final r = _rank([_offer('a', 200000), _offer('b', 300000)],
        strategy: WinnerStrategy.mostExpensive);
    expect(_ids(r), ['b', 'a']);
    expect(r.losers.single.aboveWinnerMinor, -100000);
  });

  test('market average weighs sources, not colours', () {
    final r = _rank([
      _offer('a1', 200000, source: 'a'),
      _offer('a2', 210000, source: 'a'),
      _offer('a3', 220000, source: 'a'),
      _offer('b1', 300000, source: 'b'),
      _offer('c1', 10000,
          source: 'c', availability: ProductAvailability.outOfStock),
    ]);
    expect(r.marketAverageMinor, 250000);
    expect(
        _rank([_offer('a', 1), _offer('b', 2, source: 'a')]).marketAverageMinor,
        isNull);
  });

  test('offers from two slots, repeated ids and empty lists are refused', () {
    final other = RefurbSlotKey(
        modelId: 'iphone 13', storageGb: 256, grade: RefurbGrade.c);
    expect(() => _rank([]), throwsArgumentError);
    expect(() => _rank([_offer('a', 1), _offer('a', 2)]), throwsArgumentError);
    expect(() => _rank([_offer('a', 1), _offer('b', 1, slot: other)]),
        throwsArgumentError);
  });

  test('grades parse by key and never default', () {
    expect(RefurbGrade.parse(' b '), RefurbGrade.b);
    expect(RefurbGrade.parse('NEW'), RefurbGrade.brandNew);
    for (final bad in ['AA', '', 'Klass A', null, 1]) {
      expect(RefurbGrade.parse(bad), isNull, reason: '$bad');
    }
    expect(RefurbPriceBasis.parse('something'), RefurbPriceBasis.retail);
  });

  test('json round trip, and an unknown grade is skipped', () {
    final offer = RefurbOffer(
      offerId: 'dcs-1',
      sourceId: 'dcs',
      slot: _slot,
      title: 'Apple iPhone 13 6.1 128GB Midnat Grade B',
      priceMinor: 248680,
      currency: 'SEK',
      vatIncluded: false,
      priceBasis: RefurbPriceBasis.trade,
      observedAt: _now,
      sourceGrade: 'Grade B',
      availability: ProductAvailability.inStock,
      quantity: 4,
      shippingMinor: 4900,
      approximate: true,
      colour: 'black',
      colourLabel: 'Midnat',
      supplierSku: '1002937254',
      supplierName: 'DCS',
      productUrl: 'https://example.test/p',
      imageUrl: 'https://example.test/p.jpg',
    );
    final json = jsonDecode(jsonEncode(offer.toJson())) as Map<String, dynamic>;
    expect(RefurbOffer.tryFromJson(json)!.toJson(), offer.toJson());
    expect(RefurbOffer.tryFromJson({...json, 'grade': 'G'}), isNull);
    expect(RefurbOffer.tryFromJson({...json, 'colour': 'plaid'})!.colourLabel,
        isNull);
    for (final bad in ['javascript:alert(1)', 'http://example.test/p', '/p', 'https://a:b@example.test/', '']) {
      final read = RefurbOffer.tryFromJson({...json, 'productUrl': bad, 'imageUrl': bad})!;
      expect((read.productUrl, read.imageUrl), (null, null), reason: bad);
    }
  });

  test('a zero price is refused', () {
    expect(() => _offer('a', 0), throwsArgumentError);
  });
}
