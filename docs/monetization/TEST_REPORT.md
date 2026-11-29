# Test Raporu — Faz 1–2

Tarih: 27 Kasım 2026 · Yerel: Flutter 3.50.1 / Dart 3.14, PostgreSQL 17

| Paket | Sonuç | Not |
|---|---|---|
| `flutter analyze` | Temiz | |
| `flutter test` | **1201 geçti** (45 atlanan golden-dışı) | Bayraklar kapalı: hiçbir golden değişmedi |
| `test/monetization_test.dart` (yeni) | 12 geçti | durum makinesi, gecikmiş doğrulama, ret, yüklenmeme, yarıda kapatma, rıza yok, aktif maç, eşzamanlı ikinci istek, hap görünürlüğü ve açık onay |
| `test/l10n_test.dart` | Geçti | yeni metinlerin İngilizcesi eklendi |
| `server: dart analyze` | Temiz | |
| `server: dart test` | **51 geçti** | yeni `ad_ssv_verifier_test.dart` (6): gerçek ECDSA imzası, kurcalanmış ödül/kullanıcı, yanlış anahtar, imzasız, önbellek, PEM biçimi |
| `scripts/db-testleri.sh` | Geçti | sıfırdan kurulum (58 migration), kural testleri, tekrar çalıştırma, maç sürerken yükseltme |
| `database/tests/060_monetization_core_test.sql` (yeni) | Geçti | varsayılan kapalı, ayar doğrulama, denetim kaydı, ilk gün/platform/sürüm/yüzde kapıları, rezervasyon, SSV tekilliği, başka kullanıcı, kredi ve tek kullanım, sürenin negatife düşmemesi, günlük tavan (geç gelen geri çağrı dahil), aktif maçta engel, maç sonu tek teklif, acil kapatma, ücretli elmas 0 |
| `scripts/gecmis-veri-kontrolu.sh` | Geçti | 060 mevcut kullanıcı verisini değiştirmiyor |
| Web derlemesi (release) | Geçti | `google_mobile_ads` web'de koşullu içe aktarma ile dışarıda (reklam yok) |
| Android derlemesi | **Yerelde yapılamadı** | Bu bilgisayarda Java 8 var, Gradle 9.5 Java 17+ istiyor; Android derlemesini GitHub CI doğrular. AdMob test uygulama kimliği bildirimde |

## Faz 3 — Satın alma

| Paket | Sonuç | Not |
|---|---|---|
| `flutter analyze` / `dart analyze` (sunucu) | Temiz | simülatör uyarıları da giderildi |
| `flutter test` | **1209 geçti** (45 atlanan) | bayraklar kapalı, goldenlar aynı |
| `test/purchase_test.dart` (yeni) | 8 geçti | yalnız mağaza fiyatlı ürün, bayrak/mağaza kapalı, doğrula→tamamla, geçici hatada işlem açık kalır, kalıcı hata, sunucu pending, bekleyen/iptal, oturumsuz satın alma yok. Başarı mesajının hemen silinmesi hatası bu testle bulundu ve düzeltildi |
| `server: dart test` | **64 geçti** | yeni `purchase_verifier_test.dart`: Google/Apple yanıt denetimleri, hesap eşleşmesi, bekleyen, iade, test sağlayıcı |
| `database/tests/061_purchases_test.sql` (yeni) | Geçti | tekil ödül, tekrar, hesaplar arası engel, bekleyen→gerçek kimlik, iade + borç, katalog güç yasağı, sınır |
| Yerel uçtan uca (sunucu + PostgreSQL, test sağlayıcı) | 16/16 | katalog, doğrulama, tekrar, geçmiş, geri yükleme, reklam akışı |
| Üretim kapısı (`DEPLOY_STAGE=production`) | 4/4 | test sağlayıcı yok, anahtarsız 503, simülasyon ucu yok |
| Android release (CI) | Bekliyor | eklenti lint çökmesi için `checkReleaseBuilds = false`; CI'da doğrulanacak |

## Faz 4 — Kozmetik mağaza

| Paket | Sonuç | Not |
|---|---|---|
| `flutter analyze` / sunucu `dart analyze` | Temiz | |
| `flutter test` | **1216 geçti** (45 atlanan) | bayrak kapalıyken mağaza goldenı aynı |
| `test/cosmetic_shop_test.dart` (yeni) | 7 geçti | kapalı mağaza, liste, satın alma, ağ hatasında aynı anahtar, kural hatasında yeni anahtar, sunucu kozmetiklerinin istemcide çizilebilmesi, önizleme → onay → satın alma → giy |
| `server: dart test` | 64 geçti | |
| `scripts/db-testleri.sh` | Geçti | 60 migration sıfırdan, tekrar çalıştırma, maç sürerken 062 |
| `database/tests/062_cosmetic_shop_test.sql` (yeni) | Geçti | varsayılan kapalı, kozmetik dışı teklif reddi, beyaz liste/platform, yetersiz elmas, önce ücretsiz sonra ücretli, tekrar anahtarı, sahiplik, giyme, duraklatılan teklif, tekrar kozmetikte altın yok, başlangıç paketi çerçevesi |
| Yerel uçtan uca (gerçek sunucu + PostgreSQL) | 11/11 | kapalıyken 409, açınca 4 teklif, 50 ücretsiz + 70 ücretli, tekrar anahtarı, sahip olunan 409, yetersiz 409, geçersiz kimlik 404, oturumsuz 401, envanter, defter |

## Faz 5 — Güçsüz premium sezon yolu

| Paket | Sonuç | Not |
|---|---|---|
| `flutter analyze` | Temiz | |
| `flutter test` | **1220 geçti** (45 atlanan) | goldenlar aynı |
| `test/season_premium_test.dart` (yeni) | 4 geçti | ücretli elmas ödül etiketi, teklif yalnız sunucu satarken, elmas bölümünde premium yol paket olarak görünmez |
| `test/cosmetic_shop_test.dart` | 7 geçti | "çizilemeyen ürün satılmaz" kontrolü 063 pas çerçevelerini de kapsıyor (paletleri eksikti; bu kontrolle eklendi) |
| `scripts/db-testleri.sh` | Geçti | 61 migration sıfırdan, tekrar çalıştırma, maç sürerken 063 |
| `database/tests/063_power_free_season_pass_test.sql` (yeni) | Geçti | sürüm 2, ücretsiz yol aynı, premium yolda güç yok, katalog kapısı, geriye dönük 24 ödül (12+12), premium yol altın vermez, ikinci alım reddi, iade (premium, elmas, giyilen çerçeve), güçlü yolda satış yok |
| Yerel uçtan uca (gerçek sunucu + PostgreSQL, test sağlayıcı) | 10/10 | yeni sezon güçsüz, satın alma + mağaza bildirimi, premium açıldı, geriye dönük 5+5, 20 ücretli elmas, pas çerçevesi, ikinci alım ödülsüz |
| Yerel psql notu | — | Windows psql WIN1254 kodlamasıyla "Ş/Ğ" harfinde takılıyordu; 063 metinleri bu harfleri kullanmıyor (CI Linux/UTF-8) |

## Faz 6 — Yönetim / LiveOps

| Paket | Sonuç | Not |
|---|---|---|
| `server: dart analyze` / `dart test` | Temiz / 64 geçti | |
| `scripts/db-testleri.sh` | Geçti | 62 migration sıfırdan, tekrar çalıştırma, maç sürerken 064 |
| `database/tests/064_monetization_admin_test.sql` (yeni) | Geçti | rolsüz red, viewer okur ama değiştiremez, operator ayar + denetim aktörü, operator gerçek parayı açamaz / ürünü yayına alamaz, gerekçe zorunlu, owner yayına alır, geri alınan rol, teklif fiyatı ve bilinmeyen alan reddi, acil kapatma, 6 denetim satırı, deney (geçersiz ağırlık, taslakta grup yok, kalıcı atama, dağılım, durmuş deney), istemci ayarında deney, metrik biçimi, saklama süresi ve 30 gün alt sınırı |
| Yerel uçtan uca (gerçek sunucu + PostgreSQL) | 17/17 | 401, rolsüz 403, operator 200/403, gerekçesiz 409, bilinmeyen 404, teklif, deney, acil kapatma, denetim, owner yayın |
| Flutter | Değişiklik yok | Faz 6 yalnız sunucu ve veritabanı |

## Sertleştirme turu — son regresyon (29 Kasım 2026)

Yerel: Windows 10, Flutter 3.50.1, PostgreSQL 17. Commit `5c5f760..3552f07`.

| Paket | Sonuç |
|---|---|
| `flutter analyze` | temiz |
| `flutter test` | 1244 geçti, 45 atlandı |
| Sunucu isteyen 2 test dosyası, gerçek sunucuyla | 9/9 geçti (atlama yok) |
| `server: dart analyze` / `dart test` | temiz / 96 geçti |
| `scripts/db-testleri.sh` | geçti (sıfırdan, 060–069 kural testleri, tekrar, maç sürerken yükseltme) |
| `scripts/gecmis-veri-kontrolu.sh` SINIR=060, 065 | veri değişmedi |
| `scripts/monetizasyon-yaris-testi.sh` | 14/14 |
| `tool/full_match_test.dart`, `tool/realtime_test.dart` (gerçek sunucu) | geçti; sunucu günlüğünde jeton yok |
| `flutter build web --release` | başarılı |
| Yönetim paneli (yerel Chrome) | 16 sayfa hatasız; ayar değişikliği, gerçek para onay reddi, denetim kaydı, 375 px görünüm |

**Çalıştırılmayanlar:** Android debug/release/AAB (JDK 17 ve SDK 37 yok), iOS,
tarayıcı uçtan uca testi (chromedriver yok; CI'da push sonrası), gerçek
AdMob / Google Play / App Store, gerçek cihaz, performans ve bellek profili,
`esz-zamanli-yaris-testi.sh` (bu turda yerelde çalıştırılmadı; CI'da).

Atlanan 45 test: `api_integration_test` 7 ve `match_history_integration_test`
2 (sunucu yoksa atlanır); `v21_home`, `v21_collection`, `v21_daily_home`
dosyalarında 12'şer ek boyutun golden karşılaştırması (görsel depoda yok,
taşma denetimleri çalışır; `V21_TUM_GOLDEN=1` ile açılır). Linux CI'da bütün
golden karşılaştırmaları atlanır.

## Son cila turu (29 Kasım 2026, yerel; push edilmedi)

| Paket | Sonuç |
|---|---|
| `flutter analyze` / `flutter test` | temiz / 1285 geçti, 45 atlandı |
| sunucu `dart analyze` / `dart test` | temiz / 115 geçti |
| `packages/shared_models` `dart test` | 53 geçti |
| `scripts/db-testleri.sh` (73 migration) | geçti |
| `scripts/gecmis-veri-kontrolu.sh` SINIR=070, 072, 075 | veri değişmedi |
| `scripts/monetizasyon-yaris-testi.sh` | 14/14 |
| `server/tool/emote_test.dart` (gerçek sunucu) | 26/26 |
| Hesap silme uçtan uca (gerçek sunucu) | 15/15 |
| `full_match_test`, `realtime_test` | geçti |
| `flutter build web --release` | başarılı |
| Yönetim paneli (yerel tarayıcı) | ürün listesi, GIF önizleme, düzenleme, sezon reddi |
| Android, iOS, gerçek cihaz, CI | **çalıştırılmadı** |

## Brif uçtan uca senaryoları

| Senaryo | Durum |
|---|---|
| Reklam tamamlanır, tek ödül | SQL + istemci testi ✔ |
| Yarıda kapatılır, ödül yok | istemci testi ✔ (rezervasyon bırakılır) |
| SSV iki kez gelir, tek ödül | SQL ✔ |
| Günlük 3 tavan aşılamaz | SQL ✔ |
| Aktif PvP'de reklam yok | SQL ✔ |
| Reklam yüklenmezse oyun devam | istemci ✔ |
| Bayrak kapalıyken eski davranış | 1201 test, golden aynı ✔ |
| Satın alma senaryoları | Faz 3 ✔ test sağlayıcıyla; gerçek mağaza sandbox testi **BLOCKED** (hesaplar) |
| Gerçek cihazda gerçek AdMob test reklamı | Yapılmadı: AdMob hesabı ve cihaz gerekiyor |

## Ekonomi simülasyonu (`dart run tool/ekonomi/monetizasyon_simulasyonu.dart`)

Varsayım: günde 8 maç, %47 galibiyet, günde 16 saat sayaç.

| Profil (30 gün) | Altın | Sandık | Kart | Güç farkı |
|---|---:|---:|---:|---:|
| Reklamsız ücretsiz | 7.014 | 240 | 790 | 0 |
| Günde 1 reklam | 8.214 | 240 | 802 | +1,5% |
| Günde 3 reklam | 9.414 | 240 | 814 | +3,0% |
| Düşük / orta / yüksek harcama | 7.014 | 240 | 790 | **0** |
| Yalnız kozmetik | 7.014 | 240 | 790 | 0 |
| KARŞI-OLGU: ayrım olmasa, yüksek harcama | 49.014 | 240 | 1.210 | **+53,2%** |

Sonuç: ücretli/ücretsiz elmas ayrımı olmadan gerçek para satışı açılamaz
(R1). Reklam ödülü küçük (≈%3) ve enflasyon yaratmıyor.
