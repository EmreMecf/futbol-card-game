-- STAGING ONLY: kapali test icin emoji, kozmetik magazasi ve odullu TEST
-- reklamini acar. Elle, bir kez calistirilir; sunucu bunu kendisi calistirmaz.
--
--   psql "<staging baglantisi>" -v ON_ERROR_STOP=1 -v kullanicilar=ad1,ad2 -f scripts/staging-enable-beta.sql
--
-- ACMAZ: gercek tahsilat (iap, elmas paketi, baslangic paketi, premium sezon
-- yolu), gecis/banner reklami, test satin alma saglayicisi. Oyuncu bakiyesi
-- DEGISTIRMEZ. Magaza acik testinde lisans testcisi olmayan herkes GERCEK
-- para oder; bu yuzden satin alma kapali kalir.
\if :{?kullanicilar}
\else
  DO $$ BEGIN RAISE EXCEPTION '-v kullanicilar=ad1,ad2 gerekli (test hesaplarinin kullanici adlari)'; END $$;
\endif

BEGIN;
SELECT set_config('beta.kullanicilar', :'kullanicilar', true) IS NOT NULL AS hazir \gset
DO $$
DECLARE
  adlar text[] := string_to_array(replace(current_setting('beta.kullanicilar'), ' ', ''), ',');
  liste jsonb;
  bulunan int;
BEGIN
  IF current_database() <> 'futbol_card_staging' THEN
    RAISE EXCEPTION 'STAGING ONLY: refused for %', current_database();
  END IF;
  IF EXISTS (SELECT 1 FROM app_environment WHERE stage = 'production') THEN
    RAISE EXCEPTION 'STAGING ONLY: database is stamped production';
  END IF;
  SELECT coalesce(jsonb_agg(id::text ORDER BY username), '[]'::jsonb), count(*)
    INTO liste, bulunan FROM users WHERE username = ANY (adlar);
  IF bulunan = 0 OR bulunan <> cardinality(adlar) THEN
    RAISE EXCEPTION 'Bazi test kullanicilari bulunamadi (% / %); once uygulamadan kayit ol', bulunan, cardinality(adlar);
  END IF;

  PERFORM set_monetization_config(jsonb_build_object(
      'monetization_enabled', true,
      'cosmetic_shop_enabled', true,
      'rewarded_ads_enabled', true,
      'daily_reward_ads_enabled', true,
      'chest_speedup_ads_enabled', true,
      'post_match_ads_enabled', true,
      'iap_enabled', false,
      'gem_packs_enabled', false,
      'starter_pack_enabled', false,
      'premium_season_pass_enabled', false,
      'interstitial_ads_enabled', false,
      'banner_ads_enabled', false,
      'native_ads_enabled', false,
      'rollout_percent', 0,
      'whitelist', liste),
    'staging-enable-beta', 'Kapali test: yalniz beyaz listedeki test hesaplari');

  UPDATE emote_settings SET enabled = true, updated_at = now() WHERE NOT enabled;
  RAISE NOTICE 'STAGING BETA: % test hesabi; emoji acik, satin alma kapali', bulunan;
END $$;
COMMIT;
