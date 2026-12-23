import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/features/cup/weekend_cup.dart';
import 'package:futbol_card/features/profile/domain/achievements.dart';
import 'package:futbol_card/ui_v21/screens/cup/v21_cup_screen.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_cup_strip.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_match_result.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import 'v21_test_support.dart';

/// Sunucunun gerçek cevabının biçimi (100_weekend_cup.sql)
Map<String, dynamic> _durum({bool acik = true, bool canli = true, int kazanilan = 0, String? mac, bool rozet = false}) => acik
    ? {
        'open': true, 'badge': rozet, 'live': canli,
        'starts_at': canli ? '2027-01-09T00:00:00+03:00' : '2027-01-16T00:00:00+03:00',
        'ends_at': canli ? '2027-01-11T00:00:00+03:00' : '2027-01-18T00:00:00+03:00',
        'server_time': '2027-01-09T13:00:00+03:00', 'stage_won': kazanilan, 'stages': 3, 'match_id': mac,
        'cards': kazanilan == 3 ? null : [
          for (final (i, p) in ['GK', 'DEF', 'DEF', 'DEF', 'DEF', 'MID', 'MID', 'MID', 'MID', 'FWD', 'FWD'].indexed)
            {'slug': 'kart-$i', 'name': 'Hazır Oyuncu $i', 'position': p, 'tier': 'bronze', 'power': 50 + i},
        ],
      }
    : {'open': false, 'badge': rozet};

class _Api implements CupApi {
  Map<String, dynamic> durum = _durum();
  AppException? durumHatasi;
  AppException? hata;
  int baslama = 0;

  @override
  Future<CupState> state() async => durumHatasi != null ? throw durumHatasi! : CupState.fromJson(durum);

  @override
  Future<MatchFindResult> start() async {
    baslama++;
    if (hata != null) throw hata!;
    return const MatchFindResult(status: MatchmakingStatus.matched, matchId: 'm9');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _Api api;
  setUpAll(loadV21Fonts);
  setUp(() => api = _Api());
  tearDown(() => AppLanguageController.instance.value = AppLanguage.tr);

  Future<void> ac(WidgetTester t, {Size boyut = const Size(360, 640), double yazi = 1, Widget? ana}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    final r = GoRouter(initialLocation: ana == null ? AppRoutes.weekendCup : AppRoutes.home, routes: [
      GoRoute(path: AppRoutes.weekendCup, builder: (_, _) => V21CupScreen(debugApi: api)),
      GoRoute(path: AppRoutes.home, builder: (_, _) => Scaffold(body: ana ?? const Text('ANA SAYFA'))),
      GoRoute(path: AppRoutes.matchWithId('m9'), builder: (_, _) => const Text('MAÇ m9')),
    ]);
    await t.pumpWidget(MaterialApp.router(
      routerConfig: r,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), disableAnimations: true), child: w!),
    ));
    await t.pumpAndSettle();
  }

  Future<void> oyna(WidgetTester t) async {
    final hedef = find.byKey(const Key('kupa-oyna'));
    await t.scrollUntilVisible(hedef, 120, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(hedef);
    await t.pumpAndSettle();
    await t.tap(hedef);
    await t.pumpAndSettle();
  }

  testWidgets('bölümler, kalan süre ve oyna: maça gider', (t) async {
    api.durum = _durum(kazanilan: 1);
    await ac(t);
    expect(find.text('Bitmesine 1 gün 11 saat var'), findsOneWidget);
    expect(find.text('KAZANILDI'), findsOneWidget);
    expect(find.text('SIRADAKİ'), findsOneWidget);
    expect(find.text('KİLİTLİ'), findsOneWidget);
    await oyna(t);
    expect(api.baslama, 1);
    expect(find.text('MAÇ m9'), findsOneWidget);
  });

  testWidgets('yarım kalan maça dönülür; süre bitse de', (t) async {
    api.durum = _durum(canli: false, mac: 'm9');
    await ac(t);
    expect(find.text('MAÇA DÖN'), findsOneWidget);
    await oyna(t);
    expect(find.text('MAÇ m9'), findsOneWidget);
  });

  testWidgets('ekran açıkken süre biterse sıradaki etkinlik gösterilir', (t) async {
    await ac(t);
    api
      ..hata = const AppException(message: 'x', type: AppErrorType.gameRule)
      ..durum = _durum(canli: false);
    await oyna(t);
    expect(find.text('Sıradaki etkinliğe 6 gün 11 saat var'), findsOneWidget);
    expect(find.byKey(const Key('kupa-oyna')), findsNothing);
  });

  testWidgets('bağlantı koparsa düğme geri gelir, yeniden denenir', (t) async {
    await ac(t);
    api.hata = AppException.network();
    await oyna(t);
    expect(find.text('Maç başlatılamadı. Bağlantını kontrol edip yeniden dene.'), findsOneWidget);
    api.hata = null;
    await oyna(t);
    expect(find.text('MAÇ m9'), findsOneWidget);
  });

  testWidgets('üç bölüm bitince düğme yok, rozet yazısı var', (t) async {
    api.durum = _durum(kazanilan: 3, rozet: true);
    await ac(t);
    expect(find.text('KAZANILDI'), findsNWidgets(3));
    expect(find.text('Bronz Kupası rozeti senin. Profilinde görünür.'), findsOneWidget);
    expect(find.byKey(const Key('kupa-oyna')), findsNothing);
  });

  testWidgets('kapalı etkinlik ve açılış hatası', (t) async {
    api.durum = _durum(acik: false);
    await ac(t);
    expect(find.text('ETKİNLİK KAPALI'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    api.durumHatasi = AppException.network();
    await ac(t);
    expect(find.byKey(const Key('kupa-oyna')), findsNothing);
    expect(find.text('ETKİNLİK KAPALI'), findsNothing);
  });

  for (final dil in AppLanguage.values) {
    for (final (boyut, yazi) in [(const Size(320, 568), 1.2), (const Size(430, 932), 1.0), (const Size(1280, 800), 1.2)]) {
      testWidgets('${dil.name} ${boyut.width.toInt()}x${boyut.height.toInt()} yazı $yazi taşmaz', (t) async {
        AppLanguageController.instance.value = dil;
        await ac(t, boyut: boyut, yazi: yazi);
        final liste = find.byType(Scrollable).first;
        for (var i = 0; i < 8; i++) {
          await t.drag(liste, const Offset(0, -300));
          await t.pumpAndSettle();
        }
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('şerit: kapalıyken ve hafta içi yer kaplamaz, açıkken ekrana götürür', (t) async {
    for (final d in [_durum(acik: false), _durum(canli: false)]) {
      api.durum = d;
      await ac(t, ana: V21CupStrip(scale: 1, debugApi: api));
      expect(find.byKey(const Key('kupa-ac')), findsNothing);
      expect(t.getSize(find.byType(V21CupStrip)).height, 0);
      await t.pumpWidget(const SizedBox.shrink());
    }
    api.durum = _durum(canli: false, mac: 'm9');
    await ac(t, ana: V21CupStrip(scale: 1, debugApi: api));
    expect(find.text('Yarım kalan maçın var'), findsOneWidget);
    await t.tap(find.byKey(const Key('kupa-ac')));
    await t.pumpAndSettle();
    expect(find.byType(V21CupScreen), findsOneWidget);
  });

  test('sonuç düğmesi: kazanan sıradaki bölüme, kaybeden tekrara', () {
    MatchResultSummary s(int b, bool k) => MatchResultSummary(matchId: 'm', mode: 'training', cupStage: b, didIWin: k);
    expect(newMatchLabel(s(1, true)), 'SIRADAKİ BÖLÜM');
    expect(newMatchLabel(s(3, true)), 'KUPAYA DÖN');
    expect(newMatchLabel(s(2, false)), 'YENİDEN DENE');
    expect(newMatchLabel(const MatchResultSummary(matchId: 'm', mode: 'training')), 'YENİ MAÇ');
  });

  test('rozet yalnız etkinlik biliniyorsa listelenir', () {
    bool? r(bool? k) => Achievement.evaluate(null, null, bronzeCup: k).where((a) => a.id == 'bronz_kupa').firstOrNull?.isUnlocked;
    expect([r(null), r(false), r(true)], [null, false, true]);
  });
}
