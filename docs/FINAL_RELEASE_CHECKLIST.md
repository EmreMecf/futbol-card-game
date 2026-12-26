# Yayın kontrol listesi (1.1.0)

Sıra önemlidir. Karar: 🟡 CONDITIONAL GO ([neden](FINAL_PRODUCTION_AUDIT_V2.md)).

## Hazır olanlar

| Konu | Durum |
|---|---|
| Sürüm | 1.1.0. Son yapılar Android 7, iOS 119; yenileri **daha büyük** olmalı. Kesin sayıya mağazada bak |
| İmza | Mağaza paketi anahtar olmadan üretilmez. İmza dosyalarına dokunulmadı |
| Üretim adresi | Yayın iş akışı `production` seçilince doğru adresi kullanır |
| Deneme satın alma | Kapalı; yalnız staging ile açılabilir, yoksa iş akışı durur |
| Gizlilik, destek, hesap silme, `app-ads.txt` | 26.12.2026'da canlıda açıldı |
| Uygulama içinden hesap silme | Var |
| İzinler | İnternet ve yeniden başlayınca bildirim kurma; bildirim izni ayrıca sorulur |
| Yedek alma kapalı (`allowBackup=false`) | Oturum bilgisi buluta gitmez |
| Eski uygulama | 1.0.1 yeni sunucuyla çalışır |
| Şifre sıfırlama | **Yok** |
| Çökme takibi | **Yok** |

## Senin yapacakların

1. GitHub Desktop'ta önce `main` klasöründeki bekleyen kaydı (paket oranları) gönder.
2. `D:\futbol-card-v2` deposunda `fix/v2-genel-yayin-denetimi` dalını yayımla ve birleştirme isteği aç. **CI yeşil olmadan birleştirme.**
3. Render → veritabanı → Export. Dosyanın indiğini ve boş olmadığını gör.
4. Birleştir. Render → `futbol-card-api` → Manual Deploy. Günlükte `Hazir: 125 migration dogrulandi` yazmalı.
5. Oyunda giriş, bir maç, bir paket ve günün teklifini dene.
6. Actions → Android Play: `production`, `test_monetization` kapalı, yapı numarası 7'den büyük.
7. Actions → iOS TestFlight: `production`, `test_monetization` kapalı, yapı numarası 119'dan büyük.
8. Gerçek telefonda, mağazanın deneme hesabıyla: elmas paketi al, elmas bir kez gelsin, aynı paketi yeniden al. Ödeme sırasında
   uçak modunu aç, sonra uygulamayı yeniden aç.
9. İki telefonla: dereceli maç, Günün Maçı, davet bağlantısı, maçta Wi-Fi'dan mobile geçiş, kilit ekranı.
10. Play Console → Veri güvenliği formunu gerçeğe göre düzelt. Apple'a ret yanıtını yaz.
11. Test hesaplarını yönetim panelinde ölçüm dışına al.

## Geri dönüş planı

| Sorun | Yapılacak |
|---|---|
| Günün teklifi | Yönetim panelinden `daily_shop` kapatılır; sunucu yayımlamak gerekmez |
| Satın alma | Panelden `iap_enabled` kapatılır. Ödenmiş işlemlerin teslimi sürer: kapatma yalnız yeni satışı durdurur |
| Günün Maçı araması ya da V2 | `scripts/production-gercek-rakip-kapat.sql`, `scripts/production-v2-kapat.sql` |
| Sunucu | `server/` ve `packages/` önceki kayda alınır, `database/migrations/` **kalır**. Render "Rollback" kullanılmaz: eski görüntü yeni göçü tanımaz, açılmaz |
| Mobil | Play'de aşamalı dağıtım durdurulur; Apple'da aşamalı yayın duraklatılır |
| Veri | Son çare 3. adımdaki yedek; arada oynananlar kaybolur |

Hiçbir geri dönüş oyuncu verisi silmez (yedekten dönüş dışında).

## İlk gün izlenecekler

`event_payout_problems()` 0 satır · `economy_errors` aynı başlıkta 5'i geçmemeli · bekleyen satın alma doğrulamaları · destek e-postası.
