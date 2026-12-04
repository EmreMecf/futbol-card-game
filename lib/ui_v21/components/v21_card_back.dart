import 'package:material_ui/material_ui.dart';

import '../../features/items/cosmetics/item_art.dart';
import '../foundation/v21_colors.dart';
import '../foundation/v21_typography.dart';
import 'v21_cosmetic_effects.dart';
import 'v21_player_card.dart';
import '../../core/l10n/app_language.dart';

/// V2.1 KART ARKA YÜZÜ (referans Arena rakip kartı, Paket Mührü, alt menü
/// KARTLAR): mor çapraz çizgili zemin, altın halkalı "?" madalyonu.
///
/// Oyuncu kartıyla aynı oranı kullanır ([V21PlayerCard.baseWidth] ×
/// [V21PlayerCard.baseHeight]); eğiklik (referansta ~4°) çağıranın işidir.
class V21CardBack extends StatelessWidget {
  final double width;

  /// Ekran okuyucu metni ("Rakip kartı, gizli")
  final String semanticsLabel;

  /// 068: giyilen kart arkası kozmetiği (yalnız oyuncunun KENDİ sırtı)
  final String? skin;

  const V21CardBack({super.key, this.width = V21PlayerCard.baseWidth, this.semanticsLabel = 'Gizli kart', this.skin});

  @override
  Widget build(BuildContext context) {
    final k = width / V21PlayerCard.baseWidth;
    final h = V21PlayerCard.baseHeight * k;
    final medal = 76 * k;
    // Çizilmiş kart arkası: oran korunur, "?" madalyonu yerine görsel
    final gorsel = skin != null && skin!.startsWith('card_back_') ? itemArtAsset(skin) : null;
    final madalyon = Center(
      child: Container(
        width: medal,
        height: medal,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF3A1E8A),
          border: Border.all(color: const Color(0xFFFFC832), width: 4 * k),
        ),
        alignment: Alignment.center,
        child: Text(
          '?',
          style: V21Type.title(44 * k, color: const Color(0xFFFFC832), shadows: V21Type.inkShadow(k)),
        ),
      ),
    );
    return Semantics(
      label: semanticsLabel.tr,
      excludeSemantics: true,
      child: Container(
        width: width,
        height: h,
        padding: EdgeInsets.all(3 * k),
        decoration: BoxDecoration(
          color: V21Colors.ink,
          borderRadius: BorderRadius.circular(16 * k),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 10 * k, offset: Offset(0, 5 * k)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13 * k),
          child: CustomPaint(
            painter: _BackPainter(k, cosmeticCardBackColors(skin)),
            child: gorsel == null
                ? madalyon
                : Padding(
                    padding: EdgeInsets.all(2 * k),
                    child: Image.asset(
                      gorsel,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => madalyon,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _BackPainter extends CustomPainter {
  final double k;
  final List<Color>? colors;
  const _BackPainter(this.k, [this.colors]);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors ?? const [Color(0xFF7E4EE0), Color(0xFF5A30BE), Color(0xFF4422A0)],
        ).createShader(rect),
    );
    // Çapraz açık şeritler (referans: ~14 px aralık, %8 beyaz)
    final stripe = Paint()
      ..color = const Color(0x16FFFFFF)
      ..strokeWidth = 10 * k;
    for (var x = -size.height; x < size.width + size.height; x += 30 * k) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), stripe);
    }
  }

  @override
  bool shouldRepaint(covariant _BackPainter old) => old.k != k || old.colors != colors;
}
