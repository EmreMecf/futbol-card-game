-- =====================================================================
-- V2 ÖZELLİKLERİNİ KAPATMADAN ÖNCEKİ DURUMA DÖNDÜRÜR
-- =====================================================================
-- Ne zaman? production-v2-kapat.sql çalıştırıldıktan ve sorun giderildikten
--   sonra. production-v2-ac.sql'den farkı: hepsini açmaz; kapatmadan hemen
--   önce hangisi açık, hangisi kapalıysa aynen onu geri koyar.
-- Ne yapar? Yalnız V2 anahtarlarını yazar. Kapatmadan sonra değişen öteki
--   ayarlar korunur. Oyuncu verisine dokunmaz.
-- Ne zaman DURUR (hiçbir şey yazmaz)?
--   * Hiç kapatılmamışsa.
--   * Kapatmadan sonra bir V2 anahtarı elle değiştirilmişse: hangisinin
--     geçerli olduğuna insan karar vermeli.
-- Tekrar çalıştırılabilir. Elle çalıştırılır.
-- =====================================================================
BEGIN;
DO $$
DECLARE
  anahtarlar constant text[] := ARRAY['academy_v2', 'turning_point_v1', 'captain_daily_v1', 'early_training_v1',
    'weekend_cup_v1', 'albums_v1', 'friend_rematch_v1', 'animated_cards_v1', 'clubs_v1',
    'tactic_tournament_v1', 'arena_hub_v1', 'daily_match_v1', 'match_series_v1', 'bots_v1',
    'daily_match_pvp_v1'];
  son record;
  kapat_no int;
  onceki jsonb;   -- kapatmadan hemen önceki V2 değerleri (olmayan anahtar kapalı demektir)
  simdiki jsonb;
BEGIN
  SELECT version, payload INTO son FROM economy_config_versions
  WHERE kind = 'feature_flags' ORDER BY version DESC LIMIT 1 FOR UPDATE;
  SELECT max(version) INTO kapat_no FROM economy_config_versions
  WHERE kind = 'feature_flags' AND note = 'v2-kapat';
  IF kapat_no IS NULL THEN
    RAISE NOTICE 'V2 hic kapatilmamis; geri yuklenecek bir sey yok';
    RETURN;
  END IF;

  SELECT jsonb_object_agg(k, coalesce(v.payload ->> k, 'false') = 'true') INTO onceki
  FROM (SELECT payload FROM economy_config_versions
        WHERE kind = 'feature_flags' AND version < kapat_no ORDER BY version DESC LIMIT 1) v,
       unnest(anahtarlar) k;
  SELECT jsonb_object_agg(k, coalesce(son.payload ->> k, 'false') = 'true') INTO simdiki
  FROM unnest(anahtarlar) k;

  IF simdiki = onceki THEN
    RAISE NOTICE 'V2 anahtarlari zaten kapatmadan onceki durumda; degisiklik yok';
    RETURN;
  END IF;
  IF EXISTS (SELECT 1 FROM jsonb_each(simdiki) WHERE value = 'true') THEN
    RAISE EXCEPTION 'Kapatmadan sonra bir V2 anahtari acilmis; geri yukleme durdu, hicbir sey yazilmadi';
  END IF;

  INSERT INTO economy_config_versions(kind, version, payload, note)
  VALUES ('feature_flags', son.version + 1, son.payload || onceki, 'v2-geri-yukle');
  RAISE NOTICE 'V2 anahtarlari kapatmadan onceki duruma dondu (ayar surumu %)', son.version + 1;
END $$;
COMMIT;

-- Denetim: kapatmadan önce açık olanlar true olmalı
SELECT k AS anahtar, coalesce(economy_config('feature_flags') ->> k, 'false') AS deger
FROM unnest(ARRAY['academy_v2', 'turning_point_v1', 'captain_daily_v1', 'early_training_v1', 'weekend_cup_v1',
  'albums_v1', 'friend_rematch_v1', 'animated_cards_v1', 'clubs_v1', 'tactic_tournament_v1', 'arena_hub_v1',
  'daily_match_v1', 'match_series_v1', 'bots_v1', 'daily_match_pvp_v1']) k ORDER BY 1;
