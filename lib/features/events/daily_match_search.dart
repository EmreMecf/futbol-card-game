import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/auth/session_manager.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/result.dart';
import 'daily_match.dart';

/// Arama maç bulmadan neden bitti?
enum DailySearchEnd {
  /// Bağlantı yok ya da sunucu uzun süre cevap vermedi
  offline,

  /// Etkinlik kapandı
  closed,

  /// Sunucu aramayı bitirdi: gün değişti (123)
  dayChanged,
}

/// GÜNÜN MAÇI RAKİP ARAMASI.
///
///   * Arama düğmeye basıldığı AN başlar: ilk cevap gelmeden de vazgeçilir.
///   * Bekleme süresini (20 sn) ve bota geçişi sunucu belirler; burada yalnız
///     sunucu susarsa oyuncuyu bekletmeyen üst sınırlar vardır.
///   * Her aramanın kendi kimliği vardır. Biten aramanın geç gelen cevabı
///     yeni aramayı etkilemez; sunucu da biten kimliği yeniden sıraya almaz.
///   * Vazgeçme cevabında maç varsa maç başlamıştır: oyuncu maça girer.
class DailyMatchSearch extends ChangeNotifier {
  final DailyMatchApi _api;
  final SessionManager? _session;
  final void Function(String matchId) onMatch;
  final void Function(DailySearchEnd reason) onEnd;

  DailyMatchSearch(this._api, {required this.onMatch, required this.onEnd, SessionManager? session})
    // ignore: prefer_initializing_formals
    : _session = session;

  static const pollEvery = Duration(seconds: 2);

  /// Bu sürede gelmeyen cevap kayıp sayılır
  static const replyTimeout = Duration(seconds: 10);

  /// Son cevaptan bu yana bu kadar geçtiyse bağlantı kopuktur
  static const offlineAfter = Duration(seconds: 20);

  /// Sunucu hep "bekle" dese de oyuncu bundan uzun bekletilmez
  static const limit = Duration(seconds: 60);

  String? _id;
  String? _day;
  bool Function() _sameSession = () => true;
  late DateTime _startedAt;
  DateTime? _answeredAt;
  Timer? _timer;
  bool _disposed = false;

  /// Arama sürüyor mu? Düğmeye basıldığı andan sonuca kadar.
  bool get active => _id != null;

  /// Maç bulundu, ekran değişiyor: aynı karedeki ikinci dokunuş yeni arama açmaz
  bool _matched = false;
  bool get busy => active || _matched;

  /// [day] ekranda kuralı görünen gündür
  void start({String? day}) {
    if (busy || _disposed) return;
    final id = _id = ApiClient.newIdempotencyKey();
    _day = day;
    _sameSession = _session?.captureSession() ?? () => true;
    _startedAt = clock.now();
    _answeredAt = null;
    notifyListeners();
    unawaited(_ask(id));
  }

  /// Oyuncu vazgeçti, ekrandan çıktı ya da uygulama arka plana geçti
  void cancel() {
    final id = _stop();
    if (id != null) unawaited(_sendCancel(id));
  }

  /// Aramayı burada bitirir ve kimliğini döner
  String? _stop() {
    final id = _id;
    _timer?.cancel();
    _id = null;
    if (id != null && !_disposed) notifyListeners();
    return id;
  }

  void _enter(String match) {
    _matched = true;
    onMatch(match);
  }

  Future<void> _ask(String id) async {
    // Başka hesabın adına aranmaz
    if (!_sameSession()) {
      _stop();
      return;
    }
    final asked = clock.now();
    final r = await Result.guard(
      () => _api.start(id, day: _day).timeout(replyTimeout, onTimeout: () => throw AppException.network()),
    );
    if (_id != id) return;
    if (!_sameSession()) {
      _stop();
      return;
    }
    final found = r.dataOrNull;
    final now = clock.now();
    if (found != null) {
      if (found.matchId case final match?) {
        _stop();
        return _enter(match);
      }
      if (found.status == MatchmakingStatus.cancelled) {
        _stop();
        return onEnd(DailySearchEnd.dayChanged);
      }
      _answeredAt = now;
    } else if (r.errorOrNull?.type == AppErrorType.gameRule) {
      _stop();
      return onEnd(DailySearchEnd.closed);
    }
    // Hiç cevap alınamadan gelen hata hemen gösterilir; arama sürerken kısa
    // kopma aramayı bitirmez
    final answered = _answeredAt;
    final offline = found == null && (answered == null || now.difference(answered) >= offlineAfter);
    if (offline || now.difference(_startedAt) >= limit) {
      // İstek sunucuya ulaşmış olabilir: kapıda unutulmuş arama kalmasın
      cancel();
      return onEnd(DailySearchEnd.offline);
    }
    // Aralık istekten isteğe sayılır: yavaş ağda oyuncu "gitmiş" görünmesin
    final left = found == null ? pollEvery : pollEvery - now.difference(asked);
    _timer = Timer(left.isNegative ? Duration.zero : left, () => _ask(id));
  }

  /// Ulaşmazsa iki kez daha denenir; o arada kayıt sunucuda 6 saniyede eskir
  Future<void> _sendCancel(String id) async {
    final same = _sameSession;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!same()) return;
      final r = await Result.guard(() => _api.cancel(id).timeout(replyTimeout, onTimeout: () => throw AppException.network()));
      if (r.dataOrNull case final done?) {
        // Yeni arama sürüyorsa süren maçı onun cevabı bildirir
        if (done.matchId case final match? when !busy && !_disposed && same()) _enter(match);
        return;
      }
      if (r.errorOrNull?.type != AppErrorType.network) return;
      await Future<void>.delayed(pollEvery);
    }
  }

  @override
  void dispose() {
    cancel();
    _disposed = true;
    super.dispose();
  }
}
