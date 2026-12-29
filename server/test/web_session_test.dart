import 'dart:convert';

import 'package:futbol_card_server/auth/jwt_service.dart';
import 'package:futbol_card_server/db/database.dart';
import 'package:futbol_card_server/routes/web_session_routes.dart';
import 'package:futbol_card_server/utils/middlewares.dart';
import 'package:futbol_card_server/utils/security.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

const _site = 'https://futbolcardarena.com';
const _oyun = 'https://oyna.futbolcardarena.com';

/// Bellekteki refresh_tokens: özet -> satır
class _Db implements Database {
  final jetonlar = <String, Map<String, dynamic>>{};
  bool askida = false;

  @override
  Future<Map<String, dynamic>?> queryOne(String sql, {Map<String, dynamic>? params}) async {
    if (sql.contains('from refresh_tokens')) {
      final satir = jetonlar[params!['hash']];
      return satir == null ? null : {...satir, 'is_banned': askida};
    }
    return {
      'id': params!['id'], 'email': 'a@b.co', 'username': 'oyuncu', 'coins': 5, 'gems': 1, 'paid_gems': 0,
      'protection_slots': 3, 'mmr': 1000, 'wins': 0, 'losses': 0, 'draws': 0, 'avatar_url': null,
      'created_at': DateTime.utc(2026),
    };
  }

  @override
  Future<List<Map<String, dynamic>>> query(String sql, {Map<String, dynamic>? params}) async {
    if (sql.contains('insert into refresh_tokens')) {
      ekle(params!['hash'] as String, params['userId'] as String, params['expires'] as DateTime);
    } else if (sql.contains('delete from refresh_tokens')) {
      jetonlar.remove(params!['hash']);
    } else if (sql.contains('update refresh_tokens')) {
      jetonlar.values.firstWhere((s) => s['id'] == params!['id'])['expires_at'] = params!['e'];
    }
    return [];
  }

  void ekle(String ozet, String kullanici, DateTime bitis) => jetonlar[ozet] = {
        'id': 'r${jetonlar.length}', 'user_id': kullanici, 'username': 'oyuncu', 'expires_at': bitis,
        'revoked_at': null, 'ban_reason': null,
      };

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _Db db;
  late Handler uc;
  final jwt = JwtService();
  const izinli = '$_site,$_oyun';

  setUp(() {
    db = _Db()..ekle(jwt.hashRefreshToken('giris-jetonu'), 'u1', DateTime.now().toUtc().add(const Duration(days: 30)));
    uc = corsHeaders(allowOrigin: izinli)(
        errorHandler()(webSessionRoutes(db, jwt, allowOrigin: izinli, secureCookie: true,
            googleClientIds: {'g-web'}, appleClientIds: {'a-web'}).call));
  });

  Future<Response> gonder(String yontem, String yol, {Object? govde, String? cerez, String? koken = _site}) async =>
      uc(Request(yontem, Uri.parse('http://x/$yol'),
          headers: {'origin': ?koken, 'cookie': ?cerez}, body: govde == null ? null : jsonEncode(govde)));

  Future<String> girisYap({bool tuket = true}) async {
    final c = await gonder('POST', 'start', govde: {'refresh_token': 'giris-jetonu', 'consume': tuket});
    expect(c.statusCode, 200);
    return c.headers['set-cookie']!.split(';').first;
  }

  Future<Map<String, dynamic>> oku(Response r) async => jsonDecode(await r.readAsString()) as Map<String, dynamic>;

  test('giriş çerezi betiklere kapalıdır ve cevapta jeton yoktur', () async {
    final c = await gonder('POST', 'start', govde: {'refresh_token': 'giris-jetonu', 'consume': true});
    final cerez = c.headers['set-cookie']!;
    for (final p in ['HttpOnly', 'Secure', 'SameSite=Strict', 'Path=/api/auth/web']) {
      expect(cerez, contains(p));
    }
    expect((await oku(c)).keys, ['user']);
    expect(db.jetonlar.containsKey(jwt.hashRefreshToken('giris-jetonu')), isFalse);
  });

  test('oyun, çerezle kendi ayrı jetonunu alır; site oturumu açık kalır', () async {
    final cerez = await girisYap();
    final c = await gonder('POST', 'session', cerez: cerez, govde: {}, koken: _oyun);
    final jeton = ((await oku(c))['tokens'] as Map)['refresh_token'] as String;
    expect(cerez, isNot(contains(jeton)));
    expect((await gonder('GET', 'me', cerez: cerez)).statusCode, 200);
  });

  test('aynı hesap zaten açıksa yeni jeton üretilmez, başka hesapsa üretilir', () async {
    final cerez = await girisYap();
    final once = db.jetonlar.length;
    expect(await oku(await gonder('POST', 'session', cerez: cerez, govde: {'user_id': 'u1'})), {'same': true});
    expect(db.jetonlar.length, once);
    final baska = await oku(await gonder('POST', 'session', cerez: cerez, govde: {'user_id': 'u2'}));
    expect(baska['tokens'], isNotNull);
  });

  test('açık giriş yöntemlerinin kimlikleri oturum istemeden okunur', () async {
    expect(await oku(await gonder('GET', 'providers')), {'google': ['g-web'], 'apple': ['a-web']});
  });

  test('çıkıştan sonra eski çerez işe yaramaz', () async {
    final cerez = await girisYap();
    final c = await gonder('POST', 'logout', cerez: cerez);
    expect(c.headers['set-cookie'], contains('Max-Age=0'));
    expect((await gonder('GET', 'me', cerez: cerez)).statusCode, 401);
  });

  test('listede olmayan ya da boş köken reddedilir', () async {
    final cerez = await girisYap();
    for (final k in [null, 'null', '*', 'https://kotu.example', '$_site.kotu.example']) {
      final c = await gonder('POST', 'session', cerez: cerez, govde: {}, koken: k);
      expect(c.statusCode, 403, reason: '$k');
      expect(c.headers.containsKey('access-control-allow-credentials'), isFalse, reason: '$k');
    }
  });

  test("'*' ayarı çerezli isteğe izin vermez", () {
    expect(isListedOrigin(_site, '*'), isFalse);
    expect(isListedOrigin(_site, izinli), isTrue);
  });

  test('askıdaki hesap ve süresi dolmuş oturum açılmaz', () async {
    final cerez = await girisYap();
    db.askida = true;
    expect((await gonder('POST', 'session', cerez: cerez, govde: {})).statusCode, 403);
    db.askida = false;
    for (final s in db.jetonlar.values) {
      s['expires_at'] = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
    }
    expect((await gonder('GET', 'me', cerez: cerez)).statusCode, 401);
  });

  test('biçimi bozuk çerez başlığa geri yazılmaz', () async {
    final c = await gonder('GET', 'me', cerez: 'fca_web=<script>');
    expect(c.statusCode, 401);
    expect(c.headers.containsKey('set-cookie'), isFalse);
  });

  test('kullanılan oturumun süresi uzar', () async {
    final cerez = await girisYap();
    db.jetonlar.values.single['expires_at'] = DateTime.now().toUtc().add(const Duration(days: 3));
    await gonder('GET', 'me', cerez: cerez);
    expect((db.jetonlar.values.single['expires_at'] as DateTime).difference(DateTime.now().toUtc()).inDays,
        greaterThan(27));
  });
}
