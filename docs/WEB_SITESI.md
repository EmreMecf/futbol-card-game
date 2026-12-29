# Web sitesi ve web oyunu

| Adres | Ne | Kim görür | Kaynak |
|---|---|---|---|
| `futbolcardarena.com`, `www.` | Tanıtım sayfası (fragman + animasyonlar) + yasal sayfalar | herkes | `site/` (derleme yok) |
| `oyna.futbolcardarena.com` | Flutter web oyunu (üretim sunucusuna bağlı) | **yalnız izinli e-postalar** (Cloudflare Access) | `.github/workflows/web-oyna.yml` |
| `api.futbolcardarena.com` | üretim sunucusu (Render) | herkes | `render.yaml` |

Yasal sayfalar (`/gizlilik`, `/privacy`, `/kosullar`, `/hesap-silme`, `/destek`)
mağaza başvurusunda kullanılır; vitrin dönemi boyunca da açık kalmalıdır.

## 1. Site (Cloudflare Worker, Git bağlantısı)

Cloudflare Worker `futbol-card-game` (Workers Builds, Git bağlantısı). Ayarlar
depodaki `wrangler.jsonc` dosyasında: kaynak `site/`, olmayan adres → `404.html`.
`/video/*` istekleri `cloudflare/site/worker.js` üzerinden geçer: statik dosya
sunucusu byte aralığı (Range) isteğini desteklemediği için Worker istenen parçayı
206 ile döndürür. iPhone/iPad Safari bunu olmadan videoyu oynatmaz. `/d/KOD`
(arkadaş davet bağlantısı, 091) da Worker'dan geçer ve her kod için `davet.html`
sunulur. Diğer bütün adresler Worker'a uğramadan doğrudan statik dosyadır.
İlk kurulum: Workers & Pages → Create → Connect to Git →
`futbol-card-game`:

* Worker adı: `futbol-card-game` (`wrangler.jsonc` içindeki `name` ile aynı)
* Production branch: `main`
* Build command: boş, Deploy command: `npx wrangler deploy`

Yayından sonra Worker → Domains → `futbolcardarena.com` ve
`www.futbolcardarena.com`. Her `main` push'unda site kendiliğinden güncellenir.

## 2. Web oyunu (yalnız sen görürsün)

Sıra önemli: önce kilit (Access), sonra yükleme.

1. **Kilit**: Cloudflare → Zero Trust (ilk girişte ücretsiz plan, 50 kullanıcıya
   kadar) → Access → Applications → Add → Self-hosted:
   * Application domain: `oyna.futbolcardarena.com` ve ikinci satır
     `futbol-card-oyna.pages.dev`
   * Policy: Action **Allow**, Include → **Emails** → kendi e-postaların
   * Giriş yöntemi: One-time PIN (e-postana kod gelir)
2. **API anahtarı**: Cloudflare → My Profile → API Tokens → Create Token →
   Custom: izin yalnız *Account → Cloudflare Pages → Edit*. Anahtarı GitHub →
   Settings → Secrets → Actions → `CLOUDFLARE_API_TOKEN` olarak kaydet; hesap
   kimliğini (Workers & Pages sağ sütunu) `CLOUDFLARE_ACCOUNT_ID` olarak kaydet.
   Anahtarı sohbete yazma.
3. **Yükleme**: GitHub → Actions → "Web oyunu yayini" → Run workflow.
4. **Adres**: Workers & Pages → `futbol-card-oyna` → Custom domains →
   `oyna.futbolcardarena.com`.

Web'de satın alma ve reklam yoktur; Google/Apple girişi kimlik verilmediği için
görünmez, e-posta ve şifreyle girilir. Üretim sunucusunun `CORS_ORIGIN`
listesinde `https://oyna.futbolcardarena.com` zaten var.

`futbol-card-oyna.pages.dev` Access dışında kalır; `cloudflare/oyna/functions/_middleware.js`
bu adresi `oyna.futbolcardarena.com` adresine yönlendirir.

Herkese açmak için Access uygulamasını silmek yeterli. Sitedeki **Oyna** düğmesi
bu adrese gider; kilit açılana kadar ziyaretçi Cloudflare'in e-posta ekranını görür.

## 3. Sitede giriş ve ortak oturum

`/hesap` sayfasında e-posta ve şifreyle giriş ve kayıt yapılır, hesap özeti görünür.
Giriş yapan oyuncu **Oyna**'ya basınca oyun aynı hesapla açılır.

* Oturum, API adresindeki HttpOnly `fca_web` çerezindedir (`Path=/api/auth/web`,
  `SameSite=Strict`). Sayfa betikleri okuyamaz, adres çubuğunda jeton taşınmaz.
* Uçlar: `server/lib/routes/web_session_routes.dart` (`start`, `me`, `session`,
  `logout`, `providers`). Her istek `CORS_ORIGIN` listesinde yazılı bir köken ister; `*` yetmez.
* Oyun açılışta `session` ucuna sorar (`lib/core/auth/web_session.dart`): sitede hangi
  hesap açıksa ona geçer, sitede çıkış yapıldıysa oyundaki oturumu da kapatır.
* Tarayıcıda yalnız kullanıcı adı saklanır (`fca_ad`, üst menü için).
* `/hesap` sayfasında reklam yoktur; dış betik yalnız Google ve Apple giriş
  düğmeleridir ve oturum kapalıyken yüklenir (`site/_headers`).
* Google düğmesi, web istemcisi Render'daki `GOOGLE_CLIENT_IDS` içindeyse; Apple
  düğmesi `com.futbolcard.futbolCard.web` `APPLE_CLIENT_IDS` içindeyse görünür
  (`/auth/web/providers`). Panel ayarları: `docs/GOOGLE_APPLE_GIRIS_KURULUMU.md`.
* Oyunun kendi giriş ekranında web'de bu düğmeler yoktur; siteden girilir.

Yayın sırası: Render sunucusu → "Web oyunu yayini" → Access kilidini kaldırma.
Sunucu eskiyken sayfa "Giriş şu an kullanılamıyor" der, oyun eskisi gibi açılır.

## Yerelde bakmak

```
dart run tool/serve_site.dart 5592
```

Girişi denemek için siteyi `http://localhost:5592` adresinden aç, sunucuyu 8080'de
`DEPLOY_STAGE=local CORS_ORIGIN=http://localhost:5592,http://localhost:5593` ile
başlat, oyunu 5593'te sun.
