import '../events/daily_match.dart';
import '../events/match_series.dart';

/// Ana sayfadaki büyük düğmenin önerdiği iş. Yarım maç varsa her zaman
/// MAÇA DÖN gösterilir; buraya hiç gelinmez.
enum HubPlay {
  /// Dereceli maç
  ranked,

  /// Hiç maçı yok
  firstMatch,

  /// Uzun aradan sonra: puan ve enerji harcamayan hazır kadrolu maç
  returning,

  /// Enerji yok, enerji istemeyen etkinlik var
  freeEvent,

  /// Enerji yok, açık etkinlik de yok
  noEnergy;

  /// Bu kadar gündür dereceli maç oynamayan oyuncu "geri dönen" sayılır
  static const returningDays = 3;

  /// [hasMatches] ve [energyEmpty]: bilinmiyorsa null (bilgi gelene kadar
  /// düğme MAÇA BAŞLA kalır).
  static HubPlay of({
    required bool? hasMatches,
    required DateTime? lastMatchAt,
    required bool? energyEmpty,
    required DailyMatchState daily,
    required MatchSeriesState series,
    required DateTime now,
  }) {
    // Etkinlikler ilk maçtan sonra açılır: açıksa oyuncunun maçı vardır
    if (hasMatches == false && !daily.open) return firstMatch;
    if (energyEmpty == true) return daily.open || (series.open && !series.completed) ? freeEvent : noEnergy;
    final playing = daily.wonToday || daily.weekDays.isNotEmpty || series.played > 0;
    if (daily.open && !playing && lastMatchAt != null && now.difference(lastMatchAt).inDays >= returningDays) return returning;
    return ranked;
  }
}
