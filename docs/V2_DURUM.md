# V2 durumu

Son güncelleme: 23.12.2026. Dal: `feature/arena-v2` (yerel, GitHub'a gönderilmedi).

## Başlangıç noktası

- Yayımlanan 1.0.1: `cedfbe9`. Android AAB #6 ve iOS 98 aynı commit'ten üretildi.
  iOS çalışmasının yükleme adımı GitHub'da "failure" görünür; yapının TestFlight'a
  ulaştığını proje sahibi doğruladı. Yayımlandığı bilgisi proje sahibinin beyanıdır;
  23.12.2026'da App Store arama servisi henüz sonuç vermiyordu.
- Dalın tabanı `af3d4ab`: `cedfbe9` ve sonrasındaki 1.0.1 düzeltmeleri.

## Kapsam

| No | Özellik | Durum | Anahtar |
|---|---|---|---|
| A0 | Akademiden çıkış nedeni | Bitti | yok (yalnız kayıt) |
| 01 | Kısa Kaptan Akademisi | Kod ve yerel testler bitti; gerçek tarayıcı ve cihaz testi yok | `academy_v2`, kapalı |
| A1 | İlk hamle süresi, 24 saatte ilk maç, 10 dakikada ikinci maç, D1/D7 ayrımı | Başlamadı | |
| 02 | Maçın kırılma anı | Başlamadı | |
| 03 | Kaptanın Hamlesi (7 günlük soru) | Başlamadı | |
| A2 | Aramada antrenmana erken geçiş, kuyruk/bot çakışması | Başlamadı | |
| 04–07 | Etkinlik, albüm, rövanş, hareketli kart | Başlamadı | |
| 08–10 | Kulüp, turnuva, kariyer | Başlamadı | |

## A0 ve 01: denetim

- Atlayan, bot maçına geçen ve bitiren oyuncu aynı `-1` ile kaydediliyordu; huni raporu hepsini "bitirdi" sayıyordu.
- İlk derste bütün taktikler açıktı: tur taktikle kazanılınca ders yine tekrar isteniyordu.
- Kazanılan tur, ders hedefi tutmadığında kırmızı yazılıyordu.
- "Kartı Oyna" uzun listenin sonundaydı.

## A0 ve 01: yapılan

- Göç `095_academy_outcomes.sql`: ilk çıkış nedeni bir kez yazılır; olaylar tekilleştirilir. Eski `-1` kayıtları
  korunur, nedeni `unknown` olur. Eski uygulama değişmeden çalışır.
- Yönetim paneli, Yeni oyuncu hunisi: çıkış nedenleri ayrı tablo. Eski "Akademiyi bitirdi" adımı
  "Akademiden çıktı (atlayan dahil)" oldu; sayısı değişmedi.
- Kısa akademi: mevki, Pres, enerji, Kontra, sonra ipucusuz serbest hamle. "Botla dene" ve "Derslere devam et".
- İlk derste yalnız "Taktik Yok". Tur sonucu ile ders sonucu iki ayrı satır.
- Ana düğme altta sabit; liste çubuğun üstünde biter.
- Akademiden çıkınca adım korunur. Ayarlar → Kaptan Akademisi: 9 alıştırma, 8 rehber ve "Kaldığın yerden devam et".
- Hatasız yolda bota kadar 19 dokunuş gerekir (kod üzerinden sayıldı). Süre ölçülmedi.

## Kanıt (23.12.2026)

| Test | Sonuç |
|---|---|
| `scripts/db-testleri.sh`: temiz kurulum, kural testleri, maç sürerken yükseltme | Geçti; eskiden beri bilinen "ikinci kez uygulanamaz" uyarısı sürüyor |
| 094'ten 095'e, eski `-1` ve süren akademi kaydıyla | Geçti |
| Sunucu analiz + 128 test, ortak modeller 53 test | Geçti |
| Yerel gerçek sunucu: anahtar kapalı/açık, 5 eşzamanlı aynı olay, geçersiz istekler, yetkisiz istek | Geçti |
| Flutter analiz | Temiz |
| Flutter testleri | 1385 geçti, 45 atlandı, 29 kaldı |
| Kalan 29 test | Görsel karşılaştırma: `v21_collection` 7, `v21_inner` 17, `v21_rewards` 5. V2'den önce de aynı sayıda kalıyordu |
| Kısa akademi 320×568, 360×640, 390×844, 430×900; yazı 1,5 kata kadar; TR ve EN | Geçti |

**Çalıştırılmadı:** gerçek tarayıcıda uçtan uca test (kısa akademi için senaryo da yazılmadı), Android/iOS derlemesi, gerçek telefon, gerçek oyuncu testi, CI.

## Açık konular

- 1.0.1 yüklü ikinci bir cihazda, kısa akademiden çıkmış oyuncu yeniden akademiye yönlendirilir; oradan atlayabilir. Kayıp yok.
- Serbest hamlenin yarım kaldığı bilgisi yalnız o cihazda tutulur; başka cihaz 5. dersten açar.

## Geri alma

`feature_flags` içinde `academy_v2: false` olan yeni sürüm. Uygulama sonraki açılışta 1.0.1 akademisine döner; veri silinmez.

## Sıradaki

A1 ölçümü, ardından 02. İlk test: gerçek maç kaydında bir turu yeniden kurmaya yetecek bilgi var mı?
