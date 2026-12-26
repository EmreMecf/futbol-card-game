-- =====================================================================
-- 126: Geri dönme (D1 / D3 / D7 / D30) ölçümü ilk oturum hunisiyle aynı kuralı kullanır
-- =====================================================================
-- Panelde iki ayrı D1 vardı: huni (117) Türkiye gününü kullanıp test
-- hesaplarını ve silinen hesapları saymıyordu; "geri dönme" (067) günü
-- UTC'ye göre bölüyor, test hesaplarını oyuncu sayıyordu. Gece 00.00-03.00
-- arasındaki maç önceki güne yazılıyordu. D3 hiç ölçülmüyordu.
--
-- Yalnız yönetim panelinin OKUMA ölçümü değişir; oyuncu verisine, ödüle ve
-- deney kararına (_active_days) dokunulmaz. Tekrar çalıştırılabilir.
-- "Dönmek" = o gün maç başlatmak; uygulamayı açıp maç yapmayan sayılmaz.
-- =====================================================================

create or replace function _retention(p_from date, p_day int) returns jsonb
language sql stable as $$
  with kohort as (
    select u.id, _tr_day(u.created_at) as d from users u
    where not u.is_bot and u.deleted_at is null
      and _tr_day(u.created_at) >= p_from and _tr_day(u.created_at) + p_day < _tr_day(now())
      and not exists (select 1 from metric_exclusions x where x.user_id = u.id)
  ), aktif as (
    select distinct o.uid, _tr_day(m.created_at) as d
    from matches m cross join lateral (values (m.player1_id), (m.player2_id)) o(uid)
    where m.created_at >= p_from::timestamp at time zone 'Europe/Istanbul'
  ), donen as (
    select count(*) as n from kohort k
    where exists (select 1 from aktif a where a.uid = k.id and a.d = k.d + p_day)
  )
  select jsonb_build_object('day', p_day, 'cohort', (select count(*) from kohort), 'returned', (select n from donen),
    'rate', case when (select count(*) from kohort) > 0
                 then round((select n from donen)::numeric / (select count(*) from kohort), 4) end);
$$;

-- admin_analytics'in geri kalanı aynıdır; yalnız D3 araya eklenir
do $$
declare v text := pg_get_functiondef('admin_analytics'::regproc);
begin
  if position('_retention(v_bas, 3)' in v) > 0 then return; end if;
  if position('_retention(v_bas, 1), ' in v) = 0 then
    raise exception 'admin_analytics beklenen biçimde değil';
  end if;
  execute replace(v, '_retention(v_bas, 1), ', '_retention(v_bas, 1), _retention(v_bas, 3), ');
end $$;
