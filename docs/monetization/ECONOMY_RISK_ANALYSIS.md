# Ekonomi Risk Analizi

Öncelik: **Güvenlik > Oyun dengesi > Oyuncu deneyimi > Uzun vadeli gelir > Kısa vadeli gelir**

## 1. Güç zinciri (bugün)

```
altın ──► kart paketi ──► yeni kart (güç = kartın gücü)
joker / kopya + altın ──► seviye ──► card_level_power açıksa +1..+3 güç (lig tavanlı)
sandık ──► kart + joker + altın (+ elmas, 056)
elmas (ücretsiz) ──► altın (056) / sandığı hemen aç (056)
```

Kural: gerçek para bu zincirin **hiçbir halkasına** doğrudan girmemeli.

## 2. Çatışmalar ve kararlar

| # | Çatışma | Risk | Karar |
|---|---|---|---|
| R1 | Elmas parayla satılırsa elmas→altın→paket | Doğrudan parayla güç | **Ücretli elmas ayrı bakiye** (`users.paid_gems`). Altın değişimi ve sandık açma yalnız **ücretsiz** elmas (`users.gems`) harcar. Ücretli elmas yalnız kozmetik ve güçsüz premium yol. |
| R2 | Premium sezon yolu joker/sandık/altın veriyor | Parayla güç | 063: sezon kuralı sürüm 2'de premium yol yalnız ücretli elmas + pas kozmetiği; satış yalnız premium yolu **tamamen güçsüz** sezonda (`_season_premium_power_free`), 035 tablolu sezonda satış yok. Ücretsiz yol değişmedi. |
| R3 | Elmasla sandığı hemen açma | Zaman = kart akışı. Dolaylı avantaj | Yalnız ücretsiz elmasla (R1). Ücretli elmasla sandık açma ayarı (`paid_gems_chest_open_enabled`) varsayılan **kapalı**; açmak simülasyon sonrası ürün kararıdır. |
| R4 | Reklamla elmas/altın | Reklam çiftçiliği, enflasyon | 065: reklam **altın ve elmas vermez**. Ödül: hesaba bağlı **stil puanı** (yalnız kozmetik) ve sandık süresi kısaltma. Günde en fazla 3 doğrulanmış reklam, sunucuda. |
| R5 | Mevcut bakiyeler | Haksız değişiklik | Hiçbir bakiye değişmez. Bugünkü elmaslar ücretsiz elmas olarak kalır. |
| R6 | Rastgele içerikli ücretli ürün | Hukuk (Belçika, Brezilya, Kore), mağaza kuralı | İlk sürümde **ücretli rastgele ürün yok**. Elmas paketleri ve kozmetik sabit içerikli. Rastgele ürün satılırsa oranlar sunucudaki aynı ayardan, satın almadan önce gösterilir. |
| R7 | Başlangıç paketi | Güç satışı | İçerik yalnız kozmetik + az miktar **ücretli** elmas (R1 gereği güç veremez). 062: 50 elmas + mağazada satılmayan Çaylak çerçevesi. |
| R8 | Elmasla alınan kozmetik tekrar gelirse altına döner (034 telafi) | Ücretli elmas → kozmetik → altın | 062 mağaza kozmetiklerinin telafisi **0 altın**; aynı kozmetik ikinci kez satılmaz (veritabanı tekilliği). |
| R9 | Görünmeyen ürün satmak | Oyuncuyu yanıltma | Yalnız oyunda çizilen kozmetik satılır; test sunucu tohumuyla istemci çizimini karşılaştırır. |

## 3. Reklam ödülü bütçesi (065, varsayılan ayar)

| Yerleşim | Günlük | Ödül | Günlük en fazla |
|---|---|---|---|
| Günlük ödül merkezi | 2 | 10 stil puanı | 20 stil puanı |
| Sandık hızlandırma | 1 | 10 dakika | 10 dakika |
| Maç sonu (kapalı) | 1 | 5 stil puanı | 5 stil puanı |
| **Toplam** | **3** (ortak tavan) | | en fazla 25 stil puanı, ya da 20 + 10 dk |

**Altın ödülünün yeniden değerlendirmesi:** 060'taki 2 x 40 altın günde 80
altın demekti (30 günde 2.400 altın, yaklaşık 4,8 standart paket;
simülasyonda reklam izleyene +%1,5 ile +%3 kart akışı). Küçük olsa da parasız
bir güç kaynağıydı ve reklam gelirini güç ilerlemesine bağlıyordu. 065 ile
ödül altından stil puanına çevrildi: simülasyonda reklam izleyen ile
izlemeyenin altın, sandık ve kart akışı **aynı** (fark %0).

Stil puanı yalnız `price_style` tanımlı kozmetikleri alır (Zümrüt 100, Kızıl
Alev 160): günde 20 puanla yaklaşık 5 ve 8 günde bir çerçeve. Fiyatlar ürün
kararıdır. Sandık hızlandırma (10 dk/gün) zamana dayalı küçük bir avantaj
olarak kalır; kapatmak isteyen `chest_speedup_ads_enabled` bayrağını kullanır.
## 4. Simülasyon

`tool/ekonomi/monetizasyon_simulasyonu.dart` profilleri 7/30/90 gün için
karşılaştırır (reklamsız, günde 1, günde 3 reklam; düşük/orta/yüksek harcama;
yalnız kozmetik). Ücretli elmas yalnız kozmetiğe gittiği için ücretli
profillerin altın, sandık ve güç eğrisi ücretsiz profille **aynı** çıkmalı;
reklam altını kaldırıldığı için (065) reklam izleyen profiller de aynı çıkar. Rapor: `TEST_REPORT.md`.
