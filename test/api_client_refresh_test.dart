import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:shared_models/shared_models.dart';

class _Depo implements TokenStorage {
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

/// Oyuncu yalnız sunucu jetonu REDDEDERSE giriş ekranına düşer; ağ kesintisi
/// ve sunucu yoğunluğu oturumu kapatmaz.
void main() {
  late HttpServer sunucu;
  late SessionManager oturum;
  late ApiClient api;
  late int yenilemeKodu; // 0: bağlantı cevapsız kopar
  var atildi = false;
  Future<void> Function()? yenilemeSirasinda;
  Future<void> Function()? cevapOncesi;
  var basarili = 0;

  setUp(() async {
    atildi = false;
    yenilemeSirasinda = null;
    cevapOncesi = null;
    basarili = 0;
    sunucu = await HttpServer.bind('127.0.0.1', 0);
    sunucu.listen((r) async {
      await r.drain<void>();
      Object govde = {'message': 'x'};
      if (r.uri.path.endsWith('/auth/refresh')) {
        await yenilemeSirasinda?.call();
        if (yenilemeKodu == 0) {
          (await r.response.detachSocket(writeHeaders: false)).destroy();
          return;
        }
        r.response.statusCode = yenilemeKodu;
        if (yenilemeKodu == 200) {
          govde = {'tokens': const AuthTokens(accessToken: 'yeni', refreshToken: 'yeni-r').toJson()};
        }
      } else {
        final yeni = r.headers.value('authorization') == 'Bearer yeni';
        r.response.statusCode = yeni ? 200 : 401;
        if (yeni) basarili++;
        await cevapOncesi?.call();
      }
      r.response.headers.contentType = ContentType.json;
      r.response.write(jsonEncode(govde));
      await r.response.close();
    });
    dotenv.loadFromString(envString: 'API_BASE_URL=http://127.0.0.1:${sunucu.port}');
    oturum = SessionManager(_Depo());
    await oturum.save(tokens: const AuthTokens(accessToken: 'eski', refreshToken: 'eski-r'));
    api = ApiClient(oturum, onSessionExpired: () => atildi = true);
  });
  tearDown(() => sunucu.close(force: true));

  for (final kod in [0, 429, 500, 503]) {
    test('geçici hata ($kod): oturum açık kalır, bağlantı gelince sürer', () async {
      yenilemeKodu = kod;
      await expectLater(api.get('/me'), throwsA(anything));
      expect(atildi, isFalse);
      expect(oturum.refreshToken, 'eski-r');

      yenilemeKodu = 200;
      await api.get('/me');
      expect(oturum.refreshToken, 'yeni-r');
    });
  }

  for (final kod in [401, 403]) {
    test('sunucu reddederse ($kod): giriş ekranı', () async {
      yenilemeKodu = kod;
      await expectLater(api.get('/me'), throwsA(anything));
      expect(atildi, isTrue);
      expect(oturum.isSignedIn, isFalse);
    });
  }

  test('yenileme sürerken çıkış yapılırsa oturum dirilmez', () async {
    yenilemeKodu = 200;
    yenilemeSirasinda = oturum.clear;
    await expectLater(api.get('/me'), throwsA(anything));
    expect(oturum.isSignedIn, isFalse);
  });

  UserModel oyuncu(String id) => UserModel.fromJson({'id': id, 'username': id, 'email': '$id@test.local', 'created_at': '2026-01-01T00:00:00Z'});

  test('Dio sırasında bekleyen paket isteği yeni hesaba taşınmaz', () async {
    yenilemeKodu = 200;
    final istek = api.postIdempotent('/game/packs/standard/open', anahtar: ApiClient.newIdempotencyKey());
    final sonuc = expectLater(istek, throwsA(anything));
    await oturum.save(tokens: const AuthTokens(accessToken: 'yeni', refreshToken: 'b'), user: oyuncu('burak'));
    await sonuc;
    expect(basarili, 0);
    expect(oturum.userId, 'burak');
  });

  test('hesap değişince eski hesabın isteği yeni jetonla tekrarlanmaz', () async {
    await oturum.save(tokens: const AuthTokens(accessToken: 'eski', refreshToken: 'eski-r'), user: oyuncu('ayse'));
    yenilemeKodu = 200;
    // İstek 401 aldı; yenileme sürerken başka oyuncu girdi ("yeni" sunucuda geçerli jeton)
    yenilemeSirasinda = () => oturum.save(tokens: const AuthTokens(accessToken: 'yeni', refreshToken: 'b'), user: oyuncu('burak'));
    await expectLater(api.post('/game/packs/standard/open'), throwsA(anything));
    expect(basarili, 0);
    expect(oturum.userId, 'burak');
    expect(atildi, isFalse);
  });

  test('eski hesabın geç gelen cevabı yeni oyuncuya verilmez; satın alma cevabı verilir', () async {
    const t = AuthTokens(accessToken: 'yeni', refreshToken: 'r');
    for (final (yol, gelir) in [('/chests/1/open', false), ('/purchases/verify', true)]) {
      await oturum.save(tokens: t, user: oyuncu('ayse'));
      cevapOncesi = () => oturum.save(tokens: t, user: oyuncu('burak'));
      await expectLater(api.post(yol), gelir ? completes : throwsA(anything));
    }
    cevapOncesi = null;
    await expectLater(api.get('/me'), completes);
  });
}
