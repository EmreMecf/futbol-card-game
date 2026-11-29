# Mağaza sandbox ve iki cihazlı test rehberi

Durum: **hiçbiri çalıştırılmadı** (mağaza hesabı, gerçek cihaz yok →
`BLOCKED`). Gerçek tahsilat ve gerçek reklam bu testlerde de kapalı kalır.

## 0. Ortak hazırlık

1. Staging sunucusuna 070–075 migration'larını uygula.
2. Test sağlayıcı kullanılacaksa veritabanını **bir kez** damgala
   (damgasız veritabanında sunucu açılmaz):

   ```sql
   update app_environment set stage = 'staging';
   ```

   Üretim veritabanında ise `'production'` yaz (geri alınamaz).
3. `DEPLOY_STAGE=staging`. Test oyuncularını monetizasyon beyaz listesine ekle.
4. Her senaryodan sonra yönetim panelinde satın alma / hata kayıtlarını kontrol et.

## 1. Google Play (gerekli: geliştirici hesabı, dahili test kanalı)

1. İmzalı AAB'yi dahili test kanalına yükle (`key.properties` ile).
2. Lisans test hesaplarını ekle; ürünleri `STAGING_AND_RELEASE_SETUP.md` §3'e göre oluştur.
3. Hizmet hesabı ve Pub/Sub RTDN (`GOOGLE_*` değişkenleri).

| # | Adım | Beklenen |
|---|---|---|
| G1 | Test kartıyla elmas paketi | elmas bir kez; panelde `acknowledged` |
| G2 | Satın alırken uygulamayı kapat, aç | açılışta teslim |
| G3 | "Yavaş test kartı, onaylanır / reddedilir" | onayda teslim, redde yok |
| G4 | Aynı jetonla tekrar doğrulama | ikinci ödül yok |
| G5 | Play Console'dan tam iade | elmas geri; harcanmışsa borç |
| G6 | Premium sezon yolu alımı ve iadesi | güçsüz ödüller; geri alma |

## 2. Apple sandbox (gerekli: Apple Developer, macOS, iPhone)

1. App Store Connect ürünleri, sandbox test kullanıcısı, App Store Server API anahtarı.
2. Sunucu bildirim adresi (V2, sandbox): `https://<staging>/api/webhooks/apple`.

| # | Adım | Beklenen |
|---|---|---|
| A1 | "Test bildirimi iste" (App Store Server API) | sunucu **200**; imza reddi günlüğü yok |
| A2 | Sandbox satın alma | elmas bir kez |
| A3 | İade isteği (`beginRefundRequest`) | `REFUND` bildirimi, elmas geri |
| A4 | Uydurma `signedPayload` gönder | **401** |
| A5 | Satın alırken uygulamayı kapat | `ONE_TIME_CHARGE` ile teslim |

A1 ilk kez gerçek Apple sertifika zincirini dener: zincir doğrulaması bugün
yalnız **sahte test zinciriyle** doğrulandı.

## 3. İki fiziksel cihaz (PvP + emoji)

Hazırlık: iki Android telefon, staging APK, iki ayrı hesap; panelden
Emoji ayarları → açık.

| # | Adım (A ve B cihazı) | Beklenen |
|---|---|---|
| D1 | İkisi eşleşir, tam maç | sonuç iki cihazda aynı |
| D2 | A emoji gönderir (10 emojinin her biri) | B'de 1–2 sn içinde, kesintisiz, bir kez |
| D3 | A art arda dokunur | 3 sn bekleme; B tek tek görür |
| D4 | B rakibi susturur | B görmez, A etkilenmez |
| D5 | B uçak modu 20 sn, sonra açar | maç sürer; eski emojiler **gelmez**, yenisi gelir |
| D6 | B uygulamayı arka plana alıp döner | bağlantı yenilenir, düğme görünür |
| D7 | Maç biter | emoji düğmesi yok |
| D8 | A hesabını siler (maç yokken) | çıkış; B'nin geçmişinde ad `silindi_…` |
| D9 | "Hareketi azalt" açık | emoji duran görsel |
| D10 | Ayarlardan "Maçta emojiler" kapalı | düğme yok, gelen görünmez |

## 4. Düşük donanımlı cihaz performansı

```powershell
flutter run --profile -d <cihaz>
```

DevTools → Performance / Memory. Ölç ve yaz: maçta emoji gönderirken ortalama
ve en kötü kare süresi (hedef ≤16 ms, en kötü ≤32 ms); emoji koleksiyonu,
mağaza ve sezon ekranında bellek; 10 maç sonunda bellek geri iniyor mu.

| Cihaz | Android | RAM | Kare (ort. / en kötü) | Bellek | Not |
|---|---|---|---|---|---|
| | | | | | |
