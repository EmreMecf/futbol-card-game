# Kaptan Akademisi — FTUE

- Yeni e-posta kaydında ve sosyal kullanıcı adıyla yeni hesap kurulurken cihazda hesap bazlı eğitim kaydı başlar; eski hesaplar zorunlu eğitime alınmaz.
- Router ilk ana sayfa açılışında bitmemiş akademiye yönlendirir. Davet bağlantıları korunur.
- 9 alıştırma: mevki, güç/kimya, pres, enerji, kontra, nadirlik, duvar, Legend, beraberlik ve serbest final hamlesi.
- V21 kart, maskot, enerji çubuğu ve butonlar kullanılır. Yanlış hamle tekrar denenir; gerçek kart/coin/MMR/XP değişmez.
- Ayarlar'dan yeniden oynama; yerel checkpoint. Cihazlar arası senkronizasyon bu değişiklikte yok.
- Bitince Botla Eğitime Devam düğmesi mevcut Maça Hazırlan ekranına geçer ve uygun olduğunda otomatik başlatır. İlk iki bot maçının sonuç ekranı bir sonraki öğreticiye yönlendirir. Sunucu 042 öğreticisi `tutorial_v1` ve eş zamanlı kurallar açıksa gerçek bot maçları sunulur. Bayraklar değiştirilmedi; eski maç kuralları veya ekonomi otomatik açılmadı.
- Alıştırma sabit örnek kartları kullanır; gerçek koleksiyon, sandık ve gelişim üzerinde işlem yapmaz. Bu ekranların tanıtımı rehber metnidir; sonraki iterasyonda bağlamsal interaktif adımlar eklenmelidir.
- Maliyetler eğitim kural sürümü 7'ye göre, taktik bonusları 021 SQL ile uyumludur. Alıştırmalar gerçek maç motoru değildir.
- CI: test/academy_lesson_test.dart; gerçek cihaz ve mağaza doğrulaması ayrıca yapılmalı.

- Ayarlar ekranındaki yeni düğme görsel referans (Windows golden) değişikliği oluşturur. Referanslar gerçek Windows render ile yeniden alınmalıdır.
