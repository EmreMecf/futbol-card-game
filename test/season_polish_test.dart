import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/ui_v21/screens/season/v21_season_art.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:material_ui/material_ui.dart';

/// Sezon yolu cilası: XP çubuğu boştan akıcı dolar; "hareketi azalt"ta
/// hemen yerinde; premium zemin bu durumda kare üretmez.
void main() {
  double dolu(WidgetTester t) =>
      t.widget<FractionallySizedBox>(find.byType(FractionallySizedBox).first).widthFactor!;

  Future<void> kur(WidgetTester t, Widget w, {bool azalt = false}) => t.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: azalt),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: SizedBox(width: 200, height: 60, child: w)),
      ),
    ),
  );

  testWidgets('XP çubuğu ilk gösterimde boştan dolar', (t) async {
    await kur(t, const V21ProgressBar(value: 0.6, animateFromZero: true));
    expect(dolu(t), 0);
    await t.pump(const Duration(milliseconds: 200));
    expect(dolu(t), inExclusiveRange(0.0, 0.6));
    await t.pumpAndSettle();
    expect(dolu(t), closeTo(0.6, 0.001));
  });

  testWidgets('varsayılan çubuk eskisi gibi hemen yerinde', (t) async {
    await kur(t, const V21ProgressBar(value: 0.6));
    expect(dolu(t), closeTo(0.6, 0.001));
  });

  testWidgets('hareketi azalt: animasyon yok', (t) async {
    await kur(t, const V21ProgressBar(value: 0.6, animateFromZero: true), azalt: true);
    await t.pump();
    expect(dolu(t), closeTo(0.6, 0.001));
    await kur(t, const V21PremiumPanel(scale: 1), azalt: true);
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
  });
}
