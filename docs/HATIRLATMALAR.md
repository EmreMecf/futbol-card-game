# Hatırlatmalar (telefon bildirimi)

Oyuncu uygulamadan çıkınca telefon kendi hatırlatmalarını kurar; dönünce hepsi silinir. Sunucu, Firebase, cihaz kimliği ya da ücret yoktur. Kod: `lib/features/reminders/`.

| Bildirim | Zamanı |
|---|---|
| Sandığın hazır! | Sayaç bittiği an |
| Enerjin doldu | Maç enerjisi 10 olduğu an |
| Günlük sandığın hazır | Alınabildiği ilk akşam 19:00 |
| Saha seni bekliyor | 3. gün 19:00 |
| Takımın seni özledi | 7. gün 19:00; sonra susar |

**Kurallar** (`reminder_plan.dart`): günde en fazla iki, arada en az üç saat, 22:00-10:00 arası sessiz. Metinlerde satış ve kaybetme korkusu yoktur. Sınırlar gösterilmiş bildirimleri de sayar: kurulan anlar hesaba özel saklanır, uygulama kaç kez açılırsa açılsın sayım sürer. Tercih de hesaba özeldir ve telefon izninden ayrıdır.

**İzin:** varsayılan kapalı. İlk sandık sayacı başlayınca sorulur; "Şimdi değil" denirse yedi gün sonra bir kez daha. Ayarlar > BİLDİRİM'den açılıp kapanır. Hesaptan çıkınca hatırlatmalar silinir.

**Sınırlar**
- Android'de tam zamanlı alarm izni istenmez; bildirim biraz geç gelebilir.
- Arkadaş daveti ve etkinlik duyurusu bu yolla gönderilemez; sunucudan bildirim (Firebase, Apple anahtarı) gerekir.
- Web sürümünde yoktur.

**Gerçek telefonda denenecek:** izin penceresi, sandık bildirimi, uygulama kapalıyken ve telefon yeniden başlayınca bildirim, bildirim simgesi.
