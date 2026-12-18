# Arkadaşını davet et (091)

Oyuncu arkadaşını davet kodu ile oyuna getirir. Arkadaş 3 gerçek maç bitirince ikisi de elmas kazanır.

## Akış

1. **Davet eden:** Arkadaşlar ekranı → **ARKADAŞINI DAVET ET · ELMAS KAZAN**. Ekranda kalıcı 8 haneli kodu (ör. `K7M2QX9A`) görünür. **PAYLAŞ** telefonun paylaşım menüsünü açar: kod + `https://futbolcardarena.com/d/KOD` bağlantısı.
2. **Bağlantıyı açan:** davet sayfası kodu büyük gösterir, kopyalama düğmesi ve mağaza bağlantıları vardır.
   - Oyun telefonda kuruluysa **Oyun yüklüyse burada aç** uygulamayı `futbolcard://kod/KOD` ile açar. Uygulama kodu saklar ve oturum açılınca kendisi girer.
   - Oyun kurulu değilse mağazadan kurar, hesap açar, Arkadaşlar → Davet et ekranında kodu elle girer.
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

## Bilinen sınır

Oyunu mağazadan yeni kuran oyuncuda kod bağlantıdan uygulamaya otomatik geçmez; kodu elle girer. Android'de Play Store bağlantısına kaynak bilgisi (`utm_source=davet`, `utm_content=KOD`) eklenir. Play Console bu kurulumları "davet" kaynağı altında gösterir. İleride Play Install Referrer ile kod otomatik okunabilir.
