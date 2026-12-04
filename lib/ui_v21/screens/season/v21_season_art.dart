import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../animations/v21_motion.dart';
import '../../components/v21_cosmetics.dart';

/// SEZON YOLU çizimleri (hepsi vektör): yıldız ışınları, yol şeritleri
/// (hediye / taç), elmas kümesi, çelenkli profil çerçevesi, kilit.

/// Merkezden yayılan ışınlar (yıldız ve alınabilir ödül arkasında)
class V21SeasonRays extends StatelessWidget {
  final double size;
  final Color color;
  const V21SeasonRays({super.key, required this.size, this.color = const Color(0xFFFFD24A)});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _RaysPainter(color)),
  );
}

class _RaysPainter extends CustomPainter {
  final Color color;
  const _RaysPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final boya = Paint()
      ..shader = RadialGradient(
        colors: [color.withValues(alpha: 0.75), color.withValues(alpha: 0)],
        stops: const [0.25, 1],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r * 0.7, boya);
    const n = 14;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n + 0.1;
      final yol = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * math.cos(a - 0.09), c.dy + r * math.sin(a - 0.09))
        ..lineTo(c.dx + r * math.cos(a + 0.09), c.dy + r * math.sin(a + 0.09))
        ..close();
      canvas.drawPath(yol, boya);
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => old.color != color;
}

/// Büyük kademe yıldızı (koyu kontur, altın geçiş, parlak iç)
class V21SeasonStar extends StatelessWidget {
  final double size;
  const V21SeasonStar({super.key, required this.size});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _StarPainter()),
  );
}

Path _yildiz(Offset c, double r, double ic) {
  final yol = Path();
  for (var i = 0; i < 10; i++) {
    final a = -math.pi / 2 + i * math.pi / 5;
    final u = i.isEven ? r : r * ic;
    final p = c + Offset(math.cos(a), math.sin(a)) * u;
    i == 0 ? yol.moveTo(p.dx, p.dy) : yol.lineTo(p.dx, p.dy);
  }
  return yol..close();
}

class _StarPainter extends CustomPainter {
  const _StarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r * 1.04);
    final dis = _yildiz(c, r * 0.96, 0.52);
    canvas.drawPath(dis.shift(Offset(0, r * 0.07)), Paint()..color = const Color(0x66000000));
    canvas.drawPath(
      dis,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = r * 0.16
        ..color = const Color(0xFF3A1E00),
    );
    canvas.drawPath(
      dis,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF3A6), Color(0xFFFFCB2B), Color(0xFFF08A00)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      _yildiz(c, r * 0.70, 0.54),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE259), Color(0xFFFFB300)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_StarPainter old) => false;
}

/// Hediye kutusu simgesi (beyaz, ücretsiz yol)
class V21GiftIcon extends StatelessWidget {
  final double size;
  const V21GiftIcon({super.key, required this.size});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: const _GiftPainter());
}

class _GiftPainter extends CustomPainter {
  const _GiftPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final beyaz = Paint()..color = Colors.white;
    final kontur = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF14083A);
    final kapak = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, w * 0.30, w * 0.84, w * 0.20),
      Radius.circular(w * 0.05),
    );
    final govde = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.15, w * 0.48, w * 0.70, w * 0.44),
      Radius.circular(w * 0.05),
    );
    // Fiyonk
    for (final yon in [-1.0, 1.0]) {
      final ilmek = Path()
        ..moveTo(w * 0.5, w * 0.30)
        ..cubicTo(w * (0.5 + yon * 0.10), w * 0.02, w * (0.5 + yon * 0.38), w * 0.08, w * (0.5 + yon * 0.24), w * 0.30)
        ..close();
      canvas.drawPath(ilmek, kontur);
      canvas.drawPath(ilmek, beyaz);
    }
    for (final r in [govde, kapak]) {
      canvas.drawRRect(r, kontur);
      canvas.drawRRect(r, beyaz);
    }
    final serit = Paint()..color = const Color(0xFF6B58D8);
    canvas.drawRect(Rect.fromLTWH(w * 0.45, w * 0.30, w * 0.10, w * 0.62), serit);
  }

  @override
  bool shouldRepaint(_GiftPainter old) => false;
}

/// Altın taç
class V21CrownIcon extends StatelessWidget {
  final double size;
  const V21CrownIcon({super.key, required this.size});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size * 0.8), painter: const _CrownPainter());
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final tac = Path()
      ..moveTo(w * 0.12, h * 0.80)
      ..lineTo(w * 0.07, h * 0.24)
      ..lineTo(w * 0.31, h * 0.46)
      ..lineTo(w * 0.50, h * 0.10)
      ..lineTo(w * 0.69, h * 0.46)
      ..lineTo(w * 0.93, h * 0.24)
      ..lineTo(w * 0.88, h * 0.80)
      ..close();
    final kontur = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.09
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF5A2C00);
    canvas.drawPath(tac, kontur);
    final dolgu = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF6B0), Color(0xFFFFC21E), Color(0xFFF59000)],
      ).createShader(Offset.zero & size);
    canvas.drawPath(tac, dolgu);
    for (final (x, y) in [(0.07, 0.22), (0.50, 0.09), (0.93, 0.22)]) {
      canvas.drawCircle(Offset(w * x, h * y), w * 0.075, kontur..strokeWidth = w * 0.05);
      canvas.drawCircle(Offset(w * x, h * y), w * 0.075, dolgu);
    }
    canvas.drawCircle(Offset(w * 0.5, h * 0.60), w * 0.065, Paint()..color = const Color(0xFFB4561A));
  }

  @override
  bool shouldRepaint(_CrownPainter old) => false;
}

/// Ucu çentikli dikey şerit (ÜCRETSİZ / PREMIUM etiketi)
class V21RibbonPainter extends CustomPainter {
  final List<Color> colors;
  final Color border;
  const V21RibbonPainter({required this.colors, required this.border});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Gövde: üstte düz, altta sivri uç
    final govde = Path()
      ..moveTo(w * 0.08, 0)
      ..lineTo(w * 0.92, 0)
      ..lineTo(w * 0.90, h * 0.76)
      ..lineTo(w * 0.50, h)
      ..lineTo(w * 0.10, h * 0.76)
      ..close();
    // Yazının arkasındaki yatay bant (iki yana taşar, uçları çentikli)
    final bant = Path()
      ..moveTo(0, h * 0.54)
      ..lineTo(w, h * 0.54)
      ..lineTo(w * 0.93, h * 0.69)
      ..lineTo(w, h * 0.84)
      ..lineTo(0, h * 0.84)
      ..lineTo(w * 0.07, h * 0.69)
      ..close();
    final kontur = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round
      ..color = border;
    final dolgu = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(Offset.zero & size);
    canvas.drawPath(govde.shift(const Offset(0, 3)), Paint()..color = const Color(0x55000000));
    for (final p in [govde, bant]) {
      canvas.drawPath(p, dolgu);
      canvas.drawPath(p, kontur);
    }
  }

  @override
  bool shouldRepaint(V21RibbonPainter old) => old.colors != colors || old.border != border;
}

/// Mor-pembe elmas kümesi (premium yol elmas ödülü)
class V21GemCluster extends StatelessWidget {
  final double size;
  const V21GemCluster({super.key, required this.size});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _GemClusterPainter()),
  );
}

class _GemClusterPainter extends CustomPainter {
  const _GemClusterPainter();

  /// Altıgen taş: koyu kontur, üç yüzey, parıltı
  void _tas(Canvas c, Offset m, double r, double aci) {
    final nokta = [
      for (var i = 0; i < 6; i++)
        m + Offset(math.cos(aci + i * math.pi / 3) * r, math.sin(aci + i * math.pi / 3) * r * 0.92),
    ];
    final dis = Path()..addPolygon(nokta, true);
    c.drawPath(
      dis,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.24
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF3B0A66),
    );
    c.drawPath(
      dis,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF7B8FF), Color(0xFFCF4DF0), Color(0xFF7A1BC4)],
        ).createShader(Rect.fromCircle(center: m, radius: r)),
    );
    final ic = [for (final p in nokta) Offset.lerp(m, p, 0.52)! - Offset(0, r * 0.12)];
    c.drawPath(Path()..addPolygon(ic, true), Paint()..color = const Color(0x77FFD6FF));
    c.drawPath(
      Path()..addPolygon([ic[3], ic[4], ic[5], m - Offset(0, r * 0.1)], true),
      Paint()..color = const Color(0x55FFFFFF),
    );
  }

  void _pirilti(Canvas c, Offset m, double r) {
    final yol = Path()
      ..moveTo(m.dx, m.dy - r)
      ..quadraticBezierTo(m.dx, m.dy, m.dx + r, m.dy)
      ..quadraticBezierTo(m.dx, m.dy, m.dx, m.dy + r)
      ..quadraticBezierTo(m.dx, m.dy, m.dx - r, m.dy)
      ..quadraticBezierTo(m.dx, m.dy, m.dx, m.dy - r);
    c.drawPath(yol, Paint()..color = Colors.white);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    _tas(canvas, Offset(w * 0.50, w * 0.34), w * 0.22, 0.2);
    _tas(canvas, Offset(w * 0.25, w * 0.58), w * 0.20, 0.55);
    _tas(canvas, Offset(w * 0.73, w * 0.54), w * 0.19, -0.1);
    _tas(canvas, Offset(w * 0.50, w * 0.68), w * 0.23, 0.35);
    _pirilti(canvas, Offset(w * 0.87, w * 0.22), w * 0.11);
    _pirilti(canvas, Offset(w * 0.12, w * 0.30), w * 0.06);
  }

  @override
  bool shouldRepaint(_GemClusterPainter old) => false;
}

/// Çelenkli profil çerçevesi ödülü: halka + yaprak çelengi + siluet.
/// Renkler oyundaki çerçevenin paletiyle aynı ([cosmeticFramePalette]).
class V21FrameReward extends StatelessWidget {
  final String slug;
  final double size;
  const V21FrameReward({super.key, required this.slug, required this.size});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _WreathPainter(cosmeticFramePalette(slug) ?? const [Color(0xFFFFE07A), Color(0xFFFFB02E)]),
    ),
  );
}

class _WreathPainter extends CustomPainter {
  final List<Color> colors;
  const _WreathPainter(this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final m = Offset(w / 2, w / 2);
    final r = w * 0.31;
    final ana = colors.length > 1 ? colors[1] : colors.first;
    final acik = Color.lerp(colors.first, Colors.white, 0.25)!;
    final koyu = Color.lerp(ana, Colors.black, 0.6)!;
    // Siluet
    canvas.drawCircle(m, r, Paint()..color = const Color(0xFF2B1566));
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: m, radius: r)));
    final siluet = Paint()..color = const Color(0xFF6A4CC4);
    canvas.drawCircle(m - Offset(0, r * 0.22), r * 0.36, siluet);
    canvas.drawOval(Rect.fromCenter(center: m + Offset(0, r * 0.82), width: r * 1.45, height: r * 1.15), siluet);
    canvas.restore();
    // Yapraklar: iki yanda alttan üste
    for (final yon in [-1.0, 1.0]) {
      for (var i = 0; i < 7; i++) {
        final a = math.pi / 2 + yon * (0.35 + i * 0.34);
        final p = m + Offset(math.cos(a), math.sin(a)) * (r * 1.17);
        final boy = w * (0.19 - i * 0.008);
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(a + yon * (math.pi / 2 - 0.55));
        final yaprak = Path()
          ..moveTo(-boy / 2, 0)
          ..quadraticBezierTo(0, -boy * 0.42, boy / 2, 0)
          ..quadraticBezierTo(0, boy * 0.42, -boy / 2, 0);
        canvas.drawPath(
          yaprak,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.035
            ..color = koyu,
        );
        canvas.drawPath(
          yaprak,
          Paint()
            ..shader = LinearGradient(colors: [acik, ana]).createShader(Rect.fromLTWH(-boy / 2, -boy / 2, boy, boy)),
        );
        canvas.restore();
      }
    }
    // Halka
    final halka = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.10
      ..color = koyu;
    canvas.drawCircle(m, r, halka);
    canvas.drawCircle(
      m,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.062
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [acik, ana],
        ).createShader(Rect.fromCircle(center: m, radius: r)),
    );
    // Üst ve alt mücevher
    for (final (dy, boy) in [(-r * 1.08, 0.13), (r * 1.12, 0.09)]) {
      final t = _yildiz(m + Offset(0, dy), w * boy, 0.55);
      canvas.drawPath(
        t,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.03
          ..strokeJoin = StrokeJoin.round
          ..color = koyu,
      );
      canvas.drawPath(t, Paint()..color = acik);
    }
  }

  @override
  bool shouldRepaint(_WreathPainter old) => old.colors != colors;
}

/// Düğmenin yanındaki üç "dikkat" çizgisi
class V21SparkLines extends StatelessWidget {
  final double size;
  final bool mirrored;
  const V21SparkLines({super.key, required this.size, this.mirrored = false});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Transform.flip(
      flipX: mirrored,
      child: CustomPaint(size: Size(size, size), painter: const _SparkPainter()),
    ),
  );
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final boya = Paint()
      ..color = const Color(0xFFFFD43B)
      ..strokeWidth = h * 0.13
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.30, h * 0.14), Offset(w * 0.88, h * 0.33), boya);
    canvas.drawLine(Offset(w * 0.08, h * 0.50), Offset(w * 0.78, h * 0.50), boya);
    canvas.drawLine(Offset(w * 0.30, h * 0.86), Offset(w * 0.88, h * 0.67), boya);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => false;
}

/// PREMIUM yolunun zemini. Hâle yavaşça nefes alır; animasyon azaltılmışsa
/// durur ([V21Pulse] kare çizmez).
class V21PremiumPanel extends StatelessWidget {
  final double scale;
  const V21PremiumPanel({super.key, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final kose = BorderRadius.horizontal(right: Radius.circular(20 * k));
    return RepaintBoundary(
      child: V21Pulse(
        enabled: V21Motion.cardEffects(context),
        builder: (context, g) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: kose,
            border: Border.all(color: const Color(0xFFFFC832), width: 2.5 * k),
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFF6A12B4), Color(0xFFA52AD6), Color(0xFF58149C)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFFC832).withValues(alpha: 0.25 + 0.35 * g),
                blurRadius: 12 * k,
              ),
              BoxShadow(color: const Color(0xAA9B2BE0), blurRadius: 18 * k),
            ],
          ),
          child: ClipRRect(
            borderRadius: kose,
            child: const ExcludeSemantics(child: CustomPaint(painter: _PremiumStripes())),
          ),
        ),
      ),
    );
  }
}

class _PremiumStripes extends CustomPainter {
  const _PremiumStripes();

  @override
  void paint(Canvas canvas, Size size) {
    final serit = Paint()
      ..color = const Color(0x1AFFE9A8)
      ..strokeWidth = size.height * 0.16;
    for (var x = 0.0; x < size.width + size.height; x += size.height * 0.62) {
      canvas.drawLine(Offset(x, 0), Offset(x - size.height * 0.7, size.height), serit);
    }
    // Üst kenarda parlak ışık
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height * 0.1), Paint()..color = const Color(0x22FFFFFF));
  }

  @override
  bool shouldRepaint(_PremiumStripes old) => false;
}
