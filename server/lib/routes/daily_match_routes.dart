import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 106 — GÜNÜN MAÇI
///
/// Günü, kuralı, kartları ve sonucu veritabanı belirler; istemciden
/// hiçbir seçim alınmaz.
///
///   GET  `/api/daily-match`        durum (hiçbir şey yazmaz)
///   POST `/api/daily-match/start`  günün maçını kurar ya da süren maçı döner
///
/// Hata kodu: daily_match_closed
Router dailyMatchRoutes(Database db) {
  final router = Router();

  router.get('/', (Request r) async => jsonOk(
        RowMappers.asMap(await db.scalar('select daily_match_state(@u::uuid)', params: {'u': requireUserId(r)})),
      ));
  router.post('/start', (Request r) {
    final userId = requireUserId(r);
    return withRuleCodes(() async {
      final sonuc = await db.scalar('select daily_match_start(@u::uuid)', params: {'u': userId});
      return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
    });
  });

  return router;
}
