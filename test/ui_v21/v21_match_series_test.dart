import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/features/chests/presentation/viewmodel/chests_view_model.dart';
import 'package:futbol_card/features/events/match_series.dart';
import 'package:futbol_card/features/home/presentation/viewmodel/home_view_model.dart';
import 'package:futbol_card/features/hub/arena_hub.dart';
import 'package:futbol_card/features/leaderboard/domain/repositories/leaderboard_repository.dart';
import 'package:futbol_card/features/leaderboard/presentation/viewmodel/leaderboard_view_model.dart';
import 'package:futbol_card/features/season/presentation/viewmodel/season_view_model.dart';
import 'package:futbol_card/ui_v21/screens/events/v21_match_series_screen.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_home_screen.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_leaderboard_screen.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_match_result.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/sahte_sezon.dart';
import '../goldens/sahte_veri.dart';
import 'v21_test_support.dart';

const _kartlar = [
  {'slug': 'k1', 'name': 'Kaleci', 'position': 'GK', 'tier': 'gold', 'power': 80},
  {'slug': 'k2', 'name': 'Defans', 'position': 'DEF', 'tier': 'gold', 'power': 82},
  {'slug': 'k3', 'name': 'Orta Saha', 'position': 'MID', 'tier': 'gold', 'power': 84},
  {'slug': 'k4', 'name': 'Forvet', 'position': 'FWD', 'tier': 'gold', 'power': 86},
];
const _modlar = ['lightning', 'full_energy', 'raw_power', 'mixed', 'frenzy', 'legends', 'bronze_cup'];

/// 107_match_series.sql cevabının biçimi. [puanlar]: oynanan maçlar (null: sürüyor)
Map<String, dynamic> _seri(List<int?> puanlar, {String? matchId, String? odul}) => {
  'reward_status': ?odul,
  'open': true, 'reward_coins': 100, 'week': '2027-01-04', 'server_time': '2027-01-05T10:00:00Z', 'ends_at': '2027-01-10T21:00:00Z',
  'matches': [
    for (var i = 0; i < 10; i++)
      {'slot': i + 1, 'mode': _modlar[i % 7], 'played': i < puanlar.length, 'points': i < puanlar.length ? puanlar[i] : null},
  ],
  'match_id': matchId, 'cards': puanlar.length < 10 ? _kartlar : <Object>[],
};

Map<String, dynamic> _sira({bool listede = true}) => {
  'players': 120, 'me': {'place': listede ? 2 : 84, 'score': 250, 'played': 4},
  'top': [
    {'id': 'u1', 'username': 'cok_uzun_kullanici_adi_1', 'place': 1, 'score': 900, 'played': 10, 'me': false},
    {'id': 'u2', 'username': 'testoyuncu', 'place': 2, 'score': 250, 'played': 4, 'me': listede},
    {'id': 'u3', 'username': 'oyuncu_3', 'place': 2, 'score': 250, 'played': 3, 'me': false},
  ],
};

class _Api implements ApiClient {
  Map<String, dynamic> seri = _seri([100, 0, 50, 100]);
  Map<String, dynamic>? sira = _sira();
  AppException? hata;
  int baslatma = 0;

  @override
  dynamic noSuchMethod(Invocation i) {
    final yol = i.positionalArguments.first as String;
    if (i.memberName == #post) {
      expect(yol, '/match-series/start');
      baslatma++;
      return hata != null
          ? Future<Map<String, dynamic>>.error(hata!)
          : Future.value(<String, dynamic>{'status': 'matched', 'match_id': 'm9', 'mode': 'training'});
    }
    return switch (yol) {
      '/match-series' => Future.value(seri),
      '/match-series/ranking' => sira == null ? Future<Map<String, dynamic>>.error(AppException.network()) : Future.value(sira!),
      '/match-series/ranking?last=1' => Future.value(<String, dynamic>{'players': 0, 'me': null, 'top': <Object>[]}),
      '/daily-match' => Future.value(<String, dynamic>{
        'open': true, 'day': '2027-01-04', 'mode': 'lightning', 'server_time': '2027-01-04T10:00:00Z',
        'ends_at': '2027-01-04T21:00:00Z', 'won_today': false, 'week_days': <int>[], 'week': _modlar, 'match_id': null,
        'cards': _kartlar, 'reward_coins': 50,
      }),
      '/economy/config' => Future.value(<String, dynamic>{'flags': {'arena_hub_v1': true}}),
      '/cup' => Future.value(<String, dynamic>{
        'open': true, 'badge': false, 'live': true, 'starts_at': '2027-01-08T21:00:00Z', 'ends_at': '2027-01-10T21:00:00Z',
        'server_time': '2027-01-09T10:00:00Z', 'stage_won': 1, 'stages': 3, 'match_id': null, 'cards': _kartlar,
      }),
      _ => Future<Map<String, dynamic>>.error(AppException.network()),
    };
  }
}

void main() {
  late SessionManager session;
  late _Api api;
  String? gidilen;

  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    session = await goldenSession();
    api = _Api();
    gidilen = null;
    getIt
      ..registerSingleton<ApiClient>(api)
      ..registerSingleton<LeaderboardRepository>(GoldenLeaderboardRepo())
      ..registerFactory<LeaderboardViewModel>(() => LeaderboardViewModel(getIt<LeaderboardRepository>(), session))
      ..registerFactory<HomeViewModel>(() => HomeViewModel(GoldenLeaderboardRepo(), GoldenMatchRepo(), GoldenDeckRepo()))
      ..registerFactory<ChestsViewModel>(() => ChestsViewModel(GoldenChestRepo(), clock: () => kGoldenServerTime))
      ..registerFactory<SeasonViewModel>(() => SeasonViewModel(GoldenSeasonRepo()));
    ArenaHub.enabled.value = true;
  });
  tearDown(() {
    ArenaHub.enabled.value = false;
    ArenaHub.seasonBadge.value = 0;
    AppLanguageController.instance.value = AppLanguage.tr;
  });

  Future<void> kur(WidgetTester t, Size boyut, Widget ekran) async {
    t.view.physicalSize = boyut;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => RepaintBoundary(key: const Key('ekran'), child: ekran))],
      errorBuilder: (_, s) {
        gidilen = s.uri.path;
        return const SizedBox();
      },
    );
    await t.pumpWidget(
      ChangeNotifierProvider<SessionManager>.value(
        value: session,
        child: MaterialApp.router(debugShowCheckedModeBanner: false, theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await t.runAsync(() async {
      for (final a in V21Assets.all) {
        await precacheImage(AssetImage(a), t.element(find.byKey(const Key('ekran'))));
      }
    });
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Finder kaydirici() => find
      .byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical)
      .hitTestable()
      .first;

  Future<void> dokun(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) await t.scrollUntilVisible(f, 200, scrollable: kaydirici());
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> gorsel(String ad, Size boyut) async {
    if (v21GoldenSkipReason != null) return;
    if (!kV21GoldenSizes.contains(boyut)) return;
    await expectLater(find.byKey(const Key('ekran')), matchesGoldenFile('goldens/v21_${ad}_${v21SizeName(boyut)}.png'));
  }

  for (final boyut in kV21AllSizes) {
    testWidgets('maç serisi ${v21SizeName(boyut)} taşmaz', (t) async {
      await kur(t, boyut, const V21MatchSeriesScreen());
      expect(t.takeException(), isNull);
      await gorsel('series', boyut);
      for (var i = 0; i < 5; i++) {
        await t.drag(kaydirici(), const Offset(0, -500));
        await t.pump(const Duration(milliseconds: 500));
        expect(t.takeException(), isNull);
      }
      await gorsel('series_alt', boyut);
    });
    testWidgets('üç etkinlikli ana sayfa ${v21SizeName(boyut)} taşmaz', (t) async {
      await kur(t, boyut, const V21HomeScreen());
      expect(t.takeException(), isNull);
      await gorsel('series_home', boyut);
    });
  }

  testWidgets('İngilizce ve biten hafta taşmaz', (t) async {
    AppLanguageController.instance.value = AppLanguage.en;
    await kur(t, const Size(320, 568), const V21MatchSeriesScreen());
    expect(find.text('PLAY MATCH 5'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  const telefon = Size(390, 844);

  testWidgets('sıradaki maç başlar', (t) async {
    await kur(t, telefon, const V21MatchSeriesScreen());
    expect(find.text('5. MAÇI OYNA'), findsOneWidget);
    expect(find.text('250 puan'), findsOneWidget);
    await dokun(t, find.byKey(const Key('seri-oyna')));
    expect(api.baslatma, 1);
    expect(gidilen, AppRoutes.matchWithId('m9'));
  });

  testWidgets('yarım maç: MAÇA DÖN, sıradaki maçın kartları gösterilmez', (t) async {
    api.seri = _seri([100, null], matchId: 'm2');
    await kur(t, telefon, const V21MatchSeriesScreen());
    expect(find.text('MAÇA DÖN'), findsOneWidget);
    expect(find.textContaining('MAÇ 2/10'), findsOneWidget);
    expect(find.text('HAZIR KADRON'), findsNothing);
  });

  testWidgets('on maç bitince düğme yok; bağlantı ve kural hatası', (t) async {
    api.hata = const AppException(message: 'ağ', type: AppErrorType.network);
    await kur(t, telefon, const V21MatchSeriesScreen());
    await dokun(t, find.byKey(const Key('seri-oyna')));
    expect(find.textContaining('Maç başlatılamadı'), findsOneWidget);
    // Başka cihazda bitirmiş: sunucu reddeder, sayfa yenilenir
    api
      ..hata = const AppException(message: 'bitti', type: AppErrorType.gameRule)
      ..seri = _seri(List.filled(10, 100));
    await dokun(t, find.byKey(const Key('seri-oyna')));
    expect(find.text('HAFTA TAMAM'), findsOneWidget);
    expect(find.byKey(const Key('seri-oyna')), findsNothing);
    expect(find.text('1.000 puan').evaluate().length + find.text('1000 puan').evaluate().length, 1);
  });

  testWidgets('sıralama: listede olmayan oyuncu kendini görür, geçen hafta, hata', (t) async {
    api.sira = _sira(listede: false);
    await kur(t, telefon, const V21MatchSeriesScreen());
    await t.scrollUntilVisible(find.text('Sen'), 200, scrollable: kaydirici());
    await dokun(t, find.byKey(const Key('seri-gecen-hafta')));
    expect(find.text('Geçen hafta seriye katılan olmadı.', skipOffstage: false), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    api.sira = null;
    await kur(t, telefon, const V21MatchSeriesScreen());
    await t.scrollUntilVisible(find.text('TEKRAR DENE'), 200, scrollable: kaydirici());
    api.sira = _sira();
    await dokun(t, find.text('TEKRAR DENE'));
    expect(find.text('testoyuncu (sen)', skipOffstage: false), findsOneWidget);
  });

  testWidgets('ana sayfa, mod listesi ve sıralama seriyi açar', (t) async {
    await kur(t, telefon, const V21HomeScreen());
    expect(find.byKey(const Key('etkinlik-seridi')), findsOneWidget);
    await dokun(t, find.byKey(const Key('etkinlik-seri')));
    expect(gidilen, AppRoutes.matchSeries);
    await t.pumpWidget(const SizedBox());
    gidilen = null;
    await kur(t, telefon, const V21HomeScreen());
    await dokun(t, find.byKey(const Key('kisayol-modlar')));
    await dokun(t, find.byKey(const Key('mod-seri')));
    expect(gidilen, AppRoutes.matchSeries);
    await t.pumpWidget(const SizedBox());
    gidilen = null;
    await kur(t, telefon, const V21LeaderboardScreen());
    await dokun(t, find.byKey(const Key('siralama-seri')));
    expect(gidilen, AppRoutes.matchSeries);
  });

  testWidgets('kapalıyken hiçbir yerde görünmez', (t) async {
    api.seri = {'open': false};
    await kur(t, telefon, const V21HomeScreen());
    expect(find.byKey(const Key('etkinlik-seri')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await kur(t, telefon, const V21LeaderboardScreen());
    expect(find.byKey(const Key('siralama-seri')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await kur(t, telefon, const V21MatchSeriesScreen());
    expect(find.text('ETKİNLİK KAPALI'), findsOneWidget);
  });

  testWidgets('100 altın satırı: seri sürerken, bitince, eski sunucuda', (t) async {
    await kur(t, telefon, const V21MatchSeriesScreen());
    expect(find.text('On maçı da oynayana 100 altın'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    api.seri = _seri(List.filled(10, 0), odul: 'paid');
    await kur(t, telefon, const V21MatchSeriesScreen());
    expect(find.text('100 altın hesabına eklendi'), findsOneWidget);
    // 118: on maçı da bırakana altın yok; "işleniyor" denmez
    await t.pumpWidget(const SizedBox());
    api.seri = _seri(List.filled(10, 0), odul: 'forfeited');
    await kur(t, telefon, const V21MatchSeriesScreen());
    expect(find.text('On maçı da bıraktın: altın verilmedi'), findsOneWidget);
    expect(find.textContaining('işleniyor'), findsNothing);
    // Hak edildi ama ödeme doğrulanmadı; durum göndermeyen eski sunucu da böyle
    for (final odul in ['pending', null]) {
      await t.pumpWidget(const SizedBox());
      api.seri = _seri(List.filled(10, 0), odul: odul);
      await kur(t, telefon, const V21MatchSeriesScreen());
      expect(find.text('Ödülün işleniyor: 100 altın'), findsOneWidget);
      expect(find.textContaining('eklendi'), findsNothing);
    }
    await t.pumpWidget(const SizedBox());
    api.seri = _seri([])..remove('reward_coins');
    await kur(t, telefon, const V21MatchSeriesScreen());
    expect(find.byKey(const Key('seri-odul')), findsNothing);
  });

  // Dizüstü ve büyük ekran: etkinlikler alt alta, görevler ve liderler görünür
  for (final boyut in const [Size(1280, 720), Size(1366, 768), Size(1920, 1080)]) {
    testWidgets('geniş ana sayfa üç sütun ${v21SizeName(boyut)}', (t) async {
      ArenaHub.socialBadge.value = 2;
      addTearDown(() => ArenaHub.socialBadge.value = 0);
      await kur(t, boyut, const V21HomeScreen());
      expect(find.byKey(const Key('etkinlik-seridi')), findsNothing);
      double x(String k) => t.getCenter(find.byKey(Key(k))).dx;
      expect(x('etkinlik-gunun-maci'), x('etkinlik-seri'));
      expect(x('etkinlik-seri'), x('etkinlik-kupa'));
      expect(x('ana-gorevler'), lessThan(x('kisayol-modlar')));
      expect(x('sosyal-en-iyiler'), greaterThan(x('kisayol-modlar')));
      // İçerik boş alanın en az dörtte üçünü kullanır
      expect(t.getRect(find.byKey(const Key('sosyal-en-iyiler'))).right - t.getRect(find.byKey(const Key('ana-gorevler'))).left,
          greaterThan((boyut.width - V21Metrics.sideNavWidth) * 0.75));
      expect(find.descendant(of: find.byType(V21SideNavigation), matching: find.text('2')), findsOneWidget);
      await dokun(t, find.byKey(const Key('etkinlik-kupa')));
      expect(gidilen, AppRoutes.weekendCup);
    });
  }

  test('büyük ölçek yalnız yeni düzende ve büyük pencerede', () {
    const buyuk = Size(1920, 1080);
    expect(V21Scale.forSize(buyuk).s, 1.1);
    expect(V21Scale.forSize(buyuk, roomy: true).s, 1.4);
    for (final b in kV21AllSizes) {
      final (eski, yeni) = (V21Scale.forSize(b), V21Scale.forSize(b, roomy: true));
      expect(yeni.s, greaterThanOrEqualTo(eski.s));
      expect(yeni.wideWidth, lessThanOrEqualTo(b.width - (yeni.isExpanded ? V21Metrics.sideNavWidth : 0)));
      if (!yeni.isExpanded) expect((yeni.s, yeni.contentWidth, yeni.wideWidth), (eski.s, eski.contentWidth, eski.contentWidth));
    }
  });

  test('tanınmayan kural sayfayı bozmaz; sonuç düğmesi', () {
    final j = _seri([]);
    (j['matches'] as List)[0]['mode'] = 'yeni_kural';
    final s = MatchSeriesState.fromJson(j);
    expect((s.open, s.next!.mode, s.line), (true, null, 'Sıradaki: MAÇ · 0 puanın var'));
    MatchResultSummary r(int n) => MatchResultSummary(matchId: 'm', mode: 'training', seriesSlot: n, seriesPoints: 0);
    expect(newMatchLabel(r(3)), 'SERİYE DEVAM');
    expect(newMatchLabel(r(10)), 'SERİYE DÖN');
  });
}
