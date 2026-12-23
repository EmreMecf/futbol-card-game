import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:futbol_card/features/onboarding/academy_progress.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Depo implements TokenStorage {
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Oturum extends SessionManager {
  _Oturum() : super(_Depo());
  @override
  String? get userId => 'u';
}

/// 095: olaylar çevrimdışıyken kaybolmaz, aynı kimlikle bir kez işlenir.
void main() {
  late HttpServer sunucu;
  late List<Map<String, dynamic>> istekler;
  late Map<String, dynamic> durum;
  var acik = true;
  var eskiSunucu = false;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'${AcademyProgress.prefix}u': 0});
    istekler = [];
    durum = {'step': 0, 'exit': null, 'version': 2};
    acik = true;
    eskiSunucu = false;
    sunucu = await HttpServer.bind('127.0.0.1', 0);
    sunucu.listen((r) async {
      final metin = await utf8.decodeStream(r);
      r.response.headers.contentType = ContentType.json;
      if (!acik) {
        r.response.statusCode = 503;
      } else if (r.method == 'POST') {
        final g = jsonDecode(metin) as Map<String, dynamic>;
        istekler.add(g);
        final olay = eskiSunucu ? null : g['event'] as Map<String, dynamic>?;
        if (eskiSunucu && g['step'] == null) {
          r.response.statusCode = 400;
        } else {
          if (olay != null && olay['exit'] == true) durum['exit'] ??= olay['name'];
          if (g['step'] != null) durum['step'] = g['step'];
        }
      }
      r.response.write(jsonEncode(r.response.statusCode == 200 ? (eskiSunucu ? {'step': durum['step']} : durum) : {'message': 'x'}));
      await r.response.close();
    });
    dotenv.loadFromString(envString: 'API_BASE_URL=http://127.0.0.1:${sunucu.port}');
    final oturum = _Oturum();
    await oturum.save(tokens: const AuthTokens(accessToken: 'a', refreshToken: 'r'));
    getIt.registerSingleton<SessionManager>(oturum);
    getIt.registerSingleton<ApiClient>(ApiClient(oturum));
  });
  tearDown(() async {
    await getIt.reset();
    await sunucu.close(force: true);
  });

  test('çevrimdışı çıkış akademiye geri zorlamaz; bağlantı gelince bir kez gider', () async {
    acik = false;
    await AcademyProgress.save('u', 4);
    await AcademyProgress.record('u', AcademyEvent.botMatch, 4, exit: true);
    expect(await AcademyProgress.pending('u'), isFalse);
    expect(istekler, isEmpty);

    acik = true;
    final s = await AcademyProgress.load('u');
    expect((s.step, s.exit, s.short, s.pending), (4, 'bot_match', true, false));
    await AcademyProgress.load('u');
    final olaylar = istekler.where((g) => g['event'] != null).toList();
    expect(olaylar, hasLength(1));
    expect((olaylar.single['event'] as Map)['id'], matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });

  test('uzun akademide neden, -1 kaydından önce gönderilir', () async {
    acik = false;
    await AcademyProgress.record('u', AcademyEvent.skipped, 2, exit: true);
    acik = true;
    await AcademyProgress.save('u', AcademyProgress.done);
    expect(istekler.first['event'], isNotNull);
    expect(istekler.last['step'], -1);
    expect((durum['exit'], durum['step']), ('skipped', -1));
  });

  test('sonraki olay ilk çıkış nedenini değiştirmez', () async {
    await AcademyProgress.record('u', AcademyEvent.skipped, 1, exit: true);
    await AcademyProgress.record('u', AcademyEvent.completed, 17, exit: true);
    expect((await AcademyProgress.load('u')).exit, 'skipped');
  });

  test('eski sunucu: tanınmayan olay düşer, adım kaydı sürer, uzun akademi', () async {
    eskiSunucu = true;
    await AcademyProgress.record('u', AcademyEvent.skipped, 1, exit: true);
    await AcademyProgress.save('u', AcademyProgress.done);
    final s = await AcademyProgress.load('u');
    expect((s.step, s.short, s.pending), (-1, false, false));
    expect(istekler.where((g) => g['event'] != null), hasLength(1));
  });
}
