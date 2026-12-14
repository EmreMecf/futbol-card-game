-- =====================================================================
-- URETIM: oyun ozelliklerini BIR KEZ acar (production-db-migrate.sh cagirir)
-- =====================================================================
-- Staging'de acilis betikleriyle acilan OYUN ozellikleri uretimde
-- varsayilan olarak kapaliydi; sezon yolu, yeni ekonomi, dereceli oduller,
-- eszamanli duello (V4) ve kart seviye gucu gorunmuyordu.
--
-- Acar:
--   * feature_flags: economy_v2_enabled (sezon yolu ve ekonomi),
--     ranked_rewards_v2, duel_v4, card_level_power, tutorial_v1 (Kaptan
--     Akademisi ogreticisi; staging'de 076 ile acilmisti)
--   * eslestirme: adaptive (az oyuncuda da rakip bulunur)
--   * emojiler
--
-- ACMAZ: para ve reklam (iap, elmas paketi, premium sezon yolu, reklamlar,
-- kozmetik magaza ayari, tek cuzdan). Bunlar yonetim panelinden ve ayri
-- onayla acilir.
--
-- Tek seferliktir: bir kez calistiktan sonra 'production-game-enable-v1'
-- notu kalir ve sonraki acilislarda hicbir sey degistirmez. Yonetici bir
-- ozelligi sonradan kapatirsa yeniden acilmaz.
-- =====================================================================
BEGIN;
DO $$
DECLARE
  latest record;
  desired jsonb;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM app_environment WHERE stage = 'production') THEN
    RAISE EXCEPTION 'URETIM: veritabani production damgali degil';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtext('production:game:enable:v1'));
  IF EXISTS (SELECT 1 FROM economy_config_versions
             WHERE kind = 'feature_flags' AND note = 'production-game-enable-v1') THEN
    RAISE NOTICE 'URETIM: oyun ozellikleri daha once acildi; ayarlar korunuyor';
    RETURN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM game_rule_versions WHERE version = 5) THEN
    RAISE EXCEPTION 'URETIM: kural surumu 5 yok';
  END IF;

  SELECT version, payload INTO latest
  FROM economy_config_versions
  WHERE kind = 'feature_flags' AND active_from <= now()
  ORDER BY version DESC LIMIT 1 FOR SHARE;
  IF latest.version IS NULL THEN
    RAISE EXCEPTION 'URETIM: feature_flags kurulmamis';
  END IF;

  desired := latest.payload || '{
    "economy_v2_enabled": true,
    "ranked_rewards_v2": true,
    "duel_v4": true,
    "card_level_power": true,
    "tutorial_v1": true
  }'::jsonb;
  INSERT INTO economy_config_versions(kind, version, payload, note)
  VALUES ('feature_flags', latest.version + 1, desired, 'production-game-enable-v1');

  UPDATE matchmaking_settings SET mode = 'adaptive' WHERE id = 1 AND mode <> 'adaptive';
  UPDATE emote_settings SET enabled = true, updated_at = now() WHERE NOT enabled;

  RAISE NOTICE 'URETIM: sezon yolu, ekonomi V2, dereceli oduller, duello V4, seviye gucu, Kaptan Akademisi, adaptif eslestirme ve emojiler acildi';
END $$;
COMMIT;

DO $$
BEGIN
  IF current_rules_version() <> 5 THEN
    RAISE EXCEPTION 'URETIM: current_rules_version=5 bekleniyordu, %', current_rules_version();
  END IF;
END $$;
