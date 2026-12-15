-- =====================================================================
-- 085 - SANDIK OLASILIKLARI EKSIKSIZ
-- =====================================================================
-- 084 ile satin alinan elmas sandik acmada harcanabildigi icin
-- (dolayli gercek para -> rastgele odul), oyuncuya sandiktan cikabilecek
-- HER seyin olasiligi gosterilmeli (Google Play ve App Store kurali).
-- 031'deki chest_odds_public kart/altin/joker tablolarini veriyordu;
-- su ikisi eksikti:
--   * extras: 038'deki ek item ihtimalleri (binde), yalniz o surumde
--     tanimliysa ve 'item_sources_v2' aciksa (acilista uygulanan kosul)
--   * extras_book_tiers: ustalik kitabinin nadirlik agirliklari (yuzde)
--   * gems: 056'daki sandik elmasi araligi [en az, en cok] (esit olasilik)
-- Oranlar DEGISMEZ; yalniz gosterim tamamlanir.
-- =====================================================================

create or replace function chest_odds_public(p_version int default null)
returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'version', v.version, 'active_from', v.active_from,
    'types', v.payload -> 'types', 'type_odds', v.payload -> 'type_odds',
    'slot_odds', v.payload -> 'slot_odds', 'pity', v.payload -> 'pity',
    'weight_total', 1000,
    'extras', case when economy_flag('item_sources_v2')
                   then coalesce(v.payload -> 'extras', '{}'::jsonb) else '{}'::jsonb end,
    'extras_book_tiers', case when economy_flag('item_sources_v2')
                   then coalesce(v.payload -> 'extras_book_tiers', '{}'::jsonb) else '{}'::jsonb end,
    'gems', coalesce(_gem_rules() -> 'chest', '{}'::jsonb))
  from economy_config_versions v
  where v.kind = 'chest_rules'
    and v.version = coalesce(p_version, economy_config_version('chest_rules'))
$$;
