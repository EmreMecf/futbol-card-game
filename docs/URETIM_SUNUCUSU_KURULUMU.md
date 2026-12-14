# Üretim Sunucusu Kurulumu (Render)

Gerçek oyuncuların bağlanacağı sunucu. Staging (ücretsiz) ayrı kalır ve test
için kullanılır.

| | Staging | Üretim |
|---|---|---|
| API | `futbol-card-staging-api` | `futbol-card-api` → `api.futbolcardarena.com` |
| Veritabanı | `futbol-card-staging-db` (free, 30 günde biter) | `futbol-card-prod-db` (basic-256mb, 5 GB, 3 günlük geri dönüş) |
| Plan | ücretsiz | web starter 7 $ + Postgres 6 $ + disk ~1,5 $ |
| Docker | `Dockerfile.staging` | `Dockerfile.production` |
| Açılış betiği | `scripts/staging-db-bootstrap.sh` | `scripts/production-db-migrate.sh` |
| Test satın alma | açılabilir | **açılamaz** (betik, sunucu ve veritabanı üç ayrı kilit) |

## Üretim açılışta ne yapar

`scripts/production-db-migrate.sh`:

1. Yalnız `ENVIRONMENT=production`, `DEPLOY_STAGE=production`, test sağlayıcı
   kapalı ve veritabanı adı staging/test değilse devam eder.
2. Boş veritabanında kurulum yapar; tablosu olup geçmişi olmayan veritabanına
   dokunmaz.
3. Yeni migration'ları sırayla, her birini tek işlemde uygular
   (`schema_migrations` tablosu). Uygulanmış bir dosya değiştiyse ya da imaj
   veritabanından eskiyse **durur**, sunucu açılmaz.
4. Veritabanını `production` olarak damgalar (073, geri alınamaz). Staging
   damgalı bir veritabanına bağlanmayı reddeder.
5. Para ve reklam ayarlarına dokunmaz: migration varsayılanında **kapalı**
   kalırlar. Açmak ayrı onay ve yönetim paneli işidir.

Yerelde denendi (13.12.2026): boş veritabanı (80 migration), ikinci açılış
(0 yeni), değişmiş migration, imajda olmayan kayıt, staging damgası, yanlış
ortam, test sağlayıcı, tablolu ama geçmişsiz veritabanı. Docker imajı CI'da
(`staging_docker` işi) derlenir.

## Kurulum adımları

1. **Kod GitHub'da olmalı:** bu dosyalar `main`'e gönderilmeden Render
   üretim imajını derleyemez.
2. Render → **Blueprints** → depo → **Manual Sync**. Önizlemede iki yeni
   kaynak görünür: `futbol-card-prod-db` ve `futbol-card-api`. **Ücretli
   adım:** onayla.
3. Render boş bırakılan gizli değerleri sorar (`sync: false`). Şimdilik boş
   geçilebilir; ilgili özellik kapalı kalır:
   - `GOOGLE_CLIENT_IDS` / `APPLE_CLIENT_IDS`: Google / Apple ile giriş
   - `ADMIN_SECRET_KEY`: yönetim paneli (32 bayt, base64)
   - `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`, `GOOGLE_RTDN_*`: gerçek Play satın alma
   - `APPLE_IAP_*`: gerçek App Store satın alma
4. İlk yayın bitince günlükte şu satır görünmeli:
   `[PROD MIGRATE] Hazir: 79 migration dogrulandi, 79 yeni uygulandi.`
   (14.12.2026 ilk kurulumda görüldü.)
5. `futbol-card-api` → **Settings → Custom Domains** → `api.futbolcardarena.com`.
   Render'ın verdiği CNAME değerini Cloudflare → DNS'e ekle:
   - Type `CNAME`, Name `api`, Target `futbol-card-api-lzq3.onrender.com`
     (Render'ın gösterdiği değer), **Proxy: DNS only (gri bulut)**.
   - Render "Verified" ve sertifika "Issued" olunca:
     `https://api.futbolcardarena.com/api/health` → 200.
6. Uygulama paketini üretim adresiyle derle (`android-play.yml`
   `server = production`: https://api.futbolcardarena.com).

## Neden "DNS only"?

Render zaten kendi önünde Cloudflare kullanır. Cloudflare'in turuncu bulutu
açılırsa istemci adresi bir vekil daha arkaya düşer (`TRUST_PROXY_HOPS`
yanlış olur) ve WebSocket bağlantıları ek zaman aşımına takılabilir.

## İstemci IP adresi ve giriş sınırı

Render önünde iki vekil vardır (kendi Cloudflare katmanı + yük dengeleyici).
İstemcinin gerçek adresi `X-Forwarded-For` başlığının **sondan ikinci** değeridir;
baştaki değerleri istemci uydurabilir, en sondaki her istekte değişen bir
Cloudflare adresidir. Üretimde `TRUST_PROXY=true`,
`TRUST_PROXY_HOPS=2`. Yanlış değerde ya bütün oyuncular
tek adresten görünür ve giriş sınırı (dakikada 20) herkese ortak işler, ya da
her istek farklı adresten görünür ve sınır hiç işlemez.

14.12.2026 canlı doğrulama (`api.futbolcardarena.com`): HOPS=1 iken 22 hatalı
girişte sınır hiç devreye girmedi; HOPS=2 ile 21. istekte 429 geldi ve sahte
`X-Forwarded-For` başlıkları da 429 aldı. Ayrıca iki ağdan (Wi-Fi ve mobil veri)
denenebilir: biri sınıra takılınca diğeri giriş yapabilmeli.

## Yedek ve geri dönüş

Ücretli Postgres'te son **3 gün** içindeki herhangi bir ana dönülebilir
(Render → veritabanı → Recovery). Büyük değişiklikten önce ayrıca
**Export** ile yedek alıp bilgisayarına indir.

## Maliyet

Web 7 $ + Postgres 6 $ + 5 GB disk ~1,5 $ ≈ **14,5 $/ay**. Oyuncu artınca önce
veritabanı `basic-1gb` (19 $) planına yükseltilir.
