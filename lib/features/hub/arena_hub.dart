import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/api_client.dart';

/// 106: YENİ DÜZEN (`arena_hub_v1`): alt menü MAĞAZA · KARTLAR · ARENA ·
/// SEZON · SOSYAL olur, ana sayfa etkinlikleri ve kısayolları toplar.
///
/// Değer sunucudan gelir ve cihazda saklanır: uygulama açılırken eski düzen
/// bir an görünüp değişmez. Sunucu okunamazsa son bilinen değer kalır.
class ArenaHub {
  ArenaHub._();

  static const _key = 'arena_hub_v1';
  static final ValueNotifier<bool> enabled = ValueNotifier(false);

  /// Alt menüdeki SEZON rozeti: alınabilecek sezon ödülü sayısı
  static final ValueNotifier<int> seasonBadge = ValueNotifier(0);

  /// Alt menüdeki SOSYAL rozeti: gelen arkadaşlık isteği sayısı
  static final ValueNotifier<int> socialBadge = ValueNotifier(0);

  /// Hesap değişince önceki oyuncunun rozetleri görünmesin
  static void clearBadges() {
    seasonBadge.value = 0;
    socialBadge.value = 0;
  }

  static Future<void> restore() async {
    try {
      enabled.value = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
    } catch (_) {
      // Depo okunamadı: eski düzen
    }
  }

  static Future<void> refresh(ApiClient api) async {
    try {
      final c = await api.get('/economy/config');
      if (c['flags'] is! Map) return;
      final on = (c['flags'] as Map)['arena_hub_v1'] == true;
      enabled.value = on;
      await (await SharedPreferences.getInstance()).setBool(_key, on);
    } catch (_) {
      // Bağlantı yok: son bilinen düzen sürer
    }
  }
}
