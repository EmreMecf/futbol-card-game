-- =====================================================================
-- V2 ÖZELLİKLERİNİ KAPATIR (geri alma, 1. adım)
-- =====================================================================
-- Ne zaman? V2 özelliklerinden biri canlıda sorun çıkarırsa.
-- Ne yapar? Bütün V2 anahtarlarını `false` olan yeni bir ayar sürümü yazar.
--   Oyuncu verisine, bakiyeye, karta ve öteki ayarlara dokunmaz.
--   Zaten hepsi kapalıysa hiçbir şey yazmaz; tekrar çalıştırılabilir.
-- Geri dönüş: production-v2-geri-yukle.sql, buradan önceki değerleri aynen
--   geri koyar (kapalı olan kapalı, açık olan açık).
-- Yalnız gerçek rakip araması sorunluysa bunu ÇALIŞTIRMA:
--   production-gercek-rakip-kapat.sql yeter, Günün Maçı botla sürer.
-- Ne zaman etkili olur? Sunucu hemen kapatır; açık uygulama yeni düzeni
--   bir sonraki açılışta bırakır.
-- Elle çalıştırılır; sunucu açılışında KENDİLİĞİNDEN çalışmaz.
-- =====================================================================
BEGIN;
DO $$
DECLARE
  son record;
  kapali jsonb;
BEGIN
  SELECT version, payload INTO son FROM economy_config_versions
  WHERE kind = 'feature_flags' ORDER BY version DESC LIMIT 1 FOR UPDATE;
  IF son.version IS NULL THEN RAISE EXCEPTION 'feature_flags bulunamadi'; END IF;

  SELECT son.payload || jsonb_object_agg(k, false) INTO kapali
  FROM unnest(ARRAY['academy_v2', 'turning_point_v1', 'captain_daily_v1', 'early_training_v1',
    'weekend_cup_v1', 'albums_v1', 'friend_rematch_v1', 'animated_cards_v1', 'clubs_v1',
    'tactic_tournament_v1', 'arena_hub_v1', 'daily_match_v1', 'match_series_v1', 'bots_v1',
    'daily_match_pvp_v1']) k
  WHERE coalesce(son.payload ->> k, 'false') <> 'false';

  IF kapali IS NULL THEN
    RAISE NOTICE 'V2 anahtarlari zaten kapali; degisiklik yok';
    RETURN;
  END IF;
  INSERT INTO economy_config_versions(kind, version, payload, note)
  VALUES ('feature_flags', son.version + 1, kapali, 'v2-kapat');
  RAISE NOTICE 'V2 anahtarlari kapatildi (ayar surumu %)', son.version + 1;
END $$;
COMMIT;

-- Denetim: hepsi false olmalı
SELECT k AS anahtar, coalesce(economy_config('feature_flags') ->> k, 'false') AS deger
FROM unnest(ARRAY['academy_v2', 'turning_point_v1', 'captain_daily_v1', 'early_training_v1', 'weekend_cup_v1',
  'albums_v1', 'friend_rematch_v1', 'animated_cards_v1', 'clubs_v1', 'tactic_tournament_v1', 'arena_hub_v1',
  'daily_match_v1', 'match_series_v1', 'bots_v1', 'daily_match_pvp_v1']) k ORDER BY 1;
