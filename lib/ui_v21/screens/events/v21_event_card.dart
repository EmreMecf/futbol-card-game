import 'package:material_ui/material_ui.dart';

import '../../../features/cup/weekend_cup.dart' show CupCard;
import '../../ui_v21.dart';

/// Renkli etkinlik afişi: ana sayfada, mod seçicide ve etkinlik sayfasında
/// aynı görünüm. Sağda etkinliğin gerçek kartlarından bir yelpaze durur.
class V21EventCard extends StatelessWidget {
  final String title;
  final String line;

  /// Küçük üst etiket ("GÜNÜN MAÇI · 5 saat 10 dakika")
  final String tag;
  final IconData icon;
  final Color top;
  final Color bottom;
  final List<CupCard> cards;

  /// Tamamlandı: sol üstte onay işareti
  final bool done;
  final double scale;
  final double height;
  final VoidCallback? onTap;

  const V21EventCard({
    super.key,
    required this.title,
    required this.line,
    required this.tag,
    required this.icon,
    required this.top,
    required this.bottom,
    required this.onTap,
    this.cards = const [],
    this.done = false,
    this.scale = 1,
    this.height = 74,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final h = height * k;
    return Semantics(
      button: onTap != null,
      label: '$tag. $title. $line',
      excludeSemantics: true,
      child: V21Tap(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14 * k),
            border: Border.all(color: V21Colors.ink, width: 2.5 * k),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom]),
            boxShadow: [BoxShadow(color: const Color(0x66000000), offset: Offset(0, 3 * k))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12 * k),
            child: LayoutBuilder(
              builder: (context, box) {
                final fan = cards.isEmpty || box.maxWidth < 230 * k ? 0.0 : h * 1.35;
                return Stack(
                  children: [
                    // Sönük dev simge: düz renk zemin boş durmasın
                    Positioned(
                      right: fan * 0.75,
                      top: -h * 0.15,
                      child: Icon(icon, size: h * 1.3, color: const Color(0x26FFFFFF)),
                    ),
                    if (fan > 0)
                      Positioned(right: 4 * k, top: 6 * k, width: fan, height: h, child: _Fan(cards: cards, height: h)),
                    Positioned.fill(
                      right: fan,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(10 * k, 5 * k, 6 * k, 5 * k),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: (box.maxWidth - fan - 16 * k).clamp(60.0, double.infinity),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(done ? Icons.check_circle_rounded : icon, size: 14 * k, color: Colors.white),
                                    SizedBox(width: 4 * k),
                                    Expanded(
                                      child: Text(
                                        tag,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: V21Type.label(10.5 * k, weight: FontWeight.w900, color: Colors.white),
                                      ),
                                    ),
                                  ],
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(title, maxLines: 1, style: V21Type.title(22 * k, shadows: V21Type.inkShadow(k))),
                                ),
                                SizedBox(height: 3 * k),
                                Text(
                                  line,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: V21Type.label(11 * k, weight: FontWeight.w800, color: Colors.white, height: 1.15),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Fan extends StatelessWidget {
  final List<CupCard> cards;
  final double height;
  const _Fan({required this.cards, required this.height});

  @override
  Widget build(BuildContext context) {
    final w = height * 0.62;
    Widget card(CupCard c) =>
        V21PlayerCard(name: c.name, artKey: c.slug, position: c.position, tier: c.tier, power: c.power, width: w);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (cards.length > 1) Positioned(left: 0, top: height * 0.06, child: Transform.rotate(angle: -0.16, child: card(cards[1]))),
        if (cards.length > 2) Positioned(right: 0, top: height * 0.06, child: Transform.rotate(angle: 0.16, child: card(cards[2]))),
        Positioned(left: height * 0.365, top: 0, child: card(cards.first)),
      ],
    );
  }
}
