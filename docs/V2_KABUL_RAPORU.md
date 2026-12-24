# V2 son kabul raporu

Tarih: 24.12.2026. Dal: `feature/arena-v2`. Karşılaştırılan yayın: 1.0.1 (`cedfbe9`).
Bütün denemeler bu bilgisayarda, geçici veritabanında yapıldı. Canlı sunucuya, canlı veritabanına ve gerçek
hesaplara dokunulmadı.

## Karar

| Parça | Karar | Neden |
|---|---|---|
| V2 sunucusu, anahtarlar kapalı | Yayın adayı | Yükseltme, eski uygulama ve geri alma denendi; engel bulunmadı |
| V2 web uygulaması, anahtarlar kapalı | Yayın adayı | Gerçek Chromium'da denendi |
| V2 Android | Doğrulama eksik | Deneme paketi (arm64, debug) yerelde derlendi; gerçek telefonda denenmedi |
| V2 iOS | Doğrulama eksik | Windows'ta derlenemez; GitHub'daki iOS çalışması ve gerçek iPhone gerekir |
| V2 özelliklerini oyunculara açmak | Henüz değil | Önce gerçek telefon ve beş gönüllüyle deneme |

Yayın için proje sahibinin ayrıca onayı gerekir. Bu rapor hiçbir şeyi yayımlamaz.

## Kabul maddeleri

| Madde | Nasıl denendi | Sonuç |
|---|---|---|
| Temiz kurulum | Boş veritabanına üretim betiğiyle 106 göç; ayrıca 094–107 göç testleri | Geçti |
| 1.0.1'den güncelleme, sunucu | 1.0.1 üretim betiğiyle kuruldu, hesap ve maç oluşturuldu, aynı betikle V2'ye geçildi: 15 yeni göç | Geçti |
| Hesap ve envanterin korunması | 98 tablonun her satırı önce ve sonra karşılaştırıldı | Oyuncu tabloları birebir aynı; yalnız 4 katalog tablosuna ve göç listesine yeni satır eklendi |
| 1.0.1'den güncelleme, uygulama | Aynı adreste 1.0.1 web uygulamasının yerine V2 konuldu | Yeniden giriş istemedi; altın, elmas, kart ve puan aynı |
| Güncelleme sırasında süren maç | 1.0.1'de 4. tura gelmiş maç V2 sunucusunda sürdürüldü | Normal bitti; eski oturum jetonları geçerli |
| Eski uygulama, yeni sunucu | 1.0.1 robotu dereceli ve arkadaş maçı oynadı; 1.0.1 web uygulamasında 10 sayfa gezildi | Anahtarlar kapalıyken ve hepsi açıkken hatasız |
| Yeni uygulama, eski sunucu | V2 web uygulaması 1.0.1 sunucusuna bağlandı | Çökme yok; V2 sayfaları "Bağlantı sorunu, tekrar dene" gösterir |
| Bağlantı kaybı | Tarayıcıda maç sırasında bağlantı 9 saniye kesildi | Uyarı göründü; 7,2 saniyede aynı tur ve skorla döndü |
| Sunucunun yeniden başlaması | Tarayıcıda maç sırasında sunucu 6 saniye kapatıldı | 1,8 saniyede aynı tur ve skorla döndü |
| İki cihaz | Aynı hesap iki tarayıcıda aynı maçı açtı; aynı anda iki mevki ve iki kart gönderildi | Aynı skor; her turda tek hamle kaydedildi; tek maç açıldı |
| Hepsi açık, hepsi kapalı | 18 sayfa telefon, 12 sayfa 1920×1080, 12 sayfa 1366×768 İngilizce | Sayfa ve konsol hatası yok |
| Geri alma | Aşağıda | Oyuncu verisi silinmedi |

## Geri alma planı

**Render'daki "Rollback" düğmesi V2'den 1.0.1'e dönmek için çalışmaz.** 1.0.1 görüntüsü, veritabanında tanımadığı göçü
görünce bilerek açılmaz (`veritabaninda olup imajda olmayan migration`). Denendi; sunucu kapalı kalır.

1. **Özelliği kapat.** Üretim veritabanında `scripts/production-v2-kapat.sql` çalıştırılır. Yeni sürüm yayımlamak
   gerekmez. Denendi: tek ayar satırı ekler, başka hiçbir tablo değişmez, ikinci çalıştırmada bir şey yapmaz.
   Anahtar yeniden açılınca kulüp, vitrin, seri ve öteki kayıtlar geri gelir.
2. **Sunucu kodunu geri al (yalnız 1. adım yetmezse).** `server/` ve `packages/` 1.0.1 hâline döner,
   **`database/migrations/` olduğu gibi kalır**, sonra yeni yayın yapılır. Denendi: 1.0.1 sunucusu V2 veritabanında dereceli
   ve arkadaş maçını hatasız oynattı; V2 kayıtları yerinde kaldı. Önce 1. adım yapılmalıdır.
3. **Veritabanını geri yüklemek son çaredir.** Render Recovery son 3 güne döner, ama dönülen andan sonraki maç, satın alma ve
   kayıtlar kaybolur.

## Bulunan ve düzeltilen hatalar

İkisi de 1.0.1'de de vardır; V2 ile düzelir.

- Türkçede "kaleci", "mevki", "taktik" ve "seviye" küçük harfe çevrilirken "i" çift noktalı görünüyordu.
- İngilizcede sonraki ligin adı Türkçe kalıyordu ("Amatör 2 in 25 trophies").

## Bilinen sınırlar

- Bilgisayar disk ve işlemci yükü altındayken sunucu 10 saniyede veritabanı bağlantısı alamayıp 500 verdi. Aynı deneme
  yüksüzken 4 istemci ve 830 istekle, ardından tarayıcıda tam maçla tekrarlandı: 500 yok, kilitlenen sorgu yok. Bu bir yük testi değildir.
- On maçta da teslim olan oyuncu haftalık 100 altını alır.
- Yeni düzen, hesabın o cihazdaki ilk açılışında ayar gelene kadar bir an eski görünebilir; sonraki açılışlarda görünmez.
- Yerel PostgreSQL ve `ENVIRONMENT=development` kullanıldı; üretimdeki şifreli veritabanı bağlantısı denenmedi.
- Dostluk rövanşı ve antrenmana erken geçiş tarayıcıda açılmadı; bunlar yerel sunucu ve ekran testleriyle denendi.
- Bronz Kupası hafta içi kapalı olduğundan tarayıcıda yalnız bekleme ekranı görüldü.

## Çalıştırılmadı

Gerçek telefon, iOS derlemesi, CI, yönetim panelinin tarayıcıda açılması, gerçek oyuncu testi, yük testi, 07 için gerçek telefonda kare ölçümü.
