// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;
import 'package:shared_models/shared_models.dart';

import '../../core/utils/result.dart';
import 'emote_api.dart';
import 'emote_assets.dart';

/// Ekranda gösterilen bir emoji (her gösterimde yeni [id]: animasyon baştan)
class EmoteBubble {
  final String slug;
  final int id;
  const EmoteBubble(this.slug, this.id);
}

/// MAÇ İÇİ EMOJİ.
///
///   * Maç durumuna, sıraya, süreye ve sonuca dokunmaz; yalnız gösterim.
///   * Var olan WebSocket kullanılır; yalnız emoji kimliği gider gelir.
///   * Kurallar sunucuda; buradaki bekleme yalnız düğmeyi kilitler.
///   * Her oyuncu için aynı anda TEK animasyon (yenisi eskisinin yerine).
///   * Rakip susturulabilir; ayarlardan emojiler tamamen kapatılabilir.
class MatchEmoteController extends ChangeNotifier {
  MatchEmoteController({
    required this.matchId,
    required this.myUserId,
    required Stream<RealtimeEvent> events,
    required bool Function(Map<String, dynamic>) send,
    required Future<Map<String, dynamic>> Function() load,
    required bool Function() visible,
    Stream<bool>? connection,
  }) : _send = send,
       _load = load,
       _gorunur = visible {
    _abonelik = events.listen(_olay);
    _baglanti = connection?.listen(_baglantiDegisti);
  }

  final String matchId;
  final String? myUserId;
  final bool Function(Map<String, dynamic>) _send;
  final Future<Map<String, dynamic>> Function() _load;

  /// Oyuncunun "maçta emojiler" ayarı
  final bool Function() _gorunur;

  late final StreamSubscription<RealtimeEvent> _abonelik;
  StreamSubscription<bool>? _baglanti;
  bool _yuklendi = false;
  EmoteOverview _veri = const EmoteOverview();

  /// Düğme gösterilsin mi: sunucu açık, oyuncu kapatmamış, deste dolu
  bool get available => _veri.enabled && _gorunur() && deck.isNotEmpty;

  List<String> get deck => [
    for (final s in _veri.deck)
      if (emoteBundled(s)) s,
  ];

  bool _menu = false;
  bool get menuOpen => _menu;

  bool _susturuldu = false;
  bool get opponentMuted => _susturuldu;

  EmoteBubble? _benim;
  EmoteBubble? _rakibin;
  EmoteBubble? get myBubble => _benim;
  EmoteBubble? get opponentBubble => _rakibin;

  bool _bekliyor = false;

  /// Bekleme süresi dolmadan yeni emoji gönderilemez
  bool get coolingDown => _bekliyor;

  /// Son reddin sunucu kodu (menüde kısa uyarı)
  String? _red;
  String? get rejection => _red;

  String? _gonderilen;
  int _sayac = 0;
  Timer? _benimSure, _rakipSure, _bekleme, _menuSure;
  bool _kapandi = false;

  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  Future<void> start() async {
    final j = (await Result.guard(_load)).dataOrNull;
    if (j == null || _kapandi) return;
    _yuklendi = true;
    _veri = EmoteOverview.fromJson(j);
    _bildir();
  }

  /// Kopunca menü kapanır ve yanıtı gelmeyecek istek unutulur; kopukken
  /// gelen emojiler kuyruklanmaz. Geri gelince ayarlar tazelenir (maç
  /// başında alınamadıysa düğme o zaman görünür).
  void _baglantiDegisti(bool bagli) {
    if (_kapandi) return;
    if (!bagli) {
      _gonderilen = null;
      _menuSure?.cancel();
      _menu = false;
      _bildir();
    } else {
      _red = null;
      start();
    }
  }

  /// Maç içi ayarlar sunucudan en az bir kez alındı mı
  bool get loaded => _yuklendi;

  void toggleMenu() {
    _menu = !_menu && available;
    _red = null;
    _menuSure?.cancel();
    // Açık unutulan menü kendiliğinden kapanır
    if (_menu) _menuSure = Timer(const Duration(seconds: 6), closeMenu);
    _bildir();
  }

  void closeMenu() {
    _menuSure?.cancel();
    if (!_menu) return;
    _menu = false;
    _bildir();
  }

  void toggleMute() {
    _susturuldu = !_susturuldu;
    if (_susturuldu) {
      _rakipSure?.cancel();
      _rakibin = null;
    }
    _bildir();
  }

  /// Tek dokunuş: gönderir ve menüyü kapatır. Gösterim sunucu onayıyla.
  bool send(String slug) {
    if (!available || _bekliyor || !deck.contains(slug)) return false;
    if (!_send({'type': 'emote_send', 'match_id': matchId, 'emote_id': slug})) {
      _red = 'offline';
      _bildir();
      return false;
    }
    _gonderilen = slug;
    _red = null;
    _bekle(_veri.cooldown);
    closeMenu();
    _bildir();
    return true;
  }

  void _bekle(Duration sure) {
    _bekleme?.cancel();
    _bekliyor = true;
    _bekleme = Timer(sure, () {
      _bekliyor = false;
      _bildir();
    });
  }

  void _olay(RealtimeEvent e) {
    if (e.matchId != matchId) return;
    if (e.type == RealtimeEventType.emoteAck) {
      if (e.ok == true) {
        final s = e.emoteId ?? _gonderilen;
        if (s != null) _goster(s, mine: true);
      } else {
        _red = e.code;
        final ms = e.retryAfterMs;
        if (ms != null && ms > 0) {
          _bekle(Duration(milliseconds: ms));
        } else {
          _bekleme?.cancel();
          _bekliyor = false;
        }
        _bildir();
      }
    } else if (e.type == RealtimeEventType.emoteReceived) {
      if (e.userId == myUserId || _susturuldu || !_gorunur() || !emoteBundled(e.emoteId)) return;
      _goster(e.emoteId!, mine: false);
    }
  }

  void _goster(String slug, {required bool mine}) {
    if (!emoteBundled(slug) || _kapandi) return;
    final b = EmoteBubble(slug, ++_sayac);
    if (mine) {
      _benimSure?.cancel();
      _benim = b;
      _benimSure = Timer(_veri.display, () {
        _benim = null;
        _bildir();
      });
    } else {
      _rakipSure?.cancel();
      _rakibin = b;
      _rakipSure = Timer(_veri.display, () {
        _rakibin = null;
        _bildir();
      });
    }
    _bildir();
  }

  @override
  void dispose() {
    _kapandi = true;
    _abonelik.cancel();
    _baglanti?.cancel();
    for (final t in [_benimSure, _rakipSure, _bekleme, _menuSure]) {
      t?.cancel();
    }
    super.dispose();
  }
}
