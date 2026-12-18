// =====================================================================
// Futbol Card Arena — tanıtım sayfası betiği (dış kütüphane yok)
// - data-tier/data-no taşıyan .kart öğelerinin içini oyundaki kart gibi doldurur
// - Cihaza göre doğru mağaza düğmesini öne çıkarır
// - 3D kart halkası (kendiliğinden döner, sürüklenebilir)
// - Fare / telefon eğimiyle kartları döndürür
// - Tribünde kamera flaşları (canvas)
// - Kaydırınca paket açılışı ve taktik çarpışması oynar
// =====================================================================
(function () {
  'use strict';

  // App Store bağlantısı onaydan sonra buraya yazılır (ör. https://apps.apple.com/app/id1234567890).
  // Boş kaldıkça App Store düğmesi "Çok yakında" olarak görünür.
  var APP_STORE_URL = '';

  var azHareket = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  // ---------- Açılış filmi ----------
  // Sayfa filmle başlar. Film biter ya da "Geç"e basılınca final oynar ve perde açılır.
  // Aynı oturumda ikinci ziyarette film otomatik oynamaz; "Fragmanı izle" ile yeniden açılır.
  // Hareketi azalt / veri tasarrufu açıksa film kendiliğinden başlamaz.
  (function sinemaKur() {
    var sinema = document.querySelector('[data-sinema]');
    if (!sinema) return;
    var video = sinema.querySelector('video');
    var ilerleme = sinema.querySelector('.sinema-ilerleme span');
    var sesDugme = sinema.querySelector('[data-sinema-ses]');
    var atlaDugme = sinema.querySelector('[data-sinema-atla]');
    var oynatDugme = sinema.querySelector('[data-sinema-oynat]');
    var fragmanDugme = document.querySelector('[data-fragman]');
    var stad = document.querySelector('.stad');
    var bitti = false;
    var oncekiOdak = null;

    var baglanti = navigator.connection || {};
    var tasarruf = !!baglanti.saveData;
    var genis = window.innerWidth * (window.devicePixelRatio || 1) >= 1600 && !/2g/.test(baglanti.effectiveType || '');
    video.src = genis ? '/video/fragman-1080.mp4' : '/video/fragman-720.mp4';

    // "ŞİMDİ SAHADA" harflerine sıra numarası (kademeli giriş için)
    sinema.querySelectorAll('.final-yazi span').forEach(function (s, i) { s.style.setProperty('--i', i); });

    function siteyiAc(hemen) {
      document.body.classList.remove('sinemada');
      if (!hemen && !azHareket) {
        stad.classList.remove('giriyor');
        void stad.offsetWidth;
        stad.classList.add('giriyor');
      }
    }

    function kapat() {
      sinema.hidden = true;
      sinema.className = 'sinema';
      video.pause();
      if (oncekiOdak && oncekiOdak.focus) oncekiOdak.focus();
    }

    function finalOynat() {
      if (bitti) return;
      bitti = true;
      try { sessionStorage.setItem('fragman-izlendi', '1'); } catch (e) { /* gizli sekme */ }
      if (fragmanDugme) fragmanDugme.hidden = false;
      // Ses yavaşça kısılır
      var ses = video.volume;
      var kis = setInterval(function () {
        ses = Math.max(0, ses - 0.1);
        video.volume = ses;
        if (ses <= 0) { clearInterval(kis); video.pause(); }
      }, 60);
      sinema.classList.add('final');
      finalKivilcim();
      setTimeout(function () {
        sinema.classList.add('aciliyor');
        siteyiAc(false);
      }, azHareket ? 0 : 2100);
      setTimeout(kapat, azHareket ? 50 : 3300);
    }

    function finalKivilcim() {
      if (azHareket) return;
      var kap = sinema.querySelector('.final-kivilcim');
      kap.textContent = '';
      var renkler = ['#ffd25a', '#ff6bd6', '#6bf0ff', '#ffffff', '#a35bea'];
      for (var i = 0; i < 60; i++) {
        var s = document.createElement('span');
        s.className = 'kivilcim';
        var aci = Math.random() * Math.PI * 2;
        var uz = 150 + Math.random() * Math.max(window.innerWidth, window.innerHeight) * 0.5;
        s.style.setProperty('--dx', Math.cos(aci) * uz + 'px');
        s.style.setProperty('--dy', Math.sin(aci) * uz + 'px');
        s.style.setProperty('--renk', renkler[i % renkler.length]);
        s.style.animationDelay = 0.3 + Math.random() * 0.25 + 's';
        kap.appendChild(s);
      }
    }

    function baslat(sesli) {
      bitti = false;
      oncekiOdak = document.activeElement;
      sinema.hidden = false;
      sinema.className = 'sinema';
      document.body.classList.add('sinemada');
      oynatDugme.hidden = true;
      video.currentTime = 0;
      video.volume = 1;
      video.muted = !sesli;
      sesGuncelle();
      var p = video.play();
      if (p && p.catch) {
        p.then(function () { sinema.classList.add('basladi'); atlaDugme.focus({ preventScroll: true }); })
         .catch(function () {
           // Tarayıcı kendiliğinden oynatmaya izin vermedi (ör. iPhone düşük güç modu)
           oynatDugme.hidden = false;
           sinema.classList.add('basladi');
           oynatDugme.focus({ preventScroll: true });
         });
      } else {
        sinema.classList.add('basladi');
      }
    }

    function sesGuncelle() {
      var acik = !video.muted;
      sesDugme.setAttribute('aria-pressed', acik ? 'true' : 'false');
      sesDugme.innerHTML = acik ? '<span aria-hidden="true">🔊</span> Sesi kapat' : '<span aria-hidden="true">🔇</span> Sesi aç';
    }

    sesDugme.addEventListener('click', function () {
      video.muted = !video.muted;
      if (video.paused && !bitti) video.play();
      sesGuncelle();
    });
    atlaDugme.addEventListener('click', finalOynat);
    oynatDugme.addEventListener('click', function () {
      video.muted = false;
      sesGuncelle();
      video.play().then(function () { oynatDugme.hidden = true; }).catch(function () { finalOynat(); });
    });
    video.addEventListener('ended', finalOynat);
    video.addEventListener('error', function () { if (!bitti) finalOynat(); });
    video.addEventListener('timeupdate', function () {
      if (video.duration) ilerleme.style.transform = 'scaleX(' + (video.currentTime / video.duration) + ')';
    });
    document.addEventListener('keydown', function (e) {
      if (sinema.hidden || bitti) return;
      if (e.key === 'Escape') finalOynat();
      // Odak film penceresinin dışına çıkmasın
      if (e.key === 'Tab') {
        var odaklar = [sesDugme, atlaDugme].concat(oynatDugme.hidden ? [] : [oynatDugme]);
        var i = odaklar.indexOf(document.activeElement);
        e.preventDefault();
        odaklar[(i + (e.shiftKey ? odaklar.length - 1 : 1)) % odaklar.length].focus();
      }
    });
    if (fragmanDugme) fragmanDugme.addEventListener('click', function () { baslat(true); });

    var izlendi = false;
    try { izlendi = sessionStorage.getItem('fragman-izlendi') === '1'; } catch (e) { /* gizli sekme */ }
    if (izlendi || azHareket || tasarruf) {
      kapat();
      siteyiAc(true);
      if (fragmanDugme) fragmanDugme.hidden = false;
    } else {
      baslat(false);
    }
  })();

  var NADIRLIK = { legend: 'EFSANE', diamond: 'ELMAS', gold: 'ALTIN', silver: 'GÜMÜŞ', bronze: 'BRONZ' };

  // ---------- Kartları doldur ----------
  function kartDoldur(k) {
    if (k.dataset.dolu) return;
    k.dataset.dolu = '1';
    var ic = document.createElement('div');
    ic.className = 'kart-ic';
    var img = document.createElement('img');
    img.src = '/img/c' + k.dataset.no + '.webp';
    img.alt = '';
    img.loading = 'lazy';
    img.decoding = 'async';
    img.width = 378;
    img.height = 480;
    ic.appendChild(img);
    var puan = document.createElement('span');
    puan.className = 'puan';
    puan.textContent = k.dataset.puan;
    var mevki = document.createElement('span');
    mevki.className = 'mevki';
    mevki.textContent = k.dataset.mevki;
    var ad = document.createElement('div');
    ad.className = 'ad';
    var b = document.createElement('b');
    b.textContent = k.dataset.ad;
    var s = document.createElement('small');
    s.textContent = '★ ' + (NADIRLIK[k.dataset.tier] || '') + ' ★';
    ad.appendChild(b);
    ad.appendChild(s);
    k.appendChild(ic);
    k.appendChild(puan);
    k.appendChild(mevki);
    k.appendChild(ad);
  }
  document.querySelectorAll('.kart[data-no]').forEach(kartDoldur);

  // ---------- Mağaza düğmeleri ----------
  var ua = navigator.userAgent || '';
  var ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  var android = /Android/.test(ua);
  document.querySelectorAll('[data-magaza="ios"]').forEach(function (a) {
    if (APP_STORE_URL) {
      a.href = APP_STORE_URL;
      a.removeAttribute('aria-disabled');
      a.querySelector('small').textContent = 'Hemen indir';
    } else {
      a.addEventListener('click', function (e) { e.preventDefault(); });
    }
  });
  var oncelik = ios ? (APP_STORE_URL ? 'ios' : null) : (android ? 'android' : null);
  if (oncelik) {
    document.querySelectorAll('[data-magaza="' + oncelik + '"]').forEach(function (a) { a.classList.add('oncelikli'); });
  }

  // ---------- Üst çubuk: kaydırınca arka plan ----------
  var ust = document.querySelector('.ust');
  function ustGuncelle() { ust.classList.toggle('dolu', window.scrollY > 40); }
  window.addEventListener('scroll', ustGuncelle, { passive: true });
  ustGuncelle();

  // ---------- Kaydırınca belirme + bir kerelik sahneler ----------
  var paket = document.querySelector('[data-paket]');
  var carpisma = document.querySelector('[data-carpisma]');

  function oynat(el) {
    el.classList.remove('oynat');
    void el.offsetWidth; // animasyonu baştan başlatmak için yeniden akış
    el.classList.add('oynat');
  }

  var gozcu = new IntersectionObserver(function (girdiler) {
    girdiler.forEach(function (g) {
      if (!g.isIntersecting) return;
      g.target.classList.add('gorundu');
      if (g.target === paket) { oynat(paket); kivilcimSac(); }
      if (g.target === carpisma) oynat(carpisma);
      gozcu.unobserve(g.target);
    });
  }, { threshold: 0.3 });
  document.querySelectorAll('.gorun').forEach(function (el) { gozcu.observe(el); });
  if (paket) gozcu.observe(paket);
  if (carpisma) gozcu.observe(carpisma);

  // Ekran dışındaki bölümlerin sürekli animasyonlarını durdur
  var uykucu = new IntersectionObserver(function (girdiler) {
    girdiler.forEach(function (g) { g.target.classList.toggle('uyku', !g.isIntersecting); });
  });
  document.querySelectorAll('.stad, .bolum').forEach(function (el) { uykucu.observe(el); });

  // ---------- Paket: tekrar aç (her seferinde başka bir kart) ----------
  var paketKartlari = [
    { tier: 'legend', no: '001', ad: 'Kızıl Duvar', mevki: 'KL', puan: '91', yazi: 'EFSANE!' },
    { tier: 'legend', no: '289', ad: 'Turbo Cem', mevki: 'FV', puan: '96', yazi: 'EFSANE!' },
    { tier: 'diamond', no: '064', ad: 'Dev Bora', mevki: 'DEF', puan: '88', yazi: 'ELMAS!' },
    { tier: 'legend', no: '316', ad: 'Aslan Kerem', mevki: 'OS', puan: '93', yazi: 'EFSANE!' },
    { tier: 'gold', no: '424', ad: 'Kartal Arda', mevki: 'OS', puan: '84', yazi: 'ALTIN!' },
    { tier: 'diamond', no: '280', ad: 'Kaya Murat', mevki: 'DEF', puan: '87', yazi: 'ELMAS!' }
  ];
  var paketSira = 0;
  var tekrar = document.querySelector('[data-paket-tekrar]');
  if (tekrar && paket) {
    tekrar.addEventListener('click', function () {
      paketSira = (paketSira + 1) % paketKartlari.length;
      var v = paketKartlari[paketSira];
      var eski = paket.querySelector('.acilan');
      var yeni = document.createElement('div');
      yeni.className = 'kart acilan';
      yeni.dataset.tier = v.tier;
      yeni.dataset.no = v.no;
      yeni.dataset.ad = v.ad;
      yeni.dataset.mevki = v.mevki;
      yeni.dataset.puan = v.puan;
      kartDoldur(yeni);
      eski.replaceWith(yeni);
      paket.querySelector('.efsane-yazi').textContent = v.yazi;
      oynat(paket);
      kivilcimSac();
    });
  }

  function kivilcimSac() {
    if (azHareket || !paket) return;
    var kap = paket.querySelector('.kivilcimlar');
    setTimeout(function () {
      kap.textContent = '';
      var renkler = ['#ffd25a', '#ff6bd6', '#6bf0ff', '#ffffff', '#a35bea'];
      for (var i = 0; i < 40; i++) {
        var s = document.createElement('span');
        s.className = 'kivilcim';
        var aci = Math.random() * Math.PI * 2;
        var uz = 120 + Math.random() * 220;
        s.style.setProperty('--dx', Math.cos(aci) * uz + 'px');
        s.style.setProperty('--dy', Math.sin(aci) * uz + 'px');
        s.style.setProperty('--renk', renkler[i % renkler.length]);
        s.style.animationDelay = Math.random() * 0.2 + 's';
        kap.appendChild(s);
      }
    }, 1250);
  }

  // ---------- 3D kart halkası ----------
  var halkaSahne = document.querySelector('[data-halka]');
  if (halkaSahne) {
    var halka = halkaSahne.querySelector('.halka');
    var liste = [
      ['legend', '019', 'Şimşek Kaan', 'FV', '94'], ['diamond', '028', 'Mavi Rüzgar', 'FV', '88'],
      ['gold', '046', 'Yıldız Ayla', 'OS', '90'], ['silver', '064', 'Dev Bora', 'DEF', '80'],
      ['legend', '001', 'Kızıl Duvar', 'KL', '91'], ['gold', '091', 'Uçan Deniz', 'FV', '86'],
      ['bronze', '118', 'Neşe Selin', 'OS', '74'], ['diamond', '136', 'Pençe Emir', 'KL', '87'],
      ['gold', '262', 'Ateş Elif', 'FV', '85'], ['silver', '280', 'Kaya Murat', 'DEF', '79'],
      ['legend', '289', 'Turbo Cem', 'FV', '96'], ['diamond', '316', 'Aslan Kerem', 'OS', '89']
    ];
    var adet = liste.length;
    liste.forEach(function (v, i) {
      var k = document.createElement('div');
      k.className = 'kart';
      k.dataset.tier = v[0];
      k.dataset.no = v[1];
      k.dataset.ad = v[2];
      k.dataset.mevki = v[3];
      k.dataset.puan = v[4];
      kartDoldur(k);
      halka.appendChild(k);
    });
    var kartlar = halka.children;
    var aci = 0, hiz = azHareket ? 0 : 0.12, surukle = null, gorunur = false;
    function yaricap() {
      var g = kartlar[0].offsetWidth || 180;
      return Math.max(g * 1.9, g * adet / (2 * Math.PI) * 1.25);
    }
    function ciz() {
      var r = yaricap();
      for (var i = 0; i < adet; i++) {
        var a = aci + (360 / adet) * i;
        var rad = a * Math.PI / 180;
        var on = Math.cos(rad); // 1 = en önde
        var k = kartlar[i];
        k.style.transform = 'rotateY(' + a + 'deg) translateZ(' + r + 'px)';
        k.style.filter = 'brightness(' + (0.45 + 0.55 * (on + 1) / 2).toFixed(2) + ')';
        k.style.zIndex = Math.round((on + 1) * 50);
      }
      halka.style.transform = 'translateZ(' + (-r * 0.6) + 'px) rotateX(-6deg)';
    }
    function dongu() {
      if (gorunur && !surukle) { aci -= hiz; ciz(); }
      requestAnimationFrame(dongu);
    }
    new IntersectionObserver(function (g) { gorunur = g[0].isIntersecting; }).observe(halkaSahne);
    halkaSahne.addEventListener('pointerdown', function (e) {
      surukle = { x: e.clientX, a: aci, son: e.clientX, t: performance.now() };
      halkaSahne.setPointerCapture(e.pointerId);
    });
    halkaSahne.addEventListener('pointermove', function (e) {
      if (!surukle) return;
      aci = surukle.a + (e.clientX - surukle.x) * 0.35;
      var simdi = performance.now();
      hiz = -((e.clientX - surukle.son) * 0.35) / Math.max(16, simdi - surukle.t) * 16;
      surukle.son = e.clientX;
      surukle.t = simdi;
      ciz();
    });
    function birak() {
      if (!surukle) return;
      surukle = null;
      // Fırlatma hızı yavaşça normale döner
      var hedef = azHareket ? 0 : 0.12;
      (function yavasla() {
        hiz += (hedef - hiz) * 0.04;
        if (Math.abs(hiz - hedef) > 0.01) requestAnimationFrame(yavasla); else hiz = hedef;
      })();
    }
    halkaSahne.addEventListener('pointerup', birak);
    halkaSahne.addEventListener('pointercancel', birak);
    window.addEventListener('resize', ciz);
    ciz();
    requestAnimationFrame(dongu);
  }

  // ---------- Fare / eğimle 3D döndürme ----------
  var uclu = document.querySelector('[data-egim]');
  if (uclu && !azHareket) {
    var stad = document.querySelector('.stad');
    stad.addEventListener('pointermove', function (e) {
      if (e.pointerType !== 'mouse') return;
      var r = stad.getBoundingClientRect();
      var x = (e.clientX - r.left) / r.width - 0.5;
      var y = (e.clientY - r.top) / r.height - 0.5;
      uclu.style.transform = 'rotateY(' + (x * 24) + 'deg) rotateX(' + (-y * 16) + 'deg)';
    });
    stad.addEventListener('pointerleave', function () { uclu.style.transform = ''; });
    // Telefon eğimi (izin istemeyen tarayıcılarda çalışır; iOS izin ister, orada atlanır)
    window.addEventListener('deviceorientation', function (e) {
      if (e.gamma == null) return;
      var gx = Math.max(-25, Math.min(25, e.gamma));
      var by = Math.max(-25, Math.min(25, (e.beta || 45) - 45));
      uclu.style.transform = 'rotateY(' + (gx * 0.8) + 'deg) rotateX(' + (-by * 0.5) + 'deg)';
    });
  }

  document.querySelectorAll('[data-egim-kucuk]').forEach(function (el) {
    if (azHareket) return;
    el.addEventListener('pointermove', function (e) {
      if (e.pointerType !== 'mouse') return;
      var r = el.getBoundingClientRect();
      var x = (e.clientX - r.left) / r.width - 0.5;
      var y = (e.clientY - r.top) / r.height - 0.5;
      el.style.transform = 'rotateY(' + (x * 18) + 'deg) rotateX(' + (-y * 18) + 'deg) translateZ(10px)';
    });
    el.addEventListener('pointerleave', function () { el.style.transform = ''; });
  });

  // ---------- Tribün: kalabalık ve kamera flaşları ----------
  var tuval = document.querySelector('.tribun');
  if (tuval && tuval.getContext) {
    var c = tuval.getContext('2d');
    var W = tuval.width, H = tuval.height;
    var renk = ['#ff5fa2', '#ffd25a', '#5fc8ff', '#a35bea', '#ff8a3d', '#7cf0ad', '#ffffff'];
    var seyirci = [];
    for (var sira = 0; sira < 9; sira++) {
      var y = H * 0.18 + sira * (H * 0.09);
      var bos = 6 + sira * 1.2;
      for (var x = (sira % 2) * bos / 2; x < W; x += bos) {
        seyirci.push({ x: x, y: y, r: 2 + sira * 0.28, c: renk[(Math.random() * renk.length) | 0], f: Math.random() * 6.28 });
      }
    }
    var flaslar = [];
    var stadGorunur = true;
    new IntersectionObserver(function (g) { stadGorunur = g[0].isIntersecting; }).observe(tuval);
    var t0 = performance.now();
    (function cizTribun(t) {
      requestAnimationFrame(cizTribun);
      if (!stadGorunur) return;
      var zaman = (t - t0) / 1000;
      c.clearRect(0, 0, W, H);
      // Tribün gövdesi
      var gr = c.createLinearGradient(0, 0, 0, H);
      gr.addColorStop(0, '#2a1170');
      gr.addColorStop(1, '#3a1a8c');
      c.fillStyle = gr;
      c.fillRect(0, H * 0.12, W, H);
      // Seyirciler (dalga hareketi)
      for (var i = 0; i < seyirci.length; i++) {
        var s = seyirci[i];
        var dalga = azHareket ? 0 : Math.max(0, Math.sin(zaman * 2.2 - s.x / 90)) * 3;
        c.fillStyle = s.c;
        c.globalAlpha = 0.75;
        c.beginPath();
        c.arc(s.x, s.y - dalga, s.r, 0, 6.283);
        c.fill();
      }
      c.globalAlpha = 1;
      // Reklam panosu şeridi
      var pano = c.createLinearGradient(0, 0, W, 0);
      ['#e0325c', '#5f3dd6', '#37b5f0', '#e0325c', '#5f3dd6'].forEach(function (r, i, d) { pano.addColorStop(i / (d.length - 1), r); });
      c.fillStyle = pano;
      c.fillRect(0, H * 0.94, W, H * 0.06);
      // Kamera flaşları
      if (!azHareket && Math.random() < 0.35) {
        flaslar.push({ x: Math.random() * W, y: H * 0.15 + Math.random() * H * 0.75, o: 1 });
      }
      for (var j = flaslar.length - 1; j >= 0; j--) {
        var f = flaslar[j];
        var rg = c.createRadialGradient(f.x, f.y, 0, f.x, f.y, 14);
        rg.addColorStop(0, 'rgba(255,255,255,' + f.o + ')');
        rg.addColorStop(1, 'rgba(255,255,255,0)');
        c.fillStyle = rg;
        c.fillRect(f.x - 14, f.y - 14, 28, 28);
        f.o -= 0.12;
        if (f.o <= 0) flaslar.splice(j, 1);
      }
    })(t0);
  }
})();
