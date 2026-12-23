import 'package:material_ui/material_ui.dart';

import '../foundation/v21_colors.dart';
import '../foundation/v21_typography.dart';

/// Kart ya da taktik seçimi: en az 48 px, seçili hali çerçeveyle de belli,
/// seçilemiyorsa nedeni [hint] satırında yazar.
class V21Choice extends StatelessWidget {
  final String label;
  final String? hint;
  final bool selected;
  final double scale;
  final VoidCallback? onTap;
  const V21Choice({super.key, required this.label, this.hint, required this.selected, required this.scale, this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final off = onTap == null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: !off,
      label: [label, ?hint].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        animationDuration: Duration.zero,
        color: selected ? const Color(0xFF5B3FC4) : const Color(0xFF26135F),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12 * k),
          side: BorderSide(color: selected ? V21Colors.goldTop : const Color(0x66FFFFFF), width: selected ? 2.5 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12 * k),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 6 * k),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: V21Type.label(13 * k, weight: FontWeight.w800, color: off ? V21Colors.textMuted : Colors.white),
                  ),
                  if (hint != null)
                    Text(hint!, style: V21Type.label(11 * k, weight: FontWeight.w700, color: V21Colors.textMuted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
