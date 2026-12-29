// =====================================================================
// Futbol Card Arena — giriş, kayıt ve hesap sayfası
// Giriş cevabındaki jeton hiçbir yere yazılmaz: hemen sunucuya verilip
// HttpOnly çereze çevrilir (/auth/web/start) ve bellekten düşer.
// =====================================================================
(function () {
  'use strict';
  var fca = window.FCA;
  var al = function (id) { return document.getElementById(id); };
  var form = al('form'), hata = al('hata'), gonder = al('gonder');
  var sekme = 'giris';

  // Sunucunun Türkçe harfsiz hata metinleri, ekranda doğru yazımla
  var METIN = {
    'E-posta veya sifre hatali.': 'E-posta ya da şifre hatalı.',
    'Gecerli bir e-posta adresi girin.': 'Geçerli bir e-posta adresi gir.',
    'Sifre en az 6 karakter olmali.': 'Şifre en az 6 karakter olmalı.',
    'Bu e-posta adresi ile zaten bir hesap var.': 'Bu e-postayla zaten bir hesap var. Giriş sekmesini dene.',
    'Bu kullanici adi alinmis. Baska bir tane deneyin.': 'Bu kullanıcı adı alınmış. Başka bir ad dene.',
    'Bu kullanici adi kullanilamaz. Lutfen baska bir ad sec.': 'Bu kullanıcı adı kullanılamaz. Başka bir ad seç.'
  };

  function istek(yontem, yol, govde, cerezli) {
    var basliklar = { 'X-App-Platform': 'web', 'X-Device-Locale': navigator.language || 'tr' };
    if (govde) basliklar['Content-Type'] = 'application/json';
    return fetch(fca.api + yol, {
      method: yontem, headers: basliklar, body: govde ? JSON.stringify(govde) : undefined,
      credentials: cerezli ? 'include' : 'omit', cache: 'no-store'
    }).catch(function () {
      throw { durum: 0, metin: 'Sunucuya ulaşılamadı. Bağlantını kontrol edip tekrar dene.' };
    }).then(function (cevap) {
      return cevap.json().catch(function () { return {}; }).then(function (veri) {
        if (cevap.ok) return veri;
        var metin = METIN[veri.message] || veri.message || 'İşlem tamamlanamadı. Biraz sonra tekrar dene.';
        if (cevap.status === 429) metin = 'Çok fazla deneme yaptın. Bir dakika bekleyip tekrar dene.';
        if (cevap.status === 404 || cevap.status >= 500) metin = 'Giriş şu an kullanılamıyor. Biraz sonra tekrar dene.';
        throw { durum: cevap.status, metin: metin };
      });
    });
  }

  function goster(id) {
    ['bekle', 'kapi', 'hesap'].forEach(function (x) { al(x).hidden = x !== id; });
  }

  function hataYaz(metin) {
    hata.textContent = metin || '';
    hata.hidden = !metin;
  }

  function sekmeSec(ad) {
    sekme = ad;
    var kayit = ad === 'kaydol';
    document.querySelectorAll('[data-sekme]').forEach(function (b) {
      b.setAttribute('aria-pressed', String(b.dataset.sekme === ad));
    });
    document.querySelectorAll('[data-yalniz]').forEach(function (e) { e.hidden = e.dataset.yalniz !== ad; });
    al('kapi-baslik').textContent = kayit ? 'Kadronu kur' : 'Tekrar hoş geldin';
    gonder.textContent = kayit ? 'Hesap oluştur' : 'Giriş yap';
    form.password.autocomplete = kayit ? 'new-password' : 'current-password';
    hataYaz('');
  }

  function hesabiCiz(u) {
    var sayi = function (n) { return Number(n || 0).toLocaleString('tr-TR'); };
    fca.adYaz(u.username);
    al('ad').textContent = u.username;
    al('eposta').textContent = u.email || '';
    ['mmr', 'coins', 'gems', 'wins', 'draws', 'losses'].forEach(function (k) { al('s-' + k).textContent = sayi(u[k]); });
    goster('hesap');
  }

  function kapiyiAc(metin) {
    sekmeSec(location.hash === '#kaydol' ? 'kaydol' : 'giris');
    goster('kapi');
    hataYaz(metin);
  }

  function kontrol(v) {
    if (sekme === 'kaydol' && (v.username.length < 3 || v.username.length > 20)) return 'Kullanıcı adı 3-20 karakter olmalı.';
    if (v.email.indexOf('@') < 1 || v.email.indexOf('.') < 0) return 'Geçerli bir e-posta adresi gir.';
    if (!v.password) return 'Şifreni gir.';
    if (sekme === 'kaydol' && v.password.length < 6) return 'Şifre en az 6 karakter olmalı.';
    return '';
  }

  document.querySelectorAll('[data-sekme]').forEach(function (b) {
    b.addEventListener('click', function () { sekmeSec(b.dataset.sekme); });
  });
  window.addEventListener('hashchange', function () { if (!al('kapi').hidden) sekmeSec(location.hash === '#kaydol' ? 'kaydol' : 'giris'); });
  al('goster').addEventListener('change', function (e) { form.password.type = e.target.checked ? 'text' : 'password'; });

  form.addEventListener('submit', function (e) {
    e.preventDefault();
    if (gonder.disabled) return;
    var kayit = sekme === 'kaydol';
    var v = { email: form.email.value.trim(), password: form.password.value };
    if (kayit) v.username = form.username.value.trim();
    var sorun = kontrol(v);
    hataYaz(sorun);
    if (sorun) return;

    gonder.disabled = true;
    istek('POST', kayit ? '/auth/register' : '/auth/login', v).then(function (cevap) {
      return istek('POST', '/auth/web/start', { refresh_token: cevap.tokens.refresh_token, consume: true }, true)
        .catch(function (h) {
          // Hesap açıldı ama oturum kurulamadı: yeniden kayıt denenmesin
          if (kayit) { sekmeSec('giris'); h.metin = 'Hesabın oluşturuldu. Şimdi giriş yap.'; }
          throw h;
        });
    }).then(function (cevap) {
      form.reset();
      form.password.type = 'password';
      hesabiCiz(cevap.user);
    }).catch(function (h) {
      hataYaz(h.metin || 'İşlem tamamlanamadı. Biraz sonra tekrar dene.');
    }).then(function () { gonder.disabled = false; });
  });

  al('cikis').addEventListener('click', function () {
    var dugme = this;
    dugme.disabled = true;
    istek('POST', '/auth/web/logout', null, true).then(function () {
      fca.adYaz(null);
      kapiyiAc('');
    }).catch(function () {
      dugme.textContent = 'Çıkış yapılamadı, tekrar dene';
    }).then(function () { dugme.disabled = false; });
  });

  istek('GET', '/auth/web/me', null, true).then(function (cevap) {
    hesabiCiz(cevap.user);
  }).catch(function (h) {
    if (h.durum === 401 || h.durum === 403) fca.adYaz(null);
    kapiyiAc(h.durum === 401 ? '' : h.metin);
  });
})();
