import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/l10n/app_language.dart';
import '../../../features/captain/captain_question.dart';
import '../../ui_v21.dart';

/// Taktik sorusu tahtası: rakip, oyuncunun kartları ve taktikler.
/// Kaptanın Hamlesi (098) ve haftalık turnuva (105) kullanır.
class V21TacticBoard extends StatelessWidget {
  static const _names = ['Kaptan A', 'Kaptan B', 'Kaptan C'];

  final CaptainQuestion question;
  final double scale;
  final int? card;
  final MatchTactic tactic;

  /// Yanıt verildi ya da gönderiliyor: seçim değişmez
  final bool locked;

  /// Yanıt ekranda: seçili taktiğin açıklaması gizlenir
  final bool answered;
  final ValueChanged<int> onCard;
  final ValueChanged<MatchTactic> onTactic;

  /// Soru panelinin altındaki ek not
  final String? note;

  /// "KARTINI SEÇ" başlığına kaydırmak için
  final Key? cardsKey;

  const V21TacticBoard({
    super.key,
    required this.question,
    required this.scale,
    required this.card,
    required this.tactic,
    required this.locked,
    this.answered = false,
    required this.onCard,
    required this.onTactic,
    this.note,
    this.cardsKey,
  });

  @override
  Widget build(BuildContext context) {
    final q = question;
    final k = scale;
    TextStyle text({Color color = Colors.white, double size = 14}) =>
        V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.4);
    final muted = text(color: V21Colors.textMuted, size: 12);
    Widget title(String t, {Key? key}) => Padding(
      key: key,
      padding: EdgeInsets.only(top: 14 * k, bottom: 8 * k),
      child: Semantics(header: true, child: Text(t, style: V21Type.title(18 * k, color: V21Colors.goldTop))),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V21GamePanel(
          scale: k,
          radius: 16,
          padding: EdgeInsets.all(12 * k),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('En iyi sonucu veren hamleyi bul.'.tr, style: V21Type.label(16 * k, weight: FontWeight.w900, color: Colors.white)),
              SizedBox(height: 8 * k),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  V21PlayerCard(name: 'Rakip A'.tr, position: q.position, tier: q.opponent.tier, power: q.opponent.power, width: 84 * k),
                  SizedBox(width: 12 * k),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rakibin taktiği: {t}'.trArgs({'t': q.opponentTactic.label}), style: text(color: V21Colors.goldTop)),
                        SizedBox(height: 4 * k),
                        Text(q.amLead ? 'Turu sen açıyorsun.'.tr : 'Turu rakip açtı, sen savunuyorsun.'.tr, style: text()),
                        SizedBox(height: 4 * k),
                        Text('Enerjin: {n}'.trArgs({'n': q.energy}), style: text()),
                      ],
                    ),
                  ),
                ],
              ),
              if (note != null) ...[SizedBox(height: 8 * k), Text(note!, style: muted)],
            ],
          ),
        ),
        title('KARTINI SEÇ'.tr, key: cardsKey),
        Wrap(
          spacing: 10 * k,
          runSpacing: 10 * k,
          alignment: WrapAlignment.center,
          children: [
            for (final (i, c) in q.hand.indexed)
              Stack(
                alignment: Alignment.bottomRight,
                children: [
                  V21PlayerCard(
                    key: Key('kaptan-kart-$i'),
                    name: _names[i % _names.length].tr,
                    position: q.position,
                    tier: c.tier,
                    power: c.power,
                    width: 90 * k,
                    selected: card == i,
                    onTap: locked ? null : () => onCard(i),
                  ),
                  // Seçim yalnız renkle anlatılmaz
                  if (card == i) IgnorePointer(child: Icon(Icons.check_circle_rounded, size: 28 * k, color: V21Colors.successText)),
                ],
              ),
          ],
        ),
        title('TAKTİĞİNİ SEÇ'.tr),
        Wrap(
          spacing: 8 * k,
          runSpacing: 8 * k,
          children: [
            for (final t in MatchTactic.values)
              V21Choice(
                key: Key('kaptan-taktik-${t.code}'),
                label: t.label,
                hint: q.affordable(t) ? '{n} enerji'.trArgs({'n': q.costs[t]!}) : 'Enerjin yetmiyor'.tr,
                selected: tactic == t,
                scale: k,
                onTap: !q.affordable(t) || locked ? null : () => onTactic(t),
              ),
          ],
        ),
        if (!tactic.isNone && !answered) ...[SizedBox(height: 6 * k), Text(tactic.hint, style: muted)],
      ],
    );
  }
}
