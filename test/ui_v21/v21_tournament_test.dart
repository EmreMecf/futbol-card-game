import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/features/tournament/tactic_tournament.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_captain_strip.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_tournament_strip.dart';
import 'package:futbol_card/ui_v21/screens/tournament/v21_tournament_result_screen.dart';
import 'package:futbol_card/ui_v21/screens/tournament/v21_tournament_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:futbol_card/features/captain/captain_question.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import 'v21_test_support.dart';

// Sunucunun gerçek cevabının biçimi (105_tactic_tournament.sql)
Map<String, dynamic> _soru(int slot) => {
  'slot': slot, 'position': 'MID', 'energy': 3, 'am_lead': true,
  'hand': [{'tier': 'gold', 'power': 82}, {'tier': 'silver', 'power': 78}, {'tier': 'bronze', 'power': 66}],
  'opponent': {'tier': 'gold', 'power': 80, 'tactic': 'defensive_wall'},
  'costs': {'none': 0, 'high_press': 3, 'counter_attack': 2, 'defensive_wall': 2},
};

Map<String, dynamic> _durum({int yanit = 0, bool sonuc = false, bool kayit = true, String hafta = '2027-01-11'}) => {
  'open': true, 'week': hafta, 'server_time': '2027-01-13T12:00:00+03:00', 'ends_at': '2027-01-18T00:00:00+03:00',
  'total': 10, 'answered': yanit, 'has_result': sonuc, 'played_last': sonuc, 'recorded': kayit,
  if (yanit < 10) 'question': _soru(yanit + 1),
};

Map<String, dynamic> _hamle(int kart, String taktik, bool dogru) => {
  'card': kart, 'tactic': taktik, 'result': dogru ? 1 : -1, 'first': true, 'correct': dogru,
  'my_power': [82, 78, 66][kart], 'my_bonus': dogru ? 9 : 0, 'opp_power': 80, 'opp_bonus': dogru ? 0 : 6,
};

Map<String, dynamic> _sonuc({bool katildi = true, bool bos = false}) => {
  'week': '2027-01-04', 'total': 10, 'players': bos ? 0 : 4,
  'me': katildi && !bos ? {'place': 1, 'score': 800, 'answered': 9} : null,
  'top': bos ? [] : [
    {'id': 'a', 'username': 'cok_uzun_kullanici_adi_1', 'place': 1, 'score': 800, 'me': katildi},
    {'id': 'b', 'username': 'ikinci', 'place': 1, 'score': 800, 'me': false},
    {'id': 'c', 'username': 'ucuncu', 'place': 3, 'score': 500, 'me': false},
  ],
  'questions': bos ? [] : [
    for (var i = 1; i <= 10; i++)
      {
        ..._soru(i), 'theme': 'press_breaks_wall', 'best': _hamle(0, 'high_press', true),
        'mine': !katildi || i == 10 ? null : i == 9 ? _hamle(1, 'counter_attack', false) : _hamle(0, 'high_press', true),
      },
  ],
};

class _Api implements TournamentApi {
  Map<String, dynamic> durum = _durum();
  Map<String, dynamic> sonuc = _sonuc();
  AppException? hata;

  /// Soruyu başka cihaz önce yanıtlamış
  bool baskasi = false;
  final gonderilen = <(String, int, int, String)>[];

  @override
  Future<TournamentState> state() async => TournamentState.fromJson(durum);

  @override
  Future<TournamentState> start() async => hata != null && gonderilen.isEmpty ? throw hata! : TournamentState.fromJson(durum);

  @override
  Future<TournamentState> answer({required String week, required int slot, required int card, required MatchTactic tactic}) async {
    if (hata != null) throw hata!;
    gonderilen.add((week, slot, card, tactic.code));
    return TournamentState.fromJson(durum = _durum(yanit: slot, kayit: !baskasi));
  }

  @override
  Future<TournamentResult> result() async => hata != null ? throw hata! : TournamentResult.fromJson(sonuc);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _KapaliKaptan implements CaptainApi {
  bool acik = false;
  @override
  Future<CaptainState> state() async => acik ? CaptainState.fromJson({'open': true, 'day': '2027-01-13', 'played': 2, 'length': 7, 'first_correct': 1, 'answered': false, 'solved': false}) : const CaptainState();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _Api api;
  setUpAll(loadV21Fonts);
  setUp(() => api = _Api());
  tearDown(() => AppLanguageController.instance.value = AppLanguage.tr);

  Future<void> ac(WidgetTester t, {Size boyut = const Size(360, 640), double yazi = 1, String yol = AppRoutes.tournament, Widget? ana}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox.shrink());
    final r = GoRouter(initialLocation: ana == null ? yol : AppRoutes.home, routes: [
      GoRoute(path: AppRoutes.tournament, builder: (_, _) => V21TournamentScreen(debugApi: api)),
      GoRoute(path: AppRoutes.tournamentResult, builder: (_, _) => V21TournamentResultScreen(debugApi: api)),
      GoRoute(path: AppRoutes.home, builder: (_, _) => Scaffold(body: ana ?? const Text('ANA SAYFA'))),
    ]);
    await t.pumpWidget(MaterialApp.router(
      routerConfig: r,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), disableAnimations: true), child: w!),
    ));
    await t.pumpAndSettle();
  }

  // Yatay düzende ilk kaydırılabilir alan yan menüdür
  Future<Finder> bul(WidgetTester t, Finder hedef) async {
    final liste = find.byType(Scrollable).last;
    t.state<ScrollableState>(liste).position.jumpTo(0);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(hedef, 100, scrollable: liste, maxScrolls: 120);
    await t.ensureVisible(hedef);
    await t.pumpAndSettle();
    return hedef;
  }

  Future<void> dokun(WidgetTester t, String k) async {
    await t.tap(await bul(t, find.byKey(Key(k))), warnIfMissed: false);
    await t.pumpAndSettle();
  }

  testWidgets('yanıt kaydedilir, doğru olup olmadığı söylenmez, sıradaki soru başlar', (t) async {
    await ac(t);
    expect(find.text('SORU 1/10'), findsOneWidget);
    await dokun(t, 'turnuva-gonder'); // kart seçilmeden gönderilmez
    expect(api.gonderilen, isEmpty);
    await dokun(t, 'kaptan-kart-0');
    await dokun(t, 'kaptan-taktik-high_press');
    await dokun(t, 'turnuva-gonder');
    expect(api.gonderilen, [('2027-01-11', 1, 0, 'high_press')]);
    // Yeni soru sayfanın başından, seçimsiz açılır
    expect(find.text('SORU 2/10').hitTestable(), findsOneWidget);
    expect(find.text('Soru 1 kaydedildi.'), findsOneWidget);
    expect(find.textContaining(RegExp('DOĞRU|YANLIŞ|YETMEDİ')), findsNothing);
    await dokun(t, 'turnuva-gonder');
    expect(api.gonderilen, hasLength(1));
  });

  testWidgets('kopma: seçim korunur; yeniden açılınca kaldığı sorudan sürer', (t) async {
    api.durum = _durum(yanit: 6);
    await ac(t);
    expect(find.text('SORU 7/10'), findsOneWidget);
    await dokun(t, 'kaptan-kart-1');
    api.hata = AppException.network();
    await dokun(t, 'turnuva-gonder');
    expect(find.textContaining('Yanıt gönderilemedi'), findsOneWidget);
    api.hata = null;
    await dokun(t, 'turnuva-gonder');
    expect(api.gonderilen, [('2027-01-11', 7, 1, 'none')]);
    await ac(t);
    expect(find.text('SORU 8/10'), findsOneWidget);
  });

  testWidgets('başka cihazın ilk yanıtı geçerlidir', (t) async {
    api.baskasi = true;
    await ac(t);
    await dokun(t, 'kaptan-kart-0');
    await dokun(t, 'turnuva-gonder');
    expect(find.text('Soru 1 daha önce yanıtlanmış. İlk yanıtın geçerli.'), findsOneWidget);
  });

  testWidgets('hafta bu sırada bittiyse yeni haftanın durumu alınır', (t) async {
    api.durum = _durum(yanit: 6);
    await ac(t);
    await dokun(t, 'kaptan-kart-0');
    api.gonderilen.add(('', 0, 0, '')); // start() artık yanıt verir
    api.durum = _durum(hafta: '2027-01-18', sonuc: true);
    api.hata = const AppException(message: 'Bu haftanın turnuvası bitti.', type: AppErrorType.gameRule);
    await dokun(t, 'turnuva-gonder');
    expect(find.text('Bu haftanın turnuvası bitti.'), findsOneWidget);
    expect(find.text('SORU 1/10'), findsOneWidget);
  });

  testWidgets('on soru bitince puan yok, geçen haftanın sonucu açılır', (t) async {
    api.durum = _durum(yanit: 10, sonuc: true);
    await ac(t);
    expect(find.byKey(const Key('turnuva-bitti')), findsOneWidget);
    expect(find.byKey(const Key('turnuva-gonder')), findsNothing);
    await dokun(t, 'turnuva-sonuc');
    expect(find.text('1. SIRA'), findsOneWidget);
    expect(find.text('800 puan · 4 oyuncu katıldı'), findsOneWidget);
    expect(find.text('1.'), findsNWidgets(2)); // eşit puana eşit sıra
    expect(find.text('3.'), findsOneWidget);
    await bul(t, find.text('YANLIŞ · 0'));
    expect(find.text('Senin hamlen: Gümüş 78 + Kontra Atak'), findsOneWidget);
    await bul(t, find.text('YANIT YOK'));
  });

  testWidgets('açılış hatası, kapalı turnuva, katılmayan ve boş sonuç', (t) async {
    api.hata = AppException.network();
    await ac(t);
    expect(find.text('TEKRAR DENE'), findsOneWidget);
    api
      ..hata = null
      ..durum = {'open': false};
    await t.tap(find.text('TEKRAR DENE'));
    await t.pumpAndSettle();
    expect(find.text('TURNUVA KAPALI'), findsOneWidget);
    api.sonuc = _sonuc(katildi: false);
    await ac(t, yol: AppRoutes.tournamentResult);
    expect(find.text('Geçen hafta katılmadın.'), findsOneWidget);
    api.sonuc = _sonuc(bos: true);
    await ac(t, yol: AppRoutes.tournamentResult);
    expect(find.text('SONUÇ YOK'), findsOneWidget);
  });

  testWidgets('şerit: kapalıyken yer kaplamaz, açıkken turnuvayı açar', (t) async {
    api.durum = {'open': false};
    await ac(t, ana: V21TournamentStrip(scale: 1, gapBelow: true, debugApi: api));
    expect(t.getSize(find.byType(V21TournamentStrip)).height, 0);
    api.durum = _durum(yanit: 3);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('TAKTİK TURNUVASI · 3/10'), findsOneWidget);
    await t.tap(find.byKey(const Key('turnuva-ac')));
    await t.pumpAndSettle();
    expect(find.text('SORU 4/10'), findsOneWidget);
  });

  testWidgets('ana sayfada günlük soru varken turnuva şeridi görünmez', (t) async {
    final kaptan = _KapaliKaptan()..acik = true;
    Widget serit() => V21CaptainStrip(scale: 1, debugApi: kaptan, whenClosed: V21TournamentStrip(scale: 1, debugApi: api));
    await ac(t, ana: serit());
    expect(find.byKey(const Key('kaptan-ac')), findsOneWidget);
    expect(find.byKey(const Key('turnuva-ac')), findsNothing);
    kaptan.acik = false;
    await ac(t, ana: serit());
    expect(find.byKey(const Key('kaptan-ac')), findsNothing);
    expect(find.byKey(const Key('turnuva-ac')), findsOneWidget);
  });

  testWidgets('ekran okuyucu: sıralama satırı tek parça okunur', (t) async {
    final h = t.ensureSemantics();
    await ac(t, yol: AppRoutes.tournamentResult);
    await bul(t, find.text('ucuncu'));
    expect(t.getSemantics(find.text('ucuncu')).label, allOf(contains('3.'), contains('ucuncu'), contains('500 puan')));
    h.dispose();
  });

  for (final boyut in kV21AllSizes) {
    testWidgets('taşma yok, düğmeler yeterince büyük: $boyut', (t) async {
      for (final dil in AppLanguage.values) {
        AppLanguageController.instance.value = dil;
        api.durum = _durum(sonuc: true);
        await ac(t, boyut: boyut, yazi: 1.2);
        expect((await bul(t, find.byKey(const Key('turnuva-sonuc')))).hitTestable(), findsOneWidget);
        // Yatay telefonda bütün uygulama 0,78 ölçekle çizilir
        if (boyut.width >= 360 && boyut.height >= 500) {
          for (final b in find.byType(V21GameButton).evaluate()) {
            expect(b.size!.height, greaterThanOrEqualTo(40));
          }
        }
        await ac(t, boyut: boyut, yazi: 1.2, yol: AppRoutes.tournamentResult);
        await bul(t, find.text(dil == AppLanguage.tr ? 'YANIT YOK' : 'NO ANSWER'));
        expect(t.takeException(), isNull);
      }
    });
  }
}
