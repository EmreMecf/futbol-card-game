import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/jwt_service.dart';
import '../config/env.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/security.dart';
import 'auth_routes.dart';

const webSessionCookie = 'fca_web';

/// Site ile web oyununun ortak oturumu.
///
/// Site (futbolcardarena.com) ve oyun (oyna.futbolcardarena.com) ayrı adreste
/// olduğu için birbirinin deposunu okuyamaz. Ortak oturum bu yüzden API
/// adresindeki HttpOnly çerezde durur: sayfadaki betikler okuyamaz, adres
/// çubuğunda jeton taşınmaz. Çerezdeki değer ayrı bir yenileme jetonudur
/// (veritabanında yalnız özeti durur); oyunun kendi jetonlarından bağımsızdır.
///
///   POST /api/auth/web/start    {refresh_token, consume?} -> çerezi kurar
///   GET  /api/auth/web/me       -> çerezdeki hesap
///   POST /api/auth/web/session  {user_id?} -> oyuna yeni jeton çifti
///   POST /api/auth/web/logout   -> çerezi ve jetonunu siler
///   GET  /api/auth/web/providers -> kabul edilen Google/Apple istemci kimlikleri
///
/// CSRF: her istek [allowOrigin] listesindeki bir Origin başlığı ister;
/// '*' burada hiçbir kökene izin vermez.
Router webSessionRoutes(
  Database db,
  JwtService jwt, {
  required String allowOrigin,
  required bool secureCookie,
  Set<String> googleClientIds = const {},
  Set<String> appleClientIds = const {},
}) {
  final router = Router();

  String cookie(String value, int seconds) =>
      '$webSessionCookie=$value; Path=/api/auth/web; HttpOnly; SameSite=Strict; Max-Age=$seconds'
      '${secureCookie ? '; Secure' : ''}';

  Handler guarded(Future<Response> Function(Request) inner) => (Request request) async {
    if (!isListedOrigin(request.headers['origin'], allowOrigin)) {
      throw const ApiException('Bu adresten oturum acilamaz.', status: 403, code: 'origin_not_allowed');
    }
    return (await inner(request)).change(headers: {'cache-control': 'no-store'});
  };

  Future<Map<String, dynamic>> current(Request request) async {
    final token = _readCookie(request);
    if (token == null) throw const ApiException.unauthorized();
    final row = await validSession(db, jwt, token);
    // Kullandıkça uzar; en fazla günde bir yazılır
    final limit = DateTime.now().toUtc().add(Duration(days: Env.refreshTokenDays));
    if (limit.difference(row['expires_at'] as DateTime) > const Duration(days: 1)) {
      await db.query(
        'update refresh_tokens set expires_at = @e where id = @id::uuid',
        params: {'e': limit, 'id': row['id'].toString()},
      );
    }
    return row;
  }

  Future<UserModel> user(String userId) async {
    final row = await db.queryOne(
      '''
      select id, email, username, coins, gems, paid_gems, protection_slots, mmr,
             wins, losses, draws, avatar_url, created_at
      from users where id = @id::uuid
      ''',
      params: {'id': userId},
    );
    if (row == null) throw const ApiException.unauthorized();
    return RowMappers.user(row);
  }

  final maxAge = Env.refreshTokenDays * 24 * 3600;
  Response renew(Request request, Object body) =>
      jsonOk(body).change(headers: {'set-cookie': cookie(_readCookie(request)!, maxAge)});

  router.post('/start', guarded((Request request) async {
    final body = await readJsonBody(request);
    final source = requireString(body, 'refresh_token', label: 'Yenileme jetonu');
    final row = await validSession(db, jwt, source);
    final userId = row['user_id'].toString();
    final profile = await user(userId);
    final tokens = await issueTokens(db, jwt, userId, row['username'] as String);

    // Önceki hesabın çerez oturumu açık kalmasın
    final old = _readCookie(request);
    for (final t in [?old, if (body['consume'] == true) source]) {
      await db.query('delete from refresh_tokens where token_hash = @hash', params: {'hash': jwt.hashRefreshToken(t)});
    }
    return jsonOk({'user': profile.toJson()}).change(headers: {'set-cookie': cookie(tokens.refreshToken, maxAge)});
  }));

  router.get('/me', guarded((Request request) async {
    final row = await current(request);
    return renew(request, {'user': (await user(row['user_id'].toString())).toJson()});
  }));

  router.post('/session', guarded((Request request) async {
    final body = await readJsonBody(request);
    final row = await current(request);
    final userId = row['user_id'].toString();
    // Oyunda zaten bu hesap açıksa kendi jetonlarıyla sürer
    if (body['user_id'] == userId) return renew(request, {'same': true});
    final profile = await user(userId);
    final tokens = await issueTokens(db, jwt, userId, row['username'] as String);
    return renew(request, AuthResponse(user: profile, tokens: tokens).toJson());
  }));

  // Site düğmeyi yalnız kendi istemci kimliği burada varsa gösterir. Bu
  // kimlikler gizli değildir (giriş sayfasının kaynağında zaten görünür).
  router.get('/providers', guarded((Request request) async =>
      jsonOk({'google': googleClientIds.toList(), 'apple': appleClientIds.toList()})));

  router.post('/logout', guarded((Request request) async {
    final token = _readCookie(request);
    if (token != null) {
      await db.query('delete from refresh_tokens where token_hash = @hash', params: {'hash': jwt.hashRefreshToken(token)});
    }
    return jsonOk({'status': 'ok'}).change(headers: {'set-cookie': cookie('', 0)});
  }));

  return router;
}

String? _readCookie(Request request) {
  for (final part in (request.headers['cookie'] ?? '').split(';')) {
    final i = part.indexOf('=');
    if (i > 0 && part.substring(0, i).trim() == webSessionCookie) {
      final value = part.substring(i + 1).trim();
      // Yalnız kendi ürettiğimiz base64url biçimi: başlığa geri yazılıyor
      return RegExp(r'^[A-Za-z0-9_=-]{20,100}$').hasMatch(value) ? value : null;
    }
  }
  return null;
}
