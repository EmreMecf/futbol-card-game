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

  setUp(() async {
    atildi = false;
    yenilemeSirasinda = null;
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
}
