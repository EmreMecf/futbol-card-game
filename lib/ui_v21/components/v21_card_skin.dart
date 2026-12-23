import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/feedback/game_feedback.dart';
import '../animations/v21_motion.dart';

/// 103 — HAREKETLİ KART GÖRÜNÜMÜ: portrenin ARKASINDAKİ zemin.
///
/// Güç dairesi, mevki hapı, ad plakası ve nadirlik çerçevesi bunun
/// üstünde kendi zeminleriyle durur; tema onlara dokunmaz.
///
/// Ucuz çizim: yalnız düz renk, degrade ve daire (bulanıklık yok). Oynayan
/// zemin ayrı katmandadır, saniyede [_fps] kez yenilenir; portre ve yazılar
/// yeniden çizilmez.
class V21CardSkin extends StatefulWidget {
  final String slug;
  final double scale;
  final bool motion;
  final Widget child;
  const V21CardSkin({super.key, required this.slug, required this.scale, this.motion = true, required this.child});

  static const slugs = {'card_skin_aurora', 'card_skin_ember', 'card_skin_comet'};
  static bool supports(String? slug) => slugs.contains(slug);

  /// Tek döngü; sonu başına dikişsiz bağlanır
  static const period = Duration(seconds: 10);
  static const _fps = 24;

  /// Hareketsiz hâlde gösterilen an
  static const restAt = 0.18;

  /// Hareket bu cihazda oynar mı. "Animasyonları azalt", düşük güç, "Kart
  /// parıltısı" ve temanın kendi anahtarı: biri kapalıysa durağan.
  static bool motionOn(BuildContext context) =>
      V21Motion.cardEffects(context) && GameFeedback.cardSkinMotionEnabled;

  @override
  State<V21CardSkin> createState() => _V21CardSkinState();
}

class _V21CardSkinState extends State<V21CardSkin> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  final ValueNotifier<double> _t = ValueNotifier(V21CardSkin.restAt);

  // Tembel kurulmaz: hiç oynamayan kartta ilk erişim dispose olurdu
  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: V21CardSkin.period)..addListener(_tick);
  }

  /// Ekran 60/120 Hz olsa da zemin yalnız kare değişince boyanır
  void _tick() {
    final n = V21CardSkin.period.inSeconds * V21CardSkin._fps;
    _t.value = (_c.value * n).floor() / n;
  }

  @override
  void dispose() {
    _c.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.motion && V21CardSkin.motionOn(context);
    if (run && !_c.isAnimating) {
      _c.value = V21CardSkin.restAt;
      _c.repeat();
    } else if (!run && _c.isAnimating) {
      _c.stop();
      // Boyama sırasında değil, bu karede kurulmadan önce: dinleyen yalnız boyacı
      _t.value = V21CardSkin.restAt;
    }
    final zemin = CustomPaint(painter: CardSkinPainter(widget.slug, widget.scale, _t));
    return Stack(
      fit: StackFit.expand,
      children: [
        // Ayrı katman yalnız oynarken: durağan kartta boşuna maliyet olur
        run ? RepaintBoundary(child: zemin) : zemin,
        widget.child,
      ],
    );
  }
}

/// [t] 0..1; her hareket tam sayı kez tekrarlanır, döngü atlamaz.
class CardSkinPainter extends CustomPainter {
  final String slug;
  final double k;
  final ValueNotifier<double> t;
  CardSkinPainter(this.slug, this.k, this.t) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) => switch (slug) {
    'card_skin_ember' => _ember(canvas, size, t.value),
    'card_skin_comet' => _comet(canvas, size, t.value),
    _ => _aurora(canvas, size, t.value),
  };

  @override
  bool shouldRepaint(CardSkinPainter old) => old.slug != slug || old.k != k || old.t != t;

  static double _dalga(double x) => math.sin(x * 2 * math.pi);

  void _base(Canvas c, Size s, List<Color> colors) {
    final r = Offset.zero & s;
    c.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors)
            .createShader(r),
    );
  }

  /// Birim daireye kurulmuş ışık lekeleri: bir kez üretilir, her karede
  /// yalnız yeri ve boyu değişir (eğri yol çizmekten çok daha ucuz)
  static final _isik = [
    for (final c in const [Color(0xFF2CE6A4), Color(0xFF39B8FF), Color(0xFF9A6BFF)])
      RadialGradient(colors: [c, c.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
  ];

  void _aurora(Canvas c, Size s, double t) {
    _base(c, s, const [Color(0xFF06122E), Color(0xFF0C2B48), Color(0xFF0A1C33)]);
    final paint = Paint();
    const n = 6;
    for (var i = 0; i < n; i++) {
      final faz = i * 0.37;
      final x = (i + 0.5) / n + 0.07 * _dalga(t + faz);
      final y = 0.34 + 0.07 * _dalga(t + faz + 0.3) + 0.05 * _dalga(i * 0.21);
      final boy = 0.40 + 0.08 * _dalga(t * 2 + faz);
      paint
        ..shader = _isik[i % 3]
        ..color = Colors.white.withValues(alpha: 0.62 + 0.18 * _dalga(t * 2 + faz + 0.5));
      c
        ..save()
        ..translate(s.width * x, s.height * y)
        ..rotate(0.22)
        ..scale(s.width * 0.20, s.height * boy)
        ..drawRect(const Rect.fromLTRB(-1, -1, 1, 1), paint)
        ..restore();
    }
  }

  void _ember(Canvas c, Size s, double t) {
    _base(c, s, const [Color(0xFF1A0710), Color(0xFF4A1210), Color(0xFF8C2A0C)]);
    final glow = Rect.fromCircle(center: Offset(s.width / 2, s.height * 0.78), radius: s.width * 0.75);
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = RadialGradient(
          colors: [Color.fromRGBO(255, 150, 40, 0.45 + 0.10 * _dalga(t * 2)), const Color(0x00FF9628)],
        ).createShader(glow),
    );
    final paint = Paint();
    for (var i = 0; i < 16; i++) {
      final yol = (t * (1 + i % 2) + i * 0.618) % 1;
      final x = (i * 0.381 + 0.06) % 1 + 0.03 * _dalga(t * 2 + i * 0.27);
      // Alttan doğar, yukarıda söner
      final parlak = math.min(1.0, yol * 5) * (1 - yol);
      paint.color = Color.lerp(const Color(0xFFFFE08A), const Color(0xFFFF6A2A), yol)!.withValues(alpha: parlak);
      c.drawCircle(Offset(s.width * x, s.height * (0.88 - 0.86 * yol)), (1.4 + (i % 3) * 0.8) * k, paint);
    }
  }

  void _comet(Canvas c, Size s, double t) {
    _base(c, s, const [Color(0xFF120A3A), Color(0xFF2A1466), Color(0xFF140B33)]);
    final paint = Paint();
    for (var i = 0; i < 18; i++) {
      final yer = Offset(s.width * ((i * 0.618 + 0.05) % 1), s.height * ((i * 0.293 + 0.03) % 0.8));
      paint.color = Colors.white.withValues(alpha: 0.45 + 0.30 * _dalga(t * (1 + i % 2) + i * 0.17));
      c.drawCircle(yer, (0.8 + (i % 3) * 0.4) * k, paint);
    }
    for (final (faz, y0) in const [(0.0, 0.06), (0.5, 0.30)]) {
      final yol = ((t + faz) % 1) * 2.2;
      if (yol > 1) continue;
      final bas = Offset(s.width * (1.25 - 1.6 * yol), s.height * (y0 + 0.34 * yol));
      const n = 12;
      final adim = Offset(s.width * 0.045, -s.height * 0.0095);
      for (var i = n; i >= 0; i--) {
        final a = 1 - i / (n + 1);
        paint.color = const Color(0xFF9FE4FF).withValues(alpha: 0.75 * a * a);
        c.drawCircle(bas + adim * i.toDouble(), (0.6 + 2.2 * a) * k, paint);
      }
      c.drawCircle(bas, 2 * k, paint..color = Colors.white);
    }
  }
}
