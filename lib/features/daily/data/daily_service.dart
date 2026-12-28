import 'package:shared_models/shared_models.dart';

import '../../../core/network/api_client.dart';

/// 044: GÜNLÜK DÖNGÜ ve GÜNÜN TEKLİFİ uçları.
///
/// Anahtarlar kapalıysa ya da sunucu eskiyse null döner; arayüz bu
/// bölümleri hiç göstermez (bugünkü görünüm).
class DailyLoopService {
  final ApiClient _api;

  /// Her durum cevabında çağrılır (hatırlatma planı)
  final void Function(DailyStatus)? onStatus;
  DailyLoopService(this._api, {this.onStatus});

  Future<DailyStatus?> status() async {
    try {
      final durum = DailyStatus.fromJson(await _api.get('/economy/daily'));
      onStatus?.call(durum);
      return durum;
    } catch (_) {
      return null;
    }
  }

  /// Bugünün sandığını al. Aynı gün tekrar çağrılırsa sunucu aynı sandığı döner.
  Future<Map<String, dynamic>> claim() =>
      _api.postIdempotent('/economy/daily/claim', anahtar: ApiClient.newIdempotencyKey());

  Future<DailyShopStatus?> shop() async {
    try {
      return DailyShopStatus.fromJson(await _api.get('/economy/daily-shop'));
    } catch (_) {
      return null;
    }
  }

  /// Günün teklifini al: paket açılır, sonuç açılış animasyonuna gider.
  /// [offerId] oyuncunun ekranda gördüğü tekliftir; sunucuda değiştiyse alış
  /// yapılmaz (`offer_changed`). Cevabı kaybolan alış aynı [key] ile
  /// tekrarlanınca ilk sonucu döner.
  Future<PackOpenResult> buyOffer(String key, String? offerId) async {
    final cevap = await _api.postIdempotent('/economy/daily-shop/buy', anahtar: key, govde: {'offer_id': ?offerId});
    return PackOpenResult.fromJson(cevap['pack'] as Map<String, dynamic>);
  }

  /// [key] ile gönderilen alış yapıldı mı? Hiçbir şey satın almaz; null: yapılmadı.
  Future<PackOpenResult?> findOrder(String key) async {
    final cevap = await _api.get('/economy/daily-shop/order', anahtar: key);
    return switch (cevap['result']) {
      {'pack': final Map<String, dynamic> paket} => PackOpenResult.fromJson(paket),
      _ => null,
    };
  }
}
