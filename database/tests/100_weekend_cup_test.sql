-- 100: Bronz Kupası — kapalı/zaman dışı, eşit kart, ilerleme, devam, süre bitişi, tek rozet.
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
  cmt timestamptz := '2027-01-09 10:00+03';   -- cumartesi
  r json; s jsonb; v uuid; v_bot uuid; w record; n int; i int; v_once text; v_sonra text; v_hata text;
BEGIN
  delete from matchmaking_queue;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true,"training_mode":false,"weekend_cup_v1":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  -- Kapalı
  IF weekend_cup_state(a, cmt) <> '{"open": false, "badge": false}'::jsonb THEN RAISE EXCEPTION 'BASARISIZ kapalı %', weekend_cup_state(a, cmt); END IF;
  BEGIN perform weekend_cup_start(a, cmt); RAISE EXCEPTION 'BASARISIZ kapalıyken başladı';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'cup_closed:%' THEN RAISE; END IF; END;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"weekend_cup_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  -- İlk maçtan önce görünmez (yeni oyuncu)
  insert into users(email, password_hash, username) values ('t100@test.local', 'x', 't100_yeni') returning id into v;
  IF (weekend_cup_state(v, cmt) ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ maçsız oyuncu'; END IF;
  -- Oyunculara biten birer maç
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());

  -- Pencere: Türkiye saati, cumartesi 00:00 – pazartesi 00:00
  FOR i IN 4..10 LOOP
    select * into w from weekend_cup_window(('2027-01-' || lpad(i::text, 2, '0') || ' 12:00+03')::timestamptz);
    IF w.weekend <> '2027-01-09' OR w.starts_at <> '2027-01-09 00:00+03' OR w.ends_at <> '2027-01-11 00:00+03' THEN RAISE EXCEPTION 'BASARISIZ pencere % %', i, w; END IF;
  END LOOP;
  FOREACH v_hata IN ARRAY array['2027-01-08 23:59:59+03', '2027-01-11 00:00+03'] LOOP
    IF (weekend_cup_state(a, v_hata::timestamptz) ->> 'live')::boolean THEN RAISE EXCEPTION 'BASARISIZ zaman dışı açık %', v_hata; END IF;
    BEGIN perform weekend_cup_start(a, v_hata::timestamptz); RAISE EXCEPTION 'BASARISIZ zaman dışı başladı';
    EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'cup_ended:%' THEN RAISE; END IF; END;
  END LOOP;

  -- Kadro: her bölümde 11 farklı kart, doğru sınıf, efsane yok, hafta içinde sabit
  FOR i IN 1..3 LOOP
    select count(distinct card_id) into n from weekend_cup_cards('2027-01-09', i) c where c.tier = (array['bronze','silver','gold']::card_tier[])[i];
    IF n <> 11 THEN RAISE EXCEPTION 'BASARISIZ bölüm % kadrosu %', i, n; END IF;
  END LOOP;
  IF (select array_agg(card_id) from weekend_cup_cards('2027-01-09', 1)) = (select array_agg(card_id) from weekend_cup_cards('2027-01-16', 1)) THEN RAISE EXCEPTION 'BASARISIZ kadro haftadan haftaya aynı'; END IF;

  -- Envanter, para, puan, enerji, sandık, seviye değişmemeli
  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a),
    (select jsonb_agg(to_jsonb(x) order by x.card_id) from player_progress x where user_id = a),
    (select count(*) from user_chests where user_id = a),
    (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = a))::text) into v_once;

  -- Bölüm 1: kuyruktan çıkar, eşit kart kurar
  perform find_match(a, (select id from decks where owner_id = a and is_active));
  r := weekend_cup_start(a, cmt); v := (r ->> 'match_id')::uuid;
  IF exists (select 1 from matchmaking_queue where user_id = a) THEN RAISE EXCEPTION 'BASARISIZ kuyrukta kaldı'; END IF;
  select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
  IF (select rules_version || mode || phase from matches where id = v) <> '4trainingposition' THEN RAISE EXCEPTION 'BASARISIZ maç kuralı'; END IF;
  IF current_rules_version() <> 5 THEN RAISE EXCEPTION 'BASARISIZ kural sürümü sızdı'; END IF;
  IF (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = a)
     <> (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = v_bot)
     OR (select count(*) from match_hands where match_id = v) <> 22 THEN RAISE EXCEPTION 'BASARISIZ kartlar eşit değil'; END IF;
  IF (select count(*) from get_my_hand(a, v)) <> 11 THEN RAISE EXCEPTION 'BASARISIZ el'; END IF;
  -- Kaldığı yerden devam: durum maçı gösterir, ikinci istek aynı maçı döner
  IF weekend_cup_state(a, cmt) ->> 'match_id' <> v::text OR weekend_cup_start(a, cmt) ->> 'match_id' <> v::text THEN RAISE EXCEPTION 'BASARISIZ devam'; END IF;
  -- Kaybeden aynı bölümü yeniden oynar
  perform surrender_match(a, v);
  s := weekend_cup_state(a, cmt);
  IF s ->> 'stage_won' <> '0' OR s ->> 'match_id' is not null THEN RAISE EXCEPTION 'BASARISIZ kayıp %', s; END IF;

  -- Üç bölümü kazan; sonuncusu süre bitmeden başlar, sonra biter
  FOR i IN 1..3 LOOP
    v := (weekend_cup_start(a, case when i = 3 then '2027-01-10 23:59:59+03'::timestamptz else cmt end) ->> 'match_id')::uuid;
    IF (select stage from weekend_cup_matches where match_id = v) <> i THEN RAISE EXCEPTION 'BASARISIZ bölüm %', i; END IF;
    IF i = 3 AND weekend_cup_state(a, '2027-01-11 00:05+03') ->> 'badge' <> 'false' THEN RAISE EXCEPTION 'BASARISIZ erken rozet'; END IF;
    select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
    perform surrender_match(v_bot, v);
  END LOOP;
  s := weekend_cup_state(a, cmt);
  IF s ->> 'stage_won' <> '3' OR s ->> 'badge' <> 'true' OR s -> 'cards' <> 'null'::jsonb THEN RAISE EXCEPTION 'BASARISIZ bitiş %', s; END IF;
  BEGIN perform weekend_cup_start(a, cmt); RAISE EXCEPTION 'BASARISIZ biten kupa yeniden başladı';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'cup_completed:%' THEN RAISE; END IF; END;
  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a),
    (select jsonb_agg(to_jsonb(x) order by x.card_id) from player_progress x where user_id = a),
    (select count(*) from user_chests where user_id = a),
    (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = a))::text) into v_sonra;
  IF v_once <> v_sonra THEN RAISE EXCEPTION 'BASARISIZ oyuncunun varlığı değişti'; END IF;
  IF exists (select 1 from user_cards where locked_match_id = v) THEN RAISE EXCEPTION 'BASARISIZ kart kilitli kaldı'; END IF;

  -- Sonraki hafta sonu sıfırdan; rozet ikinci kez sayılmaz
  IF weekend_cup_state(a, cmt + interval '7 days') ->> 'stage_won' <> '0' THEN RAISE EXCEPTION 'BASARISIZ yeni hafta'; END IF;
  FOR i IN 1..3 LOOP
    v := (weekend_cup_start(a, cmt + interval '7 days') ->> 'match_id')::uuid;
    select case when player1_id = a then player2_id else player1_id end into v_bot from matches where id = v;
    perform surrender_match(v_bot, v);
  END LOOP;
  IF (select fc.n from feature_counters fc where feature = 'weekend_cup' and event = 'badge_earned') <> 1
     OR (select fc.n from feature_counters fc where feature = 'weekend_cup' and event = 'stage3_won') <> 2
     OR (select fc.n from feature_counters fc where feature = 'weekend_cup' and event = 'stage1_played') <> 3 THEN
    RAISE EXCEPTION 'BASARISIZ sayaç %', (select jsonb_object_agg(fc.event, fc.n) from feature_counters fc where feature = 'weekend_cup'); END IF;
  -- Kapatınca rozet durur; süren canlı maç varken kupa ikinci maç açmaz
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"weekend_cup_v1":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF weekend_cup_state(a, cmt) <> '{"open": false, "badge": true}'::jsonb THEN RAISE EXCEPTION 'BASARISIZ rozet kapalıyken'; END IF;
  IF exists (select 1 from economy_errors where context = 'weekend_cup') THEN RAISE EXCEPTION 'BASARISIZ hata kaydı'; END IF;
END
$test$;
ROLLBACK;
