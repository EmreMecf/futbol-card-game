# Staging ve Yayın Hazırlığı (Konsol Adımları)

**Durum:** kod hazır; hesap, anahtar ya da insan onayı isteyen her adım
**BLOCKED**. Üretime deploy, gerçek reklam kimliği ve gerçek para yalnız açık
onayla. Bu belgedeki mağaza kuralları 29 Kasım 2026 öncesi resmi
belgelerden derlendi; yayından hemen önce yeniden kontrol edin.

## 1. Render (staging) — BLOCKED: deploy onayı

| Değişken | Staging | Not |
|---|---|---|
| `ENVIRONMENT` | `production` | mevcut |
| `DEPLOY_STAGE` | `staging` | **açıkça** yazılmalı; üretimde `production` |
| `MONETIZATION_TEST_PROVIDERS` | `true` (yalnız test sırasında) | üretimde tanımsız; tanımlıysa sunucu açılmaz |
| `ADMIN_SECRET_KEY` | `dart run bin/admin_setup.dart --anahtar` | yoksa panel kapalı |
| `TRUST_PROXY` | `true` | hız sınırı gerçek istemci IP'siyle |
| `GOOGLE_PLAY_PACKAGE_NAME` | `com.futbolcard.futbol_card` | |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | gizli | yoksa Android doğrulaması 503 |
| `GOOGLE_RTDN_AUDIENCE`, `GOOGLE_RTDN_SERVICE_ACCOUNT` | Pub/Sub | yoksa webhook 503 |
| `APPLE_BUNDLE_ID` | `com.futbolcard.futbolCard` | Xcode paket kimliğiyle aynı mı **kontrol edin** |
| `APPLE_IAP_KEY_ID`, `APPLE_IAP_ISSUER_ID`, `APPLE_IAP_PRIVATE_KEY` | gizli | yoksa iOS doğrulaması 503 |
| `ADMOB_SSV_KEYS_URL` | tanımsız | |

Adımlar: (1) CI yeşil, (2) Manual Deploy (açılışta 060–069 uygulanır),
(3) `GET /api/health`, (4) `select monetization_config() ->> 'monetization_enabled'`
= `false`, (5) `admin_setup.dart` ile ilk owner, (6) `/admin` giriş,
(7) panelden acil kapatma denemesi.

**Not:** 066'dan itibaren `DEPLOY_STAGE` boşsa test sağlayıcıları kapalıdır;
`MONETIZATION_TEST_PROVIDERS=true` ise ve aşama `staging` değilse sunucu açılmaz.

## 2. AdMob — BLOCKED: hesap

1. Uygulamaları ekle (Android + iOS); uygulama kimlikleri:
   `ADMOB_APP_ID_ANDROID` (derleme ortamı / `-PadmobAppId`), `ADMOB_APP_ID_IOS`
   (`ios/Flutter/Release.xcconfig`). Depoya gerçek kimlik yazma.
2. Ödüllü reklam birimleri; derlemede
   `--dart-define=ADMOB_REWARDED_ANDROID=... --dart-define=ADMOB_REWARDED_IOS=...`.
3. Her birimde **Sunucu tarafı doğrulama** adresi:
   `https://<sunucu>/api/ads/ssv`. "URL'yi doğrula" ile dene.
4. Privacy & messaging: GDPR (AEA/UK) mesajı ve gerekiyorsa ABD eyalet
   mesajları. IDFA istenecekse "IDFA açıklayıcı" mesajı.
5. Engellenen kategoriler: kumar, bahis, flört.
6. Ödeme bilgisi ve vergi formu (insan).

### app-ads.txt — BLOCKED: alan adı

Mağaza kayıtlarındaki **geliştirici web sitesinin kökünde**
`/app-ads.txt`:

```
google.com, pub-XXXXXXXXXXXXXXXX, DIRECT, f08c47fec0942fa0
```

`pub-` numarası AdMob hesabından. Alan adı yoksa önce site gerekir; AdMob
panelinde "doğrulandı" görülene kadar bekleyin.

## 3. Google Play Console — BLOCKED: hesap

1. Uygulama içi ürünler (tüketilebilir): `gems_starter_100`,
   `gems_popular_300`, `gems_large_700`, `season_pass_premium`; tek seferlik:
   `starter_pack_1`. Çoklu adet satışı **kapalı**.
2. Hizmet hesabı: Android Publisher API; Play Console'da "Finansal verileri
   görüntüle" ve "Siparişleri ve abonelikleri yönet".
3. Real-time developer notifications: Pub/Sub konusu; itme aboneliği
   `https://<sunucu>/api/webhooks/google-play`, kimlik doğrulama açık
   (hizmet hesabı + hedef kitle). "Test bildirimi gönder" → 204.
4. Lisans test kullanıcıları.
5. **Uygulama içeriği beyanları:** "Reklam içerir"; Data safety: reklam
   kimliği (AD_ID izni), uygulama etkileşimleri, tanılama, yaklaşık konum
   (AdMob SDK), satın alma geçmişi, e-posta, kullanıcı adı; üçüncü tarafla
   paylaşım (Google); aktarımda şifreleme; hesap silme yöntemi ve adresi.
6. **Hedef kitle:** 13+ (Families politikasına girmemek için). İçerik
   derecelendirme anketi: dijital satın alma; rastgele ürün (kart paketi oyun
   altınıyla — gerçek parayla rastgele ürün satılmıyor; altın/elmas ilişkisi
   ankette doğru beyan edilmeli).
7. Gizlilik politikası adresi (zorunlu).

## 4. App Store Connect — BLOCKED: hesap

1. Uygulama içi satın alımlar (aynı kimlikler; elmas ve premium yol
   tüketilebilir, başlangıç paketi tüketilemez). Tüketilemez ürün için
   "Satın alımları geri yükle" düğmesi mevcut.
2. App Store Server API anahtarı (.p8).
3. App Store Server Notifications **V2**, üretim ve sandbox adresi:
   `https://<sunucu>/api/webhooks/apple`. "Request a Test Notification".
4. Sandbox test kullanıcıları; Small Business Program.
5. App Privacy etiketleri: Identifiers, Usage Data, Purchases, Diagnostics,
   Contact Info (e-posta). ATT istenmediği sürece "izleme" işaretlenmez.
6. Yaş derecelendirmesi: yeni 4+/9+/13+/16+/18+ anketi (reklam, uygulama içi
   satın alma soruları).
7. `PrivacyInfo.xcprivacy` **eklenmeli** (depoda yok); tam SKAdNetwork listesi
   eklenmeli (yalnız Google kimliği var).

## 5. Hukuk — BLOCKED: insan onayı

KVKK aydınlatma metni ve açık rıza, gizlilik politikası, kullanım koşulları,
mesafeli satış / cayma hakkı cümlesi (satın alma penceresinde taslak),
saklama süreleri, yurt dışı aktarım (Google, Apple, Render).

## Hesap silme (072)

Uygulama: Ayarlar → Hesabımı sil. Web: `https://<sunucu>/account-delete`
(Google Play "hesap silme adresi" alanına bu yazılır). Kalan işler: sayfada
**destek e-postası** (Google/Apple hesapları için), gizlilik metninde saklanan
kayıtlar ve süreleri, Apple ile girişte **Apple yenileme jetonunun iptali**
(sunucu Apple yenileme jetonu saklamıyor; App Review 5.1.1(v) bunu isteyebilir).

## Test sağlayıcı damgası (073) — dağıtımdan ÖNCE

`MONETIZATION_TEST_PROVIDERS=true` olan bir ortam, veritabanı
damgalanmadan yeni sunucuyla **açılmaz**. Staging'de bir kez
`update app_environment set stage = 'staging';`, üretimde
`'production'`. Cihaz senaryoları: SANDBOX_AND_DEVICE_TESTS.md.
## 6. Sandbox test senaryoları (staging, gerçek cihaz)

| # | Senaryo | Beklenen | Durum |
|---|---|---|---|
| 1 | Test reklamı izle, tamamla | SSV gelir, stil puanı bir kez | BLOCKED |
| 2 | Reklamı yarıda kapat | ödül yok, hak düşmez | BLOCKED |
| 3 | Yüklenirken maça gir | reklam açılmaz | BLOCKED (testte doğrulandı) |
| 4 | Günde 4. reklam | reddedilir | BLOCKED |
| 5 | Google lisans testi satın alma | elmas bir kez, onaylanır | BLOCKED |
| 6 | Satın alırken uygulamayı kapat | açılışta ya da RTDN ile teslim | BLOCKED |
| 7 | Bekleyen ödeme → onay / iptal | onayda teslim, iptalde yok | BLOCKED |
| 8 | Play'den iade (tam) | elmas geri, borç gerekirse | BLOCKED |
| 9 | Apple sandbox satın alma + REFUND bildirimi | teslim / geri alma | BLOCKED |
| 10 | Premium yol alımı ve iadesi | güçsüz ödüller, geri alma | BLOCKED |
| 11 | Panelden gerçek para açma denemesi (operator) | reddedilir | yerelde doğrulandı |
| 12 | Acil kapatma | yeni oturum/satış yok | yerelde doğrulandı |
