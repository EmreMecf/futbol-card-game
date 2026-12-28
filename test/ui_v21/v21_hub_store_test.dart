import 'package:clock/clock.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/features/chests/domain/chest_texts.dart';
import 'package:futbol_card/features/daily/data/daily_service.dart';
import 'package:futbol_card/features/energy/match_energy.dart';
import 'package:futbol_card/features/hub/arena_hub.dart';
import 'package:futbol_card/features/monetization/cosmetics/cosmetic_shop.dart';
import 'package:futbol_card/features/monetization/purchase/purchase_controller.dart';
import 'package:futbol_card/features/monetization/monetization_api.dart';
import 'package:futbol_card/features/monetization/monetization_models.dart';
import 'package:futbol_card/features/monetization/purchase/store_client.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_controller.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_provider.dart';
import 'package:futbol_card/features/social/social_api.dart';
import 'package:futbol_card/features/store/presentation/viewmodel/store_view_model.dart';
import 'package:futbol_card/ui_v21/screens/store/v21_store_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/sahte_veri.dart';
import 'v21_social_test.dart' show FakeSocialApi;
import 'v21_test_support.dart';

/// 106: yeni düzenin dolu mağazası (`arena_hub_v1`)

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Gunluk implements DailyLoopService {
  int alma = 0;
  int sorgu = 0;

  /// Verilirse sandık bu ana kadar alınmış sayılır, sonra yeni gün başlar
  DateTime? yeniGun;

  /// Bağlantı kopuk: servis böyle null döner
  bool kopuk = false;
  @override
  Future<DailyStatus?> status() async {
    sorgu++;
    if (kopuk) return null;
    final gun = yeniGun;
    if (gun == null) return DailyStatus(enabled: true, streak: 2, chestType: 'silver', claimedToday: alma > 0);
    final ayniGun = clock.now().isBefore(gun);
    return DailyStatus(
      enabled: true,
      streak: 2,
      chestType: 'silver',
      claimedToday: ayniGun,
      nextResetAt: ayniGun ? gun : gun.add(const Duration(days: 1)),
    );
  }
  @override
  Future<Map<String, dynamic>> claim() async {
    alma++;
    return {'chest_type': 'silver'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Sandık reklamı: sunucu bir hak verir, izlenince biter
class _ReklamApi extends MonetizationApi {
  _ReklamApi() : super(_NoApi());
  AdPlacement? acilan;

  @override
  Future<AdStatus> status() async => AdStatus.fromJson({
    'placements': {
      'daily_chest': {
        'placement': 'daily_chest',
        'eligible': acilan == null,
        'reason': acilan == null ? null : 'placement_limit',
        'reward': {'type': 'chest', 'chest_type': 'bronze', 'amount': 1},
        'remaining_today': acilan == null ? 1 : 0,
      },
    },
  });
  @override
  Future<AdSession> createSession(AdPlacement placement, {String? targetId}) async {
    acilan = placement;
    return const AdSession(
      sessionId: 's1', ssvUserId: 'u1', customData: 's1', reward: AdReward(type: 'chest', amount: 1, chestType: 'bronze'),
    );
  }

  @override
  Future<AdSessionState> event(String id, String olay) async => const AdSessionState(status: 'reserved');
  @override
  Future<AdSessionState> sessionState(String id) async => const AdSessionState(status: 'granted');
}

class _ReklamVar implements RewardedAdProvider {
  @override
  Future<bool> ensureConsent() async => true;
  @override
  Future<bool> canShowAds() async => true;
  @override
  Future<bool> load({required String ssvUserId, required String customData, bool personalized = false}) async => true;
  @override
  Future<AdShowResult> show() async => AdShowResult.earned;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Enerji extends MatchEnergyController {
  _Enerji() : super(MatchEnergyApi(_NoApi()));
  @override
  MatchEnergy? get value => MatchEnergy(enabled: true, energy: 6, max: 10, serverTime: DateTime.utc(2027, 1, 4));
}

/// Üretimdeki vitrinin ürünleri (cosmetic_offers)
class _Kozmetik extends CosmeticShopApi {
  _Kozmetik() : super(_NoApi());
  bool acik = true;

  @override
  Future<Map<String, dynamic>> shop() async => {
    'enabled': acik,
    'gems': 40,
    'paid_gems': 100,
    'style_points': 60,
    'offers': [
      for (final (slug, ad, yuva, fiyat, one) in const [
        ('frame_neon', 'Profil çerçevesi: Neon', 'frame', 120, true),
        ('victory_star_rain', 'Zafer animasyonu: Yıldız Yağmuru', 'victory', 150, true),
        ('frame_crimson', 'Profil çerçevesi: Kızıl', 'frame', 80, false),
        ('frame_emerald', 'Profil çerçevesi: Zümrüt', 'frame', 80, false),
        ('card_back_gold', 'Kart arkası: Altın', 'card_back', 100, false),
        ('card_back_ice', 'Kart arkası: Buz', 'card_back', 80, false),
        ('card_back_nebula', 'Kart arkası: Nebula', 'card_back', 80, false),
        ('kit_flame', 'Forma: Alev', 'kit', 90, false),
        ('kit_royal', 'Forma: Kraliyet', 'kit', 90, false),
        ('goal_flames', 'Gol kutlaması: Alevler', 'goal', 90, false),
      ])
        {
          'id': 'offer_$slug', 'item_slug': slug, 'name': ad, 'description': 'açıklama', 'slot': yuva, 'price_gems': fiyat,
          'price_style': null, 'featured': one, 'owned': slug == 'kit_flame', 'equipped': false,
        },
    ],
  };
}

const _elmaslar = [('gems_starter_100', 100, 39.99), ('gems_popular_300', 300, 99.99), ('gems_large_700', 700, 199.99)];

class _Katalog extends PurchaseApi {
  _Katalog() : super(_NoApi());
  @override
  Future<Map<String, dynamic>> catalog() async => {
    'enabled': true,
    'products': [
      for (final (id, elmas, _) in _elmaslar)
        {
          'id': id, 'category': 'GEM_PACK', 'store_product_id': id, 'product_type': 'consumable', 'name': '$elmas Elmas',
          'contents': {'paid_gems': elmas},
        },
    ],
  };
}

class _Magaza implements StoreClient {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<Map<String, StorePrice>> prices(Set<String> ids) async => {
    for (final (id, _, fiyat) in _elmaslar) id: StorePrice('₺${fiyat.toStringAsFixed(2)}', fiyat, 'TRY'),
  };
  @override
  Stream<List<StorePurchase>> get updates => const Stream.empty();
  @override
  Future<List<StorePurchase>> unfinished(Set<String> consumableStoreIds) async => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late SessionManager session;
  late _Gunluk gunluk;
  late _Kozmetik kozmetik;
  String? gidilen;

  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    session = await goldenSession();
    gunluk = _Gunluk();
    kozmetik = _Kozmetik();
    gidilen = null;
    getIt
      ..registerSingleton<SessionManager>(session)
      ..registerSingleton<DailyLoopService>(gunluk)
      ..registerSingleton<MatchEnergyController>(_Enerji())
      ..registerSingleton<SocialApi>(FakeSocialApi())
      ..registerSingleton<CosmeticShopController>(CosmeticShopController(kozmetik))
      ..registerSingleton<PurchaseController>(PurchaseController(_Katalog(), _Magaza()))
      ..registerFactory<StoreViewModel>(
        () => StoreViewModel(
          GoldenStoreRepo(),
          session,
          dailyOffer: () async => const DailyShopStatus(
            enabled: true, packSlug: 'premium', name: 'Altın Paket', cardCount: 5, price: 2000, discountPct: 25, discountedPrice: 1500,
          ),
          buyDailyOffer: (_, _) async => kGoldenOpening,
        ),
      );
    ArenaHub.enabled.value = true;
  });
  tearDown(() => ArenaHub.enabled.value = false);

  Future<void> kur(WidgetTester t, Size boyut) async {
    t.view.physicalSize = boyut;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const RepaintBoundary(key: Key('ekran'), child: V21StoreScreen()))],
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

  Future<void> bolum(WidgetTester t, String id) async {
    final dugme = find.byKey(Key('bolum-$id'));
    await t.ensureVisible(dugme);
    await t.pump();
    await t.tap(dugme);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> gorsel(String ad) async {
    if (v21GoldenSkipReason != null) return;
    await expectLater(find.byKey(const Key('ekran')), matchesGoldenFile('goldens/$ad.png'));
  }

  for (final boyut in kV21AllSizes) {
    testWidgets('dolu mağaza ${v21SizeName(boyut)} taşmaz', (t) async {
      await kur(t, boyut);
      expect(t.takeException(), isNull);
      if (kV21GoldenSizes.contains(boyut)) {
        await gorsel('v21_hub_store_${v21SizeName(boyut)}');
      }
    });
  }

  testWidgets('kısayollar bölüme kaydırır', (t) async {
    await kur(t, const Size(390, 844));
    final ust = t.getBottomLeft(find.byKey(const Key('bolum-gunluk'))).dy;
    for (final (id, hedef) in [
      ('paketler', find.text('KART PAKETLERİ').last),
      ('gorunumler', find.byKey(const Key('raf-ÖNE ÇIKANLAR'))),
      ('altin', find.byKey(const Key('elmas-bolumu'))),
      ('elmas', find.byKey(const Key('elmas-paketleri'))),
    ]) {
      await bolum(t, id);
      expect(t.takeException(), isNull);
      final y = t.getTopLeft(hedef).dy;
      expect(y, inInclusiveRange(ust, 844), reason: id);
      await gorsel('v21_hub_store_$id');
    }
    await bolum(t, 'gunluk');
    expect(find.byKey(const Key('magaza-gunluk-sandik')).hitTestable(), findsOneWidget);
  });

  testWidgets('ücretsiz sandık bir kez alınır', (t) async {
    await kur(t, const Size(390, 844));
    await t.ensureVisible(find.text('ÜCRETSİZ'));
    await t.tap(find.text('ÜCRETSİZ'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(gunluk.alma, 1);
    expect(find.text('ALINDI'), findsOneWidget);
    await t.tap(find.text('ALINDI'));
    await t.pump();
    expect(gunluk.alma, 1);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('ekran açıkken gün değişince yeni ücretsiz sandık gelir', (t) async {
    gunluk.yeniGun = clock.now().add(const Duration(hours: 2));
    await kur(t, const Size(390, 844));
    expect(find.text('ALINDI'), findsOneWidget);
    final sayac = find.descendant(of: find.byType(V21Countdown), matching: find.byType(Text));
    expect(t.widget<Text>(sayac).data, startsWith('1:59:'));
    final ilk = t.widget<Text>(sayac).data;
    await t.pump(const Duration(seconds: 1));
    expect(t.widget<Text>(sayac).data, isNot(ilk));
    await t.pump(const Duration(hours: 2, minutes: 1));
    await t.pump();
    expect(find.text('ALINDI'), findsNothing);
    expect(find.text('ÜCRETSİZ'), findsOneWidget);
    // Yeni gün okununca sunucu sürekli sorgulanmaz
    final once = gunluk.sorgu;
    await t.pump(const Duration(minutes: 30));
    expect(gunluk.sorgu, once);
  });

  testWidgets('sayaç bitmeden reklamla bir sandık daha açılır; hak bitince ALINDI yazar', (t) async {
    final reklam = _ReklamApi();
    getIt.registerFactory<RewardedAdController>(
      () => RewardedAdController(reklam, _ReklamVar(), foreground: () => true),
    );
    await kur(t, const Size(390, 844));
    // Ücretsiz sandık dururken reklam teklif edilmez
    expect(find.text('REKLAMLA AÇ'), findsNothing);
    gunluk.yeniGun = clock.now().add(const Duration(hours: 2));
    await t.ensureVisible(find.text('ÜCRETSİZ'));
    await t.tap(find.text('ÜCRETSİZ'));
    await t.pump();
    await t.pump(const Duration(seconds: 6));
    expect(find.byType(V21Countdown), findsOneWidget);
    var degisim = 0;
    void say() => degisim++;
    chestInventoryChanged.addListener(say);
    addTearDown(() => chestInventoryChanged.removeListener(say));
    // Alınan sandık gümüş, reklamınki bronz: kutu verilecek olanı yazar
    expect(find.text('BRONZ SANDIK'), findsOneWidget);
    await t.tap(find.text('REKLAMLA AÇ'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(reklam.acilan, AdPlacement.dailyChest);
    expect(find.textContaining('Bronz sandık'), findsOneWidget);
    await t.tap(find.text('TAMAM'));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(degisim, 1);
    expect(find.text('REKLAMLA AÇ'), findsNothing);
    expect(find.text('ALINDI'), findsOneWidget);
    expect(find.text('GÜMÜŞ SANDIK'), findsOneWidget);
    expect(find.byType(V21Countdown), findsOneWidget);
  });

  testWidgets('dar ekranda sayaç ve reklam düğmesi taşmaz', (t) async {
    getIt.registerFactory<RewardedAdController>(() => RewardedAdController(_ReklamApi(), _ReklamVar()));
    gunluk.yeniGun = clock.now().add(const Duration(hours: 23));
    await kur(t, const Size(320, 568));
    expect(t.takeException(), isNull);
    expect(find.text('REKLAMLA AÇ'), findsOneWidget);
  });

  testWidgets('uygulama öne gelince sandık yenilenir; kopuk bağlantı kutuyu silmez', (t) async {
    await kur(t, const Size(390, 844));
    gunluk.alma = 1;
    void gecis(List<AppLifecycleState> l) => l.forEach(t.binding.handleAppLifecycleStateChanged);
    gecis([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
    gecis([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await t.pump();
    await t.pump();
    expect(find.text('ALINDI'), findsOneWidget);
    gunluk.kopuk = true;
    gecis([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('magaza-gunluk-sandik')), findsOneWidget);
  });

  testWidgets('elmas başka bölümde harcanınca üst ve GÖRÜNÜMLER bakiyesi aynı kalır', (t) async {
    await getIt.unregister<CosmeticShopController>();
    getIt.registerSingleton<CosmeticShopController>(CosmeticShopController(kozmetik, session: session));
    await kur(t, const Size(390, 844));
    expect(session.user!.gems + session.user!.paidGems, 140);
    // 140 elmasın 110'u altına çevrildi
    await t.runAsync(() => session.updateUser(session.user!.copyWith(gems: 0, paidGems: 30)));
    await t.pump();
    expect(find.bySemanticsLabel('140 elmas'), findsNothing);
    expect(find.bySemanticsLabel('30 elmas'), findsWidgets);
  });

  testWidgets('sahip olunan öne çıkan ürün üst rafta durmaz; tek ürünlü türler DİĞER rafında', (t) async {
    await kur(t, const Size(390, 844));
    expect(find.byKey(const Key('raf-DİĞER')), findsOneWidget);
    expect(find.byKey(const Key('raf-FORMA')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('raf-DİĞER')), matching: find.byKey(const Key('kozmetik-offer_goal_flames'))), findsOneWidget);
  });

  for (final (anahtar, rota) in [
    ('magaza-sandiklar', AppRoutes.chests),
    ('magaza-takas', AppRoutes.sbc),
  ]) {
    testWidgets('$anahtar $rota açar', (t) async {
      await kur(t, const Size(390, 844));
      final d = find.descendant(of: find.byKey(Key(anahtar)), matching: find.byType(V21GameButton));
      await t.ensureVisible(d);
      await t.pump();
      await t.tap(d);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(gidilen, rota);
    });
  }

  testWidgets('kozmetik satışı kapalıysa bölümü ve kısayolu yok', (t) async {
    kozmetik.acik = false;
    await kur(t, const Size(390, 844));
    expect(find.byKey(const Key('bolum-gorunumler')), findsNothing);
    expect(find.byKey(const Key('bolum-elmas')), findsOneWidget);
  });

  testWidgets('anahtar kapalı: eski mağaza', (t) async {
    ArenaHub.enabled.value = false;
    await kur(t, const Size(390, 844));
    expect(find.byKey(const Key('bolum-gunluk')), findsNothing);
  });
}
