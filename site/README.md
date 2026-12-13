# futbolcardarena.com (statik site)

Derleme yok; dosyalar olduğu gibi yayımlanır (Cloudflare Pages, kök dizin `site`).

| Adres | Dosya |
|---|---|
| `/` | `index.html` |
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
