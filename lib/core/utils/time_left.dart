import 'package:clock/clock.dart';

import '../l10n/app_language.dart';

/// "2 gün 5 saat", "3 saat 10 dakika", "1 dakika". Dakika yukarı
/// yuvarlanır: süre dolmadan "0 dakika" yazmaz.
String timeLeftText(Duration left) {
  final minutes = left.inSeconds <= 60 ? 1 : (left.inSeconds / 60).ceil();
  final hours = minutes ~/ 60;
  if (hours >= 24) return '{g} gün {s} saat'.trArgs({'g': hours ~/ 24, 's': hours % 24});
  if (hours >= 1) return '{s} saat {d} dakika'.trArgs({'s': hours, 'd': minutes % 60});
  return '{d} dakika'.trArgs({'d': minutes});
}

/// Sunucu saatinin cihazda ilerleyen hâli. Cihazın saati yanlış ya da sonradan
/// değiştirilmiş olabilir; yalnız cevabın gelmesinden beri geçen süre eklenir.
class ServerClock {
  final DateTime _server;
  final Stopwatch _since = clock.stopwatch()..start();
  ServerClock(this._server);

  Duration until(DateTime end) => end.difference(_server) - _since.elapsed;
}
