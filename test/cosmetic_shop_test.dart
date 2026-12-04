import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/monetization/cosmetics/cosmetic_shop.dart';
import 'package:futbol_card/ui_v21/components/v21_cosmetics.dart';
import 'package:futbol_card/ui_v21/screens/monetization/v21_cosmetic_shop.dart';

/// 062: kozmetik mağaza — sunucu fiyatı, tekrar güvenli satın alma,
/// görünmeyen ürün satılmaz.

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class FakeShopApi extends CosmeticShopApi {
  FakeShopApi() : super(_NoApi());

  bool enabled = true;
  int gems = 50;
  int paidGems = 100;
  final owned = <String>{};
  final keys = <String>[];
  AppException? nextError;

  static const _teklifler = [
    ('offer_frame_neon', 'frame_neon', 'Profil çerçevesi: Neon', 'frame', 120, true),
    ('offer_victory_star_rain', 'victory_star_rain', 'Zafer animasyonu: Yıldız Yağmuru', 'victory', 150, false),
  ];

  @override
  Future<Map<String, dynamic>> shop() async => {
    'enabled': enabled,
    'gems': gems,
    'paid_gems': paidGems,
    'style_points': style,
    'offers': [
      for (final (id, slug, name, slot, price, featured) in _teklifler)
        {
          'id': id,
          'item_slug': slug,
          'name': name,
          'description': 'açıklama',
          'slot': slot,
          'price_gems': price,
          'price_style': id == 'offer_frame_neon' ? 100 : null,
          'featured': featured,
          'owned': owned.contains(slug),
          'equipped': false,
        },
    ],
  };

  final currencies = <String>[];
  int style = 0;

  @override
  Future<Map<String, dynamic>> buy(String offerId, String requestKey, {String currency = 'gems'}) async {
    keys.add(requestKey);
    currencies.add(currency);
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
    final t = _teklifler.firstWhere((x) => x.$1 == offerId);
    if (currency == 'style') {
      style -= 100;
      owned.add(t.$2);
      return {'item_slug': t.$2, 'style_points': style};
    }
    final free = gems < t.$5 ? gems : t.$5;
    gems -= free;
    paidGems -= t.$5 - free;
    owned.add(t.$2);
    return {'item_slug': t.$2, 'gems': gems, 'paid_gems': paidGems};
  }
}

class _EmojiShopApi extends FakeShopApi {
  @override
  Future<Map<String, dynamic>> shop() async => {
    'enabled': true,
    'gems': 0,
    'paid_gems': 0,
    'offers': [
      for (final (slug, name, owned) in [('captain_cry', 'Kaptan: Gözyaşı', true), ('captain_x', 'Kaptan: Gelecek', false)])
        {'id': 'offer_$slug', 'item_slug': slug, 'name': name, 'slot': 'emote', 'price_gems': 80, 'owned': owned},
    ],
  };
}

void main() {
  late FakeShopApi api;
  late CosmeticShopController c;

  setUp(() {
    api = FakeShopApi();
    c = CosmeticShopController(api);
  });

  test('sunucu kapalı derse mağaza görünmez', () async {
    api.enabled = false;
    await c.load();
    expect(c.enabled, isFalse);
    expect(c.offers, isEmpty);
  });

  test('liste ve bakiye sunucudan; toplam elmas iki bakiyenin toplamı', () async {
    await c.load();
    expect(c.enabled, isTrue);
    expect(c.offers.map((o) => o.id), ['offer_frame_neon', 'offer_victory_star_rain']);
    expect(c.totalGems, 150);
    expect(c.canAfford(c.offers.first), isTrue);
  });

  test('satın alma: sahip olundu, bakiye güncellendi', () async {
    await c.load();
    expect(await c.buy(c.offers.first), isTrue);
    expect(c.offers.first.owned, isTrue);
    expect(c.freeGems, 0);
    expect(c.paidGems, 30);
    // Sahip olunan tekrar alınmaz
    expect(await c.buy(c.offers.first), isFalse);
    expect(api.keys, hasLength(1));
  });

  test('ağ hatasında aynı istek anahtarıyla tekrar denenir (çift harcama yok)', () async {
    await c.load();
    api.nextError = const AppException(message: 'x', type: AppErrorType.network);
    expect(await c.buy(c.offers.first), isFalse);
    expect(await c.buy(c.offers.first), isTrue);
    expect(api.keys, hasLength(2));
    expect(api.keys[0], api.keys[1]);
  });

  test('kural hatasında anahtar bırakılır ve mesaj gösterilir', () async {
    await c.load();
    api.nextError = const AppException(message: 'x', type: AppErrorType.gameRule, technicalDetail: 'not_enough_gems');
    expect(await c.buy(c.offers.first), isFalse);
    expect(c.error, 'Yeterli elmasın yok.');
    expect(await c.buy(c.offers.first), isTrue);
    expect(api.keys[0], isNot(api.keys[1]));
  });

  test('stil puanıyla alım: yalnız stil fiyatı olan teklif, elmas değişmez', () async {
    api.style = 120;
    await c.load();
    expect(c.canAffordStyle(c.offers.first), isTrue);
    expect(c.canAffordStyle(c.offers.last), isFalse);
    expect(await c.buy(c.offers.last, withStyle: true), isFalse);
    expect(await c.buy(c.offers.first, withStyle: true), isTrue);
    expect(api.currencies, ['style']);
    expect(c.stylePoints, 20);
    expect(c.totalGems, 150);
  });

  test('sunucunun sattığı her kozmetik istemcide çizilebiliyor (görünmeyen ürün satılmaz)', () {
    // Mağaza, premium sezon yolu ve kupa yolu: sunucudaki her kozmetik satırı
    final sql = [
      'database/migrations/043_trophy_road.sql',
      'database/migrations/062_cosmetic_shop.sql',
      'database/migrations/063_power_free_season_pass.sql',
      'database/migrations/067_season_rotation_experiments_analytics.sql',
      'database/migrations/068_cosmetic_expansion.sql',
      'database/migrations/071_ice_card_back.sql',
    ].map((p) => File(p).readAsStringSync()).join('\n');
    // (slug, 'cosmetic', kategori, ad, açıklama, null, null, yuva, ...
    final satirlar = RegExp(r"\('([a-z0-9_]+)',\s*'cosmetic'[\s\S]*?null,\s*null,\s*'([a-z_]+)'").allMatches(sql);
    expect(satirlar.length, greaterThanOrEqualTo(22));
    for (final m in satirlar) {
      expect(cosmeticDrawable(m[2]!, m[1]!), isTrue, reason: '${m[1]} (${m[2]}) istemcide çizilmiyor');
    }
    expect(cosmeticDrawable('goal', 'bilinmeyen'), isFalse);
  });

  testWidgets('her yuvanın önizlemesi kendi bileşeniyle çizilir', (tester) async {
    for (final (slot, slug) in const [
      ('frame', 'frame_neon'),
      ('victory', 'victory_star_rain'),
      ('card_skin', 'card_skin_night'),
      ('card_back', 'card_back_nebula'),
      ('stadium', 'stadium_sunset'),
      ('arena', 'arena_rainy_night'),
      ('kit', 'kit_royal'),
      ('goal', 'goal_flames'),
      ('intro', 'intro_lightning'),
      ('reveal', 'reveal_shockwave'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 260,
                height: 150,
                child: CosmeticOfferArt(key: ValueKey(slug), slug: slug, slot: slot, size: 150, animate: true),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: slug);
      if (const {'goal', 'intro', 'reveal'}.contains(slot)) {
        expect(find.byKey(Key('efekt-$slug')), findsOneWidget, reason: slug);
      }
    }
    // Efekt dokunuşu engellemez ve maç bilgisini kalıcı örtmez: biter
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: CosmeticEffectOverlay(slug: 'goal_flames'))));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('efekt-goal_flames')), findsNothing);
  });
  testWidgets('emoji teklifi destesine yönlendirir; çizimi olmayan ürün listelenmez', (tester) async {
    final emoji = CosmeticShopController(_EmojiShopApi());
    await emoji.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(child: V21CosmeticShopSection(controller: emoji)),
        ),
      ),
    );
    expect(find.text('Gözyaşı'), findsOneWidget);
    expect(find.text('Emoji'), findsOneWidget);
    expect(find.text('DESTE'), findsOneWidget);
    expect(find.text('GİY'), findsNothing);
    expect(find.text('Gelecek'), findsNothing, reason: 'uygulamada görseli yok');
  });

  testWidgets('kozmetik bölümü: önizleme açılır, onayla satın alınır', (tester) async {
    await c.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(child: V21CosmeticShopSection(controller: c)),
        ),
      ),
    );
    expect(find.byKey(const Key('kozmetik-magaza')), findsOneWidget);
    expect(find.text('Neon'), findsOneWidget);

    // Kart → önizleme
    await tester.tap(find.byKey(const Key('kozmetik-offer_frame_neon')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('kozmetik-onizleme')), findsOneWidget);
    await tester.tap(find.text('120 ELMAS'));
    await tester.pump(const Duration(milliseconds: 400));

    // Açık onay: ücretsiz + ücretli dağılımı yazılır
    expect(find.text('120 elmas: 50 ücretsiz + 70 satın alınmış elmas.'), findsOneWidget);
    await tester.tap(find.text('SATIN AL').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.owned, contains('frame_neon'));
    await tester.tap(find.text('TAMAM'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('GİY'), findsOneWidget);
  });
}
