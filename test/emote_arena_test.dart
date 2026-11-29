import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/network/websocket_service.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/features/emotes/emote_api.dart';
import 'package:futbol_card/features/match/presentation/viewmodel/match_view_model.dart';
import 'package:futbol_card/ui_v21/screens/arena/v21_arena_screen.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_emote_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'goldens/sahte_veri.dart';
import 'ui_v21/v21_test_support.dart';

/// 070 — maç ekranında emoji: düğme kartları ve hamle düğmelerini kapatmaz,
/// gönderim var olan soketten, gelen emoji rakip tarafında. Koleksiyon
/// ekranı dar ve geniş boyutta taşmaz.
///
/// `EMOJI_GORUNTU=<klasör>` ile ekran görüntüsü de yazılır.

class _Socket extends GoldenSocket {
  final olaylar = StreamController<RealtimeEvent>.broadcast();
  final giden = <Map<String, dynamic>>[];

  @override
  Stream<RealtimeEvent> get events => olaylar.stream;

  @override
  bool send(Map<String, dynamic> mesaj) {
    giden.add(mesaj);
    return true;
  }
}

class _EmoteApi implements EmoteApi {
  _EmoteApi(this.enabled);
  final bool enabled;

  @override
  Future<Map<String, dynamic>> overview() async => {
    'enabled': enabled,
    'deck_max': 8,
    'cooldown_ms': 3000,
    'display_ms': 1800,
    'deck': ['captain_thumbsup', 'captain_clap', 'captain_laugh', 'captain_shocked', 'captain_cry', 'sticker_football'],
    'emotes': [
      for (final (slug, ad, sahip, nadirlik) in [
        ('captain_thumbsup', 'Kaptan: Süper', true, 'common'),
        ('captain_clap', 'Kaptan: Alkış', true, 'common'),
        ('captain_laugh', 'Kaptan: Kahkaha', true, 'common'),
        ('captain_shocked', 'Kaptan: Şaşkın', true, 'common'),
        ('captain_cry', 'Kaptan: Gözyaşı', true, 'rare'),
        ('sticker_football', 'Alkışlayan Top', true, 'common'),
        ('captain_angry', 'Kaptan: Öfke', false, 'rare'),
        ('captain_victory', 'Kaptan: Kupa', false, 'epic'),
        ('sticker_gift', 'Sürpriz Kutu', false, 'rare'),
        ('sticker_trophy', 'Dans Eden Kupa', false, 'epic'),
      ])
        {'slug': slug, 'name': ad, 'owned': sahip, 'rarity': nadirlik},
    ],
  };

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

void main() {
  late SessionManager session;
  late _Socket socket;

  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
  });

  Future<void> pump(WidgetTester t, Widget screen, Size size, {bool enabled = true}) async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    session = await goldenSession();
    socket = _Socket();
    getIt
      ..registerFactory<WebSocketService>(() => socket)
      ..registerLazySingleton<EmoteApi>(() => _EmoteApi(enabled))
      ..registerFactoryParam<MatchViewModel, String, void>(
        (id, _) => MatchViewModel(GoldenArenaRepo(), socket, session, matchId: id),
      );
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider<SessionManager>.value(
        value: session,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: RepaintBoundary(key: const Key('screen'), child: screen),
        ),
      ),
    );
    await t.runAsync(() async {
      for (final a in V21Assets.all) {
        await precacheImage(AssetImage(a), t.binding.rootElement!);
      }
    });
    await bekle(t);
  }

  Future<void> goruntu(WidgetTester t, String ad) async {
    final klasor = Platform.environment['EMOJI_GORUNTU'];
    if (klasor == null) return;
    // Görsellerin diskten okunmasına gerçek zaman tanı
    for (var i = 0; i < 4; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await t.pump(const Duration(milliseconds: 20));
    }
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(const Key('screen')));
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: 2);
      final veri = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$klasor/$ad.png').writeAsBytesSync(veri!.buffer.asUint8List());
    });
  }

  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets('emoji menüsü hamle alanını kapatmaz ve soketten gönderir ${size.width.round()}', (t) async {
      await pump(t, const V21ArenaScreen(matchId: 'm'), size);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('emoji-dugmesi')));
      await bekle(t, 3);
      final menu = t.getRect(find.byKey(const Key('emoji-menusu')));
      final basliklar = find.text('FORVET KARTINI SEÇ');
      if (basliklar.evaluate().isNotEmpty) {
        expect(menu.bottom, lessThan(t.getRect(basliklar).top), reason: 'el kapanmaz');
      }
      expect(menu.bottom, lessThan(size.height / 2));
      for (final kart in [...find.byType(V21PlayerCard).evaluate(), ...find.byType(V21CardBack).evaluate()]) {
        final kutu = kart.renderObject! as RenderBox;
        final alan = kutu.localToGlobal(Offset.zero) & kutu.size;
        expect(menu.overlaps(alan), isFalse, reason: 'menü kartı kapatmaz: $alan');
      }
      await goruntu(t, 'menu_${size.width.round()}');
      await t.tap(find.byKey(const Key('emoji-captain_laugh')));
      await t.pump();
      expect(socket.giden.single, {'type': 'emote_send', 'match_id': 'm', 'emote_id': 'captain_laugh'});
      expect(find.byKey(const Key('emoji-menusu')), findsNothing);
      socket.olaylar
        ..add(const RealtimeEvent(type: RealtimeEventType.emoteAck, matchId: 'm', emoteId: 'captain_laugh', ok: true))
        ..add(
          const RealtimeEvent(
            type: RealtimeEventType.emoteReceived,
            matchId: 'm',
            userId: 'o',
            emoteId: 'captain_cry',
          ),
        );
      await bekle(t, 3);
      final ben = t.getRect(find.byKey(const Key('emoji-balonu-ben')));
      final rakip = t.getRect(find.byKey(const Key('emoji-balonu-rakip')));
      expect(ben.center.dx, lessThan(size.width / 2));
      expect(rakip.center.dx, greaterThan(size.width / 2));
      expect(ben.overlaps(rakip), isFalse);
      expect(t.takeException(), isNull);
      await goruntu(t, 'balon_${size.width.round()}');
      await t.pump(const Duration(seconds: 4));
      expect(find.byKey(const Key('emoji-balonu-ben')), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('sunucu kapalıyken maç ekranında emoji düğmesi yok', (t) async {
    await pump(t, const V21ArenaScreen(matchId: 'm'), const Size(390, 844), enabled: false);
    expect(find.byKey(const Key('emoji-dugmesi')), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  for (final size in [const Size(320, 568), const Size(390, 844), const Size(1024, 768)]) {
    testWidgets('koleksiyon ekranı: deste, kilitliler, animasyonlu önizleme ${size.width.round()}', (t) async {
      await pump(t, const V21EmoteScreen(), size);
      expect(t.takeException(), isNull);
      expect(find.text('AKTİF DESTE 6/8'), findsOneWidget);
      await goruntu(t, 'koleksiyon_${size.width.round()}');
      final karo = find.byKey(const Key('emoji-karo-captain_clap'));
      await t.ensureVisible(karo);
      await bekle(t, 3);
      await t.tap(karo);
      await bekle(t, 6);
      expect(find.byKey(const Key('emoji-onizleme')), findsOneWidget);
      expect(find.text('DESTEDEN ÇIKAR'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}

Future<void> bekle(WidgetTester t, [int kare = 10]) async {
  for (var i = 0; i < kare; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}
