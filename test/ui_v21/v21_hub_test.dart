import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/core/utils/result.dart';
import 'package:futbol_card/features/chests/presentation/viewmodel/chests_view_model.dart';
import 'package:futbol_card/features/daily/data/daily_service.dart';
import 'package:futbol_card/features/energy/match_energy.dart';
import 'package:futbol_card/features/events/daily_match.dart';
import 'package:futbol_card/features/home/presentation/viewmodel/home_view_model.dart';
import 'package:futbol_card/features/hub/arena_hub.dart';
import 'package:futbol_card/features/season/presentation/viewmodel/season_view_model.dart';
import 'package:futbol_card/features/collection/presentation/viewmodel/collection_view_model.dart';
import 'package:futbol_card/features/deck/presentation/viewmodel/deck_view_model.dart';
import 'package:futbol_card/features/social/social_api.dart';
import 'package:futbol_card/ui_v21/screens/collection/v21_collection_screen.dart';
import 'package:futbol_card/ui_v21/screens/deck/v21_deck_screen.dart';
import 'package:futbol_card/ui_v21/screens/social/v21_social_screens.dart';
import 'package:futbol_card/ui_v21/screens/events/v21_daily_match_screen.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_home_nav.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_home_screen.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_match_result.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/sahte_sezon.dart';
import '../goldens/sahte_veri.dart';
import 'v21_social_test.dart' show FakeSocialApi;
import 'v21_test_support.dart';

const _kartlar = [
  {'slug': 'k1', 'name': 'Kaleci', 'position': 'GK', 'tier': 'gold', 'power': 80},
  {'slug': 'k2', 'name': 'Defans', 'position': 'DEF', 'tier': 'gold', 'power': 82},
  {'slug': 'k3', 'name': 'Orta Saha', 'position': 'MID', 'tier': 'gold', 'power': 84},
  {'slug': 'k4', 'name': 'Forvet', 'position': 'FWD', 'tier': 'gold', 'power': 86},
];

/// 106_daily_match.sql cevabının biçimi
Map<String, dynamic> _gun({bool won = false, String mode = 'lightning', String? matchId, String? odul}) => {
  'reward_status': ?odul,
  'open': true, 'day': '2027-01-04', 'mode': mode, 'server_time': '2027-01-04T10:00:00Z', 'ends_at': '2027-01-04T21:00:00Z',
  'won_today': won, 'week_days': won ? [1] : <int>[],
  'week': ['lightning', 'full_energy', 'raw_power', 'mixed', 'frenzy', 'legends', 'bronze_cup'],
  'match_id': matchId, 'cards': _kartlar, 'reward_coins': 50,
};

/// Günlük sandık bekliyor: ana sayfanın en dolu hali
class _Gunluk implements DailyLoopService {
  @override
  Future<DailyStatus?> status() async => const DailyStatus(enabled: true, streak: 2, chestType: 'silver');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Enerji extends MatchEnergyController {
  _Enerji() : super(MatchEnergyApi(_Api()));
  @override
  MatchEnergy? get value => MatchEnergy(enabled: true, energy: 10, max: 10, serverTime: DateTime.utc(2027, 1, 4));
}

class _Kartlar extends GoldenCollectionRepo {
  @override
  Future<Result<List<CardModel>>> fetchCatalog() async => Failure(AppException.network());
}

class _Api implements ApiClient {
  Map<String, dynamic> gun = _gun();
  AppException? hata;
  int baslatma = 0;

  /// 120: bu kadar başlatma "rakip bekleniyor" döner
  int bekleme = 0;
  final kimlikler = <String>{};
  final iptaller = <String>[];
  String? iptaldeMac;

  /// 123: başlatma isteğindeki günler; [gunBitti] ise sunucu aramayı bitirir
  final gunler = <String?>[];
  bool gunBitti = false;
  Completer<Map<String, dynamic>>? ilkCevap;
  Map<String, dynamic> bayrak = {'arena_hub_v1': true};
  bool kupaAcik = true;

  @override
  dynamic noSuchMethod(Invocation i) {
    final yol = i.positionalArguments.first as String;
    if (i.memberName == #post && yol == '/daily-match/start') {
      baslatma++;
      kimlikler.add((i.namedArguments[#govde] as Map)['search_id'] as String);
      gunler.add((i.namedArguments[#govde] as Map)['day'] as String?);
      if (ilkCevap != null) return ilkCevap!.future;
      if (gunBitti) {
        gunBitti = false;
        return Future.value(<String, dynamic>{'status': 'cancelled', 'match_id': null});
      }
      if (hata == null && baslatma <= bekleme) return Future.value(<String, dynamic>{'status': 'queued', 'match_id': null});
      return hata != null ? Future<Map<String, dynamic>>.error(hata!) : Future.value(<String, dynamic>{'status': 'matched', 'match_id': 'm9', 'mode': 'training'});
    }
    if (i.memberName == #post && yol == '/daily-match/cancel') {
      iptaller.add((i.namedArguments[#govde] as Map)['search_id'] as String);
      return Future.value(<String, dynamic>{'status': iptaldeMac == null ? 'cancelled' : 'matched', 'match_id': iptaldeMac});
    }
    return switch (yol) {
      '/daily-match' => Future.value(gun),
      '/economy/config' => Future.value(<String, dynamic>{'flags': bayrak}),
      '/cup' => Future.value(<String, dynamic>{
        'open': kupaAcik, 'badge': false, 'live': true, 'starts_at': '2027-01-08T21:00:00Z', 'ends_at': '2027-01-10T21:00:00Z',
        'server_time': '2027-01-09T10:00:00Z', 'stage_won': 1, 'stages': 3, 'match_id': null, 'cards': _kartlar,
      }),
      '/match-series' => Future.value(<String, dynamic>{'open': false}),
      _ => throw StateError('beklenmeyen istek: $yol'),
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
      ..registerFactory<HomeViewModel>(() => HomeViewModel(GoldenLeaderboardRepo(), GoldenMatchRepo(), GoldenDeckRepo()))
      ..registerFactory<ChestsViewModel>(() => ChestsViewModel(GoldenChestRepo(), clock: () => kGoldenServerTime))
      ..registerFactory<SeasonViewModel>(() => SeasonViewModel(GoldenSeasonRepo()..sezon = goldenSeason(xp: 12600)));
    ArenaHub.enabled.value = true;
    ArenaHub.seasonBadge.value = 0;
  });
  tearDown(() {
    ArenaHub.enabled.value = false;
    ArenaHub.seasonBadge.value = 0;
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

  /// Görüntü karşılaştırması dört temsilci boyutta; ötekilerde yalnız taşma denetlenir
  Future<void> gorsel(String ad, Size boyut) async {
    if (v21GoldenSkipReason != null) return;
    if (!kV21GoldenSizes.contains(boyut)) return;
    await expectLater(find.byKey(const Key('ekran')), matchesGoldenFile('goldens/${ad}_${v21SizeName(boyut)}.png'));
  }

  for (final boyut in kV21AllSizes) {
    testWidgets('yeni ana sayfa ${v21SizeName(boyut)}', (t) async {
      await kur(t, boyut, const V21HomeScreen());
      expect(t.takeException(), isNull);
      await gorsel('v21_hub_home', boyut);
    });
    testWidgets('günlük sandık ve enerjiyle ${v21SizeName(boyut)} taşmaz', (t) async {
      getIt
        ..registerSingleton<DailyLoopService>(_Gunluk())
        ..registerSingleton<MatchEnergyController>(_Enerji());
      await kur(t, boyut, const V21HomeScreen());
      expect(t.takeException(), isNull);
      await gorsel('v21_hub_home_dolu', boyut);
    });
    testWidgets('günün maçı ${v21SizeName(boyut)}', (t) async {
      await kur(t, boyut, const V21DailyMatchScreen());
      expect(t.takeException(), isNull);
      await gorsel('v21_daily_match', boyut);
    });
  }

  const telefon = Size(390, 844);

  // Yeni düzende sekme olan sayfalar: geri düğmesi yok, geçiş düğmesi var
  for (final boyut in const [Size(390, 844), Size(320, 568), Size(844, 390), Size(1024, 768)]) {
    for (final (ad, ekran) in [
      ('kartlar', () => const V21CollectionScreen()),
      ('kadro', () => const V21DeckScreen()),
      ('sosyal', () => const V21FriendsScreen()),
    ]) {
      testWidgets('$ad sekmesi ${v21SizeName(boyut)}', (t) async {
        getIt
          ..registerFactory<CollectionViewModel>(() => CollectionViewModel(_Kartlar()))
          ..registerFactory<DeckViewModel>(() => DeckViewModel(GoldenDeckRepo()))
          ..registerSingleton<SocialApi>(FakeSocialApi());
        await kur(t, boyut, ekran());
        expect(t.takeException(), isNull);
        expect(find.byType(V21BackButton), findsNothing);
      });
    }
  }

  testWidgets('KARTLARIM | KADROM geçişi', (t) async {
    getIt.registerFactory<CollectionViewModel>(() => CollectionViewModel(_Kartlar()));
    await kur(t, telefon, const V21CollectionScreen());
    await t.tap(find.byKey(const Key('gecis-${AppRoutes.deck}')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(gidilen, AppRoutes.deck);
  });

  for (final (anahtar, rota) in [
    ('kisayol-kadro', AppRoutes.deck),
    ('kisayol-envanter', AppRoutes.inventory),
    ('kisayol-gorevler', AppRoutes.season),
    ('etkinlik-gunun-maci', AppRoutes.dailyMatch),
  ]) {
    testWidgets('$anahtar tek dokunuşla $rota açar', (t) async {
      await kur(t, telefon, const V21HomeScreen());
      await t.tap(find.byKey(Key(anahtar)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(gidilen, rota);
    });
  }

  testWidgets('gün kazanılınca kupa afişi görünür ve açılır', (t) async {
    api.gun = _gun(won: true);
    await kur(t, telefon, const V21HomeScreen());
    await t.tap(find.byKey(const Key('etkinlik-kupa')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(gidilen, AppRoutes.weekendCup);
  });

  testWidgets('MODLAR listesi açılır, seçilen moda gider', (t) async {
    await kur(t, telefon, const V21HomeScreen());
    await t.tap(find.byKey(const Key('kisayol-modlar')));
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3)).catchError((_) => 0);
    for (final k in ['mod-dereceli', 'mod-gunun-maci', 'mod-kupa', 'mod-arkadas']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(t.takeException(), isNull);
    if (v21GoldenSkipReason == null) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v21_mode_sheet_390x844.png'));
    }
    await t.tap(find.byKey(const Key('mod-gunun-maci')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(gidilen, AppRoutes.dailyMatch);
  });

  testWidgets('sezon rozeti alt menüde görünür', (t) async {
    await kur(t, telefon, const V21HomeScreen());
    ArenaHub.seasonBadge.value = 4;
    await t.pump();
    expect(find.descendant(of: find.byType(V21BottomNavigation), matching: find.text('4')), findsOneWidget);
  });

  testWidgets('sunucu yeni düzeni kapatırsa eski düzene döner ve hatırlar', (t) async {
    api.bayrak = {};
    await kur(t, telefon, const V21HomeScreen());
    expect(ArenaHub.enabled.value, isFalse);
    expect(find.byKey(const Key('kisayol-modlar')), findsNothing);
    ArenaHub.enabled.value = true;
    await ArenaHub.restore();
    expect(ArenaHub.enabled.value, isFalse);
  });

  test('alt menü: SOSYAL yalnız yeni düzende', () {
    expect(V21HomeNav.items.map((i) => i.route), [AppRoutes.store, AppRoutes.collection, AppRoutes.home, AppRoutes.season, AppRoutes.social]);
    ArenaHub.enabled.value = false;
    expect(V21HomeNav.items.map((i) => i.route), [AppRoutes.collection, AppRoutes.deck, AppRoutes.home, AppRoutes.store, AppRoutes.season]);
  });

  testWidgets('OYNA maçı kurar', (t) async {
    await kur(t, telefon, const V21DailyMatchScreen());
    await t.tap(find.byKey(const Key('gunun-maci-oyna')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(api.baslatma, 1);
    expect(gidilen, AppRoutes.matchWithId('m9'));
  });

  testWidgets('çift dokunma: OYNA bir maç kurar, afiş bir pencere açar', (t) async {
    await kur(t, telefon, const V21DailyMatchScreen());
    final oyna = t.getCenter(find.byKey(const Key('gunun-maci-oyna')));
    await t.tapAt(oyna);
    await t.tapAt(oyna); // aynı karede ikinci dokunuş
    await t.pump(const Duration(milliseconds: 400));
    expect(api.baslatma, 1);

    var acilan = 0;
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const V21HomeScreen()),
      GoRoute(path: AppRoutes.dailyMatch, builder: (_, _) {
        acilan++;
        return const Scaffold(body: Text('GÜNÜN MAÇI EKRANI'));
      }),
    ]);
    await t.pumpWidget(ChangeNotifierProvider<SessionManager>.value(
      value: session,
      child: MaterialApp.router(key: UniqueKey(), theme: AppTheme.dark, routerConfig: router),
    ));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final afis = t.getCenter(find.byKey(const Key('etkinlik-gunun-maci')));
    await t.tapAt(afis);
    await t.pump(const Duration(milliseconds: 60));
    await t.tapAt(afis); // geçiş sürerken ikinci dokunuş
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('GÜNÜN MAÇI EKRANI'), findsOneWidget);
    expect(acilan, greaterThan(0));
    router.pop();
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('GÜNÜN MAÇI EKRANI'), findsNothing, reason: 'geri tek adımda ana sayfaya döner');
    expect(find.byKey(const Key('etkinlik-gunun-maci')), findsOneWidget);
  });

  group('gerçek rakip araması', () {
    final oyna = find.byKey(const Key('gunun-maci-oyna'));
    final araniyor = find.byKey(const Key('gunun-maci-araniyor'));
    final vazgec = find.byKey(const Key('gunun-maci-vazgec'));

    testWidgets('bekler, aynı kimlikle yineler, maç kurulunca girer', (t) async {
      api
        ..bekleme = 2
        ..gun = {..._gun(), 'live_rivals': true};
      await kur(t, telefon, const V21DailyMatchScreen());
      expect(find.textContaining('Önce gerçek rakip aranır'), findsOneWidget);
      await t.tap(oyna);
      await t.pump(const Duration(milliseconds: 100));
      expect(araniyor, findsOneWidget);
      expect(oyna, findsNothing);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 2));
      expect(gidilen, isNull);
      // Kısa kopma aramayı bitirmez
      api.hata = const AppException(message: 'ağ', type: AppErrorType.network);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(araniyor, findsOneWidget);
      api.hata = null;
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(milliseconds: 400));
      expect(gidilen, AppRoutes.matchWithId('m9'));
      expect(api.kimlikler, hasLength(1));
      expect(api.iptaller, isEmpty);
    });

    testWidgets('vazgeçince arama biter, yeni arama yeni kimlik alır', (t) async {
      api.bekleme = 99;
      await kur(t, telefon, const V21DailyMatchScreen());
      await t.tap(oyna);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(vazgec);
      await t.pump(const Duration(milliseconds: 100));
      expect(oyna, findsOneWidget);
      expect(api.iptaller, [api.kimlikler.single]);
      final once = api.baslatma;
      await t.pump(const Duration(seconds: 5));
      expect(api.baslatma, once, reason: 'vazgeçtikten sonra istek yok');
      await t.tap(oyna);
      await t.pump(const Duration(milliseconds: 100));
      expect(api.kimlikler, hasLength(2));
      // Ekrandan çıkınca da biter
      await t.pumpWidget(const SizedBox());
      expect(api.iptaller, hasLength(2));
    });

    testWidgets('vazgeçerken maç kurulduysa maça girer', (t) async {
      api
        ..bekleme = 99
        ..iptaldeMac = 'm7';
      await kur(t, telefon, const V21DailyMatchScreen());
      await t.tap(oyna);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(vazgec);
      await t.pump(const Duration(milliseconds: 400));
      expect(gidilen, AppRoutes.matchWithId('m7'));
    });

    testWidgets('arka plana geçince arama biter', (t) async {
      api.bekleme = 99;
      await kur(t, telefon, const V21DailyMatchScreen());
      await t.tap(oyna);
      await t.pump(const Duration(milliseconds: 100));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await t.pump();
      expect(api.iptaller, hasLength(1));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(milliseconds: 100));
      expect(oyna, findsOneWidget);
    });
  });

  testWidgets('ilk cevap gelmeden ekrandan çıkan ya da arka plana geçen oyuncunun araması biter', (t) async {
    // Hata: iptal yalnız ilk "bekle" cevabından sonra gönderiliyordu
    final cevap = api.ilkCevap = Completer<Map<String, dynamic>>();
    await kur(t, telefon, const V21DailyMatchScreen());
    await t.tap(find.byKey(const Key('gunun-maci-oyna')));
    await t.pump();
    expect(find.byKey(const Key('gunun-maci-vazgec')), findsOneWidget, reason: 'arama basınca başlar');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await t.pump();
    expect(api.iptaller, [api.kimlikler.single]);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    await t.tap(find.byKey(const Key('gunun-maci-oyna')));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    expect(api.iptaller, hasLength(2));
    cevap.complete({'status': 'matched', 'match_id': 'm9'});
    await t.pump(const Duration(seconds: 3));
    expect(gidilen, isNull, reason: 'geç cevap maça sokmaz');
  });

  testWidgets('gece yarısı: arama biter, yeni gün ve bilgi gösterilir', (t) async {
    api.bekleme = 99;
    await kur(t, telefon, const V21DailyMatchScreen());
    await t.tap(find.byKey(const Key('gunun-maci-oyna')));
    await t.pump(const Duration(milliseconds: 100));
    expect(api.gunler, ['2027-01-04']);
    api
      ..gunBitti = true
      ..gun = {..._gun(mode: 'full_energy'), 'day': '2027-01-05'};
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Yeni gün başladı'), findsOneWidget);
    expect(find.text('ENERJİ YAĞMURU'), findsOneWidget);
    expect(gidilen, isNull);
    await t.tap(find.byKey(const Key('gunun-maci-oyna')));
    await t.pump(const Duration(milliseconds: 100));
    expect(api.gunler.last, '2027-01-05');
  });

  testWidgets('bağlantı hatası gösterilir; kural reddi durumu yeniler', (t) async {
    api.hata = const AppException(message: 'ağ', type: AppErrorType.network);
    await kur(t, telefon, const V21DailyMatchScreen());
    await t.tap(find.byKey(const Key('gunun-maci-oyna')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Maç başlatılamadı'), findsOneWidget);
    api
      ..hata = const AppException(message: 'kapandı', type: AppErrorType.gameRule)
      ..gun = {'open': false};
    await t.tap(find.byKey(const Key('gunun-maci-oyna')));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('ETKİNLİK KAPALI'), findsOneWidget);
  });

  test('tanınmayan kural etkinliği gizler; sonuç düğmesi', () {
    expect(DailyMatchState.fromJson(_gun(mode: 'yeni_kural')).open, isFalse);
    MatchResultSummary s(bool k) => MatchResultSummary(matchId: 'm', mode: 'training', eventMode: 'lightning', didIWin: k);
    expect(newMatchLabel(s(true)), 'ETKİNLİĞE DÖN');
    expect(newMatchLabel(s(false)), 'YENİDEN DENE');
  });

  testWidgets('kazanılan Günün Maçı afişte adıyla yazar', (t) async {
    api
      ..gun = _gun(won: true)
      ..kupaAcik = false;
    await kur(t, telefon, const V21HomeScreen());
    expect(t.takeException(), isNull);
    expect(find.descendant(of: find.byKey(const Key('etkinlik-gunun-maci')), matching: find.textContaining('GÜNÜN MAÇI')), findsOneWidget);
  });

  testWidgets('ödül satırı: kazanmadan önce ve sonra', (t) async {
    await kur(t, telefon, const V21DailyMatchScreen());
    expect(find.text('Bugünün ilk galibiyeti: 50 altın'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    api.gun = _gun(won: true, odul: 'paid');
    await kur(t, telefon, const V21DailyMatchScreen());
    expect(find.text('50 altın hesabına eklendi'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    api.gun = _gun(won: true, odul: 'pending');
    await kur(t, telefon, const V21DailyMatchScreen());
    expect(find.text('Ödülün işleniyor: 50 altın'), findsOneWidget);
    // Eski sunucu ödül bildirmezse satır çizilmez
    await t.pumpWidget(const SizedBox());
    api.gun = _gun()..remove('reward_coins');
    await kur(t, telefon, const V21DailyMatchScreen());
    expect(find.byKey(const Key('gunun-maci-odul')), findsNothing);
  });
}
