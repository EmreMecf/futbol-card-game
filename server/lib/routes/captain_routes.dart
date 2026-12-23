import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 098 — KAPTANIN HAMLESİ (günlük taktik sorusu)
///
/// Günü, soruyu ve sonucu veritabanı belirler; bu dosya yalnız taşır.
///
///   GET  `/api/captain`         şerit durumu (hiçbir şey yazmaz)
///   POST `/api/captain/start`   bugünün sorusunu açar
///   POST `/api/captain/answer`  `{day, card, tactic, hint}`
///
/// Hata kodları: captain_closed, captain_attempt_not_found,
/// captain_day_closed, captain_invalid_move
Router captainRoutes(Database db) {
  final router = Router();

  Future<Response> run(String sql, Map<String, Object?> params) =>
      withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(sql, params: params))));

  router.get('/', (Request r) => run('select captain_state(@u::uuid)', {'u': requireUserId(r)}));
  router.post('/start', (Request r) => run('select captain_start(@u::uuid)', {'u': requireUserId(r)}));
  router.post('/answer', (Request r) async {
    final userId = requireUserId(r);
    final body = await readJsonBody(r);
    if (!validCaptainAnswer(body)) {
      throw const ApiException('Geçersiz yanıt.', status: 400, code: 'captain_invalid_move');
    }
    return run('select captain_answer(@u::uuid, @d::date, @c::int, @t, @h::boolean)', {
      'u': userId,
      'd': body['day'],
      'c': body['card'],
      't': body['tactic'],
      'h': body['hint'] ?? false,
    });
  });

  return router;
}

/// Hatalı istek veritabanına ulaşmadan reddedilir.
bool validCaptainAnswer(Map<String, dynamic> b) {
  final day = b['day'];
  final card = b['card'];
  final tactic = b['tactic'];
  return day is String &&
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) &&
      DateTime.tryParse(day)?.toIso8601String().startsWith(day) == true &&
      card is int && card >= 0 && card < 10 &&
      tactic is String && tactic.length <= 30 &&
      (b['hint'] == null || b['hint'] is bool);
}
