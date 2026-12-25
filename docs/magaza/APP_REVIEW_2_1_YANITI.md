# App Review — Guideline 2.1 (Information Needed) yanıtı

**Taslaktır.** Göndermeden önce köşeli parantezli yerleri doldur ve her
cümlenin gerçeğe uyduğunu kontrol et. Aynı metni App Store Connect →
App Review Information → **Notes** alanına da yapıştır.

## Göndermeden önce yapılacaklar

| # | İş | Kim |
|---|---|---|
| 1 | Üretim sunucusu güncel: 088 (bildir/engelle) ve 091 (davet) uçları `api.futbolcardarena.com`'da yanıt veriyor (2026-12-19 kontrol edildi). | Yapıldı |
| 2 | Üretimde **iki** demo hesap aç (e-posta ile). Kullanıcı adı/parolayı yalnız App Store Connect → Sign-In Information ve Notes alanına yaz; sohbete ya da depoya yazma. | Sen |
| 3 | Uygulama içi satın alma ürünlerini (aşağıdaki liste) bu sürümle birlikte incelemeye ekle: sürüm sayfası → In-App Purchases. | Sen |
| 4 | Bildirme, engelleme ve ad filtresi (088) üretimde canlı; kayıtta göster. | Yapıldı |
| 4b | **Yeni iOS derlemesi** (TestFlight) yükle ve incelemeye **onu** seç: kayıt, incelenen derlemeyle aynı olmalı ve bildir/engelle ekranları derlemede bulunmalı. | Sen |
| 5 | Fiziksel iPhone'da ekran kaydı (aşağıdaki çekim listesi), en güncel iOS. | Sen |

### Kullanıcı içeriği (Guideline 1.2) — 088 ile eklendi

Oyunda serbest metin sohbeti yok ama **kullanıcı adları** başka oyunculara
görünüyor (profil, arkadaş listesi, maç rakibi). Apple bunu kullanıcı içeriği
sayar. 088 migration'ı ve istemci ile eklenenler:

- **Kullanıcı adı filtresi:** küfür, nefret ve terör çağrışımlı adlar ile
  "admin / destek / official" gibi resmî görünen adlar kayıtta reddedilir
  (Türkçe karakter ve 0→o, 1→i, 4→a gibi rakam hileleri de yakalanır).
  Sunucu kuralı veritabanında; tetikleyici, kayıt yolu dışından gelen adları da
  durdurur. Mevcut kötü adlar filtreden geçmez; bildirilince panelden
  değiştirilir.
- **Bildir:** başka oyuncunun profilinde BİLDİR → neden (uygunsuz ad, taciz,
  hile, diğer). Günde en fazla 20 bildirim; aynı oyuncuya açık bildirim tekrar
  açılmaz.
- **Engelle:** profilde ENGELLE (onaylı). Engellenen oyuncu arkadaş isteği
  gönderemez, maça çağıramaz, aramada görünmez, dereceli eşleşmede karşına
  çıkmaz; varsa arkadaşlık silinir. Ayarlar → ENGELLENEN OYUNCULAR'dan geri
  alınır.
- **Yönetim paneli → Oyuncu bildirimleri:** açık bildirimler; Yok say /
  Çözüldü / Yeniden adlandır (ad `oyuncu_xxxx` olur) / Askıya al (giriş ve
  eşleşme kapanır). Her işlem denetim kaydına gerekçeyle yazılır.

**Senin işin:** bildirimleri **24 saat içinde** incelemek (Apple bunu bekler).
Panelde "Oyuncu bildirimleri" sayfasına bak.

## Ekran kaydı çekim listesi (fiziksel iPhone)

Kayda uygulamayı **kapalıyken** başlat; tek parça, sesli anlatım gerekmez.

1. Uygulamayı ana ekrandan aç (açılış ekranı görünsün).
2. **Kayıt:** e-posta ile yeni hesap oluştur (Apple ile giriş düğmesini de göster).
3. Çıkış yap, demo hesapla **giriş** yap.
4. Ana sayfa → **Arena** → **Antrenman** (bota karşı) bir maç oyna: kart seç,
   sonuç ekranı.
5. **Koleksiyon** ve **Kadro**: kart değiştir.
6. **Sandıklar:** sandık aç; **Olasılıklar** ekranını göster.
7. **Mağaza:** paket aç (altınla); elmas paketlerini ve **Sandık içerik
   olasılıkları** bağlantısını göster.
8. **Satın alma:** bir elmas paketini satın al (Sandbox hesabıyla, ödeme
   sayfası görünsün), elmasın bakiyeye eklendiğini göster; Premium Sezon
   Yolu satın alma ekranını göster.
9. **Sezon yolu:** ödül al.
10. **Arkadaş / profil:** demo hesap 2'nin profilini aç; **BİLDİR** → bir neden
    seç (bildirim alındı mesajı), ardından **ENGELLE**; Ayarlar → **Engellenen
    oyuncular**'dan engeli kaldır. Maçta emoji gönder ve rakibi sustur.
11. **Ayarlar → Hesabı sil:** onayla, hesabın silindiğini ve giriş ekranına
    döndüğünü göster (kayıtta yeni açtığın hesapla, demo hesapla değil).

## Yanıt metni (İngilizce, App Store Connect'e)

> Hello, thank you for the review. Please find the requested information below.
> It has also been added to the Notes field of App Review Information.
>
> **1. Screen recording**
> Attached: a recording on a physical iPhone running iOS [sürüm], starting
> from app launch. It shows account registration, sign-in, a match, chests
> and their odds, the store, an In-App Purchase (sandbox), the season pass,
> reporting and blocking another player, and account deletion
> (Settings > Delete account).
>
> **2. Purpose and audience**
> Futbol Card Arena is a real-time, two-player football (soccer) card strategy
> game with fictional players, leagues and clubs. Players build a squad from
> collectible cards, then play short turn-based duels against other players or
> friends. When no suitable player is available, the opponent is a bot. The game offers quick, skill-based matches and a
> collection to grow. It is intended for general audiences aged [13]+ who
> enjoy football and card games.
>
> **3. How to access the main features**
> An internet connection is required. Sign in with the demo account in the
> Sign-In Information fields ([second account] is provided for testing a match
> between two players or the friend system). You can also create an account
> with email or Sign in with Apple.
> - Play: Home > Arena > Training plays a match against a bot immediately
>   (no opponent needed, no rewards).
> - Ranked and Match of the Day look for another player first. If no suitable
>   player is available, a computer-controlled opponent (bot) is assigned, so
>   both can be reviewed with one device. This normally takes up to 20 seconds
>   (up to about 35 seconds in Ranked when others are searching). Match Series
>   and the weekend Bronze Cup are always played against bots.
> - Collection and squad: Home > Collection / Squad.
> - Chests and odds: Home > Chests; the "Odds" button and the "Content odds"
>   button in each chest dialog show every possible reward and its chance.
> - Store: gold packs, gem packs (In-App Purchase) and cosmetics.
> - Season pass: Home > Season.
> - Report / block a player: open another player's profile (from the friends
>   list or player search) > Report (choose a reason) or Block. Blocked players cannot send
>   friend requests or match invites and are not matched with you. Settings >
>   Blocked players lists them and allows unblocking. Offensive usernames are
>   rejected at sign-up, and reports are reviewed by our team within 24 hours
>   (renaming or suspending the account when needed).
> - Invite a friend: Friends > Invite a friend shows a personal invite code;
>   both players receive gems after the invited player finishes 3 matches.
> - Account deletion: Settings > Delete account (also available on the web at
>   https://futbolcardarena.com/hesap-silme).
>
> **4. External services**
> - Render (application server and PostgreSQL database hosting)
> - Sign in with Apple and Google Sign-In (optional sign-in methods)
> - Apple In-App Purchase (StoreKit) for purchases on iOS
> - Google AdMob with Google User Messaging Platform (optional rewarded ads, short interstitial ads between matches, and
>   consent)
> - Cloudflare (DNS and the website futbolcardarena.com)
> No AI services or third-party data providers are used.
>
> **5. Regional differences**
> The app works the same in all regions. It is available in English and
> Turkish. Players in regions that require it (e.g. EEA/UK) see an ad consent
> form before ads. Prices follow App Store pricing per storefront.
>
> **6. Regulated industry / third-party material**
> The app is not in a regulated industry. All players, leagues, clubs and
> artwork are fictional and created for the game; no real players, club or
> league names, logos or likenesses are used, and no licences are required.
>
> **7. In-App Purchases**
> - Gem packs (consumable): 100, 300 and 700 gems.
> - Starter Pack (non-consumable, one time): 50 gems and an exclusive
>   "Rookie" profile frame (cosmetic only).
> - Premium Season Pass (one per season): unlocks the premium reward track of
>   the current season.
> Gems can be spent to open chests instantly, to buy gold and to buy
> cosmetics. Chest contents are random; the full odds are shown in the app
> before purchase. Purchases are verified on our server and can be restored
> to the same account after reinstalling.

## Kontrol notları

- **Ürün listesi** koddaki kimliklerden: `gems_starter_100`, `gems_popular_300`,
  `gems_large_700`, `starter_pack_1`, `season_pass_premium`. App Store
  Connect'te hangileri "Ready to Submit" ise yalnız onları yaz.
- **"Restored after reinstalling":** iOS'ta "SATIN ALIMLARI GERİ YÜKLE" düğmesi var
  (`v21_purchase_widgets.dart`); cümle kalır.
- **13+ yaş** önerisi taslaktır; App Store yaş derecelendirme cevaplarınla
  aynı olmalı.
- **Hesap silme adresi** `https://futbolcardarena.com/hesap-silme` yayında (200).
- **Report / Block:** 088 üretimde canlı; incelemeye gönderilen derleme 088'den
  sonra derlenmiş olmalı (yeni derleme bunu sağlar).
