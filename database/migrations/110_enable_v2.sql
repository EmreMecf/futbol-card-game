-- =====================================================================
-- 110: V2 ÖZELLİKLERİ AÇILIR
-- =====================================================================
-- Onay: proje sahibi (24.12.2026, V2'nin canlıya alınması).
-- BİR KEZ açar (087 ve 109 ile aynı yöntem): '110-v2-enable' notu kalır.
-- Sonradan production-v2-kapat.sql ile kapatılırsa bu göç yeniden açmaz.
--
-- Açılanlar: yeni düzen, Günün Maçı, Maç Serisi, Bronz Kupası, kulüpler,
-- albümler, dostluk rövanşı, kısa akademi, maçın kırılma anı.
-- KAPALI kalanlar (dokunulmaz): captain_daily_v1, tactic_tournament_v1,
-- animated_cards_v1, early_training_v1. Nedenleri: docs/V2_YAYIN_ADIMLARI.md
-- =====================================================================
do $$
declare
  son record;
begin
  if exists (select 1 from economy_config_versions
             where kind = 'feature_flags' and note = '110-v2-enable') then
    return;
  end if;
  select version, payload into son from economy_config_versions
  where kind = 'feature_flags' order by version desc limit 1;
  if son.version is null then
    return; -- bayrak tablosu hiç kurulmamış
  end if;
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', son.version + 1, son.payload || '{
    "arena_hub_v1": true, "daily_match_v1": true, "match_series_v1": true,
    "weekend_cup_v1": true, "clubs_v1": true, "albums_v1": true,
    "friend_rematch_v1": true, "academy_v2": true, "turning_point_v1": true
  }'::jsonb, '110-v2-enable');
end $$;
