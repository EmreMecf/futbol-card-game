import 'dart:convert';

import 'package:futbol_card_server/auth/auth_middleware.dart';
import 'package:futbol_card_server/auth/jwt_service.dart';
import 'package:futbol_card_server/auth/password_service.dart';
import 'package:futbol_card_server/auth/revoked_accounts.dart';
import 'package:futbol_card_server/auth/social_token_verifier.dart';
import 'package:futbol_card_server/routes/account_routes.dart';
import 'package:futbol_card_server/routes/account_web.dart';
import 'package:futbol_card_server/utils/api_response.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// 072 — hesap silme: onay ve yeniden kimlik doğrulama olmadan silinmez;
/// silinen hesabın jetonu geçmez; web sayfası güvenlik başlıklı.

const _kimlik = '11111111-2222-3333-4444-555555555555';

class _Social extends SocialTokenVerifier {
  _Social() : super(googleClientIds: const {'x'}, appleClientIds: const {'y'});

  @override
  Future<SocialIdentity> verify(SocialProvider provider, String idToken, {String? rawNonce}) async =>
      SocialIdentity(provider: provider, subject: idToken, email: null, emailVerified: false);
}

void main() {
  final ozet = PasswordService.hash('dogru-sifre');
  late List<String> silinen;
  late List<String> oturumKapanan;
  late AccountDeletion h;

  setUp(() {
    silinen = [];
    oturumKapanan = [];
    h = AccountDeletion(
      row: (sql, {params}) async {
        if (sql.contains('where email')) {
          return params!['e'] == 'a@test.local' ? {'id': _kimlik, 'password_hash': ozet} : null;
        }
        if (sql.contains('user_identities')) return params!['s'] == 'bagli' ? {'var': 1} : null;
        return {'password_hash': ozet};
      },
      value: (sql, {params}) async {
        silinen.add(params!['u'] as String);
        return {'deleted': true};
      },
      social: _Social(),
      onDeleted: oturumKapanan.add,
    );
  });

  Future<void> reddedilir(Future<Response> Function() f, String kod) async {
    await expectLater(f(), throwsA(isA<ApiException>().having((e) => e.code, 'code', kod)));
    expect(silinen, isEmpty);
    expect(oturumKapanan, isEmpty);
  }

  test('onay sözcüğü olmadan silinmez', () async {
    await reddedilir(() => h.deleteSignedIn(_kimlik, {'password': 'dogru-sifre'}), 'confirmation_required');
    await reddedilir(
        () => h.deleteWithPassword({'email': 'a@test.local', 'password': 'dogru-sifre'}), 'confirmation_required');
  });

  test('açık oturum yetmez: yanlış ya da eksik kimlik reddedilir', () async {
    for (final govde in [
      <String, dynamic>{'confirm': 'DELETE'},
      {'confirm': 'DELETE', 'password': 'yanlis'},
      {'confirm': 'DELETE', 'password': ''},
      {'confirm': 'DELETE', 'provider': 'google'},
      {'confirm': 'DELETE', 'provider': 'google', 'id_token': 'baskasi'},
      {'confirm': 'DELETE', 'provider': 'facebook', 'id_token': 'bagli'},
    ]) {
      await reddedilir(() => h.deleteSignedIn(_kimlik, govde), 'reauth_failed');
    }
  });

  test('doğru şifre ya da bağlı sosyal hesapla silinir ve oturum kapanır', () async {
    await h.deleteSignedIn(_kimlik, {'confirm': 'DELETE', 'password': 'dogru-sifre'});
    await h.deleteSignedIn(_kimlik, {'confirm': 'DELETE', 'provider': 'google', 'id_token': 'bagli'});
    expect(silinen, [_kimlik, _kimlik]);
    expect(oturumKapanan, [_kimlik, _kimlik]);
  });

  test('web: e-posta ve şifre; hesap var mı yok mu ayrımı sızmaz', () async {
    await reddedilir(
        () => h.deleteWithPassword({'confirm': 'DELETE', 'email': 'yok@test.local', 'password': 'x'}), 'reauth_failed');
    await reddedilir(
        () => h.deleteWithPassword({'confirm': 'DELETE', 'email': 'a@test.local', 'password': 'x'}), 'reauth_failed');
    final r = await h.deleteWithPassword(
        {'confirm': 'DELETE', 'email': ' A@Test.local ', 'password': 'dogru-sifre'});
    expect(r.statusCode, 200);
    expect(silinen, [_kimlik]);
  });

  test('silinen hesabın erişim jetonu süresi dolana kadar reddedilir', () async {
    var saat = DateTime(2026);
    final liste = RevokedAccounts(ttl: const Duration(minutes: 20), now: () => saat);
    final jwt = JwtService();
    final jeton = jwt.createAccessToken(_kimlik, username: 'a');
    final korumali = requireAuth(jwt, revoked: liste)((r) => Response.ok('tamam'));
    Request istek() => Request('GET', Uri.parse('http://x/'), headers: {'authorization': 'Bearer $jeton'});
    expect((await korumali(istek())).statusCode, 200);
    liste.revoke(_kimlik.toUpperCase());
    final red = await korumali(istek());
    expect(red.statusCode, 401);
    expect(jsonDecode(await red.readAsString())['code'], 'token_expired');
    saat = saat.add(const Duration(minutes: 21));
    expect(liste.isRevoked(_kimlik), isFalse);
  });

  test('web sayfası güvenlik başlıklı; satır içi betik ve innerHTML yok', () async {
    final r = await accountWebRoutes().call(Request('GET', Uri.parse('http://x/account-delete')));
    expect(r.statusCode, 200);
    expect(r.headers['content-security-policy'], contains("script-src 'self'"));
    expect(accountDeleteHtml, isNot(contains('<script>')));
    expect(accountDeleteJs, isNot(contains('innerHTML')));
    expect(accountDeleteJs, contains('/api/auth/delete-account'));
  });
}
