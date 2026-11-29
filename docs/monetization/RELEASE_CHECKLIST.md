# Yayın Kontrol Listesi (Monetizasyon)

Hukuki ve mali maddeler bilgi amaçlıdır; avukat ve SMMM ile doğrulanmalı.
Konsol adımları: STAGING_AND_RELEASE_SETUP.md.

## Yayın engelleri

- [x] Hesap silme (uygulama + `/account-delete`)
- [ ] Hesap silme: destek e-postası, saklama süreleri metni, Apple jeton iptali
- [ ] Staging / üretim veritabanı damgası (`app_environment`) — damgasız test sağlayıcılı sunucu açılmaz
- [ ] Mağaza hesapları, anahtarlar, AdMob (**BLOCKED: hesap**)
- [ ] KVKK / gizlilik / mesafeli satış metinleri (**insan onayı**)
- [ ] Android release derlemesi CI'da yeşil (63b07a5..17cc3db KIRMIZI; kanıtlı lint ayarına dönüldü, push edilip doğrulanmalı)
- [ ] AAB üretimi (CI yalnız APK üretiyor)
- [ ] iOS derlemesi (bu ortamda yapılamadı)

## Ödüllü reklam

- [x] Sunucu SSV doğrulaması, tekil işlem, günlük tavan (3), maç koruması iki tarafta
- [x] Ödül: stil puanı (yalnız kozmetik) ve sandık süresi; altın/elmas yok
- [x] Ayarlar > Gizlilik: kişiselleştirme rızası, UMP seçenekleri
- [ ] AdMob birimleri, SSV adresi, engellenen kategoriler, app-ads.txt
- [x] `PrivacyInfo.xcprivacy` (taslak) ve SKAdNetwork listesi
- [ ] Gizlilik beyanlarının doğrulanması, ATT kararı
- [ ] UMP'nin her açılışta güncellenmesi (reklam açılırken)
- [ ] Gerçek cihazda test reklamı + SSV

## Satın alma

- [x] Sunucu doğrulaması, iade (tam/kısmi/geri alma), onay kuyruğu, mutabakat
- [x] Test sağlayıcı üretimde açılamaz
- [x] Ücretli elmas yalnız kozmetik (fonksiyon listesi testle sabit)
- [x] Apple bildirim imzası ve sertifika zinciri (sahte test zinciriyle; Apple sandbox bildirimiyle denenmedi; OCSP yok)
- [ ] Google/Apple ürünleri ve anahtarları; sandbox senaryoları
- [ ] 20/B istisna belgesi, Apple Small Business Program

## Her yayında

- [ ] `flutter analyze`, `flutter test`, `dart test` (server), DB testleri,
      geçmiş veri ve eşzamanlılık testleri yeşil
- [ ] `monetization_config()` üretimde varsayılan kapalı
- [ ] Acil kapatma denendi (staging)
