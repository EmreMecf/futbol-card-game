// Kart kataloğu: arama, süzgeç ve kart penceresi. Bütün veri sayfadaki
// düğmelerin data-* alanlarındadır; betik çalışmazsa liste yine okunur.
(() => {
  const MEVKI = { GK: 'Kaleci', DEF: 'Defans', MID: 'Orta saha', FWD: 'Forvet' };
  const OZELLIK = ['Şut', 'Hız', 'Dribling', 'Hızlanma', 'Defans', 'Fizik'];
  const kartlar = [...document.querySelectorAll('.k')];
  const form = document.querySelector('.suzgec');
  const sayac = document.querySelector('.sayac');
  const bos = document.querySelector('.bos');
  const pencere = document.querySelector('.pencere');
  const bul = (s) => pencere.querySelector(s);
  // "Yılmaz" yazan da "Yilmaz"ı bulsun
  const sade = (s) => s.toLocaleLowerCase('tr').replace(/ı/g, 'i').normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  const metin = new Map(kartlar.map((k) => [k, sade([k.querySelector('strong').textContent, k.dataset.c, k.dataset.l, k.dataset.u].join(' '))]));
  let gorunen = kartlar;
  let acik = null;

  function suz() {
    const ara = sade(form.ara.value.trim());
    gorunen = kartlar.filter((k) => {
      const uyar = (!form.s.value || k.dataset.s === form.s.value) && (!form.m.value || k.dataset.m === form.m.value) && metin.get(k).includes(ara);
      k.parentElement.hidden = !uyar;
      return uyar;
    });
    sayac.textContent = `${gorunen.length} kart`;
    bos.hidden = gorunen.length > 0;
  }

  function satir(dl, ad, ...degerler) {
    const dt = document.createElement('dt');
    dt.textContent = ad;
    dl.append(dt, ...degerler.map((d) => {
      const dd = document.createElement('dd');
      dd.append(d);
      return dd;
    }));
  }

  function goster(k) {
    acik = k;
    const d = k.dataset;
    const guc = Number(k.querySelector('b').textContent);
    pencere.className = `pencere ${d.s}`;
    bul('.p-resim').src = k.querySelector('img').src;
    bul('#p-ad').textContent = k.querySelector('strong').textContent;
    bul('.p-alt').textContent = `${k.querySelector('small').textContent} · ${MEVKI[d.m]}`;
    bul('.p-guc b').textContent = guc;
    const oz = bul('.p-ozellik');
    oz.replaceChildren();
    d.o.split(',').forEach((v, i) => {
      const cubuk = document.createElement('div');
      const dolu = document.createElement('span');
      cubuk.className = 'cubuk';
      dolu.style.width = `${v}%`;
      cubuk.append(dolu);
      satir(oz, OZELLIK[i], cubuk, v);
    });
    const bilgi = bul('.p-bilgi');
    bilgi.replaceChildren();
    satir(bilgi, 'Takım', d.c);
    satir(bilgi, 'Lig', d.l);
    satir(bilgi, 'Ülke', d.u);
    satir(bilgi, 'Seviye 4 / 7 / 10 gücü', `${guc + 1} / ${guc + 2} / ${guc + 3}`);
    if (d.a) satir(bilgi, 'Albüm', d.a);
    bul('.p-not').textContent = d.s === 'legend'
      ? 'Efsane kart, Efsane olmayan her kartı güç farkına bakmadan yener. İki Efsane karşılaşırsa toplam güç belirler.'
      : 'Turu güç ve taktik bonusu kazandırır; altı özellik sonucu değiştirmez.';
    const i = gorunen.indexOf(k);
    pencere.querySelectorAll('[data-yon]').forEach((b) => { b.disabled = i < 0 || !gorunen[i + Number(b.dataset.yon)]; });
    history.replaceState(null, '', `#${k.id}`);
    if (!pencere.open) pencere.showModal();
  }

  function adresten() {
    const k = kartlar.find((x) => `#${x.id}` === location.hash);
    if (k) goster(k);
  }

  form.hidden = false;
  form.addEventListener('input', suz);
  form.addEventListener('submit', (e) => e.preventDefault());
  document.querySelector('.kartlar').addEventListener('click', (e) => {
    const k = e.target.closest('.k');
    if (k) goster(k);
  });
  pencere.addEventListener('click', (e) => {
    const yon = e.target.closest('[data-yon]');
    if (yon) goster(gorunen[gorunen.indexOf(acik) + Number(yon.dataset.yon)]);
    else if (e.target === pencere || e.target.closest('.kapat')) pencere.close();
  });
  pencere.addEventListener('close', () => {
    history.replaceState(null, '', location.pathname);
    // Gezinince son bakılan karta dönülür
    acik?.focus();
  });
  window.addEventListener('hashchange', adresten);
  suz(); // tarayıcı geri gelince form değerlerini saklayabilir
  adresten();
})();
