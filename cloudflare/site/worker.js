// futbolcardarena.com — yalnız /video/* ve /d/* isteklerinde çalışır (wrangler.jsonc:
// run_worker_first). Diğer tüm adresler Worker'a hiç uğramadan doğrudan statik
// dosyalardan (site/) sunulur.
//
// /d/KOD : arkadaş davet bağlantısı (091). Her kod için aynı sayfa (davet.html)
// sunulur; kodu sayfanın betiği adresten okur.
//
// /video/* — Neden: Cloudflare'in statik dosya sunucusu "Range" (byte aralığı) isteğini
// desteklemiyor, her zaman 200 ile dosyanın tamamını döndürüyor. iPhone/iPad
// Safari video oynatmak için 206 (kısmi içerik) yanıtı bekler; alamazsa videoyu
// oynatmaz. Bu Worker dosyayı statik sunucudan alır ve istenen aralığı keser.

const ONBELLEK = "public, max-age=86400";

export default {
  async fetch(request, env) {
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("Method Not Allowed", { status: 405, headers: { Allow: "GET, HEAD" } });
    }

    if (new URL(request.url).pathname.startsWith("/d/")) {
      return env.ASSETS.fetch(new Request(new URL("/davet", request.url), { method: request.method }));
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
