import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/l10n/server_text.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/network/websocket_service.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/core/utils/result.dart';
import 'package:futbol_card/features/chests/domain/chest_repository.dart';
import 'package:futbol_card/features/chests/presentation/viewmodel/chests_view_model.dart';
import 'package:futbol_card/features/collection/presentation/viewmodel/collection_view_model.dart';
import 'package:futbol_card/features/daily/data/daily_service.dart';
import 'package:futbol_card/features/deck/presentation/viewmodel/deck_view_model.dart';
import 'package:futbol_card/features/energy/match_energy.dart';
import 'package:futbol_card/features/home/presentation/viewmodel/home_view_model.dart';
import 'package:futbol_card/features/hub/arena_hub.dart';
import 'package:futbol_card/features/match/presentation/viewmodel/match_view_model.dart';
import 'package:futbol_card/features/season/presentation/viewmodel/season_view_model.dart';
import 'package:futbol_card/features/social/social_api.dart';
import 'package:futbol_card/features/store/presentation/viewmodel/store_view_model.dart';
import 'package:futbol_card/ui_v21/screens/arena/v21_arena_screen.dart';
import 'package:futbol_card/ui_v21/screens/collection/v21_collection_screen.dart';
import 'package:futbol_card/ui_v21/screens/deck/v21_deck_screen.dart';
import 'package:futbol_card/ui_v21/screens/events/v21_daily_match_screen.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_home_screen.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_match_result.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_pack_opening.dart';
import 'package:futbol_card/ui_v21/screens/season/v21_season_screen.dart';
import 'package:futbol_card/ui_v21/screens/store/v21_store_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/sahte_sezon.dart';
import '../goldens/sahte_veri.dart';
import '../ui_v21/v21_social_test.dart' show FakeSocialApi;
import '../ui_v21/v21_test_support.dart';

/// App Store ve Play ekran görüntüleri (test değil, üretici).
///
/// ```
/// MAGAZA_CIKTI=klasor flutter test test/magaza/magaza_goruntuleri_test.dart
/// ```
/// PNG üretir; depoda ve mağazada bunların JPEG'i (saydamlıksız) kullanılır.
///
/// Ekranlar uygulamanın gerçek ekranlarıdır; yalnız veri örnektir. Kart adı,
/// gücü, paket fiyatı, günün teklifi ve maç kuralı üretim göçleriyle aynıdır
/// (kural 5: kart devri yok, 12 kartta erken bitiş). Bunlar değişirse burayı da
/// güncelleyin: Apple, görüntülerin uygulamayla aynı olmasını ister.

const _oyuncu = UserModel(id: 'u1', username: 'KaptanArda', coins: 2450, mmr: 1825, wins: 24, losses: 9, draws: 2, gems: 40);

InventoryCard _k(String slug, String ad, CardPosition p, CardTier t, int guc, String kulup) => InventoryCard(
  userCardId: 'uc-$slug', cardId: slug, slug: slug, fullName: ad, position: p, tier: t, power: guc, club: kulup,
);

const _f = CardPosition.forward, _o = CardPosition.midfielder, _d = CardPosition.defender, _g = CardPosition.goalkeeper;
const _efsane = CardTier.legend, _elmas = CardTier.diamond, _altin = CardTier.gold, _gumus = CardTier.silver, _bronz = CardTier.bronze;

final _orsen = _k('legend-forvet-orsen-thalric', 'Orsen Thalric', _f, _efsane, 96, 'Efsaneler');
final _kael = _k('legend-defans-kael-dravos', 'Kael Dravos', _d, _efsane, 98, 'Efsaneler');
final _astrid = _k('legend-orta-astrid-valmere', 'Astrid Valmere', _o, _efsane, 96, 'Efsaneler');
final _nyra = _k('legend-defans-nyra-solenne', 'Nyra Solenne', _d, _efsane, 94, 'Efsaneler');
final _diogo = _k('diamond-forvet-diogo-barros', 'Diogo Barros', _f, _elmas, 92, 'Costa CF');
final _alfie = _k('diamond-orta-alfie-foster', 'Alfie Foster', _o, _elmas, 92, 'Kanal AC');
final _irene = _k('diamond-defans-iker-castillo', 'Irene Castillo', _d, _elmas, 92, 'Madrid Norte');
final _caio = _k('diamond-kaleci-caio-amaral', 'Caio Amaral', _g, _elmas, 91, 'Lyon Sud');
final _harvey = _k('diamond-forvet-harvey-birchall', 'Harvey Birchall', _f, _elmas, 91, 'Rotterdam FC');
final _onur = _k('altin-kaleci-onur-ozturk', 'Onur Ozturk', _g, _altin, 85, 'Verona FC');
final _fabio = _k('altin-forvet-fabio-lopes', 'Fabio Lopes', _f, _altin, 85, 'Vezüv SC');
final _nina = _k('altin-orta-niklas-krause', 'Nina Krause', _o, _altin, 85, 'Provence OC');
final _ezequiel = _k('altin-orta-ezequiel-funes', 'Ezequiel Funes', _o, _altin, 85, 'Aragon FC');
final _jolien = _k('altin-defans-joost-bos', 'Jolien Bos', _d, _altin, 85, 'Lombardia FC');
final _sarp = _k('altin-orta-sarp-bozkurt', 'Sarp Bozkurt', _o, _altin, 84, 'Berlin Nord');
final _tolga = _k('altin-forvet-tolga-cinar', 'Tolga Cinar', _f, _altin, 84, 'Paris Nord');
final _elliot = _k('altin-defans-elliot-dunmore', 'Elliot Dunmore', _d, _altin, 84, 'Costa CF');
final _simone = _k('altin-defans-simone-ferrari', 'Simone Ferrari', _d, _altin, 82, 'Costa CF');
final _valentin = _k('gumus-forvet-valentin-roussel', 'Valentin Roussel', _f, _gumus, 74, 'Bosphorus FC');
final _beatriz = _k('gumus-orta-beatriz-nobre', 'Beatriz Nobre', _o, _gumus, 74, 'Nantes FC');
final _sora = _k('bronz-orta-sora-suzuki', 'Sora Suzuki', _o, _bronz, 62, 'Bristol AC');

final _kadro = <int, InventoryCard>{
  0: _caio, 1: _elliot, 2: _irene, 3: _jolien, 4: _simone, 5: _sarp, 6: _alfie, 7: _astrid, 8: _ezequiel, 9: _orsen, 10: _diogo,
};

/// Karışık seviyeler: ekranda her renk görünsün
final _koleksiyon = [
  _kael, _orsen, _astrid, _nyra, _diogo, _alfie, _irene, _caio, _harvey, _onur, _fabio, _nina, _ezequiel, _jolien, _sarp, _tolga,
  _elliot, _simone, _valentin, _beatriz, _sora,
];

class _Kartlar extends GoldenCollectionRepo {
  // Kalan kartlar listenin altında; yalnız "148 / 550" sayısı için
  _Kartlar() : super([..._koleksiyon, for (var i = _koleksiyon.length; i < 148; i++) _k('ek-$i', 'Kart $i', _o, _bronz, 45, 'Ege United')]);
  @override
  Future<Result<List<CardModel>>> fetchCatalog() async => Success([
    for (var i = 0; i < 550; i++)
      CardModel(cardId: i < cards.length ? cards[i].cardId : 'k-$i', fullName: 'Kart $i', position: _o, tier: _bronz, power: 50),
  ]);
}

class _Gunluk implements DailyLoopService {
  @override
  Future<DailyStatus?> status() async => const DailyStatus(enabled: true, streak: 2, chestType: 'silver');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Enerji extends MatchEnergyController {
  _Enerji() : super(MatchEnergyApi(_Api()));
  @override
  MatchEnergy? get value => MatchEnergy(enabled: true, energy: 8, max: 10, serverTime: kGoldenServerTime);
}

/// Günün maçı (cumartesi: Efsaneler Gecesi) ve özellik anahtarları
class _Api implements ApiClient {
  static Map<String, Object> _kart(InventoryCard c) =>
      {'slug': c.slug!, 'name': c.fullName, 'position': c.position.code, 'tier': c.tier.code, 'power': c.power};

  @override
  dynamic noSuchMethod(Invocation i) => switch (i.positionalArguments.first) {
    '/daily-match' => Future.value(<String, dynamic>{
      'open': true, 'day': '2027-01-09', 'mode': 'legends', 'server_time': '2027-01-09T10:00:00Z', 'ends_at': '2027-01-09T21:00:00Z',
      'won_today': false, 'live_rivals': true, 'week_days': [1, 2, 4],
      'week': ['lightning', 'full_energy', 'raw_power', 'mixed', 'frenzy', 'legends', 'bronze_cup'],
      'match_id': null, 'reward_coins': 50,
      'cards': [
        _kart(_k('legend-kaleci-lev-yashin', 'Taren Volsk', _g, _efsane, 95, 'Efsaneler')),
        for (final c in [_kael, _astrid, _orsen]) _kart(c),
      ],
    }),
    '/economy/config' => Future.value(<String, dynamic>{'flags': {'arena_hub_v1': true}}),
    _ => Future.value(<String, dynamic>{'open': false}),
  };
}

/// Eş zamanlı düello: mevki belli, sıra gizli kart seçiminde
class _Mac extends GoldenArenaRepo {
  @override
  Future<Result<MatchState>> fetchState(String m) async => Success(
    (await super.fetchState(m)).dataOrNull!.copyWith(
      roundNumber: 6, isMyTurn: false, phase: 'pick', amILead: true, simultaneous: true, rulesVersion: 5, cardTransfer: false,
      turnDeadline: DateTime.now().add(const Duration(seconds: 13)),
      myScore: 6, opponentScore: 4, potCount: 0, myCardsLeft: 6, opponentCardsLeft: 6, earlyFinishCards: 12,
      tacticCosts: const {'high_press': 3, 'counter_attack': 2, 'defensive_wall': 2},
    ),
  );
  @override
  Future<Result<List<HandCard>>> fetchHand(String m) async => Success([
    for (final c in [_orsen, _diogo, _alfie, _irene, _caio, _sarp])
      HandCard(userCardId: c.userCardId, cardId: c.cardId, slug: c.slug, fullName: c.fullName, position: c.position, tier: c.tier, power: c.power, chemistry: c == _orsen ? 0 : 2),
  ]);
  @override
  Future<Result<MatchHistory>> fetchHistory(String m) async => const Success(MatchHistory());
}

/// Görev adları sunucudan gelir; uygulamada ağ katmanı çevirir
class _Sezon extends GoldenSeasonRepo {
  @override
  Future<Result<MissionsOverview>> fetchMissions() async => Success(
    MissionsOverview(enabled: true, serverTime: kGoldenServerTime, missions: [
      for (final m in kGoldenMissions.missions)
        Mission(
          slug: m.slug, period: m.period, title: ServerText.translate(m.title), target: m.target, progress: m.progress, xp: m.xp,
          completed: m.completed,
        ),
    ]),
  );

  @override
  Future<Result<SeasonOverview>> fetchOverview() async => Success(
    SeasonOverview(
      enabled: true, seasonId: sezon.seasonId, number: sezon.number, name: sezon.name, startsAt: sezon.startsAt, endsAt: sezon.endsAt,
      xp: sezon.xp, tier: sezon.tier, premium: sezon.premium, serverTime: sezon.serverTime,
      tiers: [
        for (final t in sezon.tiers) SeasonTier(tier: t.tier, free: _cevir(t.free), premium: _cevir(t.premium), freeClaimed: t.freeClaimed),
      ],
    ),
  );

  SeasonReward _cevir(SeasonReward o) => o.type != 'item'
      ? o
      : SeasonReward(type: o.type, slug: o.slug, name: ServerText.translate(o.name!), category: o.category, qty: o.qty);
}

List<TierOdds> _oran(List<int> a) => [
  for (final (i, t) in const [_bronz, _gumus, _altin, _elmas, _efsane].indexed) TierOdds(tier: t, weight: a[i]),
];

/// pack_types, göç 124
class _Paketler extends GoldenStoreRepo {
  @override
  Future<Result<List<PackType>>> fetchPacks() async => Success([
    PackType(slug: 'standard', name: ServerText.translate('Standart Paket'), description: ServerText.translate('Legend çıkma ihtimali iki binde bir.'), cardCount: 5, priceCoins: 500, sortOrder: 1, odds: _oran([5610, 3000, 1300, 85, 5])),
    PackType(slug: 'premium', name: ServerText.translate('Premium Paket'), description: ServerText.translate('Belirgin şekilde daha yüksek ihtimaller.'), cardCount: 5, priceCoins: 2500, sortOrder: 2, odds: _oran([2000, 4050, 3500, 420, 30])),
    PackType(slug: 'squad', name: ServerText.translate('Kadro Paketi'), description: ServerText.translate('Tam bir 11 kişilik kadro: 1 kaleci, 4 defans, 4 orta saha, 2 forvet.'), cardCount: 11, priceCoins: 4000, sortOrder: 3, positionQuota: const {'GK': 1, 'DEF': 4, 'MID': 4, 'FWD': 2}, odds: _oran([4162, 3500, 2200, 130, 8])),
  ]);
}

/// Ad, piksel boyutu, piksel oranı
const _cihazlar = [('iphone_6.3', Size(1206, 2622), 3.0), ('ipad_13', Size(2064, 2752), 2.0), ('play', Size(1080, 1920), 2.5)];

void main() {
  final cikti = Platform.environment['MAGAZA_CIKTI'];
  if (cikti == null) {
    test('mağaza görüntüleri', () {}, skip: 'MAGAZA_CIKTI verilmedi');
    return;
  }
  late SessionManager session;

  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
    // main.dart'taki gibi: ortak paketin metinleri ve sunucu adları da çevrilsin
    displayText = (s) => s.tr;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    session = await goldenSession();
    await session.updateUser(_oyuncu);
    final soket = GoldenSocket();
    getIt
      ..registerSingleton<ApiClient>(_Api())
      ..registerSingleton<SessionManager>(session)
      ..registerSingleton<ChestRepository>(GoldenChestRepo())
      ..registerSingleton<DailyLoopService>(_Gunluk())
      ..registerSingleton<MatchEnergyController>(_Enerji())
      ..registerSingleton<SocialApi>(FakeSocialApi())
      ..registerSingleton<WebSocketService>(soket)
      ..registerFactory<HomeViewModel>(() => HomeViewModel(GoldenLeaderboardRepo(), GoldenMatchRepo(), GoldenDeckRepo(_kadro)))
      ..registerFactory<ChestsViewModel>(() => ChestsViewModel(GoldenChestRepo(), clock: () => kGoldenServerTime))
      ..registerFactory<SeasonViewModel>(() => SeasonViewModel(_Sezon()))
      ..registerFactory<CollectionViewModel>(() => CollectionViewModel(_Kartlar()))
      ..registerFactory<DeckViewModel>(() => DeckViewModel(GoldenDeckRepo(_kadro)))
      ..registerFactoryParam<MatchViewModel, String, void>((id, _) => MatchViewModel(_Mac(), soket, session, matchId: id))
      ..registerFactory<StoreViewModel>(
        () => StoreViewModel(
          _Paketler(),
          session,
          dailyOffer: () async => DailyShopStatus(
            enabled: true, packSlug: 'premium', name: ServerText.translate('Premium Paket'), cardCount: 5, price: 2500, discountPct: 25, discountedPrice: 1875,
          ),
          buyDailyOffer: (_, _) async => kGoldenOpening,
        ),
      );
    ArenaHub.enabled.value = true;
  });
  tearDown(() {
    ArenaHub.enabled.value = false;
    ArenaHub.seasonBadge.value = 0;
    AppLanguageController.instance.value = AppLanguage.tr;
  });

  Future<void> ilerle(WidgetTester t, [int kare = 12]) async {
    for (var i = 0; i < kare; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  final ekranlar = <(String, Widget Function(), Future<void> Function(WidgetTester)?)>[
    ('01_home', () => const V21HomeScreen(), null),
    ('02_arena', () => const V21ArenaScreen(matchId: 'm'), (t) async {
      // Kart seçili: OYNA! düğmesi etkin görünür
      await t.tap(find.text(_orsen.fullName).first);
    }),
    ('03_match_win', () => V21MatchResultView(
      result: const MatchResultSummary(matchId: 'm1', didIWin: true, myScore: 12, opponentScore: 8, cardTransfer: false, opponent: OpponentInfo(id: 'o1', username: 'StormFC')),
      rewardDelta: const MatchRewardDelta(coins: 100, rating: 25, protectionSlots: 0),
      onClose: () {},
      onNewMatch: () {},
    ), null),
    ('04_pack_summary', () => V21PackOpening(
      result: PackOpenResult(packSlug: 'premium', packName: ServerText.translate('Premium Paket'), coinsSpent: 2500, coinsLeft: 2450, cards: [_astrid, _diogo, _fabio, _valentin, _sora]),
      onClose: () {},
    ), (t) async {
      final dugme = find.ancestor(of: find.text('HEPSİNİ GÖSTER'.tr), matching: find.byType(V21GameButton));
      t.widget<V21GameButton>(dugme.first).onPressed!();
    }),
    ('05_collection', () => const V21CollectionScreen(), null),
    ('06_deck', () => const V21DeckScreen(), null),
    ('07_season', () => const V21SeasonScreen(), null),
    ('08_store', () => const V21StoreScreen(), null),
    ('09_daily_match', () => const V21DailyMatchScreen(), null),
  ];

  for (final dil in AppLanguage.values) {
    for (final (cihaz, piksel, oran) in _cihazlar) {
      for (final (ad, ekran, hazirla) in ekranlar) {
        testWidgets('${dil.code} $cihaz $ad', (t) async {
          AppLanguageController.instance.value = dil;
          t.view.physicalSize = piksel;
          t.view.devicePixelRatio = oran;
          addTearDown(t.view.reset);
          // Gerçek gölgeler: testler varsayılan olarak düz renk çizer
          debugDisableShadows = false;
          const anahtar = Key('ekran');
          await t.pumpWidget(
            ChangeNotifierProvider<SessionManager>.value(
              value: session,
              child: MaterialApp.router(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.dark,
                builder: (c, w) => MediaQuery(
                  // Zafer ve paket ekranı son karesinde dursun
                  data: MediaQuery.of(c).copyWith(disableAnimations: true),
                  child: RepaintBoundary(key: anahtar, child: w),
                ),
                routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => ekran())]),
              ),
            ),
          );
          final kok = t.element(find.byKey(anahtar));
          await t.runAsync(() async {
            for (final a in V21Assets.all) {
              await precacheImage(AssetImage(a), kok);
            }
          });
          await ilerle(t);
          if (hazirla != null) {
            await hazirla(t);
            await ilerle(t);
          }
          // Kart yüzleri gerçek zamanda çözülür
          for (var i = 0; i < 3; i++) {
            await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
            await ilerle(t, 2);
          }
          expect(t.takeException(), isNull);
          final sinir = t.renderObject<RenderRepaintBoundary>(find.byKey(anahtar));
          await t.runAsync(() async {
            final resim = await sinir.toImage(pixelRatio: oran);
            expect(Size(resim.width.toDouble(), resim.height.toDouble()), piksel);
            final veri = await resim.toByteData(format: ui.ImageByteFormat.png);
            final dosya = File('$cikti/${dil.code}/$cihaz/$ad.png');
            await dosya.create(recursive: true);
            await dosya.writeAsBytes(veri!.buffer.asUint8List());
            resim.dispose();
          });
          await t.pumpWidget(const SizedBox.shrink());
          debugDisableShadows = true;
        });
      }
    }
  }
}
