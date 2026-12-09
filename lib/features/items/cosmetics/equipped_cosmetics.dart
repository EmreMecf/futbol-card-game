import 'package:flutter/foundation.dart';

import '../../../core/di/injection.dart';
import '../../../core/auth/session_manager.dart';
import '../domain/items_repository.dart';

/// EKONOMİ V2 (FAZ 6) — oyuncunun GİYDİĞİ kozmetikler (yuva -> slug).
///
/// Sunucudaki `user_equipped` tablosunun istemci kopyası. Envanterde
/// giy/çıkar yapılınca ve ana sayfa açılınca güncellenir. Servis kayıtlı
/// değilse (testler) ya da ekonomi kapalıysa hiçbir kozmetik çizilmez.
///
/// Kozmetikler yalnız görseldir; maçta güç vermez (K1).
class EquippedCosmetics extends ChangeNotifier {
  final ItemsRepository _repository;
  EquippedCosmetics(this._repository);

  Map<String, String> _giyilen = const {};
  int _revision = 0;
  Map<String, String> get equipped => _giyilen;

  /// Kayıtlı servis (yoksa null)
  static EquippedCosmetics? get current =>
      getIt.isRegistered<EquippedCosmetics>() ? getIt<EquippedCosmetics>() : null;

  String? get avatar => _giyilen['avatar'];
  String? get frame => _giyilen['frame'];
  String? get kit => _giyilen['kit'];
  String? get cardSkin => _giyilen['card_skin'];
  String? get arena => _giyilen['arena'];
  String? get victory => _giyilen['victory'];
  String? get character => _giyilen['character'];
  String? get badge => _giyilen['badge'];
  String? get cardBack => _giyilen['card_back'];
  String? get stadium => _giyilen['stadium'];
  String? get goal => _giyilen['goal'];
  String? get intro => _giyilen['intro'];
  String? get reveal => _giyilen['reveal'];

  Future<void> refresh() async {
    final revision = ++_revision;
    final session = getIt.isRegistered<SessionManager>() ? getIt<SessionManager>() : null;
    final userId = session?.userId;
    if (session != null && userId == null) return;
    final e = (await _repository.fetchInventory()).dataOrNull;
    if (e == null || revision != _revision || session?.userId != userId) return;
    apply(e.enabled ? e.equipped : const {});
  }

  void apply(Map<String, String> giyilen) {
    _revision++;
    if (mapEquals(giyilen, _giyilen)) return;
    _giyilen = Map.unmodifiable(giyilen);
    notifyListeners();
  }

  /// Oturum kapanınca
  void clear() => apply(const {});
}
