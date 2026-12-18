// =====================================================================
// Davet sayfası (/d/KOD) — arkadaşın davet kodunu gösterir.
// - Kod adresten okunur; geçersizse kod kutusu gizli kalır.
// - "Oyunda aç" uygulamayı futbolcard://kod/KOD ile açar (uygulama kodu kaydeder
//   ve oturum açılınca kendisi girer).
// - Android telefonlar bu sayfayı görmez: Worker onları doğrudan Google Play'e
//   gönderir (kod "referrer" ile kuruluma taşınır). Sayfa iPhone ve bilgisayar içindir.
// - iPhone: App Store düğmesi önce davet adresini panoya kopyalar; uygulama ilk
//   açılışta panodan okuyup kodu kendisi girer (Apple kurulum öncesi bilgi taşımaz).
// - Cihaz dili Türkçe değilse metinler İngilizce olur.
// =====================================================================
(function () {
  'use strict';

  // tanıtım sayfasındaki (landing.js) ile aynı tutulmalı; boşken App Store "Çok yakında"
  var APP_STORE_URL = '';
  var PLAY_URL = 'https://play.google.com/store/apps/details?id=com.futbolcard.futbol_card';

  var EN = {
    baslik: 'Your friend is calling you onto the pitch!',
    alt: 'Download the game, create your account and enter the invite code. Play 3 matches and you both get <strong>50 gems</strong>.',
    kodEtiket: 'Your invite code',
    kopyala: 'Copy code',
    kopyalandi: 'Copied!',
    indir: 'Download now',
    yakinda: 'Coming soon',
    ac: 'Game installed? Open it here',
    a1: 'Download the game and create your account.',
    a2: 'Enter the code in Friends → Invite (within 7 days of creating your account).',
    a3: 'Play 3 matches: you both get 50 gems.',
  };
  var tr = /^tr\b/i.test(navigator.language || '');
  if (!tr) {
    document.documentElement.lang = 'en';
    document.title = 'You are invited — Futbol Card Arena';
    document.querySelectorAll('[data-m]').forEach(function (el) {
      var m = EN[el.getAttribute('data-m')];
      if (m) el.innerHTML = m;
    });
  }

  var parca = location.pathname.split('/').filter(Boolean);
  var kod = parca.length === 2 && parca[0] === 'd' ? parca[1].toUpperCase() : '';
  var gecerli = /^[A-HJKMNP-Z2-9]{8}$/.test(kod);

  if (gecerli) {
    document.querySelector('[data-kod-kutu]').hidden = false;
    document.querySelector('[data-kod]').textContent = kod;
    document.querySelector('[data-oyunda-ac]').href = 'futbolcard://kod/' + kod;
    var dugme = document.querySelector('[data-kopyala]');
    dugme.addEventListener('click', function () {
      var bitti = function () { dugme.textContent = tr ? 'Kopyalandı!' : EN.kopyalandi; };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(kod).then(bitti, function () {});
      }
    });
  } else {
    document.querySelector('[data-oyunda-ac]').href = 'futbolcard://';
  }

  var referrer = 'utm_source=davet&utm_medium=arkadas' + (gecerli ? '&utm_content=' + kod : '');
  document.querySelectorAll('[data-magaza="android"]').forEach(function (a) {
    a.href = PLAY_URL + '&referrer=' + encodeURIComponent(referrer);
  });

  var ua = navigator.userAgent || '';
  var ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  var android = /Android/.test(ua);
  document.querySelectorAll('[data-magaza="ios"]').forEach(function (a) {
    if (APP_STORE_URL) {
      a.href = APP_STORE_URL;
      a.removeAttribute('aria-disabled');
      var s = a.querySelector('small');
      if (s) s.textContent = tr ? 'Hemen indir' : EN.indir;
      if (gecerli) {
        a.addEventListener('click', function (e) {
          if (!navigator.clipboard || !navigator.clipboard.writeText) return;
          e.preventDefault();
          var git = function () { location.href = APP_STORE_URL; };
          // Pano yazılamasa da mağazaya gidilir; kod o zaman elle girilir
          navigator.clipboard.writeText(location.origin + '/d/' + kod).then(git, git);
          setTimeout(git, 800);
        });
      }
    }
  });
  // iPhone'da Android düğmesi gereksiz: tek düğme kalsın
  if (ios) {
    document.querySelectorAll('[data-magaza="android"]').forEach(function (a) { a.hidden = true; });
  }
  var oncelik = ios ? (APP_STORE_URL ? 'ios' : null) : (android ? 'android' : null);
  if (oncelik) {
    document.querySelectorAll('[data-magaza="' + oncelik + '"]').forEach(function (a) { a.classList.add('oncelikli'); });
  }
})();
