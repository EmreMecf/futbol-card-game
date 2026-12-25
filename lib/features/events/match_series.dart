import 'package:shared_models/shared_models.dart';

import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/time_left.dart';
import '../cup/weekend_cup.dart' show CupCard;
import 'daily_match.dart' show DailyMode, RewardStatus;

/// 107 — HAFTALIK MAÇ SERİSİ. Haftayı, sıradaki maçı, kartları, puanı ve
/// sırayı sunucu belirler.
class MatchSeriesApi {
  final ApiClient api;
  MatchSeriesApi(this.api);

  Future<MatchSeriesState> state() async => MatchSeriesState.fromJson(await api.get('/match-series'));

  /// Sıradaki maçı kurar; süren maç varsa onu döner.
  Future<MatchFindResult> start() async => MatchFindResult.fromJson(await api.post('/match-series/start'));

  Future<SeriesRanking> ranking({bool last = false}) async =>
      SeriesRanking.fromJson(await api.get('/match-series/ranking${last ? '?last=1' : ''}'));
}

/// Serinin bir maçı. [points] null ve [played] ise maç sürüyor.
typedef SeriesMatch = ({int slot, DailyMode? mode, bool played, int? points});

class MatchSeriesState {
  final bool open;
  final DateTime? serverTime;
  final DateTime? endsAt;
  final List<SeriesMatch> matches;

  /// On maçı da oynayana haftada bir kez verilen altın
  final int rewardCoins;
  final RewardStatus rewardStatus;

  /// Yarım kalan seri maçı
  final String? matchId;

  /// Sıradaki maçın hazır kadrosu; hafta tamamlandıysa boş
  final List<CupCard> cards;

  final ServerClock? clock;

  const MatchSeriesState({
    this.clock,
    this.open = false,
    this.serverTime,
    this.endsAt,
    this.matches = const [],
    this.rewardCoins = 0,
    this.rewardStatus = RewardStatus.open,
    this.matchId,
    this.cards = const [],
  });

  factory MatchSeriesState.fromJson(Map<String, dynamic> j) {
    if (j['open'] != true) return const MatchSeriesState();
    return MatchSeriesState(
      clock: ServerClock(DateTime.parse(j['server_time'] as String)),
      open: true,
      serverTime: DateTime.parse(j['server_time'] as String),
      endsAt: DateTime.parse(j['ends_at'] as String),
      matches: [
        for (final m in (j['matches'] as List).cast<Map<String, dynamic>>())
          (
            slot: (m['slot'] as num).toInt(),
            mode: DailyMode.of(m['mode'] as String?),
            played: m['played'] == true,
            points: (m['points'] as num?)?.toInt(),
          ),
      ],
      rewardCoins: (j['reward_coins'] as num?)?.toInt() ?? 0,
      rewardStatus: RewardStatus.of(
        j['reward_status'],
        earned: j['match_id'] == null && (j['matches'] as List).every((m) => (m as Map)['played'] == true),
      ),
      matchId: j['match_id'] as String?,
      cards: [for (final c in (j['cards'] as List? ?? const []).cast<Map<String, dynamic>>()) CupCard.fromJson(c)],
    );
  }

  int get total => matches.length;
  int get played => matches.where((m) => m.played).length;
  int get score => matches.fold(0, (t, m) => t + (m.points ?? 0));

  /// Sıradaki maç; on maç da oynandıysa null
  SeriesMatch? get next => matches.where((m) => !m.played).firstOrNull;
  bool get completed => next == null && matchId == null;

  Duration? get periodLeft => clock?.until(endsAt!);
  String get timeLeft => timeLeftText(periodLeft ?? Duration.zero);

  /// Afişte gösterilen en güçlü üç kart
  List<CupCard> get topCards => ([...cards]..sort((a, b) => b.power.compareTo(a.power))).take(3).toList();

  /// Ana sayfa ve mod listesindeki satır
  String get line => matchId != null
      ? 'Yarım kalan maçın var'.tr
      : completed
      ? 'Haftayı {p} puanla bitirdin'.trArgs({'p': score})
      : 'Sıradaki: {m} · {p} puanın var'.trArgs({'m': next!.mode?.title ?? 'MAÇ'.tr, 'p': score});
}

typedef SeriesRow = ({String id, String username, int place, int score, int played, bool me});

class SeriesRanking {
  final int players;
  final int? myPlace;
  final int myScore;
  final int myPlayed;
  final List<SeriesRow> top;
  const SeriesRanking({this.players = 0, this.myPlace, this.myScore = 0, this.myPlayed = 0, this.top = const []});

  factory SeriesRanking.fromJson(Map<String, dynamic> j) {
    final me = j['me'] as Map<String, dynamic>?;
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    return SeriesRanking(
      players: n(j['players']),
      myPlace: (me?['place'] as num?)?.toInt(),
      myScore: n(me?['score']),
      myPlayed: n(me?['played']),
      top: [
        for (final r in (j['top'] as List).cast<Map<String, dynamic>>())
          (
            id: r['id'] as String,
            username: r['username'] as String,
            place: n(r['place']),
            score: n(r['score']),
            played: n(r['played']),
            me: r['me'] == true,
          ),
      ],
    );
  }
}
