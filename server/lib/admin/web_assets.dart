// Yönetim paneli: çerçevesiz HTML + CSS + JS (069). Bütün veri
// `/api/admin/*` uçlarından; ekrana yazılan her değer textContent ile
// (HTML enjeksiyonu yok). Örnek / sahte veri içermez.

const adminHtml = r'''<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<title>Futbol Card Arena Yönetim</title>
<link rel="stylesheet" href="/admin/app.css">
</head>
<body>
<div id="app"><p class="state">Yükleniyor…</p></div>
<div id="modal-root"></div>
<script src="/admin/app.js" defer></script>
</body>
</html>
''';

const adminCss = r'''
:root{--bg:#0a0c18;--bg2:#0f1224;--panel:#14172c;--panel2:#1a1e38;--text:#eef0ff;--muted:#99a0c6;--line:#252a4a;
--accent:#7c5cff;--accent2:#a78bfa;--accent-text:#fff;--gold:#ffc83d;--ok:#34d399;--bad:#ff6b7a;--warn:#ffb547;--info:#4cc9f0;
--chip:#22264a;--shadow:0 10px 30px rgba(0,0,0,.35);--r:14px}
:root[data-theme="light"]{--bg:#f3f4fb;--bg2:#eceefa;--panel:#fff;--panel2:#f6f6fd;--text:#151933;--muted:#5d6488;--line:#e1e3f1;
--accent:#5b3fe0;--accent2:#7c5cff;--gold:#c98a00;--ok:#0f8a5a;--bad:#c62f3f;--warn:#9a6200;--info:#0b7ea6;--chip:#eeebfd;
--shadow:0 6px 20px rgba(30,30,80,.08)}
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;background:radial-gradient(1200px 600px at 100% -10%,rgba(124,92,255,.12),transparent 60%),var(--bg);
color:var(--text);font:14px/1.5 Inter,system-ui,-apple-system,"Segoe UI",sans-serif;-webkit-font-smoothing:antialiased}
button,input,select,textarea{font:inherit;color:inherit}
button{background:linear-gradient(180deg,var(--accent2),var(--accent));color:var(--accent-text);border:0;border-radius:10px;
padding:8px 14px;cursor:pointer;font-weight:650;box-shadow:0 2px 0 rgba(0,0,0,.25);transition:transform .08s,filter .15s}
button:hover:not(:disabled){filter:brightness(1.08)}button:active:not(:disabled){transform:translateY(1px)}
button.ghost{background:var(--panel2);color:var(--text);border:1px solid var(--line);box-shadow:none}
button.danger{background:linear-gradient(180deg,#ff8591,#e0485a);color:#fff}
button.gold{background:linear-gradient(180deg,#ffd76a,#f0a91c);color:#2a1a00}
button.small{padding:5px 10px;font-size:12px;border-radius:8px}
button:disabled{opacity:.45;cursor:not-allowed}
:focus-visible{outline:3px solid var(--accent2);outline-offset:2px}
input,select,textarea{background:var(--bg2);border:1px solid var(--line);border-radius:10px;padding:8px 10px;max-width:100%}
input:focus,select:focus,textarea:focus{border-color:var(--accent2);outline:none}
.layout{display:flex;min-height:100vh}
nav{width:248px;background:linear-gradient(180deg,var(--panel),var(--bg2));border-right:1px solid var(--line);padding:16px 12px;
flex-shrink:0;position:sticky;top:0;height:100vh;overflow:auto}
.brand{display:flex;gap:10px;align-items:center;padding:4px 8px 16px}
.brand .logo{width:36px;height:36px;border-radius:10px;display:grid;place-items:center;font-weight:900;color:#2a1a00;
background:linear-gradient(135deg,#ffe08a,#f0a91c);box-shadow:0 4px 14px rgba(255,200,61,.35)}
.brand b{display:block;font-size:14px;letter-spacing:.2px}.brand span{font-size:11px;color:var(--muted)}
.nav-group{font-size:11px;text-transform:uppercase;letter-spacing:.08em;color:var(--muted);padding:14px 10px 6px;font-weight:700}
nav a{display:flex;gap:10px;align-items:center;padding:8px 10px;border-radius:10px;color:var(--text);text-decoration:none;
opacity:.86;margin:1px 0}
nav a .ic{width:20px;text-align:center;opacity:.9}
nav a:hover{background:var(--panel2);opacity:1}
nav a[aria-current="page"]{background:linear-gradient(90deg,rgba(124,92,255,.28),rgba(124,92,255,.06));opacity:1;font-weight:700;
box-shadow:inset 3px 0 0 var(--accent2)}
nav a.kill{color:var(--bad);font-weight:700}
main{flex:1;min-width:0;padding:20px 24px 40px;max-width:1500px}
header{display:flex;gap:10px;align-items:center;justify-content:space-between;flex-wrap:wrap;margin-bottom:18px}
h1{font-size:24px;margin:0;letter-spacing:-.3px}h2{font-size:15px;margin:22px 0 10px;letter-spacing:.1px}
h3{font-size:13px;margin:0 0 8px;color:var(--muted);text-transform:uppercase;letter-spacing:.06em}
.sub{color:var(--muted);font-size:13px;margin-top:2px}
.menu-btn{display:none}
.cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(190px,1fr));gap:12px}
.card{background:linear-gradient(180deg,var(--panel),var(--panel2));border:1px solid var(--line);border-radius:var(--r);
padding:14px 16px;box-shadow:var(--shadow);min-width:0}
.card>span{font-size:12px}
.card b{display:block;font-size:24px;font-weight:800;letter-spacing:-.4px;overflow-wrap:anywhere;margin:2px 0}
.kpi{position:relative;overflow:hidden}
.kpi .ic{position:absolute;right:12px;top:12px;width:34px;height:34px;border-radius:10px;display:grid;place-items:center;
background:var(--chip);font-size:17px}
.kpi.t-ok .ic{background:rgba(52,211,153,.15)}.kpi.t-gold .ic{background:rgba(255,200,61,.15)}
.kpi.t-info .ic{background:rgba(76,201,240,.15)}.kpi.t-bad .ic{background:rgba(255,107,122,.15)}
.kpi.t-ok b{color:var(--ok)}.kpi.t-gold b{color:var(--gold)}.kpi.t-info b{color:var(--info)}.kpi.t-bad b{color:var(--bad)}
.grid2{display:grid;grid-template-columns:2fr 1fr;gap:12px;margin-top:12px;align-items:start}
a{color:var(--accent2);text-decoration:none;font-weight:600}a:hover{text-decoration:underline}
.grid3{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-top:12px}
.muted{color:var(--muted)}.ok{color:var(--ok)}.bad{color:var(--bad)}.warn{color:var(--warn)}.gold-t{color:var(--gold)}
.chip{display:inline-flex;gap:4px;align-items:center;background:var(--chip);border-radius:999px;padding:2px 9px;font-size:12px;font-weight:700;white-space:nowrap}
.chip.ok{background:rgba(52,211,153,.15)}.chip.bad{background:rgba(255,107,122,.15)}.chip.warn{background:rgba(255,181,71,.15)}
.chip.info{background:rgba(76,201,240,.15);color:var(--info)}
.dot{width:8px;height:8px;border-radius:50%;display:inline-block;background:var(--muted)}
.dot.on{background:var(--ok);box-shadow:0 0 0 3px rgba(52,211,153,.2)}
.live{display:inline-flex;gap:6px;align-items:center;font-size:12px;color:var(--muted)}
.live .dot{background:var(--ok);animation:nabiz 1.6s infinite}
@keyframes nabiz{0%{box-shadow:0 0 0 0 rgba(52,211,153,.6)}100%{box-shadow:0 0 0 8px rgba(52,211,153,0)}}
.filters{display:flex;gap:8px;flex-wrap:wrap;margin:10px 0;align-items:center}
.filters input[type=search]{min-width:240px}
.thumb{object-fit:contain;display:block;background:#1b0f45;border-radius:8px}
.table-wrap{overflow:auto;background:var(--panel);border:1px solid var(--line);border-radius:var(--r);box-shadow:var(--shadow);max-height:70vh}
table{border-collapse:separate;border-spacing:0;width:100%}
th{position:sticky;top:0;background:var(--panel2);z-index:1;font-size:12px;text-transform:uppercase;letter-spacing:.05em;color:var(--muted)}
th,td{text-align:left;padding:10px 12px;border-bottom:1px solid var(--line);vertical-align:middle;white-space:nowrap}
tbody tr:hover td{background:rgba(124,92,255,.06)}
tr.click{cursor:pointer}
td.num,th.num{text-align:right;font-variant-numeric:tabular-nums}
td.wrap{white-space:normal;max-width:340px;overflow-wrap:anywhere}
.pager{display:flex;gap:8px;align-items:center;justify-content:flex-end;padding:10px}
.state{padding:28px;text-align:center;color:var(--muted)}
.skeleton{height:96px;border-radius:var(--r);background:linear-gradient(90deg,var(--panel),var(--panel2),var(--panel));
background-size:200% 100%;animation:kayan 1.2s infinite}
@keyframes kayan{to{background-position:-200% 0}}
.error-box{border:1px solid var(--bad);color:var(--bad);border-radius:12px;padding:12px;margin:8px 0;background:rgba(255,107,122,.08)}
.login-wrap{min-height:100vh;display:grid;place-items:center;padding:16px}
.login{width:100%;max-width:380px;background:linear-gradient(180deg,var(--panel),var(--panel2));border:1px solid var(--line);
border-radius:18px;padding:26px;display:grid;gap:12px;box-shadow:var(--shadow)}
.login .brand{padding:0 0 6px}
.modal-bg{position:fixed;inset:0;background:rgba(4,4,16,.65);backdrop-filter:blur(3px);display:flex;align-items:center;justify-content:center;padding:16px;z-index:30}
.modal{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:20px;width:100%;max-width:480px;display:grid;gap:12px;
max-height:90vh;overflow:auto;box-shadow:var(--shadow)}
.modal h2{margin:0 0 4px;font-size:18px}
.row{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
.row.end{justify-content:flex-end}.row.between{justify-content:space-between}
label{display:grid;gap:5px;font-weight:600;font-size:13px}
svg{width:100%;height:auto;display:block}
.bar{fill:var(--accent2)}.axis{fill:var(--muted);font-size:10px}.gridline{stroke:var(--line);stroke-width:1}
.line-a{fill:none;stroke:var(--accent2);stroke-width:2.5}.area-a{fill:rgba(124,92,255,.18)}
.line-b{fill:none;stroke:var(--gold);stroke-width:2;stroke-dasharray:4 3}
.legend{display:flex;gap:14px;font-size:12px;color:var(--muted)}.legend i{display:inline-block;width:10px;height:3px;border-radius:2px;margin-right:6px;vertical-align:middle}
.legend .a{background:var(--accent2)}.legend .b{background:var(--gold)}
.setting{display:flex;justify-content:space-between;gap:10px;align-items:center;padding:10px 0;border-bottom:1px solid var(--line);flex-wrap:wrap}
.avatar{width:32px;height:32px;border-radius:10px;display:inline-grid;place-items:center;font-weight:800;font-size:13px;color:#fff;flex-shrink:0}
.avatar.lg{width:56px;height:56px;border-radius:16px;font-size:22px}
.who{display:flex;gap:10px;align-items:center}
.who small{display:block;color:var(--muted);font-size:11px}
.list{display:grid;gap:2px}
.list .it{display:flex;justify-content:space-between;align-items:center;gap:8px;padding:8px 6px;border-bottom:1px solid var(--line)}
.list .it:last-child{border-bottom:0}
.rank{width:22px;color:var(--muted);font-weight:800;text-align:right}
.drawer-bg{position:fixed;inset:0;background:rgba(4,4,16,.55);z-index:20;display:flex;justify-content:flex-end}
.drawer{width:min(760px,100%);height:100%;background:var(--bg);border-left:1px solid var(--line);overflow:auto;padding:20px 22px 40px;
box-shadow:var(--shadow);animation:kay .18s ease-out}
@keyframes kay{from{transform:translateX(30px);opacity:0}}
.tabs{display:flex;gap:4px;border-bottom:1px solid var(--line);margin:16px 0 12px;overflow-x:auto}
.tabs button{background:transparent;color:var(--muted);box-shadow:none;border-radius:8px 8px 0 0;padding:8px 12px;border-bottom:2px solid transparent}
.tabs button[aria-selected="true"]{color:var(--text);border-bottom-color:var(--accent2)}
.toast-root{position:fixed;right:18px;bottom:18px;display:grid;gap:8px;z-index:40}
.toast{background:var(--panel);border:1px solid var(--line);border-left:4px solid var(--ok);border-radius:12px;padding:10px 14px;
box-shadow:var(--shadow);animation:kay .2s ease-out;max-width:360px}
.toast.bad{border-left-color:var(--bad)}
.delta.pos{color:var(--ok);font-weight:700}.delta.neg{color:var(--bad);font-weight:700}
code{background:var(--chip);padding:1px 6px;border-radius:6px;font-size:12px}
@media (max-width:1100px){.grid2,.grid3{grid-template-columns:1fr}}
@media (max-width:800px){
nav{position:fixed;inset:0 auto 0 0;z-index:25;transform:translateX(-100%);transition:transform .2s}
nav.open{transform:none;box-shadow:var(--shadow)}.menu-btn{display:inline-block}main{padding:14px}
.filters input[type=search]{min-width:0;flex:1}}
@media (prefers-reduced-motion:reduce){*{animation:none!important;transition:none!important}}
''';

const adminJs = r'''
"use strict";
const API = "/api/admin";
let csrf = null, role = null, login = null, current = "dashboard";
const RANK = {viewer: 1, operator: 2, owner: 3};
const can = (r) => RANK[role] >= RANK[r];
const MONEY_KEYS = ["iap_enabled", "gem_packs_enabled", "starter_pack_enabled", "premium_season_pass_enabled"];
const MONEY_PHRASE = "GERCEK PARA AC";

function el(tag, props, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (k === "class") e.className = v;
    else if (k === "text") e.textContent = v;
    else e.setAttribute(k, v === true ? "" : v);
  }
  for (const c of kids.flat()) if (c !== null && c !== undefined && c !== false) e.append(c.nodeType ? c : String(c));
  return e;
}
const NS = "http://www.w3.org/2000/svg";
function svg(tag, attrs, text) {
  const e = document.createElementNS(NS, tag);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  if (text !== undefined) e.textContent = text;
  return e;
}

async function api(path, opts = {}) {
  const headers = {};
  if (opts.body !== undefined) headers["content-type"] = "application/json";
  if (csrf && opts.method && opts.method !== "GET") headers["x-csrf-token"] = csrf;
  let res;
  try {
    res = await fetch(API + path, {method: opts.method || "GET", headers, credentials: "same-origin",
      body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined});
  } catch (_) { throw {code: "network", message: "Sunucuya ulaşılamıyor."}; }
  let data = null;
  try { data = await res.json(); } catch (_) {}
  if (!res.ok) {
    // Başka bir sekme CSRF jetonunu yenilemiş olabilir: bir kez tazele
    if (data && data.code === "csrf_failed" && !opts.retried) {
      const t = await api("/auth/csrf");
      csrf = t.csrf;
      return api(path, Object.assign({}, opts, {retried: true}));
    }
    const err = {status: res.status, code: data && data.code, message: (data && data.message) || ("Hata " + res.status)};
    if (err.code === "admin_session_required") { showLogin("Oturum süresi doldu."); }
    throw err;
  }
  return data;
}

/* ---------- Pencereler ---------- */
function modal(title, fields, okLabel, danger) {
  return new Promise((resolve) => {
    const root = document.getElementById("modal-root");
    const inputs = {};
    const hata = el("div", {class: "bad", role: "alert"});
    const kapat = (v) => { root.replaceChildren(); resolve(v); };
    const body = fields.map((f) => {
      if (f.note) return el("p", {class: "muted", text: f.note});
      let inp;
      if (f.options) inp = el("select", {}, f.options.map((o) => el("option", {value: o, text: o, selected: o === f.value})));
      else if (f.area) inp = el("textarea", {rows: 4});
      else inp = el("input", {type: f.type || "text", autocomplete: f.autocomplete || "off", inputmode: f.inputmode});
      if (f.value !== undefined && !f.options) inp.value = f.value;
      inputs[f.name] = inp;
      return el("label", {}, f.label, inp);
    });
    const form = el("form", {class: "modal", role: "dialog", "aria-modal": "true", "aria-label": title, onsubmit: (ev) => {
      ev.preventDefault();
      const out = {};
      for (const f of fields) {
        if (f.note) continue;
        out[f.name] = inputs[f.name].value.trim();
        if (f.required && !out[f.name]) { hata.textContent = f.label + " zorunlu."; return; }
      }
      kapat(out);
    }}, el("h2", {text: title}), body, hata,
      el("div", {class: "row end"},
        el("button", {type: "button", class: "ghost", onclick: () => kapat(null), text: "Vazgeç"}),
        el("button", {type: "submit", class: danger ? "danger" : "", text: okLabel || "Onayla"})));
    root.replaceChildren(el("div", {class: "modal-bg"}, form));
    const ilk = form.querySelector("input,select,textarea,button");
    if (ilk) ilk.focus();
  });
}

/* Değiştiren işlem: gerekçe zorunlu; gerekirse yeniden doğrulama; gerçek para ayrı onay */
async function act(title, path, body, opts = {}) {
  const fields = [];
  if (opts.money) fields.push({note: "Bu işlem GERÇEK PARA tahsilatını açar. Onaylamak için " + MONEY_PHRASE + " yazın."},
    {name: "confirm", label: "Onay ifadesi", required: true});
  if (opts.fields) fields.push(...opts.fields);
  fields.push({name: "reason", label: "Gerekçe (denetim kaydına yazılır)", required: true});
  const v = await modal(title, fields, opts.okLabel || "Uygula", opts.danger || opts.money);
  if (!v) return false;
  if (opts.check) {
    const sorun = opts.check(v);
    if (sorun) { await modal("Kontrol et", [{note: sorun}], "Tamam"); return false; }
  }
  const payload = Object.assign({}, body, v);
  for (let deneme = 0; deneme < 2; deneme++) {
    try {
      const sonuc = await api(path, {method: "POST", body: payload});
      toast(opts.success ? opts.success(sonuc) : "İşlem uygulandı.");
      if (opts.after) await opts.after(sonuc); else await render();
      return true;
    } catch (e) {
      if (e.code === "reauth_required" && deneme === 0) {
        const k = await modal("Yeniden doğrulama", [{name: "code", label: "Doğrulama uygulamasındaki 6 haneli kod",
          required: true, inputmode: "numeric", autocomplete: "one-time-code"}], "Doğrula");
        if (!k) return false;
        try { await api("/auth/reauth", {method: "POST", body: {code: k.code}}); }
        catch (e2) { await modal("Doğrulanamadı", [{note: e2.message}], "Tamam"); return false; }
        continue;
      }
      await modal("İşlem yapılamadı", [{note: e.message + (e.code ? " (" + e.code + ")" : "")}], "Tamam");
      return false;
    }
  }
  return false;
}

/* ---------- Giriş ---------- */
function showLogin(msg) {
  csrf = null; role = null;
  const u = el("input", {autocomplete: "username", required: true});
  const p = el("input", {type: "password", autocomplete: "current-password", required: true});
  const c = el("input", {inputmode: "numeric", autocomplete: "one-time-code", pattern: "[0-9]{6}", required: true});
  const hata = el("div", {class: "bad", role: "alert", text: msg || ""});
  const btn = el("button", {type: "submit", text: "Giriş yap"});
  document.getElementById("modal-root").replaceChildren();
  const marka = el("div", {class: "brand"}, el("div", {class: "logo", text: "FC"}),
    el("div", {}, el("b", {text: "Futbol Card Arena"}), el("span", {text: "Yönetim paneli"})));
  document.getElementById("app").replaceChildren(el("div", {class: "login-wrap"}, el("form", {class: "login", onsubmit: async (ev) => {
    ev.preventDefault(); btn.disabled = true; hata.textContent = "";
    try {
      const r = await api("/auth/login", {method: "POST", body: {login: u.value, password: p.value, code: c.value}});
      csrf = r.csrf; role = r.role; login = r.login; shell();
    } catch (e) { hata.textContent = e.message; btn.disabled = false; p.value = ""; c.value = ""; }
  }}, marka, el("h1", {text: "Giriş yap"}), el("p", {class: "muted", text: "Parola ve doğrulama uygulamasındaki 6 haneli kod."}),
    el("label", {}, "Kullanıcı adı", u), el("label", {}, "Parola", p), el("label", {}, "Doğrulama kodu", c), hata, btn)));
}

/* ---------- Kabuk ---------- */
/* [kimlik, başlık, en düşük rol, grup, simge, alt başlık] */
const PAGES = [
  ["overview", "Genel bakış", null, "Genel", "◎", "Oyuncular, canlı durum ve ekonomi tek bakışta"],
  ["players", "Oyuncular", null, "Genel", "☺", "Ara, incele, ödül ver, askıya al"],
  ["reports", "Oyuncu bildirimleri", null, "Genel", "⚑", "Açık bildirimleri 24 saat içinde incele"],
  ["dashboard", "Gelir ve elde tutma", null, "Analiz", "▤", "Tahmini gelir, günlük aktif, D1/D7/D30"],
  ["funnel", "Yeni oyuncu hunisi", null, "Analiz", "⏬", "Yeni oyuncu hangi adımda bırakıyor; platform ve ülke"],
  ["analytics", "Ekonomi analitiği", null, "Analiz", "∿", "Dönüşüm, ARPDAU, segmentler"],
  ["experiments", "A/B deneyleri", null, "Analiz", "⚗", ""],
  ["segments", "Kullanıcı segmentleri", null, "Analiz", "◔", ""],
  ["catalog", "Ürün kataloğu", null, "Mağaza", "▦", ""],
  ["gems", "Elmas paketleri", null, "Mağaza", "◆", ""],
  ["starter", "Başlangıç paketleri", null, "Mağaza", "★", ""],
  ["season", "Premium sezon", null, "Mağaza", "♛", ""],
  ["cosmetics", "Kozmetik yönetimi", null, "Mağaza", "✦", ""],
  ["items", "Kozmetik ürünleri", null, "Mağaza", "❖", ""],
  ["ads", "Reklam yönetimi", null, "Mağaza", "▶", ""],
  ["purchases", "Satın alma geçmişi", null, "Kayıtlar", "₺", "Mağaza fiyatı; vergi ve komisyon dahil değil"],
  ["errors", "İade ve hata kayıtları", null, "Kayıtlar", "↺", ""],
  ["audit", "Denetim kayıtları", null, "Kayıtlar", "☰", "Panelde yapılan her değişiklik, gerekçesiyle"],
  ["roles", "Yönetici rolleri", "owner", "Sistem", "⚿", ""],
  ["settings", "Sistem ayarları", null, "Sistem", "⚙", ""],
  ["kill", "Acil kapatma", null, "Sistem", "⏻", "Satın alma ve reklamları anında durdurur"],
];

function shell() {
  const gorunen = PAGES.filter((p) => !p[2] || can(p[2]));
  const ogeler = [];
  let grup = null;
  for (const [id, ad, , g, ic] of gorunen) {
    if (g !== grup) { grup = g; ogeler.push(el("div", {class: "nav-group", text: g})); }
    ogeler.push(el("a", {href: "#" + id, "data-page": id, class: id === "kill" ? "kill" : "",
      onclick: () => nav.classList.remove("open")}, el("span", {class: "ic", "aria-hidden": "true", text: ic}), ad));
  }
  const nav = el("nav", {"aria-label": "Sayfalar"},
    el("div", {class: "brand"}, el("div", {class: "logo", text: "FC"}),
      el("div", {}, el("b", {text: "Futbol Card Arena"}), el("span", {text: "Yönetim paneli"}))), ogeler);
  const main = el("main", {},
    el("header", {},
      el("div", {class: "row"},
        el("button", {class: "ghost menu-btn", type: "button", "aria-label": "Menü", onclick: () => nav.classList.toggle("open"), text: "☰"}),
        el("div", {}, el("h1", {id: "title"}), el("div", {class: "sub", id: "subtitle"}))),
      el("div", {class: "row"},
        el("span", {class: "chip", text: (login || "") + " · " + role}),
        el("button", {class: "ghost", type: "button", onclick: tema, text: "◐ Tema"}),
        el("button", {class: "ghost", type: "button", onclick: cikis, text: "Çıkış"}))),
    el("div", {id: "content"}));
  document.getElementById("app").replaceChildren(el("div", {class: "layout"}, nav, main),
    el("div", {class: "toast-root", id: "toast-root", "aria-live": "polite"}));
  current = location.hash.slice(1) || "overview";
  render();
}
function tema() {
  const kok = document.documentElement;
  kok.dataset.theme = kok.dataset.theme === "light" ? "dark" : "light";
  try { localStorage.setItem("fca-tema", kok.dataset.theme); } catch (_) {}
}
async function cikis() { try { await api("/auth/logout", {method: "POST", body: {}}); } catch (_) {} showLogin("Çıkış yapıldı."); }

/* Sayfa değişince sayfanın canlı yenilemesi durur */
let yenileme = null;
function canli(is_, ms) { clearInterval(yenileme); yenileme = setInterval(() => { if (document.visibilityState === "visible") is_(); }, ms); }

async function render() {
  if (!role) return;
  clearInterval(yenileme);
  const sayfa = PAGES.find((p) => p[0] === current && (!p[2] || can(p[2]))) || PAGES[0];
  current = sayfa[0];
  document.getElementById("title").textContent = sayfa[1];
  document.getElementById("subtitle").textContent = sayfa[5] || "";
  document.querySelectorAll("nav a").forEach((a) => a.dataset.page === current ? a.setAttribute("aria-current", "page") : a.removeAttribute("aria-current"));
  const kok = document.getElementById("content");
  const kutu = el("div", {}, el("p", {class: "state", role: "status", text: "Yükleniyor…"}));
  kok.replaceChildren(kutu);
  try {
    const parca = await VIEWS[current]();
    if (kutu.isConnected) kutu.replaceChildren(...[parca].flat().filter(Boolean));
  } catch (e) {
    if (kutu.isConnected) kutu.replaceChildren(el("div", {class: "error-box", role: "alert"}, e.message || "Bilinmeyen hata",
      " ", el("button", {class: "ghost", onclick: render, text: "Tekrar dene"})));
  }
}
addEventListener("hashchange", () => { current = location.hash.slice(1) || "overview"; render(); });

/* ---------- Ortak parçalar ---------- */
const M = "/monetization";
const fmt = (v) => {
  if (v === null || v === undefined || v === "") return "—";
  if (typeof v === "boolean") return v ? "evet" : "hayır";
  if (typeof v === "object") return JSON.stringify(v);
  const s = String(v);
  if (/^\d{4}-\d\d-\d\dT/.test(s)) return new Date(s).toLocaleString("tr-TR");
  return s;
};
const para = (mikro, kur) => mikro === null || mikro === undefined ? "—"
  : (mikro / 1e6).toLocaleString("tr-TR", {maximumFractionDigits: 2}) + " " + (kur || "");
const yuzde = (v) => v === null || v === undefined ? "veri yok" : "%" + (v * 100).toFixed(1);
const kart = (ad, deger, not) => el("div", {class: "card"}, el("span", {class: "muted", text: ad}), el("b", {text: fmt(deger)}),
  not ? el("span", {class: "muted", text: not}) : null);

// 097 ve sonrası: feature_counters adları
const SAYAC = {
  turning_point: "Kırılma anı", "turning_point.shown": "Panel gösterildi", "turning_point.tried": "Başka hamle denendi",
  captain_daily: "Kaptanın Hamlesi", "captain_daily.started": "Soru açıldı", "captain_daily.answered": "İlk yanıt verildi",
  "captain_daily.first_correct": "İlk yanıt doğru", "captain_daily.hint_before_answer": "İlk yanıttan önce ipucu açıldı",
  "captain_daily.solved_on_retry": "Tekrarda çözüldü", "captain_daily.series_completed": "Yedi soru tamamlandı",
  early_training: "Erken antrenman deneyi", "early_training.early_search": "8 sn grubu: kuyruğa girdi", "early_training.early_matched": "8 sn grubu: eşleşti",
  "early_training.early_left": "8 sn grubu: aramadan çıktı", "early_training.early_training": "8 sn grubu: aramadan antrenmana geçti",
  "early_training.control_search": "20 sn grubu: kuyruğa girdi", "early_training.control_matched": "20 sn grubu: eşleşti",
  "early_training.control_left": "20 sn grubu: aramadan çıktı", "early_training.control_training": "20 sn grubu: aramadan antrenmana geçti",
  daily_match: "Günün Maçı", "daily_match.played": "Maç kuruldu", "daily_match.day_won": "Günün ilk galibiyeti",
  match_series: "Haftalık Maç Serisi", "match_series.started": "Seriye başlandı", "match_series.finished": "On maç oynandı",
  weekend_cup: "Bronz Kupası", "weekend_cup.started": "Etkinliğe başlandı", "weekend_cup.badge_earned": "Rozet kazanıldı",
  "weekend_cup.stage1_played": "Bölüm 1: maç kuruldu", "weekend_cup.stage1_won": "Bölüm 1: kazanıldı",
  "weekend_cup.stage2_played": "Bölüm 2: maç kuruldu", "weekend_cup.stage2_won": "Bölüm 2: kazanıldı",
  "weekend_cup.stage3_played": "Bölüm 3: maç kuruldu", "weekend_cup.stage3_won": "Bölüm 3: kazanıldı",
  albums: "Koleksiyon albümleri", "albums.opened_sets_0": "Açıldı: tamamlanan set yok", "albums.opened_sets_1": "Açıldı: 1 set tamam",
  "albums.opened_sets_2": "Açıldı: 2 set tamam", "albums.opened_sets_3": "Açıldı: 3 set tamam",
  "albums.showcase_saved": "Vitrin kaydedildi", "albums.showcase_cleared": "Vitrin kaldırıldı",
  friend_rematch: "Dostluk rövanşı", "friend_rematch.offered": "Rövanş yapılabilen maç bitti", "friend_rematch.requested": "Rövanş istendi",
  "friend_rematch.game2_started": "Serinin 2. maçı kuruldu", "friend_rematch.game3_started": "Serinin 3. maçı kuruldu",
  "friend_rematch.declined": "İstek reddedildi", "friend_rematch.cancelled": "İsteyen vazgeçti", "friend_rematch.left": "İstek yokken ayrılındı",
  animated_cards: "Hareketli kart görünümleri", "animated_cards.equipped_aurora": "Kuzey Işıkları kuşanıldı",
  "animated_cards.equipped_ember": "Kor Alevi kuşanıldı", "animated_cards.equipped_comet": "Kuyruklu Yıldız kuşanıldı",
  clubs: "Kulüpler", "clubs.created": "Kulüp kuruldu", "clubs.invited": "Arkadaş davet edildi", "clubs.joined": "Davet kabul edildi",
  "clubs.declined": "Davet reddedildi", "clubs.left": "Üye ayrıldı", "clubs.removed": "Kaptan üye çıkardı", "clubs.transferred": "Kaptanlık devredildi",
  "clubs.contribution": "Kulüp üyesinin maçı sayıldı", "clubs.reward_claimed": "Haftalık ödül alındı", "clubs.cheer": "Tebrik gönderildi",
  tactic_tournament: "Haftalık taktik turnuvası", "tactic_tournament.started": "İlk soru yanıtlandı", "tactic_tournament.finished": "On soru yanıtlandı"};

function basitTablo(rows, cols) {
  if (!rows || !rows.length) return el("p", {class: "state", text: "Kayıt yok."});
  return el("div", {class: "table-wrap"}, el("table", {},
    el("thead", {}, el("tr", {}, cols.map((c) => el("th", {scope: "col", text: c[1]})))),
    el("tbody", {}, rows.map((r) => el("tr", {}, cols.map((c) => {
      const v = c[2] ? c[2](r) : fmt(r[c[0]]);
      return el("td", {class: typeof v === "string" && v.length > 40 ? "wrap" : ""}, v);
    }))))));
}

function grafik(baslik, noktalar) {
  if (!noktalar.length) return el("p", {class: "state", text: baslik + ": veri yok."});
  const w = 700, h = 180, en = Math.max(1, ...noktalar.map((n) => n[1]));
  const g = svg("svg", {viewBox: `0 0 ${w} ${h}`, role: "img", "aria-label": baslik + ", en yüksek " + en});
  const adim = (w - 30) / noktalar.length;
  noktalar.forEach(([ad, v], i) => {
    const y = (v / en) * (h - 40);
    const bar = svg("rect", {class: "bar", x: 30 + i * adim + 1, y: h - 22 - y, width: Math.max(1, adim - 2), height: y, rx: 2});
    bar.append(svg("title", {}, ad + ": " + v));
    g.append(bar);
    if (i % Math.ceil(noktalar.length / 8) === 0) g.append(svg("text", {class: "axis", x: 30 + i * adim, y: h - 8}, String(ad).slice(5)));
  });
  g.append(svg("text", {class: "axis", x: 0, y: 14}, String(en)), svg("text", {class: "axis", x: 0, y: h - 24}, "0"));
  return el("div", {class: "card"}, el("h2", {text: baslik}), g);
}

function csvHucre(v) {
  let s = v === null || v === undefined ? "" : typeof v === "object" ? JSON.stringify(v) : String(v);
  if (/^[=+\-@\t\r]/.test(s)) s = "'" + s;
  return '"' + s.replace(/"/g, '""') + '"';
}
function indir(ad, rows) {
  if (!rows.length) return;
  const keys = Object.keys(rows[0]);
  const metin = "﻿" + [keys.map(csvHucre).join(",")].concat(rows.map((r) => keys.map((k) => csvHucre(r[k])).join(","))).join("\r\n");
  const a = el("a", {href: URL.createObjectURL(new Blob([metin], {type: "text/csv;charset=utf-8"})), download: ad + ".csv"});
  document.body.append(a); a.click(); a.remove(); URL.revokeObjectURL(a.href);
}

/* Sayfalı, filtreli, CSV'li sunucu listesi */
function liste(kaynak, cols, opts = {}) {
  const durum = {page: 1, q: opts.q || "", status: opts.status || "", from: ""};
  const govde = el("div", {});
  const query = (page, size) => {
    const p = new URLSearchParams({page, size});
    for (const k of ["q", "status", "from"]) if (durum[k]) p.set(k, durum[k]);
    return M + "/list/" + kaynak + "?" + p;
  };
  async function yukle() {
    govde.replaceChildren(el("p", {class: "state", role: "status", text: "Yükleniyor…"}));
    try {
      const r = await api(query(durum.page, 25));
      const son = Math.max(1, Math.ceil(r.total / r.size));
      const sutunlar = opts.actions ? cols.concat([["_a", "İşlem", opts.actions]]) : cols;
      govde.replaceChildren(basitTablo(r.rows, sutunlar), el("div", {class: "pager"},
        el("span", {class: "muted", text: r.total + " kayıt · sayfa " + r.page + "/" + son}),
        el("button", {class: "ghost", disabled: durum.page <= 1, onclick: () => { durum.page--; yukle(); }, text: "Önceki"}),
        el("button", {class: "ghost", disabled: durum.page >= son, onclick: () => { durum.page++; yukle(); }, text: "Sonraki"})));
    } catch (e) {
      govde.replaceChildren(el("div", {class: "error-box", role: "alert"}, e.message, " ",
        el("button", {class: "ghost", onclick: yukle, text: "Tekrar dene"})));
    }
  }
  const q = el("input", {type: "search", placeholder: "Ara", "aria-label": "Ara", value: durum.q});
  const s = opts.statuses ? el("select", {"aria-label": "Durum"}, el("option", {value: "", text: "Tümü"}),
    opts.statuses.map((v) => el("option", {value: v, text: v, selected: v === durum.status}))) : null;
  const f = el("input", {type: "date", "aria-label": "Başlangıç tarihi"});
  const form = el("form", {class: "filters", onsubmit: (ev) => {
    ev.preventDefault(); durum.page = 1; durum.q = q.value.trim(); durum.status = s ? s.value : durum.status; durum.from = f.value; yukle();
  }}, q, s, f, el("button", {type: "submit", text: "Filtrele"}),
    el("button", {type: "button", class: "ghost", text: "CSV indir", onclick: async (ev) => {
      ev.target.disabled = true;
      try {
        let hepsi = [];
        for (let p = 1; p <= 20; p++) {
          const r = await api(query(p, 500));
          hepsi = hepsi.concat(r.rows);
          if (hepsi.length >= r.total) break;
        }
        indir(kaynak, hepsi);
        if (!hepsi.length) await modal("CSV", [{note: "İndirilecek kayıt yok."}], "Tamam");
      } catch (e) { await modal("CSV", [{note: e.message}], "Tamam"); }
      ev.target.disabled = false;
    }}));
  yukle();
  return el("section", {}, form, govde);
}

/* Ayar satırları (gerçek para açma ayrı onay ister) */
function ayarSatiri(cfg, key, aciklama) {
  const v = cfg[key];
  const money = MONEY_KEYS.includes(key);
  let kontrol;
  if (typeof v === "boolean") {
    kontrol = el("button", {class: v ? "danger" : "ghost", disabled: !can(money && !v ? "owner" : "operator"),
      text: v ? "Açık — kapat" : "Kapalı — aç",
      onclick: () => act((v ? "Kapat: " : "Aç: ") + key, M + "/config", {patch: {[key]: !v}}, {money: money && !v})});
  } else {
    kontrol = el("div", {class: "row"}, el("code", {text: fmt(v)}),
      el("button", {class: "ghost", disabled: !can("operator"), text: "Değiştir", onclick: async () => {
        const g = await modal(key, [{name: "deger", label: "Yeni değer (sayı, metin ya da JSON)", value: typeof v === "object" ? JSON.stringify(v) : String(v), required: true, area: typeof v === "object"}], "Devam");
        if (!g) return;
        let yeni = g.deger;
        try { if (typeof v !== "string") yeni = JSON.parse(g.deger); }
        catch (_) { await modal("Geçersiz değer", [{note: "JSON okunamadı."}], "Tamam"); return; }
        await act("Ayar: " + key, M + "/config", {patch: {[key]: yeni}});
      }}));
  }
  return el("div", {class: "setting"}, el("div", {}, el("b", {text: key}), " ", money ? el("span", {class: "chip", text: "gerçek para"}) : null,
    aciklama ? el("div", {class: "muted", text: aciklama}) : null), kontrol);
}
async function ayarlar(keys) {
  const o = await api(M + "/overview");
  return el("div", {class: "card"}, el("h2", {text: "Bayraklar ve ayarlar (sürüm " + o.config_version + ")"}),
    keys.filter((k) => k in o.config).map((k) => ayarSatiri(o.config, k)));
}

const urunIslem = (r) => el("div", {class: "row"}, ["draft", "active", "paused", "retired"].filter((s) => s !== r.status).map((s) =>
  el("button", {class: s === "active" ? "danger" : "ghost", disabled: !can(s === "active" ? "owner" : "operator"), text: s,
    onclick: () => act(r.id + " → " + s, M + "/products/" + encodeURIComponent(r.id), {status: s}, {money: s === "active"})})));
const URUN_SUTUN = [["id", "Ürün"], ["category", "Tür"], ["status", "Durum"], ["name", "Ad"], ["contents", "İçerik"], ["purchase_limit", "Limit"], ["satis", "Satış"]];
const urunler = (kategori) => liste("products", URUN_SUTUN, {status: kategori, actions: urunIslem,
  statuses: kategori ? null : ["draft", "active", "paused", "retired", "GEM_PACK", "STARTER_PACK", "SEASON_PASS"]});

const SATIS_SUTUN = [["created_at", "Tarih"], ["username", "Oyuncu"], ["product_id", "Ürün"], ["platform", "Platform"],
  ["environment", "Ortam"], ["status", "Durum"], ["quantity", "Adet"], ["price_micros", "Fiyat (mağaza)", (r) => para(r.price_micros, r.currency)],
  ["failure_reason", "Neden"], ["store_transaction_id", "Mağaza işlemi"]];

/* ---------- 089: görsel parçalar ---------- */
const sayi = (v) => v === null || v === undefined || v === "" ? "—" : Number(v).toLocaleString("tr-TR");
function once(t) {
  if (!t) return "hiç";
  const s = (Date.now() - new Date(t).getTime()) / 1000;
  if (s < 60) return "az önce";
  if (s < 3600) return Math.floor(s / 60) + " dk önce";
  if (s < 86400) return Math.floor(s / 3600) + " sa önce";
  if (s < 86400 * 30) return Math.floor(s / 86400) + " gün önce";
  return new Date(t).toLocaleDateString("tr-TR");
}
function toast(metin, kotu) {
  const kok = document.getElementById("toast-root");
  if (!kok) return;
  const t = el("div", {class: "toast" + (kotu ? " bad" : ""), role: "status", text: metin});
  kok.append(t);
  setTimeout(() => t.remove(), 4500);
}
const RENKLER = ["#7c5cff", "#e8590c", "#1c9fb8", "#d6336c", "#2f9e44", "#4c6ef5", "#ae3ec9", "#c08a00"];
function avatar(ad, buyuk) {
  let h = 0;
  for (const ch of String(ad || "?")) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
  const a = el("span", {class: "avatar" + (buyuk ? " lg" : ""), "aria-hidden": "true", text: String(ad || "?").slice(0, 1).toUpperCase()});
  a.style.background = RENKLER[h % RENKLER.length];
  return a;
}
function kpi(ad, deger, o = {}) {
  return el("div", {class: "card kpi" + (o.tone ? " t-" + o.tone : "")},
    o.ic ? el("div", {class: "ic", "aria-hidden": "true", text: o.ic}) : null,
    el("span", {class: "muted", text: ad}), el("b", {text: typeof deger === "number" ? sayi(deger) : fmt(deger)}),
    o.not ? el("span", {class: "muted", text: o.not}) : null);
}
/* Çizgi grafik: gunler [{day, ...}], seri [etiket, alan] */
function cizgi(baslik, gunler, seri) {
  const w = 720, h = 210, sol = 36, alt = 24, ust = 10;
  const en = Math.max(4, Math.ceil(Math.max(0, ...gunler.map((d) => Number(d[seri[1]]) || 0)) / 4) * 4);
  const x = (i) => sol + (gunler.length <= 1 ? 0 : i * (w - sol - 10) / (gunler.length - 1));
  const y = (v) => ust + (h - alt - ust) * (1 - v / en);
  const g = svg("svg", {viewBox: `0 0 ${w} ${h}`, role: "img", "aria-label": baslik + ", en yüksek " + en});
  for (let k = 0; k <= 4; k++) {
    const yy = ust + (h - alt - ust) * k / 4;
    g.append(svg("line", {class: "gridline", x1: sol, x2: w - 10, y1: yy, y2: yy}),
      svg("text", {class: "axis", x: 0, y: yy + 3}, String(Math.round(en * (1 - k / 4)))));
  }
  if (gunler.length) {
    const yol = gunler.map((d, i) => (i ? "L" : "M") + x(i).toFixed(1) + " " + y(Number(d[seri[1]]) || 0).toFixed(1)).join(" ");
    g.append(svg("path", {class: "area-a", d: yol + ` L ${x(gunler.length - 1)} ${h - alt} L ${x(0)} ${h - alt} Z`}),
      svg("path", {class: "line-a", d: yol}));
    const adim = Math.ceil(gunler.length / 7);
    gunler.forEach((d, i) => {
      if (i % adim === 0 || i === gunler.length - 1) g.append(svg("text", {class: "axis", x: x(i), y: h - 6, "text-anchor": i === gunler.length - 1 ? "end" : i === 0 ? "start" : "middle"}, String(d.day).slice(5)));
      const n = svg("circle", {class: "bar", cx: x(i), cy: y(Number(d[seri[1]]) || 0), r: 3});
      n.append(svg("title", {}, d.day + " · " + seri[0] + ": " + (d[seri[1]] || 0)));
      g.append(n);
    });
  }
  const toplam = gunler.reduce((t, d) => t + (Number(d[seri[1]]) || 0), 0);
  return el("div", {class: "card"}, el("div", {class: "row between"}, el("h3", {text: baslik}),
    el("span", {class: "chip", text: "Toplam " + sayi(toplam)})), g);
}
function durumCipleri(x) {
  return el("div", {class: "row"},
    x.online ? el("span", {class: "chip ok", text: "● çevrimiçi"}) : null,
    x.is_banned ? el("span", {class: "chip bad", text: "askıda"}) : null,
    x.is_bot ? el("span", {class: "chip info", text: "bot"}) : null,
    x.deleted || x.deleted_at ? el("span", {class: "chip warn", text: "silindi"}) : null,
    x.open_reports > 0 ? el("span", {class: "chip warn", text: x.open_reports + " bildirim"}) : null);
}
function anahtar() {
  if (window.crypto && crypto.randomUUID) return crypto.randomUUID();
  const b = new Uint8Array(16); crypto.getRandomValues(b);
  return Array.from(b, (v) => v.toString(16).padStart(2, "0")).join("");
}

/* Oyuncu detayı: sağdan açılan panel */
async function oyuncuAc(id) {
  let kok = document.getElementById("drawer-root");
  if (!kok) { kok = el("div", {id: "drawer-root"}); document.body.append(kok); }
  const esc = (ev) => { if (ev.key === "Escape" && !document.querySelector(".modal-bg")) kapat(); };
  const kapat = () => { kok.replaceChildren(); removeEventListener("keydown", esc); };
  addEventListener("keydown", esc);
  const panel = el("aside", {class: "drawer", role: "dialog", "aria-modal": "true", "aria-label": "Oyuncu ayrıntısı"},
    el("div", {class: "skeleton"}));
  kok.replaceChildren(el("div", {class: "drawer-bg", onclick: (ev) => { if (ev.target === ev.currentTarget) kapat(); }}, panel));
  let sekme = "matches";
  async function ciz() {
    let d;
    try { d = await api(M + "/players/" + encodeURIComponent(id)); }
    catch (e) {
      panel.replaceChildren(el("div", {class: "error-box", role: "alert", text: e.message}),
        el("button", {class: "ghost", onclick: kapat, text: "Kapat"}));
      return;
    }
    const p = d.player;
    const pasif = p.is_bot || !!p.deleted_at;
    const islemler = el("div", {class: "row"},
      el("button", {class: "gold", type: "button", disabled: !can("owner") || pasif, title: can("owner") ? "" : "Yalnız owner",
        text: "◆ Altın / elmas gönder", onclick: () => act("Altın / elmas: " + p.username, M + "/players/" + p.id + "/grant", {key: anahtar()}, {
          fields: [{note: "Şu an: " + sayi(p.coins) + " altın, " + sayi(p.gems) + " ücretsiz elmas. Eksi değer düzeltme yapar (ör. -100). Gönderilen elmas ücretsiz elmastır. Tek seferde en fazla 1.000.000 altın ve 100.000 elmas."},
            {name: "coins", label: "Altın", type: "number", value: "0"}, {name: "gems", label: "Elmas", type: "number", value: "0"}],
          check: (v) => {
            const c = Number(v.coins || 0), g = Number(v.gems || 0);
            if (!Number.isInteger(c) || !Number.isInteger(g)) return "Miktar tam sayı olmalı.";
            if (!c && !g) return "Altın ya da elmas miktarı gir.";
            return null;
          },
          okLabel: "Gönder",
          success: (s) => s.replay ? "Bu istek zaten uygulanmıştı; bakiye değişmedi." : p.username + " · yeni bakiye: " + sayi(s.coins) + " altın, " + sayi(s.gems) + " elmas",
          after: ciz})}),
      el("button", {class: p.is_banned ? "ghost" : "danger", type: "button", disabled: !can("operator") || pasif,
        text: p.is_banned ? "Askıyı kaldır" : "⛔ Askıya al",
        onclick: () => act((p.is_banned ? "Askıyı kaldır: " : "Askıya al: ") + p.username, M + "/players/" + p.id + "/ban",
          {banned: !p.is_banned}, {danger: !p.is_banned, after: ciz,
            fields: p.is_banned ? [] : [{note: "Oyuncu giriş yapamaz ve maç arayamaz. Gerekçe oyuncunun hesabına askı nedeni olarak yazılır."}]})}),
      el("button", {class: "ghost", type: "button", disabled: !can("operator") || pasif, text: "Adı sıfırla",
        onclick: () => act("Adı oyuncu_xxxx yap: " + p.username, M + "/players/" + p.id + "/rename", {},
          {danger: true, after: ciz, fields: [{note: "Uygunsuz kullanıcı adı için. Oyuncu adını sonra yeniden seçemez; yeni ad rastgele olur."}]})}),
      el("button", {class: "ghost", type: "button", disabled: !can("operator") || pasif, text: p.metrics_excluded ? "Ölçüme geri al" : "Ölçüm dışı bırak",
        onclick: () => act((p.metrics_excluded ? "Ölçüme geri al: " : "Ölçüm dışı bırak: ") + p.username, M + "/players/" + p.id + "/metrics", {excluded: !p.metrics_excluded},
          {after: ciz, fields: [{note: "Deneme hesapları içindir. Yalnız raporları etkiler; oyuncu fark etmez."}]})}));
    const bilgi = (ad, deger) => el("div", {class: "it"}, el("span", {class: "muted", text: ad}), el("span", {}, deger));
    const tablolar = {
      matches: ["Maçlar", d.matches, [["created_at", "Tarih"], ["mode", "Mod"], ["opponent", "Rakip"], ["result", "Sonuç", (r) =>
        el("span", {class: "chip " + ({win: "ok", loss: "bad", draw: ""}[r.result] || ""), text: ({win: "galibiyet", loss: "mağlubiyet", draw: "beraberlik"}[r.result] || r.status)})], ["status", "Durum"]]],
      gems: ["Elmas defteri", d.gem_ledger, [["created_at", "Tarih"], ["delta", "Değişim", (r) => el("span", {class: "delta " + (r.delta >= 0 ? "pos" : "neg"), text: (r.delta > 0 ? "+" : "") + sayi(r.delta)})], ["gems_after", "Sonra"], ["reason", "Neden"], ["source_id", "Kaynak"]]],
      coins: ["Altın defteri", d.coin_ledger, [["created_at", "Tarih"], ["coins_delta", "Değişim", (r) => el("span", {class: "delta " + (r.coins_delta >= 0 ? "pos" : "neg"), text: (r.coins_delta > 0 ? "+" : "") + sayi(r.coins_delta)})], ["coins_after", "Sonra"], ["entry_type", "Tür"], ["source_type", "Kaynak"]]],
      purchases: ["Satın almalar", d.purchases, [["created_at", "Tarih"], ["product_id", "Ürün"], ["platform", "Platform"], ["environment", "Ortam"], ["status", "Durum"], ["price_micros", "Fiyat", (r) => para(r.price_micros, r.currency)]]],
      reports: ["Bildirimler", d.reports, [["created_at", "Tarih"], ["reason", "Neden"], ["status", "Durum"], ["reporter", "Bildiren"], ["details", "Açıklama"], ["resolution", "Sonuç"]]],
      admin: ["Yönetici işlemleri", d.admin_actions, [["created_at", "Tarih"], ["actor", "Kim"], ["action", "İşlem"], ["patch", "Ayrıntı"], ["reason", "Gerekçe"]]],
    };
    const icerik = el("div", {});
    const sekmeler = el("div", {class: "tabs", role: "tablist"}, Object.entries(tablolar).map(([k, [ad, satirlar]]) =>
      el("button", {type: "button", role: "tab", "aria-selected": String(k === sekme), text: ad + " (" + satirlar.length + ")", onclick: () => {
        sekme = k;
        sekmeler.querySelectorAll("button").forEach((b) => b.setAttribute("aria-selected", String(b.textContent.startsWith(ad))));
        icerik.replaceChildren(basitTablo(satirlar, tablolar[k][2]));
      }})));
    icerik.replaceChildren(basitTablo(tablolar[sekme][1], tablolar[sekme][2]));
    panel.replaceChildren(
      el("div", {class: "row between"},
        el("div", {class: "who"}, avatar(p.username, true), el("div", {},
          el("h1", {text: p.username}), el("div", {class: "row"}, durumCipleri(p), el("span", {class: "muted", text: "son görülme " + once(p.last_seen_at)})))),
        el("button", {class: "ghost", type: "button", "aria-label": "Kapat", onclick: kapat, text: "✕"})),
      el("div", {class: "cards"},
        kpi("Altın", p.coins, {tone: "gold", ic: "●"}), kpi("Ücretsiz elmas", p.gems, {tone: "info", ic: "◆"}),
        kpi("Ücretli elmas", p.paid_gems, {ic: "₺", not: p.paid_gems_debt ? "borç: " + sayi(p.paid_gems_debt) : null}),
        kpi("Kupa", p.mmr, {ic: "♛"}), kpi("Maç", p.wins + p.losses + p.draws, {ic: "⚽", not: p.wins + "G · " + p.losses + "M · " + p.draws + "B"}),
        kpi("Kart", p.cards, {ic: "▦", not: sayi(p.friends) + " arkadaş · " + sayi(p.blocked_by) + " engelleyen"})),
      el("h2", {text: "İşlemler"}), islemler,
      el("h2", {text: "Hesap"}),
      el("div", {class: "card list"},
        bilgi("E-posta", p.email || "—"), bilgi("Oyuncu kimliği", el("code", {text: p.id})),
        bilgi("Katıldı", fmt(p.created_at)), bilgi("Son görülme", fmt(p.last_seen_at)),
        p.is_banned ? bilgi("Askı nedeni", p.ban_reason || "—") : null,
        p.deleted_at ? bilgi("Silindi", fmt(p.deleted_at)) : null),
      sekmeler, icerik);
  }
  await ciz();
}

/* ---------- Sayfalar ---------- */
/* 074: kozmetik kataloğu */
const NADIRLIK = ["common", "rare", "epic", "legendary"];
/* Uygulamada paketli görselin önizlemesi (emoji: animasyonlu) */
function onizleme(r) {
  if (!/^[a-z0-9_]+$/.test(r.slug)) return "—";
  const yol = r.slot === "emote" ? "/admin/assets/emotes/" + r.slug + ".gif" : "/admin/assets/items/" + r.slug + ".png";
  const img = el("img", {src: yol, alt: r.slug + " önizlemesi", width: 56, height: 56, loading: "lazy", class: "thumb"});
  img.addEventListener("error", () => img.replaceWith(document.createTextNode("vektör")));
  return img;
}
const dugme = (ad, is) => el("button", {class: "ghost", type: "button", disabled: !can("operator"), text: ad, onclick: is});

async function kozmetikUrunleri() {
  const k = await api(M + "/catalog");
  const duzenle = (r) => dugme("Düzenle", async () => {
    const g = await modal(r.slug, [{name: "name", label: "Ad", value: r.name, required: true},
      {name: "description", label: "Açıklama", value: r.description, required: true},
      {name: "rarity", label: "Nadirlik", options: NADIRLIK, value: r.rarity || "common"},
      {name: "sort_order", label: "Katalog sırası", type: "number", value: r.sort_order, required: true}], "Devam");
    if (g) await act("Ürün: " + r.slug, M + "/catalog/" + encodeURIComponent(r.slug),
      {patch: {name: g.name, description: g.description, rarity: g.rarity, sort_order: Number(g.sort_order)}});
  });
  const teklif = (r) => dugme("Teklif oluştur", async () => {
    const g = await modal("Yeni teklif: " + r.slug, [{note: "Teklif TASLAK açılır; Kozmetik yönetimi sayfasından yayına alınır."},
      {name: "offer", label: "Teklif kimliği", value: "offer_" + r.slug, required: true},
      {name: "price_gems", label: "Elmas fiyatı", type: "number", required: true}], "Devam");
    if (g) await act("Teklif: " + g.offer, M + "/offer-create", {offer: g.offer, slug: r.slug, price_gems: Number(g.price_gems)});
  });
  const yeni = k.unused_assets.length === 0
    ? el("p", {class: "muted", text: "Ürünü olmayan paketli görsel yok. Yeni görsel uygulama sürümüyle gelir."})
    : dugme("Yeni ürün", async () => {
      const g = await modal("Yeni kozmetik ürün", [
        {name: "slug", label: "Paketli görsel", options: k.unused_assets.map((a) => a.slug), value: k.unused_assets[0].slug},
        {name: "name", label: "Ad", required: true}, {name: "description", label: "Açıklama", required: true},
        {name: "rarity", label: "Nadirlik", options: NADIRLIK, value: "common"}], "Devam");
      if (g) await act("Yeni ürün: " + g.slug, M + "/catalog",
        {slug: g.slug, name: g.name, description: g.description, rarity: g.rarity});
    });
  const sezon = dugme("Sezon ödülü ata / kaldır", async () => {
    const g = await modal("Başlamamış sezonun premium ödülü", [
      {note: "Başlamış sezonlar değiştirilemez. Son sezon: " + (k.last_season || 0) + ". Kimliği boş bırakmak atamayı kaldırır."},
      {name: "season_number", label: "Sezon numarası", type: "number", value: (k.last_season || 0) + 1, required: true},
      {name: "tier", label: "Kademe", type: "number", required: true},
      {name: "slug", label: "Kozmetik kimliği"}], "Devam");
    if (g) await act("Sezon ödülü", M + "/season-rewards",
      {season_number: Number(g.season_number), tier: Number(g.tier), slug: g.slug});
  });
  return [el("h2", {text: "Ürünler"}), yeni,
    basitTablo(k.items, [["slug", "Görsel", onizleme], ["slug", "Kimlik"], ["name", "Ad"], ["slot", "Tür"],
      ["rarity", "Nadirlik"], ["sort_order", "Sıra"], ["min_app_version", "En düşük sürüm"], ["owners", "Sahip"],
      ["offers", "Teklif"], ["slug", "İşlem", (r) => el("div", {class: "row"}, duzenle(r), teklif(r))]]),
    el("h2", {text: "Sezon ödülü atamaları"}), sezon,
    basitTablo(k.season_rewards, [["season_number", "Sezon"], ["tier", "Kademe"], ["slug", "Kozmetik"], ["applied", "Uygulandı"]])];
}
/* 070: maç içi emoji ayarları */
async function emojiAyarlari() {
  const s = await api(M + "/emotes");
  const alanlar = [["enabled", "Emojiler açık"], ["deck_max", "Destede en fazla"], ["cooldown_ms", "Bekleme (ms)"],
    ["match_limit", "Maç başına sınır"], ["display_ms", "Gösterim süresi (ms)"]];
  return el("div", {class: "card"}, el("h2", {text: "Maç içi emojiler"}),
    basitTablo([Object.assign({}, s)], alanlar.concat([["sent_last_24h", "Son 24 saatte gönderilen"]])),
    el("button", {class: "ghost", type: "button", disabled: !can("operator"), text: "Emoji ayarlarını düzenle", onclick: async () => {
      const g = await modal("Emoji ayarları", alanlar.map(([name, label]) => name === "enabled"
        ? {name, label, options: ["false", "true"], value: String(s.enabled)}
        : {name, label, type: "number", value: s[name], required: true}), "Devam");
      if (g) await act("Emoji ayarları", M + "/emotes", {patch: {enabled: g.enabled === "true", deck_max: Number(g.deck_max),
        cooldown_ms: Number(g.cooldown_ms), match_limit: Number(g.match_limit), display_ms: Number(g.display_ms)}});
    }}));
}
const VIEWS = {
  /* 089: genel bakış (30 sn'de bir kendini yeniler) */
  async overview() {
    const kutu = el("div", {});
    async function ciz() {
      const [p, o] = await Promise.all([api(M + "/players/overview"), api(M + "/overview")]);
      const pl = p.players, c = o.config;
      const kisi = (r, i, sag) => el("div", {class: "it"},
        el("div", {class: "who"}, i === null ? null : el("span", {class: "rank", text: i + 1}), avatar(r.username),
          el("a", {href: "#players", onclick: (ev) => { ev.preventDefault(); oyuncuAc(r.id); }, text: r.username})), sag);
      kutu.replaceChildren(
        el("span", {class: "live"}, el("span", {class: "dot"}), "Canlı · 30 sn'de bir yenilenir · son: " + new Date(p.generated_at).toLocaleTimeString("tr-TR")),
        el("h2", {text: "Şu an"}),
        el("div", {class: "cards"},
          kpi("Çevrimiçi oyuncu", pl.online_now, {tone: "ok", ic: "●", not: "son 10 dakikada uygulamada"}),
          kpi("Maçta", p.live.players_in_match, {tone: "info", ic: "⚽", not: sayi(p.live.matches_active) + " aktif maç"}),
          kpi("Eşleşme kuyruğu", p.live.in_queue, {ic: "⏳", not: "rakip arayan"}),
          kpi("Bugün oynanan maç", p.matches.today, {ic: "▣", not: "7 günde " + sayi(p.matches.last_7d)}),
          kpi("Açık bildirim", p.open_reports, {tone: p.open_reports ? "bad" : "", ic: "⚑", not: "24 saat içinde incele"})),
        el("h2", {text: "Topluluk"}),
        el("div", {class: "cards"},
          kpi("Toplam üye", pl.total, {tone: "gold", ic: "♛", not: "bot ve silinen hesaplar hariç"}),
          kpi("Bugün katılan", pl.new_today, {tone: "ok", ic: "+", not: "7 gün: " + sayi(pl.new_7d) + " · 30 gün: " + sayi(pl.new_30d)}),
          kpi("Son 24 saatte aktif", pl.active_24h, {ic: "☀", not: "7 gün: " + sayi(pl.active_7d) + " · 30 gün: " + sayi(pl.active_30d)}),
          kpi("Askıdaki hesap", pl.banned, {tone: pl.banned ? "bad" : "", ic: "⛔", not: "silinen hesap: " + sayi(p.deleted)})),
        el("div", {class: "grid2"},
          cizgi("Yeni üye · son 30 gün", p.daily, ["Yeni üye", "signups"]),
          el("div", {class: "card"}, el("h3", {text: "Son katılanlar"}),
            el("div", {class: "list"}, p.recent_signups.map((r) => kisi(r, null, el("span", {class: "muted", text: once(r.created_at)})))))),
        el("div", {class: "grid2"},
          cizgi("Oynanan maç · son 30 gün", p.daily, ["Maç", "matches"]),
          el("div", {class: "card"}, el("h3", {text: "En yüksek kupa"}),
            el("div", {class: "list"}, p.top_players.map((r, i) => kisi(r, i, el("b", {class: "gold-t", text: sayi(r.mmr)})))))),
        el("h2", {text: "Ekonomi"}),
        el("div", {class: "cards"},
          kpi("Dolaşımdaki altın", p.economy.coins, {tone: "gold", ic: "●"}),
          kpi("Ücretsiz elmas", p.economy.gems, {tone: "info", ic: "◆"}),
          kpi("Ücretli elmas", p.economy.paid_gems, {ic: "₺", not: "satın alınmış, harcanmamış"}),
          kpi("Satış", c.iap_enabled ? "AÇIK" : "kapalı", {tone: c.iap_enabled ? "ok" : "", ic: "🛒"}),
          kpi("Reklam", c.rewarded_ads_enabled ? "AÇIK" : "kapalı", {tone: c.rewarded_ads_enabled ? "ok" : "", ic: "▶"})));
    }
    kutu.replaceChildren(el("div", {class: "cards"}, [1, 2, 3, 4].map(() => el("div", {class: "skeleton"}))));
    await ciz();
    canli(() => ciz().catch(() => {}), 30000);
    return kutu;
  },
  /* 089: oyuncu listesi; satıra tıklayınca ayrıntı paneli */
  async players() {
    const durum = {q: "", status: "", sort: "created", page: 1};
    const govde = el("div", {});
    const sorgu = (page, size) => M + "/players?" + new URLSearchParams({q: durum.q, status: durum.status, sort: durum.sort, page, size});
    async function yukle() {
      govde.replaceChildren(el("div", {class: "skeleton"}));
      try {
        const r = await api(sorgu(durum.page, 25));
        const son = Math.max(1, Math.ceil(r.total / r.size));
        const pager = el("div", {class: "pager"},
          el("span", {class: "muted", text: sayi(r.total) + " oyuncu · sayfa " + r.page + "/" + son}),
          el("button", {class: "ghost small", disabled: durum.page <= 1, onclick: () => { durum.page--; yukle(); }, text: "‹ Önceki"}),
          el("button", {class: "ghost small", disabled: durum.page >= son, onclick: () => { durum.page++; yukle(); }, text: "Sonraki ›"}));
        if (!r.rows.length) { govde.replaceChildren(el("p", {class: "state", text: "Bu filtreye uyan oyuncu yok."})); return; }
        const basliklar = [["Oyuncu"], ["Durum"], ["Kupa", 1], ["Maç", 1], ["G / M / B", 1], ["Altın", 1], ["Elmas", 1], ["Katıldı"], ["Son görülme"]];
        govde.replaceChildren(el("div", {class: "table-wrap"}, el("table", {},
          el("thead", {}, el("tr", {}, basliklar.map(([t, n]) => el("th", {scope: "col", class: n ? "num" : "", text: t})))),
          el("tbody", {}, r.rows.map((x) => el("tr", {class: "click", tabindex: "0", onclick: () => oyuncuAc(x.id),
            onkeydown: (ev) => { if (ev.key === "Enter") oyuncuAc(x.id); }},
            el("td", {}, el("div", {class: "who"}, avatar(x.username), el("div", {}, x.username, el("small", {text: x.email || ""})))),
            el("td", {}, durumCipleri(x)),
            el("td", {class: "num", text: sayi(x.mmr)}),
            el("td", {class: "num", text: sayi(x.matches)}),
            el("td", {class: "num muted", text: x.wins + " / " + x.losses + " / " + x.draws}),
            el("td", {class: "num gold-t", text: sayi(x.coins)}),
            el("td", {class: "num", text: sayi(x.gems) + (x.paid_gems ? " + " + sayi(x.paid_gems) + " ücretli" : "")}),
            el("td", {text: new Date(x.created_at).toLocaleDateString("tr-TR")}),
            el("td", {}, el("span", {class: "dot" + (x.online ? " on" : "")}), " ", once(x.last_seen_at))))))), pager);
      } catch (e) {
        govde.replaceChildren(el("div", {class: "error-box", role: "alert"}, e.message, " ",
          el("button", {class: "ghost", onclick: yukle, text: "Tekrar dene"})));
      }
    }
    const secim = (ad, secenekler, alan) => {
      const s = el("select", {"aria-label": ad, onchange: () => { durum[alan] = s.value; durum.page = 1; yukle(); }},
        secenekler.map(([v, t]) => el("option", {value: v, text: t, selected: v === durum[alan]})));
      return s;
    };
    const q = el("input", {type: "search", placeholder: "Ad, e-posta ya da oyuncu kimliği", "aria-label": "Oyuncu ara"});
    const form = el("form", {class: "filters", onsubmit: (ev) => { ev.preventDefault(); durum.q = q.value.trim(); durum.page = 1; yukle(); }},
      q, el("button", {type: "submit", text: "Ara"}),
      secim("Filtre", [["", "Gerçek oyuncular"], ["online", "● Çevrimiçi"], ["active7", "Son 7 gün aktif"], ["new7", "Son 7 gün katılan"],
        ["banned", "Askıda"], ["bots", "Botlar"], ["deleted", "Silinen hesaplar"], ["all", "Hepsi"]], "status"),
      secim("Sırala", [["created", "En yeni üye"], ["seen", "Son görülme"], ["mmr", "Kupa"], ["coins", "Altın"], ["gems", "Elmas"],
        ["matches", "Maç sayısı"]], "sort"),
      el("button", {type: "button", class: "ghost", text: "CSV indir", onclick: async (ev) => {
        ev.target.disabled = true;
        try {
          let hepsi = [];
          for (let p = 1; p <= 20; p++) {
            const r = await api(sorgu(p, 500));
            hepsi = hepsi.concat(r.rows);
            if (hepsi.length >= r.total) break;
          }
          indir("oyuncular", hepsi);
          if (!hepsi.length) toast("İndirilecek oyuncu yok.");
        } catch (e) { toast(e.message, true); }
        ev.target.disabled = false;
      }}));
    yukle();
    return el("section", {}, form, govde);
  },
  async dashboard() {
    const [m, a, o] = await Promise.all([api(M + "/metrics?days=30"), api(M + "/analytics?days=30"), api(M + "/overview")]);
    const gelir = (a.monetization || []).map((x) => para(x.revenue_micros, x.currency)).join(" + ") || "satış yok";
    const bugun = a.daily.length ? a.daily[a.daily.length - 1] : {dau: 0, new_users: 0};
    return [
      el("div", {class: "cards"},
        kart("Bugün aktif (maç oynayan)", bugun.dau), kart("Bugün yeni oyuncu", bugun.new_users),
        kart("TAHMİNİ gelir (30 gün)", gelir, "Mağaza fiyatı; vergi ve komisyon dahil değil"),
        kart("GERÇEK gelir", "bağlı değil", "Kesin tutar Play Console / App Store Connect panelinde"),
        kart("Dolaşımdaki ücretli elmas", m.paid_gems_in_circulation, "Borç: " + m.paid_gems_debt),
        kart("Geçersiz reklam imzası", m.ssv_invalid_signatures),
        kart("Satış", o.config.iap_enabled ? "AÇIK" : "kapalı"), kart("Reklam", o.config.rewarded_ads_enabled ? "AÇIK" : "kapalı")),
      grafik("Günlük aktif oyuncu", a.daily.map((d) => [d.day, d.dau])),
      grafik("Günlük yeni oyuncu", a.daily.map((d) => [d.day, d.new_users])),
      el("h2", {text: "Elde tutma (kayıttan N gün sonra maç başlatan)"}),
      el("p", {class: "muted", text: "Uygulamayı açıp maç başlatmayan sayılmaz; öğretici ve bot maçı sayılır. Gün, veritabanının saat dilimine göredir. Oyuncu yolu sayfası Türkiye gününü kullanır ve ekip hesaplarını çıkarır; bu yüzden iki sayfa farklı oran gösterebilir."}),
      el("div", {class: "cards"}, a.retention.map((r) => kart("D" + r.day, yuzde(r.rate), r.returned + " / " + r.cohort + " oyuncu"))),
    ];
  },
  async funnel() {
    const [f, o, c, y] = await Promise.all([api(M + "/funnel?days=30"), api(M + "/first-session?days=30"), api(M + "/feature-counters?days=30"), api(M + "/onboarding-path?days=30")]);
    const sure = (sn) => sn == null ? "veri yok" : sn < 90 ? sn + " sn" : Math.round(sn / 60) + " dk";
    const pay = (x) => x.num + " / " + x.den;
    const donus = o.returns.flatMap((d) => [
      {olcu: "D" + d.day + ": uygulamayı yeniden açtı (izin verenler)", pay: d.open_num + " / " + d.open_den, oran: d.open_den ? yuzde(d.open_num / d.open_den) : "veri yok"},
      {olcu: "D" + d.day + ": maç bitirdi", pay: d.match_num + " / " + d.match_den, oran: d.match_den ? yuzde(d.match_num / d.match_den) : "veri yok"}]);
    const t = f.total || {registered: 0};
    const oran = (n, d) => d > 0 ? yuzde(n / d) : "veri yok";
    // Bağımsız hedefler: birbirinden çıkarılmaz (117)
    const hedefler = f.steps.filter((s) => s.key !== "registered").map((s) => ({hedef: s.label, oyuncu: (t[s.key] || 0) + " / " + t.registered, oran: oran(t[s.key] || 0, t.registered)}));
    const yolTablo = (ad) => basitTablo((y.paths[ad] || []).filter((s) => s.den != null).map((s) => ({adim: s.label, pay: s.num + " / " + s.den, oran: oran(s.num, s.den)})),
      [["adim", "Adım"], ["pay", "Geçen / önceki adımı geçen"], ["oran", "Geçiş"]]);
    const KAYNAK = {starter: "Başlangıç paketi (otomatik)", store: "Mağaza", daily_shop: "Günün teklifi", sbc: "Görev ödülü", unknown: "Bilinmiyor"};
    const RAKIP = {ranked_human: "Dereceli: gerçek oyuncu", ranked_bot: "Dereceli: bot", training: "Antrenman", friendly: "Dostluk", event: "Etkinlik (hazır kadro)"};
    const satir = (r) => ({...r,
      akademi: oran(r.academy_done, r.registered), mac: oran(r.first_match, r.registered),
      paket: oran(r.first_pack, r.registered), bes: oran(r.five_matches, r.registered),
      d1: oran(r.d1_returned, r.d1_cohort), d7: oran(r.d7_returned, r.d7_cohort)});
    const kolon = [["grup", "Grup"], ["registered", "Kayıt"], ["akademi", "Akademi"], ["mac", "İlk maç"], ["paket", "İstekle paket"], ["bes", "5 maç"], ["d1", "D1"], ["d7", "D7"]];
    return [el("p", {class: "muted", text: "Son " + f.days + " günde kayıt olan gerçek oyuncular (" + f.from + " sonrası). " + f.note}),
      el("div", {class: "cards"}, kart("Yeni oyuncu", t.registered), kart("D1 (öğretici dahil maç)", oran(t.d1_returned, t.d1_cohort), t.d1_returned + " / " + t.d1_cohort),
        kart("D7 (öğretici dahil maç)", oran(t.d7_returned, t.d7_cohort), t.d7_returned + " / " + t.d7_cohort)),
      el("h2", {text: "Bağımsız hedefler"}),
      el("p", {class: "muted", text: "Her satır kayıtlara göre ayrı ölçülür; satırlar birbirinin devamı değildir."}),
      basitTablo(hedefler, [["hedef", "Hedef"], ["oyuncu", "Ulaşan / kayıt"], ["oran", "Oran"]]),
      el("h2", {text: "Sıralı yol: akademiye başlayanlar"}), el("p", {class: "muted", text: y.from + " – " + y.to + ". " + y.note}), yolTablo("guided"),
      el("h2", {text: "Sıralı yol: akademiyi atlayanlar"}), yolTablo("skipped"),
      el("h2", {text: "İlk maçın rakibine göre"}),
      basitTablo(y.first_opponent.map((r) => ({tur: RAKIP[r.kind] || r.kind, oyuncu: r.players, bitirdi: r.finished, yenildi: r.lost, koptu: r.auto_left,
        ikinci: r.second_num + " / " + r.second_den + " (" + oran(r.second_num, r.second_den) + ")", d1: r.d1_num + " / " + r.d1_den + " (" + oran(r.d1_num, r.d1_den) + ")"})),
        [["tur", "İlk maç"], ["oyuncu", "Oyuncu"], ["bitirdi", "Terk etmeden bitirdi"], ["yenildi", "Yenildi"], ["koptu", "Hamle yapmadı"], ["ikinci", "10 dk'da ikinci maç"], ["d1", "Ertesi gün maç bitirdi"]]),
      el("h2", {text: "Paketlerin kaynağı"}),
      basitTablo((f.pack_sources || []).map((r) => ({kaynak: KAYNAK[r.source] || r.source, oyuncu: r.players, paket: r.packs})), [["kaynak", "Kaynak"], ["oyuncu", "Oyuncu"], ["paket", "Paket"]]),
      el("h2", {text: "İlk oturum ve geri dönüş"}),
      el("p", {class: "muted", text: o.from + " – " + o.to + " arasında kayıt olanlar, Türkiye saati. Süreler kayıttan başlar. Öğretici maçı sayılmaz; terk edilen maç bitirilmiş sayılmaz. Günü dolmamış oyuncu paydaya girmez."}),
      basitTablo([
        {olcu: "Kayıttan ilk hamleye (ortanca / yavaş dörtte bir)", pay: pay(o.first_action), oran: sure(o.first_action.median_seconds) + " / " + sure(o.first_action.p75_seconds)},
        {olcu: "İlk 24 saatte maç bitirdi", pay: pay(o.match_24h), oran: oran(o.match_24h.num, o.match_24h.den)},
        {olcu: "— ilk maçı dereceli / antrenman / dostluk", pay: o.match_24h.ranked + " / " + o.match_24h.training + " / " + o.match_24h.friendly, oran: ""},
        {olcu: "İlk maçtan sonraki 10 dakikada ikinci maç", pay: pay(o.second_match_10m), oran: oran(o.second_match_10m.num, o.second_match_10m.den)},
        ...donus], [["olcu", "Ölçü"], ["pay", "Pay / payda"], ["oran", "Sonuç"]]),
      el("h2", {text: "Bu oyuncuların maçları nasıl bitti"}),
      basitTablo(o.endings, [["mode", "Mod"], ["total", "Maç"], ["played", "Sonuna kadar"], ["opponent_left", "Rakip bıraktı"], ["surrendered", "Teslim oldu"], ["auto_left", "Hamle yapmadı"]]),
      el("h2", {text: "Platforma göre"}), basitTablo((f.by_platform || []).map(satir), kolon),
      el("h2", {text: "Ülkeye göre (ilk 20)"}), basitTablo((f.by_country || []).map(satir), kolon),
      el("h2", {text: "Akademiden ilk çıkış nedeni"}),
      basitTablo([["in_progress", "Henüz çıkmadı"], ["skipped", "Atladı"], ["bot_match", "Bot maçına geçti"], ["core_completed", "Kısa eğitimi bitirip ana sayfaya döndü"], ["completed", "Tamamını bitirdi"], ["unknown", "Bilinmiyor (eski kayıt)"]]
        .map(([k, ad]) => ({neden: ad, oyuncu: (f.academy || {})[k] || 0, oran: oran((f.academy || {})[k] || 0, (f.academy || {}).enrolled || 0)})),
        [["neden", "Neden"], ["oyuncu", "Oyuncu"], ["oran", "Akademi kaydı olanlara oranı"]]),
      el("p", {class: "muted", text: "Analitiğe izin veren " + ((f.academy || {}).consented || 0) + " oyuncudan: ara veren " + ((f.academy || {}).ever_paused || 0) + ", kısa eğitimi bitiren " + ((f.academy || {}).ever_core_completed || 0) + ", tamamını bitiren " + ((f.academy || {}).ever_completed || 0) + ", tekrar oynayan " + ((f.academy || {}).ever_replayed || 0) + "."}),
      el("h2", {text: "Akademiden çıkmayanlar hangi adımda"}),
      basitTablo(f.academy_stuck, [["step", "Adım"], ["players", "Oyuncu"]]),
      el("h2", {text: "Yeni özelliklerin kullanımı"}),
      el("p", {class: "muted", text: "Günlük toplamlar; oyuncu bilgisi tutulmaz. Oyuncu sayısı değil, olay sayısıdır."}),
      basitTablo(c.rows.map((r) => ({ozellik: SAYAC[r.feature] || r.feature, olay: SAYAC[r.feature + "." + r.event] || r.event, yedi: r.last7, toplam: r.total})),
        [["ozellik", "Özellik"], ["olay", "Olay"], ["yedi", "Son 7 gün"], ["toplam", "Son " + c.days + " gün"]])];
  },
  async ads() {
    const a = await api(M + "/analytics?days=30");
    const x = a.ads;
    return [await ayarlar(["rewarded_ads_enabled", "daily_reward_ads_enabled", "chest_speedup_ads_enabled", "post_match_ads_enabled", "energy_refill_ads_enabled", "interstitial_ads_enabled", "interstitial_interval_seconds", "daily_rewarded_ad_limit", "placements"]),
      el("div", {class: "cards"}, kart("İstek (30 gün)", x.requests), kart("Gösterim", x.shown), kart("Doğrulanan ödül", x.rewarded),
        kart("Doluluk (istemci)", yuzde(x.fill_rate_client), x.fill_rate_note), kart("eCPM", "veri yok", x.ecpm_note)),
      el("h2", {text: "Reklam oturumları"}),
      liste("ad_sessions", [["created_at", "Tarih"], ["username", "Oyuncu"], ["placement", "Yer"], ["status", "Durum"], ["reward", "Ödül"], ["reject_reason", "Ret"], ["client_platform", "Platform"]],
        {statuses: ["reserved", "verifying", "granted", "credit", "rejected", "cancelled"]})];
  },
  async catalog() { return urunler(""); },
  async gems() { return [await ayarlar(["iap_enabled", "gem_packs_enabled"]), urunler("GEM_PACK")]; },
  async starter() { return [await ayarlar(["iap_enabled", "starter_pack_enabled"]), urunler("STARTER_PACK")]; },
  async season() {
    return [await ayarlar(["iap_enabled", "premium_season_pass_enabled"]), el("h2", {text: "Ürün"}), urunler("SEASON_PASS"),
      el("h2", {text: "Sezonlar"}),
      liste("seasons", [["number", "No"], ["name", "Ad"], ["status", "Durum"], ["created_at", "Başlangıç"], ["ends_at", "Bitiş"], ["power_free", "Premium güçsüz"], ["players", "Oyuncu"], ["premium_players", "Premium"], ["frame_tier1", "1. kademe çerçevesi"]], {statuses: ["active", "closed"]})];
  },
  async cosmetics() {
    return [await ayarlar(["cosmetic_shop_enabled"]), await emojiAyarlari(), liste("offers",
      [["id", "Teklif"], ["name", "Ad"], ["cosmetic_slot", "Tür"], ["price_gems", "Elmas"], ["price_style", "Stil"], ["status", "Durum"], ["featured", "Öne çıkan"], ["satis", "Satış"]],
      {statuses: ["active", "paused", "draft", "retired"], actions: (r) => el("button", {class: "ghost", disabled: !can("operator"), text: "Düzenle", onclick: async () => {
        const g = await modal(r.id, [{name: "price_gems", label: "Elmas fiyatı", type: "number", value: r.price_gems, required: true},
          {name: "status", label: "Durum", options: ["active", "paused", "draft", "retired"], value: r.status},
          {name: "featured", label: "Öne çıkan", options: ["false", "true"], value: String(r.featured)},
          {name: "starts_at", label: "Kampanya başlangıcı (boş: değişmez; örn. 2027-01-31T18:00:00Z)"},
          {name: "ends_at", label: "Kampanya bitişi (boş: değişmez)"}], "Devam");
        if (!g) return;
        const patch = {price_gems: Number(g.price_gems), status: g.status, featured: g.featured === "true"};
        if (g.starts_at) patch.starts_at = g.starts_at;
        if (g.ends_at) patch.ends_at = g.ends_at;
        await act("Teklif: " + r.id, M + "/offers/" + encodeURIComponent(r.id), {patch});
      }})})];
  },
  async items() { return kozmetikUrunleri(); },
  async purchases() {
    return liste("purchases", SATIS_SUTUN, {statuses: ["pending", "granted", "acknowledged", "failed", "cancelled", "refunded", "revoked"]});
  },
  async errors() {
    return [el("h2", {text: "İadeler"}), liste("refunds", [["created_at", "Tarih"], ["username", "Oyuncu"], ["product_id", "Ürün"], ["platform", "Platform"], ["status", "Durum"], ["refunded_gems", "Geri alınan elmas"], ["paid_gems_debt", "Borç"], ["failure_reason", "Neden"]], {statuses: ["refunded", "revoked", "granted", "acknowledged"]}),
      el("h2", {text: "Hata kayıtları"}), liste("errors", [["created_at", "Tarih"], ["source", "Kaynak"], ["kind", "Tür"], ["ref", "Referans"], ["detail", "Ayrıntı"]], {statuses: ["purchase", "ssv", "economy", "store_job"]})];
  },
  async analytics() {
    const [a, m] = await Promise.all([api(M + "/analytics?days=90"), api(M + "/metrics?days=90")]);
    return [el("p", {class: "muted", text: a.definitions.active + ". " + a.definitions.revenue + "."}),
      el("h2", {text: "Gelir göstergeleri (tahmini, üretim satışı)"}),
      basitTablo(a.monetization, [["currency", "Para"], ["revenue_micros", "Gelir", (r) => para(r.revenue_micros, r.currency)], ["payers", "Ödeyen"], ["arpdau_micros", "ARPDAU", (r) => para(r.arpdau_micros, r.currency)], ["arppu_micros", "ARPPU", (r) => para(r.arppu_micros, r.currency)], ["conversion", "Dönüşüm", (r) => yuzde(r.conversion)]]),
      el("p", {class: "muted", text: "Fiyatı bilinmeyen satış: " + a.purchases_without_price + " · test/sandbox satışı: " + m.sandbox_purchases}),
      el("h2", {text: "Ücretli ve ücretsiz oyuncular"}),
      basitTablo(a.segments, [["segment", "Grup"], ["players", "Oyuncu"], ["matches", "Dereceli maç"], ["win_rate", "Galibiyet", (r) => yuzde(r.win_rate)], ["avg_mmr", "Ort. puan"], ["avg_cards", "Ort. kart"]]),
      el("p", {class: "warn", text: a.segment_note}),
      el("h2", {text: "Kozmetik satışları"}), basitTablo(m.cosmetics, [["offer", "Teklif"], ["sold", "Adet"], ["free_gems", "Ücretsiz elmas"], ["paid_gems", "Ücretli elmas"]]),
      el("h2", {text: "Mağaza satışları"}), basitTablo(m.purchases, [["product", "Ürün"], ["granted", "Verilen"], ["pending", "Bekleyen"], ["failed", "Başarısız"], ["refunded", "İade"], ["estimated_revenue_micros", "Tahmini", (r) => para(r.estimated_revenue_micros, r.currency)]])];
  },
  async experiments() {
    const o = await api(M + "/overview");
    const rapor = el("div", {});
    async function goster(key) {
      rapor.replaceChildren(el("p", {class: "state", text: "Yükleniyor…"}));
      try {
        const r = await api(M + "/experiments/" + encodeURIComponent(key));
        rapor.replaceChildren(el("h2", {text: "Rapor: " + key}),
          basitTablo(r.variants, [["variant", "Grup"], ["players", "Oyuncu"], ["d1_rate", "D1 (maç)", (x) => yuzde(x.d1_rate)], ["d7_rate", "D7 (maç)", (x) => yuzde(x.d7_rate)], ["ad_rewards_per_player", "Reklam/oyuncu"], ["payers", "Ödeyen"], ["revenue_per_player_micros", "Tahmini gelir/oyuncu (mikro)"]]),
          basitTablo(r.verdicts || [], [["variant", "Grup"], ["verdict", "Karar"]]),
          el("p", {class: "muted", text: (r.note || "") + " En küçük kohort: " + r.min_cohort}));
      } catch (e) { rapor.replaceChildren(el("div", {class: "error-box", text: e.message})); }
    }
    return [el("div", {class: "row"}, el("button", {disabled: !can("operator"), text: "Yeni deney", onclick: async () => {
        const g = await modal("Yeni deney", [{name: "key", label: "Anahtar (küçük harf)", required: true}, {name: "description", label: "Açıklama"},
          {name: "variants", label: "Gruplar (JSON, ağırlık toplamı 100)", area: true, required: true,
           value: '[{"name":"control","weight":34},{"name":"iki","weight":33,"params":{"daily_rewarded_ad_limit":2}},{"name":"uc","weight":33,"params":{"daily_rewarded_ad_limit":3}}]'}], "Devam");
        if (!g) return;
        let v;
        try { v = JSON.parse(g.variants); } catch (_) { await modal("Geçersiz", [{note: "Gruplar JSON olarak okunamadı."}], "Tamam"); return; }
        await act("Deney oluştur", M + "/experiments", {key: g.key, description: g.description, variants: v});
      }})),
      basitTablo(o.experiments, [["key", "Anahtar"], ["status", "Durum"], ["description", "Açıklama"], ["variants", "Gruplar"],
        ["_a", "İşlem", (r) => el("div", {class: "row"}, el("button", {class: "ghost", text: "Rapor", onclick: () => goster(r.key)}),
          r.status === "draft" ? el("button", {disabled: !can("operator"), text: "Başlat", onclick: () => act("Başlat: " + r.key, M + "/experiments/" + r.key, {status: "running"})}) : null,
          r.status === "running" ? el("button", {class: "danger", disabled: !can("operator"), text: "Durdur", onclick: () => act("Durdur: " + r.key, M + "/experiments/" + r.key, {status: "stopped"})}) : null)]]),
      rapor];
  },
  async segments() {
    return liste("segments", [["username", "Oyuncu"], ["segment", "Segment"], ["created_at", "Kayıt"], ["son_mac", "Son maç"], ["mmr", "Puan"], ["wins", "G"], ["losses", "M"], ["gems", "Elmas"], ["paid_gems", "Ücretli"], ["style_points", "Stil"], ["satin_alim", "Satın alma"], ["reklam_odulu", "Reklam"]],
      {statuses: ["payer", "ad_viewer", "new", "free", "inactive"]});
  },
  async roles() {
    return [el("p", {class: "muted", text: "Yeni yönetici hesabı yalnız sunucuda komutla oluşturulur (bin/admin_setup.dart). Buradan rol değiştirilir, geri alınır, kilit açılır."}),
      liste("admins", [["login", "Giriş adı"], ["username", "Oyuncu"], ["role", "Rol"], ["locked_until", "Kilit"], ["last_login", "Son giriş"]],
        {statuses: ["viewer", "operator", "owner"], actions: (r) => el("div", {class: "row"},
          el("button", {class: "ghost", text: "Rol", onclick: async () => {
            const g = await modal(r.login, [{name: "role", label: "Yeni rol", options: ["viewer", "operator", "owner", "geri al"], value: r.role}], "Devam");
            if (g) await act("Rol: " + r.login, M + "/roles", {login: r.login, role: g.role === "geri al" ? null : g.role});
          }}),
          r.locked_until ? el("button", {class: "ghost", text: "Kilidi aç", onclick: () => act("Kilit aç: " + r.login, M + "/unlock", {login: r.login})}) : null)})];
  },
  async reports() {
    const islem = (r, a, ad, opts) => el("button", {class: "ghost", disabled: !can("operator") || r.status !== "open", text: ad,
      onclick: () => act(ad + ": " + r.current_username, M + "/reports/" + r.id, {action: a}, opts)});
    return [el("p", {class: "muted", text: "088: oyuncuların gönderdiği bildirimler. Açık bildirimleri 24 saat içinde incele. Yeniden adlandır: adı oyuncu_xxxx yapar; Askıya al: hesap giriş yapamaz ve maç arayamaz. Aynı oyuncunun diğer açık bildirimleri de kapanır."}),
      liste("reports", [["created_at", "Tarih"], ["status", "Durum"], ["reason", "Neden"], ["reported_username", "Bildirilen ad"], ["current_username", "Şimdiki ad"], ["is_banned", "Askıda"], ["open_reports", "Açık"], ["reporter", "Bildiren"], ["details", "Açıklama"], ["resolution", "Sonuç"]],
        {status: "open", statuses: ["open", "resolved", "dismissed", "offensive_username", "harassment", "cheating", "other"], actions: (r) => el("div", {class: "row"},
          islem(r, "dismiss", "Yok say"), islem(r, "resolve", "Çözüldü"), islem(r, "rename", "Yeniden adlandır", {danger: true}),
          islem(r, "ban", "Askıya al", {danger: true}))})];
  },
  async audit() {
    return liste("audit", [["created_at", "Tarih"], ["actor", "Kim"], ["action", "İşlem"], ["to_version", "Sürüm"], ["patch", "Değişiklik"], ["reason", "Gerekçe"]],
      {statuses: ["config_change", "product_status", "cosmetic_offer", "experiment_create", "experiment_status", "admin_role", "admin_unlock", "admin_credential", "player_grant", "player_ban", "player_unban", "player_rename", "player_report_dismiss", "player_report_resolve", "player_report_rename", "player_report_ban"]});
  },
  async settings() {
    const o = await api(M + "/overview");
    return el("div", {class: "card"}, el("h2", {text: "Sürüm " + o.config_version}), Object.keys(o.config).sort().map((k) => ayarSatiri(o.config, k)));
  },
  async kill() {
    const o = await api(M + "/overview");
    const c = o.config;
    return el("div", {class: "card"},
      el("p", {}, "Durum: monetizasyon ", el("b", {class: c.monetization_enabled ? "bad" : "ok", text: c.monetization_enabled ? "AÇIK" : "kapalı"})),
      el("p", {text: "Acil kapatma bütün yeni reklam oturumlarını ve satın almaları durdurur. Doğrulanmış ödüller ve ödemeler kaybolmaz."}),
      el("button", {class: "danger", disabled: !can("operator"), text: "HEPSİNİ KAPAT",
        onclick: () => act("Acil kapatma", M + "/kill-switch", {}, {danger: true})}));
  },
};

(async function basla() {
  try { const t = localStorage.getItem("fca-tema"); if (t) document.documentElement.dataset.theme = t; } catch (_) {}
  try {
    const r = await api("/auth/csrf");
    csrf = r.csrf; role = r.role; login = r.login; shell();
  } catch (e) { showLogin(e.status === 503 ? e.message : ""); }
})();
''';
