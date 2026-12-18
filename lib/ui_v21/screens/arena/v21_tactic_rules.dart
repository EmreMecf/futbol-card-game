import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/l10n/app_language.dart';
import '../../ui_v21.dart';

/// TAKTİK GÖRÜNÜMÜ VE KURAL AÇIKLAMASI
///
/// Arena düğmeleri, çarpışma sahnesi ve kural penceresi aynı adı, simgeyi
/// ve rengi buradan alır. Bonus sayıları [MatchTactic.bonusAgainst]
/// (sunucu kuralının aynası) ile hesaplanır; burada sabit sayı yazılmaz.

/// Taktiğin kısa adı, simgesi ve renk geçişi
(String, IconData, List<Color>) tacticLook(MatchTactic t) => switch (t) {
      MatchTactic.highPress => (
          'PRES'.tr,
          Icons.keyboard_double_arrow_up_rounded,
          const [Color(0xFFFF6B83), Color(0xFFC21E45)],
        ),
      MatchTactic.counterAttack => (
          'KONTRA'.tr,
          Icons.fast_forward_rounded,
          const [Color(0xFFFFD84D), Color(0xFFE89A1A)],
        ),
      MatchTactic.defensiveWall => ('DUVAR'.tr, Icons.grid_view_rounded, const [Color(0xFF6FE4FF), Color(0xFF1F7EEB)]),
      MatchTactic.none => ('', Icons.block, const [Colors.grey, Colors.grey]),
    };

/// Bonus metni: +9 / 0
String tacticBonusText(int bonus) => bonus > 0 ? '+$bonus' : '0';

/// "Rakip X oynarsa" satırı: Pres -> "KONTRA'ya karşı 0",
/// Kontra -> "PRES'e karşı +13", Duvar -> "PRES'e karşı 0".
String tacticSwingLine(MatchTactic t) => tacticSwingLineAgainst(t, t.swingTactic);

/// [t] taktiğinin rakibin [rakip] taktiğine karşı bonus satırı.
/// (Buradaki eşleşmelerin hiçbiri turu kimin açtığına bağlı değil.)
String tacticSwingLineAgainst(MatchTactic t, MatchTactic rakip) {
  final b = tacticBonusText(t.bonusAgainst(rakip, iAmLead: false));
  return switch (rakip) {
    MatchTactic.counterAttack => 'KONTRA\'ya karşı {b}'.trArgs({'b': b}),
    MatchTactic.highPress => 'PRES\'e karşı {b}'.trArgs({'b': b}),
    MatchTactic.defensiveWall => 'DUVAR\'a karşı {b}'.trArgs({'b': b}),
    MatchTactic.none => '',
  };
}

/// Maç içi "?" düğmesinin açtığı kural penceresi
Future<void> showTacticRules(BuildContext context, {required int Function(MatchTactic) cost, required int maxEnergy}) {
  return V21GameDialog.show<void>(
    context,
    subtitle: 'TAKTİK'.tr,
    title: 'NASIL ÇALIŞIR?'.tr,
    message: 'Taktik, kartının gücüne bonus ekler. Rakibin taktiği gizlidir; kartlar açılınca görürsün.'.tr,
    content: V21TacticRules(cost: cost, maxEnergy: maxEnergy),
    actions: [V21DialogAction('ANLADIM'.tr)],
  );
}

/// Kural tablosu: döngü şeridi + her taktik için maliyet ve bonuslar
class V21TacticRules extends StatelessWidget {
  final int Function(MatchTactic) cost;
  final int maxEnergy;
  const V21TacticRules({super.key, required this.cost, required this.maxEnergy});

  @override
  Widget build(BuildContext context) {
    String ad(MatchTactic t) => tacticLook(t).$1;
    final s = V21Type.label(12.5, weight: FontWeight.w700, color: const Color(0xFFD9CAFB), height: 1.35);
    return Column(
      key: const Key('taktik-kurallari-tablo'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Döngü: Pres > Duvar > Kontra > Pres
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(color: const Color(0x66120933), borderRadius: BorderRadius.circular(12)),
          child: Column(
            children: [
              for (final t in MatchTactic.playable)
                Text(
                  '{a}, {b} taktiğini kırar'.trArgs({'a': ad(t), 'b': ad(t.beats!)}),
                  textAlign: TextAlign.center,
                  style: V21Type.label(13, weight: FontWeight.w900, color: Colors.white),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final t in MatchTactic.playable) ...[
          _Row(
            tactic: t,
            cost: cost(t),
            lines: [
              if (t == MatchTactic.defensiveWall)
                'Turu rakip açtıysa {a}, sen açtıysan {b}'.trArgs({
                  'a': tacticBonusText(t.bonusAgainst(MatchTactic.none, iAmLead: false)),
                  'b': tacticBonusText(t.bonusAgainst(MatchTactic.none, iAmLead: true)),
                })
              else
                'Normalde {b}'.trArgs({'b': tacticBonusText(t.bonusAgainst(MatchTactic.none, iAmLead: false))}),
              tacticSwingLine(t),
              if (t == MatchTactic.counterAttack) tacticSwingLineAgainst(t, MatchTactic.defensiveWall),
            ],
            style: s,
          ),
          const SizedBox(height: 6),
        ],
        Text(
          'Enerji her tur +1 artar (en fazla {max}).'.trArgs({'max': maxEnergy}),
          textAlign: TextAlign.center,
          style: s,
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  final MatchTactic tactic;
  final int cost;
  final List<String> lines;
  final TextStyle style;
  const _Row({required this.tactic, required this.cost, required this.lines, required this.style});

  @override
  Widget build(BuildContext context) {
    final (label, icon, colors) = tacticLook(tactic);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0x40120933), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
              border: Border.all(color: V21Colors.ink, width: 2),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(label, style: V21Type.title(15)),
                    const SizedBox(width: 6),
                    const Icon(Icons.bolt_rounded, size: 14, color: V21Colors.goldTop),
                    Text('$cost', style: V21Type.label(12, weight: FontWeight.w900, color: Colors.white)),
                  ],
                ),
                for (final l in lines) Text(l, style: style),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
