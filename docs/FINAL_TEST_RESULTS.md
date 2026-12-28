# Test sonuçları (26.12.2026)

Dal: `fix/v2-genel-yayin-denetimi`. Windows 10, yerel PostgreSQL, geçici veritabanları. Fiziksel telefonda **hiçbir test yapılmadı**.

| Denetim | Sonuç | Durum |
|---|---|---|
| `flutter analyze`, sunucu analizi | Sorun yok | GEÇTİ |
| Flutter testleri | 2135 geçti, 54 atlandı, **29 kaldı** | KALDI (hepsi eski görsel referans) |
| Sunucu | 136 geçti | GEÇTİ |
| Ortak modeller | 53 geçti | GEÇTİ |
| Uygulama ile gerçek yerel sunucu | 10 geçti (biri önce eskimiş beklentiyle kaldı, güncellendi) | GEÇTİ |
| Veritabanı kuralları, boş kurulum, maç sürerken yükseltme | Geçti; 078 ikinci kez çalıştırılamaz uyarısı eskiden beri var | GEÇTİ |
| Yükseltme: 107 ve 110 kurulu veritabanından | Geçti | GEÇTİ |
| Yarış testleri: maç, ödül, ödeme, reklam | Geçti | GEÇTİ |
| Uçtan uca: `bot_e2e.mjs`, sunucu maç ortasında yeniden başlar | Hepsi geçti | GEÇTİ |
| Oyuncu simülasyonu | Aşağıda | GEÇTİ |
| Web yayın derlemesi | Derlendi | GEÇTİ |
| Android yayın derlemesi, iOS derlemesi, tarayıcı testi | Bu dal için çalışmadı | **ÇALIŞTIRILAMADI**: SDK, macOS ve chromedriver yok. Dal gönderilince Actions yapar |
| Gerçek satın alma, reklam, bildirim | Çalışmadı | **ÇALIŞTIRILMADI**: gerçek telefon ve mağaza gerekir |
| Kilit ekranı, arka plan, Wi-Fi/mobil geçişi | Yalnız sahte olaylarla | **TELEFONDA DOĞRULANMADI** |

## Önce hata, sonra düzeltme

Aşağıdakiler eski kodda çalıştırıldı ve **kaldı**, yeni kodda geçti:

- Kurtarılan siparişten sonraki ikinci bilinçli alış (iki yerine bir sipariş)
- İki cevabı kaybolan günün teklifi, 125 saniye bekleme ("harcanmadı" yazıyordu)
- Mağaza onayı hata verince satın alma: beş test

Teklif kimliği, gece yarısı ve cihaza yazma hatası testleri yeni yapıya bağlı olduğu için eski kodda çalıştırılamadı.

## İstenen kabul koşulu

"Sunucu tamamlar, iki cevap kaybolur, oyuncu 125 saniye bekler": **tek paket, tek kesinti, doğru mesaj**. Sahte saatle geçti.
Gerçek sunucuda: üç hızlı istekte tek kesinti; sunucu yeniden başladıktan sonra sipariş bulundu; eski fiyatlı istekte altın 5.000 kaldı.

## Eklenen testler

- `pack_order_recovery_test.dart`: 9 yeni ya da yeniden yazılan test
- `purchase_test.dart`: 7 yeni test
- `125_daily_offer_identity_test.sql`, `126_retention_measure_test.sql`
- `bot_e2e.mjs`: günün teklifi (3 kontrol) ve kart sızıntısı
- `api_integration_test.dart`: başlangıç paketi ikinci kez kart vermez

## Atlanan testler

Yerelde 54, CI'da 93 test atlanır. Hiçbiri kritik kuralı tek başına korumaz.

| Tür | Yerel | Neden | Nasıl çalışır |
|---|---|---|---|
| Referans resmi hiç olmayan ekran boyutları (günlük ana sayfa, ana sayfa, koleksiyon) | 45 | Resim yok; yalnız taşma denetlenir ve o bölüm geçer | `V21_TUM_GOLDEN=1`, önce resim üretilmeli |
| Yerel sunucu isteyenler | 9 | 8080'de sunucu yok | Sunucu açılır, `flutter test test/api_integration_test.dart test/match_history_integration_test.dart`. **Bu denetimde açılıp çalıştırıldı, geçti** |
| Görsel karşılaştırmalar (yalnız CI'da atlanır) | 0 | Yazı çizimi Linux'ta farklı | Windows'ta kendiliğinden çalışır |

Yeşil CI bu nedenle 29 ekranın görünüşünü kanıtlamaz.

## Yapay oyuncular (SENTETİK)

| Bölüm | Sonuç |
|---|---|
| 100 kayıt | Hepsi geçerli kadroyla başladı |
| 100 paket; cevap kayıp, sipariş çift | 100 tek kesinti |
| 100 iptal, eşleşmeyle yarışır | Kuyrukta kalan yok |
| 60 oyuncu maçı, her birinde bir kopma | 60 bitti, kopan herkes döndü |
| 60 kötü bağlantılı arama | En uzun 18 saniye |
| 100 dönen oyuncu | Varlıkları aynı |

100 kişilik ilk çalıştırmada kötü bağlantı bölümü **kaldı** (65 saniye). Neden ürün değildi: oyuncu maçı bölümünü atlamıştım ve
Günün Maçı ilk maçtan önce kapalıdır (`409 daily_match_closed`). 30 kişiyle aynı atlama yinelenip neden kaydedildi; bölüm
eklenince geçti. Betik artık nedeni yazar.

Bu çalıştırmada bot maçı bölümü yoktu; bot maçları `bot_e2e.mjs` ile denendi.
