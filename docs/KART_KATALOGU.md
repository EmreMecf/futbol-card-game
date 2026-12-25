# Kart kataloğu (550 kart)

`122_card_catalog_550.sql` kataloğu 100 karttan 550 karta çıkarır.

| Seviye | Önceki | Yeni | Toplam | Güç |
|---|---|---|---|---|
| Bronz | 30 | 270 | 300 | 45–62 |
| Gümüş | 28 | 102 | 130 | 63–74 |
| Altın | 24 | 56 | 80 | 75–85 |
| Elmas | 12 | 18 | 30 | 86–92 |
| Efsane | 6 | 4 | 10 | 93–99 |

## Kurallar

- Eski 100 kartın kimliği, adı, gücü, mevkisi ve oyunculardaki kopyaları değişmez. Yalnız 81 kartın resmi yenilenir.
- Paket ve sandıkların seviye oranları değişmez: önce seviye, sonra o seviyeden kart seçilir.
- Albümlerdeki 18 kart, kendi seviyesindeki diğer kartlardan 6 kat sık çıkar (`cards.drop_weight`).
- Her kartın kendi resmi vardır: `lib/ui_v21/components/v21_card_art.dart` (mevki, slug'daki ad, resim numarası).

## Simülasyon (yeni, ücretsiz oyuncu; 60 tekrarın ortalaması)

| Günde maç | 30. gün farklı kart | 30. gün kadro seviyesi | 30 günde biten albüm |
|---|---|---|---|
| 2 | 74 → 164 | 3,1 → 2,8 | %73 → %34 |
| 5 | 89 → 300 | 3,9 → 3,6 | %99 → %97 |
| 10 | 94 → 419 | 4,6 → 4,4 | %100 → %100 |

Günlük sandık, reklam ödülü ve mağaza alışverişi hesaba katılmadı.

## Yayın sırası

1. Resim haritasını içeren mobil sürüm yayımlanır.
2. Sunucu dağıtılır; migration kartları açar.

Sıra ters olursa oyun çalışır. Eski sürüm yeni kartlarda mevkiye uygun başka bir resim gösterir ve resimler tekrar eder.

## Yeni kart eklerken

1. Yeni numaralı bir migration'a kart satırını ekle, ardından `fill_card_attributes()` çağır.
2. Kullanılmayan bir resim bul ve `v21_card_art.dart` dosyasına satırını ekle.
3. `test/ui_v21/v21_card_art_test.dart` içindeki dosya listesini ve sayıyı güncelle.

Kart geri alınacaksa silme; `is_active = false` yap. Oyuncu o karta sahip olabilir.
