-- 115: hak ediş ile ödeme ayrıdır; ödeme hatası galibiyeti silmez, tek hak tek kez ödenir (GERİ ALINIR)
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin
  if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if;
end $$;
insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', 990, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true, "duel_v4": true,
  "card_level_power": true, "daily_match_v1": true, "match_series_v1": true}'::jsonb, 'test 115';
-- Ödeme arızası: pg_temp anahtarı açıkken etkinlik ödemesi hata verir
create function pg_temp.ariza() returns trigger language plpgsql as $$
begin
  if current_setting('test.ariza', true) = 'acik' and new.source_type in ('daily_match', 'match_series') then raise exception 'defter arızası'; end if;
  return new;
end $$;
create trigger t_ariza before insert on economy_ledger for each row execute function pg_temp.ariza();

do $$
declare
  a uuid := (select id from users where username = 'dbtest_1'); b uuid := (select id from users where username = 'dbtest_2');
  g timestamptz := '2027-01-04 10:00+03'; d date := '2027-01-04'; s jsonb; m uuid; bot uuid; c0 int; i int;
begin
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());
  select coins into c0 from users where id = a;

  -- ---- Günün Maçı ----
  perform pg_temp.ok('hak yokken open', daily_match_state(a, g) ->> 'reward_status' = 'open');
  perform set_config('test.ariza', 'acik', true);
  m := (daily_match_start(a, g) ->> 'match_id')::uuid;
  select case when player1_id = a then player2_id else player1_id end into bot from matches where id = m;
  perform surrender_match(bot, m);
  s := daily_match_state(a, g);
  perform pg_temp.ok('ödeme hatasında galibiyet kalır, ödül işleniyor', (s ->> 'won_today')::boolean and s ->> 'reward_status' = 'pending');
  perform pg_temp.ok('altın eklenmedi', (select coins from users where id = a) = c0);
  perform pg_temp.ok('maç bitti, hata kayıtlı', (select status from matches where id = m) = 'finished'
    and exists (select 1 from economy_errors where source_id = m::text and error like '%defter%'));
  perform pg_temp.ok('raporda görünür', (select count(*) = 1 and bool_and(problem = 'unpaid' and match_id = m) from event_payout_problems() where user_id = a));
  begin
    perform event_payout_retry('daily_match', d, a);
    raise exception 'TEST BASARISIZ: arıza sürerken ödendi';
  exception when others then if sqlerrm not like 'defter%' then raise; end if;
  end;
  perform set_config('test.ariza', '', true);
  perform pg_temp.ok('yeniden işleme öder', event_payout_retry('daily_match', d, a) = 'paid');
  perform pg_temp.ok('ikinci çağrı ödemez', event_payout_retry('daily_match', d, a) = 'paid' and (select coins from users where id = a) = c0 + 50);
  s := daily_match_state(a, g);
  perform pg_temp.ok('durum, maç satırı ve defter uzlaşır', s ->> 'reward_status' = 'paid' and (select coins from daily_match_plays where match_id = m) = 50
    and (select count(*) from economy_ledger where user_id = a and source_type = 'daily_match') = 1);
  m := (daily_match_start(a, g) ->> 'match_id')::uuid;
  select case when player1_id = a then player2_id else player1_id end into bot from matches where id = m;
  perform surrender_match(bot, m);
  perform pg_temp.ok('ikinci galibiyet ödemez', (select coins from users where id = a) = c0 + 50);
  perform pg_temp.ok('hakkı olmayana ödenmez', event_payout_retry('daily_match', d + 1, a) = 'open' and event_payout_retry('daily_match', d, b) = 'open');

  -- ---- Maç Serisi: onuncu maçta ödeme arızası ----
  for i in 1..10 loop
    if i = 10 then perform set_config('test.ariza', 'acik', true); end if;
    perform pg_temp.ok('seri sürerken open', match_series_state(a, g) ->> 'reward_status' = 'open');
    m := (match_series_start(a, g) ->> 'match_id')::uuid;
    -- 118: onunu da bırakan ödül alamaz; ilk maçı rakip bırakır
    select case when player1_id = a then player2_id else player1_id end into bot from matches where id = m;
    perform surrender_match(case when i = 1 then bot else a end, m);
  end loop;
  s := match_series_state(a, g);
  perform pg_temp.ok('on maç bitti, ödül işleniyor', s ->> 'reward_status' = 'pending' and (select points from match_series_plays where match_id = m) = 0
    and (select coins from users where id = a) = c0 + 50);
  perform set_config('test.ariza', '', true);
  perform pg_temp.ok('seri ödülü bir kez', event_payout_retry('match_series', d, a) = 'paid' and event_payout_retry('match_series', d, a) = 'paid');
  perform pg_temp.ok('bakiye', (select coins from users where id = a) = c0 + 150);
  perform pg_temp.ok('sorun kalmadı', not exists (select 1 from event_payout_problems() where user_id = a));

  -- ---- 115 öncesinden kalan bozuk kayıtlar raporda ayrı görünür; rapor yazmaz ----
  update daily_match_plays set won = null where match_id = (select match_id from daily_match_plays where user_id = a and coins = 50);
  update match_series_plays set coins = 0 where match_id = m;
  perform pg_temp.ok('eski hata türleri', (select array_agg(problem order by problem) from event_payout_problems() where user_id = a) = array['coins_mismatch', 'win_not_saved']);
  perform pg_temp.ok('ödenmiş hak yeniden ödenmez', event_payout_retry('match_series', d, a) = 'paid' and (select coins from users where id = a) = c0 + 150);
end $$;
rollback;
