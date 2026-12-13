// oyna.futbolcardarena.com Cloudflare Pages ara katmanı.
//
// futbol-card-oyna.pages.dev (ve önizleme adresleri) Cloudflare Access
// kilidinin dışında kalır. Bu adreslere gelen her istek, kilitli olan
// oyna.futbolcardarena.com adresine yönlendirilir.
const ANA_ADRES = "oyna.futbolcardarena.com";

export async function onRequest({ request, next }) {
  const url = new URL(request.url);
  if (url.hostname !== ANA_ADRES) {
    url.hostname = ANA_ADRES;
    url.protocol = "https:";
    url.port = "";
    return Response.redirect(url.toString(), 308);
  }
  return next();
}
