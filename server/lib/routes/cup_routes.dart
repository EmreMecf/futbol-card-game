import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 100 — HAFTA SONU ETKİNLİĞİ (Bronz Kupası)
///
/// Zamanı, bölümü, kartları ve sonucu veritabanı belirler; istemciden
/// hiçbir seçim alınmaz.
///
///   GET  `/api/cup`        durum (hiçbir şey yazmaz)
///   POST `/api/cup/start`  sıradaki bölümün maçını kurar ya da süren maçı döner
///
/// Hata kodları: cup_closed, cup_ended, cup_completed
Router cupRoutes(Database db) {
  final router = Router();

  router.get('/', (Request r) async => jsonOk(
        RowMappers.asMap(await db.scalar('select weekend_cup_state(@u::uuid)', params: {'u': requireUserId(r)})),
      ));
  router.post('/start', (Request r) {
    final userId = requireUserId(r);
    return withRuleCodes(() async {
      final sonuc = await db.scalar('select weekend_cup_start(@u::uuid)', params: {'u': userId});
      return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
    });
  });

  return router;
}
