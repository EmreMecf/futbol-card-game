# Google Play öne çıkarma başvurusu

Ücretsizdir; öne çıkarılmak garanti değildir. Google'da iki form var:

| Form | Ne için | Ne zaman |
|---|---|---|
| **Indie Corner** | Bağımsız (1-15 kişilik) ekiplerin yeni oyunları rafı | Tam yayına en fazla 10 hafta kala; öne çıkarma yayından 1-2 ay sonra |
| **Featuring Nomination** (ana form) | Genel öne çıkarma | İstenen tarihten en az 3 hafta (yeni oyunlarda 8 hafta) önce |

## Önce şartlar (ikisi de)

- [ ] **Ortalama puan 3,8 veya üstü.** Oyunun henüz Play'de puanı yoksa ya da 3,8'in altındaysa
      formda "şartları karşılıyor musun?" sorusuna dürüstçe **Hayır** demen gerekir ve form
      devam etmez. Önce erken erişimde oyunculardan puan topla.
- [ ] AAB Play Console'da yüklü (versionCode 1 yüklü; yeni sürüm gelince o).
- [ ] Ana form için ayrıca: oyun yayına 120 gün içinde çıkacak, iPhone ile aynı anda
      ya da yakın tarihte çıkıyor, telefon ve tablette düzgün çalışıyor.

**Önerilen sıra:** erken erişimde puan 3,8'i geçince → Indie Corner → üretim yayınına
8 hafta kala ana form.

---

## 1. Indie Corner formu

Adres: <https://support.google.com/googleplay/contact/indie_corners?hl=en>

| Alan | Yazılacak |
|---|---|
| Does your game meet all of the above minimum requirements? | Puan 3,8+ ise **Yes** (değilse bekle) |
| Developer (company) name | Play Console'daki geliştirici adın |
| Team size | `1` (kaç kişiyseniz) |
| Contact e-mail | Play Console e-postan |
| Contact name | Adın soyadın |
| Game name | `Futbol Card Arena` |
| Package ID | `com.futbolcard.futbol_card` |
| Current development stage | Erken erişimdeyken **Open Beta**; üretimdeyken **Released** |
| What is your business model? | **Free to Play, Hybrid (IAP + Ads)** |
| Planned (full) launch date | Üretim yayın tarihi (yayındaysa gerçek tarih) |
| Devices optimized for | **Phone** (tablette test ettiysen **Tablet** da) |
| Other significant update (isteğe bağlı) | Aşağıdaki metin |

```text
Upcoming: new season road with fresh rewards, new card packs and an invite-a-friend system that rewards both players after 3 real matches. Pack pulls can be shared as images with an invite link.
```

**Submit** → gelen e-postadaki bağlantıya tıklayıp e-postanı doğrula. Google yalnız
ilgilenirse yazar.

---

## 2. Ana form (Featuring Nomination)

Adres: <https://support.google.com/googleplay/contact/featuring_review?hl=en>

### Giriş

| Alan | Yazılacak |
|---|---|
| App, Game, or Family? | **Game** |
| Does your game meet all of the above minimum requirements? | Puan 3,8+ ise **Yes** |
| Please confirm that this is a new launch | **Yes - New launch** |

### Company Info

| Alan | Yazılacak |
|---|---|
| Company Name | Play Console'daki geliştirici adın |
| Contact Name | Adın soyadın |
| Contact email | Play Console e-postan |
| Preferred Language | **English** |

### Title Info

| Alan | Yazılacak |
|---|---|
| Game Name | `Futbol Card Arena` |
| Package ID | `com.futbolcard.futbol_card` |
| Channel for review | Erken erişim kanalı (Play'de "açık test" = **Beta**) |
| Version Code | Play Console → Sürümler'deki en yeni versionCode (şu an `1`) |

### Featuring Request Info

| Alan | Yazılacak |
|---|---|
| Desired feature date | Üretim yayın tarihi (formu bundan en az 8 hafta önce gönder) |
| Devices | **Phone** (tablette denediysen **Tablet**) |
| Regions | Oyunu yayınladığın bölgeler. Türkiye için EMEA → **Turkey**. Japonya ve Güney Kore **işaretleme** (oyun Japonca/Korece değil). |
| Languages supported | **English**, **Turkish** |
| New launch, major update or minor update? | **New launch** |

### New Launch Details

| Alan | Yazılacak |
|---|---|
| Launch Date and time | Ör. `2027-02-15 10:00 GMT+3` |
| Will you launch on all major platforms simultaneously? | iPhone ile aynı gün çıkıyorsa **Yes: SimShip** |
| Why is featuring important for you at this time? | Aşağıdaki metin 1 |
| Markets prioritized with additional marketing? | Aşağıdaki metin 2 |
| Context for these markets | Aşağıdaki metin 3 |
| Would you like to provide more info? | **Yes** |
| Pitch materials | Google Drive'daki tanıtım dosyasının bağlantısı (aşağıya bak) |

**Metin 1 — neden şimdi**

```text
Futbol Card Arena is a new real-time 1v1 football card duel from an independent developer in Turkey. As a small team without a large user acquisition budget, featuring at launch would be the single biggest driver of discovery. Matches last 2-3 minutes, every round is a secret simultaneous pick of a card and a tactic, and all players are original, fictional characters with hand-made artwork. The game is free to play, cross-play with iPhone, and available in English and Turkish.
```

**Metin 2 — öncelikli pazarlar**

```text
Turkey first, followed by English-speaking markets (US, UK, Canada, Australia). In Turkey we focus on short-form video (TikTok, Instagram Reels, YouTube Shorts), football communities and an in-game invite system that rewards both players.
```

**Metin 3 — neden bu pazarlar**

```text
Football is the most popular sport in Turkey and the developer is based there, so we can support Turkish players directly in their own language. English is the game's second fully supported language, which makes English-speaking markets the natural next step.
```

### Soft Launch Metrics (çıkarsa)

Bu bilgileri admin panelinden alırsın: **Yeni oyuncu hunisi** sayfası (D1, D7).
D30 ve ARPDAU (günlük aktif oyuncu başına gelir) için yeterli veri yoksa
"not yet available, early access started December 2026" yaz; uydurma rakam yazma.

| Alan | Yazılacak |
|---|---|
| Retention D1, D7, and D30 | Panelden: ör. `D1 35%, D7 12%, D30 n/a` |
| ARPDAU | Play Console → Finansal raporlar; yoksa `n/a (early access)` |
| Soft Launch Countries | Erken erişimdeki ülkeler, 2 harfli: ör. `TR` |

### Launch Details

| Alan | Yazılacak |
|---|---|
| Marketing/user acquisition plan | Aşağıdaki metin 4 (bütçeyi kendin yaz) |
| Main monetization model | **$0 upfront + IAP** |
| Why your launch could succeed | Aşağıdaki metin 5 |

**Metin 4 — pazarlama planı** (`[BÜTÇE]` yerine gerçek rakamı yaz; reklam yoksa "organic only")

```text
Organic first: short gameplay videos on TikTok, Reels and Shorts, outreach to football and mobile game creators, posts in football communities, and an in-game invite system (both players earn gems after the invited friend plays 3 real matches). Players can share their best pack pulls as images with an invite link. Paid user acquisition: [BÜTÇE], starting with a small test in Turkey.
```

**Metin 5 — neden başarılı olabilir**

```text
Simple to learn, deep to master: the secret simultaneous pick and the Press / Counter Attack / Defensive Wall tactic cycle let a smart player beat a stronger card. Matches are short enough for any break, matchmaking is based on squad strength, and new players get a guided Captain Academy and bot matches. Cosmetics never affect match results, and the whole game is playable for free.
```

### Pitch materials (tanıtım dosyası)

Google bir Google Drive bağlantısı istiyor. İçine koyulacaklar:

1. Oyunun kısa tanıtımı (Metin 1 ve 5).
2. 4-6 ekran görüntüsü (`docs/magaza/` altındaki mağaza görselleri).
3. Fragman: `https://futbolcardarena.com/video/fragman-1080.mp4`
4. Logo ve öne çıkan görsel (1024×500).

Klasörü Drive'da "bağlantıya sahip olan herkes görüntüleyebilir" olarak paylaş, bağlantıyı yapıştır.

**Submit** → onay e-postasındaki bağlantıya tıkla. Google ilgilenirse aynı e-postaya yazar.

---

## Sonra

- Güncellemelerde (yeni sezon, etkinlik) bu formlar kullanılmaz: Play Console →
  **Büyüme → Tanıtım içeriği (Promotional content)** ile etkinlik oluşturup öne çıkarma
  istenir (oyunlar için çeyrek başına 4 istek, etkinlikten en az 14 gün önce).
