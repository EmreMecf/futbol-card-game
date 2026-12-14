-- =====================================================================
-- URETIM: odullu reklamlari BIR KEZ acar (production-db-migrate.sh cagirir)
-- =====================================================================
-- Orta duzey: yalniz oyuncunun kendi istegiyle izledigi odullu reklam.
--   gunluk odul 2/gun, sandik hizlandirma 1/gun, mac sonu 1/gun; toplam 4/gun.
-- ACMAZ: gecis (interstitial), banner, yerel (native) reklam; yeni hesabin
-- ilk 24 saatinde reklam (first_session); dereceli mac reklami.
--
-- Odul YALNIZ AdMob sunucu dogrulamasindan (SSV) gecen geri cagriyla verilir
-- (ad_server_verification_required). AdMob'da reklam birimlerinde SSV adresi
-- https://api.futbolcardarena.com/api/ads/ssv tanimli olmalidir.
--
-- Tek seferliktir: monetization_admin_audit'te 'production-ads-enable-v1'
-- kaydi varsa hicbir sey degistirmez; yonetici sonradan kapatirsa yeniden
-- acilmaz.
-- =====================================================================
BEGIN;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_environment WHERE stage = 'production') THEN
    RAISE EXCEPTION 'URETIM: veritabani production damgali degil';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtext('production:ads:enable:v1'));
  IF EXISTS (SELECT 1 FROM monetization_admin_audit WHERE actor = 'production-ads-enable-v1') THEN
    RAISE NOTICE 'URETIM: reklamlar daha once acildi; ayarlar korunuyor';
    RETURN;
  END IF;
  PERFORM set_monetization_config(
    '{"rewarded_ads_enabled":true,"daily_reward_ads_enabled":true,
      "chest_speedup_ads_enabled":true,"post_match_ads_enabled":true,
      "daily_rewarded_ad_limit":4,"ad_server_verification_required":true}'::jsonb,
    'production-ads-enable-v1', 'Uretim: odullu reklam acik (orta duzey, gunde en fazla 4)');
  RAISE NOTICE 'URETIM: odullu reklamlar acildi';
END $$;
COMMIT;
