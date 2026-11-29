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
| Analitik rızası | Veritabanında amaç tanımlı, arayüzde anahtar **yok**: olay kaydı henüz rızaya bağlanmadı. Hangi olayların rıza gerektirdiği hukuki karar |
| iOS ATT | İstenmiyor, `NSUserTrackingUsageDescription` yok: IDFA kullanılmaz (düşük eCPM). IDFA istenirse anahtar + AppTrackingTransparency + AdMob "IDFA açıklayıcı" mesajı |
| SKAdNetwork | Yalnız Google kimliği eklendi; yayın öncesi AdMob belgesindeki tam liste eklenmeli |
| iOS gizlilik bildirimi (`PrivacyInfo.xcprivacy`) | **Yok**, yayın öncesi eklenmeli |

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