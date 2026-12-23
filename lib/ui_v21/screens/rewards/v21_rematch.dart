import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_language.dart';
import '../../../features/friends/friend_rematch.dart';
import '../../ui_v21.dart';

/// DOSTLUK MAÇI RÖVANŞI (102). Sonuç ekranının altına sabitlenir: gelen
/// istek kaydırmadan görünür ve üstteki düğmelerin yerini değiştirmez.
class V21RematchPanel extends StatelessWidget {
  final FriendRematchController controller;
  final double scale;
  const V21RematchPanel({super.key, required this.controller, this.scale = 1});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final s = controller.state;
      if (s == null || s.status == RematchStatus.hidden || s.status == RematchStatus.started) {
        return const SizedBox.shrink();
      }
      final k = scale;
      final gelen = s.status == RematchStatus.pending && !s.mine;
      Widget dugme(String anahtar, String etiket, V21ButtonTone ton, VoidCallback eylem, {bool acik = true}) => Expanded(
        child: V21GameButton(
          key: Key(anahtar),
          label: etiket,
          tone: ton,
          size: V21ButtonSize.small,
          scale: k,
          status: acik && !controller.busy ? V21ButtonStatus.normal : V21ButtonStatus.disabled,
          onPressed: acik && !controller.busy ? eylem : null,
        ),
      );
      final dugmeler = switch (s.status) {
        RematchStatus.open => [dugme('rovans-iste', 'RÖVANŞ İSTE'.tr, V21ButtonTone.gold, controller.request)],
        RematchStatus.expired => [dugme('rovans-iste', 'YENİDEN İSTE'.tr, V21ButtonTone.gold, controller.request)],
        RematchStatus.pending when s.mine => [dugme('rovans-vazgec', 'VAZGEÇ'.tr, V21ButtonTone.blue, controller.decline)],
        RematchStatus.pending => [
          dugme('rovans-reddet', 'REDDET'.tr, V21ButtonTone.red, controller.decline),
          SizedBox(width: 10 * k),
          dugme('rovans-kabul', 'KABUL ET'.tr, V21ButtonTone.green, controller.request, acik: s.opponentHere),
        ],
        _ => const <Widget>[],
      };
      final hata = controller.offline ? 'Bağlantı kesildi, yeniden deneniyor.'.tr : controller.error;
      return Padding(
        padding: EdgeInsets.fromLTRB(12 * k, 4 * k, 12 * k, 8 * k),
        child: V21GamePanel(
          scale: k,
          radius: 16,
          padding: EdgeInsets.all(10 * k),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'RÖVANŞ · MAÇ {p}/{t} · SERİ {w}-{l}'.trArgs({'p': s.game, 't': s.maxGames, 'w': s.wins, 'l': s.losses}),
                  textAlign: TextAlign.center,
                  style: V21Type.label(12 * k, weight: FontWeight.w900, color: const Color(0xFFFEDB70), letterSpacing: 0.6),
                ),
              ),
              SizedBox(height: 3 * k),
              // Yalnız durum değişince okunur; geri sayım ekran okuyucuyu bölmez
              Semantics(
                liveRegion: true,
                label: _text(s),
                excludeSemantics: true,
                child: Text(
                  s.status == RematchStatus.pending ? '${_text(s)} ${'{s} sn'.trArgs({'s': s.secondsLeft})}' : _text(s),
                  textAlign: TextAlign.center,
                  style: V21Type.label(13 * k, weight: gelen ? FontWeight.w900 : FontWeight.w700, color: Colors.white),
                ),
              ),
              if (hata != null)
                Padding(
                  padding: EdgeInsets.only(top: 3 * k),
                  child: Text(
                    hata,
                    textAlign: TextAlign.center,
                    style: V21Type.label(12 * k, weight: FontWeight.w800, color: const Color(0xFFFFB27A)),
                  ),
                ),
              if (dugmeler.isNotEmpty) ...[SizedBox(height: 8 * k), Row(children: dugmeler)],
            ],
          ),
        ),
      );
    },
  );

  static String _text(FriendRematch s) {
    final ad = {'name': s.opponent};
    return switch (s.status) {
      RematchStatus.open when s.opponentHere => 'Aynı odada {name} ile yeniden oyna.'.trArgs(ad),
      RematchStatus.open => '{name} şu an bu ekranda değil. Yine de isteyebilirsin.'.trArgs(ad),
      RematchStatus.pending when s.mine => '{name} bekleniyor…'.trArgs(ad),
      RematchStatus.pending when s.opponentHere => '{name} rövanş istiyor!'.trArgs(ad),
      RematchStatus.pending => '{name} rövanş istedi ama bağlantısı koptu. Dönmesi bekleniyor…'.trArgs(ad),
      RematchStatus.expired => 'Rövanş isteğinin süresi doldu.'.tr,
      RematchStatus.closed when s.mine => 'Rövanşı kapattın.'.tr,
      RematchStatus.closed => '{name} rövanşa devam etmiyor.'.trArgs(ad),
      RematchStatus.timeout => 'Rövanş isteme süresi doldu.'.tr,
      RematchStatus.seriesOver when s.wins > s.losses => 'Üç maçlık seri bitti. Seriyi kazandın!'.tr,
      RematchStatus.seriesOver when s.wins < s.losses => 'Üç maçlık seri bitti. Seriyi {name} kazandı.'.trArgs(ad),
      RematchStatus.seriesOver => 'Üç maçlık seri berabere bitti.'.tr,
      _ => '',
    };
  }
}
