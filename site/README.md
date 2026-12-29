# futbolcardarena.com (statik site)

Derleme yok; dosyalar olduğu gibi yayımlanır (Cloudflare Pages, kök dizin `site`).

| Adres | Dosya |
|---|---|
| `/` | `index.html` — animasyonlu tanıtım sayfası (`landing.css`, `landing.js`, görseller `img/`, yazı tipi `fonts/`) |
| `/gizlilik` | Gizlilik Politikası ve KVKK aydınlatma (Türkçe, geçerli metin) |
| `/privacy` | Privacy Policy (İngilizce özet) |
| `/kosullar` | Kullanım Koşulları |
| `/hesap-silme` | Hesap silme yolları (form: `api.futbolcardarena.com/account-delete`) |
| `/destek` | Destek ve SSS |
| `/rehber/` | Oyun rehberi: yedi sayfa (`rehber/`, stil `rehber/rehber.css`) |
| `/kartlar/` | Bütün kartlar; `index.html` üretilir: `tool/site/kartlar_sayfasi.py` (kart ya da güç değişince yeniden çalıştırılır) |
| `/haberler/` | Haber yazıları |
| `/sitemap.xml` | Google'a sayfa listesi; yeni sayfa eklenince güncellenir |
| `/app-ads.txt`, `/ads.txt` | Reklam yayıncı kimliği |

Yasal metinler kod ve veritabanındaki gerçek davranıştan yazıldı (saklama
süreleri, rızalar, hesap silme). Avukat incelemesi önerilir. Metin değişirse
sürüm ve tarih güncellenir; uygulamadaki rıza metni değişirse
`kPrivacyTextVersion` artırılır.

Uygulamada bir davranış değişirse (yeni veri, yeni SDK, yeni saklama süresi)
bu metinler ve mağaza veri beyanları da güncellenmelidir.

## Oyun rehberi

Sayılar oyunun kurallarından alındı (28.12.2026, göç 126 sonrası). Aşağıdakiler değişirse ilgili sayfa da güncellenir:

| Değişen | Sayfa |
|---|---|
| Taktik bonusu, maliyeti, maç enerjisi | `taktikler`, `nasil-oynanir` ve ana sayfadaki taktik bölümü |
| Paket ya da sandık oranı, fiyatı, kart sayısı | `kartlar` |
| Seviye eşiği, kopya ve altın maliyeti, lig sınırı | `kadro-kurma`, `oyun-modlari` |
| Etkinlik kuralı ya da ödülü | `oyun-modlari` |
| Yeni sürüm | `guncellemeler` |

AdSense betiği yalnız ana sayfada, rehberde, kart kataloğunda ve haberlerde bulunur; yasal sayfalarda, destekte ve davet sayfasında yoktur.

## Tanıtım sayfası

- Dış kütüphane yok: 3D efektler CSS ile, tribün ve flaşlar `landing.js` içindeki küçük bir canvas ile çizilir.
- Karakter görselleri `assets/v21/characters/` klasöründen kopyalandı (`img/cNNN.webp`).
- App Store bağlantısı uygulama onaylanınca `landing.js` **ve** `davet.js` başındaki `APP_STORE_URL` değişkenine yazılır; boşken düğme "Çok yakında" görünür.
- `davet.html` / `davet.js` / `davet.css`: arkadaş davet sayfası. `futbolcardarena.com/d/KOD` adresi Worker ile bu sayfaya gider (`docs/ARKADAS_DAVETI.md`).
- Telefonda ziyaretçinin cihazına uygun mağaza düğmesi öne çıkar.
- "Hareketi azalt" ayarı açık cihazlarda animasyonlar durur.
- Sayfanın en üstünde film bölümü var: `video/fragman-1080.mp4` (geniş ekran) ve `video/fragman-720.mp4` (telefon), 25,5 sn, sessiz ve döngüde oynar, düğmesiz. Kaydırdıkça film kararıp çerçeveye küçülür, logo ve "ŞİMDİ SAHADA" belirir, sonra stadyum bölümü gelir. Film ekrandan çıkınca durur.
