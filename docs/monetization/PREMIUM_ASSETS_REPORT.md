# Premium görsel ve animasyonlu kozmetik entegrasyonu — rapor

Tarih: 29 Kasım 2026 · Commit aralığı `091f42b..` (yerel, push edilmedi).

**Durum anlamları:** `VERIFIED` çalıştırılıp doğrulandı · `IMPLEMENTED` yazıldı,
o yolu çalıştıran test yok · `PARTIAL` bir bölümü eksik · `BLOCKED` dışarıdan
bir şey gerekiyor.

## 1. Teslim edilen görseller

İki teslimat: **10 GIF** (emoji) ve **3 görsel sayfası** (18 çizim, bkz. §1b).
Futbolcu kartı çerçevesi, stadyum / forma skin'i ve Battle Pass görseli
**gelmedi**.

| Kimlik | Kaynak (`art_source/emotes/`, ek `.gif`) | Kare / süre | Boyut |
|---|---|---|---|
| `captain_laugh` | `hf_20261128_121658_…228f84e0` | 16 / 1,6 sn | 490 KB |
| `captain_cry` | `hf_20261128_121703_…e65630a2` | 16 / 1,6 sn | 490 KB |
| `captain_angry` | `hf_20261128_121707_…ecba73b7` | 16 / 1,6 sn | 495 KB |
| `captain_clap` | `hf_20261128_121711_…a9a73837` | 16 / 1,6 sn | 495 KB |
| `captain_victory` | `hf_20261128_121742_…deacf5db` | 16 / 1,6 sn | 450 KB |
| `captain_shocked` | `hf_20261128_121745_…8535dbd3` | 16 / 1,6 sn | 469 KB |
| `captain_thumbsup` | `hf_20261128_121748_…d4ced4b7` | 16 / 1,6 sn | 423 KB |
| `sticker_gift` | `hf_20261128_092954_…a58c8fe0` | 12 / 1,44 sn | 199 KB |
| `sticker_trophy` | `hf_20261128_092955_…c9ae6fb3` | 12 / 1,44 sn | 197 KB |
| `sticker_football` | `hf_20261128_093033_…789757ac` | 12 / 1,44 sn | 243 KB |

Uygulama dosyaları: `assets/v21/emotes/{kimlik}.gif`,
`assets/v21/emotes/preview/{kimlik}.png` (192 px), `manifest.json`.
Üretim: `dart run tool/assets/emote_pipeline.dart`.

- GIF'ler **yeniden kodlanmadı** (yeniden paletleme rengi bozar). Küçültme yok.
- Kaptan büstlerinin bir kısmında karakter tuvalin **yan/üst kenarına
  değiyor** (kare sayıları manifestte). Kaynak çizimden geliyor; rahatsız
  ederse görsel yeniden üretilmeli.
- GIF saydamlığı tek bitliktir: açık zeminde kenarlar hafif tırtıklı görünebilir.

## 1b. Eşya, çerçeve ve kart arkası görselleri

Kaynak: `art_source/items/sheet_*.png` (2048×1360, saydam olmayan koyu zemin).
`dart run tool/assets/item_pipeline.dart` her çizimi keser, zemini saydam
yapar, en uzun kenarı 360 px'e indirir; çerçevelerde ortadaki boşluğun yerini
ölçer. Çıktı: `assets/v21/items/` (16 dosya, 2,0 MB) ve
`lib/features/items/cosmetics/item_art.dart`.

| Dosya | Oyunda |
|---|---|
| `frame_neon`, `frame_crimson`, `frame_starter` | Aynı adlı çerçeveler |
| `frame_emerald` (stadyum halkası) | "Zümrüt" çerçevesi (rapordaki "Zümrüt Arena" teması) |
| `frame_pass_ice` ("Buz Kristali"), `frame_pass_gold` ("Altın Kupa") | Sezon pası çerçeveleri |
| `energy_drink`, `joker`, `mastery_book`, `chest_key`, `level_discount` | Envanter, gelişim, sandık ödülü, sezon yolu. Joker ve kitapta nadirlik arkadaki rozet renginden okunur |
| `gems` | Elmas paketi satırı ve sezon yolunun elmas ödülü |
| `card_back_gold` | "Kart arkası: Altın Yaldız" (paket açılışında gerçek kart sırtı) |
| `card_back_ice` | **Yeni ürün** "Kart arkası: Buz Kristali" (071, teklif taslak, öneri 120 elmas) |
| `kit_royal` | Yalnız mağaza kartı ve envanter simgesi; formanın kendisi vektör renk |
| `stadium` | Envanterde stadyum / arena kategorisi simgesi; stadyum teması değil |

**Paketlenmeyen 2 çizim:** yeşil forma ve taçlı profil simgesi (karşılığı olan
ürün yok). **Görseli olmayan eşyalar** vektör kalır: sandık hızlandırıcı,
etkinlik bileti, rozetler, diğer çerçeveler.

Fiyat, açıklama, etki, nadirlik ve sınırlar **değişmedi**.

## 2. Maddelere göre durum

| # | Başlık | Durum | Not |
|---|---|---|---|
| 1 | Depo denetimi | VERIFIED | Mevcut mağaza, envanter, WebSocket, sezon altyapısı kullanıldı |
| 2 | Görsel boru hattı | VERIFIED (10 GIF) | Manifest, paket tanımı, eksik dosya yedeği; diğer kategoriler görsel yok |
| 3 | Emoji sistemi | VERIFIED | Kimlik, ad, açıklama, nadirlik, sahiplik, deste, satışta olma, fiyat, süre |
| 4 | Koleksiyon ve deste | VERIFIED | En fazla 8 (uzaktan 1–12), süzgeç, önizleme; 4 ücretsiz emoji |
| 5 | PvP emoji | VERIFIED | Gerçek sunucuda iki oyuncu 21/21; rakibe ulaşma 36 ms (yerel) |
| 6 | Maç arayüzü | PARTIAL | Telefon 320/390 doğrulandı; web yerleşimi katmanı görsel olarak denenmedi |
| 7 | Mağaza eşya görselleri | VERIFIED | 5 eşya + elmas (§1b); kalanlar vektör |
| 8 | Profil çerçeveleri | VERIFIED | 6 tema görselli; maç, sonuç, liderlik, arkadaş, profil ve mağazada. Ana sayfa ve rakip aramada avatar yok |
| 9 | Futbolcu kartı çerçevesi | BLOCKED | Görsel yok; yeni kategori açılmadı |
| 10 | Kart arkası | VERIFIED | Altın görselli, buz yeni (taslak); Nebula vektör. Her kart aynı sırt: bilgi sızmaz |
| 11 | Forma ve arena | BLOCKED (skin görseli) | Gelenler simge; 068'deki vektör temalar oyunda aynen |
| 12 | Battle Pass | PARTIAL | Yeni tasarım `63b07a5`; emoji ödülü desteklenir (SQL testi). XP çubuğu animasyonlu değil; hiçbir sezona emoji **atanmadı** |
| 13 | Monetizasyon | VERIFIED | Mevcut teklif/satın alma/defter; tekrar ve mükerrer koruması SQL testinde |
| 14 | Yönetim paneli | PARTIAL | Emoji ayarları ve kampanya başlangıcı eklendi (sunucu testi, SQL). Panelde animasyon önizlemesi, nadirlik sütunu, ad düzenleme, sezon ödülü anahtarı yok; panel bu turda tarayıcıda denenmedi |
| 15 | Performans | PARTIAL | Aşağıda; cihazda bellek ölçülmedi |
| 16 | Testler | PARTIAL | Android/iOS derlemesi ve iki cihaz testi yapılamadı |

Uzaktan görsel dağıtımı tasarlanmadı: yönetici yeni ürün oluşturamaz, her
katalog satırı uygulamadaki dosyayla testte karşılaştırılır, uygulama
tanımadığı kimliği göstermez.

## 3. Değişiklikler

**Veritabanı (`070_emotes.sql`)**: `emote_settings`, `user_emote_deck`,
`match_emotes`; 10 katalog satırı, 6 **taslak** teklif; `emote_overview`,
`set_emote_deck`, `send_emote`, `equipped_frames`, yönetim fonksiyonları.
`equip_cosmetic` emojiyi reddeder; teklif güncellemesi `starts_at` kabul eder.
Mevcut kullanıcı verisi değişmez (geçmiş veri denetimi geçti).

**WebSocket (aynı bağlantı)**: `emote_send` (istemci), `emote_ack`
(gönderene), `emote_received` (yalnız rakibe; sadece kimlik).

**Uç noktalar**: `GET /api/emotes`, `PUT /api/emotes/deck`,
`GET /api/social/frames`, `GET|POST /api/admin/monetization/emotes`.

**Yeni kozmetik türü**: `emote` (yuva `emote`).

**Ekranlar**: yeni Emojiler ekranı (`/emojiler`); maç, profil, ayarlar,
envanter, kozmetik mağaza, sezon, sonuç, liderlik, arkadaşlar.

**Bağımlılık**: yalnız geliştirme için `image` (görsel boru hattı).

## 4. Test sonuçları

| Test | Sonuç |
|---|---|
| `flutter analyze` / sunucu `dart analyze` | temiz |
| `flutter test` | 1273 geçti, 45 atlandı |
| sunucu `dart test` | 101 geçti |
| `scripts/db-testleri.sh` | geçti (070, 071 dahil) |
| `scripts/gecmis-veri-kontrolu.sh` (SINIR=070, 071) | veri değişmedi |
| `server/tool/emote_test.dart` | 21/21; sunucu günlüğünde jeton yok |
| `flutter build web --release` | başarılı |
| Android release | **yapılamadı** (bu bilgisayarda Java 8) |
| iOS, gerçek cihaz, iki cihazlı PvP | yapılmadı |

`039_duel_v4_test.sql` bu turda bir kez düştü, tekrarında geçti (rastgele
kadroya bağlı görünüyor; bu işte değiştirilmedi).

## 5. Performans (yalnız bu bilgisayarda)

- Paket artışı: 3,9 MB GIF + 0,4 MB önizleme.
- GIF kare çözme: ortanca 0,3–0,4 ms, en uzun 2,5 ms; kare başı 324 KB.
- Izgara ve menüde duran önizleme; animasyon yalnız balonlarda (oyuncu başına
  bir) ve açılan önizlemede.
- **Ölçülmedi**: düşük donanımlı cihazda akıcılık, toplam bellek.

## 6. Açmadan önce kararın gereken noktalar

1. Emoji sistemi **kapalı** gelir. Açmak: yönetim paneli → Kozmetik yönetimi →
   Emoji ayarları.
2. Fiyatlar **öneri** (50–150 elmas), teklifler taslak; onaylamadan satılmaz.
3. Ücretsiz dörtlü: Süper, Alkış, Kahkaha, Şaşkın.
4. Bekleme süresi emoji başına değil, **oyuncu başına** 3 saniye.
5. `match_emotes` kayıtları maçla birlikte silinir; ayrıca temizlik işi yok.

## 7. Kalan işler

Futbolcu kartı çerçevesi, gerçek forma ve arena görselleri; sezonlara emoji
atanması; panelde önizleme ve nadirlik; Android derlemesi ve cihaz testi.
