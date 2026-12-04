import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../features/emotes/emote_assets.dart';
import '../../features/emotes/match_emote_controller.dart';
import '../foundation/v21_colors.dart';
import '../foundation/v21_typography.dart';

/// Emoji görseli. [animate] kapalıysa ya da cihaz "hareketi azalt"
/// istiyorsa duran önizleme çizilir (animasyon çözülmez). Paketlenmemiş
/// kimlik ya da okunamayan dosya için güvenli simge.
class V21EmoteImage extends StatefulWidget {
  final String slug;
  final double size;
  final bool animate;
  const V21EmoteImage({super.key, required this.slug, required this.size, this.animate = false});

  @override
  State<V21EmoteImage> createState() => _V21EmoteImageState();
}

class _V21EmoteImageState extends State<V21EmoteImage> {
  @override
  void initState() {
    super.initState();
    // Animasyon her gösterimde baştan oynasın (önbellekteki akış ortadan
    // sürerdi)
    final yol = emoteAnimation(widget.slug);
    if (widget.animate && yol != null) AssetImage(yol).evict();
  }

  @override
  Widget build(BuildContext context) {
    final oynat = widget.animate && !MediaQuery.disableAnimationsOf(context);
    final yol = oynat ? emoteAnimation(widget.slug) : emotePreview(widget.slug);
    final yedek = Icon(Icons.emoji_emotions_rounded, size: widget.size * 0.7, color: V21Colors.goldTop);
    return SizedBox.square(
      dimension: widget.size,
      child: yol == null
          ? yedek
          : Image.asset(
              yol,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              // Duran önizleme gösterim boyutunda çözülür (bellek)
              cacheWidth: oynat ? null : (widget.size * MediaQuery.devicePixelRatioOf(context)).round().clamp(32, 192),
              errorBuilder: (_, _, _) => Center(child: yedek),
            ),
    );
  }
}

/// Oyuncu profilinin yanında beliren emoji balonu
class V21EmoteBubble extends StatelessWidget {
  final EmoteBubble bubble;
  final bool mine;
  final double scale;
  const V21EmoteBubble({super.key, required this.bubble, required this.mine, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        label: mine ? 'Emoji gönderdin'.tr : 'Rakip emoji gönderdi'.tr,
        excludeSemantics: true,
        child: Container(
          key: Key(mine ? 'emoji-balonu-ben' : 'emoji-balonu-rakip'),
          padding: EdgeInsets.all(3 * k),
          decoration: BoxDecoration(
            color: const Color(0xF2FFFFFF),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(mine ? 4 * k : 22 * k),
              topRight: Radius.circular(mine ? 22 * k : 4 * k),
              bottomLeft: Radius.circular(22 * k),
              bottomRight: Radius.circular(22 * k),
            ),
            border: Border.all(color: V21Colors.ink, width: 2.5 * k),
            boxShadow: [BoxShadow(color: const Color(0x66000000), blurRadius: 8 * k, offset: Offset(0, 3 * k))],
          ),
          child: V21EmoteImage(key: ValueKey(bubble.id), slug: bubble.slug, size: 76 * k, animate: true),
        ),
      ),
    );
  }
}

/// Emoji menüsünü açan küçük yuvarlak düğme
class V21EmoteButton extends StatelessWidget {
  final MatchEmoteController controller;
  final double scale;
  const V21EmoteButton({super.key, required this.controller, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final bekliyor = controller.coolingDown;
    return Semantics(
      button: true,
      label: controller.menuOpen ? 'Emoji menüsünü kapat'.tr : 'Emoji menüsünü aç'.tr,
      excludeSemantics: true,
      onTap: controller.toggleMenu,
      child: GestureDetector(
        key: const Key('emoji-dugmesi'),
        behavior: HitTestBehavior.opaque,
        onTap: controller.toggleMenu,
        child: Container(
          width: 44 * k,
          height: 44 * k,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF7A55E0), Color(0xFF3A1E8C)],
            ),
            border: Border.all(color: V21Colors.ink, width: 2.5 * k),
          ),
          child: Icon(
            controller.menuOpen
                ? Icons.close_rounded
                : (bekliyor ? Icons.hourglass_bottom_rounded : Icons.emoji_emotions_rounded),
            size: 26 * k,
            color: bekliyor ? V21Colors.textDim : V21Colors.goldTop,
          ),
        ),
      ),
    );
  }
}

/// Seçili emojiler (yatay) + rakibi sustur. Tek dokunuşla gönderir.
class V21EmoteTray extends StatelessWidget {
  final MatchEmoteController controller;
  final double scale;
  const V21EmoteTray({super.key, required this.controller, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final c = controller;
    final susturuldu = c.opponentMuted;
    return Container(
      key: const Key('emoji-menusu'),
      height: 55 * k,
      padding: EdgeInsets.symmetric(horizontal: 6 * k, vertical: 2 * k),
      decoration: BoxDecoration(
        color: const Color(0xF51B0F45),
        borderRadius: BorderRadius.circular(18 * k),
        border: Border.all(color: V21Colors.goldTop, width: 2 * k),
        boxShadow: [BoxShadow(color: const Color(0x88000000), blurRadius: 10 * k)],
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final slug in c.deck)
                  Semantics(
                    button: true,
                    enabled: !c.coolingDown,
                    label: 'Emoji gönder: {name}'.trArgs({'name': slug.replaceAll('_', ' ')}),
                    excludeSemantics: true,
                    onTap: () => c.send(slug),
                    child: GestureDetector(
                      key: Key('emoji-$slug'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => c.send(slug),
                      child: Opacity(
                        opacity: c.coolingDown ? 0.4 : 1,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 2 * k),
                          child: V21EmoteImage(slug: slug, size: 47 * k),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: 4 * k),
          Semantics(
            button: true,
            toggled: susturuldu,
            label: susturuldu ? 'Rakibin sesini aç'.tr : 'Rakibi sustur'.tr,
            excludeSemantics: true,
            onTap: c.toggleMute,
            child: GestureDetector(
              key: const Key('emoji-sustur'),
              behavior: HitTestBehavior.opaque,
              onTap: c.toggleMute,
              child: SizedBox(
                width: 46 * k,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      susturuldu ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      size: 24 * k,
                      color: susturuldu ? V21Colors.danger : Colors.white,
                    ),
                    FittedBox(
                      child: Text(
                        susturuldu ? 'SUSTU'.tr : 'SUSTUR'.tr,
                        style: V21Type.label(9 * k, weight: FontWeight.w900, color: V21Colors.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Maç ekranı (telefon): skor tabelasının altındaki bölgeye emoji düğmesi,
/// menüsü ve balonlar. Düğme sayacın yanındadır, menü adım göstergesinin
/// üstüne açılır: kartlar ve hamle düğmeleri kapanmaz.
class V21EmoteArea extends StatelessWidget {
  final MatchEmoteController? controller;
  final double scale;
  final Widget child;
  const V21EmoteArea({super.key, required this.controller, required this.child, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c == null) return child;
    final k = scale;
    return ListenableBuilder(
      listenable: c,
      child: child,
      builder: (context, child) => Stack(
        children: [
          Positioned.fill(child: child!),
          if (c.myBubble != null)
            Positioned(
              left: 12 * k,
              top: 0,
              child: V21EmoteBubble(bubble: c.myBubble!, mine: true, scale: k),
            ),
          if (c.opponentBubble != null)
            Positioned(
              right: 12 * k,
              top: 0,
              child: V21EmoteBubble(bubble: c.opponentBubble!, mine: false, scale: k),
            ),
          if (c.available) ...[
            // Düğme sayacın sağında: köşedeki balonlarla çakışmaz
            Positioned(
              left: 0,
              right: 0,
              top: 3 * k,
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.only(left: 112 * k),
                  child: V21EmoteButton(controller: c, scale: k),
                ),
              ),
            ),
            if (c.menuOpen)
              Positioned(
                left: 10 * k,
                right: 10 * k,
                top: 50 * k,
                child: V21EmoteTray(controller: c, scale: k),
              ),
          ],
        ],
      ),
    );
  }
}

/// Web yerleşimi: oyun alanının üst köşelerinde balonlar, sağ altta düğme
class V21EmoteWebLayer extends StatelessWidget {
  final MatchEmoteController controller;
  const V21EmoteWebLayer({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      return Stack(
        children: [
          if (c.myBubble != null)
            Positioned(left: 24, top: 140, child: V21EmoteBubble(bubble: c.myBubble!, mine: true, scale: 1.2)),
          if (c.opponentBubble != null)
            Positioned(right: 24, top: 140, child: V21EmoteBubble(bubble: c.opponentBubble!, mine: false, scale: 1.2)),
          if (c.available) ...[
            Positioned(right: 24, bottom: 24, child: V21EmoteButton(controller: c, scale: 1.3)),
            if (c.menuOpen)
              Positioned(right: 24, bottom: 92, width: 440, child: V21EmoteTray(controller: c, scale: 1.1)),
          ],
        ],
      );
    },
  );
}
