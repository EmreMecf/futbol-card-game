import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/router/app_router.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/features/friends/friend_rematch.dart';
import 'package:futbol_card/ui_v21/screens/arena/v21_arena_screen.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_match_result.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/sahte_veri.dart';
import 'v21_test_support.dart';

/// Sunucunun gerçek cevabının biçimi (102_friend_rematch.sql)
Map<String, dynamic> _j(String status, {bool benim = false, bool burada = true, int mac = 1, int w = 1, int l = 0, int? sn}) => {
  'open': true, 'status': status, 'game': mac, 'max_games': 3,
  'series': {'wins': w, 'losses': l, 'draws': 0},
  'opponent': 'uzun_kullanici_adi20', 'mine': benim, 'opponent_here': burada, 'seconds_left': sn,
};
const _basladi = {'open': true, 'status': 'started', 'match_id': 'm2'};
final _ag = AppException.network();

class _Api implements FriendRematchGateway {
  Object durum = _j('open');
  Object? istek;
  Object? kapat;
  int soru = 0, istendi = 0, kapandi = 0;

  FriendRematch _ver(Object o) => o is Map<String, dynamic> ? FriendRematch.fromJson(o) : throw o;
  @override
  Future<FriendRematch> state() async {
    soru++;
    return _ver(durum);
  }

  @override
  Future<FriendRematch> request() async {
    istendi++;
    return _ver(istek ?? _j('pending', benim: true, sn: 60));
  }

  @override
  Future<FriendRematch> close() async {
    kapandi++;
    return _ver(kapat ?? _j('closed', benim: true));
  }
}

const _sonuc = MatchResultSummary(matchId: 'm1', myScore: 7, opponentScore: 4, didIWin: true, mode: 'friendly', cardTransfer: false);

void main() {
  late _Api api;
  late List<String> gidilen;
  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    api = _Api();
    gidilen = [];
  });
  tearDown(() => AppLanguageController.instance.value = AppLanguage.tr);

  Future<void> ac(WidgetTester t, {Size boyut = const Size(320, 568), MatchResultSummary sonuc = _sonuc, double yazi = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(yazi)),
        child: w!,
      ),
      home: V21MatchResultView(
        result: sonuc,
        onClose: () => gidilen.add('ana'),
        onNewMatch: () => gidilen.add('yeni'),
        onRematch: gidilen.add,
        debugRematch: api,
      ),
    ));
    await t.pump();
    await t.pump();
  }

  Future<void> yokla(WidgetTester t) async {
    await t.pump(const Duration(seconds: 2));
    await t.pump();
  }

  Future<void> bitir(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 3));
  }

  testWidgets('iste, bekle, rakip kabul edince yeni maça bir kez geç', (t) async {
    await ac(t);
    expect(find.text('RÖVANŞ · MAÇ 1/3 · SERİ 1-0'), findsOneWidget);
    await t.tap(find.byKey(const Key('rovans-iste')));
    await t.pump();
    await t.pump();
    expect(find.text('uzun_kullanici_adi20 bekleniyor… 60 sn'), findsOneWidget);
    expect(find.byKey(const Key('rovans-iste')), findsNothing);
    api.durum = _basladi;
    await yokla(t);
    await yokla(t);
    expect(gidilen, ['m2']);
    await bitir(t);
    expect((api.istendi, api.kapandi), (1, 0), reason: 'kurulan maç kapatılmaz');
  });

  testWidgets('gelen istek: kabul yeni maça geçirir', (t) async {
    api.durum = _j('pending', sn: 41);
    api.istek = _basladi;
    await ac(t);
    expect(find.text('uzun_kullanici_adi20 rövanş istiyor! 41 sn'), findsOneWidget);
    await t.tap(find.byKey(const Key('rovans-kabul')));
    await t.pump();
    expect(gidilen, ['m2']);
    await bitir(t);
  });

  testWidgets('ret ve rakibin reddi: düğme kalmaz, sorma durur', (t) async {
    api.durum = _j('pending', sn: 41);
    await ac(t);
    await t.tap(find.byKey(const Key('rovans-reddet')));
    await t.pump();
    await t.pump();
    expect(find.text('Rövanşı kapattın.'), findsOneWidget);
    final n = api.soru;
    await yokla(t);
    expect(api.soru, n);
    await bitir(t);

    api = _Api()..durum = _j('closed');
    await ac(t);
    expect(find.text('uzun_kullanici_adi20 rövanşa devam etmiyor.'), findsOneWidget);
    expect(find.byKey(const Key('rovans-iste')), findsNothing);
    await bitir(t);
    expect(api.kapandi, 0);
  });

  testWidgets('süre aşımı: yeniden istenebilir', (t) async {
    api.durum = _j('expired', benim: true);
    await ac(t);
    expect(find.text('YENİDEN İSTE'), findsOneWidget);
    await t.tap(find.byKey(const Key('rovans-iste')));
    await t.pump();
    expect(api.istendi, 1);
    await bitir(t);
  });

  testWidgets('bağlantı: benimki koparsa durum kalır, rakibinki koparsa kabul kapalı', (t) async {
    await ac(t);
    api.durum = _ag;
    await yokla(t);
    expect(find.text('Bağlantı kesildi, yeniden deneniyor.'), findsOneWidget);
    expect(find.byKey(const Key('rovans-iste')), findsOneWidget);
    api.durum = _j('pending', burada: false, sn: 30);
    await yokla(t);
    expect(find.text('Bağlantı kesildi, yeniden deneniyor.'), findsNothing);
    expect(find.textContaining('bağlantısı koptu'), findsOneWidget);
    await t.tap(find.byKey(const Key('rovans-kabul')), warnIfMissed: false);
    await t.pump();
    expect(api.istendi, 0);
    await bitir(t);
  });

  testWidgets('kabulün cevabı kaybolursa gerçek durum sorulur ve maça geçilir', (t) async {
    api.durum = _j('pending', sn: 41);
    await ac(t);
    api.istek = _ag;
    api.durum = _basladi;
    await t.tap(find.byKey(const Key('rovans-kabul')));
    await t.pump();
    await t.pump();
    expect(gidilen, ['m2']);
    await bitir(t);
  });

  testWidgets('kural hatası gösterilir, istek ekranı bozmaz', (t) async {
    await ac(t);
    api.istek = const AppException(message: 'Rövanş için önce kadronu tamamla.', type: AppErrorType.gameRule);
    await t.tap(find.byKey(const Key('rovans-iste')));
    await t.pump();
    await t.pump();
    expect(find.text('Rövanş için önce kadronu tamamla.'), findsOneWidget);
    await yokla(t);
    expect(find.text('Rövanş için önce kadronu tamamla.'), findsOneWidget);
    await bitir(t);
  });

  testWidgets('ekrandan ayrılınca rakip bir kez haber alır', (t) async {
    await ac(t);
    await t.scrollUntilVisible(find.text('ANA MENÜ'), 100, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('ANA MENÜ'));
    await t.pump();
    await t.tap(find.text('ANA MENÜ'));
    expect((gidilen.join(), api.kapandi), ('ana', 1));
    final n = api.soru;
    await yokla(t);
    expect(api.soru, n);
    await bitir(t);
    expect(api.kapandi, 1);
  });

  testWidgets('kapalı anahtar, eski sunucu ve dostluk dışı maçta panel yok', (t) async {
    for (final d in <Object>[
      {'open': false},
      const AppException(message: 'Yol bulunamadı', type: AppErrorType.gameRule),
    ]) {
      api = _Api()..durum = d;
      await ac(t);
      await yokla(t);
      expect(find.textContaining('RÖVANŞ'), findsNothing);
      expect(api.soru, 1);
      await bitir(t);
      expect(api.kapandi, 0);
    }
    for (final mod in ['ranked', 'training', 'tutorial']) {
      api = _Api();
      await ac(t, sonuc: _sonuc.copyWith(mode: mod));
      expect(api.soru, 0, reason: mod);
      await bitir(t);
    }
  });

  testWidgets('seri sonu ve bütün durumlar her boyutta, TR ve EN, taşmadan', (t) async {
    final durumlar = {
      'open': _j('open'), 'yok': _j('open', burada: false), 'giden': _j('pending', benim: true, sn: 60),
      'gelen': _j('pending', sn: 60), 'kopuk': _j('pending', burada: false, sn: 60), 'expired': _j('expired'),
      'closed': _j('closed'), 'timeout': _j('timeout'), 'k': _j('series_over', mac: 3, w: 2, l: 1),
      'y': _j('series_over', mac: 3, w: 1, l: 2), 'b': _j('series_over', mac: 3, w: 1, l: 1),
    };
    for (final dil in AppLanguage.values) {
      AppLanguageController.instance.value = dil;
      for (final (boyut, yazi) in const [(Size(320, 568), 1.2), (Size(430, 932), 1.0), (Size(1280, 800), 1.0)]) {
        for (final e in durumlar.entries) {
          api = _Api()..durum = e.value;
          await ac(t, boyut: boyut, yazi: yazi);
          expect(t.takeException(), isNull, reason: '$dil $boyut ${e.key}');
          final baslik = find.textContaining(dil == AppLanguage.tr ? 'RÖVANŞ · MAÇ' : 'REMATCH · GAME');
          expect(baslik, findsOneWidget);
          expect(t.getRect(baslik).bottom, lessThan(boyut.height), reason: 'kaydırmadan görünür');
          await bitir(t);
        }
      }
    }
  });

  test('maç adresi ekranı maç kimliğiyle anahtarlar (rövanşta eski maçta kalınmaz)', () async {
    final router = AppRouter(await goldenSession()).router;
    addTearDown(router.dispose);
    final rota = router.configuration.routes.whereType<GoRoute>().firstWhere((r) => r.path.startsWith(AppRoutes.match) && r.path.contains(':matchId'));
    for (final id in ['m1', 'm2']) {
      final s = GoRouterState(
        router.configuration, uri: Uri.parse('/mac/$id'), matchedLocation: '/mac/$id', pathParameters: {'matchId': id},
        pageKey: const ValueKey('x'), fullPath: rota.path,
      );
      final w = rota.builder!(_Yok(), s) as V21ArenaScreen;
      expect((w.key, w.matchId), (ValueKey<String?>(id), id));
    }
  });
}

class _Yok extends Fake implements BuildContext {}
