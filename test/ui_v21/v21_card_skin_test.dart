import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show ByteData;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/utils/result.dart';
import 'package:futbol_card/features/items/domain/items_repository.dart';
import 'package:futbol_card/features/items/presentation/viewmodel/items_view_model.dart';
import 'package:futbol_card/features/settings/presentation/viewmodel/settings_view_model.dart';
import 'package:futbol_card/features/social/social_api.dart' show ShownCard;
import 'package:futbol_card/ui_v21/components/v21_card_skin.dart';
import 'package:futbol_card/ui_v21/components/v21_cosmetics.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_card_skin_screen.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_inventory_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'v21_test_support.dart';

/// 103_animated_card_skins.sql kurallarını izleyen sahte sunucu
class _Repo implements ItemsRepository {
  bool open = true;
  AppException? error;
  final owned = <String>{};
  final equipped = <String, String>{};

  static Map<String, dynamic> _def(String slug, String name, {bool free = false}) => {
    'slug': slug, 'kind': 'cosmetic', 'category': 'card_skin', 'name': 'Kart görünümü: $name',
    'description': '$name açıklaması', 'cosmetic_slot': 'card_skin',
    'params': {free ? 'free' : 'shop': true, 'animated': true, 'flag': 'animated_cards_v1'},
  };

  @override
  Future<Result<ItemInventory>> fetchInventory() async => Success(ItemInventory.fromJson({
    'catalog': [
      if (open) ...[
        _def('card_skin_aurora', 'Kuzey Işıkları', free: true),
        _def('card_skin_ember', 'Kor Alevi'),
        _def('card_skin_comet', 'Kuyruklu Yıldız'),
      ],
    ],
    'items': [for (final s in owned) {'slug': s, 'quantity': 1}],
    'equipped': equipped,
    'enabled': true,
    'server_time': '2026-12-23T12:00:00Z',
  }));

  @override
  Future<Result<void>> equip(String slug, {required String idempotencyKey}) async {
    if (error != null) return Failure(error!);
    owned.add(slug);
    equipped['card_skin'] = slug;
    return const Success(null);
  }

  @override
  Future<Result<void>> unequip(String slot, {required String idempotencyKey}) async {
    equipped.remove(slot);
    return const Success(null);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

ShownCard _kart(String ad, int guc) => ShownCard(
  cardId: ad, slug: 'kart-$ad', fullName: ad, position: CardPosition.goalkeeper, tier: CardTier.silver, power: guc,
);

void main() {
  late _Repo repo;
  late SettingsViewModel ayar;
  setUpAll(loadV21Fonts);
  setUp(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    SharedPreferences.setMockInitialValues({});
    repo = _Repo();
    ayar = SettingsViewModel();
    await ayar.load();
    getIt
      ..registerSingleton<SettingsViewModel>(ayar)
      ..registerFactory<ItemsViewModel>(() => ItemsViewModel(repo));
  });
  tearDown(() async {
    AppLanguageController.instance.value = AppLanguage.tr;
    await getIt.reset();
  });

  Future<void> ac(WidgetTester t, {
    Size boyut = const Size(390, 844), double yazi = 1, bool azalt = false, String yol = AppRoutes.cardSkins,
    List<ShownCard>? kartlar,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    final cards = kartlar ?? [_kart('Zayıf Kaleci', 40), _kart('Güçlü Kaleci', 88)];
    final r = GoRouter(initialLocation: yol, routes: [
      GoRoute(path: AppRoutes.inventory, builder: (_, _) => const V21InventoryScreen()),
      GoRoute(path: AppRoutes.cardSkins, builder: (_, _) => V21CardSkinScreen(debugCards: () async => cards)),
    ]);
    await t.pumpWidget(MaterialApp.router(
      routerConfig: r,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), disableAnimations: azalt),
        child: child!,
      ),
    ));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  V21PlayerCard buyuk(WidgetTester t) => t.widgetList<V21PlayerCard>(find.byType(V21PlayerCard)).first;
  double an(WidgetTester t) => t
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((p) => p.painter).whereType<CardSkinPainter>().first.t.value;
  Future<void> dokun(WidgetTester t, Key k) async {
    await t.ensureVisible(find.byKey(k));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(k));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
  }

  test('sunucudaki üç tema da uygulamada çizilir', () {
    final sql = File('database/migrations/103_animated_card_skins.sql').readAsStringSync();
    final slugs = RegExp(r"\('(card_skin_\w+)', 'cosmetic'").allMatches(sql).map((m) => m[1]!).toSet();
    expect(slugs, V21CardSkin.slugs);
    for (final s in slugs) {
      expect(cosmeticDrawable('card_skin', s), isTrue);
    }
  });

  testWidgets('kendi en güçlü kartında önizler; ücretsiz tema kuşanılır ve çıkarılır', (t) async {
    await ac(t);
    expect(buyuk(t).name, 'Güçlü Kaleci');
    expect(buyuk(t).power, 88);
    expect(buyuk(t).skin, 'card_skin_aurora');
    expect(find.text('ÜCRETSİZ'), findsOneWidget);
    expect(find.text('KİLİTLİ'), findsNWidgets(2));
    await t.tap(find.bySemanticsLabel('Sonraki kart'));
    await t.pump(const Duration(milliseconds: 200));
    expect(buyuk(t).name, 'Zayıf Kaleci');

    await dokun(t, const Key('gorunum-eylem'));
    expect(repo.equipped['card_skin'], 'card_skin_aurora');
    expect(find.text('ÇIKAR'), findsOneWidget);
    await dokun(t, const Key('gorunum-eylem'));
    expect(repo.equipped, isEmpty);
    expect(buyuk(t).skin, isNull);
  });

  testWidgets('sahip olunmayan tema denenir ama kuşanılamaz', (t) async {
    await ac(t);
    await dokun(t, const Key('gorunum-card_skin_ember'));
    expect(buyuk(t).skin, 'card_skin_ember');
    expect(find.byKey(const Key('gorunum-kapali')), findsOneWidget);
    expect(find.byKey(const Key('gorunum-eylem')), findsNothing);
  });

  testWidgets('sunucu reddederse görünüm değişmez ve neden yazılır', (t) async {
    repo.error = const AppException(message: 'x', type: AppErrorType.gameRule, technicalDetail: 'not_enough_items');
    await ac(t);
    await dokun(t, const Key('gorunum-eylem'));
    expect(repo.equipped, isEmpty);
    expect(find.text('Yeterli item yok.', skipOffstage: false), findsOneWidget);
  });

  testWidgets('hareket: açıkken oynar, kendi anahtarıyla durur ve seçim saklanır', (t) async {
    await ac(t);
    final a = an(t);
    await t.pump(const Duration(milliseconds: 500));
    expect(an(t), isNot(a));
    await dokun(t, const Key('kart-hareketi'));
    expect(an(t), V21CardSkin.restAt);
    await t.pump(const Duration(milliseconds: 500));
    expect(an(t), V21CardSkin.restAt);
    expect((await SharedPreferences.getInstance()).getBool('ayar_kart_gorunumu_hareketi'), isFalse);
    await dokun(t, const Key('kart-hareketi'));
    await t.pump(const Duration(milliseconds: 500));
    expect(an(t), isNot(V21CardSkin.restAt));
  });

  testWidgets('animasyonları azalt, Kart parıltısı ve düşük güç hareketi durdurur', (t) async {
    await ac(t, azalt: true);
    await t.pump(const Duration(milliseconds: 500));
    expect(an(t), V21CardSkin.restAt);
    expect(find.textContaining('Şu an durağan', skipOffstage: false), findsOneWidget);
    await ac(t);
    await ayar.setCardAnimations(false);
    await t.pump(const Duration(milliseconds: 500));
    expect(an(t), V21CardSkin.restAt);
    await ayar.setCardAnimations(true);
    V21Motion.lowPower = true;
    addTearDown(() => V21Motion.lowPower = false);
    await ac(t, boyut: const Size(391, 844));
    await t.pump(const Duration(milliseconds: 500));
    expect(an(t), V21CardSkin.restAt);
  });

  testWidgets('envanterde giriş yalnız özellik açıkken var; kapalıyken ekran açıklar', (t) async {
    await ac(t, yol: AppRoutes.inventory);
    expect(find.byKey(const Key('gorunumler-ac')), findsOneWidget);
    repo.open = false;
    await t.pumpWidget(const SizedBox());
    await ac(t, yol: AppRoutes.inventory);
    expect(find.byKey(const Key('gorunumler-ac')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await ac(t);
    expect(find.text('KART GÖRÜNÜMLERİ KAPALI'), findsOneWidget);
  });

  testWidgets('kart yoksa örnek kartla çalışır', (t) async {
    await ac(t, kartlar: const []);
    expect(buyuk(t).name, 'ÖRNEK');
    expect(find.bySemanticsLabel('Sonraki kart'), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final (boyut, yazi, dil) in [
    for (final s in kV21AllSizes) (s, 1.2, AppLanguage.en),
    (const Size(320, 568), 1.2, AppLanguage.tr),
  ]) {
    testWidgets('taşmaz ${v21SizeName(boyut)} ${dil.name}', (t) async {
      AppLanguageController.instance.value = dil;
      await ac(t, boyut: boyut, yazi: yazi);
      expect(t.takeException(), isNull);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('kart bilgisi temadan etkilenmez: güç, mevki ve ad piksel piksel aynı', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(330, 470);
    addTearDown(t.view.reset);
    Future<ByteData> ciz(String? skin, double gecen) async {
      final key = GlobalKey();
      await t.pumpWidget(MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: V21PlayerCard(
              key: ValueKey(skin), name: 'Kaptan', position: CardPosition.forward, tier: CardTier.gold, power: 98,
              width: 330, skin: skin,
            ),
          ),
        ),
      ));
      await t.pump(Duration(milliseconds: (gecen * 10000).round()));
      final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await t.runAsync(() async => (await (await ro.toImage()).toByteData(format: ui.ImageByteFormat.rawRgba))!))!;
    }

    final duz = await ciz(null, 0);
    // Yuvarlak köşelerin dışında kalan iç alanlar (330 px genişlikte)
    const alanlar = {
      'güç': Rect.fromLTRB(22, 22, 62, 62),
      'mevki': Rect.fromLTRB(262, 26, 302, 42),
      'ad': Rect.fromLTRB(32, 362, 298, 446),
    };
    for (final skin in V21CardSkin.slugs) {
      for (final an in const [0.0, 0.31, 0.77]) {
        final b = await ciz(skin, an);
        for (final e in alanlar.entries) {
          var fark = 0;
          for (var y = e.value.top.toInt(); y < e.value.bottom; y++) {
            for (var x = e.value.left.toInt(); x < e.value.right; x++) {
              final i = (y * 330 + x) * 4;
              for (var c = 0; c < 3; c++) {
                final d = (duz.getUint8(i + c) - b.getUint8(i + c)).abs();
                if (d > fark) fark = d;
              }
            }
          }
          // Ad plakası %94 opak: arkadan en çok birkaç ton geçer
          expect(fark, lessThanOrEqualTo(e.key == 'ad' ? 16 : 0), reason: '$skin $an ${e.key}');
        }
      }
    }
  });
}
