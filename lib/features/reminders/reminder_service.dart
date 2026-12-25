import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart' show AppLifecycleState, ChangeNotifier, WidgetsBinding, WidgetsBindingObserver;
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/session_manager.dart';
import '../../core/utils/logger.dart';
import '../energy/match_energy.dart';
import 'reminder_gateway.dart';
import 'reminder_plan.dart';

/// HATIRLATMALAR — oyuncu izin verdiyse uygulamadan çıkarken kurulur,
/// geri dönünce hepsi silinir (oyundayken bildirim gelmez).
///
/// Bilgiler ekranların zaten çektiği cevaplardan toplanır; ek istek atılmaz.
/// Cihazda saklanır: uygulama açılıp ağ gelmeden kapatılırsa sandık haberi
/// kaybolmaz. Hesap değişince önceki oyuncunun bilgisi silinir.
///
/// GEÇMİŞ: telefon hangi bildirimin gösterildiğini güvenilir biçimde söylemez.
/// Bu yüzden kurulan anlar oyuncuya özel saklanır; dönüşte vakti gelmiş olan
/// GÖSTERİLMİŞ sayılır, gelmemiş olan iptal edilmiştir ve sayılmaz. Günde iki
/// sınırı böylece uygulama her açıldığında baştan başlamaz.
///
/// Oyuncunun tercihi ile telefonun izni ayrıdır: izin kapanınca bildirim
/// kurulmaz ama tercih durur; izin geri gelince kendiliğinden sürer.
class ReminderService extends ChangeNotifier with WidgetsBindingObserver {
  static const _keyEnabled = 'hatirlatma_acik';
  static const _keyHistory = 'hatirlatma_gecmis';
  static const _historyAge = Duration(days: 2);
  static const _keyFacts = 'hatirlatma_bilgi';
  static const _keyOffers = 'hatirlatma_soru_sayisi';
  static const _keyLastOffer = 'hatirlatma_son_soru';
  static const _maxOffers = 2;

  final ReminderGateway _gateway;
  final SessionManager _session;
  final MatchEnergyController _energy;

  ReminderService(this._gateway, this._session, this._energy);

  SharedPreferences? _store;
  ReminderFacts _facts = const ReminderFacts();
  String? _userId;

  /// Oyuncunun tercihi ve telefonun izni
  bool _wanted = false;
  bool _allowed = true;

  /// Bildirim kurma ve silme sırayla yapılır (hızlı çık-gir)
  Future<void> _queue = Future.value();

  bool get isSupported => _gateway.isSupported;
  bool get enabled => _wanted && _allowed;

  /// Oturum yüklendikten sonra bir kez çağrılır
  Future<void> start() async {
    if (!isSupported) return;
    final store = _store = await SharedPreferences.getInstance();
    _userId = _session.userId;
    final saved = store.getString(_keyFacts);
    if (saved != null) {
      try {
        final j = jsonDecode(saved) as Map<String, dynamic>;
        if (_userId != null && j['user'] == _userId) _facts = ReminderFacts.fromJson(j);
      } catch (_) {
        // Bozuk kayıt: boş başlanır, ekranlar yeniden doldurur
      }
    }
    // Tercih eskiden hesaptan bağımsızdı: açık olan hesaba bir kez aktarılır
    final legacy = store.getBool(_keyEnabled);
    if (legacy != null && _userId != null) {
      await store.setBool('$_keyEnabled:$_userId', legacy);
      await store.remove(_keyEnabled);
    }
    _loadWanted();
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSession);
    _energy.addListener(_onEnergy);
    if (_wanted) await _onReturn();
  }

  void _loadWanted() => _wanted = _userId != null && (_store?.getBool('$_keyEnabled:$_userId') ?? false);

  /// Oyuncuya sorulsun mu? En çok iki kez, aralarında en az yedi gün.
  bool get shouldOffer {
    final store = _store;
    if (!isSupported || store == null || _wanted) return false;
    if ((store.getInt(_keyOffers) ?? 0) >= _maxOffers) return false;
    final last = DateTime.tryParse(store.getString(_keyLastOffer) ?? '');
    return last == null || clock.now().difference(last) >= const Duration(days: 7);
  }

  Future<void> markOffered() async {
    await _store?.setInt(_keyOffers, (_store?.getInt(_keyOffers) ?? 0) + 1);
    await _store?.setString(_keyLastOffer, clock.now().toIso8601String());
  }

  /// Açarken telefon izni istenir. Telefon izin vermediyse false döner.
  Future<bool> setEnabled(bool on) async {
    if (on) {
      try {
        if (!await _gateway.requestPermission()) return false;
      } catch (e) {
        AppLogger.error('Bildirim izni alınamadı', error: e);
        return false;
      }
    }
    _wanted = on;
    if (on) _allowed = true;
    notifyListeners();
    if (_userId != null) await _store?.setBool('$_keyEnabled:$_userId', on);
    if (!on) await _clear(_userId);
    return true;
  }

  void onChests(ChestInventory inventory) {
    final left = [for (final c in inventory.slots) ?c.remaining(inventory.serverTime)]..sort();
    _update(
      ReminderFacts(
        chestReadyAt: left.isEmpty ? null : clock.now().add(left.first),
        energyFullAt: _facts.energyFullAt,
        dailyFrom: _facts.dailyFrom,
      ),
    );
  }

  void onDaily(DailyStatus status) => _update(
    ReminderFacts(
      chestReadyAt: _facts.chestReadyAt,
      energyFullAt: _facts.energyFullAt,
      dailyFrom: !status.enabled ? null : (status.claimedToday ? status.nextResetAt?.toLocal() : clock.now()),
    ),
  );

  void _onEnergy() {
    final e = _energy.value;
    final next = _energy.untilNext;
    _update(
      ReminderFacts(
        chestReadyAt: _facts.chestReadyAt,
        energyFullAt: e == null || e.isFull || next == null
            ? null
            : clock.now().add(next + Duration(minutes: e.refillMinutes * (e.max - e.energy - 1))),
        dailyFrom: _facts.dailyFrom,
      ),
    );
  }

  void _update(ReminderFacts facts) {
    if (_store == null || _userId == null) return;
    _facts = facts;
    _store!.setString(_keyFacts, jsonEncode({...facts.toJson(), 'user': _userId})).ignore();
  }

  void _onSession() {
    if (_session.userId == _userId) return;
    // Kurulu bildirimler silinir; gösterilmiş olanlar eski hesabın kaydında kalır
    _clear(_userId).ignore();
    _userId = _session.userId;
    _facts = const ReminderFacts();
    _store?.remove(_keyFacts).ignore();
    _loadWanted();
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // GEÇMİŞ (oyuncuya özel): {"shown": [an...], "planned": [an...]}
  // ------------------------------------------------------------------
  /// Vakti gelmiş planı gösterilmişe çevirir, gerisini iptal sayar
  List<DateTime> _settle(String? user) {
    final store = _store;
    if (store == null || user == null) return const [];
    final now = clock.now();
    List<DateTime> shown = const [];
    try {
      final j = jsonDecode(store.getString('$_keyHistory:$user') ?? '{}') as Map<String, dynamic>;
      shown = [
        for (final k in ['shown', 'planned'])
          for (final t in j[k] as List? ?? const [])
            if (DateTime.tryParse('$t') case final at? when !at.isAfter(now) && now.difference(at) < _historyAge) at,
      ];
    } catch (_) {
      // Bozuk kayıt: boş geçmişle sürer
    }
    _saveHistory(user, shown, const []);
    return shown;
  }

  void _saveHistory(String user, List<DateTime> shown, List<Reminder> planned) {
    String iso(DateTime t) => t.toUtc().toIso8601String();
    _store
        ?.setString('$_keyHistory:$user', jsonEncode({'shown': [...shown.map(iso)], 'planned': [...planned.map((r) => iso(r.at))]}))
        .ignore();
  }

  Future<void> _clear(String? user) {
    _settle(user);
    return _replace(const []);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_wanted) return;
    final user = _userId;
    if (state == AppLifecycleState.paused && _session.isSignedIn && _allowed && user != null) {
      final shown = _settle(user);
      final plan = planReminders(_facts, clock.now(), past: shown);
      _saveHistory(user, shown, plan);
      _replace(plan).ignore();
    } else if (state == AppLifecycleState.resumed) {
      _onReturn().ignore();
    }
  }

  /// Oyuncu izni telefonun ayarlarından kapattıysa düğme açık görünmez;
  /// tercihi silinmez, izin geri verilince düğme yeniden açılır
  Future<void> _onReturn() async {
    await _clear(_userId);
    try {
      final allowed = await _gateway.isAllowed();
      if (allowed == _allowed) return;
      _allowed = allowed;
    } catch (_) {
      return;
    }
    notifyListeners();
  }

  /// Hata oyunu etkilemez: en kötü ihtimalle bildirim gelmez
  Future<void> _replace(List<Reminder> reminders) => _queue = _queue.then((_) async {
    try {
      await _gateway.replaceAll(reminders);
    } catch (e) {
      AppLogger.error('Hatırlatma kurulamadı', error: e);
    }
  });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSession);
    _energy.removeListener(_onEnergy);
    super.dispose();
  }
}
