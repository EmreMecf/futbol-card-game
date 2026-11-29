# Yayın Kontrol Listesi (Monetizasyon)

Hukuki ve mali maddeler bilgi amaçlıdır; avukat ve SMMM ile doğrulanmalı.
Konsol adımları: STAGING_AND_RELEASE_SETUP.md.

## Yayın engelleri

- [ ] **Hesap silme** (Apple ve Google zorunlu) — kodda yok
- [ ] Mağaza hesapları, anahtarlar, AdMob (**BLOCKED: hesap**)
- [ ] KVKK / gizlilik / mesafeli satış metinleri (**insan onayı**)
- [ ] Android release derlemesi CI'da yeşil (yeni lint ayarı doğrulanmadı)
- [ ] iOS derlemesi (bu ortamda yapılamadı)

## Ödüllü reklam

- [x] Sunucu SSV doğrulaması, tekil işlem, günlük tavan (3), maç koruması iki tarafta
- [x] Ödül: stil puanı (yalnız kozmetik) ve sandık süresi; altın/elmas yok
- [x] Ayarlar > Gizlilik: kişiselleştirme rızası, UMP seçenekleri
- [ ] AdMob birimleri, SSV adresi, engellenen kategoriler, app-ads.txt
- [ ] `PrivacyInfo.xcprivacy`, tam SKAdNetwork listesi, ATT kararı
- [ ] UMP'nin her açılışta güncellenmesi (reklam açılırken)
- [ ] Gerçek cihazda test reklamı + SSV

## Satın alma

- [x] Sunucu doğrulaması, iade (tam/kısmi/geri alma), onay kuyruğu, mutabakat
- [x] Test sağlayıcı üretimde açılamaz
- [x] Ücretli elmas yalnız kozmetik (fonksiyon listesi testle sabit)
- [ ] Apple bildirim imzası (x5c) doğrulaması (karar bugün API sorgusuyla)
- [ ] Google/Apple ürünleri ve anahtarları; sandbox senaryoları
- [ ] 20/B istisna belgesi, Apple Small Business Program

## Her yayında

- [ ] `flutter analyze`, `flutter test`, `dart test` (server), DB testleri,
      geçmiş veri ve eşzamanlılık testleri yeşil
- [ ] `monetization_config()` üretimde varsayılan kapalı
- [ ] Acil kapatma denendi (staging)
