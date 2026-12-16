import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/features/items/cosmetics/item_art.dart';
import 'package:futbol_card/features/items/cosmetics/player_frames.dart';
import 'package:futbol_card/ui_v21/components/v21_cosmetics.dart';
import 'package:futbol_card/ui_v21/components/v21_framed.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:material_ui/material_ui.dart';

/// Teslim edilen eşya görselleri: dosyalar, çerçeve yerleşimi, kart arkası
/// ve görseli olmayan ürünlerde vektör yedek.
void main() {
  tearDown(() => getIt.reset());

  final manifest = (jsonDecode(File('assets/v21/items/manifest.json').readAsStringSync()) as Map)['items'] as List;

  test('manifest, dosyalar ve üretilen Dart listesi aynı', () {
    expect(manifest.map((e) => (e as Map)['name']).toSet(), kItemArt);
    for (final e in manifest.cast<Map<String, dynamic>>()) {
      final dosya = File(itemArtAsset(e['name'] as String)!);
      expect(dosya.lengthSync(), e['bytes'], reason: '${e['name']} manifest güncel değil');
      expect(dosya.lengthSync(), lessThan(250 * 1024));
      expect(File(e['source'] as String).existsSync(), isTrue);
    }
    expect(File('pubspec.yaml').readAsStringSync(), contains('assets/v21/items/'));
    expect(itemArtAsset('olmayan'), isNull);
  });

  test('her görselli çerçeve oyunda tanınan bir ürün; boşluk ortada', () {
    // 6 el çizimi + 8 Higgsfield çerçevesi (lig, sezon yolu, Sezon 1)
    expect(kFrameArt.keys, hasLength(14));
    for (final e in kFrameArt.entries) {
      expect(cosmeticFramePalette(e.key), isNotNull, reason: e.key);
      final a = e.value;
      expect((a.cx / a.width - 0.5).abs(), lessThan(0.04), reason: e.key);
      expect(a.radius / a.width, inInclusiveRange(0.25, 0.4), reason: e.key);
      // Avatar boşluğa yerleşir, kenarı en çok %5 örtülür
      final yer = V21FrameLayout(a, 100);
      expect(yer.width, greaterThan(100));
      expect(yer.left, lessThan(0));
    }
  });

  test('eşya görseli: ürüne özel, kategori, yoksa vektör', () {
    expect(v21ItemAsset(category: 'joker', slug: 'joker_gold'), 'assets/v21/items/joker.png');
    expect(v21ItemAsset(category: 'card_back', slug: 'card_back_ice'), 'assets/v21/items/card_back_ice.png');
    expect(v21ItemAsset(category: 'profile_frame', slug: 'frame_neon'), 'assets/v21/items/frame_neon.png');
    for (final k in ['chest_speedup', 'event_ticket', 'season_badge', 'profile_frame']) {
      expect(v21ItemAsset(category: k, slug: 'baska'), isNull, reason: k);
    }
  });

  testWidgets('görselli çerçeve yerleşimi büyütmeden avatara biner', (t) async {
    const kimlik = '00000000-0000-0000-0000-00000000000a';
    getIt.registerSingleton(
      PlayerFrames(
        (ids) async => {
          'frames': {kimlik: 'frame_neon'},
        },
      ),
    );
    await t.pumpWidget(
      const MaterialApp(
        home: Center(
          child: V21Framed(userId: kimlik, size: 40, child: SizedBox(width: 40, height: 40)),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.byType(V21FrameImage), findsOneWidget);
    expect(t.getSize(find.byType(V21Framed)), const Size(40, 40));
    expect(t.getSize(find.byType(V21FrameImage)).width, greaterThan(55));
    expect(t.takeException(), isNull);
  });

  testWidgets('görselli kart arkasında "?" yok; görselsizde var', (t) async {
    Future<void> kur(String? skin) => t.pumpWidget(
      MaterialApp(home: Center(child: V21CardBack(width: 100, skin: skin))),
    );
    await kur('card_back_ice');
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('?'), findsNothing);
    // Görseli olmayan bir kart arkası adı
    await kur('card_back_olmayan');
    expect(find.text('?'), findsOneWidget);
    await kur(null);
    expect(find.text('?'), findsOneWidget);
  });

  testWidgets('maç içi efektler ekranın ortasına görsel koymaz, kenardan oynar ve biter', (t) async {
    Future<void> kur(Widget w) => t.pumpWidget(MaterialApp(home: SizedBox(width: 400, height: 700, child: w)));
    for (final slug in ['goal_flames', 'intro_lightning', 'reveal_shockwave']) {
      await kur(CosmeticEffectOverlay(key: ValueKey(slug), slug: slug));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(Key('efekt-$slug')), findsOneWidget, reason: slug);
      expect(find.byType(Image), findsNothing, reason: slug);
      await t.pump(const Duration(seconds: 2));
      expect(find.byKey(Key('efekt-$slug')), findsNothing, reason: slug);
    }
    // Gecikmeli gol: sonuç çıkana kadar hiçbir şey çizilmez
    await kur(const CosmeticEffectOverlay(key: ValueKey('gec'), slug: 'goal_flames', delay: Duration(milliseconds: 600)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('efekt-goal_flames')), findsNothing);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('efekt-goal_flames')), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.byKey(const Key('efekt-goal_flames')), findsNothing);
  });

  testWidgets('zafer animasyonu ortaya kupa koymaz; kenar parlar, sonra söner', (t) async {
    for (final slug in ['victory_fireworks', 'victory_star_rain']) {
      await t.pumpWidget(MaterialApp(home: SizedBox(width: 400, height: 700, child: cosmeticVictoryOverlay(slug, active: true))));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(Image), findsNothing, reason: slug);
      expect(find.byKey(const Key('efekt-kenar-parlama')), findsOneWidget, reason: slug);
      await t.pump(const Duration(seconds: 4));
      expect(find.byKey(const Key('efekt-kenar-parlama')), findsNothing, reason: slug);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('sezon rozeti çizimiyle gösterilir', (t) async {
    await t.pumpWidget(const MaterialApp(home: Center(child: SeasonBadgeChip('badge_s1_gold'))));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.military_tech_rounded), findsNothing);
  });
}
