-- 085: olasilik tablosu sandiktan cikabilecek her seyi gosterir
BEGIN;
DO $test$
DECLARE
  r jsonb := chest_odds_public(null);
  v jsonb := (select payload from economy_config_versions
              where kind = 'chest_rules' and version = economy_config_version('chest_rules'));
BEGIN
  IF r -> 'gems' <> _gem_rules() -> 'chest' THEN RAISE EXCEPTION '085: elmas araligi eksik: %', r -> 'gems'; END IF;
  IF economy_flag('item_sources_v2') AND v ? 'extras' THEN
    IF r -> 'extras' <> v -> 'extras' OR r -> 'extras_book_tiers' <> v -> 'extras_book_tiers' THEN
      RAISE EXCEPTION '085: ek item ihtimalleri eksik: %', r;
    END IF;
  ELSIF r -> 'extras' <> '{}'::jsonb THEN
    RAISE EXCEPTION '085: kapaliyken ek item gosterilmemeli';
  END IF;
  -- Eski kolonlar aynen duruyor
  IF NOT (r ? 'type_odds' AND r ? 'slot_odds' AND r ? 'pity' AND r ? 'types') THEN
    RAISE EXCEPTION '085: eski alanlar kayboldu';
  END IF;
END
$test$;
ROLLBACK;
