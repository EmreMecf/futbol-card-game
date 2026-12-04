# Eksik görsel listesi

Tarih: 29 Kasım 2026. Burada yazan hiçbir görsel teslim edilmedi; oyunda
yerlerine mevcut vektör çizimler kullanılıyor ya da ürün kapalı.

## Ortak kurallar

- PNG, **gerçekten saydam** zemin (koyu sayfa zemini değil). Her görsel ayrı dosya.
- Yazı, fiyat ve açıklama görsele gömülmez.
- Kaynak `art_source/` altına; boru hattı uygulama dosyasını üretir.
- Kenarlarda en az **%8 boşluk** (kırpılma olmasın).

## 1. Yeniden üretilmesi önerilen emojiler

Orta karelerde karakter tuvale değiyor; kenarda düz kesik görünüyor.

| Emoji | Üst kenar | Yan kenar (16 / 12 kare içinde) |
|---|---|---|
| `captain_shocked` | saç, 5 kare | dirsekler, 16 kare |
| `captain_victory` | **kupa**, 3 kare | kol, 11 kare |
| `captain_laugh` | saç, 1 kare | kol, 16 kare |
| `captain_angry` | — | kol, 16 kare |
| `captain_thumbsup` | — | kol, 14 kare |

İstenen: 288×288 ya da 384×384, 12–16 kare, 1,4–1,8 sn, saydam, karakter
tuvalin %84'ü içinde, orijinal sakallı Efsane Kaptan.

## 2. Futbolcu kartı çerçevesi (kategori henüz yok)

- Oran **kartla aynı** (`V21PlayerCard.baseWidth : baseHeight`), en az 600 px yükseklik.
- Orta alan saydam. Güç dairesi (sol üst), mevki hapı (sağ üst), ad plakası
  (alt) ve nadirlik yıldızları **örtülmemeli**; süs yalnız dış kenarda.
- Nadirlik renkleriyle (bronz, gümüş, altın, elmas, efsane) karışmayacak biçim.

## 3. Forma (gerçek skin)

Mağaza simgesi yetmez. Karakter çizimine uygulanacak:

- mevcut karakter görselleriyle **aynı poz ve kadrajda** yalnız forma katmanı,
  ya da forma / şerit / yaka için üç ayrı maske,
- yüz ve saç değişmez.

Bugün: forma yalnız profil avatarında renk olarak uygulanıyor.

## 4. Arena / stadyum teması (gerçek zemin)

- Telefon dikey: 1170×690 üst gök bandı; web: 1672×941.
- Alt kenar zemine yumuşak geçmeli; kartların arkasında kontrast düşük kalmalı.

## 5. Karşılığı olmayan teslim edilmiş çizimler

Yeşil forma ve taçlı profil simgesi paketlenmedi: oyunda ürünü yok.

## 6. Görseli olmayan eşyalar

Sandık hızlandırıcı, etkinlik bileti, sezon rozetleri, kaptan bandı, gol /
giriş / açılış efektlerinin mağaza simgeleri, `frame_season1`, lig ve diğer
pas çerçeveleri.
