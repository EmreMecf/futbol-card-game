-- =====================================================================
-- V2 ÖZELLİKLERİNİ AÇAR
-- =====================================================================
-- Ne zaman? V2 sunucusu canlıya alındıktan SONRA, Apple incelemesine
--   göndermeden ÖNCE (sıra: docs/V2_YAYIN_ADIMLARI.md). Elle çalıştırılır;
--   kendiliğinden çalışmaz.
-- Kapatmak için: production-v2-kapat.sql
-- Kapatmadan önceki ayarlara dönmek için: production-v2-geri-yukle.sql
--   (Bu betik ise listedekilerin HEPSİNİ açar.)
--
-- bots_v1: rakip bulunamayınca bot gelir (docs/BOT_RAKIP.md).
-- daily_match_pvp_v1: Günün Maçı'nda önce gerçek rakip aranır; tek başına
--   açıp kapatmak için production-gercek-rakip-ac.sql / -kapat.sql.
--
-- Bilerek KAPALI bırakılanlar (bu betik onlara dokunmaz):
--   captain_daily_v1, tactic_tournament_v1: yerlerine Günün Maçı ve Maç Serisi geldi
--   animated_cards_v1: gerçek telefonda hız ölçümü ve fiyat onayı bekliyor
--   early_training_v1: deney; ayrıca karar verilecek
-- Tekrar çalıştırılabilir: hepsi zaten açıksa hiçbir şey yazmaz.
-- =====================================================================
BEGIN;
DO $$
DECLARE
  son record;
  acik jsonb;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM schema_migrations WHERE filename = '108_match_rivals.sql') THEN
    RAISE EXCEPTION 'V2 sunucusu henuz canlida degil (108 gocu yok); once sunucu yayimlanmali';
  END IF;
  SELECT version, payload INTO son FROM economy_config_versions
  WHERE kind = 'feature_flags' ORDER BY version DESC LIMIT 1 FOR UPDATE;
  IF son.version IS NULL THEN RAISE EXCEPTION 'feature_flags bulunamadi'; END IF;

  SELECT son.payload || jsonb_object_agg(k, true) INTO acik
  FROM unnest(ARRAY['academy_v2', 'turning_point_v1', 'weekend_cup_v1', 'albums_v1',
    'friend_rematch_v1', 'clubs_v1', 'arena_hub_v1', 'daily_match_v1', 'match_series_v1', 'bots_v1',
    'daily_match_pvp_v1']) k
  WHERE coalesce(son.payload ->> k, 'false') <> 'true';

  IF acik IS NULL THEN
    RAISE NOTICE 'V2 anahtarlari zaten acik; degisiklik yok';
    RETURN;
  END IF;
  INSERT INTO economy_config_versions(kind, version, payload, note)
  VALUES ('feature_flags', son.version + 1, acik, 'v2-ac');
  RAISE NOTICE 'V2 anahtarlari acildi (ayar surumu %)', son.version + 1;
END $$;
COMMIT;

-- Denetim: hepsi true olmalı
SELECT k AS anahtar, coalesce(economy_config('feature_flags') ->> k, 'false') AS deger
FROM unnest(ARRAY['academy_v2', 'turning_point_v1', 'weekend_cup_v1', 'albums_v1', 'friend_rematch_v1',
  'clubs_v1', 'arena_hub_v1', 'daily_match_v1', 'match_series_v1', 'bots_v1', 'daily_match_pvp_v1']) k ORDER BY 1;
