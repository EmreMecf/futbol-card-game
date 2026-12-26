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

  /// Cihaza yazılamayan son liste (oyuncu → kayıtlar). Yazma hatasında uygulama
  /// açık kaldıkça doğru liste budur; ilk başarılı yazmada boşalır.
  static final _yazilamayan = <String, List<PendingOperation>>{};

  /// Oku-değiştir-yaz adımları sırayla yürür: iki işlem birbirinin kaydını ezmez
  static Future<void>? _sira;

  Future<List<PendingOperation>> all() async {
    if (_yazilamayan[userId] case final liste?) {
      return [for (final p in liste) if (p.age < maxAge) p];
    }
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

  Future<void> _change(List<PendingOperation> Function(List<PendingOperation>) edit) {
    final onceki = _sira;
    late final Future<void> bu;
    bu = _yaz(edit, onceki).whenComplete(() {
      if (identical(_sira, bu)) _sira = null;
    });
    return _sira = bu;
  }

  Future<void> _yaz(List<PendingOperation> Function(List<PendingOperation>) edit, Future<void>? onceki) async {
    if (onceki != null) await onceki;
    final list = edit(await all());
    try {
      final store = await SharedPreferences.getInstance();
      final yazildi = list.isEmpty
          ? await store.remove(_storeKey)
          : await store.setString(
              _storeKey,
              jsonEncode({for (final p in list) p.intent: {'key': p.key, 'at': p.at.toUtc().toIso8601String()}}),
            );
      if (!yazildi) throw StateError('cihaz kaydi reddetti');
      _yazilamayan.remove(userId);
    } catch (e) {
      _yazilamayan[userId] = list;
      AppLogger.warning('Bekleyen işlem yazılamadı: $e', tag: 'AG');
    }
  }
}
