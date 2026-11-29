# Futbol Card Arena — iPhone / iPad TestFlight (staging)

Güncelleme: 29 Kasım 2026. TestFlight'a **otomatik yükleme yoktur**: iş akışı
elle ve `publish_testflight = true` ile çalıştırılır. Başarılı iş akışı,
yapının TestFlight'ta kullanılabilir olduğu anlamına **gelmez** (Apple işleme
ve inceleme ayrıdır).

## Proje parametreleri

| Alan | Değer |
|---|---|
| iOS Bundle ID | `com.futbolcard.futbolCard` |
| Android paket kimliği | `com.futbolcard.futbol_card` (farklı!) |
| Flutter | `3.50.1` |
| Runner | `macos-26` / Xcode 26 (App Store Connect iOS 26 SDK ister) |
| En düşük iOS | 13.0 |
| Cihaz | iPhone ve iPad |
| API | `https://futbol-card-staging-api-lzq3.onrender.com` |
| İş akışı | `.github/workflows/ios-testflight.yml` |

Akış:

- `main`'e push / PR: **imzasız** derleme (gizli değer istemez, cihaza kurulamaz).
- Elle, `publish_testflight=true`: eksik değer denetimi (hepsi birden
  raporlanır) → geçici anahtar zinciri → sertifika ve profil denetimi → imzalı
  IPA → IPA denetimi (kimlik, sürüm, SDK, yetkiler, gizlilik bildirimi, anahtar
  dosyası yok) → TestFlight yüklemesi → temizlik.

## 1 — Apple Developer portalı

[Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list)

1. App ID (Explicit): `com.futbolcard.futbolCard`. Yetenekler:
   **In-App Purchase** ve **Sign in with Apple**.
2. **Apple Distribution** sertifikası. Geçerli bir sertifikan ve özel anahtarın
   (`.p12`) varsa **yenisini oluşturma**.
3. Mac yoksa ve sertifika yoksa, Windows'ta Git Bash ile, **depo dışında** bir
   klasörde:

   ```bash
   openssl req -new -newkey rsa:2048 -nodes -keyout ios_dist.key -out ios_dist.csr -subj "/CN=Futbol Card Distribution"
   ```

   `ios_dist.csr` dosyasını portala yükle, `distribution.cer` indir, sonra
   (parolayı openssl sorar; sen yazarsın):

   ```bash
   openssl x509 -inform DER -in distribution.cer -out ios_dist.pem && openssl pkcs12 -export -legacy -inkey ios_dist.key -in ios_dist.pem -out ios_dist.p12
   ```

   `.p12` ve parolayı güvenli yerde yedekle, `ios_dist.key` dosyasını sil.
4. **App Store Connect** dağıtım profili: bu App ID + bu sertifika. Yetenek
   eklersen profili yeniden üret.
5. App Store Connect → Apps → New App: iOS, bu Bundle ID, ad, SKU.

## 2 — App Store Connect API anahtarı

[App Store Connect](https://appstoreconnect.apple.com/) → Users and Access →
Integrations → App Store Connect API. Rol: **App Manager**. `Key ID`,
`Issuer ID` not et; `.p8` yalnız **bir kez** indirilir.

## 3 — Google OAuth (iPhone)

[Google Cloud Console](https://console.cloud.google.com/apis/credentials): Web
istemcisi (`GOOGLE_WEB_CLIENT_ID`; Render'da da aynı olmalı) ve iOS istemcisi
(bundle `com.futbolcard.futbolCard`). Depodaki staging kimlikleri
`.github/workflows/ci.yml` ve `ios/Runner/Info.plist` içinde zaten var
(herkese açık değerler); Console'da bunların senin projene ait olduğunu doğrula.
Ters çevrilmiş iOS kimliği: `com.googleusercontent.apps.<kimliğin ön kısmı>`.

## 4 — GitHub ortamı

Settings → Environments → **New environment** → `ios-testflight` (önerilir:
Required reviewers, yalnız `main` dalı).

**Variables**

| Ad | Kaynak |
|---|---|
| `IOS_TEAM_ID` | 10 karakterlik Team ID |
| `IOS_PROFILE_NAME` | Profil adının birebir aynısı |
| `GOOGLE_WEB_CLIENT_ID` | Google Web istemcisi |
| `GOOGLE_IOS_CLIENT_ID` | Google iOS istemcisi |
| `GOOGLE_IOS_REVERSED_CLIENT_ID` | Ters çevrilmiş iOS kimliği |
| `APPSTORE_ISSUER_ID` | API Issuer ID |
| `APPSTORE_API_KEY_ID` | API Key ID |
| `APPLE_SIGN_IN_IOS` | `true` (Google girişi sunulduğu için gerekli, Guideline 4.8) |

**Secrets**

| Ad | Kaynak |
|---|---|
| `IOS_DISTRIBUTION_CERT_P12_BASE64` | `.p12` dosyasının base64'ü |
| `IOS_DISTRIBUTION_CERT_PASSWORD` | `.p12` parolası |
| `IOS_PROVISIONING_PROFILE_BASE64` | `.mobileprovision` base64'ü |
| `APPSTORE_API_PRIVATE_KEY` | `.p8` içeriği (BEGIN/END satırlarıyla) |

Base64'ü ekrana yazmadan panoya kopyalamak için (yolu değiştir):

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes('C:\gizli\ios_dist.p12')) | Set-Clipboard
```

Bu değerleri sohbete, issue'ya, depoya ya da ekran görüntüsüne koyma.

## 5 — Önce staging sunucusu

Yeni uygulama güncel sunucuyu ister. Staging'e güncel kod ve migration'lar
**uygulanmadan** yapı dağıtma: `docs/STAGING_GUNCELLEME.md`. Sunucuda
`GOOGLE_CLIENT_IDS` (Web ve iOS kimlikleri) ve
`APPLE_CLIENT_IDS=com.futbolcard.futbolCard` tanımlı olmalı.

## 6 — Çalıştırma

1. Actions → **iOS Staging - TestFlight** → Run workflow → dal `main`,
   `publish_testflight: true`. `build_number` boşsa çalışma numarası kullanılır;
   daha önce elle yükleme yaptıysan ondan **büyük** bir sayı yaz. Aynı numara
   ikinci kez yüklenemez (yeniden denemede artır).
2. App Store Connect → TestFlight: yapının "Processing" durumunun bitmesini bekle,
   e-posta ile gelen uyarıları (ör. eksik gizlilik bildirimi) kontrol et.

## 7 — Test grupları

**Dahili:** TestFlight → Internal Testing → grup → yalnız gerçekten test edecek
ekip üyeleri (yetkilerini gereksiz genişletme). Beta incelemesi gerekmez.

**Harici:** önce dahili grup olmalı. External Testing → grup
**Futbol Card Arena Beta** → yapıyı ekle → Test Information (açıklama, geri
bildirim e-postası, gizlilik politikası adresi), **What to Test**, inceleme
iletişim bilgisi ve **test hesabı** → Submit for Review. İlk harici yapı Beta
App Review'dan geçer. Onaydan sonra grubun Testers sekmesinden **Public Link**
açılır. Metinler: `docs/magaza/MAGAZA_METINLERI.md`.

App Store'da herkese açık yayın bu akışın parçası değildir.

## Sınırlar

- Staging veritabanı ücretsiz Render PostgreSQL'dir; süresi dolar
  (13 Aralık 2026) ve test verisi kalıcı değildir.
- İmzasız derlemenin geçmesi imzalı IPA, TestFlight ya da gerçek cihazda Apple /
  Google girişinin çalıştığı anlamına gelmez.

Kaynaklar:
[Flutter iOS](https://docs.flutter.dev/deployment/ios) ·
[Yapı yükleme](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds) ·
[Harici test](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/) ·
[SDK gereksinimleri](https://developer.apple.com/news/upcoming-requirements/)
