import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:futbol_card/features/onboarding/academy_lesson.dart';
import 'package:futbol_card/features/onboarding/academy_progress.dart';
import 'package:futbol_card/ui_v21/screens/tutorial/v21_academy_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'v21_test_support.dart';

class _Depo implements TokenStorage {
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Oturum extends SessionManager {
  _Oturum() : super(_Depo());
  @override
  String? get userId => 'u';
}

const _p = AcademyProgress.prefix;

/// V2 kısa akademi. Sunucu yok: sürüm cihazdaki kayıttan okunur.
void main() {
  setUpAll(loadV21Fonts);
  setUp(() => getIt.registerSingleton<SessionManager>(_Oturum()));
  tearDown(() async {
    AppLanguageController.instance.value = AppLanguage.tr;
    await getIt.reset();
  });

  Future<GoRouter> ac(WidgetTester t, {int? adim = 0, bool kisa = true, bool tekrar = false, bool serbest = false,
      String? cikis, Size boyut = const Size(390, 844), double yazi = 1}) async {
    SharedPreferences.setMockInitialValues({
      '${_p}u': ?adim, '${_p}short_u': kisa, '${_p}free_u': serbest, '${_p}exit_u': ?cikis,
    });
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    Widget sayfa(String ad) => Scaffold(body: Text(ad));
    final r = GoRouter(initialLocation: AppRoutes.academy, routes: [
      GoRoute(path: AppRoutes.academy, builder: (_, _) => V21AcademyScreen(replay: tekrar)),
      GoRoute(path: AppRoutes.matchmaking, builder: (_, _) => sayfa('ESLESME')),
      GoRoute(path: AppRoutes.home, builder: (_, _) => sayfa('ANA SAYFA')),
    ]);
    await t.pumpWidget(MaterialApp.router(
      routerConfig: r,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), disableAnimations: true), child: w!),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    return r;
  }

  Finder kart(AcademyCard c) =>
      find.byWidgetPredicate((w) => w is V21PlayerCard && w.name == c.name.tr && w.onTap != null);
  Future<void> bas(WidgetTester t, Finder f, {bool kaydir = true}) async {
    if (kaydir) await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> dersiGec(WidgetTester t, int i) async {
    final d = AcademyLesson.lessons[i];
    if (d.choosePosition) await bas(t, find.widgetWithText(ChoiceChip, d.position.label));
    await bas(t, kart(d.hand.firstWhere((c) => d.succeeds(c, d.expectedTactic))));
    if (!d.expectedTactic.isNone) await bas(t, find.byKey(ValueKey('academy-${d.expectedTactic.code}')));
    await bas(t, find.text('KARTI OYNA'), kaydir: false);
    expect(find.text('TAMAMLANDI'), findsOneWidget);
    await bas(t, find.text('SONRAKİ'), kaydir: false);
  }

  Future<List<String>> olaylar() async =>
      [for (final s in (await SharedPreferences.getInstance()).getStringList('${_p}outbox_u') ?? <String>[]) s.substring(37)];
  Future<Object?> kayit(String ad) async => (await SharedPreferences.getInstance()).get('$_p$ad');

  for (final (boyut, yazi) in [
    (const Size(360, 640), 1.0), (const Size(390, 844), 1.0), (const Size(430, 900), 1.0),
    (const Size(360, 640), 1.5), (const Size(320, 568), 1.3),
  ]) {
    for (final dil in AppLanguage.values) {
      testWidgets('${boyut.width.toInt()}x${boyut.height.toInt()} yazı $yazi ${dil.name}: KARTI OYNA kaydırmadan basılır, kartı örtmez', (t) async {
        AppLanguageController.instance.value = dil;
        await ac(t, boyut: boyut, yazi: yazi);
        await bas(t, find.text('BAŞLAYALIM'.tr));
        await bas(t, find.widgetWithText(ChoiceChip, CardPosition.defender.label));
        final d = AcademyLesson.lessons.first;
        await bas(t, kart(d.hand.first));

        final dugme = find.text('KARTI OYNA'.tr);
        final ekran = Offset.zero & boyut;
        expect(ekran.contains(t.getRect(dugme).topLeft) && ekran.contains(t.getRect(dugme).bottomRight), isTrue);
        expect(dugme.hitTestable(), findsOneWidget);
        final cubuk = t.getRect(find.byKey(const Key('academy-action-bar')));
        final liste = t.getRect(find.byType(ListView));
        expect(liste.bottom, lessThanOrEqualTo(cubuk.top));
        expect(cubuk.height, lessThan(boyut.height * .3));

        // Mevki seçiminden sonra kaydırma yapmadan basılır ve sonuç görünür
        await bas(t, dugme, kaydir: false);
        final sonuc = t.getRect(find.text('TUR SONUCU'.tr));
        expect(sonuc.top >= liste.top && sonuc.bottom <= liste.bottom, isTrue, reason: '$sonuc $liste');
        final neden = t.getRect(find.text('Doğru hamle! Sonraki tur enerjin: {n}/5.'.trArgs({'n': 3})));
        expect(neden.bottom, lessThanOrEqualTo(liste.bottom));
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('ilk derste yalnız Taktik Yok seçilir', (t) async {
    await ac(t);
    await bas(t, find.text('BAŞLAYALIM'));
    expect(find.text('Taktik seçmeden turu kazan'), findsOneWidget);
    await bas(t, find.widgetWithText(ChoiceChip, CardPosition.defender.label));
    for (final x in MatchTactic.values) {
      final c = t.widget<ChoiceChip>(find.byKey(ValueKey('academy-${x.code}')));
      expect(c.selected, x.isNone);
      expect(c.onSelected != null, x.isNone, reason: x.code);
    }
  });

  testWidgets('kaybedilen tur kırmızı; tekrar deneyince sonuç temizlenir', (t) async {
    await ac(t, adim: 2);
    final d = AcademyLesson.lessons[2];
    await bas(t, kart(d.hand.last));
    await bas(t, find.text('KARTI OYNA'), kaydir: false);
    expect(t.widget<Text>(find.text('TURU KAYBETTİN')).style!.color, V21Colors.danger);
    expect(find.text('BİR DAHA DENE'), findsOneWidget);
    await bas(t, find.text('TEKRAR DENE'), kaydir: false);
    expect(find.text('TUR SONUCU'), findsNothing);
  });

  testWidgets('tur kazanıldı ama hedef tutmadı: yeşil tur, tekrar istenen ders', (t) async {
    await ac(t, adim: 7); // 8. alıştırma: beraberlik beklenir; Pres turu kazandırır
    final d = AcademyLesson.lessons[7];
    final taktik = MatchTactic.values.firstWhere((x) =>
        AcademyLesson.cost(x) <= AcademyLesson.energyAt(7) && d.resolve(d.hand.first, x) == CardDuelResult.win);
    await bas(t, kart(d.hand.first));
    await bas(t, find.byKey(ValueKey('academy-${taktik.code}')));
    await bas(t, find.text('KARTI OYNA'), kaydir: false);
    expect(t.widget<Text>(find.text('TURU KAZANDIN')).style!.color, V21Colors.successText);
    expect(find.text('BİR DAHA DENE'), findsOneWidget);
    expect(find.text('TAMAMLANDI'), findsNothing);
  });

  testWidgets('dört ders + serbest hamle; bota geçiş adımı ve nedeni saklar', (t) async {
    final r = await ac(t);
    await bas(t, find.text('BAŞLAYALIM'));
    for (var i = 0; i < 4; i++) {
      await dersiGec(t, i);
    }
    expect(find.text('SERBEST HAMLE'), findsOneWidget);
    // Kaybedilen hamle de eğitimi tamamlar
    await bas(t, kart(AcademyLesson.freeMove.hand.last));
    await bas(t, find.text('KARTI OYNA'), kaydir: false);
    expect(find.text('TURU KAYBETTİN'), findsOneWidget);
    expect(find.text('TAMAMLANDI'), findsOneWidget);
    expect(find.text('DERSLERE DEVAM ET').hitTestable(), findsOneWidget);
    await bas(t, find.text('BOTLA DENE'), kaydir: false);
    await t.pumpAndSettle();
    expect(r.state.uri.toString(), '${AppRoutes.matchmaking}?academy=1');
    expect(await olaylar(), ['free_move|4|0', 'core_completed|4|0', 'bot_match|4|1']);
    expect((await kayit('u'), await kayit('exit_u')), (4, 'bot_match'));
    expect(await AcademyProgress.pending('u'), isFalse);
  });

  testWidgets('derslere devam: 5. ders açılır, yeniden açılışta da 5. ders', (t) async {
    await ac(t, adim: 4, serbest: true);
    await bas(t, kart(AcademyLesson.freeMove.hand.first));
    await bas(t, find.text('KARTI OYNA'), kaydir: false);
    await bas(t, find.text('DERSLERE DEVAM ET'), kaydir: false);
    expect(find.text('ALIŞTIRMA 5/9'), findsOneWidget);
    expect(await kayit('free_u'), isFalse);
    await dersiGec(t, 4);
    expect(find.text('ALIŞTIRMA 6/9'), findsOneWidget);
    expect(await kayit('u'), 5);
  });

  testWidgets('eski sürümde 5. derste kalan oyuncu 5. dersten sürer', (t) async {
    await ac(t, adim: 4);
    expect(find.text('ALIŞTIRMA 5/9'), findsOneWidget);
  });

  testWidgets('atlama nedeni ve kaldığı ders korunur', (t) async {
    await ac(t, adim: 2);
    await bas(t, find.text('ATLA'));
    await bas(t, find.text('ATLA').last);
    await t.pumpAndSettle();
    expect(find.text('ANA SAYFA'), findsOneWidget);
    expect(await olaylar(), ['skipped|2|1']);
    expect(await kayit('u'), 2);
  });

  testWidgets('arka plana alma ara vermedir; adım başına bir kez', (t) async {
    await ac(t, adim: 1);
    for (var i = 0; i < 2; i++) {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
        AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
    }
    await t.pump();
    expect(await olaylar(), ['paused|1|0']);
    expect(await AcademyProgress.pending('u'), isTrue);
  });

  testWidgets('Ayarlar: 9 alıştırma ve 8 rehber açılır; tekrar ilerlemeyi değiştirmez', (t) async {
    await ac(t, adim: 5, tekrar: true, cikis: 'bot_match');
    for (var i = 0; i < 17; i++) {
      expect(find.byKey(ValueKey('academy-entry-$i'), skipOffstage: false), findsOneWidget);
    }
    await bas(t, find.byKey(const ValueKey('academy-entry-1')));
    await dersiGec(t, 1);
    expect((await kayit('u'), await kayit('exit_u')), (5, 'bot_match'));
    expect(await olaylar(), ['replayed|1|0']);
  });

  testWidgets('Ayarlar: kaldığın yerden devam ilerlemeyi kaydeder', (t) async {
    await ac(t, adim: 5, tekrar: true, cikis: 'bot_match');
    await bas(t, find.text('KALDIĞIN YERDEN DEVAM ET'));
    expect(find.text('ALIŞTIRMA 6/9'), findsOneWidget);
    await dersiGec(t, 5);
    expect((await kayit('u'), await kayit('exit_u')), (6, 'bot_match'));
  });

  testWidgets('anahtar kapalı: 1.0.1 akademisi, sabit çubuk yok, taktik serbest', (t) async {
    await ac(t, kisa: false);
    await bas(t, find.text('BAŞLAYALIM'));
    expect(find.text('ALIŞTIRMA 1/9'), findsOneWidget);
    expect(find.byKey(const Key('academy-action-bar')), findsNothing);
    await bas(t, find.widgetWithText(ChoiceChip, CardPosition.defender.label));
    expect(t.widget<ChoiceChip>(find.byKey(const ValueKey('academy-counter_attack'))).onSelected, isNotNull);
    await bas(t, find.text('ATLA'));
    await bas(t, find.text('ATLA').last);
    await t.pumpAndSettle();
    expect(await olaylar(), ['skipped|0|1']);
    expect(await kayit('u'), -1);
  });
}
