# Oyuncu tutma ve ekonomi değerlendirmesi (V2, 1.1.0)

Tarih: 26.12.2026. Üretimdeki oran, ödül ve kart dağılımı **değiştirilmedi**. Aşağıdaki öneriler proje sahibinin onayını bekler.

**Bu belgede gerçek oyuncu verisi yoktur.** Üretim veritabanı buradan okunmaz. Sayılar yapay oyunculardan ve yerel
denemelerden gelir. Yapay oyuncunun geri dönme oranı bir *girdidir*; oyunun gerçekte kaç kişiyi tuttuğunu göstermez.

## 1. Bugün neyi ölçebiliyoruz?

| Soru | Nerede | Not |
|---|---|---|
| D1, D3, D7, D30 | Yönetim paneli → analiz | D3 göç 126 ile eklendi. "Dönmek" o gün maç başlatmaktır |
| İlk maç, ilk galibiyet, ilk paket | Yönetim paneli → huni | Platform ve ülkeye göre de ayrılır |
| Akademiyi nerede bıraktı? | Huni, `academy_events` | Yalnız analitiğe izin veren oyuncu |
| Maç yapmadan uygulamayı açma | `user_app_days` | Yalnız izin verenler, ilk 8 gün |
| İlk maçtan sonra bırakma, ikinci maça başlama | **Panelde hazır değil** | Aşağıdaki sorgu |

**Düzeltilen ölçüm hatası (126):** paneldeki geri dönme oranı test hesaplarını da sayıyor, günü UTC'ye göre bölüyordu. Gece
00.00-03.00 arasındaki maç önceki güne yazılıyordu. Yayımlandıktan sonra eski ekran görüntüleriyle karşılaştırma yapılmaz.

Test hesapları `metric_exclusions` tablosundadır. Kendi hesabın ve arkadaşların orada değilse sayıları bozar.

```sql
-- İlk maçı bitirip ikinciye hiç başlamayanlar (salt okunur; son 30 gün)
with k as (
  select u.id from users u
  where not u.is_bot and u.deleted_at is null and u.created_at > now() - interval '30 days'
    and not exists (select 1 from metric_exclusions x where x.user_id = u.id)
), m as (
  select k.id, count(m.id) filter (where m.mode <> 'tutorial') as mac
  from k left join matches m on k.id in (m.player1_id, m.player2_id) group by k.id
)
select count(*) as kayit, count(*) filter (where mac >= 1) as ilk_mac,
       count(*) filter (where mac >= 2) as ikinci_mac,
       round(100.0 * count(*) filter (where mac = 1) / nullif(count(*) filter (where mac >= 1), 0), 1) as ilk_mactan_sonra_birakan_yuzde
from m;
```

## 2. İlk dakikalar

| An | Oyuncu ne görür? | Değerlendirme |
|---|---|---|
| İlk 60 saniye | Kayıt, kısa akademi | Akademi atlanabilir ve kaldığı yerden sürer. İnsan süresi ölçülmedi |
| İlk 5 dakika | İlk maç; rakip yoksa bot 11-18 saniyede gelir (ölçülen 13) | Yeni oyuncuya kolay bot gelir. Boş kuyrukta kalmaz |
| İlk 10 dakika | Cebindeki 1.000 altınla iki paket, ilk galibiyet, ilk sandık | En yoğun ödül anı burada |
| İlk yenilgi | Enerji düşer, 25 puan gider; iki yenilgiden sonra bot kolaylaşır | Kart kaybı yok. Uygun |
| İkinci maç | Maç sonunda sonraki hedef yazar | Var; yeterliliği gerçek veriyle ölçülmeli |
| Ertesi gün | Günün Maçı, görevler, sandık bildirimi | Bildirim izne bağlıdır, varsayılan kapalıdır |

## 3. Yapay oyuncularla ilerleme (SENTETİK)

`python -I tool/ekonomi/tutma_simulasyonu.py` — 1.000 yapay oyuncu, 5 davranış grubu, 30 gün, sabit tohum; aynı sonucu verir.
Oranlar yerel veritabanından okunur (göç 124 dahil). Reklam, gerçek para, sezon yolu, kulüp ve etkinlik ödülleri **yoktur**;
gerçek kazanç biraz daha yüksektir. Grupların günlük maç sayısı, kazanma ve dönme oranı varsayımdır.

| Grup | Kişi | Gün | Maç | Paket | Yeni kart | Elmas | Efsane |
|---|---|---|---|---|---|---|---|
| deneyip bırakan | 300 | 1 | 2.0 | 1.9 | 12.5 | 0.12 | 0.01 |
| deneyip bırakan | 300 | 7 | 3.7 | 2.1 | 17.4 | 0.17 | 0.02 |
| deneyip bırakan | 300 | 30 | 10.7 | 3.0 | 39.3 | 0.49 | 0.06 |
| ara sıra gelen | 300 | 1 | 3.0 | 2.0 | 14.5 | 0.08 | 0.00 |
| ara sıra gelen | 300 | 7 | 11.4 | 3.0 | 38.6 | 0.40 | 0.04 |
| ara sıra gelen | 300 | 30 | 43.5 | 6.8 | 120.0 | 1.86 | 0.24 |
| düzenli | 250 | 1 | 8.0 | 2.5 | 28.1 | 0.20 | 0.01 |
| düzenli | 250 | 7 | 45.6 | 7.1 | 119.1 | 1.61 | 0.21 |
| düzenli | 250 | 30 | 193.7 | 21.0 | 323.8 | 7.42 | 0.93 |
| tutkun | 100 | 1 | 20.0 | 4.2 | 52.3 | 0.39 | 0.02 |
| tutkun | 100 | 7 | 133.6 | 17.4 | 232.0 | 4.20 | 0.53 |
| tutkun | 100 | 30 | 569.2 | 49.3 | 462.4 | 14.96 | 1.85 |
| hep yenilen | 50 | 1 | 3.0 | 1.9 | 14.7 | 0.04 | 0.00 |
| hep yenilen | 50 | 7 | 8.0 | 2.1 | 28.1 | 0.18 | 0.00 |
| hep yenilen | 50 | 30 | 27.8 | 3.5 | 79.4 | 0.98 | 0.02 |

| İlk an | deneyip bırakan | ara sıra gelen | düzenli | tutkun | hep yenilen |
|---|---|---|---|---|---|
| ilk galibiyet | %81 ilk gün, %100 toplam, ortanca 1. gün | %89 ilk gün, %100 toplam, ortanca 1. gün | %99 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %54 ilk gün, %100 toplam, ortanca 1. gün |
| ikinci maç | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün |
| ilk paket | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün |
| ilk yükseltme | %74 ilk gün, %98 toplam, ortanca 1. gün | %76 ilk gün, %100 toplam, ortanca 1. gün | %95 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %68 ilk gün, %100 toplam, ortanca 1. gün |
| 3 farklı albüm kartı | %88 ilk gün, %100 toplam, ortanca 1. gün | %93 ilk gün, %100 toplam, ortanca 1. gün | %98 ilk gün, %100 toplam, ortanca 1. gün | %100 ilk gün, %100 toplam, ortanca 1. gün | %94 ilk gün, %100 toplam, ortanca 1. gün |
| aynı albümden 3 kart | %44 ilk gün, %88 toplam, ortanca 1. gün | %56 ilk gün, %100 toplam, ortanca 1. gün | %79 ilk gün, %100 toplam, ortanca 1. gün | %98 ilk gün, %100 toplam, ortanca 1. gün | %64 ilk gün, %96 toplam, ortanca 1. gün |
| ilk albüm bitti | %0 ilk gün, %3 toplam, ortanca 24. gün | %0 ilk gün, %67 toplam, ortanca 19. gün | %1 ilk gün, %100 toplam, ortanca 6. gün | %4 ilk gün, %100 toplam, ortanca 3. gün | %0 ilk gün, %40 toplam, ortanca 22. gün |

### Ne söylüyor?

1. **İlk gün dolu.** Paket alma, yükseltme ve üç farklı albüm kartı çoğunlukla ilk günde olur.
2. **Sonrası uzun.** Ara sıra gelen oyuncu ilk albümünü ortanca 19. günde bitirir; 30 günde üçte biri hiç bitirmez. Albümün
   ödülü de yoktur. İkinci günden albüm bitene kadar orta büyüklükte bir hedef eksik.
3. **Güçlü kart artık çabuk gelmiyor.** Düzenli oyuncu 30 günde ortalama 7,4 Elmas ve 0,9 Efsane bulur. "Beş sandıkta üç
   Elmas" şikâyetine karşı yapılan 124 değişikliğiyle uyumludur.
4. **Çok yenilen oyuncu** ilk gün yarı yarıya hiç kazanamaz. Bu grup için ilk galibiyet önemlidir; bot kolaylaştırması
   (iki yenilgiden sonra) simülasyona katılmadı, yani gerçekte durum bundan iyidir.
5. Maç enerjisi bu davranışlarda kimseyi durdurmadı.

## 4. Öneriler (hiçbiri uygulanmadı)

| # | Öneri | Gözlem | Karar |
|---|---|---|---|
| 1 | Albümde ara ödül, **aynı albümden** üç kartta | "Üç farklı albüm kartı"na oyuncuların yaklaşık %90'ı ilk gün ulaşır; ödül hedef olmaz. Aynı albümden üç kartta ilk gün oranı ara sıra gelende %56'dır. Daha iyisi dördüncü kart olabilir | Ödül türü ve miktarı proje sahibinin |
| 2 | Yedi günlük başlangıç görevleri | Günlük görevler var ama her gün aynı. Yedi gün farklı bir iş (paket aç, yükselt, albüme bak, arkadaş ekle, kulübe gir) oyunu tanıtır | Yeni özellik; ayrı iş |
| 3 | Maç sonunda "sonraki ödüle ne kaldı" çubuğu | Sonraki hedef metni var, ilerleme çubuğu yok | Küçük arayüz işi |
| 4 | İkinci güne yönlendirme | Sandık sayacı başlayınca bildirim izni soruluyor; bu doğru an | Değişiklik gerekmez |
| 5 | Hesap kurtarma | **Şifre sıfırlama yok.** Şifresini unutan oyuncu destek e-postasına kalır. Google/Apple ile giriş önerilmeli, sonra e-posta hizmeti bağlanmalı | E-posta hizmeti seçimi gerekli |

## 5. Deney planı

Aynı anda tek deney. Altyapı hazırdır (yönetim paneli → deneyler).

| Sıra | Deney | Ölçü | Dur |
|---|---|---|---|
| 0 | Deney yok: 14 gün ölç | Gerçek D1, D3, D7, ilk maçtan sonra bırakma | - |
| 1 | Albüm ara ödülü, yarı yarıya | D7; albüm ekranına dönüş | Altın birikimi %10'dan çok artarsa |
| 2 | Maç sonu çubuğu | İkinci maça başlama | İkinci maç oranı düşerse |
| 3 | Yedi günlük görevler | D3 ve D7 | Günlük maç sayısı düşerse |

Her gruba en az 200 gerçek yeni oyuncu girmeden sonuç okunmaz. O sayıda bile yalnız 14 puanlık bir D1 farkı güvenle
görülür (%80 güç, %40 taban). Küçük farklar için daha çok oyuncu gerekir. Oyuncu azken beş gönüllüyle yan yana izlemek daha
çok şey öğretir ([sorular](ILK_OTURUM_SENARYOLARI.md)).
