import 'package:material_ui/material_ui.dart' show AppLifecycleState, WidgetsBinding;

/// Uygulama ön planda mı? Yaşam döngüsü bilinmiyorsa (test, ilk kare) evet sayılır
bool appInForeground() {
  final s = WidgetsBinding.instance.lifecycleState;
  return s == null || s == AppLifecycleState.resumed;
}

/// İSTEMCİ TARAFI PvP KORUMASI (Görev 1): canlı bir maç ekranı varken
/// reklam açılmaz. Sunucu aynı kuralı ayrıca uygular (oturum açarken ve
/// "shown" anında); bu yalnız ikinci kilittir.
abstract final class ActiveMatchGuard {
  static final Set<Object> _canli = {};

  /// [owner] (maç ekranının modeli) canlı maç durumunu bildirir
  static void set(Object owner, bool live) => live ? _canli.add(owner) : _canli.remove(owner);

  static bool get active => _canli.isNotEmpty;
}