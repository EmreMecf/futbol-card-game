# 1.1.0 (V2) yayın adımları

Sıra önemlidir. Bir adım bitmeden sonrakine geçme.

| # | Adım | Kim | Bitti sayılması için |
|---|---|---|---|
| 1 | `main` GitHub'a gönderilir | Proje sahibi | Actions → **CI** yeşil |
| 2 | Render → veritabanı → Export ile yedek alınır | Proje sahibi | Yedek dosyası bilgisayarda |
| 3 | Render → `futbol-card-api` → Manual Deploy → Deploy latest commit | Proje sahibi | Günlükte `[PROD MIGRATE] Hazir: 109 migration dogrulandi`; oyunda giriş ve bir maç çalışıyor |
| 4 | Actions → **iOS TestFlight**: yükleme onayı açık, sunucu `production`, **test_monetization KAPALI**, yapı numarası boş | Proje sahibi | TestFlight'ta 1.1.0 görünüyor |
| 5 | Actions → **Android Play**: sunucu `production`, test_monetization kapalı, `build_number` Play'deki en büyükten büyük | Proje sahibi | AAB üretildi |
| 6 | V2 özellikleri 3. adımda `110_enable_v2.sql` ile bir kez açılır; betik gerekmez (`production-v2-ac.sql` yalnız kapatılmışsa yeniden açar) | Kendiliğinden | Uygulama kapatılıp açılınca yeni ana sayfa geliyor |
| 7 | iPhone'da TestFlight, Android'de iç test: giriş, dereceli maç, Günün Maçı, Maç Serisi, mağaza, kulüp | Proje sahibi | Hepsi çalışıyor |
| 8 | App Store Connect'te 1.1.0 yapısı seçilir, ret nedenine yanıt yazılır, incelemeye gönderilir; Play'de yayımlanır | Proje sahibi | İncelemede |

**6. adım Apple'a göndermeden önce yapılır.** İnceleyen kişi yeni özellikleri görmelidir; incelemeden sonra açılan
gizli özellik ret nedenidir (kural 2.3.1). Anahtarlar açıkken 1.0.1 uygulaması da çalışır; denendi.

Sorun çıkarsa: `scripts/production-v2-kapat.sql`. Render'daki "Rollback" düğmesini kullanma
([neden](V2_KABUL_RAPORU.md)).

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
