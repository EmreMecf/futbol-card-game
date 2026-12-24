-- 107: Haftalık Maç Serisi — kapalı, on maç bir kez, kural/kart/enerji, puan, 100 altın bir kez, eşit sıra, hafta sınırı, silme, öteki varlıklar değişmez.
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
  c uuid; pzt timestamptz := '2027-01-04 10:00+03'; w date := '2027-01-04';
  s jsonb; v uuid; v_bot uuid; m daily_match_modes%rowtype; i int; v_once text; v_sonra text; v_hata text; k uuid; v_altin int;
BEGIN
  delete from matchmaking_queue;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true,"match_series_v1":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF match_series_state(a, pzt) <> '{"open": false}'::jsonb THEN RAISE EXCEPTION 'BASARISIZ kapalı'; END IF;
  BEGIN perform match_series_start(a, pzt); RAISE EXCEPTION 'BASARISIZ kapalıyken başladı';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'series_closed:%' THEN RAISE; END IF; END;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"match_series_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  insert into users(email, password_hash, username) values ('t107@test.local', 'x', 't107_yeni') returning id into c;
  IF (match_series_state(c, pzt) ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ maçsız oyuncu'; END IF;
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now()), (c, b, c, c, now(), 'finished', c, b, now());

  -- Kartlar: 52 hafta × 10 maçın günleri birbirinden ve gerçek günlerden farklı
  IF (select count(distinct _series_day(w + 7 * h, x)) from generate_series(0, 51) h, generate_series(1, 10) x) <> 520
     OR exists (select 1 from generate_series(1, 10) x where _series_day(w, x) >= date '2026-01-01') THEN RAISE EXCEPTION 'BASARISIZ gün çakışması'; END IF;

  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' - 'coins' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a),
    (select jsonb_agg(to_jsonb(x) order by x.card_id) from player_progress x where user_id = a),
    (select count(*) from user_chests where user_id = a), (select count(*) from economy_ledger where user_id = a and entry_type <> 'match_series'),
    (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = a))::text) into v_once;

  select coins into v_altin from users where id = a;
  FOR i IN 1..10 LOOP
    s := match_series_state(a, pzt);
    select * into m from daily_match_modes where weekday = (i - 1) % 7 + 1;
    IF jsonb_array_length(s -> 'matches') <> 10 OR s -> 'matches' -> (i - 1) ->> 'mode' <> m.code OR (s -> 'matches' -> (i - 1) ->> 'played')::boolean
       OR (select count(*) from jsonb_array_elements(s -> 'matches') x where (x ->> 'played')::boolean) <> i - 1
       OR jsonb_array_length(s -> 'cards') <> 11 THEN RAISE EXCEPTION 'BASARISIZ durum % %', i, s; END IF;
    v := (match_series_start(a, pzt) ->> 'match_id')::uuid;
    select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
    IF (select rules_version || mode from matches where id = v) <> m.rules_version || 'training'
       OR (select count(*) from match_players where match_id = v and energy = m.start_energy) <> 2 THEN RAISE EXCEPTION 'BASARISIZ kural %', i; END IF;
    -- Sayfada gösterilen kartlar maçta gelir; iki tarafta aynı
    IF (select array_agg(q.slug order by q.slug) from match_hands h join cards q on q.id = h.card_id where match_id = v and user_id = a)
         <> (select array_agg(x ->> 'slug' order by x ->> 'slug') from jsonb_array_elements(s -> 'cards') x)
       OR (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = a)
         <> (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = v_bot) THEN
      RAISE EXCEPTION 'BASARISIZ kartlar %', i; END IF;
    -- Süren maçın puanı yok; ikinci istek aynı maçı döner, yeni hak harcamaz
    IF match_series_start(a, pzt) ->> 'match_id' <> v::text OR match_series_state(a, pzt) ->> 'match_id' <> v::text
       OR (select count(*) from match_series_plays where user_id = a) <> i OR (select points from match_series_plays where match_id = v) is not null THEN
      RAISE EXCEPTION 'BASARISIZ devam %', i; END IF;
    IF i = 2 THEN perform surrender_match(a, v);
    ELSIF i = 3 THEN update matches set status = 'finished', winner_id = null, loser_id = null, finished_at = now() where id = v;
      update user_cards set locked_match_id = null where locked_match_id = v;
    ELSE perform surrender_match(v_bot, v); END IF;
    IF (select points from match_series_plays where match_id = v) <> (case i when 2 then 0 when 3 then 50 else 100 end) THEN RAISE EXCEPTION 'BASARISIZ puan %', i; END IF;
    -- Altın yalnız onuncu maç bitince gelir
    IF (select coins from users where id = a) - v_altin <> (case i when 10 then 100 else 0 end)
       OR (select coins from match_series_plays where match_id = v) <> (case i when 10 then 100 else 0 end) THEN RAISE EXCEPTION 'BASARISIZ altın %', i; END IF;
  END LOOP;
  s := match_series_state(a, pzt);
  IF jsonb_array_length(s -> 'cards') <> 0 OR (s ->> 'match_id') is not null THEN RAISE EXCEPTION 'BASARISIZ biten hafta %', s; END IF;
  BEGIN perform match_series_start(a, pzt); RAISE EXCEPTION 'BASARISIZ on birinci maç';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'series_completed:%' THEN RAISE; END IF; END;

  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' - 'coins' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a),
    (select jsonb_agg(to_jsonb(x) order by x.card_id) from player_progress x where user_id = a),
    (select count(*) from user_chests where user_id = a), (select count(*) from economy_ledger where user_id = a and entry_type <> 'match_series'),
    (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = a))::text) into v_sonra;
  IF (select count(*) from economy_ledger where user_id = a and entry_type = 'match_series' and coins_delta = 100) <> 1
     OR (s ->> 'reward_coins')::int <> 100 THEN RAISE EXCEPTION 'BASARISIZ altın kaydı'; END IF;
  -- Aynı maç yeniden bitirilse de ikinci ödeme yok
  update matches set status = 'active' where id = v;
  update match_series_plays set points = null where match_id = v;
  update matches set status = 'finished' where id = v;
  IF (select coins from users where id = a) - v_altin <> 100 THEN RAISE EXCEPTION 'BASARISIZ ikinci ödeme'; END IF;
  IF v_once <> v_sonra THEN RAISE EXCEPTION 'BASARISIZ oyuncunun varlığı değişti'; END IF;

  -- Sıralama: 850, 850, 100 → 1, 1, 3; botlar yok
  insert into match_series_plays(user_id, week, slot, points) select b, w, x, case x when 1 then 0 when 2 then 50 else 100 end from generate_series(1, 10) x;
  insert into match_series_plays(user_id, week, slot, points) values (c, w, 1, 100), (c, w, 2, null);
  s := match_series_ranking(c, false, pzt);
  IF (s ->> 'players')::int <> 3 OR s -> 'me' <> '{"place": 3, "score": 100, "played": 2}'::jsonb
     OR (select array_agg((x ->> 'place')::int) from jsonb_array_elements(s -> 'top') x) <> '{1,1,3}' THEN RAISE EXCEPTION 'BASARISIZ sıra %', s; END IF;
  IF (match_series_ranking(c, true, pzt) ->> 'players')::int <> 0 THEN RAISE EXCEPTION 'BASARISIZ geçen hafta boş değil'; END IF;
  update users set is_banned = true where id = b;
  IF (match_series_ranking(c, false, pzt) ->> 'players')::int <> 2 THEN RAISE EXCEPTION 'BASARISIZ askıdaki hesap'; END IF;
  update users set is_banned = false where id = b;

  -- Yeni hafta boş başlar; pazar 23:59'da başlayan maç o haftaya sayılır
  IF (match_series_ranking(a, true, pzt + interval '7 days') -> 'me' ->> 'score')::int <> 850 THEN RAISE EXCEPTION 'BASARISIZ geçen hafta'; END IF;
  v := (match_series_start(a, '2027-01-17 23:59:30+03') ->> 'match_id')::uuid;
  IF match_series_state(a, '2027-01-18 00:01+03') ->> 'match_id' <> v::text THEN RAISE EXCEPTION 'BASARISIZ süren maç yeni haftada görünmüyor'; END IF;
  select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
  perform surrender_match(v_bot, v);
  IF (select week || ':' || slot || ':' || points from match_series_plays where match_id = v) <> '2027-01-11:1:100'
     OR (select count(*) from jsonb_array_elements(match_series_state(a, '2027-01-18 00:05+03') -> 'matches') x where (x ->> 'played')::boolean) <> 0 THEN
    RAISE EXCEPTION 'BASARISIZ hafta sınırı'; END IF;

  -- Maç kaydı silinirse hak geri gelmez; hesap silinince kayıt gider
  delete from matches where id = v;
  IF (select count(*) from match_series_plays where user_id = a and week = '2027-01-11' and match_id is null) <> 1 THEN RAISE EXCEPTION 'BASARISIZ silinen maç'; END IF;
  update users set deleted_at = now() where id = c;
  IF exists (select 1 from match_series_plays where user_id = c) THEN RAISE EXCEPTION 'BASARISIZ silinen hesap'; END IF;
  -- Kapatınca görünmez, kayıt durur
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"match_series_v1":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF (match_series_state(a, pzt) ->> 'open')::boolean OR (select count(*) from match_series_plays where user_id = a) <> 11 THEN RAISE EXCEPTION 'BASARISIZ geri alma'; END IF;
  IF exists (select 1 from economy_errors where context = 'match_series') THEN RAISE EXCEPTION 'BASARISIZ hata kaydı'; END IF;
END
$test$;
ROLLBACK;
