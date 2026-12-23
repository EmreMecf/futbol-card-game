import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 101 — KOLEKSİYON ALBÜMLERİ VE PROFİL VİTRİNİ
///
/// Setleri, ilerlemeyi, kaynakları ve sahipliği veritabanı belirler.
///
///   GET  `/api/albums`           durum (`?view=1`: albüm ekranı açıldı, sayılır)
///   POST `/api/albums/showcase`  vitrini değiştir `{cards: [card_id, ...]}` (boş = kaldır)
///
/// Hata kodları: album_closed, showcase_too_many, showcase_duplicate, card_not_owned
Router albumRoutes(Database db) {
  final router = Router();

  router.get('/', (Request r) async {
    final sorgu = r.url.queryParameters['view'] == '1' ? 'select album_open(@u::uuid)' : 'select album_state(@u::uuid)';
    return jsonOk(RowMappers.asMap(await db.scalar(sorgu, params: {'u': requireUserId(r)})));
  });
  router.post('/showcase', (Request r) async {
    final userId = requireUserId(r);
    final kartlar = parseShowcase((await readJsonBody(r))['cards']);
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(
          await db.scalar('select showcase_save(@u::uuid, @k::text::uuid[])',
              params: {'u': userId, 'k': '{${kartlar.join(',')}}'}),
        )));
  });

  return router;
}

final _uuid = RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');

/// Yalnız kart kimliklerinden oluşan kısa liste kabul edilir.
List<String> parseShowcase(Object? ham) {
  if (ham is! List || ham.length > 10 || ham.any((k) => k is! String || !_uuid.hasMatch(k))) {
    throw const ApiException('Gecersiz vitrin.', status: 400);
  }
  return ham.cast<String>();
}
