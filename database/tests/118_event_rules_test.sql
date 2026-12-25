-- 118: bırakılan seri, puan farkı sınırı, bot bekleme süresi (GERİ ALINIR). Kulüp kapsamı: 118_v2_acceptance_test.
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if; end $$;
insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true, "duel_v4": true, "card_level_power": true,
  "match_series_v1": true, "match_energy": false}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';

-- Haftanın on maçı; p_oynanan: teslim olunmayan maçın sırası (0 = hepsi teslim), o maçı bot bırakır
create function pg_temp.seri(p_user uuid, p_an timestamptz, p_oynanan int) returns void language plpgsql as $$
declare v uuid; v_bot uuid;
begin
  for i in 1..10 loop
    v := (match_series_start(p_user, p_an) ->> 'match_id')::uuid;
    select case when player1_id = p_user then player2_id else player1_id end into v_bot from matches where id = v;
    perform surrender_match(case when i = p_oynanan then v_bot else p_user end, v);
  end loop;
end $$;

do $$
declare
  a uuid := (select id from users where username = 'dbtest_1'); b uuid := (select id from users where username = 'dbtest_2');
  da uuid; db uuid; n int; r json; f record; h1 timestamptz := '2027-01-04 12:00+03'; h2 timestamptz := '2027-01-11 12:00+03'; h3 timestamptz := '2027-01-18 12:00+03';
begin
  delete from matchmaking_queue;
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());

  -- On teslim: altın yok, "bekliyor" görünmez, sorun listesine girmez, yeniden işleme de ödemez
  select coins into n from users where id = a;
  perform pg_temp.seri(a, h1, 0);
  perform pg_temp.ok('on teslim altın vermez', (select coins from users where id = a) = n);
  perform pg_temp.ok('durum forfeited', match_series_state(a, h1) ->> 'reward_status' = 'forfeited');
  perform pg_temp.ok('sorun listesinde yok', not exists (select 1 from event_payout_problems() where user_id = a));
  perform pg_temp.ok('yeniden işleme ödemez', event_payout_retry('match_series', club_week(h1), a) = 'forfeited' and (select coins from users where id = a) = n);
  perform pg_temp.ok('puanlar yazıldı', (select count(*) from match_series_plays where user_id = a and week = club_week(h1) and points = 0) = 10);

  -- Dokuz teslim + bir oynanan maç: ödül verilir (oynanan maç sonda ya da başta olabilir)
  perform pg_temp.seri(a, h2, 10);
  perform pg_temp.ok('bir maç oynayan alır', (select coins from users where id = a) = n + 100 and match_series_state(a, h2) ->> 'reward_status' = 'paid');
  perform pg_temp.seri(a, h3, 1);
  perform pg_temp.ok('ilk maçı oynayan alır', (select coins from users where id = a) = n + 200);

  -- Önceden ödenmiş hak geri alınmaz
  perform _event_payout_pay('match_series', club_week(h1), a, (select match_id from match_series_plays where user_id = a and week = club_week(h1) and slot = 10));
  perform pg_temp.ok('ödenmiş altın ödenmiş kalır', match_series_state(a, h1) ->> 'reward_status' = 'paid');

  -- Puan farkı: 400 kabul, 401 ne kadar beklerse beklesin ret; ilk anda dar aralık
  update matchmaking_settings set mode = 'adaptive' where id = 1;
  select id into da from decks where owner_id = a and is_active; select id into db from decks where owner_id = b and is_active;
  update users set mmr = 1000 where id = a;
  for f in select * from (values (301, 0, false), (300, 0, true), (400, 11, true), (401, 600, false), (712, 600, false)) t(fark, bekleme, olur) loop
    delete from matchmaking_queue;
    update users set mmr = 1000 + f.fark where id = b;
    perform find_match(b, db);
    update matchmaking_queue set created_at = now() - make_interval(secs => f.bekleme), updated_at = now() where user_id = b;
    -- Eşleşemeyecek biri arıyorsa bot beklemesi uzamaz
    perform pg_temp.ok('bot beklemesi, fark ' || f.fark, (_rival_wait_seconds(a, now()) = 32) = (f.fark <= 400));
    r := find_match(a, da);
    perform pg_temp.ok('fark ' || f.fark || ', bekleme ' || f.bekleme || ' sn', (r ->> 'status' = 'matched') = f.olur);
    if f.olur then perform surrender_match(a, (r ->> 'match_id')::uuid); update users set mmr = 1000 where id = a; end if;
  end loop;
end $$;
rollback;
