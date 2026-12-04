import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 070 — EMOJİLER (oturum gerekli).
///
///   GET `/api/emotes`        ayarlar, katalog (sahiplik işaretli), deste
///   PUT `/api/emotes/deck`   `{slugs: [...]}` desteyi baştan yazar
///
/// Satın alma mevcut kozmetik mağazasından (`/api/shop/cosmetics/buy`).
/// Hata kodları: emote_deck_empty, emote_deck_full, invalid_emote,
/// emote_not_owned
Router emoteRoutes(Database db) {
  final router = Router();
  final slug = RegExp(r'^[a-z0-9_]{3,60}$');

  router.get('/', (Request request) async {
    final userId = requireUserId(request);
    return jsonOk(RowMappers.asMap(await db.scalar('select emote_overview(@u::uuid)', params: {'u': userId})));
  });

  router.put('/deck', (Request request) async {
    final userId = requireUserId(request);
    final govde = await readJsonBody(request);
    final liste = govde['slugs'];
    if (liste is! List || liste.length > 12 || liste.any((s) => s is! String || !slug.hasMatch(s))) {
      throw const ApiException('Emoji listesi gecersiz.', status: 400, code: 'invalid_emote');
    }
    // Değerler yukarıda denetlendi: yalnız [a-z0-9_], dizi metni güvenli
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select set_emote_deck(@u::uuid, @s::text[])',
          params: {'u': userId, 's': '{${liste.join(',')}}'},
        ))));
  });

  return router;
}
