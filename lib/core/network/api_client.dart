import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    final token = _session.accessToken;
    if (token != null && !_isAuthEndpoint(options.path)) {
      options.headers['Authorization'] = 'Bearer $token';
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

  void _onResponse(Response response, ResponseInterceptorHandler handler) {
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
  }) async {
    final cevap = await _dio.get<dynamic>(
      yol,
      queryParameters: sorgu,
      cancelToken: iptal,
    );
    return _mapCevap(cevap);
  }

  Future<Map<String, dynamic>> post(
    String yol, {
    Object? govde,
    CancelToken? iptal,
  }) async {
    final cevap = await _dio.post<dynamic>(yol, data: govde, cancelToken: iptal);
    return _mapCevap(cevap);
  }

  final _orders = <String, Future<Map<String, dynamic>>>{};

  /// One in-flight operation per account and selection. Keep the key across
  /// process restarts and network errors, within the server's 48h receipt TTL.
  Future<Map<String, dynamic>> purchase(String path, {List<String>? cards}) {
    final user = _session.userId;
    if (user == null) return Future.error(StateError('Oturum bulunamadı'));
    final ids = cards == null ? null : List<String>.unmodifiable(cards);
    final id = 'pending-v2:$user:$path:${ids?.join(",") ?? ""}';
    return _orders.putIfAbsent(id, () => _purchase(user, id, path, ids).whenComplete(() { _orders.remove(id); }));
  }

  Future<Map<String, dynamic>> _purchase(String user, String id, String path, List<String>? cards) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final pending = prefs.getString(id)?.split('/');
    final started = pending == null ? null : int.tryParse(pending.first);
    final reuse = started != null && now >= started && now - started < const Duration(hours: 24).inMilliseconds;
    final key = reuse ? pending!.last : newIdempotencyKey();
    if (!reuse && !await prefs.setString(id, '$now/$key')) throw StateError('İşlem kimliği saklanamadı');
    if (_session.userId != user) throw StateError('Oturum değişti');
    try {
      final result = await postIdempotent(path, anahtar: key, govde: cards == null ? null : {'user_card_ids': cards});
      await prefs.remove(id);
      if (_session.userId != user) throw StateError('Oturum değişti');
      return result;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 400 || status == 403 || status == 404 || status == 409 || status == 422) {
        await prefs.remove(id);
      }
      rethrow;
    }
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
      options: Options(headers: {'Idempotency-Key': anahtar}),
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
