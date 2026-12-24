import 'dart:math';

import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';

import 'api_response.dart';
import 'security.dart';

/// Beklenmeyen hatanin takip kimligi: gunlukte ve cevapta ayni kod durur,
/// oyuncu destek istediginde kayit bulunur.
String _izKodu() => Random.secure().nextInt(0x7fffffff).toRadixString(16).padLeft(8, '0');

/// Tum hatalari yakalayip TURKCE JSON cevabina cevirir.
///
/// EN ONEMLI KISIM: PostgreSQL fonksiyonlarimiz `raise exception` ile
/// Turkce mesaj firlatiyor (ornek: "Sira sizde degil."). Bu mesajlar
/// SQLSTATE P0001 kodu ile gelir ve dogrudan kullaniciya gosterilir.
/// Boylece oyun kurallarina dair aciklamalar tek yerde - veritabaninda -
/// yonetiliyor.
Middleware errorHandler() {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on HijackException {
        // WebSocket el sikismasi: Shelf istegi bu istisnayla "devraliyor".
        // Yakalanip 500'e cevrilmemeli; eskiden her WS baglantisi
        // gunluge hata olarak dusuyor ve hata mesajinda jeton acikta
        // yaziliyordu (FAZ 7'de bulundu).
        rethrow;
      } on ApiException catch (e) {
        return jsonError(e.message, status: e.status, code: e.code);
      } on ServerException catch (e) {
        // P0001 = bizim yazdigimiz oyun kurali mesajlari
        if (e.code == 'P0001') {
          return jsonError(e.message, status: 400, code: 'game_rule');
        }
        // 23505 = benzersizlik ihlali (ornek: ayni e-posta)
        if (e.code == '23505') {
          return jsonError(
            'Bu kayit zaten mevcut.',
            status: 409,
            code: 'duplicate',
          );
        }
        // 22P02 = bicimi bozuk kimlik: istemci hatasi
        if (e.code == '22P02') {
          return jsonError('Istek islenemedi.', status: 400, code: 'bad_request');
        }
        // 40P01 / 40001 = es zamanli iki islem cakisti, bu istek geri alindi
        if (e.code == '40P01' || e.code == '40001') {
          return jsonError('Aynı anda başka bir işlem sürüyor. Lütfen tekrar dene.', status: 409, code: 'busy');
        }
        final iz = _izKodu();
        // ignore: avoid_print
        print(redactText('[HATA] #$iz ${request.method} /${request.url.path} Veritabani hatasi ${e.code}: ${e.message}'
            '${e.constraintName == null ? '' : ' (${e.constraintName})'}'));
        return jsonError(
          'Sunucuda bir sorun oluştu. Lütfen tekrar dene.',
          status: 500,
          code: 'db_error',
          traceId: iz,
        );
      } catch (e, s) {
        // ignore: avoid_print
        // Mesaj jeton icerebilir (ornek: istek adresi) -> maskele
        final iz = _izKodu();
        print(redactText('[HATA] #$iz ${request.method} /${request.url.path} Beklenmeyen: $e\n$s'));
        return jsonError(
          'Beklenmeyen bir hata olustu.',
          status: 500,
          code: 'internal',
          traceId: iz,
        );
      }
    };
  };
}

/// Gelen istekleri konsola yazar (gelistirme kolayligi).
Middleware requestLogger() {
  return (Handler innerHandler) {
    return (Request request) async {
      final basladi = DateTime.now();
      final response = await innerHandler(request);
      final sure = DateTime.now().difference(basladi).inMilliseconds;
      // ignore: avoid_print
      // Adres gizli parametreleri (WebSocket jetonu) maskelenerek yazilir
      print('[${response.statusCode}] ${request.method} /${redactUrl(request.url)} (${sure}ms)');
      return response;
    };
  };
}
