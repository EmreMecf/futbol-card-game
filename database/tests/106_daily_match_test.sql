-- 106: Günün Maçı — kapalı, yedi kural, eşit kart, enerji, ilerleme, günde bir kez 50 altın, gece yarısı, öteki varlıklar değişmez.
BEGIN;
-- 110 V2'yi açar; bu test kapalı hâlden başlar
INSERT INTO economy_config_versions (kind, version, payload, note)
SELECT 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"arena_hub_v1": false, "daily_match_v1": false,
  "match_series_v1": false, "weekend_cup_v1": false, "clubs_v1": false, "albums_v1": false, "friend_rematch_v1": false,
  "academy_v2": false, "turning_point_v1": false}'::jsonb, 'test: V2 kapali'
FROM economy_config_versions WHERE kind = 'feature_flags';
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  pzt timestamptz := '2027-01-04 10:00+03';   -- pazartesi
  an timestamptz; s jsonb; v uuid; v_bot uuid; m daily_match_modes%rowtype; i int; v_once text; v_sonra text; v_hata text;
  v_kart uuid; v_altin int;
BEGIN
  delete from matchmaking_queue;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true,"daily_match_v1":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF daily_match_state(a, pzt) <> '{"open": false}'::jsonb THEN RAISE EXCEPTION 'BASARISIZ kapalı'; END IF;
  BEGIN perform daily_match_start(a, pzt); RAISE EXCEPTION 'BASARISIZ kapalıyken başladı';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'daily_match_closed:%' THEN RAISE; END IF; END;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"daily_match_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  insert into users(email, password_hash, username) values ('t106@test.local', 'x', 't106_yeni') returning id into v;
  IF (daily_match_state(v, pzt) ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ maçsız oyuncu'; END IF;
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());

  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' - 'coins' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a),
    (select jsonb_agg(to_jsonb(x) order by x.card_id) from player_progress x where user_id = a),
    (select count(*) from user_chests where user_id = a),
    (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = a))::text) into v_once;

  select coins into v_altin from users where id = a;

  -- Yedi gün: doğru kural, enerji, 4-4-2, iki tarafta aynı kart
  FOR i IN 1..7 LOOP
    an := pzt + make_interval(days => i - 1);
    select * into m from daily_match_modes where weekday = i;
    s := daily_match_state(a, an);
    IF s ->> 'mode' <> m.code OR jsonb_array_length(s -> 'cards') <> 11 OR jsonb_array_length(s -> 'week') <> 7
       OR (s ->> 'won_today')::boolean OR jsonb_array_length(s -> 'week_days') <> i - 1 THEN RAISE EXCEPTION 'BASARISIZ durum % %', i, s; END IF;
    v := (daily_match_start(a, an) ->> 'match_id')::uuid;
    select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
    IF (select rules_version || mode || phase from matches where id = v) <> m.rules_version || 'trainingposition' THEN RAISE EXCEPTION 'BASARISIZ kural %', i; END IF;
    IF (select count(*) from match_players where match_id = v and energy = m.start_energy) <> 2 THEN RAISE EXCEPTION 'BASARISIZ enerji %', i; END IF;
    IF (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = a)
       <> (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = v_bot)
       OR (select count(distinct card_id) from match_hands where match_id = v) <> 11
       OR (select string_agg(n::text, '' order by position) from (select position, count(*) n from match_hands where match_id = v and user_id = a group by 1) x) <> '1442' THEN
      RAISE EXCEPTION 'BASARISIZ kartlar %', i; END IF;
    IF m.tiers is not null AND cardinality(m.tiers) = 1
       AND exists (select 1 from match_hands where match_id = v and tier <> m.tiers[1]) THEN RAISE EXCEPTION 'BASARISIZ sınıf %', i; END IF;
    IF m.tiers is null AND (select count(distinct tier) from match_hands where match_id = v) < 4 THEN RAISE EXCEPTION 'BASARISIZ karışık değil'; END IF;
    -- Yarım maç sürer; ikinci istek aynı maçı döner
    IF daily_match_state(a, an) ->> 'match_id' <> v::text OR daily_match_start(a, an) ->> 'match_id' <> v::text THEN RAISE EXCEPTION 'BASARISIZ devam'; END IF;
    -- Taktiksiz günde taktik reddedilir
    IF m.code = 'raw_power' THEN
      update matches set lead_player_id = a where id = v;
      perform choose_position(a, v, 'MID');
      select user_card_id into v_kart from match_hands where match_id = v and user_id = a and position = 'MID' limit 1;
      BEGIN perform play_card(a, v, v_kart, 'defensive_wall'); RAISE EXCEPTION 'BASARISIZ taktik kabul edildi';
      EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata LIKE 'BASARISIZ%' THEN RAISE; END IF; END;
      perform play_card(a, v, v_kart, 'none');
    END IF;
    IF i = 2 THEN
      -- Kaybeden günü tamamlamaz, yeniden oynar
      perform surrender_match(a, v);
      IF (daily_match_state(a, an) ->> 'won_today')::boolean THEN RAISE EXCEPTION 'BASARISIZ kayıp sayıldı'; END IF;
      v := (daily_match_start(a, an) ->> 'match_id')::uuid;
      select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
    END IF;
    perform surrender_match(v_bot, v);
    IF NOT (daily_match_state(a, an) ->> 'won_today')::boolean THEN RAISE EXCEPTION 'BASARISIZ galibiyet %', i; END IF;
  END LOOP;
  IF current_rules_version() <> 5 THEN RAISE EXCEPTION 'BASARISIZ kural sızdı'; END IF;
  -- Galibiyetten sonra yine oynanır, gün iki kez sayılmaz
  v := (daily_match_start(a, an) ->> 'match_id')::uuid;
  select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
  perform surrender_match(v_bot, v);
  IF jsonb_array_length(daily_match_state(a, an) -> 'week_days') <> 7
     OR (select n from feature_counters where feature = 'daily_match' and event = 'day_won') <> 7
     OR (select n from feature_counters where feature = 'daily_match' and event = 'played') <> 9 THEN RAISE EXCEPTION 'BASARISIZ sayaç'; END IF;
  -- Yeni hafta boş başlar. 23:59'da başlayan maç o güne sayılır
  IF jsonb_array_length(daily_match_state(a, pzt + interval '7 days') -> 'week_days') <> 0 THEN RAISE EXCEPTION 'BASARISIZ yeni hafta'; END IF;
  v := (daily_match_start(a, '2027-01-11 23:59:30+03') ->> 'match_id')::uuid;
  select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
  perform surrender_match(v_bot, v);
  s := daily_match_state(a, '2027-01-12 00:05+03');
  IF (s ->> 'won_today')::boolean OR s -> 'week_days' <> '[1]'::jsonb THEN RAISE EXCEPTION 'BASARISIZ gece yarısı %', s; END IF;

  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' - 'coins' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a),
    (select jsonb_agg(to_jsonb(x) order by x.card_id) from player_progress x where user_id = a),
    (select count(*) from user_chests where user_id = a),
    (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = a))::text) into v_sonra;
  v_altin := (select coins from users where id = a) - v_altin;
  IF v_altin <> 7 * 50 + 50 OR (select sum(coins) from daily_match_plays where user_id = a) <> 400
     OR (select count(*) from economy_ledger where user_id = a and entry_type = 'daily_match' and coins_delta = 50) <> 8 THEN
    RAISE EXCEPTION 'BASARISIZ altın %', v_altin; END IF;
  IF v_once <> v_sonra THEN RAISE EXCEPTION 'BASARISIZ oyuncunun varlığı değişti'; END IF;
  IF exists (select 1 from economy_errors where context = 'daily_match') THEN RAISE EXCEPTION 'BASARISIZ hata kaydı'; END IF;
END
$test$;
ROLLBACK;
