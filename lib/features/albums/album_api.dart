import 'package:shared_models/shared_models.dart';

import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../social/social_api.dart';

/// 101 — KOLEKSİYON ALBÜMLERİ VE PROFİL VİTRİNİ. Setleri, ilerlemeyi ve
/// sahipliği sunucu belirler.
class AlbumApi {
  final ApiClient api;
  AlbumApi(this.api);

  /// [view]: albüm ekranı açıldı (sunucu yalnız bunu sayar)
  Future<AlbumState> state({bool view = false}) async =>
      AlbumState.fromJson(await api.get('/albums', sorgu: view ? const {'view': '1'} : null));

  /// Vitrini bütünüyle değiştirir; boş liste kaldırır.
  Future<AlbumState> saveShowcase(List<String> cardIds) async =>
      AlbumState.fromJson(await api.post('/albums/showcase', govde: {'cards': cardIds}));

  /// Vitrine konabilecek oyuncular: eldeki kartlar, her oyuncu bir kez
  Future<List<ShownCard>> owned() async {
    final j = await api.get('/game/inventory');
    final seen = <String>{};
    return [
      for (final c in (j['cards'] as List).cast<Map<String, dynamic>>())
        if (seen.add(c['card_id'].toString())) ShownCard.fromJson(c),
    ];
  }
}

class AlbumCard {
  final ShownCard card;

  /// Oyuncu en az bir kez alındı (kart sonradan elden çıkmış olabilir)
  final bool collected;
  const AlbumCard(this.card, this.collected);
}

class AlbumSet {
  final CardPosition position;
  final int done;
  final int total;
  final List<AlbumCard> cards;
  const AlbumSet(this.position, this.done, this.total, this.cards);

  bool get completed => total > 0 && done >= total;

  /// Eksik oyuncusu olan kart sınıfları ve sayıları
  Map<CardTier, int> get missing {
    final m = <CardTier, int>{};
    for (final c in cards) {
      if (!c.collected) m[c.card.tier] = (m[c.card.tier] ?? 0) + 1;
    }
    return m;
  }

  factory AlbumSet.fromJson(Map<String, dynamic> j) => AlbumSet(
    CardPosition.fromCode(j['position'] as String),
    (j['done'] as num).toInt(),
    (j['total'] as num).toInt(),
    [
      for (final c in (j['cards'] as List).cast<Map<String, dynamic>>())
        AlbumCard(ShownCard.fromJson(c), c['collected'] == true),
    ],
  );
}

/// Bir kart sınıfının şu an çıkabildiği yerler
class AlbumSource {
  final List<String> chests;
  final List<String> packs;
  final bool sbc;
  const AlbumSource({this.chests = const [], this.packs = const [], this.sbc = false});

  factory AlbumSource.fromJson(Map<String, dynamic> j) => AlbumSource(
    chests: (j['chests'] as List? ?? const []).cast<String>(),
    packs: (j['packs'] as List? ?? const []).cast<String>(),
    sbc: j['sbc'] == true,
  );

  /// "Bronz, Gümüş sandık · Standart Paket · Kadro görevleri"
  String get text => [
    if (chests.isNotEmpty) '{list} sandık'.trArgs({'list': chests.map(_chest).join(', ')}),
    ...packs.map((p) => p.tr),
    if (sbc) 'Kadro görevleri'.tr,
  ].join(' · ');

  static String _chest(String t) => switch (t) {
    'bronze' => 'Bronz'.tr,
    'silver' => 'Gümüş'.tr,
    'gold' => 'Altın'.tr,
    'legend' => 'Efsane'.tr,
    _ => t,
  };
}

class AlbumState {
  final bool open;
  final List<AlbumSet> sets;
  final Map<CardTier, AlbumSource> sources;
  final List<ShownCard> showcase;
  const AlbumState({this.open = false, this.sets = const [], this.sources = const {}, this.showcase = const []});

  int get done => sets.fold(0, (n, s) => n + s.done);
  int get total => sets.fold(0, (n, s) => n + s.total);

  factory AlbumState.fromJson(Map<String, dynamic> j) {
    if (j['open'] != true) return const AlbumState();
    return AlbumState(
      open: true,
      sets: [for (final s in (j['sets'] as List).cast<Map<String, dynamic>>()) AlbumSet.fromJson(s)],
      sources: {
        for (final e in (j['sources'] as Map<String, dynamic>? ?? const {}).entries)
          CardTier.fromCode(e.key): AlbumSource.fromJson(e.value as Map<String, dynamic>),
      },
      showcase: [for (final c in (j['showcase'] as List? ?? const []).cast<Map<String, dynamic>>()) ShownCard.fromJson(c)],
    );
  }
}
