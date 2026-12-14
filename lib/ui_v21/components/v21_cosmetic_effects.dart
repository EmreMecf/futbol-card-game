import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/feedback/game_feedback.dart';
import '../../core/l10n/app_language.dart';
import '../../features/items/cosmetics/item_art.dart';
import '../foundation/v21_colors.dart';
import '../foundation/v21_typography.dart';

/// 068 — YENİ KOZMETİK TÜRLERİ (kart arkası, stadyum teması, gol kutlaması,
/// maç girişi, açılış efekti, forma).
///
/// HEPSİ YALNIZ GÖRÜNÜM: güç, enerji, süre ya da maç kuralı değişmez.
/// PvP okunabilirliği: efektler dokunuşu engellemez (IgnorePointer), kısa
/// sürer, kart yazılarının üstünde kalıcı katman bırakmaz; animasyonlar
/// kapalıysa (Ayarlar) hiç çizilmez. Bilinmeyen kimlik hiçbir şey çizmez.

/// Kart arkası zemin renkleri (null: varsayılan mor sırt)
List<Color>? cosmeticCardBackColors(String? slug) => switch (slug) {
  'card_back_nebula' => const [Color(0xFF0B2A5C), Color(0xFF3A1E8A), Color(0xFF0A0F2E)],
  'card_back_gold' => const [Color(0xFF8A5A0E), Color(0xFFC8921C), Color(0xFF4A2F05)],
  'card_back_ice' => const [Color(0xFF3FB4F5), Color(0xFF1668D8), Color(0xFF0B3D9A)],
  _ => null,
};

/// Stadyum göğü renkleri (dört durak; null: varsayılan gece göğü)
List<Color>? cosmeticStadiumColors(String? slug) => switch (slug) {
  'stadium_sunset' => const [Color(0xFF2B0F4A), Color(0xFF6A1F6E), Color(0xFFB8436A), Color(0xFFE88A4A)],
  'stadium_aurora' => const [Color(0xFF041B2D), Color(0xFF063F4A), Color(0xFF0F7A6B), Color(0xFF1B4FA6)],
  _ => null,
};

/// Forma renkleri: (gövde, şerit)
(Color, Color)? cosmeticJerseyColors(String? slug) => switch (slug) {
  'kit_season1' => (const Color(0xFF0E7A64), V21Colors.goldTop),
  'kit_royal' => (const Color(0xFF3B137A), const Color(0xFFE7C6FF)),
  'kit_flame' => (const Color(0xFFB3200E), const Color(0xFFFFC04D)),
  _ => null,
};

enum CosmeticEffect { goal, intro, reveal }

/// Efekt çizilebiliyor mu (kimlik → tür)
CosmeticEffect? cosmeticEffectOf(String? slug) => switch (slug) {
  'goal_flames' => CosmeticEffect.goal,
  'intro_lightning' => CosmeticEffect.intro,
  'reveal_shockwave' => CosmeticEffect.reveal,
  _ => null,
};

/// Tek seferlik (önizlemede döngülü) efekt katmanı
class CosmeticEffectOverlay extends StatefulWidget {
  final String? slug;
  final bool loop;
  const CosmeticEffectOverlay({super.key, required this.slug, this.loop = false});

  @override
  State<CosmeticEffectOverlay> createState() => _CosmeticEffectOverlayState();
}

class _CosmeticEffectOverlayState extends State<CosmeticEffectOverlay> with SingleTickerProviderStateMixin {
  AnimationController? _ak;

  @override
  void initState() {
    super.initState();
    final tur = cosmeticEffectOf(widget.slug);
    if (tur == null || !GameFeedback.cardAnimationsEnabled) return;
    _ak = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: tur == CosmeticEffect.intro ? 1600 : 1300),
    );
    widget.loop ? _ak!.repeat() : _ak!.forward();
  }

  @override
  void dispose() {
    _ak?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ak = _ak;
    final tur = cosmeticEffectOf(widget.slug);
    if (ak == null || tur == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: ak,
            builder: (context, _) => ak.isCompleted
                ? const SizedBox.shrink()
                : CustomPaint(
                    key: Key('efekt-${widget.slug}'),
                    painter: _EffectPainter(tur, ak.value),
                    size: Size.infinite,
                    child: switch (tur) {
                      // Kutlama yazısı ve altında ürünün çizimi
                      CosmeticEffect.goal => Stack(
                        fit: StackFit.expand,
                        children: [
                          CosmeticArtPop(slug: widget.slug, t: ak.value, alignment: const Alignment(0, 0.05)),
                          _GoalText(t: ak.value),
                        ],
                      ),
                      CosmeticEffect.intro => CosmeticArtPop(slug: widget.slug, t: ak.value),
                      // Açılışta görsel YOK: açılan kartın üstünü örtmez
                      CosmeticEffect.reveal => null,
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

/// Kozmetiğin çizimini ekranda kısa süre gösterir: [t] 0..1 ilerleme.
/// İlk %22'de yaylanarak büyür, ortada durur, son %40'ta söner.
/// Görseli olmayan kimlik ya da animasyon tamamlandıysa hiçbir şey çizmez.
class CosmeticArtPop extends StatelessWidget {
  final String? slug;
  final double t;
  final Alignment alignment;

  /// Kısa kenara oranla görsel boyutu
  final double sizeFactor;

  const CosmeticArtPop({
    super.key,
    required this.slug,
    required this.t,
    this.alignment = Alignment.center,
    this.sizeFactor = 0.42,
  });

  @override
  Widget build(BuildContext context) {
    final yol = itemArtAsset(slug);
    if (yol == null || t >= 1) return const SizedBox.shrink();
    final buyume = Curves.easeOutBack.transform((t / 0.22).clamp(0.0, 1.0));
    final sonme = t < 0.6 ? 1.0 : (1 - (t - 0.6) / 0.4).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, box) {
        final boy = box.biggest.shortestSide * sizeFactor;
        return Align(
          alignment: alignment,
          child: Opacity(
            opacity: sonme,
            child: Transform.scale(
              scale: 0.4 + buyume * 0.6,
              child: Image.asset(yol, key: Key('efekt-gorsel-$slug'), width: boy, height: boy, fit: BoxFit.contain),
            ),
          ),
        );
      },
    );
  }
}

class _GoalText extends StatelessWidget {
  final double t;
  const _GoalText({required this.t});

  @override
  Widget build(BuildContext context) => Align(
    alignment: const Alignment(0, -0.55),
    child: Opacity(
      opacity: (1 - t).clamp(0.0, 1.0),
      child: Transform.scale(
        scale: 0.7 + Curves.easeOutBack.transform((t * 2).clamp(0.0, 1.0)) * 0.5,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('GOL!'.tr, style: V21Type.title(44, color: V21Colors.goldTop, shadows: V21Type.inkShadow(1.4))),
        ),
      ),
    ),
  );
}

class _EffectPainter extends CustomPainter {
  final CosmeticEffect tur;
  final double t;
  const _EffectPainter(this.tur, this.t);

  static final _r = () {
    final r = math.Random(7);
    return List.generate(48, (_) => (r.nextDouble(), r.nextDouble(), 0.5 + r.nextDouble() * 0.5));
  }();

  @override
  void paint(Canvas c, Size s) {
    final solma = (1 - t).clamp(0.0, 1.0);
    switch (tur) {
      case CosmeticEffect.goal:
        // Alttan yükselen alevler
        for (final (x, gecikme, hiz) in _r) {
          final y = ((t * 1.6 - gecikme * 0.6) * hiz).clamp(0.0, 1.0);
          if (y <= 0 || y >= 1) continue;
          final p = Offset(s.width * x, s.height * (1 - y * 0.8));
          c.drawCircle(
            p,
            10 * (1 - y) + 2,
            Paint()..color = Color.lerp(const Color(0xFFFFE08A), const Color(0xFFFF3B1F), y)!.withValues(alpha: solma),
          );
        }
      case CosmeticEffect.intro:
        // İki yandan şimşek ve kısa parlama
        if (t < 0.25) {
          c.drawRect(Offset.zero & s, Paint()..color = Colors.white.withValues(alpha: 0.35 * (1 - t * 4)));
        }
        final boya = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.bevel
          ..color = const Color(0xFFBFE4FF).withValues(alpha: solma);
        for (final yon in [0.0, 1.0]) {
          final yol = Path()..moveTo(s.width * yon, s.height * 0.05);
          for (var i = 1; i <= 6; i++) {
            final (a, b, _) = _r[(i + yon.toInt() * 8) % _r.length];
            final ileri = i / 6 * math.min(1, t * 3);
            yol.lineTo(s.width * (yon + (0.5 - yon) * ileri) + (a - 0.5) * 30, s.height * (0.05 + ileri * 0.45) + (b - 0.5) * 24);
          }
          c.drawPath(yol, boya);
        }
      case CosmeticEffect.reveal:
        // Merkezden yayılan halkalar
        final merkez = s.center(Offset.zero);
        for (var i = 0; i < 3; i++) {
          final y = (t - i * 0.15).clamp(0.0, 1.0);
          if (y <= 0) continue;
          c.drawCircle(
            merkez,
            s.shortestSide * 0.65 * Curves.easeOutCubic.transform(y),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 8 * (1 - y) + 1
              ..color = (i.isEven ? const Color(0xFF9EE7FF) : const Color(0xFFC77BFF)).withValues(alpha: (1 - y) * 0.9),
          );
        }
    }
  }

  @override
  bool shouldRepaint(_EffectPainter old) => old.t != t || old.tur != tur;
}
