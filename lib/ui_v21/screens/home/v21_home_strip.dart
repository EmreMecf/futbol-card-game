import 'package:material_ui/material_ui.dart';

import '../../ui_v21.dart';

/// Ana sayfada tek satırlık özellik şeridi (098, 100): simge, başlık,
/// durum ve isteğe bağlı küçük düğme.
class V21HomeStrip extends StatelessWidget {
  final double scale;
  final double? sidePadding;
  final IconData icon;
  final String title;
  final String line;

  /// null: düğme yok
  final String? buttonLabel;
  final Key? buttonKey;
  final String semanticsLabel;
  final VoidCallback onPressed;

  const V21HomeStrip({
    super.key,
    required this.scale,
    this.sidePadding,
    required this.icon,
    required this.title,
    required this.line,
    this.buttonLabel,
    this.buttonKey,
    required this.semanticsLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final side = sidePadding ?? V21Metrics.primaryButtonSide * k;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 6 * k, side, 0),
      child: V21GamePanel(
        style: V21PanelStyle.slot,
        scale: k,
        padding: EdgeInsets.symmetric(horizontal: 10 * k, vertical: 6 * k),
        child: Row(
          children: [
            Icon(icon, size: 22 * k, color: V21Colors.goldTop),
            SizedBox(width: 8 * k),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: V21Type.label(12 * k)),
                  Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: V21Type.label(10 * k, color: V21Colors.textMuted)),
                ],
              ),
            ),
            if (buttonLabel case final label?) ...[
              SizedBox(width: 8 * k),
              SizedBox(
                width: 72 * k,
                child: V21GameButton(
                  key: buttonKey,
                  label: label,
                  tone: V21ButtonTone.blue,
                  size: V21ButtonSize.small,
                  scale: k,
                  semanticsLabel: semanticsLabel,
                  onPressed: onPressed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
