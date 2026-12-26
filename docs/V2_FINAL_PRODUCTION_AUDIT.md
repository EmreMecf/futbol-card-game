# V2 (1.1.0) son üretim denetimi

Tarih: 25.12.2026. Dal: `fix/v2-final-production-stability`. Taban: `main` `b08af97`. Proje sahibinin isteğiyle doğrudan `main`e alındı;
hiçbir şey yayımlanmadı. Bütün denemeler bu bilgisayarda, geçici veritabanlarında yapıldı. Üretime yazılmadı; canlı
anahtarların bugünkü değeri buradan okunamaz.

**Karar: CONDITIONAL GO.** Koşullar 20. bölümde.

Durumlar: `PASS` denendi, geçti · `FIXED` hata doğrulandı ve düzeltildi · `FAILED` başarısız · `BLOCKED` burada
denenemez · `NOT VERIFIED` kanıt yok · `ALREADY FIXED` önceden düzelmiş.

## 1. Başlangıç durumu

- İstekte adı geçen `3833ff7` sonrasında `main`'e iki kayıt daha girmişti: karakter görselleri ve 550 kartlık katalog
  (göç 122). Çalışma en yeni hâl üzerinden yapıldı.
- `3833ff7` CI'ı yeşildi. `b08af97` CI'ı **kırmızıydı**: yükseltme denetimi. iOS derlemesi, Android derlemesi, Flutter,
  sunucu ve uçtan uca işleri geçmişti.
- Uygulanmış göçler: 001-122. 020 depoda yoktur.

## 2. Doğrulanan hatalar

| # | Bulgu | Öncelik | Durum |
|---|---|---|---|
| 1 | Günün Maçı yavaş ağda sonsuz arıyor | P0 | FIXED |
| 2 | Oyuncu çıktığı hâlde maç başlıyor (Günün Maçı ve dereceli) | P0 | FIXED |
| 3 | Cevabı kaybolan paket ikinci kez altın harcıyor | P0 | FIXED |
| 4 | Bildirim sınırı her açılışta sıfırlanıyor | P1 | FIXED |
| 5 | Yanlış uygulama sürümü bildiriliyor | P1 | FIXED (yalnız sürümsüz derlemede görülür) |
| 6 | Hesap değişince önceki hesabın satın alma mesajı görünüyor | P1 | FIXED |
| 7 | Reklam, durum değiştikten sonra açılıyor | P1 | FIXED |
| 8 | Günün Maçı kuralı gece yarısı değişiyor | P1 | FIXED |
| 9 | V2 geri alma betikleri eksik | P1 | FIXED |
| 10 | Ek: `main` CI'ı kırmızı (122'nin onaylı değişikliği veri kaybı sayılıyor) | P1 | FIXED |
| 11 | Ek: mağaza metni ve Apple yanıtı bot rakibi söylemiyor, kapalı kart korumasını vadediyor | P1 | FIXED (metin; konsola girilmeli) |
| 12 | Ek: panelde D1/D7'nin neyi saydığı yazmıyor | P2 | FIXED (yalnız etiket) |

## 3 ve 4. Dokuz sorunun kök nedeni ve çözümü

| # | Kök neden | Çözüm | Kanıt |
|---|---|---|---|
| 1 | Sunucu, 6 saniyeden seyrek yoklamada aramanın başlangıcını sıfırlıyordu; istemcide üst sınır yoktu | Başlangıç ve son görülme ayrıldı. Bekleme 20 saniye kaldı. İstemci en çok 60 saniye arar, bağlantı yoksa 20 saniyede söyler | Eski sunucu kodunda test kaldı: 6,5 sn aralıkta 65. saniyede hâlâ `queued`. Yenide geçiyor |
| 2 | İlk cevap beklenirken arama etkin sayılmıyordu; dereceli ekran arka plana geçişi dinlemiyordu | Arama düğmeye basınca etkin olur. Arka plana geçince iptal cevap beklenmeden gider. Kurulmuş maç varsa oyuncu dönünce girer | Gecikmeli cevap, 20 kez ara-bırak, iptal ile eşleşmenin yarışı testleri |
| 3 | Sipariş anahtarı yalnız bellekteydi; ekran yenilenince yeni anahtar üretiliyordu | Anahtar oyuncuya özel, kalıcı saklanır (24 saat). Mağaza açılınca sipariş `GET /api/game/packs/<slug>/order` ile sorulur, "sipariş kontrol ediliyor" gösterilir | 12 test; gerçek sunucuda 100 siparişte 100 tek kesinti |
| 4 | Yalnız ileri tarihli bildirimler sayılıyordu; gösterilmiş olan unutuluyordu | Kurulan anlar oyuncuya özel saklanır. Tercih izinden ayrıldı | Eski kodda "sık girip çıkan oyuncu" testi kaldı: 3 saat yerine 1,5 saat ara |
| 5 | Tanımsız derlemenin varsayılanı `1.0.0` idi | Varsayılan `1.1.0`. pubspec ile ayrılırsa CI durur | `test/app_version_test.dart` |
| 6 | Bekleyişlerden sonra yalnız hesap kimliğine bakılıyordu; mağaza olayının sahibi bilinmiyordu | Her bekleyişten sonra oturum denetlenir. Olay, satın almayı başlatan hesaba bağlanır. Teslim hiçbir durumda atlanmaz | 7 yeni testin 6'sı eski kodda kaldı; A→B→A dahil |
| 7 | Son denetim ile gösterim arasında sunucu cevabı bekleniyordu | Göstermeden hemen önce maç, ön plan, ekran, hesap ve izin yeniden denetlenir. Uygun değilse hak iade edilir | 8 yeni test |
| 8 | Eşleşme anındaki gün kullanılıyordu | Arama, oyuncunun gördüğü güne bağlıdır. Gün değişince arama biter ve yeni kural gösterilir | 23:59:30, 23:59:50, 23:59:59, 00:00:00, 00:00:05, 00:01:00 |
| 9 | `daily_match_pvp_v1` listelerde yoktu; geri dönüş betiği yoktu | Listelere girdi. Tek başına aç/kapat ve "önceki hâle dön" betikleri eklendi | Eski betik testte kaldı: `kapanmayan V2 anahtarı var`. Yenisi geçti |

3, 6 ve 7. sorunlarda bazı yeni testler eski kodda çalıştırılamadı, çünkü denedikleri yapı yoktu. Oralarda kök neden kod
okunarak doğrulandı.

## 5. Değiştirilen dosyalar

- **Sunucu:** `daily_match_routes.dart`, `game_routes.dart` (yeni sipariş sorgusu), `admin/web_assets.dart` (etiket).
- **Uygulama:** Günün Maçı araması, dereceli arama, mağaza ve sipariş kurtarma, hatırlatma, satın alma, reklam, sürüm.
- **Betikler:** `production-v2-ac.sql`, `production-v2-kapat.sql`, yeni `production-v2-geri-yukle.sql`,
  `production-gercek-rakip-ac.sql`, `production-gercek-rakip-kapat.sql`, `yukseltme-testi.sh`.
- **Metinler:** on dilde mağaza metni, Apple yanıtı, yayın adımları, bot ve hatırlatma belgeleri.

Tam liste: `git diff --stat b08af97..HEAD`.

## 6. Göçler

`123_daily_match_search_stability.sql`: yalnız arama işlevini değiştirir. Tablo ve oyuncu verisi değişmez. Yeniden
çalıştırılabilir. Eski uygulama (1.0.1 ve gün göndermeyen 1.1.0 yapıları) çalışmayı sürdürür. Eski göçlere dokunulmadı.

## 7. Eklenen regresyon testleri

53 Dart testi; `123_daily_match_search_test.sql`; `v2_flag_scripts_test.sql` (beş betiğin tamamı);
`tool/ekonomi/oyuncu_simulasyonu.mjs` (elle çalıştırılır, CI'da değildir).

## 8. Test sonuçları

| Denetim | Sonuç | Durum |
|---|---|---|
| `dart analyze` (uygulama, testler, sunucu) | Sorun yok | PASS |
| Flutter birim ve ekran testleri | 2119 geçti, 54 atlandı, **29 kaldı** | FAILED (aşağıda) |
| Sunucu testleri (WebSocket dahil) | 136 geçti | PASS |
| Ortak modeller | 53 geçti | PASS |
| Veritabanı: boş kurulum, kurallar, yeniden çalıştırma, maç sürerken yükseltme | Geçti; 078 yeniden çalıştırılamaz (eskiden beri) | PASS |
| Yükseltme: 107 ve 110 kurulu veritabanından | 16 denetim geçti | PASS |
| Eş zamanlılık: maç, eşleştirme, ödül | Geçti | PASS |
| Eş zamanlılık: ödeme ve reklam | 14 geçti, 0 kaldı | PASS |
| Gerçek sunucuyla uçtan uca (`bot_e2e.mjs`), sunucu maç ortasında yeniden başlar | Hepsi geçti | PASS |
| Web yayın derlemesi | Derlendi | PASS |
| Android yayın derlemesi | Bu dal için çalışmadı | BLOCKED (SDK yok; `main` gönderilince CI yapar) |
| iOS derlemesi | Bu dal için çalışmadı | BLOCKED (macOS gerekir; `main` gönderilince CI yapar) |
| Tarayıcıda uçtan uca test | Bu dal için çalışmadı | BLOCKED (chromedriver yok; `main` gönderilince CI yapar) |

**Kalan 29 test** görsel karşılaştırmadır: koleksiyon 7, envanter/profil/ayarlar 17, paket özeti 5. Aynı üç dosyada aynı
sayılar bu çalışmadan önce de kalıyordu. Kayıtlı görseller yenilenmedi ve testler silinmedi. CI görsel karşılaştırmayı
atladığı için yeşil CI bu 29 ekranın görünüşünü kanıtlamaz; gözle bakılmalıdır.

### 100'er yapay oyuncu (SENTETİK; gerçek oyuncu verisi değildir)

| Senaryo | Sonuç |
|---|---|
| 100 yeni oyuncu | 100'ü geçerli kadroyla başladı |
| 100 paket; cevap kayıp, sipariş çift | 100 tek kesinti, 500 kart bir kez |
| 100 iptal, eşleşmeyle yarışır | Kuyrukta kalan yok. İptalden önce eşleşen 96 oyuncunun hepsi maçını iptal cevabından öğrendi |
| 100 oyuncu maçı, her birinde bir oyuncu 8 saniye koptu | 100 maç bitti; kopan 100 oyuncu aynı maça döndü |
| 100 bot maçı | 100 bitti; robot 51 kazandı; ödül yalnız kazanana |
| 100 kötü bağlantılı arama (cevapların beşte biri kayıp) | Sonsuz arama yok; en uzun 36 saniye |
| 100 dönen oyuncu | Altın, puan ve kart sayısı aynı |

Sonunda: sunucu hatası 0, yinelenen ödeme 0, ödenmemiş ödül 0, kilitli kart 0, iki süren maç 0, eksi bakiye 0.

İlk denemede bot maçı bölümü iki nedenle yanıltıcıydı; ikisi de simülasyonun eksiğiydi. Altı robot hiç maç bitirmemişti ve
Günün Maçı ilk maçtan sonra açılır. Robot taktik kullanmıyordu ve hiç kazanamadı. Sıra ve robot düzeltilip bölümlerin
hepsi yeniden çalıştırıldı.

## 9. Çalıştırılmayan testler

| Test | Neden | Durum |
|---|---|---|
| `test/api_integration_test.dart` | Elle açılmış sunucu ister; atlandı. Yerine `bot_e2e.mjs` çalıştı | BLOCKED |
| Gerçek satın alma, gerçek reklam | Yasak; sahte mağaza ve sahte reklamla denendi | NOT VERIFIED |
| Gerçek telefonda bildirim, arka plan, kopma | Telefon yok | NOT VERIFIED |
| Android'de ve iPhone'da bellek ve kare hızı | Telefon yok | NOT VERIFIED |
| Üretimde yük testi | Yasak | NOT VERIFIED |

## 10. Performans

Tek bilgisayarda; istemci, sunucu ve veritabanı aynı dört çekirdeği paylaştı. Yük testi değildir.

- Bot maçları sürerken istek süresi: ortanca 16 ms, %95'i 206 ms altında (100 maç birden).
- Paket açma: ortanca 34 ms, %95'i 83 ms altında.
- Oyuncu maçları: ortanca 300 ms, %95'i 1,1 saniye altında. Aynı bölüm bir önceki çalıştırmada 7 ms ve 31 ms ölçüldü; fark
  bilgisayarın o andaki yüküdür. Üretim için bu sayılardan sonuç çıkarılmaz.
- Parola denetimi sunucunun tek iş parçacığını yaklaşık çeyrek saniye tutar. Sekiz eş zamanlı kayıtta ortanca 1,6 saniye. Az
  oyuncuda önemsiz; reklamla toplu kayıt gelirse maçlardaki istekler de bekler (16. bölüm).

## 11. Eşleşme süreleri (sentetik)

| Durum | Süre |
|---|---|
| Dereceli, başka arayan var | Ortanca 4,1 sn, en çok 5,2 sn |
| Dereceli, başka arayan yok | Bot 17 sn (beklenen 11-18) |
| Günün Maçı, rakip yok | Bot 21 sn |
| Günün Maçı, kötü bağlantı, rakip var | Ortanca 4,0 sn, %95'i 19,6 sn, en çok 36,1 sn |

Bot, 20 saniye dolduktan sonraki ilk yoklamada gelir; sayı bu yüzden 20'nin biraz üstündedir.

## 12. Ekonomi tutarlılığı: PASS

Ödül, fiyat, kart gücü ve bot zorluğu değişmedi. 100 siparişte altın ve kart hareketi birebir tuttu; aynı ödeme anahtarı iki
kez işlenmedi. Göç 122'nin yalnız 18 albüm kartının ağırlığını değiştirdiği artık ayrıca denetleniyor.

## 13. Hesap ve oturum: FIXED

Satın alma, reklam, paket siparişi, arama ve hatırlatma hesaba ve oturuma bağlıdır. Önceki hesabın bakiyesi, mesajı ya da
bekleyen siparişi yeni hesaba geçmez. Kart takasının yeniden deneme anahtarı hâlâ yalnız bellektedir: uygulama tam o anda
kapanırsa oyuncu sonucu göremeyebilir, ama harcanan kartlar yeniden harcanamaz.

### Bölgelerin gözden geçirilmesi (30 alan)

| Alan | Kanıt | Durum |
|---|---|---|
| Kayıt, giriş, oturum, hesap silme | Sunucu testleri, simülasyon | PASS |
| Kaptan Akademisi, ilk maç | `bot_e2e`, veritabanı ve ekran testleri | PASS |
| Dereceli maç, botlar, Günün Maçı, Maç Serisi | `bot_e2e`, simülasyon, veritabanı testleri | PASS |
| Kart takası, otomatik kadro, sandık, altın ve elmas, stil puanı | Veritabanı, yarış ve ekran testleri | PASS |
| Mağaza, sezon yolu, kulüp, arkadaş | Ekran ve veritabanı testleri | PASS |
| Hatırlatma | 20 birim testi; gerçek telefonda denenmedi | NOT VERIFIED |
| Ödüllü reklam, uygulama içi satın alma | Sahte sağlayıcı ve veritabanı testleri; gerçek mağaza denenmedi | NOT VERIFIED |
| WebSocket, sunucu yeniden başlayınca maça dönüş | Sunucu testleri, `bot_e2e` | PASS |
| Türkçe ve İngilizce | Çeviri eksiği testi | PASS |
| Kart ve avatar görselleri, konuma uyum, çözünürlükler | Taşma testleri geçti; 29 görsel karşılaştırma kaldı | NOT VERIFIED |
| Bellek ve kare hızı | Telefon yok | NOT VERIFIED |

### D1 ve D7: PASS, tanımı yazıldı

- D1 ve D7, kayıttan tam 1 ya da 7 gün sonra **maç başlatan** oyuncunun oranıdır. Öğretici ve bot maçı sayılır. Uygulamayı
  açıp maç başlatmayan sayılmaz. Günü dolmamış oyuncu paya da paydaya da girmez.
- "İlk maç" ve "5 maç" sütunları **biten** maçı sayar; "son görülme" ve "24 saatte aktif" **uygulama kullanımını** sayar.
  Üç ölçü ayrıdır ve aynı oranın içinde karışmaz.
- İki sayfa farklı oran gösterebilir: "Gelir ve elde tutma" veritabanının saat dilimini kullanır ve ekip hesaplarını çıkarmaz;
  "Oyuncu yolu" Türkiye gününü kullanır ve çıkarır. Karar verirken "Oyuncu yolu" kullanılmalıdır. Hesap değiştirilmedi.

## 14. Android

| Kontrol | Durum |
|---|---|
| versionName 1.1.0 pubspec'ten gelir | PASS |
| versionCode elle girilir. Bilinen son değer 6, sıradaki **7**. Play'deki en büyük değer buradan görülemez | NOT VERIFIED |
| Üretim adresi; `test_monetization` üretimde seçilirse akış durur | PASS (akış okunarak) |
| İmza: hata ayıklama anahtarı reddedilir, yükleme sertifikası karşılaştırılır | PASS (akış okunarak) |
| Bu dalın yayın derlemesi | BLOCKED (CI) |

## 15. iOS

| Kontrol | Durum |
|---|---|
| Sürüm 1.1.0 pubspec'ten gelir | PASS |
| Yapı numarası boş bırakılırsa çalışma numarası kullanılır; her çalışmada artar | PASS (akış okunarak) |
| Üretim adresi ve `test_monetization` kapalı seçilmeli | PASS (akış okunarak) |
| Apple yanıtı: rakip bulunamayınca bot geldiği yazıyor | FIXED (metin App Store Connect'e girilmeli) |
| Bu dalın iOS derlemesi | BLOCKED (CI). `b08af97` derlemesi yeşildi |

## 16. Kalan riskler

| Risk | Etki | Öncelik |
|---|---|---|
| Çökme takibi yok | Telefonda çöken uygulamadan haber alınmaz | Yüksek |
| Parola sıfırlama yok | E-postayla kayıtlı oyuncu parolasını unutursa hesabı kaybeder | Yüksek |
| Dereceli aramada bağlantısı aniden kopan oyuncu 20 saniye kuyrukta kalır | Rakip, bağlantısı olmayan biriyle eşleşebilir. Uygulamayı küçülten için düzeldi | Orta |
| Reklam açılırken çok yavaş ağda rezervasyon iadesi ulaşmayabilir | O reklam hakkı süresi dolana kadar beklemede kalır | Düşük |
| Parola denetimi sunucuyu kısa süre durdurur | Toplu kayıtta maçlar yavaşlar | Orta |
| Oyun uçlarında istek sınırı yok | Kötü niyetli istemci sunucuyu yorabilir | Orta |
| Zorunlu güncelleme yok; eski uygulama paket anahtarı göndermez | 1.0.1'de ikinci altın harcaması sürebilir | Orta |
| Sunucu kapanırken (SIGTERM) düzenli kapanmaz | Yayın anında bağlantılar kopar; maç veritabanından sürer | Düşük |
| Telefon saat dilimi değişirse bildirimler uygulama açılana kadar eski saatte kalır | Yanlış saatte bildirim | Düşük |
| Veritabanı yedeği yalnız 3 gün geriye gider | Geç fark edilen hatada veri kaybı | Orta |

## 17. Gerçek cihazda yapılacaklar

1. İki telefonla Günün Maçı: birbirinizi buluyor musunuz; birini ararken küçültünce arama duruyor mu.
2. Dereceli aramada uygulamayı küçült, 30 saniye sonra dön: sen yokken maç başlamamalı.
3. Paket alırken uçak modunu aç, uygulamayı kapatıp aç: "sipariş kontrol ediliyor" görünmeli, altın bir kez düşmeli.
4. Bildirim izni, sandık bildirimi ve telefon yeniden başladıktan sonraki bildirim.
5. TestFlight deneme hesabıyla satın alma; ödeme sürerken hesap değiştirme.
6. Ödüllü reklam açılırken uygulamayı küçültme.
7. Koleksiyon, envanter, profil, ayarlar ve paket özeti ekranlarına gözle bakma.

## 18. Yayın sırası

1. `main` gönderilir, bütün CI işleri yeşil olur.
2. Render → veritabanı → Export ile yedek alınır.
3. **Önce sunucu:** Manual Deploy → Deploy latest commit. Günlükte `Hazir: 123 migration dogrulandi` görülür (sonradan eklenen paket oranı göçü 124 dahil).
4. Eski uygulamayla giriş ve bir maç denenir.
5. **Sonra mobil:** iOS TestFlight ve Android iç test (`production`, `test_monetization` kapalı, Android yapı numarası 7 ya da
   Play'deki en büyük değerden büyük).
6. 17. bölümdeki liste iki telefonda tamamlanır.
7. Mağaza metinleri ve Apple yanıtı güncellenir, incelemeye gönderilir.

Ayrıntı: [V2_YAYIN_ADIMLARI.md](V2_YAYIN_ADIMLARI.md).

## 19. Geri dönüş

| Sorun | Yapılacak |
|---|---|
| Günün Maçı'nda eşleşme | `scripts/production-gercek-rakip-kapat.sql`; Günün Maçı botla sürer |
| V2'nin geneli | `scripts/production-v2-kapat.sql`; düzelince `scripts/production-v2-geri-yukle.sql` |
| Sunucu kodu | `server/` ve `packages/` geri alınır, `database/migrations/` **kalır**. Render "Rollback" kullanılmaz |
| Mobil yapı | Mağazada önceki yapı; sunucu ikisini de destekler |

Hiçbir adım oyuncu verisi silmez.

## 20. Nihai karar

**CONDITIONAL GO.** Dokuz sorunun dokuzu düzeldi ve otomatik testleri geçti. Kritik açık hata bilinmiyor. Yayından önce üç koşul
sağlanmalıdır:

1. `main`de bütün CI işleri yeşil olmalı (Android, iOS ve tarayıcı işleri bu dalda henüz çalışmadı).
2. 17. bölümdeki ilk üç madde gerçek telefonda geçmeli.
3. Sunucu mobil yapıdan önce yayımlanmalı.
