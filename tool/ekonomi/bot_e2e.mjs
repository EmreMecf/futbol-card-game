// V2 + BOT PROFİLİ — uçtan uca (gerçek sunucu, gerçek PostgreSQL, HTTP istekleri)
//
//   PGHOST=127.0.0.1 PGUSER=futbol PGPASSWORD=... node tool/ekonomi/bot_e2e.mjs
//
// Kendi GEÇİCİ veritabanını kurar (git'e kayıtlı migration'lar), sunucuyu ayrı
// bir portta başlatır, sonunda ikisini de kaldırır. Yalnız bu bilgisayardaki
// PostgreSQL'e bağlanır; başka adres verilirse çalışmaz. Hiçbir özellik
// anahtarını değiştirmez: migration'ların kurduğu V2 profilini doğrular.
// (scripts/uctan-uca-test.sh eski, uzun akademili profili tarayıcıda dener.)
//
// Senaryolar: geçerli ayarlar · kısa akademi olayları · iki gerçek oyuncu
// birbirini bulur (bot değil) ve tam maç oynar · iptal kesindir · tek oyuncuya
// bot gelir, sunucu maç ortasında yeniden başlar, maç biter · yarım yanıt
// sonrası aynı anahtarla paket · Günün Maçı ve seri · Günün Maçı'nda iki gerçek
// oyuncu, iptal ve 20 sn sonra bot.
//
// PSQL: psql yolu. E2E_PORT: sunucu portu (varsayılan 8097).
import { execFileSync, spawn } from 'node:child_process';
import { randomUUID, randomBytes } from 'node:crypto';
import { createWriteStream, mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const KOK = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const PSQL = process.env.PSQL ?? 'psql';
const HOST = process.env.PGHOST ?? '127.0.0.1';
if (!['127.0.0.1', 'localhost', '::1'].includes(HOST)) throw new Error(`Yalnız yerel PostgreSQL: PGHOST=${HOST}`);
const PORT = process.env.E2E_PORT ?? '8097';
const API = `http://127.0.0.1:${PORT}/api`;
const DB = `futbol_v2e2e_${process.pid}`;
const ortam = { ...process.env, PGHOST: HOST, PGUSER: process.env.PGUSER ?? 'futbol', PGCLIENTENCODING: 'UTF8', PGOPTIONS: '-c client_min_messages=warning' };
const psql = (db, ...a) => execFileSync(PSQL, ['-X', '-q', '-v', 'ON_ERROR_STOP=1', '-d', db, ...a], { env: ortam, cwd: KOK, stdio: ['ignore', 'pipe', 'inherit'] }).toString().trim();
const sql = (s) => psql(DB, '-Atc', s);
// Arama kimliği: uygulamadaki gibi 32 onaltılık hane
const aramaId = () => randomUUID().replaceAll('-', '');
const bekle = (ms) => new Promise((r) => setTimeout(r, ms));
let hata = 0;
const kontrol = (ad, kosul, ek = '') => {
  console.log(`${kosul ? 'GECTI' : 'KALDI'}  ${ad}${ek === '' ? '' : '  ' + ek}`);
  if (!kosul) hata++;
};

// ---- Sunucu ----
const gunluk = join(mkdtempSync(join(tmpdir(), 'v2e2e-')), 'sunucu.txt');
const win = process.platform === 'win32';
let sunucu = null;
async function sunucuAc() {
  sunucu = spawn(win ? 'dart.bat' : 'dart', ['bin/server.dart'], {
    cwd: join(KOK, 'server'), detached: !win, shell: win, stdio: ['ignore', 'pipe', 'pipe'],
    env: { ...ortam, DB_HOST: HOST, DB_NAME: DB, DB_USER: ortam.PGUSER, DB_PASSWORD: process.env.PGPASSWORD ?? '', PORT, ENVIRONMENT: 'development', AUTH_RATE_LIMIT: '1000', SWEEP_INTERVAL_SECONDS: '1' },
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
async function sunucuKapat() {
  if (!sunucu) return;
  try {
    win ? execFileSync('taskkill', ['/F', '/T', '/PID', String(sunucu.pid)], { stdio: 'ignore' }) : process.kill(-sunucu.pid, 'SIGKILL');
  } catch { /* zaten kapanmış */ }
  sunucu = null;
  await bekle(500);
}

// ---- Oyuncu oturumu ----
async function oyuncu(ad) {
  const sifre = randomBytes(9).toString('hex');
  const o = {
    ad,
    async iste(yontem, yol, govde, basliklar = {}) {
      const r = await fetch(API + yol, {
        method: yontem,
        headers: { 'content-type': 'application/json', ...(o.jeton ? { authorization: `Bearer ${o.jeton}` } : {}), ...basliklar },
        body: govde === undefined ? undefined : JSON.stringify(govde),
      });
      return { durum: r.status, veri: await r.json().catch(() => null) };
    },
    get: async (yol) => {
      const r = await o.iste('GET', yol);
      if (r.durum !== 200) throw new Error(`GET ${yol} -> ${r.durum} ${JSON.stringify(r.veri)}`);
      return r.veri;
    },
    post: (yol, govde = {}, basliklar) => o.iste('POST', yol, govde, basliklar),
  };
  const v = (await o.post('/auth/register', { email: `${ad}@test.local`, password: sifre, username: ad })).veri;
  o.jeton = v?.tokens?.access_token ?? v?.access_token;
  if (!o.jeton) throw new Error(`kayıt olmadı: ${ad} ${JSON.stringify(v)}`);
  o.id = sql(`select id from users where username = '${ad}'`);
  // Akademi olayları yalnız analitiğe izin verenden yazılır
  sql(`insert into user_privacy_consents (user_id, purpose, granted, policy_version, source, platform) values ('${o.id}', 'analytics', true, 'e2e', 'settings', 'web')`);
  o.deste = (await o.get('/game/decks')).decks.find((d) => d.is_active).id;
  return o;
}
// Gizli seçim: oynanmış ama açılmamış kart, öteki oyuncunun cevabında görünmemeli
const gizli = new Map();
let gizliBakilan = 0, gizliSizan = 0;
// Sırası gelen oyuncunun bir hamlesi: mevki ya da en güçlü kart ([zayif]: en zayıf)
async function hamle(o, id) {
  const s = await o.get(`/match/${id}/state`);
  if (s.status !== 'active') return s;
  if (s.phase === 'position' && !s.am_i_lead) return s;
  if (s.phase === 'pick' && s.i_have_played) return s;
  const g = gizli.get(id);
  if (s.phase === 'pick' && g && g.kim !== o.id && g.tur === s.round_number) {
    gizliBakilan++;
    if (g.kart.some((x) => JSON.stringify(s).includes(x))) gizliSizan++;
  }
  const el = (await o.get(`/match/${id}/hand`)).cards.filter((k) => !k.is_played);
  if (s.phase === 'position') {
    for (const p of new Set(el.map((k) => k.position))) if ((await o.post(`/match/${id}/position`, { position: p })).durum === 200) break;
  } else {
    const k = el.filter((x) => x.position === s.required_position).sort((a, b) => (b.power - a.power) * (o.zayif ? -1 : 1))[0];
    if (k && (await o.post(`/match/${id}/play`, { user_card_id: k.user_card_id })).durum === 200) gizli.set(id, { kim: o.id, tur: s.round_number, kart: [k.user_card_id, k.card_id, k.full_name].filter(Boolean) });
  }
  return s;
}
async function bitir(oyuncular, id, { turda } = {}) {
  const son = Date.now() + 6 * 60 * 1000;
  let denendi = false;
  while (Date.now() < son) {
    let s;
    try {
      for (const o of oyuncular) s = await hamle(o, id);
    } catch (e) {
      // Sunucu yeniden başlarken bağlantı kopar: uygulama gibi yeniden dene
      if (!(e instanceof TypeError)) throw e;
      await bekle(500);
      continue;
    }
    if (s.status !== 'active') return s;
    if (turda && !denendi && s.round_number >= 3) {
      denendi = true;
      await turda();
    }
    await bekle(300);
  }
  throw new Error('maç 6 dakikada bitmedi');
}
const ara = async (o, arama) => {
  const c = await o.post('/match/find', { deck_id: o.deste, search_id: arama });
  if (c.durum !== 200) throw new Error(`arama ${c.durum}: ${JSON.stringify(c.veri)}`);
  return c.veri;
};
const altin = (o) => Number(sql(`select coins from users where id = '${o.id}'`));
const varlik = (o) => sql(`select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' - 'last_seen_at' - 'coins' from users u where id = '${o.id}'),
  (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = '${o.id}'), (select count(*) from user_chests where user_id = '${o.id}'),
  (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = '${o.id}'))::text)`);

try {
  psql('postgres', '-c', `create database ${DB}`);
  const dosyalar = execFileSync('git', ['ls-files', 'database/migrations/*.sql'], { cwd: KOK }).toString().trim().split('\n').sort();
  // Her dosya kendi işleminde (db-testleri.sh'deki "-1" gibi)
  psql(DB, ...dosyalar.flatMap((d) => ['-c', 'begin', '-f', d, '-c', 'commit']));
  // Canlıdaki oyun ayarları: üretim açılış betiğinin aynısı (kart devri yok,
  // V4 düello + seviye gücü, adaptif eşleştirme). Bu olmadan bot HİÇ gelmez.
  sql("update app_environment set stage = 'production'");
  psql(DB, '-f', 'scripts/production-enable-game.sql');
  const profil = sql(`select current_rules_version() || ',' || rules_card_transfer(current_rules_version()) || ',' || (select mode from matchmaking_settings)`);
  kontrol('etkin profil: kural 5, kart devri yok, adaptif eşleştirme', profil === '5,false,adaptive', profil);
  if (hata) throw new Error('yanlış profil');
  console.log(`== geçici veritabanı ${DB}, ${dosyalar.length} migration`);
  await sunucuAc();

  // ---- 1. Geçerli ayarlar: yanlış profil üzerinde koşmasın ----
  const A = await oyuncu('v2e_ayse');
  const bayrak = (await A.get('/economy/config')).flags;
  const acik = ['bots_v1', 'academy_v2', 'arena_hub_v1', 'daily_match_v1', 'daily_match_pvp_v1', 'match_series_v1', 'weekend_cup_v1', 'clubs_v1', 'albums_v1', 'friend_rematch_v1', 'turning_point_v1'];
  const kapali = acik.filter((b) => bayrak[b] !== true);
  kontrol('V2 ve bot anahtarları açık', kapali.length === 0, kapali.join(','));
  if (kapali.length) throw new Error('yanlış profil');

  // ---- 2. Kısa akademi: ayrılmak serbest hamleyi kanıtlamaz ----
  const ak = (await A.get('/match/academy'));
  kontrol('yeni hesap kısa akademide', ak.version === 2 && ak.step === 0, JSON.stringify(ak));
  const olay = (o, name, exit = false) => o.post('/match/academy', { step: 4, event: { id: randomUUID(), name, step: 4, exit } });
  await olay(A, 'free_move');
  await olay(A, 'bot_match', true);
  const B = await oyuncu('v2e_burak');
  await olay(B, 'core_completed', true);
  kontrol('serbest hamle yalnız oynayanda', sql(`select string_agg(u.username, ',') from academy_events e join users u on u.id = e.user_id where event = 'free_move'`) === 'v2e_ayse');
  kontrol('akademi çıkışı korunur, adım başka cihazdan okunur', (await A.get('/match/academy')).exit === 'bot_match' && (await A.get('/match/academy')).step === 4);

  // ---- 3. İki gerçek oyuncu: bot varken birbirlerini bulurlar ----
  let sA = aramaId(), sB = aramaId();
  let r = await ara(A, sA);
  kontrol('ilk arayan bekler', r.status === 'queued', r.status);
  const t0 = Date.now();
  r = await ara(B, sB);
  for (let i = 0; !r.match_id && i < 31; i++) { await bekle(1000); await ara(A, sA); r = await ara(B, sB); }
  kontrol('iki gerçek oyuncu birbirini buldu, bot gelmedi', !!r.match_id && sql(`select count(*) from matches m join users u on u.id in (m.player1_id, m.player2_id) where m.id = '${r.match_id}' and u.is_bot`) === '0', `${Math.round((Date.now() - t0) / 1000)} sn, kadro gücü ${sql('select string_agg(deck_power::text, \'/\') from matchmaking_queue')}`);
  const insan = r.match_id;
  if (!insan) throw new Error('gerçek oyuncular eşleşmedi');
  // Bot araması sürerken oynanır; sonucu aşağıda beklenir
  const insanMaci = bitir([A, B], insan).then((v) => [v], (e) => [null, e]);

  // ---- 4. İptal kesindir: geç gelen eski arama kuyruğa girmez ----
  // (A ve B maçta; kadrosu tam üçüncü oyuncu)
  const C = await oyuncu('v2e_cem');
  sA = aramaId();
  await ara(C, sA);
  await C.post('/match/cancel', { search_id: sA });
  await ara(C, sA);
  kontrol('iptalden sonra geç istek kuyruğa girmedi', sql(`select count(*) from matchmaking_queue where user_id = '${C.id}'`) === '0');

  // ---- 5. Tek oyuncu: bot, maç ortasında sunucu yeniden başlar ----
  const once = Number(sql(`select mmr from users where id = '${C.id}'`));
  sA = aramaId();
  const t1 = Date.now();
  do { r = await ara(C, sA); if (!r.match_id) await bekle(2000); } while (!r.match_id && Date.now() - t1 < 60000);
  const sure = Math.round((Date.now() - t1) / 1000);
  kontrol('başka arayan yokken bot 11-18 sn içinde geldi', !!r.match_id && sure >= 10 && sure <= 21, `${sure} sn`);
  const bot = r.match_id;
  let s = await C.get(`/match/${bot}/state`);
  kontrol('dereceli maç, rakip bot hesabı', sql(`select mode from matches where id = '${bot}'`) === 'ranked' && sql(`select is_bot from users where id = '${s.opponent.id}'`) === 't');
  s = await bitir([C], bot, {
    turda: async () => {
      await sunucuKapat();
      await sunucuAc();
      kontrol('sunucu yeniden başlayınca aynı maç sürüyor', (await C.get(`/match/${bot}/state`)).status === 'active');
    },
  });
  kontrol('bot maçı bitti', s.status === 'finished', `${s.my_score}-${s.opponent_score}, ${Math.round((Date.now() - t1) / 1000)} sn`);
  kontrol('bot hiçbir turu süre aşımıyla geçmedi', sql(`select auto_streak from match_players where match_id = '${bot}' and user_id <> '${C.id}'`) === '0');
  kontrol('kart iki kez oynanmadı', sql(`select count(*) - count(distinct (user_id, user_card_id)) from match_moves where match_id = '${bot}'`) === '0');
  const son = await C.get(`/match/${bot}/result`);
  const fark = Number(sql(`select mmr from users where id = '${C.id}'`)) - once;
  kontrol('puan sonuçla uyumlu', son.is_draw ? fark === 0 : Math.sign(fark) === (s.winner_id === C.id ? 1 : -1), `${fark}`);

  // ---- 3b. Gerçek oyuncu maçının sonu ----
  const [bitti, sorun] = await insanMaci;
  if (sorun) throw sorun;
  const ozet = sql(`select status || ' ' || p1_captured_count || '-' || p2_captured_count || ', ' || (select count(*) from match_rounds r where r.match_id = m.id) || ' tur, ' || round(extract(epoch from finished_at - created_at)) || ' sn' from matches m where id = '${insan}'`);
  kontrol('gerçek oyuncu maçı sonuna kadar oynandı', bitti.status === 'finished', ozet);
  kontrol('rakibin seçtiği kart, tur açılmadan cevapta görünmedi', gizliBakilan > 0 && gizliSizan === 0, `${gizliBakilan} bakış, ${gizliSizan} sızıntı`);
  kontrol('maç sonunda kilitli kart yok', sql(`select count(*) from user_cards where locked_match_id = '${insan}'`) === '0');

  // ---- 6. Yanıt kaybolduktan sonra aynı anahtar: tek ödeme, aynı kartlar ----
  sql(`update users set coins = 5000 where id = '${C.id}'`);
  const anahtar = randomUUID();
  const paket = () => C.post('/game/packs/standard/open', {}, { 'idempotency-key': anahtar });
  const p1 = await paket();
  await sunucuKapat();
  await sunucuAc();   // bellekteki yanıt önbelleği gitti: sonuç veritabanından gelmeli
  const p2 = await paket();
  const kartlar = (p) => JSON.stringify((p.veri?.cards ?? []).map((k) => k.user_card_id ?? k.id));
  kontrol('paket yeniden denemesi: tek kesinti, aynı kartlar', p1.durum === 200 && p2.durum === 200 && altin(C) === 4500 && kartlar(p1) === kartlar(p2) && kartlar(p1) !== '[]', `${p1.durum}/${p2.durum} altın ${altin(C)}`);

  // ---- 6b. Günün teklifi (125): kimlik, yarış, sipariş sorgusu, sunucu yeniden başlaması ----
  sql(`insert into economy_config_versions (kind, version, payload, note) select 'feature_flags', max(version) + 1,
    (select payload from economy_config_versions where kind = 'feature_flags' order by version desc limit 1) || '{"daily_shop": true}'::jsonb, 'e2e'
    from economy_config_versions where kind = 'feature_flags'`);
  sql(`update users set coins = 5000 where id = '${C.id}'`);
  const teklif = await C.get('/economy/daily-shop');
  const al = (offer_id, k) => C.post('/economy/daily-shop/buy', offer_id === undefined ? {} : { offer_id }, { 'idempotency-key': k });
  const siparis = async (k) => (await C.iste('GET', '/economy/daily-shop/order', undefined, { 'idempotency-key': k })).veri;
  const [k1, k2, k3] = [randomUUID(), randomUUID(), randomUUID()];
  const eski = await al(teklif.offer_id + '1', k1);
  kontrol('eski fiyatlı teklif: 409 offer_changed, altın ve kart hareketi yok', eski.durum === 409 && eski.veri?.code === 'offer_changed' && altin(C) === 5000 && (await siparis(k1)).result === null, `${eski.durum} ${eski.veri?.code}`);
  const [i1, i2, i3] = await Promise.all([al(teklif.offer_id, k2), al(teklif.offer_id, k2), al(teklif.offer_id, k3)]);
  const kalan = 5000 - teklif.discounted_price;
  kontrol('üç hızlı istek (ikisi aynı anahtar): tek kesinti', [i1, i2, i3].some((x) => x.durum === 200) && altin(C) === kalan, `${i1.durum}/${i2.durum}/${i3.durum} altın ${altin(C)}`);
  const kazananAnahtar = (await siparis(k2)).result ? k2 : k3;
  await sunucuKapat();
  await sunucuAc();
  const bulunan = (await siparis(kazananAnahtar)).result?.pack;
  const yine = await al(teklif.offer_id, kazananAnahtar);
  kontrol('sunucu yeniden başladı: sipariş bulunur, aynı anahtar aynı paketi döner', !!bulunan && yine.durum === 200 && kartlar({ veri: bulunan }) === kartlar({ veri: yine.veri?.pack }) && altin(C) === kalan, `${yine.durum}`);

  // ---- 7. Günün Maçı ve seri: öteki varlıklar değişmez, ödül bir kez ----
  const v0 = varlik(C);
  let a0 = altin(C);
  for (const [yol, ad, artis] of [['/daily-match', 'günün maçı', 50], ['/match-series', 'seri', 0]]) {
    const m = (await C.post(`${yol}/start`)).veri;
    kontrol(`${ad}: ikinci istek aynı maçı döner`, (await C.post(`${yol}/start`)).veri.match_id === m.match_id);
    const rakip = sql(`select u.id from matches m join users u on u.id in (m.player1_id, m.player2_id) and u.is_bot where m.id = '${m.match_id}'`);
    sql(`select surrender_match('${rakip}', '${m.match_id}')`);
    kontrol(`${ad}: ödül`, altin(C) - a0 === artis, `+${altin(C) - a0}`);
    a0 = altin(C);
  }
  kontrol('günün maçı ödül durumu "paid"', (await C.get('/daily-match')).reward_status === 'paid');
  kontrol('puan, kart, sandık ve maç enerjisi değişmedi', varlik(C) === v0);

  // ---- 7b. Günün Maçı'nda gerçek rakip (120) ----
  const gun = async (o, k) => {
    const c = await o.post('/daily-match/start', { search_id: k });
    if (c.durum !== 200) throw new Error(`günün maçı ${c.durum}: ${JSON.stringify(c.veri)}`);
    return c.veri;
  };
  const [vA, vB, aA, aB] = [varlik(A), varlik(B), altin(A), altin(B)];
  sA = aramaId();
  kontrol('günün maçı: ilk arayan bekler', (await gun(A, sA)).status === 'queued');
  await A.post('/daily-match/cancel', { search_id: sA });
  kontrol('günün maçı: iptalden sonra geç istek sıraya girmedi', (await gun(A, sA)).status === 'cancelled' && sql('select count(*) from daily_match_queue') === '0');
  sA = aramaId();
  sB = aramaId();
  await gun(A, sA);
  r = await gun(B, sB);
  kontrol('günün maçı: iki gerçek oyuncu eşleşti', !!r.match_id && (await gun(A, sA)).match_id === r.match_id);
  const gercek = r.match_id;
  const [dA, dB] = [await A.get(`/match/${gercek}/state`), await B.get(`/match/${gercek}/state`)];
  kontrol('günün maçı: iki taraf birbirinin adını görür', dA.opponent.username === 'v2e_burak' && dB.opponent.username === 'v2e_ayse' && !!dA.event_mode, `${dA.opponent.username} / ${dB.opponent.username}`);
  B.zayif = true;   // eller aynı: ikisi de en güçlüyü oynarsa her tur berabere biter
  s = await bitir([A, B], gercek);
  // Eller aynı olduğundan hangi tarafın kazanacağı turların sırasına bağlıdır
  // (ilk 6 kartta biten günlerde B de kazanır); kazanan, çok kart toplayandır
  const kazanan = sql(`select winner_id from matches where id = '${gercek}'`);
  const cokToplayan = sql(`select case when p1_captured_count > p2_captured_count then player1_id when p2_captured_count > p1_captured_count then player2_id end from matches where id = '${gercek}'`);
  const [oA, oB] = [await A.get(`/match/${gercek}/result`), await B.get(`/match/${gercek}/result`)];
  const pay = (o) => (kazanan === o.id ? 50 : 0);
  kontrol('günün maçı: tam oynandı, 50 altın yalnız kazanana', kazanan !== '' && kazanan === cokToplayan && s.status === 'finished' && altin(A) - aA === pay(A) && altin(B) - aB === pay(B)
    && (oA.event_coins ?? 0) === pay(A) && (oB.event_coins ?? 0) === pay(B), `${dA.event_mode}, ${s.my_score}-${s.opponent_score}, +${altin(A) - aA} / +${altin(B) - aB}`);
  kontrol('günün maçı: puan, kart, sandık ve maç enerjisi değişmedi', varlik(A) === vA && varlik(B) === vB);
  sA = aramaId();
  const t2 = Date.now();
  do { r = await gun(A, sA); if (!r.match_id) await bekle(2000); } while (!r.match_id && Date.now() - t2 < 40000);
  const gunSure = Math.round((Date.now() - t2) / 1000);
  kontrol('günün maçı: rakip yokken bot 20-23 sn içinde geldi', !!r.match_id && gunSure >= 19 && gunSure <= 24 && (await A.get(`/match/${r.match_id}/state`)).opponent.username === 'Bot', `${gunSure} sn`);
  await A.post(`/match/${r.match_id}/surrender`);

  // ---- 8. Kayıtlar ----
  kontrol('sunucu hata kaydı yok', sql('select count(*) from economy_errors') === '0', sql(`select coalesce(string_agg(distinct context || ': ' || error, ' | '), '') from economy_errors`));
  kontrol('ödenmemiş etkinlik ödülü yok', sql('select count(*) from event_payout_problems()') === '0');
} catch (e) {
  hata++;
  console.log('KALDI  beklenmeyen hata:', String(e.stack ?? e).slice(0, 1500));
} finally {
  await sunucuKapat();
  try { psql('postgres', '-c', `drop database if exists ${DB} with (force)`); } catch { console.log('UYARI: silinemeyen geçici veritabanı', DB); }
}
console.log(hata ? `\n${hata} KONTROL KALDI (sunucu günlüğü: ${gunluk})` : '\nTÜM KONTROLLER GEÇTİ');
process.exit(hata ? 1 : 0);
