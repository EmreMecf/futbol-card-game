import '../error/app_exception.dart';
import '../utils/result.dart';
import 'api_client.dart';
import 'pending_operations.dart';

/// Tek seferlik işlem: kart harcayan ya da altın düşen istek (takas, paket).
///
/// Bir kullanıcı niyeti ([run]'daki `intent`) tek istek anahtarı alır ve kesin
/// cevap gelene kadar o anahtarı korur. Bağlantı koptuğunda ya da sunucu 5xx
/// döndüğünde işlemin yapılıp yapılmadığı BİLİNMEZ; aynı anahtarla sorulur ve
/// sunucu işlem yapıldıysa ilk sonucu döner (112), yapılmadıysa şimdi yapar.
///
/// [pending] verilirse anahtar cihazda da saklanır: uygulama kapansa, ekran
/// kapansa ya da araya başka işlem girse de aynı niyet aynı anahtarla sürer.
/// Verilmezse anahtar bellektedir (takas: harcanan kartlar zaten geri gelmez).
class OnceOperation {
  /// Belirsiz sonuçta otomatik tekrar beklemesi (test için ayarlanır)
  final Duration retryDelay;

  final PendingOperations? pending;

  OnceOperation({this.retryDelay = const Duration(seconds: 2), this.pending});

  String? _niyet;
  String? _anahtar;

  /// Son isteğin sonucu hâlâ bilinmiyor mu?
  bool get isUncertain => _anahtar != null;

  void reset() => _niyet = _anahtar = null;

  /// [key] ile giden işlemin sonucu başka yoldan öğrenildi (sipariş sorgusu):
  /// kayıt silinir ve sonraki istek YENİ anahtar alır. Bellekteki başka bir
  /// anahtara dokunulmaz.
  Future<void> settle(String key) async {
    if (_anahtar == key) reset();
    await pending?.remove(key);
  }

  Future<Result<T>> run<T>(
    String intent,
    Future<Result<T>> Function(String key) call, {
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return Failure<T>(AppException.unauthorized());
    if (_niyet != intent) reset();
    _niyet = intent;
    final kayit = pending;
    if (_anahtar == null && kayit != null) {
      final eski = (await kayit.of(intent))?.key;
      final yeni = eski ?? ApiClient.newIdempotencyKey();
      // Kayıt istekten ÖNCE yazılır: istek yoldayken uygulama kapanabilir
      if (eski == null) await kayit.save(intent, yeni);
      if (!isCurrent()) {
        // İstek hiç gönderilmedi
        if (eski == null) await kayit.remove(yeni);
        return Failure<T>(AppException.unauthorized());
      }
      _anahtar = yeni;
    }
    final anahtar = _anahtar ??= ApiClient.newIdempotencyKey();

    // İlk istek ile ağ hatası sonrası tekrar ayrı HTTP istekleridir.
    // İkinci isteği yeni oturuma taşımamak için tekrar öncesi de denetle.
    bool gecerli() => _anahtar == anahtar && isCurrent();
    var sonuc = await call(anahtar);
    if (gecerli() && _belirsiz(sonuc)) {
      await Future<void>.delayed(retryDelay);
      if (gecerli()) sonuc = await call(anahtar);
    }
    if (!gecerli()) {
      if (_anahtar == anahtar) reset();
      return Failure<T>(AppException.unauthorized());
    }
    if (!_belirsiz(sonuc)) {
      reset();
      await kayit?.remove(anahtar);
    }
    return sonuc;
  }

  static bool _belirsiz(Result<Object?> r) =>
      const {AppErrorType.network, AppErrorType.server}.contains(r.errorOrNull?.type) ||
      // İlk istek sunucuda hâlâ işleniyor
      r.errorOrNull?.technicalDetail == 'idempotency_in_progress';
}
