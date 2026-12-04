import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'web_assets.dart';

/// 069 — YÖNETİM PANELİ statik dosyaları. Sunucu derlemesine gömülü
/// (ek dosya kopyalamak gerekmez). Veri yalnız `/api/admin/*`den gelir.
///
/// CSP: yalnız kendi kaynağından betik/stil; satır içi betik yok; çerçeveye
/// alınamaz.
const adminSecurityHeaders = {
  'content-security-policy': "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; "
      "img-src 'self' data:; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
  'x-content-type-options': 'nosniff',
  'x-frame-options': 'DENY',
  'referrer-policy': 'no-referrer',
  'cache-control': 'no-store',
};

Response _dosya(String govde, String tur) =>
    Response.ok(govde, headers: {...adminSecurityHeaders, 'content-type': '$tur; charset=utf-8'});

final _gorselAdi = RegExp(r'^[a-z0-9_]{3,60}\.(gif|png)$');

/// Panel önizlemesi: uygulamada paketli (herkese açık) görseller. Klasör
/// `ADMIN_ASSET_DIR`; yoksa depodaki `assets/v21`. Yalnız iki alt klasör ve
/// düz dosya adı kabul edilir.
Response adminAsset(String kind, String file, {String? root}) {
  if ((kind != 'emotes' && kind != 'items') || !_gorselAdi.hasMatch(file)) return Response.notFound('yok');
  final kok = root ?? Platform.environment['ADMIN_ASSET_DIR'] ?? '../assets/v21';
  final dosya = File('$kok/$kind/$file');
  if (!dosya.existsSync()) return Response.notFound('yok');
  return Response.ok(dosya.readAsBytesSync(), headers: {
    'content-type': file.endsWith('.gif') ? 'image/gif' : 'image/png',
    'x-content-type-options': 'nosniff',
    'cache-control': 'public, max-age=3600',
  });
}

Router adminWebRoutes() {
  final r = Router();
  r.get('/admin/assets/<kind>/<file>', (Request _, String kind, String file) => adminAsset(kind, file));
  r.get('/admin', (Request _) => _dosya(adminHtml, 'text/html'));
  r.get('/admin/app.js', (Request _) => _dosya(adminJs, 'text/javascript'));
  r.get('/admin/app.css', (Request _) => _dosya(adminCss, 'text/css'));
  return r;
}
