import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 107 — HAFTALIK MAÇ SERİSİ
///
/// Haftayı, sıradaki maçı, kartları, puanı ve sırayı veritabanı belirler;
/// istemciden hiçbir seçim alınmaz.
///
///   GET  `/api/match-series`                 durum (hiçbir şey yazmaz)
///   POST `/api/match-series/start`           sıradaki maçı kurar ya da süren maçı döner
///   GET  `/api/match-series/ranking?last=1`  bu haftanın (last=1: geçen haftanın) sıralaması
///
/// Hata kodları: series_closed, series_completed
Router matchSeriesRoutes(Database db) {
  final router = Router();

  router.get('/', (Request r) async => jsonOk(
        RowMappers.asMap(await db.scalar('select match_series_state(@u::uuid)', params: {'u': requireUserId(r)})),
      ));
  router.get('/ranking', (Request r) {
    final params = {'u': requireUserId(r), 'last': r.url.queryParameters['last'] == '1'};
    return withRuleCodes(() async =>
        jsonOk(RowMappers.asMap(await db.scalar('select match_series_ranking(@u::uuid, @last::boolean)', params: params))));
  });
  router.post('/start', (Request r) {
    final userId = requireUserId(r);
    return withRuleCodes(() async {
      final sonuc = await db.scalar('select match_series_start(@u::uuid)', params: {'u': userId});
      return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
    });
  });

  return router;
}
