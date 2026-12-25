import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';
import 'match_routes.dart' show searchIdFrom;

/// 106 — GÜNÜN MAÇI
///
/// Günü, kuralı, kartları ve sonucu veritabanı belirler; istemciden
/// hiçbir seçim alınmaz.
///
///   GET  `/api/daily-match`        durum (hiçbir şey yazmaz)
///   POST `/api/daily-match/start`  günün maçını kurar ya da süren maçı döner
///     Gövdede `search_id` varsa (120) önce gerçek rakip aranır: cevap
///     `queued` ise istemci aynı kimlikle yineler. Yoksa hemen bot gelir.
///     `day` (123) ekrandaki gündür: gün değiştiyse arama `cancelled` biter.
///   POST `/api/daily-match/cancel` aramayı bitirir (`search_id` zorunlu)
///
/// Hata kodu: daily_match_closed
Router dailyMatchRoutes(Database db) {
  final router = Router();

  router.get('/', (Request r) async => jsonOk(
        RowMappers.asMap(await db.scalar('select daily_match_state(@u::uuid)', params: {'u': requireUserId(r)})),
      ));
  router.post('/start', (Request r) async {
    final userId = requireUserId(r);
    final body = await readJsonBody(r);
    final search = searchIdFrom(body);
    final day = body['day'];
    if (day != null &&
        (day is! String ||
            !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
            DateTime.tryParse('${day}T00:00:00Z')?.toIso8601String().startsWith(day) != true)) {
      throw const ApiException('Istek islenemedi.', code: 'bad_request');
    }
    return withRuleCodes(() async {
      final sonuc = await db.scalar(
        search == null
            ? 'select daily_match_start(@u::uuid)'
            : 'select daily_match_search(@u::uuid, @s::uuid, now(), @d::text::date)',
        params: search == null ? {'u': userId} : {'u': userId, 's': search, 'd': day},
      );
      return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
    });
  });
  router.post('/cancel', (Request r) async {
    final userId = requireUserId(r);
    final search = searchIdFrom(await readJsonBody(r));
    if (search == null) throw const ApiException('Istek islenemedi.', code: 'bad_request');
    final sonuc = await db.scalar('select daily_match_cancel(@u::uuid, @s::uuid)', params: {'u': userId, 's': search});
    return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
  });

  return router;
}
