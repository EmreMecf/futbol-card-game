import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/emotes/emote_api.dart';
import 'package:futbol_card/features/emotes/emote_collection_controller.dart';
import 'package:futbol_card/features/emotes/match_emote_controller.dart';
import 'package:futbol_card/ui_v21/components/v21_emotes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

/// 070 — emoji: maç içi denetleyici (bekleme, sustur, ayar, biten bağlantı),
/// koleksiyon destesi, görsel yedekleri ve "hareketi azalt".

const _mac = 'mac-1';

Map<String, dynamic> _genel({bool enabled = true, List<String> deck = const ['captain_clap', 'captain_laugh']}) => {
  'enabled': enabled,
  'deck_max': 2,
  'cooldown_ms': 3000,
  'display_ms': 1800,
  'deck': deck,
  'emotes': [
    {'slug': 'captain_clap', 'name': 'Kaptan: Alkış', 'owned': true, 'free': true},
    {'slug': 'captain_laugh', 'name': 'Kaptan: Kahkaha', 'owned': true, 'free': true},
    {'slug': 'captain_cry', 'name': 'Kaptan: Gözyaşı', 'owned': true, 'rarity': 'rare'},
    {'slug': 'captain_angry', 'name': 'Kaptan: Öfke', 'owned': false, 'rarity': 'rare'},
    {'slug': 'captain_future', 'name': 'Yeni', 'owned': true},
  ],
};

RealtimeEvent _olay(RealtimeEventType t, {String match = _mac, String? from, String? emote, bool? ok, String? code, int? ms}) =>
    RealtimeEvent(type: t, matchId: match, userId: from, emoteId: emote, ok: ok, code: code, retryAfterMs: ms);

class _Api extends EmoteApi {
  _Api() : super(_NoApi());
  List<String> deste = ['captain_clap', 'captain_laugh'];
  final kaydedilen = <List<String>>[];
  AppException? hata;

  @override
  Future<Map<String, dynamic>> overview() async => _genel(deck: deste);

  @override
  Future<Map<String, dynamic>> saveDeck(List<String> slugs) async {
    final h = hata;
    if (h != null) throw h;
    kaydedilen.add(slugs);
    deste = slugs;
    return {'deck': slugs};
  }
}

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('maç içi', () {
    late StreamController<RealtimeEvent> olaylar;
    late List<Map<String, dynamic>> giden;
    var bagli = true;
    var gorunur = true;

    MatchEmoteController kur(FakeAsync a, {bool enabled = true}) {
      olaylar = StreamController<RealtimeEvent>.broadcast(sync: true);
      giden = [];
      bagli = true;
      gorunur = true;
      final c = MatchEmoteController(
        matchId: _mac,
        myUserId: 'ben',
        events: olaylar.stream,
        send: (m) {
          if (bagli) giden.add(m);
          return bagli;
        },
        load: () async => _genel(enabled: enabled),
        visible: () => gorunur,
      );
      c.start();
      a.flushMicrotasks();
      return c;
    }

    test('sunucu kapalıysa ya da oyuncu kapattıysa düğme ve gönderim yok', () {
      fakeAsync((a) {
        final c = kur(a, enabled: false);
        expect(c.available, isFalse);
        expect(c.send('captain_clap'), isFalse);
        c.dispose();
        final d = kur(a);
        expect(d.available, isTrue);
        gorunur = false;
        expect(d.available, isFalse);
        olaylar.add(_olay(RealtimeEventType.emoteReceived, from: 'rakip', emote: 'captain_clap'));
        expect(d.opponentBubble, isNull);
        d.dispose();
      });
    });

    test('yalnız kimlik gönderilir; balon sunucu onayıyla; 3 sn bekleme', () {
      fakeAsync((a) {
        final c = kur(a);
        c.toggleMenu();
        expect(c.send('captain_clap'), isTrue);
        expect(giden.single, {'type': 'emote_send', 'match_id': _mac, 'emote_id': 'captain_clap'});
        expect(c.menuOpen, isFalse);
        expect(c.myBubble, isNull, reason: 'onay gelmeden gösterilmez');
        olaylar.add(_olay(RealtimeEventType.emoteAck, emote: 'captain_clap', ok: true));
        expect(c.myBubble?.slug, 'captain_clap');
        expect(c.send('captain_laugh'), isFalse, reason: 'bekleme');
        a.elapse(const Duration(milliseconds: 1900));
        expect(c.myBubble, isNull);
        a.elapse(const Duration(milliseconds: 1200));
        expect(c.send('captain_laugh'), isTrue);
        c.dispose();
      });
    });

    test('destede olmayan ve bağlantı yokken gönderilmez; ret beklemeyi ayarlar', () {
      fakeAsync((a) {
        final c = kur(a);
        expect(c.send('captain_cry'), isFalse);
        bagli = false;
        expect(c.send('captain_clap'), isFalse);
        expect(c.rejection, 'offline');
        expect(c.coolingDown, isFalse);
        bagli = true;
        expect(c.send('captain_clap'), isTrue);
        olaylar.add(_olay(RealtimeEventType.emoteAck, ok: false, code: 'emote_cooldown', ms: 500));
        expect(c.myBubble, isNull);
        a.elapse(const Duration(milliseconds: 600));
        expect(c.coolingDown, isFalse);
        c.send('captain_clap');
        olaylar.add(_olay(RealtimeEventType.emoteAck, ok: false, code: 'match_not_active'));
        expect(c.rejection, 'match_not_active');
        expect(c.coolingDown, isFalse);
        c.dispose();
      });
    });

    test('kopma: menü kapanır; geri gelince ayarlar tazelenir ve düğme görünür', () {
      fakeAsync((a) {
        final baglanti = StreamController<bool>.broadcast(sync: true);
        final olay = StreamController<RealtimeEvent>.broadcast(sync: true);
        var cevrimdisi = true;
        var yukleme = 0;
        final c = MatchEmoteController(
          matchId: _mac,
          myUserId: 'ben',
          events: olay.stream,
          send: (m) => !cevrimdisi,
          load: () async {
            yukleme++;
            if (cevrimdisi) throw StateError('ag yok');
            return _genel();
          },
          visible: () => true,
          connection: baglanti.stream,
        );
        c.start();
        a.flushMicrotasks();
        expect(c.available, isFalse, reason: 'maç başında alınamadı');
        cevrimdisi = false;
        baglanti.add(true);
        a.flushMicrotasks();
        expect(c.available, isTrue);
        expect(yukleme, 2);
        c.toggleMenu();
        c.send('captain_clap');
        c.toggleMenu();
        baglanti.add(false);
        expect(c.menuOpen, isFalse);
        // Yanıtı kaybolan isteğin beklemesi kendiliğinden biter
        a.elapse(const Duration(seconds: 4));
        expect(c.coolingDown, isFalse);
        expect(c.myBubble, isNull, reason: 'onaysız emoji gösterilmez');
        baglanti.add(true);
        a.flushMicrotasks();
        expect(c.opponentBubble, isNull, reason: 'kopukken gelenler yeniden oynatılmaz');
        c.dispose();
        expect(a.pendingTimers, isEmpty);
        baglanti.add(true);
        expect(yukleme, 3, reason: 'kapanan denetleyici dinlemez');
      });
    });

    test('rakip: tek balon, sustur, başka maç ve bilinmeyen emoji yok sayılır', () {
      fakeAsync((a) {
        final c = kur(a);
        RealtimeEvent gelen(String e, {String match = _mac}) =>
            _olay(RealtimeEventType.emoteReceived, match: match, from: 'rakip', emote: e);
        olaylar.add(gelen('captain_clap', match: 'baska'));
        olaylar.add(gelen('captain_future'));
        expect(c.opponentBubble, isNull);
        olaylar.add(gelen('captain_clap'));
        final ilk = c.opponentBubble!;
        olaylar.add(gelen('captain_angry'));
        expect(c.opponentBubble!.slug, 'captain_angry', reason: 'rakibin destesinden bağımsız');
        expect(c.opponentBubble!.id, isNot(ilk.id));
        c.toggleMute();
        expect(c.opponentBubble, isNull);
        olaylar.add(gelen('captain_clap'));
        expect(c.opponentBubble, isNull);
        c.toggleMute();
        olaylar.add(gelen('captain_clap'));
        expect(c.opponentBubble, isNotNull);
        c.dispose();
        expect(a.pendingTimers, isEmpty, reason: 'zamanlayıcılar kapanır');
      });
    });
  });

  group('koleksiyon', () {
    test('paketlenmemiş emoji listelenmez; nadirlik süzgeci', () async {
      final c = EmoteCollectionController(_Api());
      await c.load();
      expect([...c.owned, ...c.locked].map((e) => e.slug), isNot(contains('captain_future')));
      c.filter('rare');
      expect(c.owned.single.slug, 'captain_cry');
      expect(c.locked.single.slug, 'captain_angry');
    });

    test('deste sınırı, son emoji çıkarılamaz, kaydetme sunucudan', () async {
      final api = _Api();
      final c = EmoteCollectionController(api);
      await c.load();
      expect(await c.add('captain_cry'), isFalse);
      expect(c.error, 'Deste dolu: önce bir emoji çıkar.');
      expect(await c.remove('captain_clap'), isTrue);
      expect(await c.remove('captain_laugh'), isFalse);
      expect(await c.add('captain_cry'), isTrue);
      expect(api.kaydedilen.last, ['captain_laugh', 'captain_cry']);
      api.hata = const AppException(type: AppErrorType.server, message: 'x', technicalDetail: 'emote_not_owned');
      expect(await c.remove('captain_cry'), isFalse);
      expect(c.error, 'Bu emojiye sahip değilsin.');
    });
  });

  group('görsel', () {
    Future<String> yol(WidgetTester t, Widget w, {bool azalt = false}) async {
      await t.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: azalt),
          child: Directionality(textDirection: TextDirection.ltr, child: Center(child: w)),
        ),
      );
      final p = t.widget<Image>(find.byType(Image)).image;
      return (p is ResizeImage ? p.imageProvider : p).toString();
    }

    testWidgets('animasyon istenince GIF, "hareketi azalt"ta duran önizleme', (t) async {
      const w = V21EmoteImage(slug: 'captain_clap', size: 80, animate: true);
      expect(await yol(t, w), contains('emotes/captain_clap.gif'));
      expect(await yol(t, w, azalt: true), contains('preview/captain_clap.png'));
      expect(
        await yol(t, const V21EmoteImage(slug: 'captain_clap', size: 80)),
        contains('preview/captain_clap.png'),
      );
    });

    testWidgets('paketlenmemiş kimlikte güvenli simge', (t) async {
      await t.pumpWidget(
        const MaterialApp(home: V21EmoteImage(slug: 'captain_future', size: 80, animate: true)),
      );
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.emoji_emotions_rounded), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
