import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/features/captain/captain_question.dart';
import 'package:futbol_card/ui_v21/screens/captain/v21_captain_screen.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_captain_strip.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import 'v21_test_support.dart';

/// Sunucunun gerçek cevabının biçimi (098_captain_question.sql, soru 0)
Map<String, dynamic> _durum({String gun = '2026-12-23', int oynanan = 2, bool yanit = false, bool cozuldu = false, bool? ilk, Map<String, dynamic>? cevap, bool soru = true}) => {
  'open': true, 'day': gun, 'played': oynanan, 'length': 7, 'first_correct': 1,
  'answered': yanit, 'solved': cozuldu, 'first_was_correct': ilk,
  if (soru) 'question': {
    'theme': 'press_breaks_wall', 'position': 'MID', 'energy': 3, 'am_lead': true,
    'hand': [{'tier': 'gold', 'power': 82}, {'tier': 'silver', 'power': 78}],
    'opponent': {'tier': 'gold', 'power': 80, 'tactic': 'defensive_wall'},
    'costs': {'none': 0, 'high_press': 3, 'counter_attack': 2, 'defensive_wall': 2},
  },
  'answer': ?cevap,
};

class _Api implements CaptainApi {
  Map<String, dynamic> baslangic = _durum();
  bool kopuk = false;
  String bugun = '2026-12-23';
  int baslama = 0;
  final gonderilen = <(String, int, String, bool)>[];

  @override
  Future<CaptainState> state() async => CaptainState.fromJson(baslangic);

  @override
  Future<CaptainState> start() async {
    baslama++;
    if (kopuk) throw AppException.network();
    return CaptainState.fromJson(baslangic);
  }

  @override
  Future<CaptainState> answer({required String day, required int card, required MatchTactic tactic, required bool hint}) async {
    if (kopuk) throw AppException.network();
    gonderilen.add((day, card, tactic.code, hint));
    final dogru = tactic == MatchTactic.highPress;
    final guc = [82, 78][card];
    return CaptainState.fromJson(_durum(
      gun: bugun, oynanan: 3, yanit: bugun == day, cozuldu: dogru && bugun == day, soru: false,
      cevap: {
        'card': card, 'tactic': tactic.code, 'correct': dogru, 'first': gonderilen.length == 1, 'result': dogru ? 1 : -1,
        'my_power': guc, 'my_bonus': tactic.bonusAgainst(MatchTactic.defensiveWall, iAmLead: true),
        'opp_power': 80, 'opp_bonus': MatchTactic.defensiveWall.bonusAgainst(tactic, iAmLead: false),
      },
    ));
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _Api api;
  setUpAll(loadV21Fonts);
  setUp(() => api = _Api());
  tearDown(() => AppLanguageController.instance.value = AppLanguage.tr);

  Future<void> ac(WidgetTester t, {Size boyut = const Size(360, 640), double yazi = 1, Widget? ana}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    final r = GoRouter(initialLocation: ana == null ? AppRoutes.captainQuestion : AppRoutes.home, routes: [
      GoRoute(path: AppRoutes.captainQuestion, builder: (_, _) => V21CaptainScreen(debugApi: api)),
      GoRoute(path: AppRoutes.home, builder: (_, _) => Scaffold(body: ana ?? const Text('ANA SAYFA'))),
    ]);
    await t.pumpWidget(MaterialApp.router(
      routerConfig: r,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), disableAnimations: true), child: w!),
    ));
    await t.pumpAndSettle();
  }

  // Liste tembel kurulur: önce başa dön, sonra aranana kadar kaydır
  Future<void> dokun(WidgetTester t, String k) async {
    final hedef = find.byKey(Key(k));
    final liste = find.byType(Scrollable);
    if (liste.evaluate().isNotEmpty) {
      t.state<ScrollableState>(liste.first).position.jumpTo(0);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(hedef, 120, scrollable: liste.first);
      await t.ensureVisible(hedef);
      await t.pumpAndSettle();
    }
    await t.tap(hedef, warnIfMissed: false);
    await t.pumpAndSettle();
  }

  testWidgets('yanlış hamle nedenini söyler, ücretsiz tekrar doğruya götürür', (t) async {
    await ac(t);
    expect(find.text('SORU 3/7'), findsOneWidget);
    await dokun(t, 'kaptan-oyna'); // kart seçilmeden gönderilmez
    expect(api.gonderilen, isEmpty);
    await dokun(t, 'kaptan-kart-0');
    await dokun(t, 'kaptan-taktik-counter_attack');
    await dokun(t, 'kaptan-oyna');
    expect(find.text('BU HAMLE YETMEDİ'), findsOneWidget);
    expect(find.text('Sen 82 + 0 = 82. Rakip 80 + 6 = 86.'), findsOneWidget);
    expect(find.text('Rakibin Savunma Duvarı taktiği, Kontra Atak bonusunu sildi.'), findsOneWidget);
    // Yanlışta çözüm söylenmez
    expect(find.textContaining('duvarı kırar'), findsNothing);
    await dokun(t, 'kaptan-tekrar');
    await dokun(t, 'kaptan-kart-1');
    await dokun(t, 'kaptan-taktik-high_press');
    await dokun(t, 'kaptan-oyna');
    expect(find.text('DOĞRU HAMLE!'), findsOneWidget);
    expect(find.text('Yüksek Pres duvarı kırar: rakibin bonusu silinir, sen +9 alırsın.'), findsOneWidget);
    expect(find.text('Bugün çözdün. Yarın yeni soru var.'), findsOneWidget);
    expect(api.gonderilen, [('2026-12-23', 0, 'counter_attack', false), ('2026-12-23', 1, 'high_press', false)]);
  });

  testWidgets('ipucu istenince görünür ve yanıtla bildirilir', (t) async {
    await ac(t);
    expect(find.byKey(const Key('kaptan-ipucu-metni')), findsNothing);
    await dokun(t, 'kaptan-ipucu');
    expect(find.text('Rakibin bonusunu silen taktiği düşün.'), findsOneWidget);
    await dokun(t, 'kaptan-kart-0');
    await dokun(t, 'kaptan-oyna');
    expect(api.gonderilen.single, ('2026-12-23', 0, 'none', true));
  });

  testWidgets('gece yarısı: yanıt başladığı günle gider, sonra yeni soru açılır', (t) async {
    await ac(t);
    api.bugun = '2026-12-24';
    await dokun(t, 'kaptan-kart-0');
    await dokun(t, 'kaptan-taktik-high_press');
    await dokun(t, 'kaptan-oyna');
    expect(api.gonderilen.single.$1, '2026-12-23');
    expect(find.text('Bugün çözdün. Yarın yeni soru var.'), findsNothing);
    api.baslangic = _durum(gun: '2026-12-24', oynanan: 3);
    await t.ensureVisible(find.text('BUGÜNÜN SORUSU'));
    await t.tap(find.text('BUGÜNÜN SORUSU'));
    await t.pumpAndSettle();
    expect(find.text('SORU 4/7'), findsOneWidget);
    expect(find.byKey(const Key('kaptan-oyna')), findsOneWidget);
  });

  testWidgets('bağlantı koparsa seçim korunur ve yeniden gönderilir', (t) async {
    await ac(t);
    await dokun(t, 'kaptan-kart-0');
    await dokun(t, 'kaptan-taktik-high_press');
    api.kopuk = true;
    await dokun(t, 'kaptan-oyna');
    expect(find.textContaining('Yanıt gönderilemedi'), findsOneWidget);
    api.kopuk = false;
    await dokun(t, 'kaptan-oyna');
    expect(api.gonderilen.single, ('2026-12-23', 0, 'high_press', false));
    expect(find.text('DOĞRU HAMLE!'), findsOneWidget);
  });

  testWidgets('açılışta hata, kapalı soru ve yanıtlanmış soru', (t) async {
    api.kopuk = true;
    await ac(t);
    expect(find.text('TEKRAR DENE'), findsOneWidget);
    api
      ..kopuk = false
      ..baslangic = {'open': false};
    await t.tap(find.text('TEKRAR DENE'));
    await t.pumpAndSettle();
    expect(find.text('BUGÜN SORU YOK'), findsOneWidget);
    api.baslangic = _durum(oynanan: 3, yanit: true, ilk: false);
    await t.pumpWidget(const SizedBox.shrink());
    await ac(t);
    expect(find.text('SORU 3/7'), findsOneWidget);
    expect(find.text('İlk yanıtın yanlıştı. Dilediğin kadar yeniden deneyebilirsin.'), findsOneWidget);
  });

  testWidgets('ekran okuyucu: seçili kart/taktik ve yetmeyen enerji', (t) async {
    final h = t.ensureSemantics();
    api.baslangic = _durum()..['question']['energy'] = 2;
    await ac(t);
    await dokun(t, 'kaptan-taktik-high_press');
    expect(t.getSemantics(find.byKey(const Key('kaptan-taktik-high_press'))).label, 'Yüksek Pres, Enerjin yetmiyor');
    expect(t.getSemantics(find.byKey(const Key('kaptan-taktik-none'))).flagsCollection.isSelected, Tristate.isTrue);
    await dokun(t, 'kaptan-taktik-defensive_wall');
    expect(t.getSemantics(find.byKey(const Key('kaptan-taktik-defensive_wall'))).flagsCollection.isSelected, Tristate.isTrue);
    h.dispose();
  });

  for (final dil in AppLanguage.values) {
    for (final (boyut, yazi) in const [(Size(320, 568), 1.0), (Size(320, 568), 1.2), (Size(430, 932), 1.3), (Size(1280, 800), 1.0)]) {
      testWidgets('taşma yok ${dil.name} ${boyut.width.toInt()} yazı $yazi', (t) async {
        AppLanguageController.instance.value = dil;
        await ac(t, boyut: boyut, yazi: yazi);
        await dokun(t, 'kaptan-ipucu');
        await dokun(t, 'kaptan-kart-0');
        await dokun(t, 'kaptan-taktik-counter_attack');
        await dokun(t, 'kaptan-oyna');
        await dokun(t, 'kaptan-tekrar');
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('şerit: kapalıyken yok; açıkken soruya götürür, dönünce yenilenir', (t) async {
    api.baslangic = {'open': false};
    await ac(t, ana: V21CaptainStrip(scale: 1, debugApi: api));
    expect(t.getSize(find.byType(V21CaptainStrip)).height, 0);
    api.baslangic = _durum();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('KAPTANIN HAMLESİ · 2/7'), findsOneWidget);
    await dokun(t, 'kaptan-ac');
    expect(find.byType(V21CaptainScreen), findsOneWidget);
    api.baslangic = _durum(oynanan: 3, yanit: true, cozuldu: true, ilk: true);
    t.state<NavigatorState>(find.byType(Navigator).last).pop();
    await t.pumpAndSettle();
    expect(find.text('Bugün çözdün. Yarın yeni soru var.'), findsOneWidget);
    expect(find.byKey(const Key('kaptan-ac')), findsNothing);
  });

  test('her konunun ipucu ve dersi iki dilde var', () {
    for (final dil in AppLanguage.values) {
      AppLanguageController.instance.value = dil;
      for (final k in ['press_breaks_wall', 'counter_catches_press', 'wall_stops_counter', 'legend_beats_power', 'wall_when_defending', 'press_raw_power', 'save_the_draw', 'legend_duel']) {
        final q = CaptainState.fromJson(_durum()..['question']['theme'] = k).question!;
        expect(q.hint, isNotNull, reason: k);
        expect(q.lesson, isNotNull, reason: k);
      }
      expect(CaptainState.fromJson(_durum()..['question']['theme'] = 'yeni').question!.hint, isNull);
    }
  });
}
