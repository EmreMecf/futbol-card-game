-- 116: kırılma anı, 0/3/5 enerjiyle başlayan etkinlik maçlarında gerçek enerjiyle hesaplanır (GERİ ALINIR)
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin
  if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if;
end $$;
insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', 990, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true, "duel_v4": true,
  "card_level_power": true, "daily_match_v1": true, "match_series_v1": true, "turning_point_v1": true}'::jsonb, 'test 116';
-- Oyuncu ilk turda en pahalı taktiği oynar; her turun başındaki gerçek enerji saklanır
create temp table enerji (match_id uuid, tur int, e int);
create function pg_temp.oyna(v uuid, a uuid) returns void language plpgsql as $$
declare m matches%rowtype; p uuid; k uuid; t text; i int := 0; v_e int;
begin
  loop
    select * into m from matches where id = v;
    exit when m.status <> 'active' or i > 80; i := i + 1;
    if m.phase = 'position' then
      perform choose_position(m.lead_player_id, v, (select position from match_hands where match_id = v and user_id = m.lead_player_id and not is_played order by random() limit 1));
    else
      insert into enerji select v, m.round_number, energy from match_players where match_id = v and user_id = a;
      foreach p in array array[m.player1_id, m.player2_id] loop
        select user_card_id into k from match_hands where match_id = v and user_id = p and not is_played and position = m.required_position order by random() limit 1;
        select energy into v_e from match_players where match_id = v and user_id = p;
        select x into t from unnest(array['none', 'high_press', 'counter_attack', 'defensive_wall']) x
          where not rules_tactics_enabled(m.rules_version) and x = 'none' or rules_tactics_enabled(m.rules_version) and tactic_cost_for(m.rules_version, x) <= v_e
          order by case when m.round_number = 1 and p = a then -tactic_cost_for(m.rules_version, x) else 0 end, random() limit 1;
        perform play_card(p, v, k, t);
      end loop;
    end if;
  end loop;
end $$;

do $$
declare
  a uuid := (select id from users where username = 'dbtest_1'); b uuid := (select id from users where username = 'dbtest_2');
  d daily_match_modes%rowtype; v uuid; t jsonb; i int; n int := 0; pahali int := 0; x int;
begin
  perform setseed(0.116);
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());
  for i in 0..16 loop
    -- 0-6: haftanın yedi günü; 7-16: serinin on maçı
    if i < 7 then v := (daily_match_start(a, timestamptz '2027-01-04 10:00+03' + make_interval(days => i)) ->> 'match_id')::uuid;
    else v := (match_series_start(a, '2027-01-04 10:00+03') ->> 'match_id')::uuid; end if;
    select * into d from daily_match_modes where weekday = i % 7 + 1;
    perform pg_temp.ok('başlangıç enerjisi ' || i, _match_start_energy(v) = d.start_energy
      and (select energy from match_players where match_id = v and user_id = a) = d.start_energy);
    perform pg_temp.oyna(v, a);
    t := match_turning_point(a, v);
    if not rules_tactics_enabled(d.rules_version) then
      perform pg_temp.ok('taktik kapalı maçta öneri yok', t is null);
      continue;
    end if;
    n := n + 1;
    select tactic_cost_for(d.rules_version, tactic) into x from match_moves where match_id = v and user_id = a and round_number = 1;
    pahali := pahali + (x > 2)::int;
    perform pg_temp.ok('kırılma anı var: ' || i || ' ' || d.code, t is not null);
    perform pg_temp.ok('tur enerjisi gerçek', (t ->> 'energy')::int = (select e from enerji where match_id = v and tur = (t ->> 'round')::int));
    perform pg_temp.ok('enerjisi yetmeyen taktik önerilmez', not exists (select 1 from jsonb_array_elements(t -> 'options') o
      where tactic_cost_for(d.rules_version, o ->> 'tactic') > (t ->> 'energy')::int));
  end loop;
  perform pg_temp.ok('3 enerjilik ilk tur gerçekten denendi: ' || pahali, pahali >= 8 and n >= 14);
end $$;
rollback;
