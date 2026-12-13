# Futbol Card Arena — Yayın Yol Haritası

Kararlar (13 Aralık 2026):

| Konu | Karar |
|---|---|
| Yayıncı | Şahıs (şirket yok) |
| Google Play | Kişisel geliştirici hesabı (var) → 12 tester × 14 gün kapalı test şartı |
| Ad / alan adı | Futbol Card Arena · `futbolcardarena.com` |
| Site | Zorunlu sayfalar + tarayıcıdan oynama |
| E-posta | `destek@futbolcardarena.com` → Gmail'e yönlendirme (Cloudflare, ücretsiz) |
| Sunucu | Render üretim ortamı hemen (sunucu 7 $ + veritabanı 6 $) |

Tahmini maliyet: Render ~13–15 $/ay + alan adı ~10,5 $/yıl. E-posta, site ve
tarayıcı sürümü ücretsiz (Render statik site).

Adres planı:

| Adres | Ne |
|---|---|
| `futbolcardarena.com` | Tanıtım + gizlilik, şartlar, hesap silme, destek, `app-ads.txt` |
| `oyna.futbolcardarena.com` | Oyunun tarayıcı sürümü |
| `api.futbolcardarena.com` | Üretim sunucusu (gerçek oyuncular) |
| `futbol-card-staging-api-lzq3.onrender.com` | Staging (test, ücretsiz) |

İşaretler: **[SEN]** senin yapacağın (hesap, ödeme, konsol) · **[CLAUDE]**
kod/yapılandırma · **[ONAY]** açık onayın olmadan yapılmaz.

---

## Aşama 1 — Temel (bu hafta)

1. **[CLAUDE]** Üretim ortamı tanımı: `render.yaml`'a üretim sunucusu +
   veritabanı, üretim Dockerfile'ı ve migration betiği (test sağlayıcıları
   kapalı, `app_environment` = production). *Satın almadan önce biter;
   Render'da elle kurulum yapılmaz.*
2. **[SEN]** Alan adı: Cloudflare → Domain Registration → `futbolcardarena.com`
   (WHOIS gizliliği ücretsiz). Otomatik yenilemeyi aç.
3. **[SEN]** Cloudflare Email Routing: `destek@` → kendi Gmail'in.
4. **[SEN] [ONAY]** Render → Blueprints → Manual Sync → üretim kaynakları
   oluşur (ücretli). Ödeme yöntemi sende.
5. **[SEN]** Render'da `api.futbolcardarena.com` özel alan adı; Cloudflare'de
   verilen CNAME kaydı. **[CLAUDE]** sağlık ve WebSocket kontrolü.
6. **[SEN]** Staging: süresi dolan ücretsiz veritabanını sil, blueprint'i
   eşitle (yeni ücretsiz veritabanı), staging'i yeniden yayınla.

## Aşama 2 — Site ve yasal metinler

7. **[CLAUDE]** Statik site: ana sayfa, gizlilik politikası (KVKK aydınlatma),
   kullanım şartları, hesap silme sayfası, destek, `app-ads.txt` yeri.
8. **[SEN]** Metinlerdeki kişisel bilgiler (ad soyad, iletişim adresi) ve
   hukuki kontrol. Şahıs olarak uygulama içi satış yapan geliştiricinin
   adresi Play'de herkese açık görünebilir (AB "trader" beyanı).
9. **[CLAUDE]** Tarayıcı sürümü (`oyna.`) derlemesi ve üretim sunucusunda
   CORS ayarı. **[SEN]** Render statik siteleri + alan adı kayıtları.

## Aşama 3 — Google Play kapalı test (en az 14 gün)

10. **[SEN]** Upload anahtarı: `scripts/create-upload-key.ps1`; değerleri GitHub
    → Settings → Environments → `android-play` gizli değerlerine gir.
11. **[CLAUDE]** Play paketini üretim API adresiyle derle (iş akışı).
12. **[SEN]** Play Console: uygulama oluştur, mağaza kaydı
    (`docs/magaza/`), gizlilik politikası adresi, Data Safety, içerik
    derecelendirmesi, hedef kitle, hesap silme adresi.
13. **[SEN]** Kapalı test kanalı: 12+ testerin Gmail adresleri, AAB yükle.
    Testerlar **14 gün kesintisiz** kayıtlı kalmalı ve oyunu gerçekten
    oynamalı.
14. Test süresince satın alma ve reklam **test modunda** kalır.

## Aşama 4 — Gerçek para ve reklam (kapalı test sürerken hazırlık)

15. **[SEN]** Play Console → Ödeme profili (şahıs), vergi bilgileri.
    Mali müşavirle GVK 20/B (uygulama geliştirici kazanç istisnası) kontrolü.
16. **[SEN]** Play'de uygulama içi ürünler (`gems_starter_100`,
    `gems_popular_300`, `gems_large_700`, `season_pass_premium`).
17. **[SEN]** Google Cloud hizmet hesabı (Play satın alma doğrulaması) →
    anahtar Render üretim ortam değişkenine (sohbete yapıştırılmaz).
18. **[SEN]** AdMob: uygulama + ödüllü reklam birimi, SSV adresi
    `https://api.futbolcardarena.com/api/ads/ssv`, hassas kategori engelleri,
    GDPR mesajı; `app-ads.txt` siteye.
19. **[CLAUDE]** Derlemeye gerçek reklam kimlikleri (gizli değer olarak),
    üretim paketinde test kimliklerine izin verilmemesi.
20. **[ONAY]** Önce yalnız senin hesabın (whitelist) ile gerçek satın alma ve
    iade denemesi.

## Aşama 5 — Yayın

21. **[SEN]** Play → Üretim erişimi başvurusu (14 gün dolunca).
22. **[ONAY]** Üretimde satın alma ve reklamı aç: whitelist → %5 → %25 → %100.
23. iOS (TestFlight / App Store) — Apple Developer hesabı (99 $/yıl) alınınca.
