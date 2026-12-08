import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/di/injection.dart';
import '../../../core/utils/result.dart';

/// BAŞKA OYUNCULARIN profil çerçeveleri (yalnız görsel kimlik).
///
/// Ekranda görünen oyuncular aynı karede toplanıp TEK istekle sorulur
/// (`GET /api/social/frames`), sonuç [ttl] kadar saklanır. İstek başarısız
/// olursa çerçevesiz çizilir; süre dolmadan yeniden denenmez.
class PlayerFrames extends ChangeNotifier {
  PlayerFrames(this._fetch, {this.ttl = const Duration(minutes: 5), DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final Future<Map<String, dynamic>> Function(List<String> ids) _fetch;
  final Duration ttl;
  final DateTime Function() _now;

  static PlayerFrames? get current => getIt.isRegistered<PlayerFrames>() ? getIt<PlayerFrames>() : null;

  final _cerceve = <String, String>{};
  final _avatars = <String, String>{};
  String? avatarOf(String userId) {
    frameOf(userId);
    return _avatars[userId];
  }
  final _soruldu = <String, DateTime>{};
  final _bekleyen = <String>{};
  bool _planli = false;

  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  /// Bilinen çerçeve; gerekirse arka planda sorar
  String? frameOf(String userId) {
    final son = _soruldu[userId];
    if (_uuid.hasMatch(userId) && (son == null || _now().difference(son) >= ttl)) {
      _soruldu[userId] = _now();
      _bekleyen.add(userId);
      if (!_planli) {
        _planli = true;
        scheduleMicrotask(_gonder);
      }
    }
    return _cerceve[userId];
  }

  Future<void> _gonder() async {
    _planli = false;
    final hepsi = _bekleyen.toList();
    _bekleyen.clear();
    var degisti = false;
    for (var i = 0; i < hepsi.length; i += 100) {
      final dilim = hepsi.sublist(i, i + 100 > hepsi.length ? hepsi.length : i + 100);
      final j = (await Result.guard(() => _fetch(dilim))).dataOrNull;
      if (j == null) continue;
      final gelen = j['frames'] is Map ? j['frames'] as Map : const {};
      final avatars = j['avatars'] is Map ? j['avatars'] as Map : const {};
      for (final id in dilim) {
        final avatar = avatars[id]?.toString();
        if (_avatars[id] != avatar) {
          degisti = true;
          avatar == null ? _avatars.remove(id) : _avatars[id] = avatar;
        }
        final yeni = gelen[id]?.toString();
        if (_cerceve[id] == yeni) continue;
        degisti = true;
        yeni == null ? _cerceve.remove(id) : _cerceve[id] = yeni;
      }
    }
    if (degisti) notifyListeners();
  }

  /// Oturum kapanınca
  void clear() {
    _cerceve.clear();
    _avatars.clear();
    _soruldu.clear();
    _bekleyen.clear();
    notifyListeners();
  }
}
