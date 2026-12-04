# Kabul Matrisi — Sertleştirme Turu (29 Kasım 2026)

Durumlar: **VERIFIED** (uygulandı ve bu ortamda çalıştırılarak doğrulandı),
**IMPLEMENTED** (kod var, burada çalıştırılamadı), **PARTIAL**, **BLOCKED**
(hesap / ortam / insan onayı), **FAILED**.

> **04.12.2026 yeniden doğrulama (`34038a6`):** Flutter analyze temiz, 1285 test geçti / 45 atlandı; sunucu analyze temiz, 115 test geçti; DB testleri 73 migration (075'e kadar), 48 kural testi geçti; GitHub CI'da 7 işin 7'si yeşil, iOS TestFlight iş akışı yeşil. CI ve yerel kanıtla güncellenen satırlar: Android release/AAB, iOS derleme, Actions, hesap silme, lint (FAILED/PARTIAL).

Test adları: SQL = `database/tests/<dosya>`, S = `server/test/<dosya>`,
F = `test/<dosya>`. Son çalıştırma sonuçları: TEST_REPORT.md.

## Son cila ve cihaz hazırlığı turu (29 Kasım 2026, `17cc3db` üstüne)

Bu turun commit'i henüz push edilmedi, CI'da çalışmadı. Aşağıdaki
tablo eski tabloların ilgili satırlarının yerine geçer. Hiçbir satır gerçek
cihazda denenmedi.

### Commitler

| Commit | İçerik | CI |
|---|---|---|
| `63b07a5` | Sezon yolu ekranı | Android **kırmızı** |
| `091f42b`…`7fa0466` | Emoji sistemi (070) | Android **kırmızı**, diğerleri yeşil |
| `17cc3db` | Eşya, çerçeve, kart arkası (071) | Android **kırmızı**, diğer 6 iş yeşil |
| `Son cila` commit'i | Bu tur (072–075) | push edilmedi, çalışmadı |

### P0

| Gereksinim | Durum | Kanıt | Kalan |
|---|---|---|---|
| Hesap silme | VERIFIED (yerel) | SQL 072, S/F account_deletion, gerçek sunucu 15/15 | destek e-postası, hukuk metni, Apple jeton iptali; cihazda denenmedi |
| Apple JWS + sertifika zinciri | PARTIAL | S apple_jws (sahte zincir, 11 saldırı örneği); kök parmak izi Apple listesinden | gerçek Apple bildirimiyle denenmedi; OCSP yok |
| Test sağlayıcı üretim veritabanında çalışamaz | VERIFIED | SQL 073; sunucu damgasız veritabanında açılmadı, staging damgalıda açıldı | operatör üretimi `production` damgalamalı |
| Android release lint | PARTIAL | Release derlemesi CI'da yeşil (`34038a6`); ama release lint hâlâ `checkReleaseBuilds = false` ile kapalı (webview eklentisinde lint çökmesi; hedefli çözüm `3552f07` CI'yı kırdı, geri alındı) | AGP / eklenti güncellenince yeniden denenmeli |
| Debug APK / release APK / AAB (Java 17+) | VERIFIED (CI) | CI `34038a6` (çalıştırma 47285642357): "Staging release APK", "Debug APK ve release AAB derlenebilirlik" başarılı | yerelde Java 17 / SDK 37 yok; AAB debug anahtarıyla (yükleme anahtarı yok) |
| Google / Apple sandbox | BLOCKED (hesap) | SANDBOX_AND_DEVICE_TESTS.md | — |
| Gerçek para / reklam kapalı | VERIFIED | varsayılanlar değişmedi | — |

### P1 görsel

| Gereksinim | Durum | Not |
|---|---|---|
| 10 GIF gerçek maç ekranında | VERIFIED (widget testi, görüntülü) | cihazda değil |
| Kenara değen GIF'lerde kesilme | VERIFIED (inceleme): **kaynakta kesik var** | 5 emoji; yeniden üretim ASSET_REQUIREMENTS.md |
| Renk ve karakter | VERIFIED | dosyalar yeniden kodlanmıyor |
| Baştan oynatma ve bitiş | VERIFIED (widget testi) | — |
| Düşük donanımda bellek / FPS | BLOCKED (cihaz) | ölçüm rehberi yazıldı |
| Mağaza ve koleksiyonda duran önizleme | VERIFIED | mevcut testler |
| XP çubuğu animasyonu | VERIFIED (widget testi) | — |
| Sezon boşlukları ve premium yol | VERIFIED (golden) | cihazda görülmedi |
| Eksik görsel listesi | VERIFIED | ASSET_REQUIREMENTS.md |

### P1 yönetim paneli (074)

| Gereksinim | Durum | Not |
|---|---|---|
| Ürün oluşturma | VERIFIED (SQL) | yalnız paketli ve ürünü olmayan görselden; bugün böyle görsel yok |
| Ad / açıklama / nadirlik / sıra | VERIFIED | SQL + yerel tarayıcıda düzenleme |
| GIF önizleme | VERIFIED | yerel tarayıcı |
| Sezon ödülü atama | VERIFIED | SQL: yalnız başlamamış sezon, premium yol; eski tablo aynı; panelde ret denendi |
| Uygulama sürümü / görsel denetimi | VERIFIED | SQL |
| Fiyat ve kampanya | VERIFIED | mevcut + taslak teklif oluşturma |
| Güvenli görsel dağıtımı | IMPLEMENTED (yalnız değerlendirme) | OPERATIONS.md |
| Panelde teklif oluşturma / yeni ürün düğmesi | IMPLEMENTED | tarayıcıda tıklanmadı |

### P1 regresyon

| Gereksinim | Durum | Not |
|---|---|---|
| 039 rastgele hatası | VERIFIED | kök neden: eski kurallı teslim rastgele kart aktarıyor, test o mevkide ikinci kart varsayıp boş kart gönderiyordu; 60 kurguda 1 hata → düzeltme sonrası 0; tohumlar sabit; retry yok |
| Emoji güvenlik / kopma testleri | VERIFIED | SQL, F, gerçek sunucu 26/26 |
| 070–075 veri güvenliği | VERIFIED | geçmiş veri denetimi 070, 072, 075; maç sürerken yükseltme |
| Web regresyonu | PARTIAL | testler + release derlemesi; tarayıcı uçtan uca yalnız CI'da (bu turda çalışmadı) |
| Android regresyonu | BLOCKED | yukarıda |
| İki cihaz rehberi | IMPLEMENTED | uygulanmadı |

### P2

| Gereksinim | Durum | Not |
|---|---|---|
| AdMob raporlama yapılandırması | PARTIAL | yalnız belge; kod yok, hesap yok |
| Gerçek / tahmini ayrımı | VERIFIED | değişmedi |
| Analitik rızası | VERIFIED | SQL 075, F; hangi olayın rıza istediği hukuk kararı |
| Platform gizlilik beyanları | PARTIAL | eksikler listelendi |
| Performans, yedek, hata izleme | PARTIAL | değerlendirme; yük testi ve yedek yok |

## Görev 1 — Reklam (`5c5f760`, 065)

| Gereksinim | Durum | Kanıt | Kalan risk |
|---|---|---|---|
| Maç sonu isteğe bağlı reklam arayüzü | VERIFIED | F privacy_and_postmatch | gerçek cihazda görülmedi; bayrak kapalı |
| Ödül yalnız kozmetik puan / hesaba bağlı | VERIFIED | SQL 065, 060 | sandık hızlandırma (zaman) korunuyor |
| Günlük altın ödülünün yeniden değerlendirilmesi | VERIFIED | ECONOMY_RISK_ANALYSIS §3, simülasyon | stil fiyatları ürün kararı |
| UMP gizlilik seçenekleri düğmesi | IMPLEMENTED | F privacy (sahte sağlayıcı) | gerçek UMP formu cihazda denenmedi |
| KVKK ve gizlilik tercihi altyapısı | PARTIAL | SQL 065 (rıza geçmişi) | metinler insan onayı; analitik rıza anahtarı bağlı değil |
| iOS ATT doğrulaması | PARTIAL | PRIVACY_AND_CONSENT; `5d91d82`: `PrivacyInfo.xcprivacy` + 50 SKAdNetwork kimliği | ATT istenmiyor (IDFA yok); cihazda doğrulanmadı |
| Timeout, lifecycle, dispose, arka/ön plan | VERIFIED | F ad_hardening (10) | gerçek AdMob SDK ile değil, sahte sağlayıcıyla |
| Yüklenirken maç başlarsa açılmaması | VERIFIED | SQL 065, F ad_hardening | — |
| PvP koruması istemci + sunucu | VERIFIED | SQL 060/065, F ad_hardening | — |
| Günlük 3 sınırı | VERIFIED | SQL 060/067, yarış testi | — |
| Gerçek reklam kapalı | VERIFIED | ayar varsayılanı, test kimlikleri | — |

## Görev 2 — Satın alma (`4b14372`, `94d02c5`, 066)

| Gereksinim | Durum | Kanıt | Kalan risk |
|---|---|---|---|
| Resmi belgelerle karşılaştırma | VERIFIED | bulgular uygulandı / SECURITY_REVIEW | productsv2'ye geçilmedi |
| RTDN türlerinin değerlendirilmesi | VERIFIED | S purchase_hardening | `pendingRefundReviewNotification` işlenmiyor |
| Bekleyen / iptal / tamamlanan / iade | VERIFIED | SQL 061/066, S | gerçek mağazayla denenmedi |
| Apple webhook JWS + API doğrulaması | PARTIAL | API sorgusu doğrulandı | bildirim ve işlem imzası (x5c) doğrulanmıyor |
| Kısmi / tam iade | VERIFIED | SQL 066 | gerçek Apple/Google yükleriyle değil |
| Kalıcı idempotent onay/tüketme yeniden deneme | VERIFIED | SQL 066, S işçi, yarış | tüketme istemcide (4b14372); sunucu onaylar |
| Mutabakat işçisi | IMPLEMENTED | S (sahte HTTP) | gerçek Voided Purchases API'siyle değil |
| Kapanma / bağlantı kopmasında kayıp yok | PARTIAL | F purchase, SQL kuyruk, RTDN | gerçek cihazda denenmedi |
| Test sağlayıcı üretimde imkânsız | VERIFIED | S purchase_hardening, env | operatör `DEPLOY_STAGE=staging` yazarsa üretim DB'sinde çalışır |
| Ücretli elmasın güce dönmemesi | VERIFIED | SQL 066 fonksiyon denetimi, simülasyon | liste testi yeni fonksiyonda insan incelemesi ister |
| Gerçek tahsilat kapalı | VERIFIED | ürünler draft, bayrak kapalı | — |

## Görev 3 — Yönetim paneli (`0c0e4b1`, 069)

| Gereksinim | Durum | Kanıt | Kalan risk |
|---|---|---|---|
| Gerçek API'ye bağlı responsive panel, 16 sayfa | VERIFIED | yerel Chrome: 16 sayfa hatasız, 375 px | otomatik tarayıcı testi yok |
| Yeni framework yok | VERIFIED | gömülü HTML/CSS/JS | — |
| Viewer / Operator / Owner | VERIFIED | SQL 064/069, S | — |
| Ayrı kimlik doğrulama + 2FA | VERIFIED | S admin_auth, yerel giriş | anahtar sızıntısı riski |
| Güvenli oturum, kritik işlemde yeniden doğrulama | VERIFIED | S, SQL 069 | hız sınırı bellekte |
| Filtreleme, sayfalama | VERIFIED | SQL 069, yerel | — |
| Grafikler | VERIFIED | yerel dashboard | basit çubuk grafik |
| CSV dışa aktarma | IMPLEMENTED | kod; indirme tarayıcıda denenmedi | 10.000 satır sınırı |
| Mobil, dark mode | VERIFIED | yerel 375 px, koyu tema | — |
| Loading / error / empty | VERIFIED | yerel (boş), kod | hata durumu elle tetiklenmedi |
| Zorunlu gerekçe, gerçek para için owner + onay | VERIFIED | yerel + S + SQL | — |
| Gerçek / tahmini gelir ayrımı | VERIFIED | dashboard | gerçek gelir kaynağı bağlı değil |
| Ürün/teklif oluşturma | PARTIAL | yalnız durum/fiyat | oluşturma SQL ile |

## Görev 4 — Kozmetik (`bac434c`, 068)

| Gereksinim | Durum | Kanıt | Kalan risk |
|---|---|---|---|
| Kart arkası, stadyum, forma, gol, giriş, açılış, lig çerçevesi | VERIFIED | F cosmetic_shop, SQL 068 | widget testi; cihazda görülmedi |
| Arena görünümü, kart görünümü | PARTIAL | maç ekranında çiziliyor | satışta değil |
| Satılabilir kart çerçevesi | PARTIAL | — | yok |
| Gerçek kullanım alanında önizleme | VERIFIED | F önizleme testi | — |
| Çizilmeyen ürün satılmaz | VERIFIED | F (22+ satır) | — |
| PvP okunabilirliği / güç etkisi | PARTIAL | SQL güç değişmiyor; efekt dokunuşu engellemez | okunabilirlik gözle denetlenmedi |
| Performans | PARTIAL | RepaintBoundary | ölçülmedi |
| Mevcut kozmetikler korunur | VERIFIED | yalnız ekleme | — |

## Görev 5 — Premium sezon (`70deacb`, 067)

| Gereksinim | Durum | Kanıt | Kalan risk |
|---|---|---|---|
| Sezon başına farklı kozmetik | VERIFIED | SQL 067 | 3 setten sonra tekrar |
| Boş ödül engeli + güçsüz alternatif | VERIFIED | SQL 067 | — |
| Süren sezon tablosu değişmez | VERIFIED | SQL 063/067 | — |
| Sezon sonu, geç alım, iade, geriye dönük | VERIFIED | SQL 063/067 | geç alım süren sezona bağlanır (ürün kararı) |
| Satış öncesi ekonomi testi | VERIFIED | simülasyon + SQL | satış kapalı |

## Görev 6 — A/B ve analitik (`70deacb`, 067)

| Gereksinim | Durum | Kanıt | Kalan risk |
|---|---|---|---|
| Kalıcı atama korunur | VERIFIED | SQL 064 | — |
| Sunucu tarafı reklam limiti, control/2/3 | VERIFIED | SQL 067 | — |
| Güvenlik tavanı aşılamaz | VERIFIED | SQL 067 | — |
| D1/D7/D30 | VERIFIED | SQL 067 | aktiflik = maç oynamak |
| ARPDAU, ARPPU, conversion | VERIFIED | SQL 067 | tahmini gelir |
| Fill rate | PARTIAL | istemci olaylarından | yükleme/gösterim hatası ayrılmıyor |
| eCPM / reklam geliri | BLOCKED | null döner | AdMob raporlama API'si |
| Uydurma metrik yok | VERIFIED | SQL 067 | — |
| Ücretli/ücretsiz ilerleme ve galibiyet | VERIFIED | SQL | nedensellik değil |
| Gelir↑ retention↓ = başarısız | VERIFIED | SQL 067 sentetik kohort | anlamlılık testi yok |

## Görev 7 — Android ve CI (`3552f07`)

| Gereksinim | Durum | Kanıt | Kalan risk |
|---|---|---|---|
| Lint nedeni araştırması | PARTIAL | CI günlüğü: webview lintVital çökmesi | kök neden (lint/Kotlin sürümü) kanıtlanmadı |
| Sürüm değerlendirmesi | PARTIAL | AGP 9.3.1, KGP 2.4.20, webview 4.14.1 | yükseltme denenmedi |
| Genel lint yeniden açık, hedefli çözüm | FAILED | hedefli çözüm (`3552f07`) CI'da release derlemesini kırdı; `checkReleaseBuilds = false` geri geldi | genel kapatma sürüyor |
| Java 17+ debug/APK/AAB | VERIFIED (CI) | CI `34038a6` Android işi başarılı (Java 17, SDK 37) | yerelde denenmedi |
| Actions kontrolü ve düzeltme | VERIFIED | CI `34038a6`: 7 işin 7'si başarılı (tarayıcı uçtan uca dahil) | — |
| 45 atlanan test nedeni | VERIFIED | 9 sunucu testi + 36 depoda saklanmayan golden | Linux CI'da bütün goldenlar atlanır |
| Gereksiz atlamalar | VERIFIED | 9 sunucu testi gerçek sunucuyla 9/9 geçti; 36 golden bilerek | sunucu testleri CI'ya eklenmedi |

## Görev 8 — Regresyon ve güvenlik

| Gereksinim | Durum | Not |
|---|---|---|
| Flutter analyze / test | VERIFIED | analiz temiz; 1244 geçti, 45 atlandı (9'u sunucu isteyen test, ayrıca gerçek sunucuyla 9/9; 36'sı saklanmayan golden) |
| Sunucu analyze / test | VERIFIED | analiz temiz; 96 geçti |
| Migration 060–069 testleri | VERIFIED | `db-testleri.sh`: sıfırdan, tekrar, maç sürerken yükseltme |
| Eski kullanıcı verisi | VERIFIED | `gecmis-veri-kontrolu.sh` SINIR=060, 065 |
| Aktif maçta migration | VERIFIED | db-testleri adım 4 |
| Web release | VERIFIED | `flutter build web --release` başarılı |
| Android release | VERIFIED (CI) | CI `34038a6` release APK + AAB |
| iOS | VERIFIED (CI derleme) | "iOS Staging - TestFlight" iş akışı `e88464d`'de başarılı; cihazda denenmedi |
| İki oyunculu PvP | VERIFIED | `full_match_test`, `realtime_test` (gerçek sunucu) |
| Reklam/satın alma eşzamanlılık | VERIFIED | `monetizasyon-yaris-testi.sh` 14/14 |
| İade ve çift ödül | VERIFIED | SQL 061/066, yarış |
| Yönetici yetki ve güvenlik | VERIFIED | S admin_auth, SQL 064/069, yerel |
| Bayrak kapalıyken eski davranış | PARTIAL | testler ve goldenlar aynı; **fark:** ayarlarda Gizlilik bölümü bayraktan bağımsız görünür, reklam ödülü ayarı stil puanına döndü |
| Performans / bellek sızıntısı | PARTIAL | dispose testleri var; profil ölçümü yapılmadı |

## İlk Master Prompt (Monetization System V1.0)

Yukarıdaki görev tablolarında karşılığı olan maddeler tekrar edilmedi.

### 14 değiştirilemez kural

| # | Kural | Durum | Kanıt / not |
|---|---|---|---|
| 1–2 | Reklam zorunlu değil, izlemeyen cezalanmaz | VERIFIED | isteğe bağlı düğmeler; simülasyon güç farkı %0 |
| 3 | Aktif PvP'de reklam yok | VERIFIED | SQL 060/065, F ad_hardening |
| 4 | Beklenmedik tam ekran reklam yok | VERIFIED | yalnız ödüllü, açık onayla; maç sonu teklifi kendiliğinden açılmaz |
| 5 | Parayla maç üstünlüğü yok | VERIFIED | SQL 061/063/066, simülasyon |
| 6 | Sunucu otoritesi | VERIFIED | SQL kuralları |
| 7 | Mevcut bakiye/kart/ilerleme korunur | VERIFIED | geçmiş veri denetimi, yalnız ekleme |
| 8 | Eşleştirme/WebSocket/PvP bozulmaz | VERIFIED | gerçek sunucuda tam maç ve bildirim zinciri |
| 9 | Reklam gizlenmez | VERIFIED | "REKLAM" etiketi |
| 10 | Bağımsız feature flag | VERIFIED | SQL 060 |
| 11 | Doğrulamasız gerçek para açılmaz | VERIFIED | bayraklar kapalı; owner + onay ifadesi |
| 12 | Gereksiz yeniden yazım yok | IMPLEMENTED | inceleme kanıtı yok, yargı |
| 13 | Sahte indirim / geri sayım / zorunlu satın alma yok | VERIFIED | böyle bir bileşen yok |
| 14 | Üretimde yıkıcı işlem yok | VERIFIED | deploy yapılmadı |

### Brifin henüz karşılanmayan ya da kısmi bölümleri

| Bölüm | Gereksinim | Durum |
|---|---|---|
| 11 | Unvan, avatar dekorasyonu, saha görünümü, nadirlik alanı | PARTIAL (yok) |
| 12 | Başlangıç unvanı; mevcut oyuncu uygunluğunun ayrı yönetimi | PARTIAL |
| 13/14.4 | Sezon ekranında gerçek mağaza fiyatı ve açıklama | IMPLEMENTED (teklif kartı; cihazda görülmedi) |
| 14.1 | Beş mağaza kategorisi, skeleton loading | PARTIAL (üç sekme; yükleme göstergesi) |
| 14.2 | Günlük ödül "merkezi" | PARTIAL (ana sayfada hap + onay penceresi) |
| 16 | Request ID, yapılandırılmış güvenlik günlüğü | PARTIAL (istek günlüğü var, request ID yok) |
| 17 | Panelden ürün oluşturma, katalog sıralama, mağaza kimliği düzenleme | PARTIAL |
| 17 | Tahmini reklam geliri, brüt/net gelir | BLOCKED (rapor API'leri) |
| 18 | Tam olay listesi | PARTIAL: `ad_offer_viewed/dismissed`, `shop_opened`, `product_viewed`, `cosmetic_previewed`, `purchase_started`, `season_pass_viewed` kaydedilmiyor |
| 18 | MAU, oturum süresi, opt-in ve tamamlama oranı | PARTIAL (rapor yok) |
| 19 | Simülasyonda takım gücü / gelişim hızı | PARTIAL (altın, sandık, kart, paket) |
| 24 | Hata izleme, yedekleme stratejisi, performans ölçümü | PARTIAL / yapılmadı |
| 27 | Mağaza ve reklam ekranlarının tasarım uyumu | PARTIAL (cihazda görsel denetim yok) |

## Görev 9 — Staging ve yayın

| Gereksinim | Durum | Not |
|---|---|---|
| AdMob / Play / App Store / Render rehberi | IMPLEMENTED | STAGING_AND_RELEASE_SETUP.md |
| Ortam değişkenleri, webhook, sandbox senaryoları | IMPLEMENTED | aynı |
| app-ads.txt, gizlilik, veri beyanı, yaş | PARTIAL | gereksinimler yazıldı; dosya/metin BLOCKED |
| Hesap isteyen adımlar | BLOCKED | |
| Üretime deploy yok | VERIFIED | push / deploy yapılmadı |
| Hesap silme (mağaza zorunluluğu) | VERIFIED (yerel) | `7e1b528`: SQL 072, uygulama içi + web sayfası; testler | destek e-postası ve hukuk metni insan onayı |
