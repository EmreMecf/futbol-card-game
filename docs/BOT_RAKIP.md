# Rakip bulunamayınca gelen botlar

Göç: `108_match_rivals.sql`. Anahtar: `bots_v1`; `109_enable_match_rivals.sql` sunucu yayımlanınca bir kez açar.
Kapatmak için `scripts/production-v2-kapat.sql` (öteki V2 özelliklerini de kapatır).
Yalnız sunucu özelliğidir; yayındaki 1.0.1 uygulamasıyla da çalışır.

## Nasıl çalışır

| Konu | Kural |
|---|---|
| Ne zaman gelir | Tek arayan için sunucu eşiği 11–18 saniye. Dört saniyelik sorgularla genellikle 12–20 saniye. Engellenmemiş güncel arayan varsa eşik 32 saniye. Uygun insan rakip önceliklidir. |
| Kimlik | Kendi adı ve avatarı olan 72 kalıcı hesap. Hepsi doluysa havuz büyür. Son sekiz rakip tekrar gelmez |
| İstatistik | Puan, galibiyet ve mağlubiyet yalnız oynanan maçlardan oluşur; uydurma sayı yazılmaz |
| Kadro | Oyuncunun kadrosuyla aynı mevki ve sınıf, yakın güç; aynı kart iki kez yok |
| Hamle | 2-9 saniyede. Bot oyuncunun elini görmez, sonuç önceden belli değildir |
| Ödül | Normal dereceli maç: puan ±25, altın, sandık, enerji |
| Görünmediği yer | Sıralama, oyuncu arama, yönetim raporları. Yönetim panelinde "bots" süzgeciyle görünür |

## Zorluk

| Seviye | Ne zaman | Güç farkı | En iyiye öncelik | Yasal taktik kullanımı |
|---|---|---|---|---|
| -2 çok kolay | İlk üç dereceli maç; üst üste iki yenilgi | -2 | %30 | %12 |
| -1 kolay | Son maç yenilgi; son on maçın yarısından azı galibiyet | -1 | %45 | %24 |
| 0 denk | Öteki durumlar | 0 | %50 | %30 |
| 1 zor | Üst üste üç galibiyet | +1 | %65 | %42 |

113 ile dereceli taktik kararı bir kez verilir. 108 ve 041 birlikte çalışırken gözlenen koşullu olasılıklar korunur. En iyiye öncelik verilmeyen turda tüm yasal adaylar arasında eşit çekiliş yapılır. Beraberlik yenilgi serisini kesmez. Son on maçın düşük galibiyet oranı üç galibiyet kuralından önce değerlendirilir.

Master ve üstünde (1625+) seviye bir basamak artar.

## Ölçüm (24.12.2026, yerel simülasyon)

Başlangıç kadrosuyla üst üste 20 maç, üç yapay oyuncu tipi, tip başına 160 maç ("zor" seviyesi bu ölçümden sonra
biraz sertleştirildi):

| Oyuncu | Kazanma | En uzun yenilgi serisi |
|---|---|---|
| Acemi | %59-63 | 2-3 |
| Orta | %74-79 | 2 |
| Usta | %74-76 | 2 |

Güç farkı çok etkilidir: 8 puan zayıf bot her maçı kaybediyor, 1 puan güçlü ve iyi oynayan bot çoğunu kazanıyordu.
Gerçek oyuncularda oran farklı çıkabilir. Bir hafta sonra şu sorguyla bakılıp `_rival_params` ayarlanır:

```sql
select l.level, count(*) as mac,
       round(100.0 * count(*) filter (where not w.is_bot) / nullif(count(*), 0)) as oyuncu_kazanma
from match_bot_level l join matches m on m.id = l.match_id left join users w on w.id = m.winner_id
where m.status = 'finished' group by 1 order by 1;
```

## Metin kuralı

Maçta rakibin bot olduğu yazmaz. Uygulamada dereceli maç için "gerçek rakip" de **denmez**: bot gelebildiği için yanlış
olur ve mağaza incelemesinde yanıltıcı bilgi sayılabilir. Metin "Sana denk rakip" oldu.
