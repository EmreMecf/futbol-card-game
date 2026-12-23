import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/idempotency.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

String _id(String v) {
  if (!_uuid.hasMatch(v)) throw const ApiException('Oyuncu bulunamadi.', status: 404, code: 'player_not_found');
  return v;
}

/// 056 — SOSYAL: arkadaşlık, oyuncu arama, açık profil.
///
/// Bütün kurallar veritabanında (056); bu dosya yalnız taşır. Her istek
/// çağıranın "son görülme" zamanını tazeler (arkadaş listesinde çevrimiçi).
///
///   GET    `/api/social/friends`                  arkadaşlar + gelen/giden istekler
///   POST   `/api/social/friends/<id>`             istek gönder (karşılıklıysa kabul)
///   POST   `/api/social/friends/<id>/accept`      gelen isteği kabul et
///   POST   `/api/social/friends/<id>/decline`     gelen isteği reddet
///   DELETE `/api/social/friends/<id>`             arkadaşlıktan çıkar / isteği geri çek
///   GET    `/api/social/search?q=ad`              ada göre oyuncu ara (en az 2 harf)
///   GET    `/api/social/players/<id>`             açık profil
///   GET    `/api/social/frames?ids=a,b`           oyuncuların çerçeveleri (070)
///   POST   `/api/social/challenges/<arkadaşId>`   arkadaşı dostluk maçına çağır (058)
///   GET    `/api/social/challenges`               bana gelen bekleyen davetler
///   POST   `/api/social/players/<id>/block`       engelle (088; arkadaşlık silinir)
///   DELETE `/api/social/players/<id>/block`       engeli kaldır
///   GET    `/api/social/blocks`                   engellediklerim
///   POST   `/api/social/players/<id>/report`      bildir `{reason, details?, match_id?}`
///   POST   `/api/social/challenges/<id>/accept`   kabul et (odaya katılır)
///   POST   `/api/social/challenges/<id>/decline`  reddet
///   POST   `/api/social/challenges/<id>/cancel`   çağıran geri çeker
///
/// Hata kodları: friend_self, player_not_found, friend_limit,
/// friend_request_limit, friend_request_not_found
Router socialRoutes(Database db) {
  final router = Router();

  Future<String> kim(Request request) async {
    final userId = requireUserId(request);
    await db.query('update users set last_seen_at = now() where id = @u::uuid', params: {'u': userId});
    return userId;
  }

  router.get('/friends', (Request request) async {
    final userId = await kim(request);
    return jsonOk(RowMappers.asMap(await db.scalar('select friend_list(@u::uuid)', params: {'u': userId})));
  });

  router.post('/friends/<id>', (Request request, String id) async {
    final userId = await kim(request);
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select friend_request(@u::uuid, @t::uuid)',
          params: {'u': userId, 't': _id(id)},
        ))));
  });

  Future<Response> yanit(Request request, String id, bool kabul) async {
    final userId = await kim(request);
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select friend_respond(@u::uuid, @t::uuid, @a)',
          params: {'u': userId, 't': _id(id), 'a': kabul},
        ))));
  }

  router.post('/friends/<id>/accept', (Request request, String id) => yanit(request, id, true));
  router.post('/friends/<id>/decline', (Request request, String id) => yanit(request, id, false));

  router.delete('/friends/<id>', (Request request, String id) async {
    final userId = await kim(request);
    return jsonOk(RowMappers.asMap(
      await db.scalar('select friend_remove(@u::uuid, @t::uuid)', params: {'u': userId, 't': _id(id)}),
    ));
  });

  // 070: başkalarının profil çerçeveleri (yalnız görsel kimlik)
  router.get('/frames', (Request request) async {
    requireUserId(request);
    final ids = (request.url.queryParameters['ids'] ?? '').split(',').where((i) => i.isNotEmpty).toList();
    if (ids.length > 100 || ids.any((i) => !_uuid.hasMatch(i))) {
      throw const ApiException('Oyuncu listesi gecersiz.', status: 400, code: 'invalid_request');
    }
    return jsonOk({
      'avatars': RowMappers.asMap(
          await db.scalar('select equipped_avatars(@i::uuid[])', params: {'i': '{${ids.join(',')}}'})),
      'frames': RowMappers.asMap(
          await db.scalar('select equipped_frames(@i::uuid[])', params: {'i': '{${ids.join(',')}}'})),
    });
  });

  router.get('/search', (Request request) async {
    final userId = await kim(request);
    final q = (request.url.queryParameters['q'] ?? '').trim();
    if (q.length > 20) return jsonOk({'players': const []});
    final ham = await db.scalar('select search_players(@u::uuid, @q)', params: {'u': userId, 'q': q});
    if (ham is! List || ham.isEmpty) return jsonOk({'players': const []});
    // 088: engellediğin ya da seni engelleyen oyuncu aramada çıkmaz
    final engelli = await db.scalar(
      'select coalesce(array_agg(case when blocker_id = @u::uuid then blocked_id else blocker_id end::text), \'{}\') '
      'from user_blocks where blocker_id = @u::uuid or blocked_id = @u::uuid',
      params: {'u': userId},
    );
    final gizli = engelli is List ? engelli.map((e) => e.toString()).toSet() : const <String>{};
    return jsonOk({'players': ham.where((p) => p is! Map || !gizli.contains(p['id']?.toString())).toList()});
  });

  // ---- 058: dostluk maçına çağırma ----
  router.post('/challenges/<id>', (Request request, String id) async {
    final userId = await kim(request);
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select friend_challenge_send(@u::uuid, @t::uuid)',
          params: {'u': userId, 't': _id(id)},
        ))));
  });

  router.get('/challenges', (Request request) async {
    final userId = await kim(request);
    final ham = await db.scalar('select friend_challenge_incoming(@u::uuid)', params: {'u': userId});
    return jsonOk({'challenges': ham is List ? ham : const []});
  });

  Future<Response> davet(Request request, String id, String sql) async {
    final userId = await kim(request);
    if (!_uuid.hasMatch(id)) {
      throw const ApiException('Davet bulunamadı.', status: 404, code: 'challenge_not_found');
    }
    return withRuleCodes(() async =>
        jsonOk(RowMappers.asMap(await db.scalar(sql, params: {'u': userId, 'c': id}))));
  }

  router.post('/challenges/<id>/accept', (Request request, String id) =>
      davet(request, id, 'select friend_challenge_respond(@u::uuid, @c::uuid, true)'));
  router.post('/challenges/<id>/decline', (Request request, String id) =>
      davet(request, id, 'select friend_challenge_respond(@u::uuid, @c::uuid, false)'));
  router.post('/challenges/<id>/cancel', (Request request, String id) =>
      davet(request, id, 'select friend_challenge_cancel(@u::uuid, @c::uuid)'));

  router.get('/players/<id>', (Request request, String id) async {
    final userId = await kim(request);
    final ham = await db.scalar(
      // 101: oyuncunun seçtiği vitrin (anahtar kapalıysa boş)
      "select public_profile(@u::uuid, @t::uuid) || jsonb_build_object('showcase', profile_showcase(@t::uuid))",
      params: {'u': userId, 't': _id(id)},
    );
    if (ham == null) throw const ApiException('Oyuncu bulunamadi.', status: 404, code: 'player_not_found');
    // 088: profili açan bu oyuncuyu engellemiş mi (ENGELİ KALDIR düğmesi)
    final engel = await db.scalar(
      'select exists (select 1 from user_blocks where blocker_id = @u::uuid and blocked_id = @t::uuid)',
      params: {'u': userId, 't': id},
    );
    return jsonOk({...RowMappers.asMap(ham), 'blocked': engel == true});
  });

  // ---- 088: oyuncu güvenliği (App Store 1.2) ----
  router.post('/players/<id>/block', (Request request, String id) async {
    final userId = await kim(request);
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select block_player(@u::uuid, @t::uuid)',
          params: {'u': userId, 't': _id(id)},
        ))));
  });

  router.delete('/players/<id>/block', (Request request, String id) async {
    final userId = await kim(request);
    return jsonOk(RowMappers.asMap(
      await db.scalar('select unblock_player(@u::uuid, @t::uuid)', params: {'u': userId, 't': _id(id)}),
    ));
  });

  router.get('/blocks', (Request request) async {
    final userId = await kim(request);
    final ham = await db.scalar('select blocked_players(@u::uuid)', params: {'u': userId});
    return jsonOk({'players': ham is List ? ham : const []});
  });

  router.post('/players/<id>/report', (Request request, String id) async {
    final userId = await kim(request);
    final govde = await readJsonBody(request);
    final neden = (govde['reason'] ?? '').toString();
    final aciklama = govde['details'] is String ? (govde['details'] as String) : null;
    if (aciklama != null && aciklama.length > 500) {
      throw const ApiException('Aciklama en fazla 500 karakter olabilir.', code: 'invalid_request');
    }
    final mac = govde['match_id'] is String && _uuid.hasMatch(govde['match_id'] as String) ? govde['match_id'] : null;
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select report_player(@u::uuid, @t::uuid, @r, @d, @m::uuid)',
          params: {'u': userId, 't': _id(id), 'r': neden, 'd': aciklama, 'm': mac},
        ))));
  });

  return router;
}

/// 056 — ELMAS
///
///   GET  `/api/gems`                     bakiye, altın teklifleri, yuvadaki sandıkların elmas bedeli
///   POST `/api/gems/exchange` {offer}    elmasla altın paketi (Idempotency-Key ZORUNLU)
///
/// Sandığı elmasla açma: `POST /api/chests/<id>/open-gems` (sandık uçlarında).
/// Hata kodları: not_enough_gems, offer_not_found
Router gemRoutes(Database db) {
  final router = Router();

  router.get('/', (Request request) async {
    final userId = requireUserId(request);
    return jsonOk(RowMappers.asMap(await db.scalar('select gem_status(@u::uuid)', params: {'u': userId})));
  });

  router.post('/exchange', (Request request) async {
    final userId = requireUserId(request);
    final govde = await readJsonBody(request);
    final teklif = govde['offer']?.toString() ?? '';
    final anahtar = request.headers[kIdempotencyHeader] ?? '';
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select buy_coins_with_gems(@u::uuid, @o, @k)',
          params: {'u': userId, 'o': teklif, 'k': anahtar},
        ))));
  });

  return router;
}
