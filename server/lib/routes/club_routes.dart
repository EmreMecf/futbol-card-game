import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// 104 — KULÜPLER
///
/// Üyeliği, hedefi, katkıyı ve ödülü veritabanı belirler. Her uç kulübün
/// güncel durumunu döner.
///
///   GET  `/api/clubs`          durum (hiçbir şey yazmaz)
///   POST `/api/clubs`          kulüp kur `{first, second}` (hazır kelimeler)
///   POST `/api/clubs/invite`   arkadaşını davet et `{user_id}`
///   POST `/api/clubs/respond`  daveti yanıtla `{invite_id, accept}`
///   POST `/api/clubs/manage`   kaptan işlemi `{user_id, action: remove|transfer}`
///   POST `/api/clubs/leave`    kulüpten ayrıl
///   POST `/api/clubs/cheer`    hazır tebrik `{kind}`
///   POST `/api/clubs/claim`    haftalık ödülü al
Router clubRoutes(Database db) {
  final router = Router();

  Future<Response> calistir(Request r, String fonksiyon, [Map<String, Object?> p = const {}]) {
    final userId = requireUserId(r);
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar('select $fonksiyon', params: {'u': userId, ...p}))));
  }

  router.get('/', (Request r) => calistir(r, 'club_state(@u::uuid)'));
  router.post('/', (Request r) async {
    final b = await readJsonBody(r);
    return calistir(r, 'club_create(@u::uuid, @a, @b)', {'a': requireString(b, 'first'), 'b': requireString(b, 'second')});
  });
  router.post('/invite', (Request r) async => calistir(
      r, 'club_invite(@u::uuid, @k::uuid)', {'k': requireClubUuid((await readJsonBody(r))['user_id'])}));
  router.post('/respond', (Request r) async {
    final b = await readJsonBody(r);
    final kabul = b['accept'];
    if (kabul is! bool) throw const ApiException('Gecersiz yanit.', status: 400);
    return calistir(r, 'club_respond(@u::uuid, @d::uuid, @k::boolean)', {'d': requireClubUuid(b['invite_id']), 'k': kabul});
  });
  router.post('/manage', (Request r) async {
    final b = await readJsonBody(r);
    return calistir(r, 'club_manage(@u::uuid, @k::uuid, @i)', {'k': requireClubUuid(b['user_id']), 'i': requireString(b, 'action')});
  });
  router.post('/leave', (Request r) => calistir(r, 'club_leave(@u::uuid)'));
  router.post('/cheer', (Request r) async =>
      calistir(r, 'club_cheer(@u::uuid, @k)', {'k': requireString(await readJsonBody(r), 'kind')}));
  router.post('/claim', (Request r) => calistir(r, 'club_claim(@u::uuid)'));

  return router;
}

final _uuid = RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');

String requireClubUuid(Object? ham) => ham is String && _uuid.hasMatch(ham)
    ? ham
    : throw const ApiException('Gecersiz kimlik.', status: 400);
