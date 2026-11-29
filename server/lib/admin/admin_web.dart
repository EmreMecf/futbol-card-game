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

Router adminWebRoutes() {
  final r = Router();
  r.get('/admin', (Request _) => _dosya(adminHtml, 'text/html'));
  r.get('/admin/app.js', (Request _) => _dosya(adminJs, 'text/javascript'));
  r.get('/admin/app.css', (Request _) => _dosya(adminCss, 'text/css'));
  return r;
}
