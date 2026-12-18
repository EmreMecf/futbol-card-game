# Arkadaşını davet et (091)

Oyuncu arkadaşını davet kodu ile oyuna getirir. Arkadaş 3 gerçek maç bitirince ikisi de elmas kazanır.

## Akış

1. **Davet eden:** Arkadaşlar ekranı → **ARKADAŞINI DAVET ET · ELMAS KAZAN**. Ekranda kalıcı 8 haneli kodu (ör. `K7M2QX9A`) görünür. **PAYLAŞ** telefonun paylaşım menüsünü açar: kod + `https://futbolcardarena.com/d/KOD` bağlantısı.
2. **Bağlantıyı açan** (`futbolcardarena.com/d/KOD`), cihaza göre:
   - **Android:** ara sayfa yok, Worker doğrudan Google Play'e gönderir. Play bağlantısı `referrer=utm_source=davet&utm_medium=arkadas&utm_content=KOD` taşır. Oyunu kurup ilk açtığında uygulama bunu Play Install Referrer ile okur (`play_install_referrer` paketi); oturum açılınca kod kendiliğinden girilir. Oyuncu hiçbir şey yazmaz.
   - **iPhone:** tek düğmeli indirme sayfası. App Store düğmesi önce davet adresini panoya kopyalar, sonra App Store'u açar. Uygulama ilk açılışta panoda `futbolcardarena.com/d/KOD` arar; iOS bir kez "yapıştırmaya izin ver" diye sorar. Apple kurulum öncesi bilgiyi başka yolla taşımaz.
   - **Bilgisayar / WhatsApp önizlemesi:** davet sayfası (kod, iki mağaza düğmesi).
   - Oyun telefonda kuruluysa sayfadaki **Oyun yüklüyse burada aç** uygulamayı `futbolcard://kod/KOD` ile açar.
   - Her durumda kod Arkadaşlar → Davet et ekranından elle de girilebilir.
3. **Ödül:** davet edilen 3 gerçek maç bitirince ikisine de 50 elmas (ücretsiz elmas) verilir. Ödül maç bittiği anda, sunucuda verilir.

## Kurallar (veritabanında, `091_referrals.sql`)

| Kural | Değer |
|---|---|
| Kod girme süresi | Hesap açıldıktan sonra 7 gün |
| Bir hesap kaç kez davet edilmiş sayılır | 1 |
| Gerçek maç | Bitmiş dereceli ya da antrenman maçı, en az 3 tur, oyuncu AFK değil (üst üste 2 tur otomatik oynanmamış) |
| Dostluk maçı | Sayılmaz (iki hesap birbiriyle oynayıp ödül çıkaramasın) |
| Ödül | Davet edilen 50, davet eden 50 elmas |
| Davet eden sınırı | En çok 20 ödüllü davet; sonrası sayılır ama davet edene ödül vermez |

Değerler `_referral_rules()` içinde tek yerde durur; değiştirmek yeni bir migration ister.

## Teknik

| Parça | Yer |
|---|---|
| Tablo ve kurallar | `database/migrations/091_referrals.sql`, test `database/tests/091_referrals_test.sql` |
| Uçlar | `GET /api/referrals`, `POST /api/referrals/apply {code}` (`server/lib/routes/referral_routes.dart`) |
| Uygulama | `lib/features/referral/referral.dart`, `lib/ui_v21/screens/social/v21_referral_screen.dart` |
| Davet sayfası | `site/davet.html`, `site/davet.js`, `site/davet.css`; `/d/*` yönlendirmesi `cloudflare/site/worker.js` |

Hata kodları: `referral_already_used`, `referral_too_late`, `referral_code_not_found`, `referral_self`.

## Bilinen sınırlar

- Mağazadan kod yalnız **yeni kurulumda** ve **ilk açılışta** bir kez aranır (`lib/features/referral/install_referral.dart`). Cihazda oturum varsa (güncelleme) hiç aranmaz; eski oyunculara pano izni sorulmaz.
- iPhone: App Store bağlantısı (`APP_STORE_URL`, `davet.js` ve `landing.js`) uygulama onaylanınca yazılmalı; boşken düğme "Çok yakında".
- Android'de oyun zaten kuruluysa bağlantı Play sayfasını açar ("Aç" düğmesi), uygulamayı doğrudan açmaz. Bunun için Android App Links gerekir: Play uygulama imzalama anahtarının SHA-256 parmak izi (Play Console → Uygulama bütünlüğü) ile `site/.well-known/assetlinks.json`.
