// OYUNCU SİMÜLASYONU — 100'er yapay oyuncu (gerçek sunucu, gerçek PostgreSQL, HTTP)
//
//   PGHOST=127.0.0.1 PGUSER=futbol PGPASSWORD=... node tool/ekonomi/oyuncu_simulasyonu.mjs [100] ['yeni|paket']
//   İkinci değer yalnız adı eşleşen bölümleri çalıştırır ('yeni' hep gerekir;
//   Günün Maçı bölümleri için 'oyuncu maçı' da gerekir: ilk maçtan önce kapalıdır).
//
// SENTETİKTİR: robotların sayıları gerçek oyuncu verisi olarak sunulmaz.
// bot_e2e.mjs gibi kendi GEÇİCİ veritabanını kurar, sunucuyu ayrı portta açar ve
// sonunda ikisini de kaldırır. Yalnız bu bilgisayardaki PostgreSQL'e bağlanır.
//
// Senaryolar: yeni oyuncu · paket (cevap kaybolur, aynı sipariş çift gider) ·
// arama iptali (eşleşmeyle yarışır) · bot maçı · oyuncu maçı, her maçta bir
// oyuncu 8 sn kopar · kötü bağlantıyla Günün Maçı araması · üç gün sonra dönen.
// Süreler bu bilgisayarın yükünü de içerir; yük testi değildir.
import { execFileSync, spawn } from 'node:child_process';
import { randomBytes, randomUUID } from 'node:crypto';
import { createWriteStream, mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const KOK = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const N = Number(process.argv[2] ?? 100);
const PSQL = process.env.PSQL ?? 'psql';
const HOST = process.env.PGHOST ?? '127.0.0.1';
if (!['127.0.0.1', 'localhost', '::1'].includes(HOST)) throw new Error(`Yalnız yerel PostgreSQL: PGHOST=${HOST}`);
const PORT = process.env.E2E_PORT ?? '8096';
const API = `http://127.0.0.1:${PORT}/api`;
const DB = `futbol_simulasyon_${process.pid}`;
const ortam = { ...process.env, PGHOST: HOST, PGUSER: process.env.PGUSER ?? 'futbol', PGCLIENTENCODING: 'UTF8', PGOPTIONS: '-c client_min_messages=warning' };
const psql = (db, ...a) => execFileSync(PSQL, ['-X', '-q', '-v', 'ON_ERROR_STOP=1', '-d', db, ...a], { env: ortam, cwd: KOK, stdio: ['ignore', 'pipe', 'inherit'] }).toString().trim();
const sql = (s) => psql(DB, '-Atc', s);
const bekle = (ms) => new Promise((r) => setTimeout(r, ms));
const rast = (a, b) => a + Math.random() * (b - a);
const aramaId = () => randomUUID().replaceAll('-', '');
const yuzdelik = (d, p) => { const s = [...d].sort((x, y) => x - y); return s[Math.min(s.length - 1, Math.floor(s.length * p))]; };
let hata = 0;
const kontrol = (ad, kosul, ek = '') => { console.log(`${kosul ? 'GECTI' : 'KALDI'}  ${ad}${ek === '' ? '' : '  ' + ek}`); if (!kosul) hata++; };

const gunluk = join(mkdtempSync(join(tmpdir(), 'sim-')), 'sunucu.txt');
const win = process.platform === 'win32';
let sunucu = null;
async function sunucuAc() {
  sunucu = spawn(win ? 'dart.bat' : 'dart', ['bin/server.dart'], {
    cwd: join(KOK, 'server'), detached: !win, shell: win, stdio: ['ignore', 'pipe', 'pipe'],
    env: { ...ortam, DB_HOST: HOST, DB_NAME: DB, DB_USER: ortam.PGUSER, DB_PASSWORD: process.env.PGPASSWORD ?? '', PORT, ENVIRONMENT: 'development', AUTH_RATE_LIMIT: '100000', SWEEP_INTERVAL_SECONDS: '1' },
  });
  const yaz = createWriteStream(gunluk, { flags: 'a' });
  sunucu.stdout.pipe(yaz, { end: false });
  sunucu.stderr.pipe(yaz, { end: false });
  for (let i = 0; i < 120; i++) {
    if (await fetch(`${API}/health`).then((r) => r.ok, () => false)) return;
    await bekle(500);
  }
  throw new Error('sunucu açılmadı:\n' + readFileSync(gunluk, 'utf8').slice(-2000));
}
function sunucuKapat() {
  if (!sunucu) return;
  try {
    win ? execFileSync('taskkill', ['/F', '/T', '/PID', String(sunucu.pid)], { stdio: 'ignore' }) : process.kill(-sunucu.pid, 'SIGKILL');
  } catch { /* zaten kapanmış */ }
}

const sureler = [];
let sunucuHatasi = 0;
async function iste(o, yontem, yol, govde, basliklar = {}) {
  const t = performance.now();
  const r = await fetch(API + yol, {
    method: yontem,
    headers: { 'content-type': 'application/json', ...(o.jeton ? { authorization: `Bearer ${o.jeton}` } : {}), ...basliklar },
    body: govde === undefined ? undefined : JSON.stringify(govde),
  });
  const veri = await r.json().catch(() => null);
  sureler.push(performance.now() - t);
  if (r.status >= 500) { sunucuHatasi++; if (sunucuHatasi <= 5) console.log(`  ${yontem} ${yol} -> ${r.status} ${JSON.stringify(veri).slice(0, 200)}`); }
  return { durum: r.status, veri };
}
// En çok [k] iş aynı anda
async function sirayla(liste, k, is_) {
  const kalan = [...liste.entries()];
  const sonuc = [];
  await Promise.all(Array.from({ length: k }, async () => {
    for (let x; (x = kalan.shift());) sonuc[x[0]] = await is_(x[1], x[0]);
  }));
  return sonuc;
}
async function bolum(ad, is_) {
  if (process.argv[3] && !new RegExp(process.argv[3]).test(ad)) return;
  sureler.length = 0;
  const t = Date.now();
  await is_();
  console.log(`== ${ad}: ${((Date.now() - t) / 1000).toFixed(1)} sn, ${sureler.length} istek, p50 ${yuzdelik(sureler, 0.5)?.toFixed(0)} ms, p95 ${yuzdelik(sureler, 0.95)?.toFixed(0)} ms\n`);
}

async function hamle(o, id) {
  const s = (await iste(o, 'GET', `/match/${id}/state`)).veri;
  if (s?.status !== 'active' || (s.phase === 'position' && !s.am_i_lead) || (s.phase === 'pick' && s.i_have_played)) return s;
  const el = (await iste(o, 'GET', `/match/${id}/hand`)).veri.cards.filter((k) => !k.is_played);
  if (s.phase === 'position') {
    for (const p of new Set(el.map((k) => k.position))) if ((await iste(o, 'POST', `/match/${id}/position`, { position: p })).durum === 200) break;
  } else {
    const uygun = el.filter((x) => x.position === s.required_position);
    const k = uygun[Math.floor(Math.random() * uygun.length)];
    if (!k) return s;
    // Enerjisi yeten taktiği dener, yetmezse taktiksiz oynar
    const tactic = ['high_press', 'counter_attack', 'defensive_wall'][Math.floor(Math.random() * 3)];
    const r = await iste(o, 'POST', `/match/${id}/play`, { user_card_id: k.user_card_id, tactic });
    if (r.durum !== 200) await iste(o, 'POST', `/match/${id}/play`, { user_card_id: k.user_card_id });
  }
  return s;
}
/** Maçı sonuna kadar oynar. [kopma]: 3. turda bu kadar ms hiç istek gitmez */
async function oyna(o, id, kopma = 0) {
  const son = Date.now() + 5 * 60 * 1000;
  while (Date.now() < son) {
    const s = await hamle(o, id);
    if (s?.status && s.status !== 'active') return s;
    if (kopma && s?.round_number >= 3) {
      await bekle(kopma);
      const d = (await iste(o, 'GET', '/match/active')).veri;
      o.dondu = (d?.match_id ?? null) === id || (await iste(o, 'GET', `/match/${id}/state`)).veri.status === 'finished';
      kopma = 0;
    }
    await bekle(rast(900, 1500));
  }
  return { status: 'bitmedi' };
}

try {
  psql('postgres', '-c', `create database ${DB}`);
  const dosyalar = execFileSync('git', ['ls-files', 'database/migrations/*.sql'], { cwd: KOK }).toString().trim().split('\n').sort();
  psql(DB, ...dosyalar.flatMap((d) => ['-c', 'begin', '-f', d, '-c', 'commit']));
  sql("update app_environment set stage = 'production'");
  psql(DB, '-f', 'scripts/production-enable-game.sql');
  await sunucuAc();
  console.log(`== SENTETİK simülasyon: ${N} yapay oyuncu, ${dosyalar.length} göç\n`);
  const oyuncular = Array.from({ length: N }, (_, i) => ({ ad: `sim_${i}`, sifre: randomBytes(9).toString('hex') }));
  const altinlar = () => new Map(sql("select username || ',' || coins from users where username like 'sim\\_%'").split('\n').map((s) => s.trim().split(',')).map(([a, c]) => [a, Number(c)]));

  await bolum(`${N} yeni oyuncu`, async () => {
    await sirayla(oyuncular, 8, async (o) => {
      const v = (await iste(o, 'POST', '/auth/register', { email: `${o.ad}@test.local`, password: o.sifre, username: o.ad })).veri;
      o.jeton = v?.tokens?.access_token ?? v?.access_token;
      o.deste = (await iste(o, 'GET', '/game/decks')).veri?.decks?.find((d) => d.is_active)?.id;
    });
    kontrol('hepsi kayıt oldu ve 11 kartlık geçerli kadroyla başladı', sql(`select count(*) from decks d join users u on u.id = d.owner_id where u.username like 'sim\\_%' and d.is_active and validate_deck(u.id, d.id) is null`) === String(N));
  });

  await bolum(`${N} paket, ilk cevap kaybolur ve sipariş çift gider`, async () => {
    sql("update users set coins = 5000 where username like 'sim\\_%'");
    const kart0 = Number(sql("select count(*) from user_cards c join users u on u.id = c.owner_id where u.username like 'sim\\_%'"));
    const uygun = await sirayla(oyuncular, 10, async (o) => {
      const b = { 'idempotency-key': randomUUID() };
      const ac = () => iste(o, 'POST', '/game/packs/standard/open', {}, b);
      const [x] = await Promise.all([ac(), bekle(rast(0, 40)).then(ac)]); // cevapların ikisi de "kayıp"
      const kayit = await iste(o, 'GET', '/game/packs/standard/order', undefined, b);
      const tekrar = await ac();
      const k = (v) => JSON.stringify((v?.cards ?? []).map((c) => c.user_card_id ?? c.id));
      o.paket = (tekrar.veri?.cards ?? []).length;
      return x.durum !== 500 && kayit.durum === 200 && k(kayit.veri?.result) === k(tekrar.veri) && o.paket > 0;
    });
    kontrol('sipariş sorgusu ile yeniden deneme aynı kartları verdi', uygun.every(Boolean), `${uygun.filter(Boolean).length}/${N}`);
    kontrol('her oyuncudan bir kez 500 altın düştü', [...altinlar().values()].every((c) => c === 4500));
    const kart1 = Number(sql("select count(*) from user_cards c join users u on u.id = c.owner_id where u.username like 'sim\\_%'"));
    kontrol('kartlar bir kez verildi', kart1 - kart0 === oyuncular.reduce((t, o) => t + o.paket, 0), `+${kart1 - kart0}`);
  });

  await bolum(`${N} arama iptali, eşleşmeyle yarışır`, async () => {
    const son = await sirayla(oyuncular, 25, async (o) => {
      const id = aramaId();
      const ara = iste(o, 'POST', '/match/find', { deck_id: o.deste, search_id: id });
      await bekle(rast(0, 120));
      const iptal = await iste(o, 'POST', '/match/cancel', { search_id: id });
      await ara;
      const gec = await iste(o, 'POST', '/match/find', { deck_id: o.deste, search_id: id }); // yolda kalmış eski istek
      return { mac: iptal.veri?.match_id ?? null, gec: gec.veri?.match_id ?? null };
    });
    const aktif = new Map(sql("select username || ',' || coalesce(get_active_match_id(id)::text, '') from users where username like 'sim\\_%'").split('\n').map((s) => s.trim().split(',')));
    kontrol('kuyrukta kalan yok', sql("select count(*) from matchmaking_queue where status = 'searching'") === '0');
    kontrol('maçı olan her oyuncu bunu iptal cevabından öğrendi', oyuncular.every((o, i) => (aktif.get(o.ad) || null) === son[i].mac), `${son.filter((s) => s.mac).length} oyuncu iptalden önce eşleşmişti`);
    sql("select surrender_match(player1_id, id) from matches where status = 'active'");
  });

  await bolum(`${N} oyuncu maçı, her birinde bir oyuncu 8 sn kopar`, async () => {
    const bekleme = [];
    const maclar = new Map();
    for (let tur = 0; tur < 2; tur++) {
      await sirayla(oyuncular, N, async (o, i) => {
        await bekle(rast(0, 4000));
        const id = aramaId();
        const t = Date.now();
        let m;
        while (!m && Date.now() - t < 60000) {
          m = (await iste(o, 'POST', '/match/find', { deck_id: o.deste, search_id: id })).veri?.match_id;
          if (!m) await bekle(4000);
        }
        bekleme.push((Date.now() - t) / 1000);
        const ilk = !maclar.has(m);
        maclar.set(m, (maclar.get(m) ?? 0) + 1);
        o.dondu = true;
        const s = await oyna(o, m, ilk ? 8000 : 0);
        if (s.status !== 'finished' || !o.dondu) maclar.set(m, -100);
      });
    }
    const insan = Number(sql("select count(*) from matches m where mode = 'ranked' and id = any (array['" + [...maclar.keys()].join("','") + "']::uuid[]) and not exists (select 1 from users u where u.id in (m.player1_id, m.player2_id) and u.is_bot)"));
    kontrol('hepsi bitti; kopan oyuncu aynı maça döndü', [...maclar.values()].every((n) => n > 0), `${maclar.size} maç, ${insan} oyuncu-oyuncu, ${maclar.size - insan} botla`);
    console.log(`  eşleşme süresi: p50 ${yuzdelik(bekleme, 0.5).toFixed(1)} sn, p95 ${yuzdelik(bekleme, 0.95).toFixed(1)} sn, en çok ${Math.max(...bekleme).toFixed(1)} sn`);
  });

  await bolum(`${N} bot maçı (Günün Maçı)`, async () => {
    const once = altinlar();
    const son = await sirayla(oyuncular, N, async (o, i) => {
      await bekle(i * 60);
      const m = (await iste(o, 'POST', '/daily-match/start', {})).veri?.match_id;
      return { m, s: m ? await oyna(o, m) : null };
    });
    kontrol('hepsi başladı ve bitti', son.every((x) => x.s?.status === 'finished'), `${son.filter((x) => x.s?.status === 'finished').length}/${N}`);
    const ozet = sql("select count(*) filter (where u.id = m.winner_id) || ' galibiyet, ' || count(*) filter (where m.winner_id is null) || ' beraberlik, ' || count(*) filter (where m.winner_id <> u.id) || ' yenilgi; ortalama ' || round(avg((select count(*) from match_rounds r where r.match_id = m.id)), 1) || ' tur' from matches m join users u on u.id in (m.player1_id, m.player2_id) and not u.is_bot where m.id = any (array['" + son.map((x) => x.m).filter(Boolean).join("','") + "']::uuid[])");
    const sonra = altinlar();
    const kazanan = new Map(sql("select m.id || ',' || u.username from matches m join users u on u.id = m.winner_id").split('\n').map((x) => x.trim().split(',')));
    const galip = oyuncular.map((o, i) => kazanan.get(son[i].m) === o.ad);
    kontrol('ödül: kazanana 50 altın, ötekine 0', oyuncular.every((o, i) => sonra.get(o.ad) - once.get(o.ad) === (galip[i] ? 50 : 0)), ozet);
  });

  await bolum(`${N} kötü bağlantılı oyuncu Günün Maçı arar`, async () => {
    const son = await sirayla(oyuncular, N, async (o) => {
      await bekle(rast(0, 25000));
      const id = aramaId();
      const aralik = [2200, 4000, 6500, 9000][Math.floor(Math.random() * 4)];
      const t = Date.now();
      let m, kayip = 0;
      while (!m && Date.now() - t < 60000) {
        const r = await iste(o, 'POST', '/daily-match/start', { search_id: id });
        if (r.durum >= 400) o.ret = `${r.durum} ${r.veri?.code}`;
        if (Math.random() < 0.2) kayip++; // cevap yolda kayboldu
        else m = r.veri?.match_id;
        if (!m) await bekle(aralik);
      }
      const sure = (Date.now() - t) / 1000;
      return { m, sure, kayip, gecikme: sure - 20 - ((kayip + 1) * aralik) / 1000 };
    });
    kontrol('kimse sonsuz aramada kalmadı', son.every((x) => x.m && x.gecikme < 3), `en uzun ${Math.max(...son.map((x) => x.sure)).toFixed(1)} sn, ${son.reduce((t, x) => t + x.kayip, 0)} kayıp cevap, maçsız kalan: ${son.map((x, i) => (x.m ? '' : oyuncular[i].ret ?? 'nedensiz')).filter(Boolean).join(', ') || 'yok'}`);
    const bot = Number(sql(`select count(*) from matches m join users u on u.id in (m.player1_id, m.player2_id) and u.is_bot where m.id = any (array['${son.map((x) => x.m).filter(Boolean).join("','")}']::uuid[])`));
    console.log(`  ${bot} oyuncuya bot, ${N - bot} oyuncuya gerçek rakip geldi; süre p50 ${yuzdelik(son.map((x) => x.sure), 0.5).toFixed(1)} sn, p95 ${yuzdelik(son.map((x) => x.sure), 0.95).toFixed(1)} sn`);
    sql("select surrender_match(player1_id, id) from matches where status = 'active'");
  });

  await bolum(`${N} oyuncu üç gün sonra döner`, async () => {
    const varlik = () => sql("select md5(string_agg(u.coins || '/' || u.mmr || '/' || (select count(*) from user_cards c where c.owner_id = u.id), ',' order by u.username)) from users u where username like 'sim\\_%'");
    const once = varlik();
    sql("update users set last_seen_at = now() - interval '3 days' where username like 'sim\\_%'");
    const uygun = await sirayla(oyuncular, 8, async (o) => {
      const v = (await iste(o, 'POST', '/auth/login', { email: `${o.ad}@test.local`, password: o.sifre })).veri;
      o.jeton = v?.tokens?.access_token ?? v?.access_token;
      const [ben, deste, gun, kart] = await Promise.all(['/me', '/game/decks', '/daily-match', '/game/inventory'].map((y) => iste(o, 'GET', y)));
      return !!o.jeton && [ben, deste, gun, kart].every((r) => r.durum === 200);
    });
    kontrol('hepsi girdi; altın, puan ve kartlar aynı', uygun.every(Boolean) && varlik() === once, `${uygun.filter(Boolean).length}/${N}`);
  });

  console.log('== Bütün simülasyonun sonunda');
  kontrol('sunucu 5xx dönmedi', sunucuHatasi === 0, `${sunucuHatasi}`);
  kontrol('sunucu hata kaydı yok', sql('select count(*) from economy_errors') === '0', sql("select coalesce(string_agg(distinct context || ': ' || error, ' | '), '') from economy_errors"));
  kontrol('aynı ödeme anahtarı iki kez işlenmedi', sql('select count(*) from (select idempotency_key from economy_ledger where idempotency_key is not null group by 1 having count(*) > 1) x') === '0');
  kontrol('ödenmemiş etkinlik ödülü yok', sql('select count(*) from event_payout_problems()') === '0');
  kontrol('maç dışında kilitli kart yok', sql("select count(*) from user_cards c join matches m on m.id = c.locked_match_id where m.status <> 'active'") === '0');
  kontrol('kimsenin iki süren maçı yok', sql("select count(*) from (select u from (select player1_id u from matches where status = 'active' union all select player2_id from matches where status = 'active') a group by u having count(*) > 1) x") === '0');
  kontrol('eksi bakiye yok', sql('select count(*) from users where coins < 0 or gems < 0') === '0');
} catch (e) {
  hata++;
  console.log('KALDI  beklenmeyen hata:', String(e.stack ?? e).slice(0, 1500));
} finally {
  sunucuKapat();
  await bekle(500);
  try { psql('postgres', '-c', `drop database if exists ${DB} with (force)`); } catch { console.log('UYARI: silinemeyen geçici veritabanı', DB); }
}
console.log(hata ? `\n${hata} KONTROL KALDI (sunucu günlüğü: ${gunluk})` : '\nTÜM KONTROLLER GEÇTİ (sentetik)');
process.exit(hata ? 1 : 0);
