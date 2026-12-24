import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 105 — HAFTALIK TAKTİK TURNUVASI
///
/// Haftayı, soruları ve sonucu veritabanı belirler. Hafta bitene kadar hiçbir
/// uç doğru/yanlış, puan ya da çözüm döndürmez.
///
///   GET  `/api/tournament`         durum (hiçbir şey yazmaz)
///   POST `/api/tournament/start`   haftanın sıradaki sorusu
///   POST `/api/tournament/answer`  `{week, slot, card, tactic}`; ilk yanıt geçerlidir
///   GET  `/api/tournament/result`  biten haftanın sıralaması ve çözümleri
///
/// Hata kodları: tournament_closed, tournament_ended, tournament_wrong_slot,
/// tournament_invalid_move
Router tournamentRoutes(Database db) {
  final router = Router();

  Future<Response> run(String sql, Map<String, Object?> params) =>
      withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(sql, params: params))));

  router.get('/', (Request r) => run('select tactic_tournament_state(@u::uuid)', {'u': requireUserId(r)}));
  router.get('/result', (Request r) => run('select tactic_tournament_result(@u::uuid)', {'u': requireUserId(r)}));
  router.post('/start', (Request r) => run('select tactic_tournament_start(@u::uuid)', {'u': requireUserId(r)}));
  router.post('/answer', (Request r) async {
    final userId = requireUserId(r);
    final body = await readJsonBody(r);
    if (!validTournamentAnswer(body)) {
      throw const ApiException('Geçersiz yanıt.', status: 400, code: 'tournament_invalid_move');
    }
    return run('select tactic_tournament_answer(@u::uuid, @w::date, @s::int, @c::int, @t)', {
      'u': userId,
      'w': body['week'],
      's': body['slot'],
      'c': body['card'],
      't': body['tactic'],
    });
  });

  return router;
}

/// Hatalı istek veritabanına ulaşmadan reddedilir.
bool validTournamentAnswer(Map<String, dynamic> b) {
  final week = b['week'];
  final slot = b['slot'];
  final card = b['card'];
  final tactic = b['tactic'];
  return week is String &&
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(week) &&
      DateTime.tryParse(week)?.toIso8601String().startsWith(week) == true &&
      slot is int && slot >= 1 && slot <= 10 &&
      card is int && card >= 0 && card < 10 &&
      tactic is String && tactic.length <= 30;
}
