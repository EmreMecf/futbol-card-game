import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 091 — ARKADAŞINI DAVET ET
///
/// Bütün kurallar veritabanında (091); bu dosya yalnız taşır.
///
///   GET  `/api/referrals`        kendi davet kodum, davet ettiklerim, kod girebilir miyim
///   POST `/api/referrals/apply`  `{code}` arkadaşımın davet kodunu gir
///
/// Hata kodları: referral_already_used, referral_too_late,
/// referral_code_not_found, referral_self
Router referralRoutes(Database db) {
  final router = Router();

  router.get('/', (Request request) async {
    final userId = requireUserId(request);
    return jsonOk(RowMappers.asMap(await db.scalar('select referral_status(@u::uuid)', params: {'u': userId})));
  });

  router.post('/apply', (Request request) async {
    final userId = requireUserId(request);
    final body = await readJsonBody(request);
    final code = requireString(body, 'code', label: 'Davet kodu');
    if (code.length > 20) {
      throw const ApiException('Davet kodu bulunamadı.', status: 404, code: 'referral_code_not_found');
    }
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select apply_invite_code(@u::uuid, @c)',
          params: {'u': userId, 'c': code},
        ))));
  });

  return router;
}
