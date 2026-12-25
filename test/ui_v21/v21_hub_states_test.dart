import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/features/energy/match_energy.dart';
import 'package:futbol_card/features/events/daily_match.dart';
import 'package:futbol_card/features/events/match_series.dart';
import 'package:futbol_card/features/home/presentation/viewmodel/home_view_model.dart';
import 'package:futbol_card/features/hub/arena_hub.dart';
import 'package:futbol_card/features/hub/hub_play.dart';
import 'package:futbol_card/ui_v21/screens/events/v21_daily_match_screen.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_home_screen.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_next_goal.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/sahte_veri.dart';
import 'v21_test_support.dart';

const _hafta = ['lightning', 'full_energy', 'raw_power', 'mixed', 'frenzy', 'legends', 'bronze_cup'];

Map<String, dynamic> _gun({String gun = '2027-01-04', String saat = '20:58:00', String mode = 'lightning', bool won = false}) => {
  'open': true, 'day': gun, 'mode': mode, 'server_time': '${gun}T${saat}Z', 'ends_at': '${gun}T21:00:00Z',
  'won_today': won, 'week_days': won ? [1] : <int>[], 'week': _hafta, 'match_id': null, 'cards': <Object>[], 'reward_coins': 50,
};
Map<String, dynamic> _seri({int oynanan = 3}) => {
  'open': true, 'server_time': '2027-01-04T10:00:00Z', 'ends_at': '2027-01-10T21:00:00Z', 'reward_coins': 100, 'match_id': null, 'cards': <Object>[],
  'matches': [for (var i = 1; i <= 10; i++) {'slot': i, 'mode': _hafta[(i - 1) % 7], 'played': i <= oynanan, 'points': i <= oynanan ? 100 : null}],
};
const _kupa = <String, dynamic>{
  'open': true, 'badge': false, 'live': true, 'starts_at': '2027-01-01T21:00:00Z', 'ends_at': '2027-01-04T21:00:00Z',
  'server_time': '2027-01-04T10:00:00Z', 'stage_won': 1, 'stages': 3, 'match_id': null, 'cards': <Object>[],
};
const _kapali = <String, dynamic>{'open': false, 'badge': false};

class _Api implements ApiClient {
  final Map<String, FutureOr<Map<String, dynamic>> Function()> yollar = {};
  final Map<String, int> sayac = {};

  @override
  dynamic noSuchMethod(Invocation i) {
    final yol = i.positionalArguments.first as String;
    sayac[yol] = (sayac[yol] ?? 0) + 1;
    final cevap = yollar[yol];
    if (cevap == null) return Future<Map<String, dynamic>>.error(AppException.network());
    return Future.sync(cevap);
  }
}

class _Enerji extends MatchEnergyController {
  final int n;
  _Enerji(this.n) : super(MatchEnergyApi(_Api()));
  @override
  MatchEnergy? get value => MatchEnergy(enabled: true, energy: n, max: 10, serverTime: DateTime.utc(2027, 1, 4));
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
    api = _Api()
      ..yollar.addAll({
        '/daily-match': () => _gun(saat: '10:00:00'),
        '/match-series': _seri,
        '/cup': () => _kupa,
        '/economy/config': () => {'flags': {'arena_hub_v1': true}},
      });
    gidilen = null;
    getIt
      ..registerSingleton<ApiClient>(api)
      ..registerFactory<HomeViewModel>(() => HomeViewModel(GoldenLeaderboardRepo(), GoldenMatchRepo(), GoldenDeckRepo()));
    ArenaHub.enabled.value = true;
  });
  tearDown(() => ArenaHub.enabled.value = false);

  Future<void> kur(WidgetTester t, Widget ekran, {Size boyut = const Size(390, 844), double yazi = 1}) async {
    t.view.physicalSize = boyut;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => ekran)],
      errorBuilder: (_, s) {
        gidilen = s.uri.path;
        return const SizedBox();
      },
    );
    await t.pumpWidget(
      ChangeNotifierProvider<SessionManager>.value(
        value: session,
        child: MaterialApp.router(
          theme: AppTheme.dark,
          routerConfig: router,
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi)), child: w!),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('bir servis gecikince öteki etkinlik ve ana düğme beklemez', (t) async {
    final bekleyen = Completer<Map<String, dynamic>>();
    api.yollar['/daily-match'] = () => bekleyen.future;
    await kur(t, const V21HomeScreen());
    expect(find.byKey(const Key('etkinlik-kupa')), findsOneWidget);
    expect(find.byKey(const Key('etkinlik-hata')), findsNothing);
    expect(find.text('MAÇA BAŞLA'), findsOneWidget);
    bekleyen.complete(_gun());
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('etkinlik-gunun-maci')), findsOneWidget);
    expect(find.byKey(const Key('etkinlik-kupa')), findsNothing, reason: 'telefonda tek afiş');
  });

  testWidgets('yükleniyor, hata ve gerçekten kapalı ayrı görünür; hata yeniden denenir', (t) async {
    final bekleyen = Completer<Map<String, dynamic>>();
    for (final y in ['/daily-match', '/match-series', '/cup']) {
      api.yollar[y] = () => bekleyen.future;
    }
    await kur(t, const V21HomeScreen());
    expect(find.byKey(const Key('etkinlik-yukleniyor')), findsOneWidget);
    bekleyen.completeError(AppException.network());
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('etkinlik-yukleniyor')), findsNothing);
    expect(find.byKey(const Key('etkinlik-hata')), findsOneWidget);
    for (final y in ['/daily-match', '/match-series', '/cup']) {
      api.yollar[y] = () => _kapali;
    }
    await t.tap(find.byKey(const Key('etkinlik-hata')));
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('etkinlik-hata')), findsNothing);
    expect(find.byKey(const Key('etkinlik-yukleniyor')), findsNothing);
    expect(find.byKey(const Key('etkinlik-gunun-maci')), findsNothing);
  });

  // Telefonda yalnız en önemli etkinlik: yarım maç > bitmemiş > bitmiş;
  // eşitlikte Günün Maçı, kupa, seri
  for (final (ad, degisen, beklenen) in <(String, Map<String, Map<String, dynamic>>, String)>[
    ('hepsi açık', {}, 'gunun-maci'),
    ('gün kazanıldı', {'/daily-match': _gun(won: true)}, 'kupa'),
    ('gün kazanıldı, kupa kapalı', {'/daily-match': _gun(won: true), '/cup': _kapali}, 'seri'),
    ('gün kazanıldı, kupa kapalı, seri bitti', {'/daily-match': _gun(won: true), '/cup': _kapali, '/match-series': _seri(oynanan: 10)}, 'gunun-maci'),
    ('seride yarım maç', {'/match-series': {..._seri(), 'match_id': 'm1'}}, 'seri'),
  ]) {
    testWidgets('tek etkinlik: $ad → $beklenen', (t) async {
      degisen.forEach((y, v) => api.yollar[y] = () => v);
      await kur(t, const V21HomeScreen(), boyut: const Size(320, 568), yazi: 1.3);
      expect(t.takeException(), isNull);
      for (final e in ['gunun-maci', 'kupa', 'seri']) {
        expect(find.byKey(Key('etkinlik-$e')), e == beklenen ? findsOneWidget : findsNothing, reason: e);
      }
    });
  }

  testWidgets('geri sayım ekran açıkken ilerler; gün dönünce bir kez yenilenir', (t) async {
    api.yollar['/daily-match'] = _gun;
    await kur(t, const V21DailyMatchScreen());
    expect(find.textContaining('2 dakika'), findsOneWidget);
    expect(find.text('ŞİMŞEK MAÇ'), findsWidgets);
    final once = api.sayac['/daily-match']!;
    await t.pump(const Duration(seconds: 75));
    expect(find.textContaining('1 dakika'), findsOneWidget);
    expect(api.sayac['/daily-match'], once, reason: 'süre bitmeden istek yok');
    api.yollar['/daily-match'] = () => _gun(gun: '2027-01-05', saat: '00:00:01', mode: 'full_energy');
    await t.pump(const Duration(seconds: 60));
    await t.pump();
    expect(find.text('ENERJİ YAĞMURU'), findsWidgets);
    expect(find.textContaining('21 saat'), findsOneWidget);
    expect(api.sayac['/daily-match'], once + 1);
    await t.pump(const Duration(minutes: 5));
    expect(api.sayac['/daily-match'], once + 1, reason: 'yeni gün sürerken istek yok');
  });

  testWidgets('dönem biterken bağlantı yoksa 15 saniyede bir denenir, eldeki durum kalır', (t) async {
    api.yollar['/daily-match'] = _gun;
    await kur(t, const V21DailyMatchScreen());
    final once = api.sayac['/daily-match']!;
    api.yollar.remove('/daily-match');
    await t.pump(const Duration(seconds: 119));
    await t.pump(const Duration(seconds: 30));
    expect(find.text('ŞİMŞEK MAÇ'), findsWidgets);
    expect(api.sayac['/daily-match']! - once, inInclusiveRange(1, 3));
  });

  testWidgets('enerji bitince ana düğme enerji istemeyen maçı önerir ve nedenini yazar', (t) async {
    getIt.registerSingleton<MatchEnergyController>(_Enerji(0));
    await kur(t, const V21HomeScreen());
    expect(find.text('Enerjin bitti. Bu maç enerji istemez.'), findsOneWidget);
    expect(find.text('MAÇA BAŞLA'), findsNothing);
    await t.tap(find.widgetWithText(GestureDetector, 'GÜNÜN MAÇI').last);
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    expect(gidilen, AppRoutes.dailyMatch);
  });

  test('ana eylem: ilk maç, geri dönen, enerjisiz, olağan', () {
    final now = DateTime.utc(2027, 1, 4, 12);
    final gun = DailyMatchState.fromJson(_gun(saat: '10:00:00'));
    final seri = MatchSeriesState.fromJson(_seri(oynanan: 0));
    HubPlay f({bool? mac = true, int gunOnce = 0, bool? bos = false, DailyMatchState g = const DailyMatchState(), MatchSeriesState s = const MatchSeriesState()}) =>
        HubPlay.of(hasMatches: mac, lastMatchAt: now.subtract(Duration(days: gunOnce)), energyEmpty: bos, daily: g, series: s, now: now);
    expect(f(), HubPlay.ranked);
    expect(f(mac: null, bos: null), HubPlay.ranked, reason: 'bilgi gelmeden öneri değişmez');
    expect(f(mac: false), HubPlay.firstMatch);
    expect(f(mac: false, g: gun), HubPlay.ranked, reason: 'antrenman oynamış oyuncu');
    expect(f(gunOnce: 2, g: gun), HubPlay.ranked);
    expect(f(gunOnce: 3, g: gun), HubPlay.returning);
    expect(f(gunOnce: 9, g: DailyMatchState.fromJson(_gun(won: true))), HubPlay.ranked);
    expect(f(gunOnce: 9, g: gun, s: MatchSeriesState.fromJson(_seri())), HubPlay.ranked, reason: 'bu hafta seri oynamış');
    expect(f(gunOnce: 9), HubPlay.ranked);
    expect(f(bos: true, g: gun), HubPlay.freeEvent);
    expect(f(bos: true, s: seri), HubPlay.freeEvent);
    expect(f(bos: true, s: MatchSeriesState.fromJson(_seri(oynanan: 10))), HubPlay.noEnergy);
  });

  testWidgets('maç sonu hedefi: günün maçı, sonra seri, sonra yarın; hata ve kapalıda yok', (t) async {
    String? acilan;
    Future<void> goster() async {
      acilan = null;
      await kur(t, Scaffold(body: V21NextGoal(key: UniqueKey(), scale: 1, onOpen: (r) => acilan = r)));
    }

    await goster();
    await t.tap(find.byKey(const Key('siradaki-hedef')));
    expect(acilan, AppRoutes.dailyMatch);
    api.yollar['/daily-match'] = () => _gun(won: true);
    await goster();
    expect(find.text('Bu hafta 3/10 maç oynadın.'), findsOneWidget);
    await t.tap(find.byKey(const Key('siradaki-hedef')));
    expect(acilan, AppRoutes.matchSeries);
    api.yollar['/match-series'] = () => _seri(oynanan: 10);
    await goster();
    expect(find.text('Yeni Günün Maçı: ENERJİ YAĞMURU'), findsOneWidget);
    api.yollar.clear();
    await goster();
    expect(find.byKey(const Key('siradaki-hedef')), findsNothing);
  });
}
