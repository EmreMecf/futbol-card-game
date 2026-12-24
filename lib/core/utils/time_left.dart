import '../l10n/app_language.dart';

/// "2 gün 5 saat", "3 saat 10 dakika", "1 dakika"
String timeLeftText(Duration left) {
  final hours = left.inHours;
  if (hours >= 24) return '{g} gün {s} saat'.trArgs({'g': hours ~/ 24, 's': hours % 24});
  if (hours >= 1) return '{s} saat {d} dakika'.trArgs({'s': hours, 'd': left.inMinutes % 60});
  return '{d} dakika'.trArgs({'d': left.inMinutes < 1 ? 1 : left.inMinutes});
}
