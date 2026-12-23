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
| A1 | İlk hamle süresi, 24 saatte ilk maç, 10 dakikada ikinci maç, D1/D7 ayrımı | Kod ve yerel testler bitti | yok (yalnız kayıt ve rapor) |
| 02 | Maçın kırılma anı | Kod ve yerel testler bitti; gerçek tarayıcı ve cihaz testi yok | `turning_point_v1`, kapalı |
| 03 | Kaptanın Hamlesi (7 günlük soru) | Kod ve yerel testler bitti; gerçek tarayıcı ve cihaz testi yok | `captain_daily_v1`, kapalı |
| A2 | Kuyruk çakışması düzeltmesi | Kod ve yerel testler bitti | yok (hata düzeltmesi) |
| A2 | Aramada antrenmana erken geçiş deneyi | Kod ve yerel testler bitti; gerçek tarayıcı ve cihaz testi yok | `early_training_v1`, kapalı |
| 04 | Hafta sonu etkinliği: Bronz Kupası | Kod ve yerel testler bitti; gerçek tarayıcı ve cihaz testi yok | `weekend_cup_v1`, kapalı |
| 05 | Koleksiyon albümleri ve profil vitrini | Kod ve yerel testler bitti; gerçek tarayıcı ve cihaz testi yok | `albums_v1`, kapalı |
| 06 | Dostluk maçı rövanşı ve üç maçlık seri | Kod ve yerel testler bitti; gerçek tarayıcı ve cihaz testi yok | `friend_rematch_v1`, kapalı |
| 07 | Hareketli kart görünümleri | Başlamadı | |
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

## A1: denetim

- Uygulamanın açıldığı günler hiç kaydedilmiyordu; D1/D7 yalnız maçtan hesaplanıyor, öğretici maçı da sayılıyordu.
- Günler sunucu saatine göreydi, Türkiye saatine göre değil.
- Teslim olan ve hamle yapmayan oyuncu "maç bitirdi" sayılıyordu.
- Deneme hesaplarını rapordan çıkarmanın yolu yoktu.
- 095'in ilk hâli akademi olaylarını izin sormadan oyuncuya bağlıyordu. Gizlilik metni izin şartı koyuyor; düzeltildi.

## A1: yapılan

- Göç `096_first_session_metrics.sql` ve yönetim panelinde Yeni oyuncu hunisi → "İlk oturum ve geri dönüş".
- Her satırda pay, payda ve tarih aralığı var. Süre **kayıttan** başlar; kayıttan önceki bölüm ölçülmez.
- "Maç bitirdi": öğretici dışı maç bitti ve oyuncu terk etmedi. Teslim, hamle yapmama ve rakibin bırakması ayrı tabloda.
- D1/D7 yalnız günü tamamen dolmuş oyuncularla hesaplanır. Botlar, yöneticiler ve ölçüm dışı hesaplar sayılmaz.
- Oyuncu ayrıntısında "Ölçüm dışı bırak" düğmesi: deneme hesaplarını raporlardan çıkarır, işlem denetim kaydına yazılır.
- Uygulama açılış günü ve akademi adımları yalnız analitiğe izin verenlerden tutulur; 180 gün sonra, izin geri alınınca
  ya da hesap silinince silinir.

**Sınır:** analitik izni varsayılan olarak kapalı. Bu yüzden "uygulamayı yeniden açtı" oranının paydası küçük kalır ve
bütün oyuncuları temsil etmez. "Maç bitirdi" oranı bütün oyuncularla hesaplanır. Maç bitirme ölçümünün izne bağlı
olmaması, oyunun çalışması için zaten tutulan maç kaydına dayanır; aydınlatma metnini onaylayacak hukukçu bunu da görmeli.

## 02: denetim ve yapılan

- Turu yeniden kurmak için gereken her şey kayıtlıydı: hamleler, taktikler, eldeki kartlar. Enerji kurallardan yeniden hesaplanır.
- Göç `097_turning_point.sql`: önce başka hamleyle kazanılabilecek turlar, sonra masadaki kart sayısı, sonra maçın sonuna yakınlık.
- Sonuç ekranında "YENİ MAÇ" düğmesinin altında iki cümle ve "BAŞKA HAMLE DENE". Hesabı sunucu maçın kendi kurallarıyla yapar.
- Rakibin yalnız o turda açtığı kart ve taktik gösterilir. Kayıt eksik ya da tutarsızsa panel hiç çizilmez.
- Öğretici maçında yok. Puan, kart, ödül ve maç kaydı değişmez.
- Ölçüm: gösterim ve deneme için oyuncu bilgisi içermeyen günlük sayaç (`feature_counters`). Tablosu 098 ile
  Yeni oyuncu hunisi → "Yeni özelliklerin kullanımı" bölümüne eklendi.

## 03: denetim ve yapılan

- Günlük soru, deneme kaydı ve giriş noktası yoktu. Türkiye günü (096), sayaç (097) ve taktik işlevleri hazırdı; yeniden kullanıldı.
- Göç `098_captain_question.sql`: 14 soru gün sırasıyla döner, herkese aynı soru çıkar. Oyuncunun dizisi 7 yanıtta biter.
- Ana sayfada günlük sandığın altında şerit; ilk öğretici dışı maçtan önce görünmez. Soru ekranı: isteğe bağlı ipucu,
  hesaplı açıklama, sınırsız ücretsiz tekrar. Reklam, ödül, puan yok.
- Günü sunucu belirler. Deneme başladığı güne yazılır; ertesi günün sonuna kadar yanıtlanabilir. Kaçırılan gün ilerlemeyi silmez.
- İlk yanıt değişmez; aynı anda gelen yanıtlardan yalnız biri "ilk" sayılır. Hesap silinince kayıt da silinir.
- Doğru yanıt, elden çıkabilecek en iyi sonuçtur; bir soruda en iyi sonuç beraberliktir.
- Sınır: 14 günden uzun ara veren oyuncu aynı soruyu yeniden görebilir. Soruda rakibin hamlesi açıktır; ekranda yazar.

## A2: denetim ve yapılan

- **Bulunan hata 1 (yayındaki 1.0.1 sunucusunda da var):** iptal, eşleşmeyle aynı ana denk gelirse sunucu "iptal edildi" diyor, maç sürüyordu.
- **Bulunan hata 2 (yayındaki 1.0.1 sunucusunda da var):** antrenman ya da öğretici, eşleşmeyle aynı ana denk gelirse oyuncunun iki süren maçı oluyordu.
- İkisi de ayrı veritabanı bağlantılarıyla yeniden üretildi. Göç `099_queue_race_early_training.sql` düzeltir: istekler eşleştirme
  kilidini alır, süren maçı kilitten sonra sorar. Süren maç varsa oyuncu ona gider.
- Uygulama: yoldaki arama isteğinin cevabı gelmeden iptal ya da antrenman gönderilmez; yoksa geç işlenen istek oyuncuyu yeniden kuyruğa sokuyordu.
- Aramadan antrenmana geçiş tek istek oldu; antrenman kurulamazsa arama sürer.
- Deney `early_training_v1`: oyuncuların kimliğe bağlı sabit yarısı "Botla antrenman" düğmesini 20 yerine 8. saniyede görür.
  Kuyruktan yalnız oyuncu düğmeye basınca çıkılır. Kuyruğa giren her arama grubuyla sayılır; hemen eşleşen arama kuyruğa girmediği için sayılmaz.
  `training_mode` kapalıysa düğme iki grupta da çıkmaz.
- İki hatanın düzeltmesi `main` dalına da eklendi (`095_queue_race_fix.sql`). Göçler dosya adıyla izlendiği için V2'nin 095'iyle
  çakışmaz; V2'nin 099'u aynı işlevleri deney sayaçlarıyla yeniden yazar.
- Denetlenmeyen konu: `bots_v1` anahtarı açıksa dereceli arama belli süre sonra oyuncuya sormadan bot verir (041'den beri). Üretimdeki değeri
  buradan görülmedi; "onaysız bot yok" kuralı için kapalı olmalı.

## 04: denetim ve yapılan

- Etkinlik, turnuva ya da zamanlı içerik yoktu. Bot rakip (041), ödülsüz maç bitişi (041), eşleştirme kilidi (099), sayaç (097) ve
  profildeki başarımlar hazırdı; yeniden kullanıldı. Yeni maç motoru, ekonomi ya da canlı eşleşme sırası yok.
- Göç `100_weekend_cup.sql`: cumartesi 00:00 – pazartesi 00:00 (Türkiye saati), üç bölüm (bronz, gümüş, altın kartlar).
- İki taraf aynı 11 hazır kartla oynar. Kadro o hafta sonu herkeste aynıdır, her hafta değişir. Kartlar botun üstünde durur;
  oyuncunun koleksiyonu, kadrosu, puanı, enerjisi ve sandıkları değişmez. Seviye bonusu yoktur.
- Kazanan sıradaki bölüme geçer; kaybeden ya da berabere kalan aynı bölümü ücretsiz tekrarlar.
- Süre bitmeden başlatılan maç, sonra bitse de sayılır. Yarım maç ana sayfadan ve kupa ekranından sürdürülür.
- Rozet "Bronz Kupası" bir kez kazanılır, profildeki başarımlarda görünür. Anahtar kapansa da kazanılmış rozet durur.
- Kupa maçının sonunda zorunlu reklam gösterilmez.
- Sınır: maç kaydında türü "antrenman"dır; ilk maç ve davet ölçümlerinde bota karşı antrenmanla birlikte sayılır.
- Sınır: rozet başka oyuncuların gördüğü profilde yoktur. Bota karşı kazanma oranı ölçülmedi.

## 05: denetim ve yapılan

- Albüm ya da vitrin yoktu. Açık profil "en güçlü 3 kartı" kendiliğinden gösteriyordu. Oyuncu kimliği `cards.id`'dir;
  `characters` tablosu hiçbir karta bağlı değil. Katalogda aynı adlı iki oyuncu yok.
- Göç `101_albums.sql`: kaleci, orta saha ve forvet için 6'şar belirli oyuncu (4 bronz, 2 gümüş).
- İlerleme ayrı tabloda tutulmaz; eldeki kartlar, oyuncu ilerlemesi, kart devirleri ve görevde eritilen kartlardan hesaplanır.
  Eski sahiplik bu yüzden taşınmadan sayılır ve bir kez alınan oyuncu albümden düşmez. Kopya, seviye ve görünüm ilerleme sağlamaz.
- Eksik oyuncuların çıkabildiği sandık, paket ve görevler canlı ayarlardan okunur; kapalı olan kaynak gösterilmez.
- Vitrin isteğe bağlıdır: en fazla 3 farklı oyuncu, yalnız şu an sahip olunan kartlar. Vitrin seçen oyuncunun açık profilinde
  "en güçlü kartları" yerine vitrini görünür. Hesap silinince vitrin de silinir.
- Set tamamlamanın ödülü yoktur; albüm ekranı reklam göstermez.
- Ulaşılabilirlik (gerçek oranlarla 1500 oyuncu benzetimi, maçların yarısı kazanılır): ilk set ortanca 28, ikinci 45, üçüncü 71
  sandıkta biter; oyuncuların %90'ı üç seti 124 sandıkta bitirir. Paketler ve mevki koruması hesaba katılmadı.
- Sınır: sahiplik kaydı bırakmadan silinen kart (ör. yönetici elle silerse) albümde sayılmaz.

## 06: denetim ve yapılan

- Özel oda (047), arkadaşı çağırma (058) ve ödülsüz maç bitişi vardı. Maçtan sonra yeniden oynamak için yeni oda ve kod
  gerekiyordu; seri kaydı yoktu.
- Göç `102_friend_rematch.sql`: rövanş aynı odada kurulur, bir odada en fazla üç maç oynanır.
- Çift onay: biri ister, öteki 60 saniye içinde kabul eder. İkisi aynı anda isterse tek maç kurulur. İki tarafın o anki
  etkin kadrosu kullanılır.
- İstek maçtan sonraki 5 dakikada yapılabilir. Ret, vazgeçme ya da ekrandan ayrılma o maçın rövanşını kapatır; cevapsız
  kalan istek yeniden gönderilebilir.
- Bağlantı: son 15 saniyede ekranda görülmeyen oyuncunun isteği kabul edilemez; dönünce istek kaldığı yerden sürer.
- Maç her zamanki dostluk maçıdır: puan, altın, sandık, enerji ve arkadaş daveti ilerlemesi değişmez.
- Panel sonuç ekranının altına sabittir; dostluk dışı maçlarda çizilmez. Rövanşa geçerken reklam gösterilmez.
- Bulunan sorun: yönlendirici, bir maçtan ötekine geçince eski maç ekranını koruyordu. Maç ekranı artık maç kimliğiyle ayrılır.
- Sınır: 1.0.1 kullanan rakip rövanşı göremez; isteyene "bu ekranda değil" yazılır.
- Sınır: uygulama açıkken sonuç ekranından ayrılmış oyuncuya ayrıca bildirim gitmez.

## Kanıt (23.12.2026)

| Test | Sonuç |
|---|---|
| `scripts/db-testleri.sh`: temiz kurulum, kural testleri, maç sürerken yükseltme | Geçti; eskiden beri bilinen "ikinci kez uygulanamaz" uyarısı sürüyor |
| 094'ten 095'e, eski `-1` ve süren akademi kaydıyla | Geçti |
| Sunucu analiz + 132 test, ortak modeller 53 test | Geçti |
| A1: gece yarısı, Türkiye günü, terk, izin, saklama süresi, yetki (096 testi) | Geçti |
| 02: gerçek kurallarla oynanan 40 rastgele maçta 80 kırılma anı kayıtla karşılaştırıldı; rakip eli sızmıyor, kayıt değişmiyor | Geçti |
| 02: yerel gerçek sunucuda iki hesapla tam maç; cevap 16 ms | Geçti |
| Yerel gerçek sunucu: anahtar kapalı/açık, 5 eşzamanlı aynı olay, geçersiz istekler, yetkisiz istek | Geçti |
| Flutter analiz | Temiz |
| 03: 14 sorunun her biri oyunun kendi işlevleriyle; gece yarısı, kaçırılan gün, dizi sonu, geçersiz istek (098 testi) | Geçti |
| 03: yerel gerçek sunucuda aynı anda 6 yanıt; yalnız biri "ilk" sayıldı | Geçti |
| 03: ekran 320×568, 430×932, 1280×800; yazı uygulama sınırı 1,2 kata kadar; TR ve EN; ekran okuyucu etiketleri | Geçti |
| A2: iptal, antrenman ve yeniden arama, eşleşmeyle aynı anda, ayrı bağlantılarla (`scripts/esz-zamanli-yaris-testi.sh`) | Düzeltmeden önce ilk ikisi kaldı, sonra üçü de geçti |
| 04: pencere sınırları, eşit kart, ilerleme, devam, süre sonrası bitiş, tek rozet, oyuncunun varlığının değişmemesi (100 testi) | Geçti |
| 04: aynı anda 6 "OYNA" ve canlı eşleşmeyle çakışma, ayrı bağlantılarla | Tek maç; geçti |
| 04: derlenmiş yerel sunucuda bota karşı baştan sona bir maç (57 sn, kayıp; aynı bölümde kaldı) | Geçti |
| 04: ekran 320×568, 430×932, 1280×800; TR ve EN; ana sayfada soru ve kupa şeridi birlikte bütün boyutlarda | Geçti |
| 05: kopya/seviye, eski sahiplik, elden çıkan kart, kaldırılan oyuncu, kaynaklar, vitrin kuralları, hesap silme (101 testi) | Geçti |
| 05: derlenmiş yerel sunucuda iki hesapla uçlar; envanter adresi hatası burada bulunup düzeltildi | Geçti |
| 05: aynı anda 6 vitrin kaydı, ayrı bağlantılarla | Tek vitrin kaldı; geçti |
| 05: ekran 320×568, 430×932, 1280×800; TR ve EN; Kartlarım'daki düğme 320×568 – 1920×1080 | Geçti |
| 06: çift onay, ret, süre aşımı, bağlantı kopması, seri sınırı, bozuk kadro, engel, varlıkların değişmemesi (102 testi) | Geçti |
| 06: iki taraf aynı anda, kabul ile vazgeçme aynı anda, rakip o an başka maça girerken; ayrı bağlantılarla | Hep tek maç; geçti |
| 06: derlenmiş yerel sunucuda iki hesapla üç maçlık seri (maçlar teslimle bitirildi), 16 saniyelik kopma ve dönüş | Geçti |
| 06: ekran 320×568, 430×932, 1280×800; 11 durum; TR ve EN | Geçti |
| Flutter testleri | 1474 geçti, 45 atlandı, 29 kaldı |
| Kalan 29 test | Görsel karşılaştırma: `v21_collection` 7, `v21_inner` 17, `v21_rewards` 5. V2'den önce de aynı sayıda kalıyordu |
| Kırılma anı 320×568, yazı 2 kat, İngilizce; ekran okuyucu etiketleri | Geçti |
| Kısa akademi 320×568, 360×640, 390×844, 430×900; yazı 1,5 kata kadar; TR ve EN | Geçti |

**Çalıştırılmadı:** gerçek tarayıcıda uçtan uca test (V2 için senaryo da yazılmadı), yönetim panelinin tarayıcıda açılması (yalnız betik söz dizimi denetlendi), Android/iOS derlemesi, gerçek telefon, gerçek oyuncu testi, CI.

## Açık konular

- 1.0.1 yüklü ikinci bir cihazda, kısa akademiden çıkmış oyuncu yeniden akademiye yönlendirilir; oradan atlayabilir. Kayıp yok.
- Serbest hamlenin yarım kaldığı bilgisi yalnız o cihazda tutulur; başka cihaz 5. dersten açar.

## Geri alma

`feature_flags` içinde `academy_v2`, `turning_point_v1`, `captain_daily_v1`, `early_training_v1`, `weekend_cup_v1`, `albums_v1` ya da `friend_rematch_v1` değeri `false` olan yeni sürüm. Akademi sonraki açılışta
1.0.1 biçimine döner, kırılma anı hiç görünmez; veri silinmez. A1 yalnız ek kayıt ve rapordur; sunucu eski sürüme
alınırsa tablolar durur, kayıt durur.

## Sıradaki

07 Hareketli kart görünümleri.
