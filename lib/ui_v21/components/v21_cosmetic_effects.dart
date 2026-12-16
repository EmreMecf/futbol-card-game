import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/feedback/game_feedback.dart';
import '../foundation/v21_colors.dart';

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

/// Tek seferlik (önizlemede döngülü) efekt katmanı.
///
/// Ekranın ORTASINA hiçbir şey çizilmez: oyuncu kartları ve sonuç şeridi
/// açık kalır. His kenarlardan gelir: alevler alttan ve yanlardan yükselir,
/// ekran kenarı renkli parlar, telefon titrer (gol kutlaması).
class CosmeticEffectOverlay extends StatefulWidget {
  final String? slug;
  final bool loop;

  /// Başlamadan önce bekleme (ör. tur sonucunun kartlar çarpıştıktan
  /// sonra görünmesi beklenir)
  final Duration delay;
  const CosmeticEffectOverlay({super.key, required this.slug, this.loop = false, this.delay = Duration.zero});

  @override
  State<CosmeticEffectOverlay> createState() => _CosmeticEffectOverlayState();
}

class _CosmeticEffectOverlayState extends State<CosmeticEffectOverlay> with SingleTickerProviderStateMixin {
  AnimationController? _ak;
  Timer? _bekle;

  @override
  void initState() {
    super.initState();
    final tur = cosmeticEffectOf(widget.slug);
    if (tur == null || !GameFeedback.cardAnimationsEnabled) return;
    _ak = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: tur == CosmeticEffect.goal ? 1700 : (tur == CosmeticEffect.intro ? 1600 : 1300)),
    );
    if (widget.loop) {
      _ak!.repeat();
    } else if (widget.delay == Duration.zero) {
      _basla(tur);
    } else {
      _bekle = Timer(widget.delay, () {
        if (mounted) _basla(tur);
      });
    }
  }

  void _basla(CosmeticEffect tur) {
    // Gol kutlaması elde hissedilsin: güçlü titreşim
    if (tur == CosmeticEffect.goal) GameFeedback.haptic(HapticStrength.heavy);
    _ak!.forward();
  }

  @override
  void dispose() {
    _bekle?.cancel();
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
            builder: (context, _) => ak.isCompleted || (ak.value == 0 && !ak.isAnimating)
                ? const SizedBox.shrink()
                : CustomPaint(
                    key: Key('efekt-${widget.slug}'),
                    painter: _EffectPainter(tur, ak.value),
                    size: Size.infinite,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Ekran kenarı parlaması: ortası boş, kenarlara doğru [renk] koyulaşır.
/// [guc] 0..1 (0: görünmez). Zafer ve gol kutlamaları kullanır.
void paintEdgeGlow(Canvas c, Size s, Color renk, double guc) {
  if (guc <= 0) return;
  final r = Offset.zero & s;
  c.drawRect(
    r,
    Paint()
      ..shader = RadialGradient(
        radius: 0.95,
        colors: [renk.withValues(alpha: 0), renk.withValues(alpha: 0), renk.withValues(alpha: 0.75 * guc)],
        stops: const [0, 0.55, 1],
      ).createShader(Rect.fromCenter(center: r.center, width: s.width * 1.15, height: s.height * 1.15)),
  );
}

/// Kenar parlaması katmanı (tek sefer, [ms] sürede iki kez nabız atar)
class CosmeticEdgeGlow extends StatefulWidget {
  final Color color;
  final int ms;
  const CosmeticEdgeGlow({super.key, required this.color, this.ms = 1800});

  @override
  State<CosmeticEdgeGlow> createState() => _CosmeticEdgeGlowState();
}

class _CosmeticEdgeGlowState extends State<CosmeticEdgeGlow> with SingleTickerProviderStateMixin {
  late final AnimationController _ak = AnimationController(vsync: this, duration: Duration(milliseconds: widget.ms));

  @override
  void initState() {
    super.initState();
    if (GameFeedback.cardAnimationsEnabled) _ak.forward();
  }

  @override
  void dispose() {
    _ak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!GameFeedback.cardAnimationsEnabled) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ak,
        builder: (context, _) => _ak.isCompleted
            ? const SizedBox.shrink()
            : CustomPaint(
                key: const Key('efekt-kenar-parlama'),
                painter: _EdgeGlowPainter(widget.color, _nabiz(_ak.value)),
                size: Size.infinite,
              ),
      ),
    );
  }
}

/// İki nabız: hızlı yükselir, yavaş söner
double _nabiz(double t) {
  final a = math.sin(math.pi * (t * 2).clamp(0.0, 1.0));
  final b = math.sin(math.pi * ((t - 0.4) / 0.6).clamp(0.0, 1.0)) * 0.7;
  return math.max(a, b).clamp(0.0, 1.0);
}

class _EdgeGlowPainter extends CustomPainter {
  final Color renk;
  final double guc;
  const _EdgeGlowPainter(this.renk, this.guc);

  @override
  void paint(Canvas c, Size s) => paintEdgeGlow(c, s, renk, guc);

  @override
  bool shouldRepaint(_EdgeGlowPainter old) => old.guc != guc || old.renk != renk;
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
        // Turuncu kenar parlaması (iki nabız) ve kenarlardan yükselen
        // alevler; ekranın ortası boş kalır
        paintEdgeGlow(c, s, const Color(0xFFFF5A1F), _nabiz(t));
        for (var i = 0; i < _r.length; i++) {
          final (x0, gecikme, hiz) = _r[i];
          final y = ((t * 1.5 - gecikme * 0.5) * hiz).clamp(0.0, 1.0);
          if (y <= 0 || y >= 1) continue;
          // Üçte biri alt kenardan, kalanı iki yan kenardan yükselir
          final Offset p;
          if (i % 3 == 0) {
            p = Offset(s.width * x0, s.height * (1 - y * 0.32));
          } else {
            final sol = i.isEven;
            final iceri = x0 * s.width * 0.14;
            p = Offset(sol ? iceri : s.width - iceri, s.height * (1 - y * 0.95));
          }
          c.drawCircle(
            p,
            (12 * (1 - y) + 2) * hiz,
            Paint()
              ..color = Color.lerp(const Color(0xFFFFE08A), const Color(0xFFFF3B1F), y)!.withValues(alpha: solma),
          );
        }
      case CosmeticEffect.intro:
        // İki yandan şimşek ve kısa parlama
        if (t < 0.25) {
          c.drawRect(Offset.zero & s, Paint()..color = Colors.white.withValues(alpha: 0.35 * (1 - t * 4)));
        }
        paintEdgeGlow(c, s, const Color(0xFF5FB4FF), _nabiz(t) * 0.8);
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
