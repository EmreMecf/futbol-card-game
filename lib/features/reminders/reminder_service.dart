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
class ReminderService extends ChangeNotifier with WidgetsBindingObserver {
  static const _keyEnabled = 'hatirlatma_acik';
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
  bool _enabled = false;

  /// Bildirim kurma ve silme sırayla yapılır (hızlı çık-gir)
  Future<void> _queue = Future.value();

  bool get isSupported => _gateway.isSupported;
  bool get enabled => _enabled;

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
    _enabled = store.getBool(_keyEnabled) ?? false;
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSession);
    _energy.addListener(_onEnergy);
    if (_enabled) await _onReturn();
  }

  /// Oyuncuya sorulsun mu? En çok iki kez, aralarında en az yedi gün.
  bool get shouldOffer {
    final store = _store;
    if (!isSupported || store == null || _enabled) return false;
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
    _enabled = on;
    notifyListeners();
    await _store?.setBool(_keyEnabled, on);
    if (!on) await _replace(const []);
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
    _userId = _session.userId;
    _facts = const ReminderFacts();
    _store?.remove(_keyFacts).ignore();
    _replace(const []).ignore();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_enabled) return;
    if (state == AppLifecycleState.paused && _session.isSignedIn) {
      _replace(planReminders(_facts, clock.now())).ignore();
    } else if (state == AppLifecycleState.resumed) {
      _onReturn().ignore();
    }
  }

  /// Oyuncu izni telefonun ayarlarından kapattıysa düğme açık görünmesin
  Future<void> _onReturn() async {
    await _replace(const []);
    try {
      if (await _gateway.isAllowed()) return;
    } catch (_) {
      return;
    }
    _enabled = false;
    await _store?.setBool(_keyEnabled, false);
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
