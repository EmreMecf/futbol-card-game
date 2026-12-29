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

  // Web istemci kimlikleri (gizli değil). Sunucu listesinde yoksa düğme görünmez.
  var GOOGLE = '438252320232-herv722ro3g44n91rsjs65j76fhhankb.apps.googleusercontent.com';
  var APPLE = 'com.futbolcard.futbolCard.web';

  // Sunucunun Türkçe harfsiz hata metinleri, ekranda doğru yazımla
  var METIN = {
    'E-posta veya sifre hatali.': 'E-posta ya da şifre hatalı.',
    'Gecerli bir e-posta adresi girin.': 'Geçerli bir e-posta adresi gir.',
    'Sifre en az 6 karakter olmali.': 'Şifre en az 6 karakter olmalı.',
    'Bu e-posta adresi ile zaten bir hesap var.': 'Bu e-postayla zaten bir hesap var. Giriş sekmesini dene.',
    'Giris dogrulanamadi. Lutfen tekrar deneyin.': 'Giriş doğrulanamadı. Tekrar dene.',
    'Bu hesabin e-postasi dogrulanmamis. Baska bir yontemle giris yapin.': 'Bu hesabın e-postası doğrulanmamış. Başka bir yöntemle giriş yap.',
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
    ['bekle', 'kapi', 'isim', 'hesap'].forEach(function (x) { al(x).hidden = x !== id; });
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
    sosyalKur();
  }

  // Jetonu çereze çevirir ve hesabı gösterir
  function oturumAc(cevap) {
    return istek('POST', '/auth/web/start', { refresh_token: cevap.tokens.refresh_token, consume: true }, true)
      .then(function (c) { hesabiCiz(c.user); });
  }

  // ---------- Google ve Apple ----------
  // Yeni oyuncu ad seçene kadar kimlik yalnız bellekte durur.
  var kimlik = null, sosyalKuruldu = false, mesgul = false;

  function betik(adres) {
    return new Promise(function (tamam, olmadi) {
      var s = document.createElement('script');
      s.src = adres; s.async = true; s.onload = tamam; s.onerror = olmadi;
      document.head.appendChild(s);
    });
  }

  function sosyalKur() {
    if (sosyalKuruldu) return;
    sosyalKuruldu = true;
    istek('GET', '/auth/web/providers', null, true).then(function (acik) {
      if (acik.google.indexOf(GOOGLE) >= 0) googleKur();
      if (acik.apple.indexOf(APPLE) >= 0) appleKur();
    }).catch(function () { sosyalKuruldu = false; });
  }

  function dugmeAc(id) { al(id).hidden = false; al('sosyal').hidden = false; }

  function googleKur() {
    betik('https://accounts.google.com/gsi/client').then(function () {
      google.accounts.id.initialize({
        client_id: GOOGLE, ux_mode: 'popup', auto_select: false,
        callback: function (c) { sosyalGiris({ provider: 'google', id_token: c.credential }); }
      });
      dugmeAc('google-dugme');
      google.accounts.id.renderButton(al('google-dugme'),
        { type: 'standard', theme: 'outline', size: 'large', text: 'continue_with', shape: 'pill', width: 300, locale: 'tr' });
    }).catch(function () { /* reklam engelleyici betiği durdurmuş olabilir: e-posta girişi çalışır */ });
  }

  function onalti(bayt) {
    return Array.from(new Uint8Array(bayt)).map(function (b) { return b.toString(16).padStart(2, '0'); }).join('');
  }

  // Apple penceresi tıklama anında açılmalı; bu yüzden tek kullanımlık değer önceden üretilir
  function appleHazirla() {
    var ham = onalti(crypto.getRandomValues(new Uint8Array(32)));
    return crypto.subtle.digest('SHA-256', new TextEncoder().encode(ham)).then(function (ozet) {
      AppleID.auth.init({
        clientId: APPLE, scope: 'email', usePopup: true, nonce: onalti(ozet),
        redirectURI: location.origin + '/hesap'
      });
      return ham;
    });
  }

  function appleKur() {
    var dugme = al('apple-dugme'), ham;
    var hazirla = function () {
      dugme.disabled = true;
      return appleHazirla().then(function (h) { ham = h; dugme.disabled = false; });
    };
    betik('https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/tr_TR/appleid.auth.js').then(hazirla).then(function () {
      dugmeAc('apple-dugme');
      dugme.addEventListener('click', function () {
        var nonce = ham;
        hataYaz('');
        AppleID.auth.signIn().then(function (c) {
          return sosyalGiris({ provider: 'apple', id_token: c.authorization.id_token, nonce: nonce });
        }).catch(function (h) {
          var kod = h && h.error;
          if (kod !== 'popup_closed_by_user' && kod !== 'user_cancelled_authorize') hataYaz('Apple ile giriş tamamlanamadı. Tekrar dene.');
        }).then(hazirla);
      });
    }).catch(function () { /* betik engellendi: e-posta girişi çalışır */ });
  }

  function sosyalGiris(k) {
    if (mesgul) return Promise.resolve();
    mesgul = true;
    hataYaz('');
    return istek('POST', '/auth/social', k).then(function (cevap) {
      if (!cevap.needs_username) return oturumAc(cevap);
      kimlik = k;
      isimHata('');
      goster('isim');
      al('isim-form').username.focus();
    }).catch(function (h) { hataYaz(h.metin || 'Giriş tamamlanamadı. Tekrar dene.'); })
      .then(function () { mesgul = false; });
  }

  function isimHata(metin) {
    al('isim-hata').textContent = metin;
    al('isim-hata').hidden = !metin;
  }

  al('isim-form').addEventListener('submit', function (e) {
    e.preventDefault();
    var ad = this.username.value.trim(), dugme = al('isim-gonder'), alan = this;
    if (dugme.disabled || !kimlik) return;
    if (ad.length < 3 || ad.length > 20) { isimHata('Kullanıcı adı 3-20 karakter olmalı.'); return; }
    isimHata('');
    dugme.disabled = true;
    istek('POST', '/auth/social', Object.assign({ username: ad }, kimlik)).then(oturumAc).then(function () {
      kimlik = null;
      alan.reset();
    }).catch(function (h) {
      // Kimliğin süresi doldu: baştan başlanır
      if (h.durum === 401) { kimlik = null; kapiyiAc('Süre doldu. Google ya da Apple ile tekrar giriş yap.'); return; }
      isimHata(h.metin || 'İşlem tamamlanamadı. Tekrar dene.');
    }).then(function () { dugme.disabled = false; });
  });

  al('isim-vazgec').addEventListener('click', function () { kimlik = null; kapiyiAc(''); });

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
      return oturumAc(cevap).catch(function (h) {
        // Hesap açıldı ama oturum kurulamadı: yeniden kayıt denenmesin
        if (kayit) { sekmeSec('giris'); h.metin = 'Hesabın oluşturuldu. Şimdi giriş yap.'; }
        throw h;
      });
    }).then(function () {
      form.reset();
      form.password.type = 'password';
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
