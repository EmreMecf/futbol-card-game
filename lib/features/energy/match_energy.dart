import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../core/auth/session_manager.dart';
import '../../core/error/app_exception.dart';
import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/result.dart';

/// 092 — MAÇ ENERJİSİ
///
/// Dereceli maçı KAYBEDEN 1 enerji harcar; kazanınca ve beraberlikte
/// azalmaz. Enerji 0 iken dereceli maç aranamaz. Kurallar ve sayılar
/// sunucudadır (092_match_energy.sql); istemci yalnız gösterir.
///
/// Maç içi taktik enerjisi ve sandık hakkı AYRI şeylerdir.
class MatchEnergy {
  final bool enabled;
  final int energy;
  final int max;
  final int refillMinutes;
  final int lossCost;
  final DateTime? nextAt;

  /// Enerji içeceği: çantadaki sayı, verdiği enerji, elmas fiyatı
  final int drinks;
  final int drinkMax;
  final int drinkEnergy;
  final int drinkGems;
  final int drinksToday;
  final int dailyLimit;
  final DateTime serverTime;

  const MatchEnergy({
    required this.enabled,
    required this.energy,
    required this.max,
    required this.serverTime,
    this.refillMinutes = 30,
    this.lossCost = 1,
    this.nextAt,
    this.drinks = 0,
    this.drinkMax = 10,
    this.drinkEnergy = 3,
    this.drinkGems = 20,
    this.drinksToday = 0,
    this.dailyLimit = 2,
  });

  bool get isEmpty => energy <= 0;
  bool get isFull => energy >= max;
  bool get limitReached => drinksToday >= dailyLimit;
  bool get canDrink => drinks > 0 && !isFull && !limitReached;
  bool get bagFull => drinks >= drinkMax;

  factory MatchEnergy.fromJson(Map<String, dynamic> j) {
    int sayi(String k, int varsayilan) => (j[k] as num?)?.toInt() ?? varsayilan;
    return MatchEnergy(
      enabled: j['enabled'] == true,
      energy: sayi('energy', 0),
      max: sayi('max', 10),
      refillMinutes: sayi('refill_minutes', 30),
      lossCost: sayi('loss_cost', 1),
      nextAt: DateTime.tryParse(j['next_at']?.toString() ?? ''),
      drinks: sayi('drinks', 0),
      drinkMax: sayi('drink_max', 10),
      drinkEnergy: sayi('drink_energy', 3),
      drinkGems: sayi('drink_gems', 20),
      drinksToday: sayi('drinks_today', 0),
      dailyLimit: sayi('daily_limit', 2),
      serverTime: DateTime.tryParse(j['server_time']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class MatchEnergyApi {
  final ApiClient api;
  MatchEnergyApi(this.api);

  Future<Map<String, dynamic>> status() => api.get('/match-energy');

  Future<Map<String, dynamic>> buyDrink(int expectedGems, {required String key}) =>
      api.postIdempotent('/match-energy/drink', anahtar: key, govde: {'expected_gems': expectedGems});

  Future<Map<String, dynamic>> drink({required String key}) =>
      api.postIdempotent('/items/energy_drink/use', anahtar: key, govde: const {'target': {}});
}

String matchEnergyError(AppException e) => switch (e.technicalDetail) {
  'not_enough_gems' => 'Yeterli elmas yok.'.tr,
  'gem_cost_changed' => 'Fiyat değişti. Yeni fiyatı kontrol et.'.tr,
  'item_stack_full' => 'Çantan enerji içeceğiyle dolu.'.tr,
  'energy_full' => 'Enerjin zaten dolu.'.tr,
  'not_enough_items' => 'Çantanda enerji içeceği yok.'.tr,
  'daily_limit' => 'Bugünkü içecek hakkın bitti. Yarın tekrar kullanabilirsin.'.tr,
  _ => e.message,
};

/// Enerjinin tek kaynağı: ana sayfa, maça hazırlık, mağaza ve maç sonu
/// aynı nesneyi dinler.
class MatchEnergyController extends ChangeNotifier {
  final MatchEnergyApi _api;
  final SessionManager? _session;

  MatchEnergyController(this._api, {SessionManager? session})
    // ignore: prefer_initializing_formals
    : _session = session {
    _userId = session?.user?.id;
    session?.addListener(_onSession);
  }

  String? _userId;
  MatchEnergy? _state;
  Duration _clockOffset = Duration.zero;
  Timer? _refill;
  bool _disposed = false;

  /// Yüklenmediyse ya da özellik kapalıysa null: hiçbir şey gösterilmez
  MatchEnergy? get value => (_state?.enabled ?? false) ? _state : null;

  bool _busy = false;
  bool get busy => _busy;
  String? _error;
  String? get error => _error;
  String? _info;
  String? get info => _info;

  /// Sonucu belli olmayan (ağ hatası) istek aynı anahtarla yeniden denenir
  final Map<String, String> _keys = {};

  /// Bir sonraki enerjiye kalan süre (cihaz saati yanlış olsa da doğru)
  Duration? get untilNext {
    final n = value?.nextAt;
    if (n == null) return null;
    final d = n.difference(DateTime.now().add(_clockOffset));
    return d.isNegative ? Duration.zero : d;
  }

  void _onSession() {
    final id = _session?.user?.id;
    if (id == _userId) return;
    // Başka hesabın enerjisi görünmesin
    _userId = id;
    _state = null;
    _error = null;
    _info = null;
    _keys.clear();
    _refill?.cancel();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _apply(MatchEnergy e) {
    _state = e;
    _clockOffset = e.serverTime.difference(DateTime.now());
    _refill?.cancel();
    final kalan = untilNext;
    if (kalan != null && !_disposed) {
      _refill = Timer(kalan + const Duration(seconds: 1), () {
        if (hasListeners) refresh();
      });
    }
  }

  Future<void> refresh() async {
    final kim = _userId;
    final r = await Result.guard(_api.status);
    final j = r.dataOrNull;
    // Hata sessizdir: eski değer kalır, maçı yine sunucu denetler
    if (j == null || _disposed || kim != _userId) return;
    _apply(MatchEnergy.fromJson(j));
    _notify();
  }

  void clearMessages() {
    _error = null;
    _info = null;
  }

  Future<bool> buyDrink() async {
    final e = value;
    if (e == null) return false;
    return _run('buy:${e.drinks}', (k) => _api.buyDrink(e.drinkGems, key: k), (j) async {
      _apply(MatchEnergy.fromJson(j));
      _info = 'Enerji içeceği çantana eklendi.'.tr;
      final u = _session?.user;
      if (u != null) {
        await _session!.updateUser(
          u.copyWith(
            gems: (j['gems_after'] as num?)?.toInt() ?? u.gems,
            paidGems: (j['paid_gems_after'] as num?)?.toInt() ?? u.paidGems,
          ),
        );
      }
    });
  }

  Future<bool> drink() async {
    final e = value;
    if (e == null) return false;
    return _run('drink:${e.drinks}:${e.drinksToday}', (k) => _api.drink(key: k), (j) async {
      await refresh();
      _info = 'Maç enerjin {p} oldu.'.trArgs({'p': j['match_energy'] ?? value?.energy ?? ''});
    });
  }

  Future<bool> _run(
    String action,
    Future<Map<String, dynamic>> Function(String key) call,
    Future<void> Function(Map<String, dynamic>) onOk,
  ) async {
    if (_busy) return false;
    _busy = true;
    clearMessages();
    _notify();
    final kim = _userId;
    final key = _keys.putIfAbsent(action, ApiClient.newIdempotencyKey);
    final r = await Result.guard(() => call(key));
    final err = r.errorOrNull;
    if (kim != _userId) {
      _busy = false;
      return false;
    }
    if (err != null) {
      if (err.type != AppErrorType.network) _keys.remove(action);
      _error = matchEnergyError(err);
      if (err.technicalDetail == 'gem_cost_changed') await refresh();
    } else {
      _keys.remove(action);
      await onOk(r.dataOrNull!);
    }
    _busy = false;
    _notify();
    return err == null;
  }

  @override
  void dispose() {
    _disposed = true;
    _refill?.cancel();
    _session?.removeListener(_onSession);
    super.dispose();
  }
}
