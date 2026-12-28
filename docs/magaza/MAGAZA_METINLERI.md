# Mağaza metinleri ve beyan taslakları

**Taslaktır.** Metinleri onaylayıp konsola sen girersin. Veri güvenliği, içerik
derecelendirme, hedef kitle, ihracat ve gizlilik beyanları **hukuki
beyandır**; sen doğrulamadan gönderilmez.

## Ortak

| Alan | Metin |
|---|---|
| Uygulama adı | Futbol Card Arena (17/30; mağazada uygunluk denetlenecek) |
| Cihazdaki ad | Futbol Card |
| Kategori | Oyun → Kart (alternatif: Spor) |
| İletişim e-postası | **BLOCKED: destek adresi gerekli** |
| Gizlilik politikası adresi | **BLOCKED: metin ve yayın adresi yok** (hukuk onayı) |
| Hesap silme adresi | `https://futbol-card-staging-api-lzq3.onrender.com/account-delete` (staging güncellenince çalışır) |

## Google Play

> **Yayın metinleri artık [`ceviriler/`](ceviriler/README.md) klasöründe (10 dil).** Aşağıdaki
> açıklamalar test dönemine aittir ("Bu bir test sürümüdür"); yayında kullanılmamalı.

**Kısa açıklama** (≤80):

> Kartlarını topla, kadronu kur, gerçek zamanlı futbol düellolarında kapış.

**Tam açıklama:**

> Futbol Card Arena, iki oyuncunun gerçek zamanlı karşılaştığı bir futbol kart
> strateji oyunudur.
>
> • Kadronu kur: kurgusal oyunculardan oluşan kartlarını mevkilerine göre seç.
> • Düelloya çık: eşleş ya da arkadaşını davet et, kartını gizlice seç ve
>   rakibini alt et.
> • Koleksiyonunu büyüt: paketler ve sandıklar aç, kartlarını geliştir.
> • Sezon yolunda ilerle, ödülleri topla.
> • Maç içinde emojilerle tepki ver; istersen rakibini sustur.
>
> Oyun internet bağlantısı gerektirir. Bu bir test sürümüdür; ilerlemen
> sıfırlanabilir.

**Sürüm notu (tr-TR, ≤500):**

> İlk test sürümü. Gerçek zamanlı düello, eşleşme ve arkadaş daveti, kart
> koleksiyonu, paket ve sandıklar, sezon yolu, maç içi emojiler. Satın alma
> kapalıdır. Test sunucusu ilk açılışta 1 dakikaya kadar bekletebilir. Hataları
> telefon modeli ve ne yaptığınla birlikte bildir.

**Görseller**

| Görsel | Durum |
|---|---|
| Simge 512×512 | `docs/magaza/play-icon-512.png` (iOS simgesinden) |
| Özellik görseli 1024×500 | `docs/magaza/play/ozellik_gorseli_1024x500.jpg` (site görseli + logo) |
| Telefon ekran görüntüleri (1080×1920; Play en çok 8 görsel alır) | Türkçe `docs/magaza/play/`, İngilizce `docs/magaza/play/en/`: `01_home.jpg` … `09_daily_match.jpg` |
| 7" / 10" tablet görüntüleri | İsteğe bağlı, yüklenmedi |

Google Play mağaza kaydı 2026-12-15'te bu görsellerle dolduruldu.

## App Store Connect / TestFlight

| Alan | Metin |
|---|---|
| Alt başlık (≤30) | Gerçek zamanlı kart düellosu |
| Anahtar kelimeler (≤100) | futbol,kart,düello,strateji,koleksiyon,pvp,kadro,arena |
| Beta açıklaması | Futbol Card Arena test sürümü: gerçek zamanlı iki oyunculu futbol kart oyunu. |

**What to Test:**

> 1. E-posta, Google ve Apple ile kayıt / giriş.
> 2. Arkadaş ekleme, davetle maç ve eşleşme; iPhone–Android arasında da.
> 3. Gizli kart seçimi, maç sonucu, ödüller.
> 4. Maçta uçak modu / arka plana alma, sonra geri dönüş.
> 5. Emojiler ve rakibi susturma; paket, sandık, sezon yolu.
> 6. Ayarlar → hesabı sil (yalnız deneme hesabıyla).
> Satın alma kapalıdır.

**İnceleme notu (İngilizce):**

> Futbol Card Arena is a real-time two-player football card game with fictional
> players. An internet connection is required. The test server runs on a free
> tier and the first request can take up to 60 seconds. Sign in with the demo
> account provided in the Sign-In Information fields. In-app purchases are
> disabled in this build; ads, if shown, are Google test ads. Matches against
> another player need a second account; a second demo account is provided for
> this. Account deletion: Settings > Delete account.

İnceleme öncesi iki deneme hesabını staging'de **sen** oluştur; kullanıcı adı
ve parolayı yalnız konsoldaki alanlara yaz (depoya ya da sohbete değil).
İncelemeci tek başına maç yapabiliyor mu (bot antrenmanı) kendin dene ve notu
buna göre düzelt.

## Veri güvenliği / Uygulama gizliliği taslağı

Koda göre hazırlanmıştır; SDK'ların (AdMob, UMP, Google / Apple girişi) güncel
beyanlarıyla karşılaştırılmalıdır.

| Veri | Toplanıyor | Amaç | Hesaba bağlı |
|---|---|---|---|
| E-posta | evet | hesap | evet |
| Kullanıcı adı / kimliği | evet | hesap, oyun | evet |
| Oyun içeriği (maç, koleksiyon) | evet | oyun | evet |
| Satın alma geçmişi | satın alma açılırsa | oyun | evet |
| Uygulama etkileşimi (analitik) | yalnız rıza ile | analitik | evet |
| Cihaz / reklam kimliği, IP, tanılama | AdMob SDK'sı üzerinden | reklam | SDK beyanına bak |

- Aktarımda şifreleme: evet (HTTPS / WSS).
- Silme isteği: uygulama içi ve `/account-delete`.
- Reklam içeriyor: **evet** (test reklamı olsa da SDK pakette).
- Reklam kimliği (Android `AD_ID`) beyanı: birleşik manifestte denetle.

## İçerik derecelendirme ve hedef kitle (cevaplarını sen onayla)

- Şiddet, cinsellik, küfür, uyuşturucu: yok.
- Kullanıcılar arası iletişim: yalnız hazır emojiler, arkadaş sistemi ve
  kullanıcı adları; serbest metin sohbeti olup olmadığını yayından önce doğrula.
- Rastgele içerik (paket / sandık): **var**. Bu sürümde gerçek parayla satın alma
  kapalı; açılırsa her iki mağaza da olasılık gösterimi ister.
- Hedef kitle önerisi: 13+ (karar ve KVKK değerlendirmesi sende).

## İncelemede risk

087 ile çözüldü: gerçek lig adları (La Liga, Serie A, Bundesliga, Ligue 1,
Eredivisie, Premier Lig, Süper Lig) ve gerçek kulüpleri çağrıştıran adlar
(ör. "Madrid Real") kurgusal adlarla değişti. Antrenman modu (bota karşı,
ödülsüz) açık: incelemeci rakip beklemeden maç oynayabilir.

## App Store ekran görüntüleri

App Store Connect'in istediği boyutlar, iki dilde (en: İngilizce, tr: Türkçe):

- `docs/magaza/appstore/<dil>/iphone_6.3/` — iPhone 6,3" (1206x2622), 9 görsel
- `docs/magaza/appstore/<dil>/ipad_13/` — iPad 13" (2064x2752), 9 görsel

Sıra Play ile aynı: ana sayfa, arena, maç zaferi, paket özeti, koleksiyon,
kadro, sezon yolu, mağaza, günün maçı.

Görüntüler 1.1.0 (V2) tasarımındandır ve şu komutla yeniden üretilir (PNG;
mağazaya saydamlıksız JPEG yüklenir):

```
MAGAZA_CIKTI=klasor flutter test test/magaza/magaza_goruntuleri_test.dart
```

Fiyat, kart ya da kural değişirse önce o dosyadaki örnek veriyi güncelle.
