# Google Play Yayın Rehberi (sıfırdan)

Uygulama henüz Google Play'de yok. Bu rehber hesabı açmaktan reklam ve
satın almanın Android'de çalışmasına kadar her adımı **sırasıyla** verir.
Kod tarafı hazırdır; buradaki adımların hepsi hesap ve konsol işidir.

> Play Console menü adları arayüz diline ve Google'ın güncellemelerine göre
> biraz farklı görünebilir. Rehberde Türkçe adın yanına İngilizcesi yazıldı.

Kısa sıra:

| # | Adım | Süre | Kim |
|---|---|---|---|
| 1 | Geliştirici hesabı | 1–7 gün (kimlik doğrulama) | Sen (25 $) |
| 2 | Yükleme anahtarı ve GitHub ayarları | 15 dk | Sen |
| 3 | Uygulamayı Play Console'da oluştur | 15 dk | Sen |
| 4 | İlk AAB'yi dahili teste yükle | 30 dk | GitHub + sen |
| 5 | Google ile giriş (Android) | 15 dk | Sen |
| 6 | Uygulama içi ürünler | 20 dk | Sen |
| 7 | Satın alma doğrulayıcısı (hizmet hesabı) | 30 dk + 24 saate kadar bekleme | Sen |
| 8 | İade bildirimleri (RTDN) | 30 dk | Sen |
| 9 | Test kullanıcılarıyla satın alma denemesi | 30 dk | Sen |
| 10 | AdMob (Android) | 15 dk | Sen |
| 11 | Mağaza kaydı ve politika formları | 1–2 saat | Sen |
| 12 | Kapalı test (kişisel hesapta zorunlu) ve üretim | en az 14 gün | Sen + 12 testçi |

---

## 1. Google Play geliştirici hesabı

1. https://play.google.com/console → **Hesap oluştur**.
2. Hesap türü:
   - **Kişisel**: kendi adınla. Bu hesaplarda üretime çıkmadan önce
     **en az 12 testçiyle 14 gün kesintisiz kapalı test** zorunludur (adım 12).
   - **Kuruluş**: şirket adınla; D-U-N-S numarası ister. Kapalı test şartı yok.
     Şirketin yoksa kişisel hesap aç.
3. Bir kerelik **25 ABD doları** kayıt ücreti (kartla, Google ekranında).
4. Kimlik doğrulama: kimlik belgesi ve adres. Onay birkaç gün sürebilir.
5. Hesaptaki **geliştirici adı** mağazada görünür. Örn. "Futbol Card Arena".
6. Para kazanmak için: **Ödeme profili** (Payments profile) oluştur ve
   banka hesabını **Google'ın ekranında** gir. Satın almadan gelir almak
   için bu gerekir. Banka bilgisi depoya ya da sohbete yazılmaz.

## 2. Yükleme anahtarı ve GitHub ayarları

Play'e yüklenen her paket aynı **yükleme anahtarıyla** imzalanır.

1. Anahtarı **bir kez** oluştur (parolayı yalnız sen yazarsın):

   ```powershell
   .\scripts\create-upload-key.ps1
   ```

   Anahtar dosyasını ve parolasını iki ayrı güvenli yerde sakla. Depoya koyma.
2. GitHub → depo → Settings → Environments → **android-play** ortamı.
   **Secrets** bölümüne ekle:

   | Secret | Değer |
   |---|---|
   | `ANDROID_UPLOAD_KEYSTORE_BASE64` | anahtar dosyasının base64 hali (betik söyler) |
   | `ANDROID_UPLOAD_STORE_PASSWORD` | anahtar deposu parolası |
   | `ANDROID_UPLOAD_KEY_PASSWORD` | anahtar parolası |
   | `ANDROID_UPLOAD_KEY_ALIAS` | `upload` (betiğin kullandığı ad) |

   **Variables** bölümüne `GOOGLE_WEB_CLIENT_ID` (zaten varsa dokunma).
   `ANDROID_UPLOAD_CERT_SHA256` adım 4'ten sonra eklenir.

## 3. Uygulamayı Play Console'da oluştur

Play Console → **Uygulama oluştur** (Create app):

| Alan | Değer |
|---|---|
| Uygulama adı | Futbol Card Arena |
| Varsayılan dil | Türkçe – tr-TR |
| Uygulama mı oyun mu | **Oyun** |
| Ücretsiz mi ücretli mi | **Ücretsiz** (uygulama içi satın alma ayrı) |
| Beyanlar | Geliştirici Program Politikaları ve ABD ihracat yasaları kutuları |

> Paket adı (`com.futbolcard.futbol_card`) ilk AAB yüklenince kalıcı olur;
> sonradan değiştirilemez.

## 4. İlk AAB'yi dahili teste yükle

1. GitHub → Actions → **Android Play - AAB** → Run workflow:
   - `build_number`: **1** (sonraki her yüklemede bir artır)
   - `server`: **production**
   - `test_monetization`: **kapalı**
2. İş bitince **Artifacts** → `futbol-card-arena-play-aab-1` dosyasını indir,
   içinden `app-release.aab` çıkar. `aab-raporu.txt` içinde sunucunun
   `api.futbolcardarena.com` ve AdMob kimliğinin `ca-app-pub-7303040925743177~7656661878`
   olduğunu gör.
3. Play Console → Test → **Dahili test** (Internal testing) → **Yeni sürüm oluştur**.
4. **Play Uygulama İmzalama** (Play App Signing) önerilir: **açık bırak**.
   Google son kullanıcıya giden paketi kendi anahtarıyla imzalar; yükleme
   anahtarın kaybolursa sıfırlatabilirsin.
5. AAB'yi yükle, sürüm notu yaz, **Kaydet → İncele → Dahili teste yayınla**.
6. **Testçiler** sekmesinde bir e-posta listesi oluştur (kendi Gmail adresin),
   kaydet. **Katılım bağlantısını** telefonda aç, testçi ol, Play Store'dan kur.
7. Play Console → Test ve sürüm → Kurulum → **Uygulama imzalama**
   (Setup → App signing) sayfasında iki sertifika var:
   - **Yükleme anahtarı sertifikası** → SHA-256 değerini GitHub'da
     `android-play` ortamına **Variable** olarak `ANDROID_UPLOAD_CERT_SHA256`
     adıyla ekle. Sonraki derlemeler anahtarın eşleştiğini denetler.
   - **Uygulama imzalama anahtarı sertifikası** → **SHA-1** değerini not al
     (adım 5'te gerekiyor).

## 5. Google ile giriş (Android)

Android'de Google girişi, Google Cloud'da **Android OAuth istemcisi** ister;
bu istemci Play'in imza anahtarının SHA-1 değerine bağlıdır. Bu adım yapılmadan
Play'den kurulan uygulamada "Google ile giriş" hata verir (e-posta girişi çalışır).

1. https://console.cloud.google.com/apis/credentials → web/iOS istemcilerinin
   olduğu **aynı proje** (istemci kimlikleri `438252320232-` ile başlar).
2. **Kimlik bilgisi oluştur → OAuth istemci kimliği → Android**:
   - Paket adı: `com.futbolcard.futbol_card`
   - SHA-1: adım 4.7'deki **uygulama imzalama anahtarının** SHA-1'i
3. (İsteğe bağlı) Yükleme anahtarının SHA-1'i için ikinci bir Android istemcisi
   oluştur; Play dışından kurulan yayın paketi de giriş yapabilir.
4. Uygulamada ya da sunucuda değişiklik gerekmez: Android istemcisi otomatik
   eşleşir, sunucu web istemcisi kimliğini doğrulamaya devam eder.

## 6. Uygulama içi ürünler

Play Billing izni olan bir paket yüklendikten sonra açılır.

1. Play Console → Para kazanma (Monetize) → Ürünler → **Uygulama içi ürünler**.
2. Önce **Ödeme profili** bağlı olmalı (adım 1.6); yoksa sayfa ister.
3. Beş ürünü oluştur. **Ürün kimlikleri birebir aynı olmalı** (sonradan
   değiştirilemez):

   | Ürün kimliği | Ad (örnek) | Tür |
   |---|---|---|
   | `gems_starter_100` | 100 Elmas | tüketilebilir |
   | `gems_popular_300` | 300 Elmas | tüketilebilir |
   | `gems_large_700` | 700 Elmas | tüketilebilir |
   | `starter_pack_1` | Başlangıç Paketi | tek seferlik |
   | `season_pass_premium` | Premium Sezon Yolu | tek seferlik |

4. Fiyatları TL olarak sen belirle (iOS'taki kademelere yakın tut). Kodda
   fiyat yoktur; uygulama fiyatı mağazadan okur.
5. Her ürünü **Etkinleştir** (Activate).
6. Ürün başına **çoklu adet satın almayı açma** (sunucu adetle çarpar).

## 7. Satın alma doğrulayıcısı (hizmet hesabı)

Sunucu her satın almayı Google'a sorarak doğrular. Bunun için bir hizmet hesabı
ve anahtarı gerekir. **Bu anahtar girilene kadar Android'de elmas paketleri
görünmez** (bilinçli güvenlik önlemi).

1. Google Cloud Console → aynı proje → **API'ler ve Hizmetler → Kitaplık** →
   **Google Play Android Developer API** → **Etkinleştir**.
2. **IAM ve Yönetici → Hizmet hesapları → Hizmet hesabı oluştur**:
   ad `play-satin-alma-dogrulama`. Proje rolü verme (gerekmez).
3. Oluşan hesap → **Anahtarlar → Anahtar ekle → JSON**. Bir `.json` dosyası
   iner. Bu dosya gizlidir: depoya, sohbete, e-postaya koyma.
4. Play Console → **Kullanıcılar ve izinler** (Users and permissions) →
   **Yeni kullanıcı davet et** → hizmet hesabının e-postası
   (`...@...iam.gserviceaccount.com`):
   - Uygulama izni: **Futbol Card Arena**
   - **Finansal verileri görüntüle** (View financial data)
   - **Siparişleri ve abonelikleri yönet** (Manage orders and subscriptions)
   - Daveti gönder.
5. Render → **üretim** servisi → Environment:

   | Anahtar | Değer |
   |---|---|
   | `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | JSON dosyasının **tüm içeriği** (Secret) |
   | `GOOGLE_PLAY_PACKAGE_NAME` | `com.futbolcard.futbol_card` |

   Kaydet → servis yeniden başlar.
6. Yetkinin Google tarafında etkinleşmesi **24 saate kadar** sürebilir. Bu
   sürede doğrulama "store_unavailable" dönebilir; ödül verilmez, işlem açık
   kalır ve uygulama sonra yeniden dener.

## 8. İade bildirimleri (RTDN)

İade edilen satın almada elmasın geri alınması için. Satış açılmadan önce
kurulması önerilir.

1. Google Cloud → **Pub/Sub → Konular → Konu oluştur**: `play-bildirimleri`.
2. Konu → **İzinler** → asıl hesap
   `google-play-developer-notifications@system.gserviceaccount.com` →
   rol **Pub/Sub Yayıncısı** (Publisher).
3. Bildirimleri iletecek ikinci bir hizmet hesabı oluştur
   (`play-bildirim-itici`). Rol gerekmez.
4. Konu → **Abonelik oluştur**:
   - Teslim türü: **Push**
   - Uç nokta: `https://api.futbolcardarena.com/api/webhooks/google-play`
   - **Kimlik doğrulamayı etkinleştir**: hizmet hesabı `play-bildirim-itici`,
     hedef kitle (audience) olarak uç nokta adresini yaz.
5. Render üretim servisine ekle:

   | Anahtar | Değer |
   |---|---|
   | `GOOGLE_RTDN_AUDIENCE` | abonelikte yazdığın hedef kitle (birebir aynı) |
   | `GOOGLE_RTDN_SERVICE_ACCOUNT` | `play-bildirim-itici@...iam.gserviceaccount.com` |

6. Play Console → Para kazanma kurulumu (Monetization setup) → **Gerçek zamanlı
   geliştirici bildirimleri** → konu adı:
   `projects/<proje-kimliği>/topics/play-bildirimleri` → **Test bildirimi gönder**.

## 9. Test kullanıcılarıyla satın alma denemesi

1. Play Console → **Ayarlar → Lisans testi** (License testing) → kendi Gmail
   adresin ve testçilerin. Yanıt: **RESPOND_NORMALLY**.
2. Bu hesaplar Play'den kurulan uygulamada satın alırken **gerçek para
   ödenmez**; ödeme ekranında "Test kartı" seçeneği çıkar.
3. Telefonda dahili test sürümünü kur, giriş yap → Mağaza → Elmas →
   bir paket al. Beklenen: elmas hesaba eklenir, aynı satın alma ikinci kez
   ödül vermez.
4. Play Console → **Sipariş yönetimi**nden test siparişini iade et. RTDN
   kuruluysa elmas geri alınır.

> Mağazada paket görünmüyorsa sırayla bak: adım 6'da ürünler etkin mi,
> adım 7'deki Render değişkenleri girildi ve servis yeniden başladı mı,
> uygulama Play'den mi kuruldu (APK ile kurulan paket satın alamaz).

## 10. AdMob (Android)

Android uygulaması ve ödüllü reklam birimi AdMob'da zaten var
(`~7656661878`, birim `/2703572304`).

1. https://admob.google.com → Uygulamalar → Android uygulaması →
   **Reklam birimleri** → ödüllü birim → **Sunucu tarafı doğrulama (SSV)**:
   geri çağrı adresi `https://api.futbolcardarena.com/api/ads/ssv` →
   **URL'yi doğrula**. iOS biriminde yaptığının aynısı; Android birimi için
   **ayrıca** yapılmalı, yoksa Android'de izlenen reklam ödül vermez.
2. Uygulama Play'de **herkese açık** olunca: Uygulama ayarları →
   **Mağazaya bağla** (Link to store) → Google Play → Futbol Card Arena.
   Bağlanmadan da reklam gösterilir ama talep ve gelir sınırlı kalır.
3. `app-ads.txt` sitede hazır (https://futbolcardarena.com/app-ads.txt).
   Play mağaza kaydında **web sitesi** alanına `https://futbolcardarena.com`
   yazılmalı; AdMob doğrulaması bunu kullanır.
4. Kendi reklamlarına **tıklama**. Denemek için staging derlemesi kullan
   (adım 4'te `server = staging`): Google'ın test reklamları gösterilir.

## 11. Mağaza kaydı ve politika formları

Play Console → **Kontrol paneli** (Dashboard) → "Uygulamanızı kurun" listesi.
Hepsi tamamlanmadan kapalı/üretim sürümü gönderilemez.

| Form | Ne yazılır |
|---|---|
| Gizlilik politikası | `https://futbolcardarena.com/gizlilik` |
| Uygulama erişimi | Giriş gerekir → Google incelemecisi için **test hesabı** (e-posta + parola) ver; bu hesabı sen oluştur, depoya yazma |
| Reklamlar | **Evet, reklam içeriyor** |
| İçerik derecelendirmesi | Anketi doldur: oyun, şiddet yok, kumar yok. Sandık/rastgele ödül sorusuna **evet** (rastgele öğeler) ve "ücretli rastgele öğeler" durumuna göre işaretle |
| Hedef kitle | **18+** ya da **13+**; çocuklara yönelik değil (reklam ve satın alma var) |
| Haber uygulaması | Hayır |
| Veri güvenliği | Aşağıdaki tablo |
| Kamu sağlığı / devlet uygulaması | Hayır |
| Finansal özellikler | Yok |
| Hesap silme | `https://futbolcardarena.com/hesap-silme` (uygulama içinden de silinebilir) |

Veri güvenliği (Data safety) özeti — gizlilik politikasıyla aynı olmalı:

| Veri | Toplanıyor | Amaç | Paylaşılıyor |
|---|---|---|---|
| E-posta, kullanıcı adı | Evet | Hesap yönetimi | Hayır |
| Satın alma geçmişi | Evet | Uygulama işlevi | Hayır (Google ödeme işler) |
| Uygulama içi etkileşim / oyun ilerlemesi | Evet | Uygulama işlevi | Hayır |
| Reklam kimliği, cihaz kimlikleri | Evet | Reklam (AdMob) | **Evet** (Google AdMob) |
| Çökme ve tanılama | Sunucu kayıtları | Uygulama işlevi | Hayır |

Aktarımda şifreleme: **Evet** (HTTPS). Kullanıcı verilerini silebilir: **Evet**.

Mağaza kaydı (Ana mağaza kaydı):

- Kısa ve uzun açıklama: [magaza/MAGAZA_METINLERI.md](magaza/MAGAZA_METINLERI.md)
- Uygulama simgesi 512×512: [magaza/play-icon-512.png](magaza/play-icon-512.png)
- Öne çıkan görsel 1024×500 (hazırlanmalı)
- En az 2 telefon ekran görüntüsü (dahili test sürümünden al)
- Kategori: **Oyun → Kart**; iletişim e-postası ve web sitesi

## 12. Kapalı test ve üretim

**Kişisel hesap** ise (adım 1):

1. Test → **Kapalı test** → kanal oluştur → testçi listesi: **en az 12 kişi**
   (Gmail adresleri). Dahili testteki AAB'yi bu kanala da yükle.
2. Testçilerin katılım bağlantısından katılıp uygulamayı kurması ve
   **14 gün boyunca** testte kalması gerekir. Gün sayacı 12. kişiyle başlar.
3. 14 gün dolunca Kontrol paneli → **Üretime erişim başvurusu**; birkaç soru
   (test nasıl geçti, neler düzeltildi). Onay genelde birkaç gün sürer.

**Kuruluş hesabı** ise doğrudan üretim sürümü gönderilebilir.

Üretim sürümü: Üretim → Yeni sürüm → aynı ya da daha yüksek `build_number`
ile yeni AAB → ülkeler (Türkiye ve istediğin diğerleri) → **İncelemeye gönder**.
İlk inceleme birkaç gün sürebilir.

---

## Hazır olanlar (dokunma)

- Uygulama kodu: Play Billing, AdMob ödüllü reklam, satın almada oyuncu
  kimliği (`obfuscatedAccountId`), bekleyen ödemede ödül vermeme.
- Sunucu: Google Play doğrulayıcısı, iade bildirimi işleyicisi, AdMob SSV.
- Üretim ayarları: satın alma ve ödüllü reklamlar açık (günde en çok 4 reklam,
  ödül yalnız SSV ile). Android satışları adım 7 tamamlanınca kendiliğinden görünür.
- Derleme: `android-play.yml` (üretim/staging seçimi, AdMob ve Billing denetimi).
- Site: gizlilik, koşullar, hesap silme, `app-ads.txt`.

## Sorun giderme

| Belirti | Neden |
|---|---|
| AAB işi "Eksik secret" | Adım 2'deki secret'lar `android-play` ortamında yok |
| "Anahtar, Play Console'daki yükleme sertifikasıyla ESLESMIYOR" | Başka anahtarla derlendi; doğru anahtar dosyasını kullan |
| Play "Sürüm kodu zaten kullanıldı" | `build_number`'ı artır |
| Google ile giriş Android'de hata veriyor | Adım 5 yapılmadı ya da yanlış SHA-1 |
| Elmas paketleri görünmüyor | Adım 6/7; uygulama Play'den kurulmamış |
| Reklam izlendi, ödül gelmedi | Adım 10.1 SSV Android biriminde kapalı |
