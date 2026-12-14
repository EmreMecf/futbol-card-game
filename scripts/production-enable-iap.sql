-- =====================================================================
-- URETIM: gercek parayla satin almayi BIR KEZ acar (production-db-migrate.sh cagirir)
-- =====================================================================
-- Acar: iap, elmas paketleri, baslangic paketi, premium sezon yolu ve bu
-- bes urunun katalog durumu (draft -> active).
--
-- ACMAZ: reklamlar. AdMob sunucu dogrulamasi (SSV) acildiktan sonra ayri
-- adimla acilir.
--
-- Platform: satis yalniz sunucuda dogrulayicisi olan platformda gorunur
-- (purchase_routes.dart). Google Play hesabi baglanana kadar Android'de
-- katalog kendiliginden kapali kalir.
--
-- Tek seferliktir: monetization_admin_audit'te 'production-iap-enable-v1'
-- kaydi varsa hicbir sey degistirmez; yonetici sonradan kapatirsa veya bir
-- urunu durdurursa yeniden acilmaz.
-- =====================================================================
BEGIN;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_environment WHERE stage = 'production') THEN
    RAISE EXCEPTION 'URETIM: veritabani production damgali degil';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtext('production:iap:enable:v1'));
  IF EXISTS (SELECT 1 FROM monetization_admin_audit WHERE actor = 'production-iap-enable-v1') THEN
    RAISE NOTICE 'URETIM: satin alma daha once acildi; ayarlar korunuyor';
    RETURN;
  END IF;
  -- Yalniz taslaktaki urunler acilir; durdurulmus/emekli urune dokunulmaz
  UPDATE product_catalog SET status = 'active', updated_at = now()
  WHERE id IN ('gems_starter_100', 'gems_popular_300', 'gems_large_700', 'starter_pack_1', 'season_pass_premium')
    AND status = 'draft';
  PERFORM set_monetization_config(
    '{"iap_enabled":true,"gem_packs_enabled":true,"starter_pack_enabled":true,
      "premium_season_pass_enabled":true,"purchase_server_verification_required":true}'::jsonb,
    'production-iap-enable-v1', 'Uretim: gercek parayla satin alma acik; reklam kapali');
  RAISE NOTICE 'URETIM: satin alma acildi; reklam kapali';
END $$;
COMMIT;
