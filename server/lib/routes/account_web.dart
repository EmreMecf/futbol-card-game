import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../admin/admin_web.dart';

/// 072 — mağazaların istediği WEB'DEN hesap silme sayfası (`/account-delete`).
///
/// Uygulama kurulu olmayan oyuncu e-posta ve şifresiyle hesabını siler.
/// Google/Apple ile açılan hesaplar uygulamadan silinir; destek adresi
/// yayından önce eklenmelidir (belge: RELEASE_CHECKLIST.md).
const accountDeleteHtml = r'''<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>Futbol Card Arena hesap silme</title>
<link rel="stylesheet" href="/account-delete.css">
</head>
<body>
<main>
<h1>Hesabını sil</h1>
<p lang="en">Delete your Futbol Card Arena account.</p>
<p>Silme <strong>geri alınamaz</strong>. E-postan, kullanıcı adın, şifren, bağlı Google/Apple
hesapların, oturumların ve arkadaşlıkların silinir; kartlarına ve bakiyene bir daha erişemezsin.
Satın alma ve iade kayıtları ile maç geçmişi yasal ve güvenlik nedenleriyle adsız olarak saklanır.</p>
<form id="form">
<label>E-posta / Email <input id="email" type="email" autocomplete="username" required></label>
<label>Şifre / Password <input id="password" type="password" autocomplete="current-password" required></label>
<label class="check"><input id="confirm" type="checkbox" required> Geri alınamayacağını anladım / I understand this is permanent</label>
<button type="submit">Hesabımı kalıcı olarak sil</button>
<p id="result" role="status" aria-live="polite"></p>
</form>
<p>Google ya da Apple ile giriş yapıyorsan: uygulamada Ayarlar → Hesap → Hesabımı sil.</p>
<p>Uygulamaya erişemiyorsan hesabının e-postasından
<a href="mailto:destek@futbolcardarena.com" style="color:#ffd25a">destek@futbolcardarena.com</a> adresine yaz.
Ayrıntılar: <a href="https://futbolcardarena.com/hesap-silme" style="color:#ffd25a">futbolcardarena.com/hesap-silme</a></p>
</main>
<script src="/account-delete.js" defer></script>
</body>
</html>
''';

const accountDeleteCss = r'''
body{margin:0;background:#1b0f45;color:#fff;font:16px/1.5 system-ui,sans-serif}
main{max-width:30rem;margin:0 auto;padding:1.5rem 1rem}
label{display:block;margin:.75rem 0}
input[type=email],input[type=password]{display:block;width:100%;box-sizing:border-box;padding:.6rem;border-radius:.5rem;border:1px solid #7b56c9;font:inherit}
.check{display:flex;gap:.5rem;align-items:flex-start}
button{width:100%;padding:.8rem;border:0;border-radius:.6rem;background:#d9274a;color:#fff;font:inherit;font-weight:700;cursor:pointer}
button:disabled{opacity:.6}
#result{min-height:1.5em;font-weight:700}
''';

const accountDeleteJs = r'''
"use strict";
const form = document.getElementById("form");
const result = document.getElementById("result");
const messages = {
  reauth_failed: "E-posta ya da şifre hatalı.",
  account_active_match: "Süren bir maçın var. Önce maçı bitir ya da teslim ol.",
  account_admin: "Yönetici hesabı bu yoldan silinemez.",
  rate_limited: "Çok fazla deneme. Biraz sonra tekrar dene."
};
form.addEventListener("submit", async (event) => {
  event.preventDefault();
  if (!document.getElementById("confirm").checked) return;
  const button = form.querySelector("button");
  button.disabled = true;
  result.textContent = "…";
  try {
    const response = await fetch("/api/auth/delete-account", {
      method: "POST",
      headers: {"content-type": "application/json"},
      body: JSON.stringify({email: document.getElementById("email").value,
        password: document.getElementById("password").value, confirm: "DELETE"})
    });
    const data = await response.json().catch(() => ({}));
    if (response.ok) {
      form.reset();
      result.textContent = "Hesabın silindi. / Your account has been deleted.";
      return;
    }
    result.textContent = messages[data.code] || "İşlem tamamlanamadı, tekrar dene.";
  } catch (_) {
    result.textContent = "Bağlantı kurulamadı, tekrar dene.";
  }
  button.disabled = false;
});
''';

Response _dosya(String govde, String tur) =>
    Response.ok(govde, headers: {...adminSecurityHeaders, 'content-type': '$tur; charset=utf-8'});

Router accountWebRoutes() {
  final r = Router();
  r.get('/account-delete', (Request _) => _dosya(accountDeleteHtml, 'text/html'));
  r.get('/account-delete.js', (Request _) => _dosya(accountDeleteJs, 'text/javascript'));
  r.get('/account-delete.css', (Request _) => _dosya(accountDeleteCss, 'text/css'));
  return r;
}
