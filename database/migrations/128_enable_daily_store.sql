-- =====================================================================
-- 128: GÜNLÜK SANDIK VE GÜNÜN TEKLİFİ AÇILIR
-- =====================================================================
-- 044 ikisini de kapalı kurdu; üretimi açan betikler (production-enable-game,
-- 110) bunları listesine almadığı için mağazada hiç görünmediler.
-- İstek: proje sahibi (28.12.2026).
--
--  * daily_loop: günlük ücretsiz sandık ve günün ilk dereceli galibiyetine
--    çift sezon XP'si (aynı anahtar).
--  * daily_shop: günün teklifi (bir paket %25 indirimli, günde 1, altınla).
--
-- BİR KEZ açar (110 ile aynı yöntem): '128-daily-store' notu kalır; sonradan
-- kapatılırsa bu göç yeniden açmaz. Oranlar, fiyatlar ve oyuncu verisi değişmez.
-- =====================================================================
do $$
declare
  son record;
begin
  if exists (select 1 from economy_config_versions
             where kind = 'feature_flags' and note = '128-daily-store') then
    return;
  end if;
  select version, payload into son from economy_config_versions
  where kind = 'feature_flags' order by version desc limit 1;
  if son.version is null then
    return; -- bayrak tablosu hiç kurulmamış
  end if;
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', son.version + 1,
          son.payload || '{"daily_loop": true, "daily_shop": true}'::jsonb, '128-daily-store');
end $$;
