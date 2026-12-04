# İlerleme

Bağlam yenilenirse buradan devam edilir.

## Tamamlanan (27 Kasım 2026)

### Faz 0 — Denetim
* AUDIT, ARCHITECTURE, IMPLEMENTATION_PLAN, ECONOMY_RISK_ANALYSIS yazıldı.
* Üç çatışma: elmas→altın, premium sezon yolu, elmasla sandık. Karar:
  ücretli/ücretsiz elmas ayrımı; premium satış kapalı kalır.

### Faz 1 — Çekirdek (migration 060)
* `monetization` ayar türü (sürümlü, değiştirilemez), kapılar: global,
  özellik, platform, en düşük sürüm, beyaz liste, deterministik yüzde.
* `set_monetization_config` (doğrulamalı) + `monetization_admin_audit`
  (değiştirilemez) + `monetization_kill_switch`.
* `monetization_events` (analitik huni), `users.paid_gems` (0).

### Faz 2 — Ödüllü reklam
* SQL: `ad_sessions` (süreli rezervasyon), `ad_eligibility`,
  `ad_session_create`, `ad_session_client_event` (ödül vermez),
  `ad_ssv_grant` (tekil işlem, tavan yeniden sayımı, kredi),
  `ad_session_apply_credit`, `ad_status`, `monetization_client_config`.
* Sunucu: `server/lib/monetization/ad_ssv_verifier.dart` (ECDSA P-256,
  Google anahtar önbelleği), `monetization_routes.dart`
  (`/api/monetization/*`, `/api/ads/ssv`), `Env.deployStage`,
  `Env.monetizationTestProviders`.
* İstemci: `google_mobile_ads 9.2.0`, `lib/features/monetization/*`
  (modeller, API, sağlayıcı arayüzü + AdMob + web/yok, durum makinesi),
  `lib/ui_v21/screens/monetization/v21_ad_widgets.dart` (günlük ödül hapı,
  onay, doğrulama kutusu), sandık penceresinde reklamla −10 dk ve kayıtlı
  kredi. Android/iOS test uygulama kimlikleri.
* Belgeler: ADMOB_SETUP, SECURITY_REVIEW, TEST_REPORT, LIVEOPS_GUIDE,
  DEPLOYMENT_GUIDE, RELEASE_CHECKLIST, GOOGLE_PLAY_BILLING_SETUP,
  APPLE_IAP_SETUP (plan).
* Simülasyon: `tool/ekonomi/monetizasyon_simulasyonu.dart`.

### Faz 3 — Satın alma (migration 061)
* SQL: `gem_ledger.currency`, `users.paid_gems_debt`, `_paid_gem_add`
  (önce borç kapanır), `product_catalog` (güç içeriği CHECK ile yasak;
  4 ürün `draft`), `purchase_transactions`, `purchase_verification_events`,
  `purchase_grant_verified` (tekil, hesaplar arası engel, bekleyen ödeme),
  `purchase_mark_acknowledged`, `purchase_refund`, `purchase_history`.
* Sunucu: `purchase_verifier.dart` (Google Play, App Store, test sağlayıcı
  yalnız staging), `purchase_routes.dart` (`/api/purchases/*`,
  `/api/webhooks/google-play`, `/api/webhooks/apple`). Anahtar yoksa 503.
* İstemci: `in_app_purchase`, `lib/features/monetization/purchase/*`
  (mağaza arayüzü + IAP + yok, akış denetleyicisi), mağazada
  `V21GemPacksSection` (cayma hakkı onayı, geri yükleme).
* CI: simülatör analiz uyarıları; Android release'te eklenti lint çökmesi
  (`lint { checkReleaseBuilds = false }`).

### Faz 4 — Kozmetik mağaza + başlangıç paketi (migration 062)
* SQL: 5 yeni kozmetik (Neon / Kızıl Alev / Zümrüt / Çaylak çerçeve,
  Yıldız Yağmuru zafer animasyonu; tekrar telafisi 0 altın),
  `cosmetic_offers` (yalnız kozmetik; tetikleyiciyle denetlenir),
  `cosmetic_purchases` (oyuncu+kozmetik tekil, istek anahtarı tekil, ücretsiz/ücretli
  dağılımı), `cosmetic_shop`, `buy_cosmetic` (önce ücretsiz elmas, kapı
  `cosmetic_shop_enabled`). Başlangıç paketi içeriği: 50 ücretli elmas +
  Çaylak çerçevesi (taslak kalır).
* Sunucu: `cosmetic_shop_routes.dart` (`GET /api/shop/cosmetics`,
  `POST /api/shop/cosmetics/buy`).
* İstemci: `lib/features/monetization/cosmetics/cosmetic_shop.dart`,
  `lib/ui_v21/screens/monetization/v21_cosmetic_shop.dart` (teklif kartları,
  önizleme, açık onay, giy). Kozmetik mağaza açıkken mağaza sekmeli
  (PAKETLER / KOZMETİK / ELMAS); kapalıyken ekran aynen eski hâli.
  Başlangıç paketi afişi elmas bölümünde. Çerçeve paleti ve zafer
  animasyonu çizimleri `v21_cosmetics.dart`.
* Yalnız oyunda gerçekten çizilen kozmetikler satılır (çerçeve: profil ve
  açık profil; zafer: maç sonu). Test sunucu tohumuyla istemci çizimini
  karşılaştırır.

### Faz 5 — Güçsüz premium sezon yolu (migration 063)
* Sezon kuralı sürüm 2: ücretsiz yol 035 ile birebir aynı; premium yol
  yalnız ücretli elmas (kademe başına 5, 10/20/30/40'ta 20, 25'te 25) ve
  pas çerçeveleri (1: Buz Kristali, 50: Altın Kupa; telafi 0). Tablo sezon
  başında dondurulduğu için SÜREN sezon değişmez; yeni sezonlar sürüm 2.
* Satış kapısı `_season_premium_power_free`: süren sezonun premium yolu
  tamamen güçsüz değilse ürün katalogda görünmez, doğrulansa da premium
  verilmez (iade için işaretlenir). Sezon başına tek alım.
* Ürün `season_pass_premium` (SEASON_PASS, taslak). Satın alma süren sezona
  bağlanır; ulaşılmış kademeler hemen alınabilir (geriye dönük), alınmayanlar
  sezon sonunda otomatik. İade: premium kalkar, premium yoldan alınan ücretli
  elmas (borçla) ve pas kozmetikleri geri alınır.
* `_season_grant` yeni ödül türü `paid_gems`; `season_premium_status`.
* İstemci: `SeasonReward.isPaidGems`, sezon ekranında `V21SeasonPremiumOffer`
  (yalnız sunucu satarken), ödül yolunda elmas ve çerçeve simgesi; elmas
  bölümünde premium yol paket gibi listelenmez.
* 035/036 testleri kendi tablolarını (sürüm 1) işlem içinde sabitler.

### Faz 6 — Yönetim / LiveOps (migration 064)
* `admin_users` (viewer / operator / owner; yalnız veritabanından verilir),
  rol denetimli fonksiyonlar: ayar, acil kapatma, ürün durumu, kozmetik
  teklif, deney oluştur/başlat/durdur, genel bakış, metrik, deney raporu.
  Gerçek para açan bayraklar ve ücretli ürünü yayına alma yalnız owner.
  Her değişiklik gerekçeyle değiştirilemez denetime.
* Deneyler: `monetization_experiments`, kalıcı `experiment_assignments`,
  `experiment_variant`; istemci ayarında `experiments`.
* Metrikler: günlük reklam, satın alma (tahmini gelir, sandbox ayrı),
  iade, kozmetik (ücretsiz/ücretli elmas), dolaşımdaki ücretli elmas ve borç.
* Saklama: `purge_monetization_events` (180/90/400 gün), saatlik zamanlayıcı.
* Sunucu: `server/lib/monetization/admin_routes.dart`
  (`/api/admin/monetization/*`, dakikada 60 istek).

## Sertleştirme turu (Kasım 2026)

### G1 — Reklam (migration 065)
* Ödül altından **stil puanına** (`users.style_points`, `style_ledger`);
  yalnız `price_style` tanımlı kozmetikte harcanır (`buy_cosmetic_with_style`).
* Maç sonu isteğe bağlı teklif arayüzü (`V21PostMatchAdOffer`; bayrak kapalı).
* Maç koruması iki tarafta: sunucu oturum açarken ve "shown" anında; istemci
  `ActiveMatchGuard` + ön plan denetimi. Sunucudan izin gelmeden reklam açılmaz.
* Yaşam döngüsü: yükleme ve gösterim zaman aşımı, geç gelen reklamın yok
  edilmesi, ekran kapanınca rezervasyonun bırakılması.
* Ayarlar > Gizlilik: kişiselleştirilmiş reklam rızası (varsayılan kapalı),
  UMP gizlilik seçenekleri düğmesi. Ayrıntı: PRIVACY_AND_CONSENT.md.
* iOS: SKAdNetwork (Google), ATT istenmiyor.

### G2 — Satın alma sertleştirme (migration 066)
* Adet (coklu/kısmi), onay kuyruğu (`purchase_store_jobs`, ödülle aynı
  işlemde), `PurchaseWorker` (dakikada onay yeniden deneme, 6 saatte
  mutabakat), kısmi iade, iadenin geri alınması, bekleyen iptali.
* RTDN: satın alma (sunucuda ödül), iptal, tam/adet bazlı iade, paket adı
  denetimi. Apple: REFUND, REVOKE, REFUND_REVERSED, ONE_TIME_CHARGE,
  CONSUMPTION_REQUEST (kayıt), oransal iade, yeni API adresleri, tür denetimi.
* Onayda 400 artık körlemesine başarı sayılmıyor.
* Test sağlayıcı yalnız `DEPLOY_STAGE=local|staging` açıkça yazılırsa;
  aksi hâlde istenirse üretimde sunucu açılmaz.
* Android tüketme sırası hatası 4b14372'de (ayrı commit) düzeltilmişti.

### G5 + G6 — Sezon ve deney/analitik (migration 067)
* Pas çerçeveleri sezona göre döner (3 set) ya da sezona özel tanımlanır;
  yalnız yeni sezon tablosuna uygulanır. Sahip olunan kozmetik yerine 100
  stil puanı (iade/geri alma dahil). Sezon sonu, geç alım, kapanmış sezonun
  iadesi testli.
* Deney parametresi `daily_rewarded_ad_limit` (0–3); etkin limit
  min(deney, genel ayar, 3); geç gelen SSV de aynı limitle.
* `admin_analytics`: D1/D7/D30, DAU, ARPDAU/ARPPU/dönüşüm (para birimi
  başına, tahmini), istemci doluluk oranı, ücretli/ücretsiz ilerleme ve
  galibiyet oranı. eCPM ve reklam geliri **null** (veri kaynağı yok).
* Deney raporu: grup başı D1/D7, gelir, karar (`failed_retention_down`;
  kohort < 100 ise `insufficient_data`). İstatistiksel anlamlılık testi yok.

### G4 — Kozmetik genişletmesi (migration 068)
| Tür | Ekranda | Mağazada |
|---|---|---|
| Profil / lig çerçevesi | profil, açık profil (043 lig çerçeveleri artık çiziliyor) | profil çerçevesi evet; lig çerçevesi kupa yolu ödülü |
| Kart arkası | paket açılışı | evet |
| Stadyum teması | ana sayfa ve maç göğü (yalnız telefon düzeni) | evet |
| Arena görünümü (yağmur) | maç ekranı | hayır (sezon ödülü; tekrarı altına döndüğü için satılmaz) |
| Kart görünümü (zemin) | maç ekranında kendi kartların | hayır (aynı neden) — **kart çerçevesi satışı yok** |
| Forma | profil avatar renkleri | evet |
| Gol kutlaması | turu kazanınca | evet |
| Maç girişi | ilk turda bir kez | evet |
| Açılış efekti | paket açılışı | evet |
| Zafer animasyonu | maç sonu | evet (062) |

Her teklif, oyunda kullanılan bileşenle önizlenir. Kozmetikler yalnız kendi
ekranında görünür (rakip görmez). Güç ve altın değişmez (068 SQL testi).
Efektler dokunuşu engellemez, kısa sürer, animasyon kapalıyken çizilmez;
gerçek cihazda performans **ölçülmedi**.

### G3 — Yönetim paneli (migration 069)
* `/admin`: 16 sayfa, filtre/sayfalama, grafik, CSV, koyu tema, mobil.
* Ayrı yönetici girişi (parola + TOTP), çerez oturumu, CSRF, kilit, kritik
  işlemde yeniden doğrulama, gerçek para için onay ifadesi; hesap yalnız
  `bin/admin_setup.dart` ile. `/api/admin/monetization` artık oyuncu jetonu
  kabul etmez. Ayrıntı: ADMIN_PANEL.md.

### G7–G9 — CI, regresyon, yayın hazırlığı
* CI'daki kalıcı kırık: tarayıcı testi İngilizce açılıyordu (düzeltildi,
  **push sonrası doğrulanacak**). Android lint yalnız webview eklentisinde
  kapalı (**CI'da doğrulanacak**).
* Eşzamanlılık betiği CI'ya eklendi. Rehber:
  STAGING_AND_RELEASE_SETUP.md. Teslim matrisi: ACCEPTANCE_MATRIX.md.
* **Yayın engeli:** hesap silme yok.

## Sıradaki

| Adım | Not |
|---|---|
| 2d | KVKK metni (avukat), UMP açılışta güncelleme, `PrivacyInfo.xcprivacy`, tam SKAdNetwork listesi |
| 3b | Gerçek cihazda Google lisans testi / Apple sandbox (hesaplar BLOCKED); hukuk metni onayı (cayma hakkı cümlesi) |
| 4b | Satılabilir kart çerçevesi / kart görünümü, koleksiyon ve kadro ekranlarında kart görünümü, web düzeninde stadyum teması, cihazda performans ölçümü |
| 5b | 3 setten sonra çerçeveler tekrar eder (telafi stil puanı); yeni set için kozmetik + istemci paleti gerekir |
| 6b | Panelden ürün/teklif oluşturma, mağaza gelir raporu entegrasyonu, panel tarayıcı testi |
| 7 | Tam regresyon, güvenlik incelemesi, yayın belgeleri |

## BLOCKED (insan / hesap)

* AdMob hesabı, gerçek reklam birimleri, SSV adresinin konsolda tanımı
* Google Play Console ürünleri + hizmet hesabı; App Store Connect ürünleri + API anahtarı
* KVKK aydınlatma metni, gizlilik politikası, mağaza beyanları (hukuk)

## Onay bekleyen (yapılmadı)

* Staging'e 060 + 061 + 062 + 063 + 064 deploy (commit/push kullanıcı kararı)
* İlk yönetici rolünü vermek (`admin_users`; kime, hangi rol)
* Premium sezon yolunu satışa açmak (`season_pass_premium` active, `premium_season_pass_enabled`; gerçek para)
* Kozmetik mağazayı açmak (`cosmetic_shop_enabled`) ve teklif fiyatlarını onaylamak
* Gerçek para tahsilatını açmak (`iap_enabled`, ürünleri `active` yapmak)
* Üretimde herhangi bir monetizasyon bayrağını açmak
