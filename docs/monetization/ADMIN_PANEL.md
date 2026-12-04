# Yönetim Paneli (069)

Adres: `https://<sunucu>/admin`. Sunucuya gömülü, çerçevesiz HTML/CSS/JS;
yalnız `/api/admin/*` gerçek verisini gösterir.

## Kurulum (bir kez)

1. Gizli anahtar üret ve sunucu ortamına koy (depoya yazma):
   ```bash
   cd server && dart run bin/admin_setup.dart --anahtar
   ```
   Render → Environment → `ADMIN_SECRET_KEY`. Anahtar yoksa panel kapalı (503).
2. Yönetici olacak kişinin oyuncu hesabı olmalı. Veritabanı erişimi ve aynı
   `ADMIN_SECRET_KEY` olan bir makinede:
   ```bash
   cd server && dart run bin/admin_setup.dart oyuncu-adi giris-adi owner
   ```
   Parola iki kez sorulur (ekrana yazılmaz, en az 12 karakter). Çıkan
   doğrulama anahtarını (otpauth) kimlik doğrulama uygulamasına ekle; bir daha
   gösterilmez. Aynı komut parolayı ve anahtarı yeniler.

## Güvenlik

| Konu | Uygulama |
|---|---|
| Ayrı kimlik | Oyuncu jetonu yönetim uçlarında geçmez |
| İki aşama | TOTP (RFC 6238); aynı kod ikinci kez geçmez; anahtar AES-256-GCM ile şifreli |
| Deneme sınırı | 5 hatada 15 dk kilit; giriş ucu dakikada 10 istek; hata mesajı hangi bilginin yanlış olduğunu söylemez |
| Oturum | HttpOnly + SameSite=Strict + Secure çerez; 15 dk boşta, 8 saat mutlak; rol değişince düşer |
| CSRF | Değiştiren istek `X-CSRF-Token` + aynı Origin |
| Kritik işlem | Son 5 dakikada yeniden TOTP (acil kapatma muaf) |
| Gerçek para | owner + yeniden doğrulama + `GERCEK PARA AC` ifadesi |
| Denetim | Her değişiklik gerekçeyle değiştirilemez kayda |
| Tarayıcı | CSP `script-src 'self'`, çerçeveye alınamaz, değerler yalnız metin olarak yazılır, CSV formül enjeksiyonuna karşı kaçışlı |

## Sayfalar

Dashboard, reklam, ürün kataloğu, elmas paketleri, kozmetik, başlangıç
paketleri, premium sezon, satın alma geçmişi, iade ve hata, ekonomi
analitiği, A/B deneyleri, segmentler, yönetici rolleri (yalnız owner),
denetim, sistem ayarları, acil kapatma.

## Kozmetik ürünleri (074)

* Liste: paketli görselin önizlemesi (emojide animasyon), ad, tür, nadirlik,
  sıra, en düşük uygulama sürümü, sahip ve teklif sayısı.
* Düzenle: ad, açıklama, nadirlik, katalog sırası (operator, gerekçeli).
* Yeni ürün: yalnız `app_assets`'te olup ürünü olmayan görselden. Yeni görsel
  uygulama sürümü ve migration ile gelir.
* Teklif oluştur: her zaman taslak; fiyat, durum, kampanya tarihleri
  "Kozmetik yönetimi"nde. Görseli olmayan teklif yayına alınamaz; eski
  uygulama sürümüne satılmaz.
* Sezon ödülü: yalnız **başlamamış** sezonların premium yolu. Süren ve biten
  sezonların tabloları ve ücretsiz yol değişmez.
* Düzenlenen adların İngilizce çevirisi yoktur (uygulama sunucu metnini
  sözlükten çevirir).

## Bilinen sınırlar

* Yeni ürün ya da teklif **oluşturma** yok (durum/fiyat değiştirme var).
* "Gerçek gelir" bağlı değil: mağaza raporlama API'leri entegre edilmedi.
* Hız sınırı sunucu belleğinde (tek örnek).
* CSV en fazla 10.000 satır.
* Panelin otomatik tarayıcı testi yok; yerel deneme elle yapıldı.