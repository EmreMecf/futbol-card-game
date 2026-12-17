import '../../core/l10n/app_language.dart';
/// V2.1 metin biçimleri (Türkçe; İngilizcede ayraç ve yüzde yeri değişir).
abstract final class V21Format {
  /// Yüzde: Türkçe "%25", İngilizce "25%"
  static String percent(Object value) => isEnglish ? '$value%' : '%$value';

  /// 2450 → "2.450" (İngilizce "2,450")
  static String thousands(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(isEnglish ? ',' : '.');
      buffer.write(digits[i]);
    }
    return negative ? '-$buffer' : buffer.toString();
  }

  /// Sayaç: 1:23:45 (saat yoksa 23:45)
  static String countdown(Duration d) {
    final total = d.isNegative ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  /// Kısa süre: 21600 sn → "6 sa", 2700 sn → "45 dk", 0 → "Anında"
  static String shortDuration(int seconds) {
    if (seconds <= 0) return 'Anında'.tr;
    if (seconds >= 3600 && seconds % 3600 == 0) return '{h} sa'.trArgs({'h': seconds ~/ 3600});
    if (seconds >= 3600) {
      final h = seconds ~/ 3600;
      final m = (seconds % 3600) ~/ 60;
      return '{h} sa {m} dk'.trArgs({'h': h, 'm': m});
    }
    return '{m} dk'.trArgs({'m': (seconds / 60).ceil()});
  }

  /// Türkçe büyük harf (i → İ, ı → I)
  ///
  /// İngilizcede düz `toUpperCase` ("win" → "WIN", "WİN" değil).
  static String upper(String s) =>
      isEnglish ? s.toUpperCase() : s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
}
