// Taktik kuralı gösterimi: istemcideki bonus tablosu sunucudaki
// `tactic_bonus()` SQL fonksiyonuyla (021_tactics.sql) aynı mı; arena
// düğmeleri, "?" kural penceresi ve çarpışma rozeti doğru sayıyı mı
// gösteriyor.
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/features/match/domain/clash_event.dart';
import 'package:futbol_card/ui_v21/screens/arena/v21_clash_scene.dart';
import 'package:futbol_card/ui_v21/screens/arena/v21_tactic_rules.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

const _p = MatchTactic.highPress;
const _k = MatchTactic.counterAttack;
const _d = MatchTactic.defensiveWall;
const _n = MatchTactic.none;

Widget _sar(Widget child) => MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(402, 874), disableAnimations: true),
        child: Scaffold(body: Center(child: SingleChildScrollView(child: child))),
      ),
    );

void main() {
  group('bonusAgainst = SQL tactic_bonus()', () {
    // (benim, rakip, turu ben mi açtım) -> beklenen bonus
    final tablo = <(MatchTactic, MatchTactic, bool, int)>[
      (_p, _n, true, 9), (_p, _d, false, 9), (_p, _p, true, 9), (_p, _k, false, 0),
      (_k, _n, true, 2), (_k, _k, false, 2), (_k, _p, true, 13), (_k, _d, false, 0),
      (_d, _n, false, 6), (_d, _n, true, 2), (_d, _k, false, 6), (_d, _k, true, 2),
      (_d, _d, false, 6), (_d, _p, false, 0), (_d, _p, true, 0),
      (_n, _p, true, 0), (_n, _n, false, 0),
    ];
    for (final (benim, rakip, lead, beklenen) in tablo) {
      test('${benim.code} vs ${rakip.code} lead=$lead -> $beklenen', () {
        expect(benim.bonusAgainst(rakip, iAmLead: lead), beklenen);
      });
    }

    test('döngü: Pres > Duvar > Kontra > Pres', () {
      for (final t in MatchTactic.playable) {
        expect(t.bonusAgainst(t.beatenBy!, iAmLead: false), lessThan(t.beatenBy!.bonusAgainst(t, iAmLead: false)),
            reason: '${t.code} kendisini kıran taktiğe karşı zayıf olmalı');
      }
    });
  });

  test('düğme alt satırları', () {
    expect(tacticSwingLine(_p), "KONTRA'ya karşı 0");
    expect(tacticSwingLine(_k), "PRES'e karşı +13");
    expect(tacticSwingLine(_d), "PRES'e karşı 0");
  });

  testWidgets('kural tablosu tüm taktikleri, bonusları ve maliyetleri gösterir', (t) async {
    await t.pumpWidget(_sar(SizedBox(
      width: 340,
      child: V21TacticRules(cost: (x) => x == _p ? 3 : 2, maxEnergy: 5),
    )));
    expect(find.text('PRES, DUVAR taktiğini kırar'), findsOneWidget);
    expect(find.text('DUVAR, KONTRA taktiğini kırar'), findsOneWidget);
    expect(find.text('KONTRA, PRES taktiğini kırar'), findsOneWidget);
    expect(find.text('Normalde +9'), findsOneWidget);
    expect(find.text('Normalde +2'), findsOneWidget);
    expect(find.text('Turu rakip açtıysa +6, sen açtıysan +2'), findsOneWidget);
    expect(find.text("DUVAR'a karşı 0"), findsOneWidget);
    expect(find.text('Enerji her tur +1 artar (en fazla 5).'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsNWidgets(2));
    expect(t.takeException(), isNull);
  });

  testWidgets('çarpışmada taktik rozeti sunucunun bonusunu gösterir', (t) async {
    MatchMove hamle({required bool mine, required MatchTactic tactic, required int bonus}) => MatchMove(
          roundNumber: 3,
          userId: mine ? 'ben' : 'rakip',
          isMine: mine,
          position: CardPosition.forward,
          tier: CardTier.gold,
          power: 80,
          tactic: tactic,
          tacticBonus: bonus,
          fullName: mine ? 'Benim Kart' : 'Rakip Kart',
        );
    final e = ClashEvent(
      roundNumber: 3,
      outcome: ClashOutcome.loss,
      position: CardPosition.forward,
      myMove: hamle(mine: true, tactic: _p, bonus: 0),
      opponentMove: hamle(mine: false, tactic: _k, bonus: 13),
    );
    await t.pumpWidget(_sar(SizedBox(width: 402, height: 700, child: V21ClashScene(event: e, onFinished: () {}))));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('carpisma-taktik')), findsNWidgets(2));
    expect(find.text('PRES 0'), findsOneWidget);
    expect(find.text('KONTRA +13'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
  });
}
