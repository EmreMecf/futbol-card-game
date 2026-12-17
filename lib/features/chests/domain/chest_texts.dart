import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import '../../../core/l10n/app_language.dart';

/// Sandık envanteri başka bir yerden değişti (ör. günlük sandık alındı):
/// değeri artırınca açık sandık ekranları sunucudan yenilenir.
final ValueNotifier<int> chestInventoryChanged = ValueNotifier<int>(0);

/// Süre metni: "2 sa 15 dk"; [clock] ile "1:23:45"
String chestDuration(Duration d, {bool clock = false}) {
  if (clock) {
    final s = d.inHours, dk = d.inMinutes % 60, sn = d.inSeconds % 60;
    String iki(int n) => n.toString().padLeft(2, '0');
    return s > 0 ? '$s:${iki(dk)}:${iki(sn)}' : '${iki(dk)}:${iki(sn)}';
  }
  if (d.inSeconds <= 0) return 'Anında'.tr;
  if (d.inHours >= 1 && d.inMinutes % 60 == 0) return '${d.inHours} sa';
  if (d.inHours >= 1) return '{inHours} sa {p} dk'.trArgs({'inHours': d.inHours, 'p': d.inMinutes % 60});
  return '${math.max(1, d.inMinutes)} dk';
}

/// Nadirlik adı
String tierNameTr(String tier) => switch (tier) {
      'bronze' => 'Bronz'.tr,
      'silver' => 'Gümüş'.tr,
      'gold' => 'Altın'.tr,
      'diamond' => 'Elmas'.tr,
      'legend' => 'Efsane'.tr,
      _ => tier,
    };

/// Joker parça özeti: "Bronz ×2 · Gümüş ×1"
String jokerSummary(Map<String, int> jokers) =>
    jokers.entries.where((e) => e.value > 0).map((e) => '${tierNameTr(e.key)} ×${e.value}').join(' · ');

/// 038: ek item özeti: "Sandık anahtarı · Ustalık kitabı (Elmas)"
String extrasSummary(Map<String, int> extras) => extras.entries.where((e) => e.value > 0).map((e) {
      final ad = switch (e.key) {
        'chest_key' => 'Sandık anahtarı'.tr,
        final k when k.startsWith('mastery_book_') => 'Ustalık kitabı ({p})'.trArgs({'p': tierNameTr(k.substring(13))}),
        final k => k,
      };
      return e.value > 1 ? '$ad ×${e.value}' : ad;
    }).join(' · ');

/// 085: olasılık ekranı için ek ödül ihtimalleri (binde ağırlık → yüzde).
/// Ör. "Sandık anahtarı %10 · Ustalık kitabı %30 (Bronz %35 · …)"
String extrasOddsSummary(Map<String, int> extras, Map<String, int> bookTiers) {
  String yuzde(num v) {
    final m = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return isEnglish ? '$m%' : '%${m.replaceAll('.', ',')}';
  }

  return extras.entries.where((e) => e.value > 0).map((e) {
    final oran = yuzde(e.value / 10);
    if (e.key == 'mastery_book') {
      final toplam = bookTiers.values.fold<int>(0, (a, b) => a + b);
      final dagilim = toplam <= 0
          ? ''
          : ' (${bookTiers.entries.where((t) => t.value > 0).map((t) => '${tierNameTr(t.key)} ${yuzde(t.value * 100 / toplam)}').join(' · ')})';
      return '${'Ustalık kitabı'.tr} $oran$dagilim';
    }
    final ad = e.key == 'chest_key' ? 'Sandık anahtarı'.tr : e.key;
    return '$ad $oran';
  }).join(' · ');
}
