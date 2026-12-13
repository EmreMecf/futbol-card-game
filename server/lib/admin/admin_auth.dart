import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../auth/password_service.dart';
import '../monetization/purchase_events.dart' show SqlCall;
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';
import '../utils/security.dart';
import 'admin_crypto.dart';

/// 069 — YÖNETİCİ GİRİŞİ (oyuncu girişinden AYRI).
///
///   POST `/api/admin/auth/login`   `{login, password, code}` → çerez + CSRF
///   GET  `/api/admin/auth/me`      oturum bilgisi + yeni CSRF jetonu YOK
///   POST `/api/admin/auth/reauth`  `{code}` kritik işlem öncesi
///   POST `/api/admin/auth/logout`
///
/// Oturum: HttpOnly + SameSite=Strict çerez (JavaScript okuyamaz); değiştiren
/// her istek ayrıca `X-CSRF-Token` başlığı ister ve Origin başlığı varsa
/// sunucu adresiyle aynı olmalıdır. ADMIN_SECRET_KEY yoksa panel kapalıdır.
const adminCookie = 'fca_admin';
const kAdminReauthKey = 'adminReauthFresh';
const kAdminRoleKey = 'adminRole';

class AdminAuth {
  final SqlCall sql;
  final Uint8List? key;
  final DateTime Function() now;

  /// Üretimde çerez yalnız HTTPS üzerinden gider
  final bool secureCookie;
  final bool trustProxy;
  final int proxyHops;

  AdminAuth(this.sql,
      {required this.key,
      DateTime Function()? now,
      this.secureCookie = true,
      this.trustProxy = false,
      this.proxyHops = 1})
      : now = now ?? DateTime.now;

  Uint8List _anahtar() =>
      key ??
      (throw const ApiException('Yonetim paneli yapilandirilmamis.', status: 503, code: 'admin_not_configured'));

  static String? _cerez(Request r) {
    for (final p in (r.headers['cookie'] ?? '').split(';')) {
      final i = p.indexOf('=');
      if (i > 0 && p.substring(0, i).trim() == adminCookie) return p.substring(i + 1).trim();
    }
    return null;
  }

  String _setCookie(String deger, int saniye) => '$adminCookie=$deger; Path=/api/admin; HttpOnly; SameSite=Strict; '
      'Max-Age=$saniye${secureCookie ? '; Secure' : ''}';

  /// Çapraz site isteği: Origin varsa Host ile aynı olmalı
  static bool sameOrigin(Request r) {
    final origin = r.headers['origin'];
    if (origin == null) return true;
    final u = Uri.tryParse(origin);
    final host = r.headers['x-forwarded-host'] ?? r.headers['host'];
    if (u == null || host == null) return false;
    return u.authority.toLowerCase() == host.toLowerCase();
  }

  static const _gecersiz = ApiException('Giris bilgileri gecersiz.', status: 401, code: 'admin_login_failed');

  Router routes() {
    final router = Router();

    router.post('/login', (Request request) async {
      final anahtar = _anahtar();
      if (!sameOrigin(request)) return jsonError('Gecersiz kaynak.', status: 403, code: 'bad_origin');
      final g = await readJsonBody(request);
      final login = (g['login'] ?? '').toString().trim().toLowerCase();
      final sifre = (g['password'] ?? '').toString();
      final kod = (g['code'] ?? '').toString().trim();
      final ip = clientIp(request, trustProxy: trustProxy, proxyHops: proxyHops);
      if (login.isEmpty || login.length > 60 || sifre.isEmpty || sifre.length > 200) throw _gecersiz;
      final ham = await sql('select admin_auth_lookup(@l)', params: {'l': login});
      final h = ham == null ? null : RowMappers.asMap(ham);
      final sifreDogru = PasswordService.verify(sifre, h == null ? PasswordService.dummyHash : '${h['password_hash']}');
      if (h == null || h['locked'] == true || !sifreDogru) {
        await sql('select admin_auth_fail(@l, @ip)', params: {'l': login, 'ip': ip});
        throw _gecersiz;
      }
      final adim = totpMatch(decryptSecret(anahtar, '${h['totp_secret_enc']}'), kod, now(),
          after: (h['totp_last_step'] as num).toInt());
      if (adim == null) {
        await sql('select admin_auth_fail(@l, @ip)', params: {'l': login, 'ip': ip});
        throw _gecersiz;
      }
      final jeton = randomToken();
      final csrf = randomToken(24);
      return withRuleCodes(() async {
        final s = RowMappers.asMap(await sql(
            'select admin_auth_success(@u::uuid, @s, @t, @c, @ip, @a)',
            params: {
              'u': '${h['user_id']}',
              's': adim,
              't': sha256Hex(jeton),
              'c': sha256Hex(csrf),
              'ip': ip,
              'a': request.headers['user-agent'] ?? '',
            }));
        return jsonOk({...s, 'csrf': csrf}).change(headers: {
          'set-cookie': _setCookie(jeton, 8 * 3600),
          'cache-control': 'no-store',
        });
      });
    });

    final korumali = Router();
    korumali.get('/me', (Request r) async {
      return jsonOk({'role': r.context[kAdminRoleKey], 'reauth_fresh': r.context[kAdminReauthKey]});
    });
    korumali.post('/reauth', (Request r) async {
      final anahtar = _anahtar();
      final g = await readJsonBody(r);
      final jeton = _cerez(r)!;
      final s = RowMappers.asMap(await sql('select admin_session_check(@t)', params: {'t': sha256Hex(jeton)}));
      final adim = totpMatch(decryptSecret(anahtar, '${s['totp_secret_enc']}'), (g['code'] ?? '').toString().trim(), now(),
          after: (s['totp_last_step'] as num).toInt());
      if (adim == null) {
        await sql('select admin_auth_fail(@l, @ip)',
            params: {'l': '${s['login']}', 'ip': clientIp(r, trustProxy: trustProxy, proxyHops: proxyHops)});
        throw const ApiException('Kod gecersiz.', status: 401, code: 'admin_code_invalid');
      }
      return withRuleCodes(() async {
        await sql('select admin_session_reauth(@t, @s)', params: {'t': sha256Hex(jeton), 's': adim});
        return jsonOk({'reauth_fresh': true});
      });
    });
    korumali.post('/logout', (Request r) async {
      await sql('select admin_session_revoke(@t)', params: {'t': sha256Hex(_cerez(r)!)});
      return jsonOk({'ok': true}).change(headers: {'set-cookie': _setCookie('', 0)});
    });
    // CSRF jetonu sayfa yenilenince kaybolur: oturum çerezi geçerliyse
    // yeniden üretilir (yalnız aynı kaynaktan okunabilir)
    router.get('/csrf', (Request r) async {
      final jeton = _cerez(r);
      if (jeton == null || !sameOrigin(r)) throw const ApiException.unauthorized();
      final csrf = randomToken(24);
      final s = await sql('select admin_session_check(@t)', params: {'t': sha256Hex(jeton)});
      if (s == null) throw const ApiException.unauthorized();
      await sql('update admin_sessions set csrf_hash = @c where token_hash = @t',
          params: {'c': sha256Hex(csrf), 't': sha256Hex(jeton)});
      final m = RowMappers.asMap(s);
      return jsonOk({'csrf': csrf, 'role': m['role'], 'login': m['login']})
          .change(headers: {'cache-control': 'no-store'});
    });
    router.mount('/', const Pipeline().addMiddleware(requireAdmin()).addHandler(korumali.call));
    return router;
  }

  /// Yönetim uçları: geçerli yönetici oturumu; değiştiren istekte CSRF
  Middleware requireAdmin() => (Handler inner) => (Request r) async {
        _anahtar();
        final jeton = _cerez(r);
        Object? ham;
        if (jeton != null && jeton.isNotEmpty) {
          ham = await sql('select admin_session_check(@t)', params: {'t': sha256Hex(jeton)});
        }
        if (ham == null) {
          return jsonError('Yonetici oturumu gerekli.', status: 401, code: 'admin_session_required');
        }
        final s = RowMappers.asMap(ham);
        if (r.method != 'GET' && r.method != 'HEAD') {
          final csrf = r.headers['x-csrf-token'] ?? '';
          if (!sameOrigin(r) || !constantEquals(sha256Hex(csrf), '${s['csrf_hash']}')) {
            return jsonError('Istek dogrulanamadi.', status: 403, code: 'csrf_failed');
          }
        }
        final cevap = await inner(r.change(context: {
          ...r.context,
          kUserIdKey: '${s['user_id']}',
          kAdminRoleKey: s['role'],
          kAdminReauthKey: s['reauth_fresh'] == true,
        }));
        return cevap.change(headers: {'cache-control': 'no-store'});
      };
}

/// Kritik işlem: son 5 dakikada TOTP ile yeniden doğrulama. Acil kapatma
/// muaftır (kapatmak güvenli yöndür ve gecikmemeli).
Middleware requireRecentReauth() => (Handler inner) => (Request r) async {
      final degistirir = r.method != 'GET' && r.method != 'HEAD';
      if (degistirir && !r.url.path.endsWith('kill-switch') && r.context[kAdminReauthKey] != true) {
        return jsonError('Bu islem icin yeniden dogrulama gerekli.', status: 403, code: 'reauth_required');
      }
      return inner(r);
    };
