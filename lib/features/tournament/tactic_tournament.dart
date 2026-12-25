import 'package:shared_models/shared_models.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/time_left.dart';
import '../captain/captain_question.dart';

/// 105 — HAFTALIK TAKTİK TURNUVASI. Haftayı, soruları, puanı ve sırayı sunucu
/// belirler; hafta bitene kadar doğru/yanlış bilgisi hiç gelmez.
class TournamentApi {
  final ApiClient api;
  TournamentApi(this.api);

  Future<TournamentState> state() async => TournamentState.fromJson(await api.get('/tournament'));
  Future<TournamentState> start() async => TournamentState.fromJson(await api.post('/tournament/start'));
  Future<TournamentState> answer({required String week, required int slot, required int card, required MatchTactic tactic}) async =>
      TournamentState.fromJson(
        await api.post('/tournament/answer', govde: {'week': week, 'slot': slot, 'card': card, 'tactic': tactic.code}),
      );
  Future<TournamentResult> result() async => TournamentResult.fromJson(await api.get('/tournament/result'));
}

int _int(Object? v) => (v as num).toInt();

class TournamentState {
  final bool open;

  /// Haftanın pazartesisi (yıl-ay-gün, Türkiye saati)
  final String week;
  final DateTime? serverTime;
  final DateTime? endsAt;
  final int total;
  final int answered;

  /// Geçen haftanın sıralaması var
  final bool hasResult;

  /// Oyuncu geçen hafta katıldı
  final bool playedLast;

  /// Sıradaki soru; hepsi yanıtlandıysa ya da yalnız durum istendiyse boş
  final CaptainQuestion? question;
  final int slot;

  /// Yanlış: bu soruya daha önce (başka cihazdan) farklı bir yanıt verilmiş
  final bool recorded;

  final ServerClock? clock;

  const TournamentState({
    this.clock,
    this.open = false,
    this.week = '',
    this.serverTime,
    this.endsAt,
    this.total = 10,
    this.answered = 0,
    this.hasResult = false,
    this.playedLast = false,
    this.question,
    this.slot = 0,
    this.recorded = true,
  });

  factory TournamentState.fromJson(Map<String, dynamic> j) {
    if (j['open'] != true) return const TournamentState();
    final q = j['question'];
    return TournamentState(
      clock: ServerClock(DateTime.parse(j['server_time'] as String)),
      open: true,
      week: j['week'] as String,
      serverTime: DateTime.parse(j['server_time'] as String),
      endsAt: DateTime.parse(j['ends_at'] as String),
      total: _int(j['total']),
      answered: _int(j['answered']),
      hasResult: j['has_result'] == true,
      playedLast: j['played_last'] == true,
      question: q is Map<String, dynamic> ? CaptainQuestion.fromJson(q) : null,
      slot: q is Map<String, dynamic> ? _int(q['slot']) : 0,
      recorded: j['recorded'] != false,
    );
  }

  bool get finished => answered >= total;

  /// Haftanın bitişine kalan süre, sunucu saatiyle
  Duration? get periodLeft => clock?.until(endsAt!);
  String get timeLeft => timeLeftText(periodLeft ?? Duration.zero);
}

class TournamentRow {
  final String id;
  final String username;
  final int place;
  final int score;
  final bool me;
  const TournamentRow({required this.id, required this.username, required this.place, required this.score, this.me = false});
}

class TournamentSolution {
  final int slot;
  final CaptainQuestion question;

  /// Oyuncunun yanıtı; soruyu yanıtlamadıysa boş
  final CaptainAnswer? mine;
  final CaptainAnswer best;
  const TournamentSolution({required this.slot, required this.question, this.mine, required this.best});
}

class TournamentResult {
  final int total;
  final int players;
  final int? myPlace;
  final int myScore;
  final List<TournamentRow> top;
  final List<TournamentSolution> solutions;
  const TournamentResult({this.total = 10, this.players = 0, this.myPlace, this.myScore = 0, this.top = const [], this.solutions = const []});

  factory TournamentResult.fromJson(Map<String, dynamic> j) {
    final me = j['me'] as Map<String, dynamic>?;
    List<Map<String, dynamic>> liste(String k) => (j[k] as List).cast<Map<String, dynamic>>();
    CaptainAnswer? yanit(Object? a) => a is Map<String, dynamic> ? CaptainAnswer.fromJson(a) : null;
    return TournamentResult(
      total: _int(j['total']),
      players: _int(j['players']),
      myPlace: me == null ? null : _int(me['place']),
      myScore: me == null ? 0 : _int(me['score']),
      top: [
        for (final r in liste('top'))
          TournamentRow(
            id: r['id'] as String,
            username: r['username'] as String,
            place: _int(r['place']),
            score: _int(r['score']),
            me: r['me'] == true,
          ),
      ],
      solutions: [
        for (final q in liste('questions'))
          TournamentSolution(slot: _int(q['slot']), question: CaptainQuestion.fromJson(q), mine: yanit(q['mine']), best: yanit(q['best'])!),
      ],
    );
  }
}
