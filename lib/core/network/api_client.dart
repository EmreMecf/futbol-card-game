import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:shared_models/shared_models.dart';

import '../auth/session_manager.dart';
import '../config/app_config.dart';
import '../config/client_platform.dart';
import '../utils/logger.dart';
import '../l10n/server_text.dart';

/// Backend ile konusan tek istemci.
///
/// Supabase SDK'sinin yerini alir. Uygulamanin hicbir yerinde `Dio`
/// dogrudan kullanilmaz; her istek buradan gecer. Boylece jeton ekleme,
/// jeton yenileme ve loglama tek yerde toplanir.
class ApiClient {
  final SessionManager _session;
  late final Dio _dio;

  /// Oturum kurtarilamayacak sekilde gecersiz oldugunda tetiklenir.
  /// Uygulama bunu dinleyip kullaniciyi giris ekranina atar.
  final void Function()? onSessionExpired;

  ApiClient(this._session, {this.onSessionExpired}) {
    _dio = Dio(
      BaseOptions(
        baseUrl: '${AppConfig.apiBaseUrl}/api',
        connectTimeout: Duration(seconds: AppConfig.requestTimeoutSeconds),
        receiveTimeout: Duration(seconds: AppConfig.requestTimeoutSeconds),
        sendTimeout: Duration(seconds: AppConfig.requestTimeoutSeconds),
        headers: const {'Content-Type': 'application/json'},
        // 4xx/5xx durumlarinda Dio hata firlatsin; ErrorMapper cevirsin.
        validateStatus: (status) => status != null && status < 400,
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onError: _onError,
        onResponse: _onResponse,
      ),
    );
  }

  Dio get raw => _dio;

  // ------------------------------------------------------------------
  // ISTEK ONCESI: Jetonu ekle
  // ------------------------------------------------------------------
  void _onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Dio araya girenleri daha sonra çalıştırabilir. Sırada bekleyen harcama
    // bu arada giriş yapan oyuncunun jetonuyla sunucuya hiç gitmemeli.
    if (_hesapDegisti(options)) {
      return handler.reject(DioException(requestOptions: options, type: DioExceptionType.cancel));
    }
    final token = _session.accessToken;
    if (token != null && !_isAuthEndpoint(options.path)) {
      options.headers['Authorization'] = 'Bearer $token';
      options.extra[_istekSahibi] ??= _session.userId;
    }
    // 090: kayıt anında sunucu platformu ve cihaz dilini saklar (yeni oyuncu
    // hunisi ülke/platform kırılımı). Kişisel veri değildir.
    options.headers['X-App-Platform'] = clientPlatform;
    options.headers['X-Device-Locale'] = deviceLocaleTag;

    if (AppConfig.enableLogging) {
      AppLogger.info('--> ${options.method} ${options.path}', tag: 'AG');
    }
    handler.next(options);
  }

  static const _istekSahibi = '__user';
  static const _istekOturumu = '__sessionGeneration';

  /// Istek gonderildikten sonra cikis yapildi ya da baska hesaba girildi mi?
  bool _hesapDegisti(RequestOptions istek) {
    final oturum = istek.extra[_istekOturumu];
    if (oturum != null && oturum != _session.generation) return true;
    final sahip = istek.extra[_istekSahibi];
    return sahip != null && sahip != _session.userId;
  }

  void _onResponse(Response response, ResponseInterceptorHandler handler) {
    // Onceki hesabin gec gelen cevabi (bakiye, kadro, sandik...) yeni oyuncunun
    // ekranina yazilmaz. Satin alma haric: o hesabi kendi izler ve odeme
    // dogrulandiysa magazaya "tamam" demek zorundadir.
    if (_hesapDegisti(response.requestOptions) && !response.requestOptions.path.startsWith('/purchases')) {
      return handler.reject(
        DioException(requestOptions: response.requestOptions, type: DioExceptionType.cancel),
      );
    }
    // Sunucunun Türkçe içerik metinleri (görev, eşya, hata) oyuncunun dilinde
    response.data = ServerText.translateJson(response.data);
    if (AppConfig.enableLogging) {
      AppLogger.info(
        '<-- ${response.statusCode} ${response.requestOptions.path}',
        tag: 'AG',
      );
    }
    handler.next(response);
  }

  // ------------------------------------------------------------------
  // HATA: 401 gelirse jetonu yenileyip istegi TEKRAR dene
  // ------------------------------------------------------------------
  //
  // Access token 15 dakika yasiyor. Kullanici oyunun ortasinda "oturumunuz
  // doldu" mesaji gormesin diye, 401 alindiginda arka planda sessizce
  // yenileyip ayni istegi tekrar gonderiyoruz.
  Future<void> _onError(
    DioException error,
    ErrorInterceptorHandler handler,
  ) async {
    final durum = error.response?.statusCode;
    final yol = error.requestOptions.path;

    // Yenileme kosullari: 401 olmali, auth ucu olmamali, daha once
    // tekrar denenmemis olmali ve elimizde refresh token bulunmali.
    final tekrarDenendi = error.requestOptions.extra['__retried'] == true;

    if (durum != 401 ||
        _isAuthEndpoint(yol) ||
        tekrarDenendi ||
        // Onceki hesabin istegi yeni hesabin jetonuyla GONDERILMEZ
        _hesapDegisti(error.requestOptions) ||
        _session.refreshToken == null) {
      return handler.next(error);
    }

    final gonderilen = _session.refreshToken;
    final (sonuc, yenilemeHatasi) = await _refreshToken();

    if (sonuc == _Yenileme.reddedildi) {
      // Sunucu jetonu reddetti -> oturum gercekten bitti
      if (_session.refreshToken == gonderilen) {
        await _session.clear();
        onSessionExpired?.call();
      }
      return handler.next(error);
    }
    if (sonuc == _Yenileme.gecici) {
      // Ag kesintisi ya da sunucu mesgul: oturum durur, oyuncu yeniden dener
      return handler.next(yenilemeHatasi ?? error);
    }

    if (_hesapDegisti(error.requestOptions)) return handler.next(error);

    // Ayni istegi yeni jetonla tekrar gonder
    try {
      final istek = error.requestOptions;
      istek.extra['__retried'] = true;
      istek.headers['Authorization'] = 'Bearer ${_session.accessToken}';

      final cevap = await _dio.fetch<dynamic>(istek);
      return handler.resolve(cevap);
    } on DioException catch (e) {
      return handler.next(e);
    }
  }

  // ------------------------------------------------------------------
  // JETON YENILEME (es zamanli isteklere karsi korumali)
  // ------------------------------------------------------------------
  //
  // Ekranda ayni anda 3 istek varsa ve ucu birden 401 alirsa, ucu birden
  // yenileme yapmaya calisirdi. Backend'de jeton rotasyonu oldugu icin
  // ilki basarili olur, digerleri "gecersiz jeton" alir ve kullanici
  // haksiz yere disari atilirdi. Bu Completer o yarisi engelliyor:
  // ilk cagri yeniler, digerleri onun sonucunu bekler.
  /// WebSocket gibi REST disi baglantilar icin: jetonu simdi yenile.
  /// Basarisizsa oturumu kapatmaz; o karar REST isteklerine aittir.
  Future<bool> refreshSession() {
    if (_session.refreshToken == null) return Future.value(false);
    return _refreshToken().then((r) => r.$1 == _Yenileme.basarili);
  }

  Completer<(_Yenileme, DioException?)>? _yenilemeIslemi;

  Future<(_Yenileme, DioException?)> _refreshToken() async {
    final mevcut = _yenilemeIslemi;
    if (mevcut != null) return mevcut.future;

    final islem = Completer<(_Yenileme, DioException?)>();
    (_Yenileme, DioException?) sonuc = (_Yenileme.gecici, null);
    final gonderilen = _session.refreshToken;
    _yenilemeIslemi = islem;

    try {
      AppLogger.info('Access token yenileniyor...', tag: 'AG');

      // Yenileme istegi ana Dio ornegini kullanmaz ki araya giren
      // interceptor tekrar tetiklenmesin.
      final sure = Duration(seconds: AppConfig.requestTimeoutSeconds);
      final temizDio = Dio(BaseOptions(
        baseUrl: '${AppConfig.apiBaseUrl}/api',
        connectTimeout: sure,
        receiveTimeout: sure,
        sendTimeout: sure,
      ));
      final cevap = await temizDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': gonderilen},
      );

      final jetonlar = cevap.data?['tokens'] as Map<String, dynamic>?;
      // Beklerken cikis yapildiysa ya da hesap degistiyse oturumu diriltme
      if (jetonlar != null && _session.refreshToken == gonderilen) {
        // Paylasilan model: sunucunun gonderdigi bicimle birebir ayni.
        await _session.updateTokens(AuthTokens.fromJson(jetonlar));
        AppLogger.info('Jeton yenilendi.', tag: 'AG');
        sonuc = (_Yenileme.basarili, null);
      }
    } on DioException catch (e) {
      final kod = e.response?.statusCode;
      AppLogger.warning('Jeton yenilenemedi: ${kod ?? e.type.name}', tag: 'AG');
      sonuc = (kod == 401 || kod == 403 ? _Yenileme.reddedildi : _Yenileme.gecici, e);
    } catch (e) {
      AppLogger.warning('Jeton yenilenemedi: $e', tag: 'AG');
    } finally {
      _yenilemeIslemi = null;
      islem.complete(sonuc);
    }
    return sonuc;
  }

  bool _isAuthEndpoint(String yol) =>
      yol.contains('/auth/login') ||
      yol.contains('/auth/register') ||
      yol.contains('/auth/social') ||
      yol.contains('/auth/refresh');

  // ------------------------------------------------------------------
  // KISAYOLLAR
  // ------------------------------------------------------------------
  // Hepsi Map<String, dynamic> doner; backend her zaman JSON nesnesi gonderir.

  Future<Map<String, dynamic>> get(
    String yol, {
    Map<String, dynamic>? sorgu,
    CancelToken? iptal,

    /// Sonucu sorulan işlemin `Idempotency-Key` değeri (adrese yazılmaz)
    String? anahtar,
  }) async {
    final cevap = await _dio.get<dynamic>(
      yol,
      queryParameters: sorgu,
      cancelToken: iptal,
      options: anahtar == null
          ? null
          : Options(headers: {'Idempotency-Key': anahtar}, extra: {_istekOturumu: _session.generation}),
    );
    return _mapCevap(cevap);
  }

  Future<Map<String, dynamic>> post(
    String yol, {
    Object? govde,
    CancelToken? iptal,

    /// İstek sırada beklerken hesap değişirse yeni hesabın jetonuyla gitmez
    bool oturumaBagli = false,
  }) async {
    final cevap = await _dio.post<dynamic>(
      yol,
      data: govde,
      cancelToken: iptal,
      options: oturumaBagli ? Options(extra: {_istekOturumu: _session.generation}) : null,
    );
    return _mapCevap(cevap);
  }

  /// Ekonomi V2: ödül veren istekler için `Idempotency-Key` başlıklı POST.
  ///
  /// Aynı kullanıcı eylemi için AYNI [anahtar] gönderilir (ör. ağ hatası
  /// sonrası tekrar). Sunucu ilk cevabı saklar; işlem iki kez yapılmaz.
  Future<Map<String, dynamic>> postIdempotent(
    String yol, {
    required String anahtar,
    Object? govde,
    CancelToken? iptal,
  }) async {
    final cevap = await _dio.post<dynamic>(
      yol,
      data: govde ?? const <String, dynamic>{},
      cancelToken: iptal,
      options: Options(
        headers: {'Idempotency-Key': anahtar},
        extra: {_istekOturumu: _session.generation},
      ),
    );
    return _mapCevap(cevap);
  }

  /// Rastgele, tahmin edilemez istek kimliği (128 bit, hex)
  static String newIdempotencyKey() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  Future<Map<String, dynamic>> put(
    String yol, {
    Object? govde,
    CancelToken? iptal,
  }) async {
    final cevap = await _dio.put<dynamic>(yol, data: govde, cancelToken: iptal);
    return _mapCevap(cevap);
  }

  Future<Map<String, dynamic>> delete(String yol, {CancelToken? iptal}) async {
    final cevap = await _dio.delete<dynamic>(yol, cancelToken: iptal);
    return _mapCevap(cevap);
  }

  Map<String, dynamic> _mapCevap(Response<dynamic> cevap) {
    final veri = cevap.data;
    if (veri is Map<String, dynamic>) return veri;
    if (veri is Map) return Map<String, dynamic>.from(veri);
    return <String, dynamic>{};
  }
}

/// Jeton yenileme sonucu: yalniz [reddedildi] oturumu kapatir.
enum _Yenileme { basarili, reddedildi, gecici }
