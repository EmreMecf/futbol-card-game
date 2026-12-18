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
| `/app-ads.txt` | AdMob yayıncı kimliği alınınca eklenecek |

Yasal metinler kod ve veritabanındaki gerçek davranıştan yazıldı (saklama
süreleri, rızalar, hesap silme). Avukat incelemesi önerilir. Metin değişirse
sürüm ve tarih güncellenir; uygulamadaki rıza metni değişirse
`kPrivacyTextVersion` artırılır.

Uygulamada bir davranış değişirse (yeni veri, yeni SDK, yeni saklama süresi)
bu metinler ve mağaza veri beyanları da güncellenmelidir.

## Tanıtım sayfası

- Dış kütüphane yok: 3D efektler CSS ile, tribün ve flaşlar `landing.js` içindeki küçük bir canvas ile çizilir.
- Karakter görselleri `assets/v21/characters/` klasöründen kopyalandı (`img/cNNN.webp`).
- App Store bağlantısı uygulama onaylanınca `landing.js` başındaki `APP_STORE_URL` değişkenine yazılır; boşken düğme "Çok yakında" görünür.
- Telefonda ziyaretçinin cihazına uygun mağaza düğmesi öne çıkar.
- "Hareketi azalt" ayarı açık cihazlarda animasyonlar durur.
- Açılış filmi `video/fragman-1080.mp4` (geniş ekran) ve `video/fragman-720.mp4` (telefon); 25,5 sn'ye kesildi, sonundaki "YAKINDA SAHADA" yerine sayfanın kendi logo finali oynar. Aynı oturumda bir kez kendiliğinden oynar, sonra "Fragmanı izle" düğmesiyle açılır. Tarayıcılar sesli otomatik oynatmaya izin vermediği için film sessiz başlar, "Sesi aç" düğmesi vardır.
