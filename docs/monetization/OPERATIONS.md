# İşletim: performans, yedekleme, hata izleme, reklam raporu, görsel dağıtımı

Kod incelemesine dayalı değerlendirme (29 Kasım 2026). **Yük testi yapılmadı;**
sayılar ölçülmedikçe doğrulanmış sayılmaz.

## Sunucu performansı

| Konu | Bugün | Risk / öneri |
|---|---|---|
| Örnek sayısı | Tek örnek varsayımı: WebSocket merkezi, hız sınırlayıcı, emoji sel koruması ve silinen hesap listesi **bellekte** | İkinci örnek açılmadan önce paylaşılan depo gerekir |
| Veritabanı havuzu | en fazla 10 bağlantı | Eşzamanlı oyuncu arttıkça ilk darboğaz; ölçülüp ayarlanmalı |
| Çerçeve sorgusu | toplu (≤100), istemcide 5 dk | yeterli |
| Emoji | mesaj başına 1 SQL işlemi; kullanıcı başına ≥700 ms | `match_emotes` temizliği yok (maç silinince gider): saklama süresi ekle |
| Ölçüm | yok | `/api/health` dışında gecikme / hata oranı metriği ekle |

Yük testi planı: staging'de 200 eşzamanlı WebSocket + dakikada 100 maç;
p95 yanıt süresi, havuz bekleme süresi, bellek.

## Yedekleme

Depoda **yedekleme betiği ya da zamanlanmış işi yok**. Barındırıcının
veritabanı planındaki otomatik yedek / zaman noktasına dönüş özelliği
doğrulanmalı (hesap: BLOCKED). Öneri:

1. Günlük `pg_dump -Fc` ayrı bir depoya, 30 gün saklama.
2. Ayda bir **geri yükleme denemesi** boş veritabanına ve
   `scripts/gecmis-veri-kontrolu.sh` benzeri sayım karşılaştırması.
3. Her migration öncesi elle yedek.

Hesap silme yedeklerdeki eski kopyaları silmez: saklama süresi gizlilik
metninde yazılmalı.

## Hata izleme

Bugün: standart çıktı günlüğü; jeton maskeleme var; istek kimliği (request ID),
uyarı ve istemci çökme raporu **yok**. Öneri: istek kimliği + yapılandırılmış
günlük; sunucu hata oranı ve `economy_errors` için uyarı; istemcide çökme
raporlama (üçüncü taraf SDK → gizlilik beyanına eklenir, ürün/hukuk kararı).

## AdMob raporlama (hazırlık, bağlı değil)

Gerçek reklam geliri ve eCPM veritabanında **yoktur**; panel `null` /
"veri yok" gösterir. Tahmini ile gerçek ayrımı korunmalıdır.

Bağlanacağı zaman (hesap: BLOCKED):

| Değişken (yalnız sunucu gizli deposu) | İçerik |
|---|---|
| `ADMOB_PUBLISHER_ID` | `pub-…` |
| `ADMOB_REPORT_CLIENT_ID` / `ADMOB_REPORT_CLIENT_SECRET` | OAuth istemcisi |
| `ADMOB_REPORT_REFRESH_TOKEN` | yalnız `admob.report` yetkisi |

Kurallar: anahtarlar depoya, panele ve günlüğe girmez; sunucu günde bir çeker;
satırlar ayrı bir tabloya `source = 'admob_report'` ile yazılır, tahminler
üzerine **yazılmaz**; AdMob API'sinin hizmet hesabı desteklemediği (OAuth
kullanıcı onayı gerektiği) kurulumda resmi belgeden doğrulanmalıdır.

## Güvenli görsel dağıtımı (değerlendirme; uygulanmadı)

Bugün görseller uygulamayla gelir: `app_assets` listesi + istemci
`cosmeticDrawable` denetimi. Bu en güvenli yol ve yeni ürün için sürüm ister.

Uzaktan dağıtım gerekirse:

1. Sürümlü, **içerik adresli** dosyalar (`<sha256>.webp`), değişmez önbellek.
2. İmzalı manifest (sunucuda özel anahtar, uygulamada açık anahtar); imza ya da
   özet tutmazsa dosya kullanılmaz, vektör yedek çizilir.
3. Yalnız izinli tür ve boyut (PNG/WebP/GIF, ≤600 KB); kod ya da HTML asla.
4. `app_assets`'e `sha256` ve `url`; istemci indirdiğini bildirmeden satışta
   gösterilmez; mağaza kuralları (indirilen içerik) kontrol edilir.
