# V2: yeni düzen ve oynanan etkinlikler

İstek (24.12.2026): sayfalar düzenli ve dolu olsun, her bölüme kolayca ulaşılsın, etkinliklerde soru çözülmesin, maç oynansın.
Clash Royale'den yalnız düzen mantığı alınır; görsel, karakter, simge ve metin alınmaz.

## Denetim: bugünkü eksikler

| Yer | Sorun |
|---|---|
| Ana sayfa | Görsel ekranın yarısını kaplıyor, yanında düğme yok. Yeni özellikler alt alta yazı şeridi oluyor. Maç türü seçilemiyor |
| Arkadaşlar, kulüp, sıralama | Telefonda yalnız profilin içinden açılıyor; kulüp üç kat derinde |
| Kart takası, envanter, gelişim | Yalnız mağazadan, profilden ya da Kartlar'dan açılıyor |
| Alt menü | Bekleyen ödül gösterilmiyor. Kadro tek başına sekme, sosyal bölüm yok |
| Mağaza | Üç paketten sonra sayfa boş; kozmetik ve teklifler başka sayfaya bağlantı |
| Sezon, envanter, sıralama, profil | Büyük boş alanlar |
| Etkinlikler | Kaptanın Hamlesi ve taktik turnuvası soru çözdürüyor |

## Adımlar

| Adım | İçerik | Durum |
|---|---|---|
| 1 | Yeni ana sayfa, alt menü, mod listesi, Günün Maçı | Kod ve yerel testler bitti |
| 2 | Dolu mağaza: günlük teklif, sandıklar, paketler, kozmetik, elmas tek sayfada bölüm bölüm | Kod ve yerel testler bitti |
| 3 | Sezon, sosyal ve profil sayfaları | Kod ve yerel testler bitti |
| 3b | Sıralama ve envanter sayfaları | Kod ve yerel testler bitti |
| 4 | Haftalık soru turnuvası yerine haftalık maç serisi | Kod ve yerel testler bitti |
| 5 | Geniş web ekranı | Kod ve yerel testler bitti |

## Adım 1: yapılan

**Düzen** (`arena_hub_v1`, kapalı). Kapalıyken bugünkü ekranlar değişmez.

- Alt menü: MAĞAZA · KARTLAR · ARENA · SEZON · SOSYAL. Kadro, KARTLAR sekmesinin ikinci yüzü oldu (KARTLARIM | KADROM).
- SEZON sekmesinde ve GÖREVLER düğmesinde alınacak ödül sayısı kırmızı rozetle görünür.
- Ana sayfa sadedir (25.12.2026): kahramanın yanında yalnız Görevler ve Envanter; telefonda tek etkinlik afişi (yarım maç, sonra bitmemiş
  etkinlik; sıra Günün Maçı, kupa, seri). Hepsi MODLAR listesinde. Öteki kısayollar profildedir.
- MAÇA BAŞLA'nın solunda KADRO, sağında MODLAR. Mod listesi: dereceli, Günün Maçı, Bronz Kupası, arkadaş maçı.
- Soru etkinlikleri yeni düzende hiç görünmez. Kodları ve kayıtları silinmedi.
- Ayar cihazda saklanır; açılışta eski düzen görünüp değişmez.

**Günün Maçı** (`daily_match_v1`, kapalı; göç `106_daily_match.sql`)

| Gün | Maç | Kural |
|---|---|---|
| Pazartesi | Şimşek Maç | 6 karta ulaşan kazanır, seçim 10 saniye |
| Salı | Enerji Yağmuru | 5 enerjiyle başlanır |
| Çarşamba | Saf Güç | Taktik yok |
| Perşembe | Karışık Kadro | Bronzdan efsaneye her sınıf |
| Cuma | Çılgın Düello | 6 karta ulaşan kazanır, enerji dolu |
| Cumartesi | Efsaneler Gecesi | Efsane ve elmas kartlar |
| Pazar | Mahalle Maçı | Bronz kartlarla kısa maç |

- **Rakip** (`daily_match_pvp_v1`, açık; göç `120_daily_match_rivals.sql`, proje sahibi onayladı 25.12.2026): önce gerçek
  oyuncu aranır, 20 saniyede (göç 121) çıkmazsa bot gelir. Aynı anda arayan ilk uygun iki kişi eşleşir; engellenenler eşleşmez.
  Eller eşit olduğu için puan farkına bakılmaz. Gerçek rakibin adı görünür, bot "Bot" yazar. Eski uygulama hemen botla oynar.
- Kapatmak: `daily_match_pvp_v1` = false. Herkes beklemeden botla oynar. Sunucu kodu geri alınacaksa **önce** bu anahtar
  kapatılır: eski kod, iki oyunculu günün maçının durumunu ve sonucunu okuyamaz.
- Ölçüm: `feature_counters` içinde `daily_match` / `vs_human` ve `vs_bot`.
- İki tarafta aynı hazır kartlar vardır. Kartlar her gün değişir, o gün herkeste aynıdır.
- İstendiği kadar oynanır. İlk galibiyet günü tamamlar; sayfada haftanın yedi günü görünür.
- **Ödül:** günün ilk galibiyetine 50 altın (proje sahibi onayladı, 24.12.2026). Aynı gün sonraki galibiyetler altın vermez.
  Kart, puan, enerji ve sandık değişmez.
- Maç kurma kodu Bronz Kupası ile ortaktır (`_ready_match`, göç 100). Göç 100 canlıda uygulanmadığı için düzenlendi.

### 50 altının ekonomiye etkisi

`tool/ekonomi/gunun_maci.py`, mevcut ekonomi modeli, 10 tekrar, 90 gün. Üst sınırdır: oyuncu maç oynadığı her gün Günün Maçı'nı da kazanır.

| Günlük maç | Altın/gün, ödülsüz → ödüllü | Artış | Kadro gücü |
|---|---|---|---|
| 2 | 201 → 243 | %21 | 87,1 → 87,1 |
| 5 | 456 → 498 | %9 | 91,3 → 91,3 |
| 10 | 818 → 861 | %5 | 92,0 → 92,0 |
| 20 | 1.423 → 1.464 | %3 | 92,8 → 92,8 |

Az oynayan oyuncuya oransal katkısı büyük, güç dengesine etkisi yok.

## Adım 2: dolu mağaza

`arena_hub_v1` açıkken geçerlidir; kapalıyken eski mağaza aynen durur. Kod: `v21_hub_store.dart`.

- Tek sayfada beş bölüm: GÜNLÜK, KART PAKETLERİ, GÖRÜNÜMLER, ALTIN, ELMAS. Üstteki düğmeler ilgili bölüme kaydırır.
- GÜNLÜK: günün teklifi, ücretsiz günlük sandık, sandıklar, kart takası, reklam ödülü, enerji içeceği.
- GÖRÜNÜMLER: öne çıkanlar ve türlerine ayrılmış yatay raflar. Tek ürünlü türler DİĞER rafında toplanır.
- ELMAS'ın altında Davet Et ve Envanter kutuları vardır. Üstte hem elmas hem altın bakiyesi görünür.
- Yeni ürün, fiyat ya da satın alma yolu eklenmedi; her bölüm eski mağazanın servisini kullanır.
- Kozmetik satışı ya da günlük döngü kapalıysa bölümü/kutusu çizilmez.

## Adım 3: sezon, sosyal ve profil

`arena_hub_v1` açıkken geçerlidir. Yeni sunucu ucu yok; bütün veriler var olan servislerden gelir.

- **Sezon:** görevlerin altında SIRADAKİ BÜYÜK ÖDÜLLER (kozmetik, avatar, altın ve efsane sandık; kademesi ve kalan XP'si ile).
  En altta MAÇ OYNA ve SANDIKLAR kutuları.
- **Sosyal:** üstte ARKADAŞ MAÇI, DAVET ET, KULÜP ve SIRALAMA afişleri. Kulüpler kapalıysa SIRALAMA satırı tek başına doldurur.
  Gelen istekler ilk sekmede yanıtlanır, çevrimiçi arkadaşlar üstte durur, en altta sıralamanın ilk beşi görünür.
- SOSYAL sekmesinde gelen istek sayısı rozeti vardır; ana sayfaya her dönüşte ve sayfa açılınca yenilenir.
- **Profil:** lig ilerlemesi, sekiz kare kısayol (iki sıra), favori kartlar, simgeli başarımlar, son maçlar.
- Yeni düzende sıralama satırlarında kupa sayısının yanında altın değil kupa simgesi vardır.

## Adım 3b: sıralama ve envanter

`arena_hub_v1` açıkken geçerlidir. Yeni sunucu ucu yok.

- **Sıralama:** bir üst rakiple (listede olmayan oyuncu için listenin son sırasıyla) aradaki kupa farkı, sahneli kürsü
  ve GENEL | ARKADAŞLAR seçimi. Satırlarda maç sayısı varsa galibiyet, mağlubiyet, beraberlik yazar.
  Arkadaş sıralaması var olan arkadaş listesinden, oyuncu dahil edilerek çizilir; eşit kupa eşit sıra alır.
- Haftalık taktik turnuvası (soru) şeridi yeni düzende sıralamada da görünmez.
- **Envanter:** üstte ÜZERİMDEKİLER (altı görünüm yuvası), süzgeç, EŞYALAR, GELİŞİM ve GÖRÜNÜMLER bölümleri.
  Envanterden kullanılmayan eşyada GİT düğmesi eşyanın harcandığı sayfayı açar. En altta SEZON YOLU ve MAĞAZA kutuları.

## Adım 4: haftalık maç serisi

`match_series_v1`, kapalı; göç `107_match_series.sql`. 105'teki soru turnuvasının yerine geçer; onun kodu ve kayıtları silinmedi.

- Hafta pazartesi 00:00'da başlar (Türkiye saati). On maç, herkeste aynı sıra, kural ve hazır kartlarla; rakip bot.
  Kurallar Günün Maçı'nın yedi kuralıdır, 8-10. maçlarda baştan alınır. Kartlar Günün Maçı'nınkinden farklıdır.
- Her maç bir kez oynanır. Yarıda bırakılan maç sayılır; oyuncu süren maça geri dönebilir.
- Galibiyet 100, beraberlik 50, yenilgi 0 puan. Sıralama hafta boyunca canlıdır, geçen hafta da görülür. Eşit puana eşit sıra.
- **Ödül:** on maçı da oynayana haftada bir kez 100 altın (proje sahibi onayladı, 24.12.2026). Maç sonuçları fark etmez;
  teslim olunan maç da oynanmış sayılır. Günde ortalama en çok 14 altın eder; Günün Maçı günde en çok 50 altın verir.
  Elmas, kart, kupa, enerji ve sandık değişmez. Maçtan önce ve sonra zorunlu reklam gösterilmez.
- Pazar gecesi başlayıp pazartesi biten maç, başladığı haftaya yazılır; geçen haftanın sırası bu yüzden kısa süre değişebilir.
- Yerleri: ana sayfadaki etkinlik afişi (telefonda sırası gelince, geniş ekranda her zaman), MODLAR listesi, Sıralama sayfası.

## Adım 5: geniş web ekranı

`arena_hub_v1` açıkken geçerlidir. Düzeltme: ayrı web tasarımı (`kV21WideWebLayout`) zaten kapalı; web, telefon
ekranlarının geniş hâlini kullanır. Bu yüzden ikinci bir web sayfası yazılmadı, var olan sayfalar genişletildi.

- **Ana sayfa:** solda etkinlikler alt alta ve günlük görevler, ortada kahraman ve MAÇA BAŞLA, sağda sandıklar ve
  en iyi üç oyuncu. İçerik 1000 birimden darsa (ör. 1024×768) iki sütun kalır.
- **Mağaza:** sayfa genişler; günün teklifi ile günlük kutular yan yana durur.
- **Bütün sayfalar:** büyük pencerede yazı ve içerik birlikte en çok 1,4 katına büyür (eskiden 1,1).
- Yan menüde SEZON ve SOSYAL rozetleri görünür.

## Sınırlar

- Gerçek tarayıcıda, telefonda ve gerçek oyuncuyla denenmedi.

## Geri alma

`arena_hub_v1`, `daily_match_v1` ve `match_series_v1` değeri `false` olan yeni ayar sürümü. Eski düzen döner, kayıtlar durur.
