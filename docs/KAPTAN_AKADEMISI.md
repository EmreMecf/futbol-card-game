# Kaptan Akademisi — FTUE

- Yeni e-posta kaydında ve sosyal kullanıcı adıyla yeni hesap kurulurken cihazda hesap bazlı eğitim kaydı başlar; eski hesaplar zorunlu eğitime alınmaz.
- Router ilk ana sayfa açılışında bitmemiş akademiye yönlendirir. Davet bağlantıları korunur.
- 9 alıştırma: mevki, kart gücü, pres, enerji, kontra, nadirlik, duvar, Legend, beraberlik ve serbest final hamlesi.
- V21 kart, maskot, enerji çubuğu ve butonlar kullanılır. Yanlış hamle tekrar denenir; gerçek kart/coin/MMR/XP değişmez.
- Ayarlar'dan yeniden oynama; yerel checkpoint. 076 migration ve /match/academy ile sunucuda hesap bazlı, monoton checkpoint; bağlantı yoksa yerel kayıt kullanılır.
- Bitince Botla Eğitime Devam düğmesi mevcut Maça Hazırlan ekranına geçer ve uygun olduğunda otomatik başlatır. İlk iki bot maçının sonuç ekranı bir sonraki öğreticiye yönlendirir. Sunucu 042 öğreticisi `tutorial_v1` ve eş zamanlı kurallar açıksa gerçek bot maçları sunulur. 076 yalnız damgası staging olan izole futbol_card_staging veritabanında eş zamanlı kurallar zaten açıksa tutorial_v1 anahtarını açar; dereceli kurallar veya diğer ekonomi bayrakları değiştirilmez.
- 8 ek uygulamalı rehber modülü (koleksiyon, kadro, sandık, gelişim, görev/sezon, kozmetik, lig/arkadaş, emoji/reklam). Bunlar izole örnek işlemlerdir; gerçek kart, altın, satın alma veya arkadaş daveti değiştirmez.
- Maliyetler eğitim kural sürümü 7'ye göre, taktik bonusları 021 SQL ile uyumludur. Alıştırmalar gerçek maç motoru değildir.
- CI: test/academy_lesson_test.dart; gerçek cihaz ve mağaza doğrulaması ayrıca yapılmalı.

- Ayarlar ekranındaki yeni düğme görsel referans (Windows golden) değişikliği oluşturur. Referanslar gerçek Windows render ile yeniden alınmalıdır.

- 055 nedeniyle kimya eğitimi kaldırıldı. Gerçek tarayıcı E2E testi kayıt sonrası tüm 9 kart ve 8 rehber adımını oynar; sonra önceki akışa devam eder.
- 076 SQL testi yeni kullanıcı, bot, eski hesap, monoton ilerleme, terminal tamamlanma ve hesap izolasyonunu denetler.

- Her rehber modülünün sonunda gerçek ilgili ekranı açma seçeneği bulunur; gerçek işlemler kullanıcının kendi onayıyla yapılır. Üçüncü bot maçı sonucu sunucu tutorial durumunu kontrol eder, tamamlandıysa Sandıklar'a götürür.

- V2 (095, `academy_v2` anahtarı, varsayılan kapalı): dört derslik kısa akademi, serbest hamle ve çıkış nedeni kaydı. Ayrıntı: `docs/V2_DURUM.md`.
