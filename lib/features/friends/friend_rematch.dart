import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import 'friend_room_view_model.dart' show friendRoomErrorText;

/// Rövanşın durumu (102). Sunucu belirler; istemci yalnız gösterir.
enum RematchStatus {
  /// Rövanş yok: panel çizilmez (kapalı anahtar, eski sunucu, geçmiş maç)
  hidden,

  /// İstenebilir
  open,

  /// İstek bekliyor
  pending,

  /// İstek cevapsız kaldı; yeniden istenebilir
  expired,

  /// Biri reddetti, vazgeçti ya da ekrandan ayrıldı
  closed,

  /// Maçın üstünden beş dakika geçti
  timeout,

  /// Üç maç oynandı
  seriesOver,

  /// Yeni maç kuruldu
  started;

  /// Durum değişebilir: sorulmaya devam edilir
  bool get live => this == open || this == pending || this == expired;
}

class FriendRematch {
  final RematchStatus status;

  /// Bitenin serideki sırası (1–3)
  final int game;
  final int maxGames;
  final int wins, losses, draws;
  final String opponent;

  /// Son işi (istek ya da kapatma) ben mi yaptım
  final bool mine;
  final bool opponentHere;
  final int secondsLeft;
  final String? matchId;

  const FriendRematch({
    this.status = RematchStatus.hidden,
    this.game = 1,
    this.maxGames = 3,
    this.wins = 0,
    this.losses = 0,
    this.draws = 0,
    this.opponent = '',
    this.mine = false,
    this.opponentHere = false,
    this.secondsLeft = 0,
    this.matchId,
  });

  factory FriendRematch.fromJson(Map<String, dynamic> j) {
    if (j['open'] != true) return const FriendRematch();
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    final seri = (j['series'] as Map?) ?? const {};
    return FriendRematch(
      status: switch (j['status']) {
        'open' => RematchStatus.open,
        'pending' => RematchStatus.pending,
        'expired' => RematchStatus.expired,
        'closed' => RematchStatus.closed,
        'timeout' => RematchStatus.timeout,
        'series_over' => RematchStatus.seriesOver,
        'started' => RematchStatus.started,
        _ => RematchStatus.hidden,
      },
      game: n(j['game']),
      maxGames: n(j['max_games']),
      wins: n(seri['wins']),
      losses: n(seri['losses']),
      draws: n(seri['draws']),
      opponent: j['opponent']?.toString() ?? '',
      mine: j['mine'] == true,
      opponentHere: j['opponent_here'] == true,
      secondsLeft: n(j['seconds_left']),
      matchId: j['match_id']?.toString(),
    );
  }
}

/// Sunucu uçları (testlerde sahtesi verilir)
abstract interface class FriendRematchGateway {
  Future<FriendRematch> state();

  /// İste ya da karşı tarafın isteğini kabul et
  Future<FriendRematch> request();

  /// Reddet, vazgeç ya da ekrandan ayrıl
  Future<FriendRematch> close();
}

class FriendRematchApi implements FriendRematchGateway {
  final ApiClient api;
  final String matchId;
  FriendRematchApi(this.api, this.matchId);

  String get _yol => '/match/$matchId/rematch';

  @override
  Future<FriendRematch> state() async => FriendRematch.fromJson(await api.get(_yol));
  @override
  Future<FriendRematch> request() async => FriendRematch.fromJson(await api.post(_yol));
  @override
  Future<FriendRematch> close() async => FriendRematch.fromJson(await api.post('$_yol/close'));
}

/// SONUÇ EKRANINDAKİ RÖVANŞ
///
/// Durum 2 saniyede bir sorulur; bu soru oyuncunun hâlâ ekranda olduğunu da
/// bildirir. Geçici ağ hatası isteği düşürmez. Yeni maç kurulunca
/// [onStarted] bir kez çağrılır.
class FriendRematchController extends ChangeNotifier {
  FriendRematchController(this._api, {required this.onStarted, this.pollEvery = const Duration(seconds: 2)});

  final FriendRematchGateway _api;
  final void Function(String matchId) onStarted;
  final Duration pollEvery;

  FriendRematch? _state;
  FriendRematch? get state => _state;

  bool _busy = false;
  bool get busy => _busy;

  bool _offline = false;

  /// Son soru sunucuya ulaşmadı
  bool get offline => _offline;

  String? _error;
  String? get error => _error;

  Timer? _poll;
  bool _asking = false;
  bool _done = false;

  void start() {
    if (_done || _poll != null) return;
    _poll = Timer.periodic(pollEvery, (_) => refresh());
    unawaited(refresh());
  }

  Future<void> refresh() async {
    if (_done || _busy || _asking) return;
    _asking = true;
    try {
      final s = await _api.state();
      // Bu sırada düğmeye basıldıysa onun cevabı daha yenidir
      if (!_busy) _apply(s);
    } catch (e) {
      // Eski sunucu rövanşı bilmez: boşuna sorulmaz
      if (_state == null && e is AppException && (e.type == AppErrorType.gameRule || e.type == AppErrorType.unknown)) return _stop();
      if (!_done && !_busy) {
        _offline = true;
        notifyListeners();
      }
    } finally {
      _asking = false;
    }
  }

  Future<void> request() => _act(_api.request);
  Future<void> decline() => _act(_api.close);

  Future<void> _act(Future<FriendRematch> Function() istek) async {
    if (_busy || _done) return;
    _busy = true;
    _error = null;
    notifyListeners();
    FriendRematch? sonuc;
    try {
      sonuc = await istek();
    } catch (e) {
      _error = friendRoomErrorText(e);
    }
    _busy = false;
    if (_done) return;
    if (sonuc != null) return _apply(sonuc);
    notifyListeners();
    // İstek sunucuya ulaşıp cevabı kaybolmuş olabilir: gerçek durum sorulur
    await refresh();
  }

  void _apply(FriendRematch s) {
    if (_done) return;
    // Hata yazısı, durum değişene kadar kalır
    if (_state?.status != s.status) _error = null;
    _state = s;
    _offline = false;
    if (!s.status.live) _stop();
    notifyListeners();
    final id = s.matchId;
    if (s.status == RematchStatus.started && id != null) onStarted(id);
  }

  void _stop() {
    _done = true;
    _poll?.cancel();
  }

  /// Oyuncu ekrandan ayrılıyor: rakip boşuna beklemesin
  void leave() {
    if (_done) return;
    _stop();
    unawaited(_api.close().then<void>((_) {}, onError: (_) {
      // İletilemezse istek 60 saniyede kendiliğinden kapanır
    }));
  }

  @override
  void dispose() {
    leave();
    super.dispose();
  }
}
