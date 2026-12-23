import 'package:shared_models/shared_models.dart';

import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';

/// 100 — BRONZ KUPASI. Zamanı, bölümü, kartları ve sonucu sunucu belirler.
class CupApi {
  final ApiClient api;
  CupApi(this.api);

  Future<CupState> state() async => CupState.fromJson(await api.get('/cup'));

  /// Sıradaki bölümün maçını kurar; süren maç varsa onu döner.
  Future<MatchFindResult> start() async => MatchFindResult.fromJson(await api.post('/cup/start'));
}

class CupCard {
  final String slug;
  final String name;
  final CardPosition position;
  final CardTier tier;
  final int power;
  const CupCard(this.slug, this.name, this.position, this.tier, this.power);
  factory CupCard.fromJson(Map<String, dynamic> j) => CupCard(
    j['slug'] as String,
    j['name'] as String,
    CardPosition.fromCode(j['position'] as String),
    CardTier.fromCode(j['tier'] as String),
    (j['power'] as num).toInt(),
  );
}

class CupState {
  final bool open;

  /// Bronz Kupası rozeti kazanılmış (etkinlik kapalıyken de doğru)
  final bool badge;

  /// Şu an hafta sonu: yeni bölüm başlatılabilir
  final bool live;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final DateTime? serverTime;
  final int stageWon;
  final int stages;

  /// Yarım kalan kupa maçı
  final String? matchId;

  /// Sıradaki bölümün hazır kadrosu (iki tarafta aynı)
  final List<CupCard> cards;

  const CupState({
    this.open = false,
    this.badge = false,
    this.live = false,
    this.startsAt,
    this.endsAt,
    this.serverTime,
    this.stageWon = 0,
    this.stages = 3,
    this.matchId,
    this.cards = const [],
  });

  factory CupState.fromJson(Map<String, dynamic> j) {
    if (j['open'] != true) return CupState(badge: j['badge'] == true);
    return CupState(
      open: true,
      badge: j['badge'] == true,
      live: j['live'] == true,
      startsAt: DateTime.parse(j['starts_at'] as String),
      endsAt: DateTime.parse(j['ends_at'] as String),
      serverTime: DateTime.parse(j['server_time'] as String),
      stageWon: (j['stage_won'] as num).toInt(),
      stages: (j['stages'] as num).toInt(),
      matchId: j['match_id'] as String?,
      cards: [for (final c in (j['cards'] as List? ?? const []).cast<Map<String, dynamic>>()) CupCard.fromJson(c)],
    );
  }

  bool get completed => stageWon >= stages;

  /// Bitişe (etkinlik açıkken) ya da başlangıca kalan süre, sunucu saatiyle
  String get timeLeft {
    final left = (live ? endsAt! : startsAt!).difference(serverTime!);
    final hours = left.inHours;
    if (hours >= 24) return '{g} gün {s} saat'.trArgs({'g': hours ~/ 24, 's': hours % 24});
    if (hours >= 1) return '{s} saat {d} dakika'.trArgs({'s': hours, 'd': left.inMinutes % 60});
    return '{d} dakika'.trArgs({'d': left.inMinutes < 1 ? 1 : left.inMinutes});
  }
}
