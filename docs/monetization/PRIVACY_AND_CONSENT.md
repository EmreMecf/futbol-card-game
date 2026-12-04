# Gizlilik ve Rıza (065)

**Hukuki metinler taslaktır; yayından önce avukat onayı gerekir (BLOCKED:
insan onayı).** Aşağıdaki teknik altyapı hazır.

## Teknik durum

| Konu | Durum |
|---|---|
| Kişiselleştirilmiş reklam açık rızası | Ayarlar > Gizlilik; varsayılan **kapalı**; `user_privacy_consents` (değiştirilemez geçmiş, metin sürümü, kaynak, platform) |
| Reklam isteği | Rıza yoksa `AdRequest(nonPersonalizedAds: true)`; tercih sunucudan oturumla gelir |
| Google UMP (AEA/UK) | Her reklamdan önce `requestConsentInfoUpdate`; `canRequestAds()` false ise reklam istenmez; gerekiyorsa ayarlarda "Reklam gizlilik seçenekleri" düğmesi |
| UMP formunun açılışta güncellenmesi | **Yapılmadı**: Google her açılışta güncelleme önerir. Reklam açılınca eklenmeli (şimdi eklenirse reklam kapalıyken form görünebilir) |
| Analitik rızası (075) | Ayarlar > Gizlilik > Kullanım analitiği; varsayılan **kapalı**. Rıza yoksa reklam hunisi olayları oyuncuya bağlanmadan sayılır. Satın alma ve ödül kayıtları rızaya bağlı değil. Bu ayrım **hukukçu onayı** ister |
| iOS ATT | İstenmiyor, `NSUserTrackingUsageDescription` yok: IDFA kullanılmaz (düşük eCPM). IDFA istenirse anahtar + AppTrackingTransparency + AdMob "IDFA açıklayıcı" mesajı |
| SKAdNetwork | Google listesindeki 50 kimlik eklendi (29 Kasım 2026) |
| iOS gizlilik bildirimi (`PrivacyInfo.xcprivacy`) | **Taslak** eklendi; beyanlar doğrulanmalı |

## Eksik platform beyanları (yayından önce)

| Beyan | Durum | Not |
|---|---|---|
| Apple `PrivacyInfo.xcprivacy` | taslak eklendi | uygulamanın topladığı veri türleri; hukuk doğrulaması gerekir |
| App Store "Uygulama Gizliliği" | doldurulmadı | e-posta, kullanıcı kimliği, satın alma, reklam verisi, kullanım verisi |
| Google Play "Veri güvenliği" | doldurulmadı | aynı + hesap silme adresi (`/account-delete`) |
| Gizlilik politikası ve KVKK metni | yok | avukat |
| SKAdNetwork listesi / ATT kararı | liste eklendi (50) / karar yok | yayından önce güncelliği kontrol edilir |
| `app-ads.txt` | yok | yayıncı kimliği gerekir |

## Metin taslakları (onaylanmadı)

* Ayar açıklaması (`taslak-1`): "Kapalıyken reklamlar ilgi alanına göre
  seçilmez. İstediğin an değiştirebilirsin."
* KVKK aydınlatma metni ve gizlilik politikası: **yazılmadı** (avukat).
  Metin değişince `kPrivacyTextVersion` artırılır; eski rızalar eski sürümle
  kalır.

## Hukukçuya sorular

1. Açık rıza metni ve aydınlatma metni ayrı mı sunulmalı (parçalı rıza)?
2. Analitik olaylar meşru menfaat kapsamında mı, açık rıza mı gerekiyor?
3. 13 yaş altı hedeflenmiyor; yaş doğrulaması gerekli mi?
4. Saklama süreleri (olay 180, SSV 90, doğrulama 400 gün) uygun mu?