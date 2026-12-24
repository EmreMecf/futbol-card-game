-- =====================================================================
-- 109: RAKİP BULUNAMAYINCA GELEN BOTLAR AÇILIR (bots_v1)
-- =====================================================================
-- Onay: proje sahibi (24.12.2026).
-- BİR KEZ açar (087 ile aynı yöntem): '109-bots-enable' notu kalır.
-- Sonradan production-v2-kapat.sql ile kapatılırsa bu göç yeniden açmaz.
-- Öteki V2 anahtarlarına dokunmaz. Davranış: docs/BOT_RAKIP.md
-- =====================================================================
do $$
declare
  son record;
begin
  if exists (select 1 from economy_config_versions
             where kind = 'feature_flags' and note = '109-bots-enable') then
    return;
  end if;
  select version, payload into son from economy_config_versions
  where kind = 'feature_flags' order by version desc limit 1;
  if son.version is null then
    return; -- bayrak tablosu hiç kurulmamış
  end if;
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', son.version + 1, son.payload || '{"bots_v1": true}'::jsonb, '109-bots-enable');
end $$;
