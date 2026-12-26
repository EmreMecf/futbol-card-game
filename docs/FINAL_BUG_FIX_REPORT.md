# Düzeltme raporu (26.12.2026)

Dal: `fix/v2-genel-yayin-denetimi`. V2, botlar, oranlar, ödüller, fiyatlar ve oyuncu verisi değişmedi.

| Kayıt | Konu |
|---|---|
| `85f21e8` | Mağaza onayı ve satın alma ekranı |
| `1381d0e` | Geri dönme ölçümü (göç 126) |
| `deeae99` | 1.000 yapay oyunculu simülasyon |
| `3c36b91` | Sunucunun düzgün kapanması |
| `7e20a77` | Günün teklifi, kaybolan sipariş, anahtar (göç 125) |
| `af2b15e` | Eskimiş entegrasyon testi |

## 1. Günün teklifi ve gece yarısı

Sunucu her teklife kimlik verir: gün, paket ve fiyat. Uygulama gördüğü kimliği gönderir. Sunucu kendi saatiyle, altını düştüğü
aynı işlemde karşılaştırır. Farklıysa `offer_changed` döner; altın ve kart hareketi olmaz, uygulama yeni teklifi yükleyip
yeniden onay ister. Mağaza açıkken süre dolunca teklif kendiliğinden yenilenir.

## 2. Bağlantı kopması

Alış, anahtarıyla birlikte sunucuda saklanır. `GET /api/economy/daily-shop/order` siparişin yapılıp yapılmadığını söyler, hiçbir şey
satın almaz. Uygulama yalnız bu cevaba inanır; kesinleşmeden kaydı silmez. Bulununca kartlar, altın ve teklif güncellenir.

## 3. Sipariş anahtarı

Siparişin sonucu öğrenilince anahtar cihazdan ve bellekten birlikte silinir. Yalnız o anahtar silinir; süren başka sipariş
etkilenmez. Cihaza yazılamayan kayıt uygulama açık kaldıkça bellekte korunur.

## 4. Gerçek para

Ödülün verilmesi ile mağazaya "tamam" denmesi ayrı izlenir. Onay 20 saniyede bitmezse ya da hata verirse oyuncu elmasını ve
başarı mesajını görür, ekran açılır; onay sonraki yüklemelerde yeniden denenir. Yeniden denemede sunucuya ödül sorulmaz.
Bekleyen ödeme öteki paketleri kilitlemez.

## Uyumluluk ve geri dönüş

- Göç 125 yalnız iki boş alan ekler ve iki işlevi yeniler; 126 yalnız paneldeki ölçümü değiştirir. İkisi de yeniden çalıştırılabilir.
- Kimlik ya da anahtar göndermeyen eski uygulama eskisi gibi çalışır; gece yarısı korumasını almaz.
- Yeni uygulama eski sunucuyla da çalışır: siparişi soramazsa kaydı siler ya da "harcanmadı" demez.
- Eklenen sunucu yolu nedeniyle **önce sunucu, sonra mobil yapı** yayımlanır.

## Değişen dosyalar

- Uygulama: `store_view_model.dart`, `once_operation.dart`, `pending_operations.dart`, `daily_service.dart`, `injection.dart`,
  `purchase_controller.dart`, `store_client.dart`, `store_client_iap.dart`, iki çeviri dosyası, `economy_models.dart`
- Sunucu: `economy_routes.dart`, `bin/server.dart`
- Veritabanı: `125_daily_offer_identity.sql`, `126_retention_measure.sql`
- Araç: `bot_e2e.mjs`, `oyuncu_simulasyonu.mjs`, `tutma_simulasyonu.py` ve ayar kopyası

Tam liste: `git diff --stat dc677e5..HEAD`.
