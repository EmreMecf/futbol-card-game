-- 082: web kozmetik magazayi gorur; reklam ve gercek para webde kapali kalir.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
BEGIN
  perform set_monetization_config(jsonb_build_object(
    'monetization_enabled', true, 'cosmetic_shop_enabled', true, 'iap_enabled', true,
    'rewarded_ads_enabled', true, 'daily_reward_ads_enabled', true,
    'platforms', jsonb_build_array('android', 'ios'), 'rollout_percent', 100),
    'dbtest', '082 web testi');

  IF monetization_gate(a, 'cosmetic_shop_enabled', 'web', '1.0.0') IS NOT NULL THEN
    RAISE EXCEPTION '082: web kozmetik magazayi gormeli';
  END IF;
  IF monetization_gate(a, 'cosmetic_shop_enabled', 'WEB', '1.0.0') IS NOT NULL THEN
    RAISE EXCEPTION '082: platform buyuk/kucuk harf duyarsiz olmali';
  END IF;
  IF coalesce(monetization_gate(a, 'iap_enabled', 'web', '1.0.0'), '') <> 'platform_not_supported' THEN
    RAISE EXCEPTION '082: webde gercek para kapali kalmali';
  END IF;
  IF coalesce(monetization_gate(a, 'rewarded_ads_enabled', 'web', '1.0.0'), '') <> 'platform_not_supported' THEN
    RAISE EXCEPTION '082: webde odullu reklam kapali kalmali';
  END IF;
  IF ad_eligibility(a, 'daily_reward', 'web', '1.0.0') ->> 'reason' <> 'platform_not_supported' THEN
    RAISE EXCEPTION '082: webde reklam uygunlugu kapali kalmali';
  END IF;
  IF (monetization_client_config(a, 'web', '1.0.0') ->> 'iap')::boolean
     OR (monetization_client_config(a, 'web', '1.0.0') ->> 'rewarded_ads')::boolean THEN
    RAISE EXCEPTION '082: webde istemci ayari reklam/IAP kapali gostermeli';
  END IF;
  IF monetization_gate(a, 'cosmetic_shop_enabled', 'other', '1.0.0') IS DISTINCT FROM 'platform_not_supported' THEN
    RAISE EXCEPTION '082: bilinmeyen platform kapali kalmali';
  END IF;
  IF monetization_gate(a, 'cosmetic_shop_enabled', 'android', '1.0.0') IS NOT NULL THEN
    RAISE EXCEPTION '082: android etkilenmemeli';
  END IF;

  -- Mobil platformlar kapatilinca web de kapanir
  perform set_monetization_config(jsonb_build_object('platforms', '[]'::jsonb), 'dbtest', '082 kapat');
  IF monetization_gate(a, 'cosmetic_shop_enabled', 'web', '1.0.0') IS DISTINCT FROM 'platform_not_supported' THEN
    RAISE EXCEPTION '082: platform listesi bosken web de kapali olmali';
  END IF;
  -- Web listeye acikca eklenirse eski davranis (her ozellik liste ile)
  perform set_monetization_config(jsonb_build_object('platforms', jsonb_build_array('web')), 'dbtest', '082 web acik');
  IF monetization_gate(a, 'cosmetic_shop_enabled', 'web', '1.0.0') IS NOT NULL THEN
    RAISE EXCEPTION '082: web listedeyse acik olmali';
  END IF;
END $test$;
ROLLBACK;
