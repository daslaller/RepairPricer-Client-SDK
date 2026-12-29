import 'package:repairpricer_contract/repairpricer_contract.dart';

/// How one refurb source's last nightly run went.
class RefurbSourceStatus {
  const RefurbSourceStatus({
    required this.sourceId,
    required this.failed,
    this.supplierName,
    this.readAt,
  });

  final String sourceId;
  final String? supplierName;

  /// Its last run could not be read. The offers served are from [readAt].
  final bool failed;
  final DateTime? readAt;
}

/// Every refurbished phone on offer, the ones that lose their slot included.
/// Each offer names its supplier and, where the supplier has them, links to its
/// page and picture.
///
/// These are purchase prices: for the shop's own systems, never for its
/// customers.
class RefurbCatalog {
  RefurbCatalog({
    required List<RefurbOffer> offers,
    Map<String, String> modelNames = const {},
    Map<String, String> deviceUids = const {},
    List<RefurbSourceStatus> sources = const [],
  })  : offers = List.unmodifiable(offers),
        modelNames = Map.unmodifiable(modelNames),
        deviceUids = Map.unmodifiable(deviceUids),
        sources = List.unmodifiable(sources);

  /// An offer in a grade this version does not know is left out.
  factory RefurbCatalog.fromJson(Map<String, dynamic> json) {
    final models = (json['models'] as Map? ?? const {}).cast<String, Map<dynamic, dynamic>>();
    return RefurbCatalog(
      offers: [
        for (final o in json['offers'] as List? ?? const [])
          RefurbOffer.tryFromJson(Map<String, dynamic>.from(o as Map)),
      ].nonNulls.toList(),
      modelNames: {
        for (final e in models.entries)
          if (e.value['name'] is String) e.key: e.value['name'] as String,
      },
      deviceUids: {
        for (final e in models.entries)
          if (e.value['deviceUid'] is String) e.key: e.value['deviceUid'] as String,
      },
      sources: [
        for (final s in (json['sources'] as List? ?? const []).cast<Map<dynamic, dynamic>>())
          RefurbSourceStatus(
            sourceId: s['sourceId'] as String,
            supplierName: s['supplierName'] as String?,
            failed: s['failed'] == true,
            readAt: DateTime.tryParse('${s['readAt']}'),
          ),
      ],
    );
  }

  final List<RefurbOffer> offers;

  /// Display name per [RefurbSlotKey.modelId].
  final Map<String, String> modelNames;

  /// The repair catalogue's device per model ID, where it has one.
  final Map<String, String> deviceUids;
  final List<RefurbSourceStatus> sources;

  /// Every slot with its winner and its losers. Arguments as in
  /// [rankRefurbOffers].
  List<RefurbSlotRanking> rank({
    required String currency,
    required double vatRatePercent,
    required DateTime now,
    WinnerStrategy strategy = WinnerStrategy.cheapest,
    int? Function(int minor, String fromCurrency)? convertMinor,
  }) {
    final slots = <String, List<RefurbOffer>>{};
    for (final o in offers) {
      (slots[o.slot.id] ??= []).add(o);
    }
    return [
      for (final group in slots.values)
        rankRefurbOffers(
          group,
          currency: currency,
          vatRatePercent: vatRatePercent,
          now: now,
          strategy: strategy,
          convertMinor: convertMinor,
        ),
    ];
  }
}
