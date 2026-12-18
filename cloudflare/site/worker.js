// futbolcardarena.com — yalnız /video/* ve /d/* isteklerinde çalışır (wrangler.jsonc:
// run_worker_first). Diğer tüm adresler Worker'a hiç uğramadan doğrudan statik
// dosyalardan (site/) sunulur.
//
// /d/KOD : arkadaş davet bağlantısı (091). Ara sayfa olmasın diye cihaza göre:
//   * Android        : doğrudan Google Play (kod "referrer" ile kuruluma taşınır;
//                      uygulama ilk açılışta okuyup kendisi girer)
//   * iPhone / iPad  : tek düğmeli indirme ekranı (davet.html). Apple kurulum
//                      öncesi bilgiyi uygulamaya taşımaz; düğme davet adresini
//                      panoya kopyalayıp App Store'u açar, uygulama panodan okur.
//   * Bilgisayar ve bağlantı önizleme botları (WhatsApp, Telegram...) : davet.html
//
// /video/* — Neden: Cloudflare'in statik dosya sunucusu "Range" (byte aralığı) isteğini
// desteklemiyor, her zaman 200 ile dosyanın tamamını döndürüyor. iPhone/iPad
// Safari video oynatmak için 206 (kısmi içerik) yanıtı bekler; alamazsa videoyu
// oynatmaz. Bu Worker dosyayı statik sunucudan alır ve istenen aralığı keser.

const ONBELLEK = "public, max-age=86400";
const PLAY_URL = "https://play.google.com/store/apps/details?id=com.futbolcard.futbol_card";
const KOD = /^[A-HJKMNP-Z2-9]{8}$/;
// Bağlantı önizlemesi çeken botlar sayfanın başlık/görselini okusun diye yönlendirilmez
const BOT = /bot|crawler|spider|facebookexternalhit|WhatsApp|TelegramBot|Slackbot|Discordbot|Twitterbot|LinkedInBot|SkypeUriPreview|vkShare|Pinterest|Embedly|preview/i;

function davetYonu(userAgent) {
  const ua = userAgent || "";
  if (BOT.test(ua)) return "sayfa";
  if (/Android/i.test(ua)) return "play";
  return "sayfa";
}

function playAdresi(kod) {
  const referrer = "utm_source=davet&utm_medium=arkadas" + (kod ? "&utm_content=" + kod : "");
  return PLAY_URL + "&referrer=" + encodeURIComponent(referrer);
}

async function davet(request, env) {
  const parca = new URL(request.url).pathname.split("/").filter(Boolean);
  const kod = parca.length === 2 ? parca[1].toUpperCase() : "";
  if (davetYonu(request.headers.get("User-Agent")) === "play") {
    return new Response(null, {
      status: 302,
      headers: { Location: playAdresi(KOD.test(kod) ? kod : ""), "Cache-Control": "no-store", Vary: "User-Agent" },
    });
  }
  const sayfa = await env.ASSETS.fetch(new Request(new URL("/davet", request.url), { method: request.method }));
  const basliklar = new Headers(sayfa.headers);
  // Aynı adres cihaza göre farklı cevap verir: ara önbellek karıştırmasın
  basliklar.set("Cache-Control", "no-store");
  basliklar.set("Vary", "User-Agent");
  return new Response(sayfa.body, { status: sayfa.status, headers: basliklar });
}

export default {
  async fetch(request, env) {
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("Method Not Allowed", { status: 405, headers: { Allow: "GET, HEAD" } });
    }

    if (new URL(request.url).pathname.startsWith("/d/")) {
      return davet(request, env);
    }

    // Statik sunucuya aralıksız istek: dosyanın tamamı
    const asil = await env.ASSETS.fetch(new Request(request.url, { method: "GET" }));
    if (asil.status !== 200) return asil;

    const basliklar = new Headers(asil.headers);
    basliklar.set("Accept-Ranges", "bytes");
    basliklar.set("Cache-Control", ONBELLEK);

    const aralik = request.headers.get("Range");
    // Aralık yoksa ya da anlaşılmıyorsa (ör. çoklu aralık) dosyanın tamamı gönderilir
    if (!aralik || !/^bytes=(\d*)-(\d*)$/.test(aralik.trim())) {
      return new Response(request.method === "HEAD" ? null : asil.body, { status: 200, headers: basliklar });
    }

    const veri = await asil.arrayBuffer();
    const boyut = veri.byteLength;
    // Yalnız tek aralık desteklenir: "bytes=a-b", "bytes=a-", "bytes=-n"
    const m = /^bytes=(\d*)-(\d*)$/.exec(aralik.trim());
    let bas, son;
    if (m && (m[1] !== "" || m[2] !== "")) {
      if (m[1] === "") {
        const n = Number(m[2]);
        bas = Math.max(0, boyut - n);
        son = boyut - 1;
      } else {
        bas = Number(m[1]);
        son = m[2] === "" ? boyut - 1 : Math.min(Number(m[2]), boyut - 1);
      }
    }
    if (bas === undefined || !(bas <= son) || bas >= boyut) {
      basliklar.set("Content-Range", `bytes */${boyut}`);
      basliklar.delete("Content-Length");
      return new Response(null, { status: 416, headers: basliklar });
    }

    basliklar.set("Content-Range", `bytes ${bas}-${son}/${boyut}`);
    basliklar.set("Content-Length", String(son - bas + 1));
    return new Response(request.method === "HEAD" ? null : veri.slice(bas, son + 1), { status: 206, headers: basliklar });
  },
};
