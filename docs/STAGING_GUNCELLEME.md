# Staging güncelleme rehberi (Render)

Yalnız **staging** içindir: servis `futbol-card-staging-api`, veritabanı
`futbol-card-staging-db` (`futbol_card_staging`). Üretim ortamına dokunulmaz,
yeni ücretli kaynak açılmaz.

29 Kasım 2026'da dışarıdan görülen durum: `/api/health` 200, veritabanı bağlı,
HTTP → HTTPS yönlendirmesi var; yeni uçlar (`/api/social`,
`/api/monetization/config`, `/account-delete`) **404**, yani sunucuda **eski
kod** çalışıyor. Yeni uygulama paketleri güncellemeden önce dağıtılmamalı.

## 0. Süre

Render ücretsiz PostgreSQL oluşturulduktan 30 gün sonra dolar, 14 gün ek süre
sonrasında silinir; **yedek almaz**
([kaynak](https://render.com/docs/free)). Eski notlarda bitiş tarihi
13 Aralık 2026 yazıyor; panelden doğrula. Test süresi bunu aşacaksa devam
yolunu (ücretli plan ya da yeni ücretsiz veritabanı) şimdiden karar ver.

## 1. Yedek (güncellemeden önce)

1. Panel → veritabanı → Access Control: **yalnız kendi IP adresini** ekle
   (`render.yaml` dışarıya kapalı tutar).
2. External bağlantı bilgisindeki sunucu adını kullan; parolayı komut sorar
   (komuta yazma):

   ```powershell
   & 'C:\Program Files\PostgreSQL\17\bin\pg_dump.exe' -h RENDER_EXTERNAL_HOST -U futbol_staging -d futbol_card_staging -Fc -W -f "$env:USERPROFILE\futbol-staging-yedek.dump"
   ```

3. Yedeğin okunduğunu doğrula:

   ```powershell
   & 'C:\Program Files\PostgreSQL\17\bin\pg_restore.exe' -l "$env:USERPROFILE\futbol-staging-yedek.dump" | Select-Object -First 20
   ```

Yedek kullanıcı verisi içerir: depoya koyma, paylaşma. İşin bitince IP iznini
kaldır.

## 2. Ortam değişkenleri (panel → servis → Environment)

| Değişken | Değer | Neden |
|---|---|---|
| `STAGING_DB_BOOTSTRAP` | `true` | migration'lar yalnız bununla uygulanır |
| `STAGING_ENABLE_V3_ONCE` | **sil / `false`** | `true` ise betik migration'ları **atlar** |
| `DEPLOY_STAGE` | `staging` | |
| `MONETIZATION_TEST_PROVIDERS` | tanımlama | uygulama gerçek mağaza akışını kullanır; test sağlayıcı gerekmez |
| `GOOGLE_CLIENT_IDS` | Web ve iOS istemci kimlikleri, virgülle | Google ile giriş |
| `APPLE_CLIENT_IDS` | `com.futbolcard.futbolCard` | Apple ile giriş |

`JWT_SECRET`, `DB_*` değerlerini değiştirme. Satın alma anahtarları
(`GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`, `APPLE_IAP_*`) eklenmez: satın alma kapalı.

## 3. Yayınla

1. GitHub Actions'ta **CI'nin tamamı yeşil** olan en son `main` commit'ini seç.
2. Panel → Manual Deploy → **Deploy a specific commit** → o SHA.
3. Günlükte sırayla `[STAGING INIT] Applying ...` satırları ve sonunda
   `Schema ready: N migrations verified` görünmeli. N, o commit'teki migration
   dosyası sayısıdır (`git ls-files 'database/migrations/*.sql'`; 075 ile 73).
   Son uygulanan `075_...` olmalı.
4. `ABORT` görürsen zorlamadan dur: uygulanmış bir migration değişmiş ya da
   geçmiş tablosu yoktur. Her migration tek işlemdedir; yarım kalmaz, önce
   uygulananlar kalıcıdır.

Eski commit'i yeniden yayınlamak **şemayı geri almaz** ve eski kodun yeni
şemayla çalıştığı denenmedi. Geri dönüş yolu 1. adımdaki yedektir.

055 öncesinden yükseltmede kullanıcı verisinin değişmediği
`scripts/gecmis-veri-kontrolu.sh` (SINIR=056 ve sonrası) ile geçici
veritabanında denetlenir; bu, canlı staging verisinde denenmiş demek değildir.

## 4. Doğrula

```powershell
$h='https://futbol-card-staging-api-lzq3.onrender.com'; foreach($p in '/api/health','/api/social/friends','/api/monetization/config','/api/emotes','/account-delete'){ try { $k=(Invoke-WebRequest "$h$p" -UseBasicParsing -TimeoutSec 90).StatusCode } catch { $k=$_.Exception.Response.StatusCode.value__ }; "$p $k" }
```

Beklenen: sağlık 200, `/account-delete` 200, diğer üçü 401 (jeton ister).
Hiçbiri 404 olmamalı.

## 5. Test özelliklerini aç (yalnız test hesaplarına)

Test hesapları uygulamadan kayıt olduktan sonra, 1. adımdaki geçici IP
izniyle (parolayı `psql` sorar):

```powershell
& 'C:\Program Files\PostgreSQL\17\bin\psql.exe' -h RENDER_EXTERNAL_HOST -U futbol_staging -d futbol_card_staging -W -v ON_ERROR_STOP=1 -v kullanicilar=ad1,ad2 -f scripts\staging-enable-beta.sql
```

Açılan: emoji, kozmetik mağazası, ödüllü **test** reklamı (yalnız listedeki
hesaplar). Kapalı kalan: her tür satın alma, premium sezon yolu, geçiş ve
banner reklamı. Oyuncu bakiyesi değişmez; test için elmas gerekirse yalnız test
hesaplarına, yönetim panelinden ve gerekçeyle ver.

Google'ın test reklam birimleri sunucu doğrulaması (SSV) göndermez: reklam
cihazda görünür ama ödül ancak kendi AdMob uygulamanda SSV adresi tanımlıysa
gelir.

## Ücretsiz plan davranışı

- Boşta kalan servis uyur; ilk istek 30–60 saniye sürebilir. Testten önce
  `/api/health` ile uyandır.
- Tek örnek çalışır; yayın ve yeniden başlatmada WebSocket'ler kopar, uygulama
  yeniden bağlanmalıdır.
