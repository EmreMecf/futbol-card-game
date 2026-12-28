# 1.1.0 (V2) yayın adımları

Sıra önemlidir. Bir adım bitmeden sonrakine geçme.

| # | Adım | Kim | Bitti sayılması için |
|---|---|---|---|
| 1 | `main` GitHub'a gönderilir | Proje sahibi | Actions → **CI** yeşil |
| 2 | Render → veritabanı → Export ile yedek alınır | Proje sahibi | Yedek dosyası bilgisayarda |
| 3 | Render → `futbol-card-api` → Manual Deploy → Deploy latest commit | Proje sahibi | Günlükte `[PROD MIGRATE] Hazir: <dosya sayısı> migration dogrulandi`; oyunda giriş ve bir maç çalışıyor |
| 4 | Actions → **iOS TestFlight**: yükleme onayı açık, sunucu `production`, **test_monetization KAPALI**, yapı numarası boş | Proje sahibi | TestFlight'ta 1.1.0 görünüyor |
| 5 | Actions → **Android Play**: sunucu `production`, test_monetization kapalı, `build_number` Play'deki en büyükten büyük | Proje sahibi | AAB üretildi |
| 6 | V2 özellikleri 3. adımda `110_enable_v2.sql` ile bir kez açılır; betik gerekmez (`production-v2-ac.sql` yalnız kapatılmışsa yeniden açar) | Kendiliğinden | Uygulama kapatılıp açılınca yeni ana sayfa geliyor |
| 7 | iPhone'da TestFlight, Android'de iç test: giriş, dereceli maç, Günün Maçı, Maç Serisi, mağaza, kulüp | Proje sahibi | Hepsi çalışıyor |
| 8 | App Store Connect'te 1.1.0 yapısı seçilir, ret nedenine yanıt yazılır, incelemeye gönderilir; Play'de yayımlanır | Proje sahibi | İncelemede |

**6. adım Apple'a göndermeden önce yapılır.** İnceleyen kişi yeni özellikleri görmelidir; incelemeden sonra açılan
gizli özellik ret nedenidir (kural 2.3.1). Anahtarlar açıkken 1.0.1 uygulaması da çalışır; denendi.

Sorun çıkarsa aşağıdaki betiklere bak. Render'daki "Rollback" düğmesini kullanma ([neden](V2_KABUL_RAPORU.md)).

## Açma ve geri dönüş betikleri

Hepsi elle çalıştırılır (Render → veritabanı → bağlantı komutu → `psql ... -f <betik>`), yeniden çalıştırılabilir, oyuncu
verisine dokunmaz ve sonunda anahtarların son hâlini yazar. Sunucu yayımlamak gerekmez.

| Durum | Betik | Sonuç |
|---|---|---|
| Yalnız Günün Maçı'ndaki gerçek rakip araması sorunlu | `scripts/production-gercek-rakip-kapat.sql` | Günün Maçı açık kalır, doğrudan botla başlar |
| Arama yeniden açılacak | `scripts/production-gercek-rakip-ac.sql` | 20 saniye gerçek rakip, sonra bot |
| V2'nin tamamı kapatılacak | `scripts/production-v2-kapat.sql` | `daily_match_pvp_v1` dahil 15 anahtar kapanır |
| Sorun giderildi, önceki hâle dönülecek | `scripts/production-v2-geri-yukle.sql` | Kapatmadan önce açık olan açılır, kapalı olan kapalı kalır |
| Yayın listesindeki her şey açılacak | `scripts/production-v2-ac.sql` | 11 anahtar açılır; bilerek kapatılmış olanı da açar |

Kapatmadan sonra bir V2 anahtarı elle değiştirildiyse geri yükleme hiçbir şey yazmadan durur. Önce karar verilir, sonra
açma betiği ya da elle ayar kullanılır. Kapatma süren maçı bitirmez; oyuncu maçını tamamlar.

Beş betik `database/tests/v2_flag_scripts_test.sql` ile her CI çalışmasında boş bir veritabanında denenir.

## Güvenilirlik düzeltmeleri: 111-118 (25.12.2026)

Dal: `fix/v2-guvenilirlik`. V2 ve botlar açık kalır; hiçbir özellik anahtarı değişmez.

| Sıra | Paket | İçerik | Bitti sayılması için | Geri dönüş |
|---|---|---|---|---|
| 1 | Kart takası (tek başına) | Göç 111 ve 112, sunucu | Günlükte `Hazir: 111 migration dogrulandi`; maçta oynanmış kartla bir takas tamamlandı | Önceki sunucu kodu, göçler yerinde |
| 2 | Sunucunun kalanı | Göç 113-118, sunucu, yönetim paneli | Günlükte `Hazir: 117 migration dogrulandi`; dereceli arama, bir bot maçı, Günün Maçı ödülü; panelde yeni oyuncu yolu | Önceki sunucu kodu, göçler yerinde |
| 3 | Mobil 1.1.0 yeni yapı | Aşağıdaki istemci düzeltmeleri | TestFlight ve iç testte giriş, arama, iptal, hesap değiştirme | Mağazada önceki yapı; sunucu ikisini de destekler |

1. adımı ayrı yayımlamak için `main`'e önce yalnız `097abdb` gönderilir, yayımlanır ve denenir; sonra dalın kalanı.
Her adımdan önce Render → veritabanı → Export.

**Göç 120 (Günün Maçı'nda gerçek rakip):** sunucuyla birlikte açık gelir, ama yalnız yeni mobil yapı gerçek rakip arar.
Sunucu kodu geri alınırsa önce `scripts/production-gercek-rakip-kapat.sql` çalıştırılır.

**Yalnız sunucuyla düzelen:** kart takası, iptalden sonra maça girme, bot hamle süresi ve havuzu, kaybolan etkinlik
ödülünün görünmesi, kırılma anının enerji hesabı, yönetim paneli.

**Yeni mobil yapı gerektiren:** paket ve takasta yeniden deneme anahtarı, arama kimliği, etkinlik kutularının ayrı
yüklenmesi, canlı geri sayım, maç sonu hedefi, bot bilgisi, hesap değişiminde eski cevabın yazılmaması.

**Eski uygulamadaki risk (1.0.1 ve 102 numaralı yapı):** anahtar göndermez. Cevabı kaybolan paket isteği yeniden
gönderilirse ikinci paket açılır ve ikinci kez altın harcanır. Bu 1.0.1'de de böyleydi. Eski uygulama engellenmez.

**Render "Rollback" kullanılmaz:** eski görüntü tanımadığı göçü görünce açılmaz. `server/` ve `packages/` geri alınır,
`database/migrations/` kalır. 1.0.1 sunucusu 117 kurulu veritabanında bot maçı ve paketle denendi; geçti.

**Yayından sonra izlenecekler:**

| Gösterge | Nerede | Dur ve incele |
|---|---|---|
| `event_payout_problems()` satır sayısı | SQL (`select * from event_payout_problems()`), günlük | 0'dan büyük |
| `economy_errors` yeni kayıt | Yönetim paneli | Aynı `context` 5'ten çok |
| Takas hatası (`POST /api/sbc/.../submit` 500) | Render günlüğü | Bir tane bile |
| Bot maçında oyuncu kazanma oranı | [sorgu](BOT_RAKIP.md) | 100 maçtan sonra seviye 0'da %50 altı |
| Botla geçen dereceli maç payı | Yönetim paneli | Beklenen değer yok; yalnız izlenir |

`event_payout_retry` kendiliğinden çalışmaz. Eski ödenmemiş hakları ödemek proje sahibinin kararıdır.

## Son düzeltmeler: 123 ve yeni mobil yapı

Dal: `fix/v2-final-production-stability`. Ayrıntı: [V2_FINAL_PRODUCTION_AUDIT.md](V2_FINAL_PRODUCTION_AUDIT.md).

1. Yedek, sonra **önce sunucu** yayımlanır (göç 123 ve `GET /api/game/packs/<slug>/order`). Eski uygulama bu sunucuyla çalışır.
2. **Sonra** mobil yapı alınır. Yeni uygulama yarım kalan paket siparişini bu adresten sorar.

## Paket oranları: 124

Elmas ve Efsane oranı mağaza paketlerinde ve kart takasının ödül paketlerinde düşer. Fiyat, kart sayısı, mağaza paketlerinin
Altın oranı ve sandıklar aynı kalır; kimsenin kartı silinmez. Yalnız sunucu yayımlanır, mağazaya yeni sürüm gerekmez.

| Paket | Elmas | Efsane |
|---|---|---|
| Standart | %1,9 → %0,85 | %0,1 → %0,05 |
| Premium | %9 → %4,2 | %1 → %0,3 |
| Kadro | %2,8 → %1,3 | %0,2 → %0,08 |
| Takas: Garantili Altın | %16 → %5 | %2 → %0,3 |
| Takas: Elit | %32 → %10 | %8 → %1 |

Yapay oyuncularla 20.800 altında ucuz paket ve takas yolu: ortalama Efsane 2,4 → 0,6; Elmas 18 → 7.

## Günün teklifi ve ölçüm: 125 ve 126

Önce sunucu, sonra mobil yapı yayımlanır. Günlükte `Hazir: 125 migration dogrulandi` yazar (020 depoda yoktur). Eski uygulama
çalışmayı sürdürür. Sıra, kontrol listesi ve geri dönüş: [FINAL_RELEASE_CHECKLIST.md](FINAL_RELEASE_CHECKLIST.md).

## Açılan ve kapalı kalan özellikler

Açılır: kısa akademi, maçın kırılma anı, Bronz Kupası, albümler, dostluk rövanşı, kulüpler, yeni düzen, Günün Maçı,
Maç Serisi, rakip bulunamayınca gelen botlar ([ayrıntı](BOT_RAKIP.md)).

Kapalı kalır: Kaptanın Hamlesi ve taktik turnuvası (yerlerine Günün Maçı ve Maç Serisi geldi), hareketli kart görünümleri
(telefon ölçümü ve fiyat onayı bekliyor), antrenmana erken geçiş deneyi.

24.12.2026: Bu birleşim, boş veritabanına üretim betiğiyle kurulup iki betik ve gerçek Chromium ile denendi; hata yok.

## Yenilikler metni

**Türkçe**

```text
• Yeni ana sayfa: her şey tek dokunuş uzağında.
• Günün Maçı: her gün başka kural, hazır kadro.
• Maç Serisi: haftada on maç, puan ve sıralama.
• Bronz Kupası: hafta sonuna özel.
• Kulüp kur, arkadaşlarınla haftalık hedefe ulaş.
• Koleksiyon albümleri ve profil vitrini.
• Yenilenen mağaza, sezon ve profil sayfaları.
• Bağlantı kopmaları ve hata düzeltmeleri.
```

**İngilizce**

```text
• New home screen: everything is one tap away.
• Match of the Day: a new rule and a ready squad every day.
• Match Series: ten matches a week, points and rankings.
• Bronze Cup: weekends only.
• Create a club and reach weekly goals with friends.
• Collection albums and a profile showcase.
• Refreshed store, season and profile pages.
• Connection and bug fixes.
```
