import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/logger.dart';

/// Sonucu henüz bilinmeyen harcama: ne istendi, hangi anahtarla, ne zaman
class PendingOperation {
  final String intent;
  final String key;
  final DateTime at;
  const PendingOperation(this.intent, this.key, this.at);

  Duration get age => clock.now().difference(at);
}

/// SONUCU BELİRSİZ HARCAMALAR — oyuncu ve işlem anahtarıyla cihazda saklanır.
///
/// Kayıt istek gönderilmeden ÖNCE yazılır, kesin cevap gelince silinir.
/// Böylece uygulama kapansa, ekrandan çıkılsa ya da başka paket açılsa da
/// aynı sipariş aynı anahtarla sorulur; ikinci kez altın harcanmaz.
///
/// Kayıtlar oyuncuya özeldir: hesap değişince ötekinin siparişi görülmez,
/// o oyuncu dönünce yerinde durur.
class PendingOperations {
  /// Sunucu anahtarları 48 saat saklar (028). Daha eski anahtarla tekrar
  /// göndermek YENİ işlem olurdu; bu yüzden çok daha önce bırakılır.
  static const maxAge = Duration(hours: 24);

  final String userId;
  const PendingOperations(this.userId);

  String get _storeKey => 'bekleyen_islem:$userId';

  Future<List<PendingOperation>> all() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_storeKey);
      if (raw == null) return const [];
      return [
        for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
          if (e.value case {'key': final String key, 'at': final String at})
            if (DateTime.tryParse(at) case final time? when clock.now().difference(time) < maxAge)
              PendingOperation(e.key, key, time),
      ];
    } catch (e) {
      // Bozuk kayıt mağazayı kilitlemez
      AppLogger.warning('Bekleyen işlem okunamadı: $e', tag: 'AG');
      return const [];
    }
  }

  Future<PendingOperation?> of(String intent) async => (await all()).where((p) => p.intent == intent).firstOrNull;

  Future<void> save(String intent, String key) => _change((l) => [...l.where((p) => p.intent != intent), PendingOperation(intent, key, clock.now())]);

  /// Yalnız bu anahtarın kaydı silinir: geç gelen eski cevap yeni siparişe dokunmaz
  Future<void> remove(String key) => _change((l) => [...l.where((p) => p.key != key)]);

  Future<void> _change(List<PendingOperation> Function(List<PendingOperation>) edit) async {
    try {
      final store = await SharedPreferences.getInstance();
      final list = edit(await all());
      if (list.isEmpty) {
        await store.remove(_storeKey);
      } else {
        await store.setString(
          _storeKey,
          jsonEncode({for (final p in list) p.intent: {'key': p.key, 'at': p.at.toUtc().toIso8601String()}}),
        );
      }
    } catch (e) {
      AppLogger.warning('Bekleyen işlem yazılamadı: $e', tag: 'AG');
    }
  }
}
