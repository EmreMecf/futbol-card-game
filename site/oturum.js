// =====================================================================
// Futbol Card Arena — sitedeki oturum (ana sayfa ve /hesap ortak)
// Oturumun kendisi sunucunun HttpOnly çerezindedir; bu betik onu okuyamaz.
// Tarayıcıda yalnız kullanıcı adı saklanır: üst menüde göstermek için.
// =====================================================================
(function () {
  'use strict';
  var yerel = location.hostname === 'localhost';
  var AD = 'fca_ad';

  var fca = window.FCA = {
    api: yerel ? 'http://localhost:8080/api' : 'https://api.futbolcardarena.com/api',
    oyun: yerel ? 'http://localhost:5593/' : 'https://oyna.futbolcardarena.com/',
    ad: function () { try { return localStorage.getItem(AD); } catch (e) { return null; } },
    adYaz: function (ad) {
      try { if (ad) localStorage.setItem(AD, ad); else localStorage.removeItem(AD); } catch (e) { /* depo kapalı */ }
      fca.ciz();
    },
    // Giriş yapıldıysa Oyna doğrudan oyunu açar, yapılmadıysa giriş sayfasını
    ciz: function () {
      var ad = fca.ad();
      document.querySelectorAll('[data-oyna]').forEach(function (a) { a.href = ad ? fca.oyun : '/hesap'; });
      document.querySelectorAll('[data-hesap]').forEach(function (a) { a.textContent = ad || 'Giriş'; });
      document.querySelectorAll('[data-misafir]').forEach(function (a) { a.hidden = !!ad; });
    }
  };
  fca.ciz();
  window.addEventListener('pageshow', fca.ciz);
})();
