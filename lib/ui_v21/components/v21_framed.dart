import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/auth/session_manager.dart';
import '../../core/di/injection.dart';
import '../../features/items/cosmetics/equipped_cosmetics.dart';
import '../../features/items/cosmetics/item_art.dart';
import '../../features/items/cosmetics/player_frames.dart';
import 'v21_cosmetics.dart';

/// Bir oyuncu avatarının üstüne o oyuncunun GİYDİĞİ profil çerçevesi.
///
/// Yerleşimi büyütmez: görsel ya da halka avatarın çevresine taşarak
/// çizilir, yüzü kapatmaz.
/// Kendi avatarın [EquippedCosmetics]'ten, başkalarınınki [PlayerFrames]'ten
/// gelir. Çerçeve yoksa ya da çizilemiyorsa [child] aynen döner.
class V21Framed extends StatelessWidget {
  final String? userId;
  final double size;
  final Widget child;
  const V21Framed({super.key, required this.userId, required this.size, required this.child});

  @override
  Widget build(BuildContext context) {
    final id = userId;
    if (id == null) return child;
    final benim = getIt.isRegistered<SessionManager>() && getIt<SessionManager>().userId == id;
    final Listenable? kaynak = benim ? EquippedCosmetics.current : PlayerFrames.current;
    if (kaynak == null) return child;
    return ListenableBuilder(
      listenable: kaynak,
      builder: (context, _) {
        final slug = benim ? EquippedCosmetics.current?.frame : PlayerFrames.current?.frameOf(id);
        final gorsel = kFrameArt[slug];
        if (gorsel != null) {
          final yer = V21FrameLayout(gorsel, size);
          return Stack(
            key: Key('cerceve-$slug'),
            clipBehavior: Clip.none,
            children: [
              child,
              Positioned(
                left: yer.left,
                top: yer.top,
                width: yer.width,
                height: yer.height,
                child: V21FrameImage(art: gorsel, width: yer.width),
              ),
            ],
          );
        }
        final palet = cosmeticFramePalette(slug);
        if (palet == null) return child;
        return CustomPaint(
          key: Key('cerceve-$slug'),
          foregroundPainter: _HalkaPainter(palet),
          child: child,
        );
      },
    );
  }
}

class _HalkaPainter extends CustomPainter {
  final List<Color> palet;
  const _HalkaPainter(this.palet);

  @override
  void paint(Canvas canvas, Size size) {
    final cap = math.min(size.width, size.height);
    final kalinlik = math.max(2.5, cap * 0.085);
    final merkez = size.center(Offset.zero);
    // Halkanın dörtte üçü avatarın dışına taşar
    final r = cap / 2 + kalinlik * 0.25;
    final alan = Rect.fromCircle(center: merkez, radius: r);
    canvas.drawCircle(
      merkez,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = kalinlik + 1.5
        ..color = const Color(0xCC14083A),
    );
    canvas.drawCircle(
      merkez,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = kalinlik
        ..shader = SweepGradient(colors: [...palet, palet.first]).createShader(alan),
    );
  }

  @override
  bool shouldRepaint(_HalkaPainter old) => old.palet != palet;
}
