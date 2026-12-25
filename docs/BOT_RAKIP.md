# Rakip bulunamayınca gelen botlar

Göçler: `108_match_rivals.sql`, `113_matchmaking_reliability.sql`, `114_rival_bots.sql`. Anahtar: `bots_v1`; 109 bir kez
açar. Yalnız sunucu özelliğidir; yayındaki 1.0.1 uygulamasıyla da çalışır. Yalnız kart devri olmayan kurallarda
(sürüm 5) gelir.

## Nasıl çalışır

| Konu | Kural |
|---|---|
| Ne zaman gelir | Aramada başka oyuncu yoksa 11-18 saniyede. Başka biri arıyorsa 32 saniye beklenir |
| İnsan önceliği | Uygun gerçek oyuncu her aramada önce denenir. Adaptif eşleştirmede beşten az arayan varsa puan farkı sınırı 30 saniyede kalkar; beş ve üstünde 60 saniyede kalkar, yani bot daha önce gelebilir |
| İptal | Her aramanın kimliği vardır. İptalden sonra gelen eski istek kuyruğa girmez, bot başlatmaz |
| Enerji | Enerjisi biten oyuncu kuyruktan çıkarılır; rakip olarak seçilmez |
| Kimlik | Kendi adı ve avatarı olan kalıcı hesaplar. Son sekiz rakip tekrar gelmez |
| Havuz | Meşgul hesap atlanır; hepsi doluysa tek hesap eklenir |
| İstatistik | Puan, galibiyet ve mağlubiyet yalnız oynanan maçlardan oluşur |
| Kadro | Oyuncunun kadrosuyla aynı mevki ve sınıf, yakın güç; aynı kart iki kez yok |
| Hamle | 2-9 saniyede; mevki aşamasında son 2 saniyeye kalmaz. Bot oyuncunun elini görmez |
| Ödül | Normal dereceli maç: puan ±25, altın, sandık, enerji |
| Görünmediği yer | Sıralama, oyuncu arama, yönetim raporları. Panelde "bots" süzgeciyle görünür |

## Zorluk

| Seviye | Ne zaman | Güç farkı | En iyi kartı seçme (p) | Taktik (p) |
|---|---|---|---|---|
| -2 çok kolay | İlk üç dereceli maç; üst üste iki yenilgi | -2 | %30 | %20 |
| -1 kolay | Son maç yenilgi; son on maçın yarısından azı galibiyet | -1 | %45 | %40 |
| 0 denk | Öteki durumlar | 0 | %50 | %50 |
| 1 zor | Üst üste üç galibiyet | +1 | %65 | %70 |

Master ve üstünde (1625+) seviye bir basamak artar.

Tablodaki p, zar olasılığıdır; maçta görülen oran değildir:

- **En iyi kart:** zar tutmazsa eldeki kartlardan rastgele seçilir, o da en iyisi olabilir. Aday sayısı n ise görülen
  oran `p + (1-p)^n / n`.
- **Taktik:** zar tuttuktan sonra enerji ve durum koşulu da aranır. Görülen oran yaklaşık `p × 0,60`.

## Ölçüm (25.12.2026, SENTETİK)

Gerçek oyun motoru, yapay oyuncu. Seviye ve tarz başına 375 maç; hata payı yaklaşık ±5 puan. İnsan verisi değildir.
Yeniden üretmek: `tool/ekonomi/bot_denge.sh`.

Oyuncunun kazanma yüzdesi, 114 öncesi → sonrası:

| Oyuncu tarzı | -2 | -1 | 0 | +1 |
|---|---|---|---|---|
| Hep en güçlü kart | 94,7 → 95,2 | 80,8 → 87,5 | 64,8 → 70,1 | 44,5 → 47,2 |
| Rastgele | 93,3 → 95,2 | 78,4 → 77,3 | 72,3 → 63,7 | 41,1 → 48,0 |
| Enerjiyi sona saklayan | 94,4 → 91,2 | 73,1 → 77,6 | 53,1 → 58,4 | 30,4 → 32,0 |

Botun kart kararları, 114 öncesi → sonrası (seviye başına 9.200-10.650 karar):

| Ölçü | -2 | -1 | 0 | +1 |
|---|---|---|---|---|
| Taktik kullanma, % | 12,3 → 12,3 | 22,5 → 22,9 | 27,9 → 27,1 | 35,4 → 35,2 |
| Dört adaydan en güçlüsü, % | 35,3 → 34,7 | 48,0 → 48,7 | 50,4 → 52,1 | 64,6 → 67,4 |

Zorluk yükseltilmedi. Bir hücrede (rastgele oyuncu, 0 seviyesi) oran 72,3'ten 63,7'ye indi; ötekilerde fark hata payı
içindedir ya da oyuncunun lehinedir. Canlı oran bir hafta sonra bu hücre için özellikle bakılmalıdır.

Bekleme (sentetik kuyruk, `tool/ekonomi/kuyruk_olcum.sql`), saniye:

| Eşleştirme | Seyrek p50/p95, bot | Orta p50/p95, bot | Yoğun p50/p95, bot | En büyük insan puan farkı |
|---|---|---|---|---|
| adaptive, 118 öncesi | 12/20, %54 | 2/13, %6 | 1/8, %1 | 712 |
| adaptive, 118 | 12/20, %55 | 2/16, %12 | 1/9, %2 | 386 |
| combined | 16/32, %69 | 9/32, %25 | 2/32, %8 | 349 |

Gerçek oran için bir hafta sonra:

```sql
select l.level, count(*) as mac,
       round(100.0 * count(*) filter (where not w.is_bot) / nullif(count(*), 0)) as oyuncu_kazanma
from match_bot_level l join matches m on m.id = l.match_id left join users w on w.id = m.winner_id
where m.status = 'finished' group by 1 order by 1;
```

## Verilen kararlar (25.12.2026)

- Puan farkı beklemeyle en çok 400'e açılır (118). Uygun kişi yoksa bot gelir. Bot kapatılırsa 400'den uzak iki oyuncu eşleşmez.
- +1 seviyesi yumuşatılmaz: enerjisini saklayan oyuncunun %32 kazanması kabul edildi.

## Ürün kararı bekleyenler

- Üç galibiyetlik seri, son on maçı kötü olan oyuncuyu da zor seviyeye çıkarır mı?

## Metin kuralı

Maç içinde rakibin bot olduğu yazmaz. Uygulamada dereceli maç için "gerçek rakip" **denmez**; "Sana denk rakip" yazar.
Maça hazırlık ekranında, uygun rakip bulunamazsa maçın bir botla başlayabileceği yazar.
