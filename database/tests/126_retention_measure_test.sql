-- 126: geri dönme ölçümü; Türkiye günü, test ve silinen hesap dışarıda (GERİ ALINIR)
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if; end $$;

create temp table o (ad text, id uuid default gen_random_uuid());
insert into o (ad) values ('donen'), ('donmeyen'), ('gece'), ('test_hesabi'), ('silinen'), ('rakip');
-- Hepsi 10 gün önce, Türkiye saatiyle 12.00'de kaydoldu ("rakip" çok daha eski)
insert into users (id, email, username, password_hash, created_at, deleted_at)
select id, 'r126_' || ad || '@test.local', 'r126_' || ad, 'x',
       ((_tr_day(now()) - case ad when 'rakip' then 900 else 10 end)::timestamp + interval '12 hours') at time zone 'Europe/Istanbul',
       case ad when 'silinen' then now() end
from o;
insert into metric_exclusions (user_id) select id from o where ad = 'test_hesabi';

create temp table once as select _retention(_tr_day(now()) - 10, 1) as d1, _retention(_tr_day(now()) - 10, 3) as d3;

create function pg_temp.mac(p_ad text, p_gun int, p_saat interval) returns void language sql as $$
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, created_at)
  select a.id, b.id, a.id, a.id, 'finished', ((_tr_day(now()) - 10 + p_gun)::timestamp + p_saat) at time zone 'Europe/Istanbul'
  from o a, o b where a.ad = p_ad and b.ad = 'rakip' $$;
select pg_temp.mac('donen', 1, '20 hours');
-- Türkiye'de 1. günün 01.30'u, UTC'ye göre hâlâ kayıt günüdür: dönmüş sayılmalı
select pg_temp.mac('gece', 1, '1 hour 30 minutes');
select pg_temp.mac('donmeyen', 0, '13 hours');
select pg_temp.mac('donmeyen', 3, '13 hours');
select pg_temp.mac('test_hesabi', 1, '13 hours');
select pg_temp.mac('silinen', 1, '13 hours');

do $$
declare v_d1 jsonb := _retention(_tr_day(now()) - 10, 1); v_d3 jsonb := _retention(_tr_day(now()) - 10, 3); e record;
begin
  select * into e from once;
  perform pg_temp.ok('D1: dönen ve gece oynayan sayılır, test ve silinen hesap sayılmaz',
    (v_d1 ->> 'returned')::int - (e.d1 ->> 'returned')::int = 2);
  perform pg_temp.ok('D3', (v_d3 ->> 'returned')::int - (e.d3 ->> 'returned')::int = 1);
  delete from metric_exclusions where user_id = (select id from o where ad = 'test_hesabi');
  perform pg_temp.ok('kohort: işaret kalkınca bir kişi artar',
    (_retention(_tr_day(now()) - 10, 1) ->> 'cohort')::int = (v_d1 ->> 'cohort')::int + 1);
  perform pg_temp.ok('panel D1, D3, D7, D30 gösterir',
    position('_retention(v_bas, 1), _retention(v_bas, 3), _retention(v_bas, 7), _retention(v_bas, 30)'
      in pg_get_functiondef('admin_analytics'::regproc)) > 0);
end $$;
select '126 GECTI';
rollback;
