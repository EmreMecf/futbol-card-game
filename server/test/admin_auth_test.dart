import 'dart:convert';
import 'dart:typed_data';

import 'package:futbol_card_server/admin/admin_auth.dart';
import 'package:futbol_card_server/admin/admin_crypto.dart';
import 'package:futbol_card_server/admin/admin_web.dart';
import 'package:futbol_card_server/admin/web_assets.dart';
import 'package:futbol_card_server/auth/password_service.dart';
import 'package:futbol_card_server/monetization/admin_routes.dart';
import 'package:futbol_card_server/utils/api_response.dart';
import 'package:futbol_card_server/utils/middlewares.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// 069 — TOTP, şifreleme, giriş, çerez, CSRF, yeniden doğrulama, gerçek para
/// onayı ve panel güvenlik başlıkları (veritabanı sahte).

final _anahtar = Uint8List.fromList(List.generate(32, (i) => i));
final _gizli = utf8.encode('12345678901234567890');
final _an = DateTime.utc(2026, 11, 29, 12);

class _Db {
  final calls = <(String, Map<String, dynamic>?)>[];
  late final String ozet = PasswordService.hash('dogru-parola-123');
  Map<String, dynamic>? oturum;
  bool locked = false;

  Future<Object?> call(String sql, {Map<String, dynamic>? params}) async {
    calls.add((sql, params));
    if (sql.contains('admin_auth_lookup')) {
      return params!['l'] == 'patron'
          ? {
              'user_id': '11111111-2222-3333-4444-555555555555',
              'password_hash': ozet,
              'totp_secret_enc': encryptSecret(_anahtar, _gizli),
              'totp_last_step': 0,
              'locked': locked,
            }
          : null;
    }
    if (sql.contains('admin_auth_success')) return {'role': 'owner', 'login': 'patron'};
    if (sql.contains('admin_session_check')) return oturum;
    return <String, dynamic>{'ok': true};
  }

  bool ran(String fn) => calls.any((c) => c.$1.contains(fn));
}

Request _req(String method, String path, {Object? body, Map<String, String> headers = const {}}) => Request(
    method, Uri.parse('https://sunucu.example/$path'),
    body: body == null ? null : jsonEncode(body),
    headers: {'host': 'sunucu.example', if (body != null) 'content-type': 'application/json', ...headers});

Future<Map<String, dynamic>> _json(Response r) async => jsonDecode(await r.readAsString()) as Map<String, dynamic>;

void main() {
  group('Kripto', () {
    test('TOTP RFC 6238 örnek değerleri', () {
      expect(totpCode(_gizli, 59 ~/ 30, digits: 8), '94287082');
      expect(totpCode(_gizli, 1111111109 ~/ 30, digits: 8), '07081804');
      expect(totpCode(_gizli, 20000000000 ~/ 30, digits: 8), '65353130');
    });

    test('pencere ±1 adım; kullanılmış adım ve bozuk kod geçmez', () {
      final s = totpStep(_an);
      expect(totpMatch(_gizli, totpCode(_gizli, s), _an), s);
      expect(totpMatch(_gizli, totpCode(_gizli, s - 1), _an), s - 1);
      expect(totpMatch(_gizli, totpCode(_gizli, s - 3), _an), isNull);
      expect(totpMatch(_gizli, totpCode(_gizli, s), _an, after: s), isNull);
      expect(totpMatch(_gizli, '12ab56', _an), isNull);
    });

    test('base32 ve AES-GCM gidiş dönüş; kurcalanan veri reddedilir', () {
      expect(base32Encode(utf8.encode('foobar')), 'MZXW6YTBOI');
      expect(base32Decode(base32Encode(_gizli)), _gizli);
      final enc = encryptSecret(_anahtar, _gizli);
      expect(decryptSecret(_anahtar, enc), _gizli);
      expect(encryptSecret(_anahtar, _gizli), isNot(enc));
      final bozuk = base64.decode(enc)..[20] ^= 1;
      expect(() => decryptSecret(_anahtar, base64.encode(bozuk)), throwsA(anything));
      expect(parseAdminKey(base64.encode(_anahtar)), _anahtar);
      expect(parseAdminKey('kisa'), isNull);
      expect(parseAdminKey(''), isNull);
    });
  });

  group('Giriş', () {
    late _Db db;
    late Handler h;
    setUp(() {
      db = _Db();
      h = const Pipeline()
          .addMiddleware(errorHandler())
          .addHandler(AdminAuth(db.call, key: _anahtar, now: () => _an).routes().call);
    });
    Future<Response> giris(String login, String sifre, String kod, {Map<String, String> headers = const {}}) async =>
        h(_req('POST', 'login', body: {'login': login, 'password': sifre, 'code': kod}, headers: headers));

    test('doğru bilgiler: HttpOnly Secure SameSite=Strict çerez; sunucuya yalnız özet', () async {
      final r = await giris('patron', 'dogru-parola-123', totpCode(_gizli, totpStep(_an)));
      expect(r.statusCode, 200);
      final cerez = r.headers['set-cookie']!;
      for (final p in ['$adminCookie=', 'HttpOnly', 'SameSite=Strict', 'Secure', 'Path=/api/admin']) {
        expect(cerez, contains(p));
      }
      final jeton = cerez.split(';').first.split('=')[1];
      final p = db.calls.firstWhere((c) => c.$1.contains('admin_auth_success')).$2!;
      expect(p['t'], sha256Hex(jeton));
      expect(jsonEncode(p), isNot(contains(jeton)));
      expect((await _json(r))['csrf'], isNotEmpty);
    });

    test('yanlış parola, yanlış kod, olmayan hesap, kilit: aynı cevap ve başarısız kaydı', () async {
      final kod = totpCode(_gizli, totpStep(_an));
      final cevaplar = <String>{};
      for (final (l, p, k) in [
        ('patron', 'yanlis', kod),
        ('patron', 'dogru-parola-123', '000000'),
        ('yok', 'dogru-parola-123', kod),
      ]) {
        db.calls.clear();
        final r = await giris(l, p, k);
        expect(r.statusCode, 401);
        expect(r.headers['set-cookie'], isNull);
        cevaplar.add(await r.readAsString());
        expect(db.ran('admin_auth_fail'), isTrue);
        expect(db.ran('admin_auth_success'), isFalse);
      }
      db.locked = true;
      final r = await giris('patron', 'dogru-parola-123', kod);
      cevaplar.add(await r.readAsString());
      expect(cevaplar, hasLength(1), reason: 'hangi bilginin yanlış olduğu sızmamalı');
    });

    test('başka siteden giriş isteği reddedilir; anahtar yoksa panel kapalı', () async {
      final r = await giris('patron', 'x', '000000', headers: {'origin': 'https://kotu.example'});
      expect(r.statusCode, 403);
      final kapali = const Pipeline()
          .addMiddleware(errorHandler())
          .addHandler(AdminAuth(db.call, key: null).routes().call);
      expect((await kapali(_req('POST', 'login', body: {'login': 'a', 'password': 'b', 'code': '1'}))).statusCode, 503);
    });
  });

  group('Yönetim uçları', () {
    late _Db db;
    late Handler h;
    const csrf = 'csrf-degeri';
    setUp(() {
      db = _Db()
        ..oturum = {
          'user_id': '11111111-2222-3333-4444-555555555555',
          'role': 'owner',
          'csrf_hash': sha256Hex(csrf),
          'reauth_fresh': false,
        };
      h = const Pipeline()
          .addMiddleware(errorHandler())
          .addMiddleware(AdminAuth(db.call, key: _anahtar).requireAdmin())
          .addMiddleware(requireRecentReauth())
          .addHandler(monetizationAdminRoutes(db.call).call);
    });
    final cerez = {'cookie': '$adminCookie=jeton'};
    final tam = {...cerez, 'x-csrf-token': csrf};

    test('çerez yoksa 401; oyuncu jetonu yönetici oturumu sayılmaz', () async {
      expect((await h(_req('GET', 'overview'))).statusCode, 401);
      expect((await h(_req('GET', 'overview', headers: {'authorization': 'Bearer oyuncu'}))).statusCode, 401);
      expect((await h(_req('GET', 'overview', headers: cerez))).statusCode, 200);
    });

    test('değiştiren istek CSRF ve aynı kaynak ister', () async {
      final govde = {'reason': 'deneme'};
      expect((await h(_req('POST', 'kill-switch', body: govde, headers: cerez))).statusCode, 403);
      expect(
          (await h(_req('POST', 'kill-switch', body: govde, headers: {...tam, 'origin': 'https://kotu.example'})))
              .statusCode,
          403);
      expect(db.ran('admin_kill_switch'), isFalse);
    });

    test('kritik işlem yeniden doğrulama ister; acil kapatma istemez', () async {
      final r = await h(_req('POST', 'config', body: {'patch': {'rewarded_ads_enabled': true}, 'reason': 'x'}, headers: tam));
      expect(r.statusCode, 403);
      expect((await _json(r))['code'], 'reauth_required');
      expect((await h(_req('POST', 'kill-switch', body: {'reason': 'acil'}, headers: tam))).statusCode, 200);
      expect(db.ran('admin_kill_switch'), isTrue);
    });

    test('gerçek para: yeniden doğrulamaya ek olarak açık onay ifadesi', () async {
      db.oturum!['reauth_fresh'] = true;
      for (final (yol, govde) in [
        ('config', {'patch': {'iap_enabled': true}, 'reason': 'ac'}),
        ('products/gems_starter_100', {'status': 'active', 'reason': 'ac'}),
      ]) {
        db.calls.removeWhere((c) => c.$1.contains('admin_set'));
        final r = await h(_req('POST', yol, body: govde, headers: tam));
        expect((await _json(r))['code'], 'money_confirmation_required');
        expect(db.ran('admin_set'), isFalse);
        final r2 = await h(_req('POST', yol, body: {...govde, 'confirm': realMoneyPhrase}, headers: tam));
        expect(r2.statusCode, 200);
        expect(db.ran('admin_set'), isTrue);
      }
      // Kapatmak onay ifadesi istemez
      expect(
          (await h(_req('POST', 'config', body: {'patch': {'iap_enabled': false}, 'reason': 'kapat'}, headers: tam)))
              .statusCode,
          200);
    });

    test('liste filtreleri sınırlanır', () async {
      await h(_req('GET', 'list/purchases?page=-3&size=99999&from=bozuk&q=${'a' * 300}', headers: cerez));
      final p = db.calls.firstWhere((c) => c.$1.contains('admin_list')).$2!;
      expect(p['p'], 1);
      expect(p['s'], 500);
      final f = jsonDecode(p['f'] as String) as Map;
      expect((f['q'] as String).length, 100);
      expect(f.containsKey('from'), isFalse);
    });
  });

  group('Panel dosyaları', () {
    test('güvenlik başlıkları; satır içi betik ve innerHTML yok', () async {
      final r = await adminWebRoutes()(Request('GET', Uri.parse('https://x/admin')));
      expect(r.headers['content-security-policy'], contains("script-src 'self'"));
      expect(r.headers['x-frame-options'], 'DENY');
      expect(adminHtml, isNot(contains('<script>')));
      for (final yasak in ['innerHTML', 'outerHTML', 'insertAdjacentHTML', 'eval(', 'document.write']) {
        expect(adminJs, isNot(contains(yasak)), reason: yasak);
      }
    });

    test('istenen bütün sayfalar tanımlı', () {
      for (final s in [
        'dashboard', 'ads', 'catalog', 'gems', 'cosmetics', 'items', 'starter', 'season', 'purchases', 'errors', //
        'analytics', 'experiments', 'segments', 'roles', 'audit', 'settings', 'kill'
      ]) {
        expect(adminJs, contains('["$s",'), reason: s);
        expect(adminJs, contains('async $s()'), reason: s);
      }
    });

    test('hata cevabı gövdesi JSON', () async {
      expect(jsonError('x', status: 401).statusCode, 401);
    });
  });
}
