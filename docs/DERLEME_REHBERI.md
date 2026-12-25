# Derleme Rehberi (Android ve iOS)

Sürüm tek yerden gelir: `pubspec.yaml` → `version: 1.1.0+1`
(`1.1.0` kullanıcıya görünen sürüm, `+1` yapı numarası). Mağazaya her yeni
yüklemede **yapı numarası artmalı**.

Gerçek reklam kimliği ve gerçek tahsilat kapalıdır; aşağıdaki derlemeler
Google'ın **test** AdMob kimliklerini kullanır.

| | Android | iOS |
|---|---|---|
| Uygulama kimliği (ilk yüklemeden sonra **değiştirilemez**) | `com.futbolcard.futbol_card` | `com.futbolcard.futbolCard` |
| Görünen ad | Futbol Card | Futbol Card |
| Derlenebildiği yer | Windows, macOS, Linux | **yalnız macOS** (ya da GitHub Actions) |

## 1. Android

### 1.1 Bir kez: araçlar

1. **JDK 17** (Temurin 17 ya da Android Studio'nun JBR'si). Bilgisayarda bugün
   yalnız Java 8 ve 11 var; ikisi de yetmez.

   ```powershell
   [Environment]::SetEnvironmentVariable('JAVA_HOME', 'C:\Program Files\Eclipse Adoptium\jdk-17', 'User')
   ```

   Yolu kurduğun klasöre göre değiştir, terminali yeniden aç.
2. Android Studio → SDK Manager: **Android SDK Platform 37**, güncel Build-Tools,
   Command-line Tools. NDK'yı Gradle kendisi indirir (≈1 GB).

   ```powershell
   flutter doctor --android-licenses
   ```

### 1.2 Test telefonuna APK

```powershell
.\scripts\build-android.ps1 -Tur staging
```

Çıktı: `build\app\outputs\flutter-apk\app-release.apk` (staging sunucusuna
bağlanır). Kurmak için:

```powershell
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

Araç kurmadan da alınabilir: `main`'e push sonrası GitHub → Actions → CI →
**futbol-card-arena-uretim-sunucusu-debug-imzali-apk** dosyası.

### 1.3 Google Play paketi (AAB)

1. Play Console'da bu uygulamanın zaten bir **yükleme sertifikası** varsa
   (Uygulama imzalama sayfası) yeni anahtar oluşturma; o anahtarı kullan.
   Hiç yükleme yapılmadıysa anahtarı **bir kez** oluştur; parolayı yalnız sen
   yazarsın:

   ```powershell
   .\scripts\create-upload-key.ps1
   ```

   Anahtarı ve parolayı iki ayrı güvenli yerde sakla. İlk yüklemede **Play App
   Signing** açık kalsın (kaybolan yükleme anahtarı o zaman sıfırlatılabilir).
2. Anahtar yoksa AAB **üretilmez** (debug imzalı paket çıkmaz).

**A) GitHub Actions (araç kurmadan, önerilen)**

Settings → Environments → `android-play`:

| Tür | Ad |
|---|---|
| Secret | `ANDROID_UPLOAD_KEYSTORE_BASE64`, `ANDROID_UPLOAD_STORE_PASSWORD`, `ANDROID_UPLOAD_KEY_PASSWORD`, `ANDROID_UPLOAD_KEY_ALIAS` |
| Variable | `ANDROID_UPLOAD_CERT_SHA256` (Play Console'daki yükleme sertifikası; ilk yüklemeden sonra ekle), `GOOGLE_WEB_CLIENT_ID`, `GOOGLE_IOS_CLIENT_ID` |

Actions → **Android Play - AAB** → Run workflow → `build_number` (daha önce
yüklenen en büyük versionCode'dan büyük), `server` (varsayılan `production`:
`api.futbolcardarena.com`, gerçek AdMob kimlikleri; `staging`: staging sunucusu ve
Google'ın test reklam kimlikleri) ve `test_monetization` (yalnız staging: sahte
satın alma, gerçek tahsilat yok). iOS TestFlight ile aynı seçeneklerdir.
İş akışı imzayı, paket kimliğini, sürümü, targetSdk ≥ 36'yı, INTERNET iznini,
AdMob uygulama kimliğini, Play Billing iznini, 16 KB sayfa hizasını ve pakette
gizli dosya olmadığını denetler; AAB ve `aab-raporu.txt` artifact olarak iner.
Play Console'a yükleme **elle** yapılır.

**B) Bu bilgisayarda** (1.1'deki araçlar gerekir)

`android\key.properties.example` → `android\key.properties`; değerleri kendin
doldur (depoya girmez), sonra:

```powershell
.\scripts\build-android.ps1 -Tur magaza -ApiUrl https://API-ADRESIN
```

Çıktı: `build\app\outputs\bundle\release\app-release.aab`.

3. Google girişi için yükleme anahtarının **ve** Play'in uygulama imzalama
   anahtarının SHA-1 özetlerini Google Cloud'daki Android istemcisine ekle.

### 1.4 Play test kanalları

- 13 Kasım 2023'ten sonra açılmış **kişisel** hesapta açık test, üretim erişimi
  alınmadan açılmaz: önce en az 12 testçiyle 14 gün kesintisiz **kapalı test**
  ([kaynak](https://support.google.com/googleplay/android-developer/answer/14151465)).
  **Dahili test** koşulsuzdur; ilk dağıtım oradan yapılır. Kurumsal ya da eski
  hesapta açık test doğrudan açılabilir.
- Hedef API: 36 ([kaynak](https://developer.android.com/google/play/requirements/target-sdk));
  16 KB sayfa desteği ([kaynak](https://developer.android.com/guide/practices/page-sizes)).
- Metinler ve beyan taslakları: `docs/magaza/MAGAZA_METINLERI.md`.

## 2. iOS

### 2.1 Mac olmadan: derlenebiliyor mu?

`main`'e push edilince `iOS Staging - TestFlight` iş akışı **imzasız**
derleme yapar (gizli değer istemez). Bu derleme telefona kurulamaz.

### 2.2 TestFlight (GitHub Actions)

Adımlar ve istenen değerler: `docs/TESTFLIGHT_STAGING_KURULUMU.md`.
Özet: Apple Developer üyeliği, App ID (`com.futbolcard.futbolCard`), dağıtım
sertifikası, App Store profili, App Store Connect API anahtarı; GitHub
`ios-testflight` ortamına eklenir; iş akışı elle, onay kutusuyla çalıştırılır.

### 2.3 Mac'te

```bash
bash scripts/build-ios.sh kontrol
```

```bash
API_URL=https://API-ADRESIN bash scripts/build-ios.sh magaza
```

İmza için Xcode'da `ios/Runner.xcworkspace` → Runner → Signing & Capabilities
→ ekibini seç. Gerekli yetenekler: **In-App Purchase** ve (aşağıya bak)
**Sign in with Apple**.

### 2.4 App Store incelemesi için dikkat

- Google ile giriş sunuluyorsa Apple, **Apple ile giriş** de ister
  (Guideline 4.8): App ID'de aç, profili yeniden üret,
  `APPLE_SIGN_IN_IOS=true` ile derle.
- `Info.plist` → `ITSAppUsesNonExemptEncryption = false` (yalnız standart
  HTTPS). Bu **senin** ihracat beyanındır; doğrula.
- `ios/Runner/PrivacyInfo.xcprivacy` **taslaktır**; App Store Connect gizlilik
  yanıtlarıyla aynı olmalı.
- Uygulama iPad'i de hedefliyor: iPad ekran görüntüleri gerekir.

## 3. Derlemeden önce sunucu

- Staging güncel kod ve migration'larla (075'e kadar) yayınlanmış olmalı:
  `docs/STAGING_GUNCELLEME.md`.
- Test satın alma sağlayıcısı açılan bir veritabanında bir kez:
  `update app_environment set stage = 'staging';` (yoksa sunucu açılmaz).

## 4. Mağazaya göndermeden önce (derleme dışı engeller)

`docs/monetization/RELEASE_CHECKLIST.md`: gizlilik politikası ve KVKK metni,
mağaza veri güvenliği beyanları, hesap silme destek adresi, gerçek cihaz
testleri (`docs/monetization/SANDBOX_AND_DEVICE_TESTS.md`).
