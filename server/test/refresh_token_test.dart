import 'dart:convert';

import 'package:futbol_card_server/auth/jwt_service.dart';
import 'package:futbol_card_server/auth/social_token_verifier.dart';
import 'package:futbol_card_server/db/database.dart';
import 'package:futbol_card_server/routes/auth_routes.dart';
import 'package:futbol_card_server/utils/middlewares.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _Db implements Database {
  Map<String, dynamic>? kayit;
  final sorgular = <String>[];
  @override
  Future<Map<String, dynamic>?> queryOne(String sql, {Map<String, dynamic>? params}) async => kayit;
  @override
  Future<List<Map<String, dynamic>>> query(String sql, {Map<String, dynamic>? params}) async {
    sorgular.add(sql);
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _Db db;
  late Handler uc;
  final simdi = DateTime.now().toUtc();

  setUp(() {
    db = _Db();
    uc = errorHandler()(authRoutes(db, JwtService(),
        socialVerifier: SocialTokenVerifier(googleClientIds: const {}, appleClientIds: const {})).call);
  });

  Map<String, dynamic> satir({DateTime? yenilendi, bool askida = false}) => {
        'id': 'r1',
        'user_id': 'u1',
        'username': 'oyuncu',
        'expires_at': simdi.add(const Duration(days: 3)),
        'revoked_at': yenilendi,
        'is_banned': askida,
        'ban_reason': null,
      };

  Future<int> gonder(String yol) async => (await uc(Request('POST', Uri.parse('http://x/$yol'),
          body: jsonEncode({'refresh_token': 'jeton'}))))
      .statusCode;

  test('geçerli jeton yenilenir', () async {
    db.kayit = satir();
    expect(await gonder('refresh'), 200);
  });

  test('cevabı kaybolan yenileme kısa süre içinde tekrarlanabilir', () async {
    db.kayit = satir(yenilendi: simdi.subtract(const Duration(seconds: 30)));
    expect(await gonder('refresh'), 200);
  });

  test('pencere geçince eski jeton reddedilir', () async {
    db.kayit = satir(yenilendi: simdi.subtract(const Duration(minutes: 3)));
    expect(await gonder('refresh'), 401);
  });

  test('askıdaki hesap yenileyemez', () async {
    db.kayit = satir(askida: true);
    expect(await gonder('refresh'), 403);
  });

  test('çıkışta jeton silinir (tekrar penceresine girmez)', () async {
    expect(await gonder('logout'), 200);
    expect(db.sorgular.single, contains('delete from refresh_tokens'));
  });
}
