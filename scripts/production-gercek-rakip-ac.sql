-- =====================================================================
-- GÜNÜN MAÇI'NDA GERÇEK RAKİP ARAMASINI AÇAR (yalnız daily_match_pvp_v1)
-- =====================================================================
-- Ne yapar? Günün Maçı önce 20 saniye gerçek rakip arar, bulamazsa bot gelir.
--   Günün Maçı'nın kendisi kapalıysa etkisi görünmez.
-- Öteki anahtarlara, ödüllere ve oyuncu verisine dokunmaz.
-- Tekrar çalıştırılabilir. Elle çalıştırılır.
-- =====================================================================
BEGIN;
DO $$
DECLARE
  son record;
BEGIN
  SELECT version, payload INTO son FROM economy_config_versions
  WHERE kind = 'feature_flags' ORDER BY version DESC LIMIT 1 FOR UPDATE;
  IF son.version IS NULL THEN RAISE EXCEPTION 'feature_flags bulunamadi'; END IF;
  IF coalesce(son.payload ->> 'daily_match_pvp_v1', 'false') = 'true' THEN
    RAISE NOTICE 'daily_match_pvp_v1 zaten true; degisiklik yok';
    RETURN;
  END IF;
  INSERT INTO economy_config_versions(kind, version, payload, note)
  VALUES ('feature_flags', son.version + 1, son.payload || '{"daily_match_pvp_v1": true}'::jsonb, 'gercek-rakip-ac');
  RAISE NOTICE 'daily_match_pvp_v1 = true (ayar surumu %)', son.version + 1;
END $$;
COMMIT;

-- Denetim: gercek_rakip true olmalı
SELECT economy_config('feature_flags') -> 'daily_match_v1' AS gunun_maci,
       economy_config('feature_flags') -> 'daily_match_pvp_v1' AS gercek_rakip;
