# Yayın Kurulum Rehberi (AdMob · Google Play · App Store · Render)

Bu belge, monetizasyonu **staging'de denemek** ve sonra **üretime hazırlamak**
için gereken bütün konsol işlemlerini, ortam değişkenlerini, webhook
ayarlarını ve test senaryolarını tek yerde toplar.

* **BLOCKED** = hesap, kimlik bilgisi ya da hukuki onay gerektirir; kodla
  yapılamaz, bir insan yapmalıdır.
* Gerçek reklam ve gerçek tahsilat bu belgedeki hiçbir adımda **açılmaz**.
  Açmak ayrıca açık onay ister (bkz. "Açma sırası").
* Hukuki/mali maddeler bilgi amaçlıdır; avukat ve SMMM ile doğrulanmalı.

Uygulama kimlikleri (depodan):

| Platform | Kimlik |
|---|---|
| Android `applicationId` | `com.futbolcard.futbol_card` |
| iOS bundle | `com.futbolcard.futbolCard` |
| Staging API | `https://futbol-card-staging-api-lzq3.onrender.com` |

---

## 1. AdMob (BLOCKED: AdMob hesabı)

1. admob.google.com → **Uygulama ekle** (Android ve iOS ayrı; mağazada
   yayınlanmadıysa "henüz yayınlanmadı" seçilir, sonra bağlanır).
2. Her platform için bir **Ödüllü (Rewarded)** reklam birimi.
3. Birimde **Sunucu tarafı doğrulama (SSV)**: geri çağrı adresi
   `https://<sunucu>/api/ads/ssv`. Konsoldaki "Doğrula" düğmesiyle dene.
4. **Engellenen kategoriler** (Gizlilik ve engelleme → Hassas kategoriler):
   Kumar ve bahis (18+), Alkol, Flört, Siyaset. Türkiye'de bahis reklamı
   7258 sayılı kanun kapsamında risklidir.
5. **Gizlilik ve mesajlaşma → GDPR mesajı** (AEA/BK/İsviçre, Google
   sertifikalı CMP). Uygulama UMP ile gösterir; ayarlarda "Gizlilik
   seçenekleri" düğmesi rıza değiştirmeye yarar.
6. **ABD eyalet gizlilik mesajı** (isteğe bağlı, ABD kullanıcısı varsa).
7. **Ödeme**: ödeme profili, vergi bilgisi, banka (TRY eşiği ~₺200 olarak
   raporlandı; konsolda doğrulayın).
8. Kimlikleri derlemeye verin (koda yazılmaz) — `ADMOB_SETUP.md` §2.

### app-ads.txt (BLOCKED: yayıncı kimliği + web alanı)

Mağaza kaydındaki **geliştirici web sitesinin kök alanında** yayımlanmalı
(`https://<alan>/app-ads.txt`). Uygulamanın içine konmaz. Şablon:

```
google.com, pub-XXXXXXXXXXXXXXXX, DIRECT, f08c47fec0942fa0
```

`pub-...` AdMob → Hesap → Ayarlar'daki yayıncı kimliğidir. Mediation'a başka
ağ eklenirse o ağın satırları da eklenir. Play Console ve App Store
kaydındaki web sitesi alanı bu dosyanın bulunduğu alanla aynı olmalı.

---

## 2. Google Play Console (BLOCKED: geliştirici hesabı)

1. **Uygulama içi ürünler** (tüketilebilir): `gems_starter_100`,
   `gems_popular_300`, `gems_large_700`, `season_pass_premium`
   (sezon başına bir kez; teknik olarak tüketilebilir). Tek seferlik:
   `starter_pack_1`. Fiyat TL kademesinden **elle**; kodda fiyat yok.
2. **Hizmet hesabı** (Google Cloud) → Play Console → Kullanıcılar ve
   izinler → "Finansal verileri görüntüle" + "Siparişleri yönet". JSON →
   Render gizli değişkeni `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`.
3. **RTDN**: Pub/Sub konusu (`google-play-developer-notifications@system.gserviceaccount.com`
   konuya yayın izni) → itme aboneliği `https://<sunucu>/api/webhooks/google-play`,
   **kimlik doğrulama etkin** (OIDC, bir hizmet hesabıyla). Play Console →
   Para kazanma kurulumu → konu adı. Render: `GOOGLE_RTDN_AUDIENCE` (abonelikteki
   hedef kitle), `GOOGLE_RTDN_SERVICE_ACCOUNT` (itme hesabının e-postası).
   "Test bildirimi gönder" ile dene (sunucu 204 dönmeli).
4. **Lisans testi**: Ayarlar → Lisans testi → test Gmail hesapları (gerçek
   tahsilat yok; `purchaseType=0` → sunucu `sandbox` kaydeder).
5. **Data safety formu** (§5 tablosu).
6. **Reklam beyanı**: "Uygulama reklam içeriyor: Evet".
7. **Hedef kitle ve içerik**: 13+ (Families programına girilmez;
   13 altı seçilirse yalnız Families sertifikalı reklam SDK'sı gerekir).
8. **İçerik derecelendirmesi (IARC anketi)**: §6.
9. **Uygulama içi satın alımlar** beyanı: Evet.

---

## 3. App Store Connect (BLOCKED: Apple Developer hesabı)

1. **Uygulama içi satın alımlar**: Google ile aynı ürün kimlikleri
   (tüketilebilir + `starter_pack_1` tüketilemez). İnceleme ekran görüntüsü
   her ürün için gerekir.
2. **App Store Server API anahtarı** (Kullanıcılar ve Erişim →
   Entegrasyonlar → Uygulama İçi Satın Alma) `.p8` → Render:
   `APPLE_IAP_KEY_ID`, `APPLE_IAP_ISSUER_ID`, `APPLE_IAP_PRIVATE_KEY`
   (PEM içeriği), `APPLE_BUNDLE_ID=com.futbolcard.futbolCard`.
3. **App Store Server Notifications V2**: Uygulama → Genel → Uygulama
   Bilgileri → üretim ve sandbox adresi `https://<sunucu>/api/webhooks/apple`.
   "Test bildirimi iste" ile dene.
4. **Sandbox test kullanıcıları** (Kullanıcılar ve Erişim → Sandbox).
5. **Small Business Program** başvurusu (%15 komisyon).
6. **Gizlilik bilgileri ("nutrition label")**: §5.
7. **Yaş derecelendirmesi anketi**: §6.
8. **Gizlilik manifesti**: `google_mobile_ads` ve diğer SDK'lar kendi
   `PrivacyInfo.xcprivacy` dosyalarını taşır; Xcode "Generate Privacy
   Report" ile birleşik raporu kontrol edin (BLOCKED: macOS + Xcode).
9. **ATT**: kişiselleştirilmiş reklam/IDFA kullanılmıyorsa ATT istemi
   gerekmez. Kullanılacaksa `NSUserTrackingUsageDescription` + istem
   (ayrıntı Görev 1 raporunda).

---

## 4. Render (staging)

Render → `futbol-card-staging-api` → Environment. **Üretim ortamı yok;
oluşturmak ücretli plan ve açık onay ister.**

| Değişken | Staging | Üretim | Gizli |
|---|---|---|---|
| `ENVIRONMENT` | `production` (render.yaml) | `production` | — |
| `DEPLOY_STAGE` | `staging` | `production` | — |
| `MONETIZATION_TEST_PROVIDERS` | `true` (yalnız deneme) | **tanımsız** | — |
| `DB_*`, `JWT_SECRET` | render.yaml (veritabanından) | aynı | evet |
| `CORS_ORIGIN` | web yayını varsa adres(ler), virgülle | aynı | — |
| `GOOGLE_CLIENT_IDS` / `APPLE_CLIENT_IDS` | sosyal giriş | aynı | — |
| `ADMOB_SSV_KEYS_URL` | tanımsız (varsayılan Google) | tanımsız | — |
| `GOOGLE_PLAY_PACKAGE_NAME` | `com.futbolcard.futbol_card` | aynı | — |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | isteğe bağlı | gerekli | **evet** |
| `GOOGLE_RTDN_AUDIENCE` / `GOOGLE_RTDN_SERVICE_ACCOUNT` | Pub/Sub ayarı | aynı | — |
| `APPLE_BUNDLE_ID` / `APPLE_IAP_KEY_ID` / `APPLE_IAP_ISSUER_ID` / `APPLE_IAP_PRIVATE_KEY` | isteğe bağlı | gerekli | **evet** (anahtar) |
| `STAGING_DB_BOOTSTRAP` | `true` (yeni migration'ları açılışta uygular) | — | — |

Not: 28 Kasım 2026'da staging veritabanı 064'e elle getirildi; Render'da
hâlâ monetizasyon öncesi sunucu kodu çalışıyordu (yayın kontrol edilmeli).

---

## 5. Veri beyanları (Data safety / App Privacy) — taslak, insan onayı

| Veri | Neden | Paylaşım | Not |
|---|---|---|---|
| E-posta, kullanıcı adı | Hesap | Hayır | Google/Apple girişinde sağlayıcıdan |
| Kullanıcı kimliği | Hesap, satın alma eşleşmesi | Reklam SSV'de AdMob'a oyuncu kimliği gider | UUID |
| Satın alma geçmişi | Satın alma, iade | Mağaza (Google/Apple) | Jeton yalnız özetle |
| Uygulama etkileşimi (maç, görev) | Oyun, analitik | Hayır | — |
| Cihaz/reklam kimliği | Reklam | AdMob (Google) | Rıza yoksa kişiselleştirilmemiş |
| Tanılama (çökme) | — | — | Çökme raporlama SDK'sı yok; eklenirse güncelle |

Veriler aktarımda şifreli (HTTPS). Hesap silme talebi yolu mağaza
gereği zorunludur (**BLOCKED/eksik**: uygulama içi hesap silme akışı ve
web silme sayfası — Google Play hesap silme politikası).

## 6. Yaş derecelendirmesi

* **Uygulama içi satın alım**: var.
* **Rastgele öğeler (loot box)**: sandıklar rastgele kart verir. Ücretli
  elmas sandık açamaz (R1 kuralı; Görev 2 denetimi). Sandıklar oyunla ve
  ücretsiz elmasla açılıyorsa IARC/PEGI "Rastgele öğeler içerir" sorusu
  dikkatle cevaplanmalı: sanal para gerçek parayla alınamıyorsa hayır;
  belirsizse evet (daha güvenli). Oranlar oyunda gösterilir.
* **Simüle kumar**: yok.
* Hedef: 12+/PEGI 12 civarı; nihai karar anket sonucuna göre.

## 7. Gizlilik politikası ve KVKK (BLOCKED: hukuk)

Mağazalar herkese açık bir gizlilik politikası adresi ister. Depoda yok.
Gereken başlıklar (metni avukat yazmalı):

1. Veri sorumlusu kimliği ve iletişim (KVKK m.10 aydınlatma).
2. İşlenen veriler (§5 tablosu), amaçlar ve hukuki sebepler.
3. Reklam (AdMob/Google), mağazalar ve barındırma (Render, Frankfurt —
   yurt dışı aktarım; 7499 sonrası standart sözleşme bildirimi).
4. Saklama süreleri (kodda: olaylar 180, ham SSV 90, doğrulama olayı
   400 gün; mali kayıtlar yasal süre).
5. Haklar (KVKK m.11), rıza geri alma (ayarlardaki gizlilik seçenekleri).
6. Çocuklar (13 yaş altı hedeflenmiyor).
7. Hesap silme yolu.

Uygulama içi metinler: satın alma ekranındaki "Dijital içerik anında
teslim edilir; cayma hakkı yoktur" onayı ve KVKK rıza metni **insan
onayı** bekler.

---

## 8. Sandbox / staging test senaryoları

Her senaryo beyaz listedeki test oyuncusuyla (`LIVEOPS_GUIDE.md`) yapılır.

| # | Senaryo | Beklenen |
|---|---|---|
| R1 | Test reklamı izle (sandık hızlandırma) | `ad_sessions.status=granted`, sandık süresi kısalır |
| R2 | Aynı SSV geri çağrısını tekrar gönder | `outcome=duplicate`, ikinci ödül yok |
| R3 | Günlük sınırdan sonra reklam iste | `ad_not_eligible` (daily_limit) |
| R4 | Aktif PvP maçında reklam iste | `in_match` reddi; istemci reklamı açmaz |
| R5 | Acil kapatma | Reklam ve satış anında kapanır |
| P1 | Google lisans testi: elmas paketi | `granted`, elmas eklenir, ürün tüketilir (tekrar alınabilir) |
| P2 | Satın alma sırasında uygulamayı kapat | Açılışta kurtarılır, tek kez elmas |
| P3 | Bekleyen ödeme (yavaş test kartı) | Ödül yok → tamamlanınca verilir |
| P4 | İade (Play Console → sipariş iadesi) | RTDN → elmas geri alınır / borç |
| P5 | Başka hesapla aynı makbuz | `purchase_belongs_to_another_account` |
| P6 | Apple sandbox satın alma + iade | Aynı akış; bildirim Apple API'siyle doğrulanır |
| P7 | `starter_pack_1` ikinci kez | Katalogda görünmez / `limit_exceeded` |
| A1 | Rolsüz oyuncu yönetim ucu | 403 |
| A2 | Operator gerçek para bayrağı | 403; yalnız owner + açık onay |

## 9. Açma sırası (her adım açık onay ister)

1. Staging deploy + bu belgedeki R/P/A senaryoları.
2. Staging'de kozmetik mağaza (yalnız ücretsiz/ücretli elmasla, gerçek para yok).
3. Lisans testi / sandbox ile satın alma.
4. Üretim ortamı (ücretli plan) — ayrı karar.
5. Üretimde önce `whitelist`, sonra `rollout_percent` 5 → 25 → 100.
6. Gerçek reklam kimlikleri ve gerçek tahsilat en son.
