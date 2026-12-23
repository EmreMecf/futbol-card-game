# 1.0.1 yayın denetimi (23.12.2026)

İncelenen sürüm: mağazaya giden yapı `cedfbe9`, ana dal `ba52dad`.
Düzeltme dalı: `fix/1.0.1-yayin-sorunlari`.

## Doğrulanan ve düzeltilen sorunlar

| # | Sorun | Kanıt | Düzeltme | Nereye gider |
|---|---|---|---|---|
| 1 | **Maçlar donar.** Sunucunun PostgreSQL bildirim bağlantısı koparsa bir daha kurulmaz. Oyuncunun soketi açık kaldığı için uygulama yoklama da yapmaz; rakip hamlesi gelmez. `/api/health` yine "ok" der. | Yerel sunucuda bağlantı kesildi: 14 sn sonra dinleyen bağlantı 0, bildirim ulaşmadı. | Bağlantı kendini yeniler, 30 sn'de bir yoklanır, sonra oyuncu soketleri tazelenir. | Sunucu |
| 2 | **Kısa ağ kesintisi oyuncuyu hesabından atar.** Jeton yenilenirken 429, 503 ya da kopma olursa oturum silinir. | Üç durumda da `giris_ekranina_atildi=true`. | Oturum yalnız sunucu 401/403 derse kapanır. | Uygulama |
| 3 | **Yenileme cevabı yolda kaybolursa** eski jeton geçersiz kalır. | Aynı jetonla ikinci istek 401. | Yenilenmiş jeton 2 dakika daha geçer; çıkışta jeton silinir. | Sunucu |
| 4 | **Ortak IP sınırı.** Jeton yenileme IP başına dakikada 20 ile sınırlıydı; mobil operatörler çok oyuncuyu tek IP'den çıkarır. 1.0.1'de bu sınır 2. sorunu tetikler. | 21. istekten sonra 429. | Yenilemeye ayrı sınır: 300. Giriş ve kayıt 20'de kaldı. | Sunucu |
| 5 | **Askıya alınan oyuncu** oturumunu sınırsız yenileyebiliyordu. | Askıdaki hesapla yenileme 200. | 403 döner; en geç 15 dakikada oturum biter. | Sunucu |

Veritabanı değişikliği (migration) yoktur.

## Açık kalan bulgular

| Öncelik | Bulgu | Kanıt | Yapılacak |
|---|---|---|---|
| Acil | Play "Veri güvenliği": "veri toplanmıyor" | Canlı sayfa, 23.12.2026 | Play Console formu düzeltilmeli |
| Yüksek | Şifre sıfırlama yok | İstemci ve sunucuda kod yok, e-posta gönderimi yok | V2 planı 1.1 |
| Yüksek | Çökme takibi yok | Sentry, Crashlytics ya da `FlutterError.onError` yok | V2 planı 1.1 |
| Orta | Zorunlu güncelleme yok | Sürüm denetimi yalnız mağaza ve reklam ayarında | V2 planı 1.1 |
| Orta | Canlıdaki sunucu sürümü dışarıdan görülemiyor | `/api/health` sürüm vermiyor; Render otomatik yayını kapalı | V2 planı 1.1 |
| Orta | Oyun uçlarında istek sınırı yok | Sınır yalnız giriş, reklam, webhook ve yönetimde | V2 planı 1.1 |
| Orta | Yedek yalnız 3 gün geriye gider | `URETIM_SUNUCUSU_KURULUMU.md` | Düzenli dışa aktarma |
| Düşük | Paket açma isteği tekrar korumasız | `/game/packs/<slug>/open` `Idempotency-Key` almıyor; cevap kaybolursa oyuncu ikinci kez açabilir | V2 planı 1.1 |
| Düşük | Android'de ad "Futbol Card" | `AndroidManifest.xml` | Sonraki yapı |

## Sorunsuz çıkanlar

- Yayın AAB'si: sürüm 1.0.1, adres `https://api.futbolcardarena.com`, gerçek AdMob kimlikleri, 3 işlemci mimarisi.
- Ödeme: ödül yalnız mağaza doğrulamasından sonra; doğrulayıcı yoksa satış kapalı.
- Paket çekilişi sunucuda, bakiye satır kilidiyle düşüyor. Geliştirici uçları üretimde 404.
- Depoda gizli anahtar bulunmadı. 180 paketin hiçbirinde bilinen açık yok (OSV).
- Gizlilik, koşullar, destek, hesap silme ve davet sayfaları 200.
- `cedfbe9` üzerindeki CI hatası telefon düzeni testindendi; `ba52dad` üzerinde CI tamamen yeşil.

## Testler

| Test | Sonuç |
|---|---|
| Sunucu analiz ve testleri | Temiz, 126 geçti |
| Flutter analiz | Temiz |
| Flutter testleri | 29 kalan; hepsi önceden bilinen ekran görüntüsü farkı, yeni hata yok |
| Gerçek yerel sunucuda beş sorunun tekrarı | Hepsi beklenen sonucu verdi |
| Veritabanı testleri | `ba52dad` CI'ında geçti; dalda SQL değişmedi |

**Çalıştırılmadı:** gerçek cihaz, gerçek ödeme ve reklam, dalda tarayıcı uçtan uca testi, canlı sunucuda yük testi.
Yerel ölçüm (40 eşzamanlı istek) canlı kapasiteyi göstermez.
