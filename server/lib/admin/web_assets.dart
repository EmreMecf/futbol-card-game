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
:root{--bg:#f4f5fb;--panel:#fff;--text:#161a2b;--muted:#5d6480;--line:#dde0ee;--accent:#5533cc;--accent-text:#fff;
--ok:#12794a;--bad:#b3261e;--warn:#8a5a00;--chip:#eceaf9}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){--bg:#0f1020;--panel:#181a2e;--text:#eef0ff;
--muted:#a3a9c9;--line:#2c3050;--accent:#8f74ff;--accent-text:#10091f;--ok:#4fd48e;--bad:#ff8a80;--warn:#ffcc66;--chip:#262945}}
:root[data-theme="dark"]{--bg:#0f1020;--panel:#181a2e;--text:#eef0ff;--muted:#a3a9c9;--line:#2c3050;--accent:#8f74ff;
--accent-text:#10091f;--ok:#4fd48e;--bad:#ff8a80;--warn:#ffcc66;--chip:#262945}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);font:14px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
button,input,select,textarea{font:inherit;color:inherit}
button{background:var(--accent);color:var(--accent-text);border:0;border-radius:8px;padding:8px 14px;cursor:pointer;font-weight:600}
button.ghost{background:transparent;color:var(--text);border:1px solid var(--line)}
button.danger{background:var(--bad);color:#fff}
button:disabled{opacity:.5;cursor:default}
:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
input,select,textarea{background:var(--panel);border:1px solid var(--line);border-radius:8px;padding:8px;max-width:100%}
.layout{display:flex;min-height:100vh}
nav{width:230px;background:var(--panel);border-right:1px solid var(--line);padding:12px;flex-shrink:0}
nav a{display:block;padding:8px 10px;border-radius:8px;color:var(--text);text-decoration:none}
nav a[aria-current="page"]{background:var(--chip);font-weight:700}
nav a.kill{color:var(--bad);font-weight:700}
main{flex:1;min-width:0;padding:16px}
header{display:flex;gap:8px;align-items:center;justify-content:space-between;flex-wrap:wrap;margin-bottom:12px}
h1{font-size:20px;margin:0}h2{font-size:16px;margin:18px 0 8px}
.menu-btn{display:none}
.cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:10px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:12px;padding:12px}
.card b{display:block;font-size:22px;overflow-wrap:anywhere}
.muted{color:var(--muted)}.ok{color:var(--ok)}.bad{color:var(--bad)}.warn{color:var(--warn)}
.chip{display:inline-block;background:var(--chip);border-radius:999px;padding:2px 8px;font-size:12px;font-weight:700}
.filters{display:flex;gap:8px;flex-wrap:wrap;margin:8px 0}
.thumb{object-fit:contain;display:block;background:#1b0f45;border-radius:8px}
.table-wrap{overflow-x:auto;background:var(--panel);border:1px solid var(--line);border-radius:12px}
table{border-collapse:collapse;width:100%}
th,td{text-align:left;padding:8px 10px;border-bottom:1px solid var(--line);vertical-align:top;white-space:nowrap}
td.wrap{white-space:normal;max-width:340px;overflow-wrap:anywhere}
.pager{display:flex;gap:8px;align-items:center;justify-content:flex-end;padding:8px}
.state{padding:24px;text-align:center;color:var(--muted)}
.error-box{border:1px solid var(--bad);color:var(--bad);border-radius:10px;padding:12px;margin:8px 0}
.login{max-width:360px;margin:10vh auto;background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:22px;display:grid;gap:10px}
.modal-bg{position:fixed;inset:0;background:rgba(5,5,20,.6);display:flex;align-items:center;justify-content:center;padding:16px;z-index:10}
.modal{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:18px;width:100%;max-width:460px;display:grid;gap:10px;max-height:90vh;overflow:auto}
.row{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
.row.end{justify-content:flex-end}
label{display:grid;gap:4px;font-weight:600}
svg{width:100%;height:auto;display:block}
.bar{fill:var(--accent)}.axis{fill:var(--muted);font-size:10px}
.setting{display:flex;justify-content:space-between;gap:10px;align-items:center;padding:8px 0;border-bottom:1px solid var(--line);flex-wrap:wrap}
@media (max-width:800px){
nav{position:fixed;inset:0 auto 0 0;z-index:5;transform:translateX(-100%);transition:transform .2s;overflow:auto}
nav.open{transform:none}.menu-btn{display:inline-block}main{padding:12px}}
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
  fields.push({name: "reason", label: "Gerekçe (denetim kaydına yazılır)", required: true});
  const v = await modal(title, fields, "Uygula", opts.danger || opts.money);
  if (!v) return false;
  const payload = Object.assign({}, body, v);
  for (let deneme = 0; deneme < 2; deneme++) {
    try {
      await api(path, {method: "POST", body: payload});
      await render();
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
  document.getElementById("app").replaceChildren(el("form", {class: "login", onsubmit: async (ev) => {
    ev.preventDefault(); btn.disabled = true; hata.textContent = "";
    try {
      const r = await api("/auth/login", {method: "POST", body: {login: u.value, password: p.value, code: c.value}});
      csrf = r.csrf; role = r.role; login = r.login; shell();
    } catch (e) { hata.textContent = e.message; btn.disabled = false; p.value = ""; c.value = ""; }
  }}, el("h1", {text: "Yönetim girişi"}),
    el("label", {}, "Kullanıcı adı", u), el("label", {}, "Parola", p), el("label", {}, "Doğrulama kodu", c), hata, btn));
}

/* ---------- Kabuk ---------- */
const PAGES = [
  ["dashboard", "Dashboard"], ["ads", "Reklam yönetimi"], ["catalog", "Ürün kataloğu"], ["gems", "Elmas paketleri"],
  ["cosmetics", "Kozmetik yönetimi"], ["items", "Kozmetik ürünleri"], ["starter", "Başlangıç paketleri"], ["season", "Premium sezon"],
  ["purchases", "Satın alma geçmişi"], ["errors", "İade ve hata kayıtları"], ["analytics", "Ekonomi analitiği"],
  ["experiments", "A/B deneyleri"], ["segments", "Kullanıcı segmentleri"], ["reports", "Oyuncu bildirimleri"],
  ["roles", "Yönetici rolleri", "owner"],
  ["audit", "Denetim kayıtları"], ["settings", "Sistem ayarları"], ["kill", "Acil kapatma"],
];

function shell() {
  const nav = el("nav", {"aria-label": "Sayfalar"},
    PAGES.filter((p) => !p[2] || can(p[2])).map(([id, ad]) => el("a", {href: "#" + id, "data-page": id,
      class: id === "kill" ? "kill" : "", onclick: () => nav.classList.remove("open"), text: ad})));
  const main = el("main", {},
    el("header", {},
      el("div", {class: "row"},
        el("button", {class: "ghost menu-btn", type: "button", "aria-label": "Menü", onclick: () => nav.classList.toggle("open"), text: "☰"}),
        el("h1", {id: "title"})),
      el("div", {class: "row"},
        el("span", {class: "chip", text: (login || "") + " · " + role}),
        el("button", {class: "ghost", type: "button", onclick: tema, text: "Tema"}),
        el("button", {class: "ghost", type: "button", onclick: cikis, text: "Çıkış"}))),
    el("div", {id: "content"}));
  document.getElementById("app").replaceChildren(el("div", {class: "layout"}, nav, main));
  current = location.hash.slice(1) || "dashboard";
  render();
}
function tema() {
  const kok = document.documentElement;
  const koyu = kok.dataset.theme ? kok.dataset.theme === "dark" : matchMedia("(prefers-color-scheme: dark)").matches;
  kok.dataset.theme = koyu ? "light" : "dark";
  try { localStorage.setItem("fca-tema", kok.dataset.theme); } catch (_) {}
}
async function cikis() { try { await api("/auth/logout", {method: "POST", body: {}}); } catch (_) {} showLogin("Çıkış yapıldı."); }

async function render() {
  if (!role) return;
  const sayfa = PAGES.find((p) => p[0] === current && (!p[2] || can(p[2]))) || PAGES[0];
  current = sayfa[0];
  document.getElementById("title").textContent = sayfa[1];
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
addEventListener("hashchange", () => { current = location.hash.slice(1) || "dashboard"; render(); });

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
      el("h2", {text: "Elde tutma"}),
      el("div", {class: "cards"}, a.retention.map((r) => kart("D" + r.day, yuzde(r.rate), r.returned + " / " + r.cohort + " oyuncu"))),
    ];
  },
  async ads() {
    const a = await api(M + "/analytics?days=30");
    const x = a.ads;
    return [await ayarlar(["rewarded_ads_enabled", "daily_reward_ads_enabled", "chest_speedup_ads_enabled", "post_match_ads_enabled", "daily_rewarded_ad_limit", "placements"]),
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
          basitTablo(r.variants, [["variant", "Grup"], ["players", "Oyuncu"], ["d1_rate", "D1", (x) => yuzde(x.d1_rate)], ["d7_rate", "D7", (x) => yuzde(x.d7_rate)], ["ad_rewards_per_player", "Reklam/oyuncu"], ["payers", "Ödeyen"], ["revenue_per_player_micros", "Tahmini gelir/oyuncu (mikro)"]]),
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
      {statuses: ["config_change", "product_status", "cosmetic_offer", "experiment_create", "experiment_status", "admin_role", "admin_unlock", "admin_credential", "player_report_dismiss", "player_report_resolve", "player_report_rename", "player_report_ban"]});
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
