import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/auth/web_session.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Depo extends TokenStorage {
  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {}
  @override
  Future<void> saveUser(Map<String, dynamic> user) async {}
  @override
  Future<void> clear() async {}
}

/// Sunucu: yol -> (durum, gövde). Olmayan yol bağlantı hatası verir.
class _Sunucu implements HttpClientAdapter {
  final cevaplar = <String, (int, Object)>{};
  final istekler = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? s, Future<void>? c) async {
    istekler.add(options);
    final cevap = cevaplar[options.path];
    if (cevap == null) throw DioException.connectionError(requestOptions: options, reason: 'yok');
    return ResponseBody.fromString(jsonEncode(cevap.$2), cevap.$1, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

UserModel _oyuncu(String id) => UserModel(id: id, username: id, email: '$id@x.co');
AuthTokens _jeton(String ad) => AuthTokens(accessToken: 'e-$ad', refreshToken: 'y-$ad');

void main() {
  late SessionManager oturum;
  late _Sunucu sunucu;
  late WebSession web;

  WebSession kur({bool acik = true}) =>
      WebSession(oturum, dio: Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = sunucu, enabled: acik);

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.loadFromString(envString: 'API_BASE_URL=http://x', isOptional: true);
    SharedPreferences.setMockInitialValues({});
    oturum = SessionManager(_Depo());
    sunucu = _Sunucu();
    web = kur();
  });

  Object girisCevabi(String id) => AuthResponse(user: _oyuncu(id), tokens: _jeton(id)).toJson();

  test('sitede açık hesap oyunda da açılır', () async {
    sunucu.cevaplar['/auth/web/session'] = (200, girisCevabi('a'));
    await web.sync();
    expect(oturum.userId, 'a');
    expect(oturum.refreshToken, 'y-a');
  });

  test('sitede başka hesap açıksa o hesaba geçilir, aynıysa jeton değişmez', () async {
    await oturum.save(tokens: _jeton('eski'), user: _oyuncu('a'));
    sunucu.cevaplar['/auth/web/session'] = (200, {'same': true});
    await web.sync();
    expect(oturum.refreshToken, 'y-eski');
    expect(sunucu.istekler.single.data, {'user_id': 'a'});

    sunucu.cevaplar['/auth/web/session'] = (200, girisCevabi('b'));
    await web.sync();
    expect(oturum.userId, 'b');
  });

  test('sitede çıkış yapılınca siteden açılmış oturum oyunda da kapanır', () async {
    sunucu.cevaplar['/auth/web/session'] = (200, girisCevabi('a'));
    await web.sync();
    sunucu.cevaplar['/auth/web/session'] = (401, {});
    await web.sync();
    expect(oturum.isSignedIn, isFalse);
  });

  test('siteden gelmeyen oturum 401 ile kapanmaz', () async {
    await oturum.save(tokens: _jeton('a'), user: _oyuncu('a'));
    sunucu.cevaplar['/auth/web/session'] = (401, {});
    await web.sync();
    expect(oturum.isSignedIn, isTrue);
  });

  test('bağlantı yoksa ya da sunucu eskiyse oturum aynen kalır', () async {
    sunucu.cevaplar['/auth/web/session'] = (200, girisCevabi('a'));
    await web.sync();
    sunucu.cevaplar.clear();
    await web.sync();
    expect(oturum.userId, 'a');
    sunucu.cevaplar['/auth/web/session'] = (404, {});
    await web.sync();
    expect(oturum.userId, 'a');
  });

  test('site oturumu kurulamazsa çerezdeki eski hesap kapatılır', () async {
    await oturum.save(tokens: _jeton('a'), user: _oyuncu('a'));
    sunucu.cevaplar['/auth/web/start'] = (500, {});
    sunucu.cevaplar['/auth/web/logout'] = (200, {});
    await web.link();
    expect(sunucu.istekler.last.path, '/auth/web/logout');
  });

  test('oyunda giriş yapılınca site oturumu aynı hesapla kurulur', () async {
    await oturum.save(tokens: _jeton('a'), user: _oyuncu('a'));
    sunucu.cevaplar['/auth/web/start'] = (200, {});
    await web.link();
    expect(sunucu.istekler.single.data, {'refresh_token': 'y-a'});
  });

  test('oyundan çıkılınca site oturumu da kapanır', () async {
    sunucu.cevaplar['/auth/web/logout'] = (200, {});
    await web.end();
    expect(sunucu.istekler.single.path, '/auth/web/logout');
  });

  test('telefonda hiçbir istek gitmez', () async {
    await oturum.save(tokens: _jeton('a'), user: _oyuncu('a'));
    final telefon = kur(acik: false);
    await telefon.sync();
    await telefon.link();
    await telefon.end();
    expect(sunucu.istekler, isEmpty);
  });
}
