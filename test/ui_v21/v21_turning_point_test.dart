import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/features/match/turning_point.dart';
import 'package:futbol_card/ui_v21/screens/rewards/v21_turning_point.dart';
import 'package:material_ui/material_ui.dart';

/// Sunucunun gerçek cevabının biçimi (097_turning_point.sql)
Map<String, dynamic> _json({
  int result = -1,
  bool canWin = true,
  String myTier = 'gold',
  String oppTier = 'gold',
  int myPower = 80,
  String tactic = 'none',
}) => {
  'round': 6,
  'at_stake': 4,
  'result': result,
  'am_lead': false,
  'position': 'MID',
  'energy': 2,
  'can_win': canWin,
  'mine': {'card': 'k1', 'tactic': tactic, 'bonus': 0, 'total': myPower},
  'opponent': {'name': 'Rakip Oyuncu', 'slug': 'r', 'tier': oppTier, 'power': 84, 'tactic': 'counter_attack', 'bonus': 2, 'total': 86},
  'cards': [
    {'id': 'k1', 'name': 'Ali Kart', 'slug': 'a', 'tier': myTier, 'power': myPower},
    {'id': 'k2', 'name': 'Veli Kart', 'slug': 'b', 'tier': 'silver', 'power': 79},
  ],
  'options': [
    {'card': 'k1', 'tactic': 'none', 'my_total': 80, 'opponent_total': 86, 'result': -1},
    {'card': 'k1', 'tactic': 'defensive_wall', 'my_total': 86, 'opponent_total': 84, 'result': 1},
    {'card': 'k2', 'tactic': 'none', 'my_total': 79, 'opponent_total': 86, 'result': -1},
    {'card': 'k2', 'tactic': 'defensive_wall', 'my_total': 84, 'opponent_total': 84, 'result': 0},
  ],
};

void main() {
  tearDown(() => AppLanguageController.instance.value = AppLanguage.tr);

  Future<void> pump(WidgetTester t, {Map<String, dynamic>? json, double text = 1, Size size = const Size(360, 640)}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: V21TurningPointPanel(matchId: 'm', preview: TurningPoint.fromJson(json ?? _json())),
            ),
          ),
        ),
      ),
    );
  }

  test('iki cümle her sonuçta gerçek nedeni söyler', () {
    (String, String) a(Map<String, dynamic> j) => TurningPoint.fromJson(j).explanation;
    expect(a(_json()), ('6. turda masadaki 4 kartı rakibin aldı.', 'Elindeki başka bir hamle bu turu kazandırırdı.'));
    expect(a(_json(canWin: false)).$2, 'Elindeki hiçbir hamle bu turu kazandırmazdı.');
    expect(a(_json(result: 0)).$1, '6. tur berabere bitti; 4 kart masada kaldı.');
    expect(a(_json(result: 1, myPower: 90)).$2, 'Kartın rakibin kartından daha güçlüydü.');
    expect(a(_json(result: 1, tactic: 'high_press')).$2, 'Farkı Yüksek Pres taktiğin yarattı.');
    expect(a(_json(result: 1, myTier: 'legend', tactic: 'high_press')).$2, 'Efsane kartın güce bakılmadan kazandı.');
  });

  testWidgets('kapalı başlar; hamle değişince sunucunun hesabı görünür', (t) async {
    await pump(t);
    expect(find.byKey(const Key('kirilma-sonuc')), findsNothing);
    await t.tap(find.byKey(const Key('kirilma-dene')));
    await t.pumpAndSettle();
    expect(find.text('Oynadığın hamle: 80 - 86'), findsOneWidget);
    await t.tap(find.byKey(const Key('kirilma-taktik-defensive_wall')));
    await t.pump();
    expect(find.text('Bu hamle turu kazanırdı: 86 - 84'), findsOneWidget);
    await t.tap(find.byKey(const Key('kirilma-kart-k2')));
    await t.pump();
    expect(find.text('Bu hamle berabere biterdi: 84 - 84'), findsOneWidget);
  });

  testWidgets('enerjisi yetmeyen taktik seçilemez ve nedenini söyler', (t) async {
    final h = t.ensureSemantics();
    await pump(t);
    await t.tap(find.byKey(const Key('kirilma-dene')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('kirilma-taktik-high_press')), warnIfMissed: false);
    await t.pump();
    expect(find.text('Oynadığın hamle: 80 - 86'), findsOneWidget);
    final n = t.getSemantics(find.byKey(const Key('kirilma-taktik-high_press')));
    expect(n.label, 'Yüksek Pres, Enerjin yetmiyordu');
    expect(n.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    expect(t.getSemantics(find.byKey(const Key('kirilma-kart-k2'))).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    h.dispose();
  });

  testWidgets('küçük ekran, 2x yazı ve İngilizcede taşmaz', (t) async {
    AppLanguageController.instance.value = AppLanguage.en;
    await pump(t, text: 2, size: const Size(320, 568));
    await t.ensureVisible(find.byKey(const Key('kirilma-dene')));
    await t.tap(find.byKey(const Key('kirilma-dene')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('TURNING POINT'), findsOneWidget);
    expect(find.text('The move you played: 80 - 86'), findsOneWidget);
  });

  testWidgets('sunucu cevap vermezse panel çizilmez', (t) async {
    await t.pumpWidget(const MaterialApp(home: V21TurningPointPanel(matchId: 'm')));
    await t.pumpAndSettle();
    expect(find.text('KIRILMA ANI'), findsNothing);
  });
}
