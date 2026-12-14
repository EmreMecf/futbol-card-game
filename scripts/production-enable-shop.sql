-- =====================================================================
-- URETIM: kozmetik magazasini BIR KEZ acar (production-db-migrate.sh cagirir)
-- =====================================================================
-- Staging'deki gibi magazada kozmetikler elmasla satin alinabilir.
--
-- ACMAZ: gercek para (iap, elmas paketi, baslangic paketi, premium sezon
-- yolu) ve reklamlar. Bunlar gercek AdMob ve magaza urun kimlikleri
-- girildikten sonra ayri adimla acilir.
--
-- Tek seferliktir: monetization_admin_audit'te 'production-shop-enable-v1'
-- kaydi varsa hicbir sey degistirmez; yonetici sonradan kapatirsa yeniden
-- acilmaz.
-- =====================================================================
BEGIN;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_environment WHERE stage = 'production') THEN
    RAISE EXCEPTION 'URETIM: veritabani production damgali degil';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtext('production:shop:enable:v1'));
  IF EXISTS (SELECT 1 FROM monetization_admin_audit WHERE actor = 'production-shop-enable-v1') THEN
    RAISE NOTICE 'URETIM: magaza daha once acildi; ayarlar korunuyor';
    RETURN;
  END IF;
  PERFORM set_monetization_config(
    '{"monetization_enabled":true,"cosmetic_shop_enabled":true,
      "rewarded_ads_enabled":false,"daily_reward_ads_enabled":false,
      "chest_speedup_ads_enabled":false,"post_match_ads_enabled":false,
      "first_session_ads_enabled":false,"ranked_match_ads_enabled":false,
      "iap_enabled":false,"gem_packs_enabled":false,"starter_pack_enabled":false,
      "premium_season_pass_enabled":false,"interstitial_ads_enabled":false,
      "banner_ads_enabled":false,"native_ads_enabled":false,
      "ad_server_verification_required":true,"purchase_server_verification_required":true,
      "rollout_percent":100,"platforms":["android","ios"]}'::jsonb,
    'production-shop-enable-v1', 'Uretim: kozmetik magazasi acik; gercek para ve reklam kapali');
  RAISE NOTICE 'URETIM: kozmetik magazasi acildi; para ve reklam kapali';
END $$;
COMMIT;
