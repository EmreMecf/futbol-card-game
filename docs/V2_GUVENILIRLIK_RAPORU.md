# V2 ve bot güvenilirlik raporu

Tarih: 25.12.2026. Dal: `fix/v2-guvenilirlik` (yerel; gönderilmedi, yayımlanmadı). Taban: `7871a2d`.
Bütün denemeler bu bilgisayarda, geçici veritabanlarında yapıldı. Canlı veriye yazılmadı. Ölçümlerin hepsi
**sentetiktir**; gerçek oyuncu verisi değildir.

## 1. En önemli beş bulgu

| # | Bulgu | Oyuncuya etkisi | Öncelik | Durum |
|---|---|---|---|---|
| 1 | Maçta oynanmış kart takasta hata veriyor; aynı istek iki kez işlenebiliyor | Takas açılmıyor; cevap kaybolursa iki kez ödeme riski | P0 | Düzeltildi (112) |
| 2 | İptal edilen arama geç cevapla maça sokuyor | İstenmeyen maç, enerji ve puan kaybı | P1 | Düzeltildi (113) |
| 3 | Günün Maçı/Seri ödülü ödenemezse galibiyet de siliniyor, ekran yine "aldın" diyor | Kaybolan 50 ya da 100 altın | P1 | Düzeltildi (115). Geçmiş kayıplar ödenmeyecek (karar) |
| 4 | Bot mevkiyi süresinde seçemiyor, süre aşımına düşüyor | Rakip donmuş gibi görünüyor | P1 | Düzeltildi (114) |
| 5 | Hesap değişince eski hesabın isteği yeni hesabın jetonuyla tekrarlanabiliyor | Yeni hesaptan harcama, yanlış bakiye ve avatar | P1 | Düzeltildi; yeni mobil yapı gerekir |

## 2. Bulgular

### Düzeltilen

| Bulgu | Yer | Üretme | Eski davranış | Değişiklik | Geçen test |
|---|---|---|---|---|---|
| Takas | `submit_sbc`, `match_hands`, `match_moves` | Bir maçta oynanan kartla takas yap | Yabancı anahtar hatası, 500 | Maç eli tarihsel kayıt oldu; harcama ve cevap aynı işlemde; anahtarla tekrar | DB 112, yarış 13, `sbc_test`, `deck_store_test` |
| İptal | `matchmaking_search`, `matchmaking_view_model.dart` | Ara, iptal et, ilk isteği geciktir | Eski istek yeniden kuyruğa girer | Arama kimliği, kesin iptal | DB 113, yarış 14, `matchmaking_view_model_test`, `bot_e2e` |
| Bot süresi | `_bot_act` | Bota mevki seçtir, 5+3 sn bekle | 9 sn'lik düşünme aşamayı aşar | Son 2 saniyeye kalmaz | DB 114, yarış 15, `bot_e2e` |
| Bot havuzu ve kadro | `_rival_pick`, `_bot_build_deck2` | Son sekiz rakip dolu; pasif kart | Boş bot varken yeni hesap; pasif kart | Boş bot yeniden gelir; kadro kurulamazsa arama sürer | DB 114 |
| Eski maçın rakip puanı | maç sonucu | Bot sonradan puan alsın | Eski ekran değişir | O maçtaki puan | DB 114 |
| Etkinlik ödülü | `_daily_match_on_finished`, `_event_payout_pay` | Ödeme anında hata üret | Galibiyet silinir, "aldın" yazar | `reward_status`; tek hak bir kez yeniden işlenir | DB 115, yarış 16 |
| Kırılma anı | `_match_start_energy` | 0/3/5 enerjili Günün Maçı | Hep 2 enerji sayılır | Gerçek başlangıç enerjisi | DB 116 |
| Yeni oyuncu hunisi | `admin_onboarding_path`, `admin_funnel` | Paneli aç | Bağımsız sayılar çıkarılır, eksi kayıp; başlangıç paketi "ilk paket" | Sıralı yol ve ayrı kaynaklar | DB 090, 117 |
| Ana sayfa | `v21_hub_parts.dart`, `hub_play.dart` | Bir servisi geciktir | Bütün etkinlikler bekler; geri sayım durur | Her kutu ayrı; canlı geri sayım; nedenli ana düğme | `v21_hub_states_test` |
| Hesap değişimi, istek | `api_client.dart` | 401 sırasında başka hesaba gir | Eski istek yeni jetonla gider | Tekrarlanmaz; geç cevap verilmez (satın alma hariç) | `api_client_refresh_test` |
| Hesap değişimi, görsel | `account_caches.dart` | Oturum sunucuda reddedilsin, başka hesaba gir | Önceki avatar ve rozetler kalır | Hesap değişince boşalır | `account_change_test` |
| CI'daki Android dosyası | `ci.yml` | Dosya adına bak | "staging" adıyla üretim sunucusuna bağlanır | Ad gerçeği söyler | Yalnız iş akışı; CI'da henüz koşmadı |

### Zaten çözülmüş ya da doğru çalışan

- Seri maçında iki cihaz: altı paralel istek tek maç, tek hak (yarış 15).
- Elmas dört ekranda aynı oturum kaydından okunur (oyun + satın alınan).
- Kart, avatar, emoji ve çerçeve görselleri katalogla aynı. Yerel veritabanında pasif karta sahip oyuncu ve tanımsız
  giyilen eşya yok. **Canlı veritabanı sorgulanmadı.**
- Puan, sandık, kart ve maç enerjisi Günün Maçı ve seriden etkilenmez (`bot_e2e`, DB 106 ve 107).

- iOS iş akışı push'ta yalnız imzasız derler; TestFlight yüklemesi elle ve onay kutusuyla çalışır.
- `7871a2d` için CI, iOS derlemesi ve gizli dosya denetimi yeşil.

### Doğrulanamayan

- Gerçek telefon, gerçek ödeme, gerçek reklam, iOS derlemesi (bu dal için).
- 1.1.0 (102) istemcisi ayrıca çalıştırılmadı. 1.0.1'in anahtarsız isteği yeni sunucuda, 1.0.1 sunucusu yeni
  veritabanında denendi.
- V2 ekranlarının tarayıcıda uçtan uca akışı: `chromedriver` bu bilgisayarda yok. Uzun akademi tarayıcı testi CI'da koşar.
- Uygulamanın beklediği süre ve sürümü sunucuda saklanmaz; panelde "veri yok" yazar.

### Verilen kararlar (25.12.2026, göç 118)

1. Geçmişte ödenmemiş etkinlik ödülleri ödenmez. Hiçbir ödeme çalıştırılmadı.
2. Serinin on maçını da bırakan (teslim olan ya da oyunu terk eden) oyuncu 100 altın almaz. Bir maçı bile oynayan alır.
3. Kulüp katkısına yalnız dereceli maç sayılır. Kazanılmış katkı kalır.
4. Eşleştirmede puan farkı en çok 400 (sentetik ölçümde en büyük 712'den 386'ya indi).
5. +1 bot aynı kalır.
6. "Geri dönen oyuncu" sınırı üç gün, öneri Günün Maçı olarak kalır.

Doğrulama (118 kuruluyken): veritabanı testleri, yarış (55), yükseltme (110), uçtan uca (26) ve sunucu (136) geçti; Flutter
2035 geçti, aynı 29 görsel kaldı. Eski kurala göre yazılmış 046, 048, 104, 108, 113, 115 ve 118 testleri yeni karara göre
güncellendi. Seri ekranının üç görseli eklenen cümle yüzünden, gözle bakıldıktan sonra yenilendi. `042_tutorial_test.sql` arada bir
rastgele kalıyor (118 öncesi şemada 220 denemede 3, sonrasında 1): öğretici botun kadrosu bazen beklenen kadar zayıf çıkmıyor.

Eski uygulamada kulüp sayfası "Dereceli ve antrenman maçları sayılır" yazmaya devam eder; metin yeni mobil yapıyla düzelir.

## 3. Kod, göç ve testler

Göçler: 112 takas, 113 eşleştirme, 114 bot, 115 ödül, 116 kırılma anı, 117 yeni oyuncu yolu, 118 verilen kararlar. Hepsi ileri yönlü; 001-111
değişmedi.

| Komut | Sonuç |
|---|---|
| `flutter analyze` | Sorun yok |
| `flutter test` | 2035 geçti, 54 atlandı, 29 kaldı. Kalanların hepsi görsel karşılaştırma (`v21_collection` 7, `v21_inner` 17, `v21_rewards` 5); V2'den önce de bu bilgisayarda aynıları kalıyordu. CI bu karşılaştırmaları atlar (yazı çizimi Linux'ta farklı). Görseller yeniden kaydedilmedi |
| `cd server && dart analyze && dart test` | Sorun yok; 136 geçti |
| `packages/shared_models` | Sorun yok; 53 geçti |
| `packages/content_pipeline`, `tactics_prototype` | Sorun yok; 30 ve 37 geçti |
| `bash scripts/db-testleri.sh` | Geçti. Uyarı: `078_profile_avatars.sql` ikinci kez uygulanamaz (eski, tek seferlik göç; canlı betik zaten yinelemez) |
| `bash scripts/gecmis-veri-kontrolu.sh` (037, 044, 056, 060, 065) | Geçti |
| `bash scripts/yukseltme-testi.sh 107` ve `110` | Geçti; her tablonun her eski satırı aynı, yarım maç bitti |
| `bash scripts/esz-zamanli-yaris-testi.sh` | 55 geçti, 0 kaldı |
| `bash scripts/monetizasyon-yaris-testi.sh` | 14 geçti, 0 kaldı |
| `node tool/ekonomi/bot_e2e.mjs` (V2, bot, kısa akademi) | 26 kontrolün hepsi geçti |
| Eski istemci/sunucu uyumu (tek seferlik betik) | İki yön de geçti |
| `bash scripts/uctan-uca-test.sh` | **Çalıştırılmadı:** `chromedriver` yok; CI'da koşar |

## 4. Ölçümler (sentetik)

Bekleme, seviye ve karar tabloları: [BOT_RAKIP.md](BOT_RAKIP.md). Uçtan uca denemede iki gerçek oturum 0 saniyede
eşleşti; tek oturuma bot 14 saniyede geldi; robotla bot maçı 71 saniye sürdü.

Uzlaştırma: yükseltme testinde defterde yinelenen anahtar 0, oyuncu ve maç başına yinelenen ödül 0, kilitli kart 0, ödenmemiş
etkinlik hakkı 0. Paket yeniden denemesinde sunucu arada kapatıldı: tek kesinti, aynı kartlar.

## 5. Yayın sırası

[Yayın adımları](V2_YAYIN_ADIMLARI.md): önce yalnız kart takası, sonra sunucunun kalanı, sonra mobil yapı. Her adımın
geri dönüşü ve izlenecek göstergeler oradadır. V2 ve botlar açık kalır.

## 6. Karar

| Parça | Karar | Gerekçe |
|---|---|---|
| 1. adım: kart takası (111 ve 112) | **Koşullu** | Bütün yerel testler geçti. Koşul: CI yeşil, yayından önce yedek |
| 2. adım: sunucunun kalanı (113-118) | **Koşullu** | Aynı koşullar; 1. adım canlıda denenmiş olmalı |
| 3. adım: mobil yapı | **Yayına uygun değil** | Gerçek iPhone ve Android'de henüz denenmedi. TestFlight ve iç test sonrası yeniden değerlendirilir |
