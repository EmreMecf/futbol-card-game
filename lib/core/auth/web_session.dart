import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../utils/logger.dart';
import 'session_manager.dart';

/// Web oyununun futbolcardarena.com ile ortak oturumu (yalnız tarayıcı).
///
/// Oturum, sunucunun HttpOnly çerezinde durur; uygulama onu okuyamaz, yalnız
/// `/auth/web/*` uçlarına sorar. Telefonda bütün işlemler boştur.
class WebSession {
  static const _linkedKey = 'web_session_linked';

  final SessionManager _session;
  final bool _enabled;
  final Dio _dio;

  WebSession(this._session, {Dio? dio, this._enabled = kIsWeb})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: '${AppConfig.apiBaseUrl}/api',
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
              contentType: Headers.jsonContentType,
              // Çerez yalnız bu isteklerde gider
              extra: const {'withCredentials': true},
            ),
          );

  /// Açılışta: sitede hangi hesap açıksa oyunda da o açılır. Sitede çıkış
  /// yapıldıysa oradan açılmış oturum burada da kapanır. Sunucuya
  /// ulaşılamazsa cihazdaki oturum aynen kalır.
  Future<void> sync() async {
    if (!_enabled) return;
    try {
      final open = _session.isSignedIn ? _session.userId : null;
      final data = (await _dio.post<Map<String, dynamic>>('/auth/web/session', data: {'user_id': ?open})).data!;
      if (data['same'] != true) {
        final response = AuthResponse.fromJson(data);
        await _session.save(tokens: response.tokens, user: response.user);
      }
      await _setLinked(true);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != 401 && status != 403) {
        AppLogger.warning('Site oturumu sorulamadı: ${e.type}', tag: 'OTURUM');
        return;
      }
      if (_session.isSignedIn && await _linked()) await _session.clear();
      await _setLinked(false);
    } catch (e) {
      // Beklenmeyen cevap oyunun açılmasını engellemesin
      AppLogger.warning('Site oturumu okunamadı: $e', tag: 'OTURUM');
    }
  }

  /// Oyunda giriş yapıldı: sitede de aynı hesap açılır.
  Future<void> link() async {
    final token = _session.refreshToken;
    if (!_enabled || token == null) return;
    try {
      await _dio.post<dynamic>('/auth/web/start', data: {'refresh_token': token});
      await _setLinked(true);
    } on DioException catch (e) {
      AppLogger.warning('Site oturumu açılamadı: ${e.type}', tag: 'OTURUM');
      // Çerezde başka hesap kalmış olabilir; sonraki açılışta ona geçilmesin
      await end();
    }
  }

  /// Oyundan çıkıldı: sayfa yenilenince site oturumu geri açmasın.
  Future<void> end() async {
    if (!_enabled) return;
    try {
      await _dio.post<dynamic>('/auth/web/logout');
    } on DioException catch (e) {
      AppLogger.warning('Site oturumu kapatılamadı: ${e.type}', tag: 'OTURUM');
    }
    await _setLinked(false);
  }

  Future<bool> _linked() async => (await SharedPreferences.getInstance()).getBool(_linkedKey) ?? false;

  Future<void> _setLinked(bool value) async => (await SharedPreferences.getInstance()).setBool(_linkedKey, value);
}
