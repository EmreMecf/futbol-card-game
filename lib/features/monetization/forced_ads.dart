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
///  * Hesap ya da reklam izni değişince hazır reklam ve ayar unutulur
///    ([reset]): yeni hesabın ilk 24 saat kuralı sunucudan yeniden okunur.
///  * Göstermeden HEMEN önce hesap, izin, maç, ön plan ve süre yeniden
///    denetlenir; sunucu ayarı bayatsa gösterilmez, önce yenilenir.
///  * Maç sürerken asla. Kapalıysa ya da reklam hazır değilse oyuncu
///    beklemeden devam eder.
class ForcedAds {
  final MonetizationApi _api;
  final ForcedAdProvider _provider;
  final DateTime Function() _now;
  final String? Function() _account;
  final bool Function() _foreground;

  ForcedAds(
    this._api,
    this._provider, {
    DateTime Function()? clock,
    String? Function()? account,
    bool Function()? foreground,
  })
    // ignore: prefer_initializing_formals
    : _now = clock ?? DateTime.now,
      _account = account ?? (() => null),
      _foreground = foreground ?? appInForeground {
    _last = _now();
    _owner = _account();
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
  String? _owner;

  /// Her [reset]'te artar: eskiden başlamış hazırlık sonucu yazamaz
  int _generation = 0;

  /// Hazır reklamı ve okunmuş ayarı unut (hesap ya da reklam izni değişti)
  void reset() {
    _generation++;
    _loadedAt = null;
    _configAt = null;
    _enabled = false;
    _personalized = false;
  }

  void _checkAccount() {
    final now = _account();
    if (now == _owner) return;
    _owner = now;
    reset();
  }

  /// Oyuncu az önce reklam izledi: süre baştan başlar
  void noteAdShown() => _last = _now();

  bool _due([Duration early = Duration.zero]) => _now().difference(_last) + early >= interval;

  bool get _configFresh => _configAt != null && _now().difference(_configAt!) <= _configAge;

  bool get _ready => _loadedAt != null && _now().difference(_loadedAt!) < _maxAge;

  /// Doğal aradan hemen önce çağrılır (maç sonucu ya da sandık açılınca):
  /// süre dolmak üzereyse reklamı arka planda hazırlar.
  Future<void> prepare() async {
    _checkAccount();
    if (!_provider.supported || _busy || (_ready && _configFresh) || !_due(_early)) return;
    _busy = true;
    final generation = _generation;
    bool stale() {
      _checkAccount();
      return generation != _generation;
    }

    try {
      if (!_configFresh) {
        final c = (await Result.guard(_api.config)).dataOrNull;
        if (c == null || stale()) return;
        _configAt = _now();
        _enabled = c['forced_ads'] == true;
        _personalized = c['personalized_ads'] == true;
        interval = Duration(seconds: (c['forced_ad_interval_seconds'] as num?)?.toInt() ?? 300);
      }
      if (!_enabled || _ready || !_due(_early)) return;
      final loaded = await _provider.load(personalized: _personalized);
      if (loaded && !stale()) _loadedAt = _now();
    } catch (_) {
      // Reklam hiçbir zaman oyunu durdurmaz
    } finally {
      _busy = false;
    }
  }

  /// Süre dolduysa ve reklam hazırsa gösterir, kapanınca döner.
  Future<void> showIfDue() async {
    _checkAccount();
    bool allowed() => _enabled && _configFresh && _ready && _due() && !ActiveMatchGuard.active && _foreground();
    if (_busy || !allowed()) return;
    _busy = true;
    final generation = _generation;
    try {
      final consent = await _provider.canShowAds();
      _checkAccount();
      if (!consent || generation != _generation || !allowed()) return;
      _loadedAt = null;
      if (await _provider.show()) noteAdShown();
    } catch (_) {
      // Reklam açılamadı: oyuncu devam eder
    } finally {
      _busy = false;
    }
  }
}
