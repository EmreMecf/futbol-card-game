# Genel yayın öncesi son denetim (V2, 1.1.0)

Tarih: 26.12.2026. Dal: `fix/v2-genel-yayin-denetimi`. Taban: `main` `dc677e5` (incelenen son kayıt `f6aa03d` + paket oranları).
Üretime yazılmadı, yayın yapılmadı, gerçek ödeme ya da reklam kullanılmadı.

## Karar: 🟡 CONDITIONAL GO

Kapalı ya da iç test sürer. **Genel yayın için dört koşul var:**

1. Bu dal gönderilir ve GitHub Actions bütünüyle yeşil olur (Android, iOS, tarayıcı testi burada çalışmaz).
2. Mağazanın **deneme hesabıyla** (Google lisanslı test kullanıcısı, Apple Sandbox) bir elmas paketi gerçek telefonda alınır,
   elmas bir kez gelir ve aynı paket ikinci kez alınabilir. Ödeme akışı yalnız sahte mağazayla sınandı.
3. İki gerçek telefonda birer maç ve bir kopma denenir.
4. Üretimin güncel yedeği alınır ve açılabildiği görülür.

Bunlar tamamlanmadan genel yayın onayı verilmez.

**28.12.2026:** proje sahibi mağazada ve maçta sorun görmediğini bildirdi. Bu dal o sırada gönderilmemişti; deneme bu dalın
düzeltmelerini kapsamaz. Deneme satın alması yapılıp yapılmadığı ayrıca belirtilmedi.

## 1. Bulgular

| # | Bulgu | Yer | Kök neden | Oyuncuya etkisi | Öncelik | Durum |
|---|---|---|---|---|---|---|
| 1 | Günün teklifi gece yarısı değişince yeni paket sessizce alınıyor | `buy_daily_offer` (044), `store_view_model.dart` | İstek hangi teklifin görüldüğünü söylemiyordu | 375 altınlık paketi görüp 3.000 altın ödeyebilir | P0 | Düzeltildi (125) |
| 2 | Alış tamamlandığı hâlde "altının harcanmadı" yazıyor | `store_view_model.dart` | Kanıt, mağaza açılırken yüklenen eski "bugün alındı" bilgisiydi | Yanlış bilgi; paketini göremez | P0 | Düzeltildi |
| 3 | Kurtarılan siparişten sonraki alış, eski paketi yeniden gösteriyor | `once_operation.dart` | Biten anahtar cihazdan siliniyor, bellekte kalıyordu | İkinci paketi alamaz | P0 | Düzeltildi |
| 4 | Mağaza onayı hata verince satın alma ekranı kilitleniyor | `purchase_controller.dart` | `completePurchase` hatası yakalanmıyordu; ödül ile onay tek adımdı | Düğmeler sürekli meşgul; aynı anda gelen öteki ödeme teslim edilmez | P0 | Düzeltildi |
| 5 | Tüketilemeyen Android paketi başarılı sayılıyor | `store_client_iap.dart` | Başarısız `consumePurchase` bildirilmiyordu | Uygulama yeniden açılana dek aynı paketi alamaz | P1 | Düzeltildi |
| 6 | Onay bekleyen ödeme bütün mağazayı kilitliyor | `purchase_controller.dart` | Bekleyen ürün "işleniyor" sayılıyordu | Günlerce başka paket alamaz | P1 | Düzeltildi |
| 7 | Mağaza sorgusu hata verince ekran "yükleniyor"da kalıyor | `purchase_controller.dart` | Hata yakalanmıyordu | Mağaza açılmaz | P1 | Düzeltildi |
| 8 | Cihaza yazılamayan sipariş kaydı kayboluyor; eş zamanlı iki kayıt birbirini eziyor | `pending_operations.dart` | Oku-değiştir-yaz sıraya konmamıştı, yazma sonucu denetlenmiyordu | Nadir: yarım sipariş unutulur | P1 | Düzeltildi |
| 9 | Paneldeki D1/D7 test hesaplarını sayıyor, günü UTC'ye göre bölüyor | `_retention` (067) | Huniden (117) farklı kural | Yanlış karar verdirir | P2 | Düzeltildi (126) |
| 10 | Sunucu yeni sürüme geçerken süren isteği yarıda kesiyor | `server/bin/server.dart` | Yalnız SIGINT dinleniyordu; Render SIGTERM gönderir | Yayın anında cevabı kaybolur | P2 | Düzeltildi; gerçek SIGTERM **denenmedi** (Windows desteklemez) |
| 11 | Başlangıç paketi entegrasyon testi eski davranışı bekliyor | `test/api_integration_test.dart` | Test hep atlandığı için 094'ten beri fark edilmemiş | Yok | P3 | Düzeltildi |
| 12 | Yaklaşık 29 kart resminin kenarında komşu resimden ince artık var | `assets/v21/characters` (ör. c011, c053, c127, c251) | Resimler tek sayfadan kesilmiş | Küçük görüntü kusuru | P3 | **Açık**; resimlere onaysız dokunulmadı |
| 13 | Şifre sıfırlama yok | - | E-posta hizmeti yok | Şifresini unutan destek e-postasına kalır | P1 | **Açık** |
| 14 | Çökme takibi yok | - | Hizmet seçilmedi | Telefonda çöken oyunu biz göremeyiz | P1 | **Açık** |

## 2. Özel olarak istenen denetimler

- **Rakip ve bot eşikleri:** dereceli bot sabit 12 saniye değil, 11-18 saniye arasında rastgele gelir (ölçülen 13). Günün Maçı 20
  saniye gerçek rakip arar, sonra bot verir (ölçülen 20).
- **Botun haksız bilgisi yok:** bot işlevleri yalnız kendi elini ve enerjisini okur. Oyuncunun seçtiği karta bakmaz.
- **Seçilen kart sızmıyor:** gerçek oyuncu maçında, tur açılmadan verilen 10 sunucu cevabında rakibin kartı yoktu.
- **Reklam:** maç sürerken, yüklenirken maç başlarsa, arka planda ya da hesap değişince açılmaz; ödül bir kez verilir. Açılamayan
  reklam oyunu durdurmaz. Sıklık değiştirilmedi. Mağaza yapısında deneme satın alma kapalı, yalnız staging ile açılabilir.
- **550 kart:** 550 ayrı resim; eksik, kopya ya da benzer yok. 67 kalecinin hepsi eldivenli; öteki 483 kartta kaleci
  görünümü yok. Güç aralıkları seviyeler arasında çakışmıyor (Bronz 45-62, Gümüş 63-74, Altın 75-85, Elmas 86-92,
  Efsane 94-99). Resim başına ortalama 25 KB. Yanlış mevkide kart bulunmadı.

## 3. Yirmi dokuz görsel karşılaştırma

Aynı 29 test önce ve sonra kaldı. Her gruptan örnek yan yana konup gözle bakıldı. **Hepsi eski referans; ekran bozulması görülmedi.**

| Ekran | Test | Değişen | Kaynak |
|---|---|---|---|
| Koleksiyon | 7 | Arama kutusu yazısı "Futbolcu ara" oldu | `02dd38b` |
| Profil | 7 | "Avatar değiştir" düğmesi eklendi, altı aşağı kaydı | `9ee54c5` |
| Ayarlar | 7 | Ses düğmeleri açıldı; "Kaptan Akademisi" düğmesi eklendi | `ad5d7bb` ve sonrası |
| Envanter (tablet) | 3 | Sezon 1 çerçevesinin yeni çizimi | `fc9300b` |
| Paket özeti | 5 | "Kartını paylaş" düğmesi eklendi | `0215f51` |

Referanslar yenilenmedi. Yenilenene kadar bu ekranlarda gerçek bir bozulma da "zaten kalıyordu" denip kaçabilir; önerim
yan yana resimlere bakıp onay vermen.

## 4. Performans (yalnız ölçülenler)

Tek bilgisayar; istemci, sunucu ve veritabanı dört çekirdeği paylaştı. Yük testi değildir ve önceki sürümle karşılaştırılmadı.

| Ölçüm | Sonuç |
|---|---|
| Paket açma, 100 oyuncu | ortanca 28 ms, %95'i 64 ms altında |
| Oyuncu maçı istekleri, 60 oyuncu | ortanca 31 ms, %95'i 583 ms altında |
| Kayıt, sekiz eş zamanlı | ortanca 1,5 sn (parola şifreleme sunucunun tek iş parçacığını tutar) |
| Web ana kod dosyası | 4,8 MB; sıkıştırılmış 1,4 MB |

**Ölçülmedi:** telefonda açılış süresi, kare hızı, bellek, pil, ısınma, Android ve iOS paket boyutu. Telefon gerekir.
Toplu reklamla kayıt gelirse parola şifreleme maçları da yavaşlatır; büyük kampanyadan önce ele alınmalı.

## 5. Kalan riskler

1. Gerçek satın alma, gerçek reklam ve gerçek bildirim hiç uçtan uca denenmedi.
2. Şifre sıfırlama ve çökme takibi yok.
3. Yedekler 3 gün geriye gider; her yayından önce elle dışa aktarma gerekir.
4. Oyun uçlarında istek sınırı, uygulamada zorunlu güncelleme yok.
5. Anahtar göndermeyen eski uygulama (1.0.1) cevabı kaybolan paketi iki kez alabilir. Engellenmedi.
6. Mağaza onayı kapanmadan uygulama kapanırsa tamamlama bir sonraki açılışa kalır. Ödül iki kez verilmez.
7. Canlı anahtarların değeri (ör. `daily_shop`) buradan okunamaz.
8. `fix/legacy-tutorial-power-2512` ve `fix/v2-session-retry-2512` 25.12.2026'da birleştirildi (istek 19 ve 18); dallar silinebilir.

Düzeltmeler: [FINAL_BUG_FIX_REPORT.md](FINAL_BUG_FIX_REPORT.md) · Testler: [FINAL_TEST_RESULTS.md](FINAL_TEST_RESULTS.md) ·
Ekonomi ve tutma: [PLAYER_RETENTION_ANALYSIS.md](PLAYER_RETENTION_ANALYSIS.md) · Yayın: [FINAL_RELEASE_CHECKLIST.md](FINAL_RELEASE_CHECKLIST.md)
