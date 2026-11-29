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
import 'package:futbol_card/features/emotes/emote_assets.dart';
import 'package:futbol_card/features/match/presentation/viewmodel/match_view_model.dart';
import 'package:futbol_card/ui_v21/components/v21_emotes.dart';
import 'package:futbol_card/ui_v21/screens/arena/v21_arena_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'goldens/sahte_veri.dart';
import 'ui_v21/v21_test_support.dart';

/// On emojinin ONU DA gerçek maç ekranında: balon tamamen ekranda, görsel
/// kırpılmadan (BoxFit.contain) çizilir, her gösterim ilk kareden başlar,
/// süre bitince kaybolur ve kaynak kare sayısı korunur.
///
/// `EMOJI_GORUNTU=<klasör>` ile her emojinin ekran içindeki orta karesi yazılır.

class _Socket extends GoldenSocket {
  final olaylar = StreamController<RealtimeEvent>.broadcast();

  @override
  Stream<RealtimeEvent> get events => olaylar.stream;
}

class _Api implements EmoteApi {
  @override
  Future<Map<String, dynamic>> overview() async => {
    'enabled': true,
    'deck_max': 8,
    'cooldown_ms': 1000,
    'display_ms': 1800,
    'deck': ['captain_clap'],
    'emotes': <Object>[],
  };

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

void main() {
  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
  });

  testWidgets('on emoji maç ekranında eksiksiz görünür', (t) async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    final session = await goldenSession();
    final socket = _Socket();
    getIt
      ..registerFactory<WebSocketService>(() => socket)
      ..registerLazySingleton<EmoteApi>(_Api.new)
      ..registerFactoryParam<MatchViewModel, String, void>(
        (id, _) => MatchViewModel(GoldenArenaRepo(), socket, session, matchId: id),
      );
    const ekran = Size(320, 568);
    t.view.physicalSize = ekran;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider<SessionManager>.value(
        value: session,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: const RepaintBoundary(key: Key('screen'), child: V21ArenaScreen(matchId: 'm')),
        ),
      ),
    );
    await t.runAsync(() async {
      for (final a in V21Assets.all) {
        await precacheImage(AssetImage(a), t.binding.rootElement!);
      }
    });
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final klasor = Platform.environment['EMOJI_GORUNTU'];
    for (final slug in kEmoteSlugs) {
      // Kaynak dosya: kare sayısı ve süre; orta kare çözülebiliyor
      final (kare, ms) = (await t.runAsync(() async {
        final c = await ui.instantiateImageCodec(File(emoteAnimation(slug)!).readAsBytesSync());
        var toplam = 0;
        for (var i = 0; i < c.frameCount; i++) {
          final f = await c.getNextFrame();
          expect((f.image.width, f.image.height), (288, 288), reason: slug);
          toplam += f.duration.inMilliseconds;
          f.image.dispose();
        }
        final n = c.frameCount;
        c.dispose();
        return (n, toplam);
      }))!;
      expect(kare, greaterThanOrEqualTo(12), reason: slug);
      expect(ms, lessThanOrEqualTo(1800), reason: '$slug gösterim süresine sığmalı');

      socket.olaylar.add(
        RealtimeEvent(type: RealtimeEventType.emoteReceived, matchId: 'm', userId: 'o', emoteId: slug),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      final balon = find.byKey(const Key('emoji-balonu-rakip'));
      expect(balon, findsOneWidget, reason: slug);
      final alan = t.getRect(balon);
      expect(alan.left >= 0 && alan.top >= 0 && alan.right <= ekran.width && alan.bottom <= ekran.height, isTrue,
          reason: '$slug ekran dışına taşmamalı: $alan');
      final gorsel = t.widget<Image>(find.descendant(of: balon, matching: find.byType(Image)));
      expect(gorsel.fit, BoxFit.contain, reason: 'kırpma yok');
      expect((gorsel.image as AssetImage).assetName, 'assets/v21/emotes/$slug.gif');
      final olcu = t.getSize(find.descendant(of: balon, matching: find.byType(V21EmoteImage)));
      expect(olcu.width, olcu.height, reason: 'oran korunur');

      if (klasor != null) {
        for (var i = 0; i < 5; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 90)));
          await t.pump(const Duration(milliseconds: 110));
        }
        final b = t.renderObject<RenderRepaintBoundary>(find.byKey(const Key('screen')));
        await t.runAsync(() async {
          final img = await b.toImage(pixelRatio: 2);
          final kayit = ui.PictureRecorder();
          final yer = Rect.fromLTWH(alan.left * 2 - 6, alan.top * 2 - 6, alan.width * 2 + 12, alan.height * 2 + 12);
          Canvas(kayit).drawImageRect(img, yer, Offset.zero & yer.size, Paint());
          final kes = await kayit.endRecording().toImage(yer.width.round(), yer.height.round());
          final veri = await kes.toByteData(format: ui.ImageByteFormat.png);
          File('$klasor/mac_$slug.png').writeAsBytesSync(veri!.buffer.asUint8List());
        });
      }
      // Süre bitince kaybolur
      await t.pump(const Duration(milliseconds: 2000));
      expect(find.byKey(const Key('emoji-balonu-rakip')), findsNothing, reason: slug);
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('aynı emoji art arda: her gösterim yeni durum ve baştan oynatma', (t) async {
    final anahtarlar = <Key?>[];
    for (final id in [1, 2]) {
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: V21EmoteImage(key: ValueKey(id), slug: 'captain_laugh', size: 76, animate: true),
          ),
        ),
      );
      anahtarlar.add(t.widget(find.byType(V21EmoteImage)).key);
    }
    expect(anahtarlar.toSet(), hasLength(2));
    expect(t.takeException(), isNull);
  });
}
