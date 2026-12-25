import '../error/app_exception.dart';
import '../utils/result.dart';
import 'api_client.dart';

/// Tek seferlik işlem: kart harcayan ya da altın düşen istek (takas, paket).
///
/// Bir kullanıcı niyeti ([run]'daki `intent`) tek istek anahtarı alır ve kesin
/// cevap gelene kadar o anahtarı korur. Bağlantı koptuğunda ya da sunucu 5xx
/// döndüğünde işlemin yapılıp yapılmadığı BİLİNMEZ; aynı anahtarla sorulur ve
/// sunucu işlem yapıldıysa ilk sonucu döner (112), yapılmadıysa şimdi yapar.
///
/// Anahtar bellektedir: uygulama kapanırsa kaybolur. O durumda envanter ve
/// bakiye sunucudan yeniden yüklenir.
class OnceOperation {
  /// Belirsiz sonuçta otomatik tekrar beklemesi (test için ayarlanır)
  final Duration retryDelay;

  OnceOperation({this.retryDelay = const Duration(seconds: 2)});

  String? _niyet;
  String? _anahtar;

  /// Son isteğin sonucu hâlâ bilinmiyor mu?
  bool get isUncertain => _anahtar != null;

  void reset() => _niyet = _anahtar = null;

  Future<Result<T>> run<T>(
    String intent,
    Future<Result<T>> Function(String key) call, {
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return Failure<T>(AppException.unauthorized());
    if (_niyet != intent) reset();
    _niyet = intent;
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
    if (!_belirsiz(sonuc)) reset();
    return sonuc;
  }

  static bool _belirsiz(Result<Object?> r) =>
      const {AppErrorType.network, AppErrorType.server}.contains(r.errorOrNull?.type);
}
