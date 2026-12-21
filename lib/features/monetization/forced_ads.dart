import 'dart:async';

import '../../core/utils/result.dart';
import 'active_match_guard.dart';
import 'forced_ad_provider.dart';
import 'monetization_api.dart';

/// 093 — ZORUNLU (geçiş) REKLAM.
///
/// Kurallar:
///  * En az [interval] arayla (sunucu ayarı, varsayılan 5 dk). Süre uygulama
///    açılınca başlar; ödüllü reklam izleyen oyuncuda da sıfırlanır.
///  * YALNIZ doğal arada gösterilir: maç sonucundan çıkarken ve sandık
///    açılışı kapanınca. Zamanlayıcıyla kendiliğinden AÇILMAZ (AdMob ve
///    mağaza kuralları beklenmedik anda çıkan reklamı yasaklar).
///  * Maç sürerken asla. Kapalıysa ya da reklam hazır değilse oyuncu
///    beklemeden devam eder.
class ForcedAds {
  final MonetizationApi _api;
  final ForcedAdProvider _provider;
  final DateTime Function() _now;

  ForcedAds(this._api, this._provider, {DateTime Function()? clock})
    // ignore: prefer_initializing_formals
    : _now = clock ?? DateTime.now {
    _last = _now();
  }

  /// Reklam yüklemesi için sürenin dolmasına bu kadar kala başlanır
  static const _early = Duration(seconds: 60);

  /// Google hazır reklamı 1 saat sonra geçersiz sayar
  static const _maxAge = Duration(minutes: 55);
  static const _configAge = Duration(minutes: 10);

  late DateTime _last;
  DateTime? _loadedAt;
  DateTime? _configAt;
  bool _enabled = false;
  bool _personalized = false;
  Duration interval = const Duration(minutes: 5);
  bool _busy = false;

  /// Oyuncu az önce reklam izledi: süre baştan başlar
  void noteAdShown() => _last = _now();

  bool _due([Duration early = Duration.zero]) => _now().difference(_last) + early >= interval;

  bool get _ready => _loadedAt != null && _now().difference(_loadedAt!) < _maxAge;

  /// Doğal aradan hemen önce çağrılır (maç sonucu ya da sandık açılınca):
  /// süre dolmak üzereyse reklamı arka planda hazırlar.
  Future<void> prepare() async {
    if (!_provider.supported || _busy || _ready || !_due(_early)) return;
    _busy = true;
    try {
      if (_configAt == null || _now().difference(_configAt!) > _configAge) {
        final c = (await Result.guard(_api.config)).dataOrNull;
        if (c == null) return;
        _configAt = _now();
        _enabled = c['forced_ads'] == true;
        _personalized = c['personalized_ads'] == true;
        interval = Duration(seconds: (c['forced_ad_interval_seconds'] as num?)?.toInt() ?? 300);
      }
      if (!_enabled || !_due(_early)) return;
      if (await _provider.load(personalized: _personalized)) _loadedAt = _now();
    } catch (_) {
      // Reklam hiçbir zaman oyunu durdurmaz
    } finally {
      _busy = false;
    }
  }

  /// Süre dolduysa ve reklam hazırsa gösterir, kapanınca döner.
  Future<void> showIfDue() async {
    if (_busy || !_enabled || !_ready || !_due() || ActiveMatchGuard.active) return;
    _busy = true;
    _loadedAt = null;
    try {
      if (await _provider.show()) noteAdShown();
    } catch (_) {
      // Reklam açılamadı: oyuncu devam eder
    } finally {
      _busy = false;
    }
  }
}
