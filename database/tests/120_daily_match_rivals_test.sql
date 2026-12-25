-- 120: Günün Maçı'nda gerçek rakip — eşleşme, 20 sn (121) sonra bot, iptal, engel, kopan oyuncu, gün sınırı, iki tarafa ayrı ödül.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  t timestamptz := '2027-01-05 10:00+03';   -- salı: 5 enerjiyle başlar
  r json; v uuid; v_bot uuid; s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid(); s3 uuid := gen_random_uuid();
  v_a int; v_b int; v_once text; v_sonra text;
BEGIN
  IF NOT economy_flag('daily_match_pvp_v1') THEN RAISE EXCEPTION 'BASARISIZ göç açmadı'; END IF;
  delete from matchmaking_queue; delete from daily_match_queue;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || '{"economy_v2_enabled":true,"daily_match_v1":true,"turning_point_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());
  select coins into v_a from users where id = a; select coins into v_b from users where id = b;
  select md5(jsonb_agg(to_jsonb(u) - 'updated_at' - 'coins' order by u.id)::text
    || (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id in (a, b))::text
    || (select count(*) from user_chests where user_id in (a, b))::text) into v_once from users u where id in (a, b);

  -- Yalnızken bekler, 20. saniyede bot gelir
  r := daily_match_search(a, s1, t);
  IF r ->> 'status' <> 'queued' OR r ->> 'match_id' IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ bekleme %', r; END IF;
  FOR i IN 1..9 LOOP
    IF daily_match_search(a, s1, t + make_interval(secs => 2 * i)) ->> 'status' <> 'queued' THEN RAISE EXCEPTION 'BASARISIZ erken bot'; END IF;
  END LOOP;
  r := daily_match_search(a, s1, t + interval '20 seconds');
  v := (r ->> 'match_id')::uuid;
  select player1_id into v_bot from matches where id = v;
  IF r ->> 'status' <> 'matched' OR NOT (select is_bot from users where id = v_bot)
     OR exists (select 1 from daily_match_queue) THEN RAISE EXCEPTION 'BASARISIZ bot gelmedi %', r; END IF;
  -- Süren maç varken aynı maç döner
  IF daily_match_search(a, s2, t + interval '22 seconds') ->> 'match_id' <> v::text THEN RAISE EXCEPTION 'BASARISIZ süren maç'; END IF;
  perform surrender_match(a, v);

  -- Ara verilmiş arama baştan başlar; kopan oyuncu rakip olarak gelmez
  r := daily_match_search(a, s2, t + interval '30 seconds');
  IF daily_match_search(a, s2, t + interval '40 seconds') ->> 'status' <> 'queued' THEN RAISE EXCEPTION 'BASARISIZ ara verilmiş arama'; END IF;
  IF daily_match_search(b, s3, t + interval '47 seconds') ->> 'status' <> 'queued' THEN RAISE EXCEPTION 'BASARISIZ kopan oyuncu'; END IF;
  -- İptal: geç gelen istek sıraya giremez; başkasının araması etkilenmez
  IF daily_match_cancel(b, s3) ->> 'status' <> 'cancelled'
     OR daily_match_search(b, s3, t + interval '48 seconds') ->> 'status' <> 'cancelled' THEN RAISE EXCEPTION 'BASARISIZ iptal'; END IF;
  IF exists (select 1 from daily_match_queue where user_id = b) THEN RAISE EXCEPTION 'BASARISIZ iptal kaydı'; END IF;
  -- Eski aramanın geç iptali yeni aramayı silmez
  s3 := gen_random_uuid();
  perform daily_match_search(b, s3, t + interval '50 seconds');
  perform daily_match_cancel(b, gen_random_uuid());
  IF not exists (select 1 from daily_match_queue where user_id = b and search_id = s3) THEN RAISE EXCEPTION 'BASARISIZ geç iptal'; END IF;
  -- Engellenen oyuncular eşleşmez
  insert into user_blocks (blocker_id, blocked_id) values (b, a);
  s1 := gen_random_uuid();
  IF daily_match_search(a, s1, t + interval '51 seconds') ->> 'status' <> 'queued' THEN RAISE EXCEPTION 'BASARISIZ engel'; END IF;
  delete from user_blocks where blocker_id = b and blocked_id = a;
  -- Başka günün araması eşleşmez
  delete from daily_match_queue;
  perform daily_match_search(b, s3, '2027-01-05 23:59:58+03');
  IF daily_match_search(a, s1, '2027-01-06 00:00:01+03') ->> 'status' <> 'queued' THEN RAISE EXCEPTION 'BASARISIZ gün sınırı'; END IF;

  -- İki gerçek oyuncu
  delete from daily_match_queue;
  perform daily_match_search(b, s3, t + interval '60 seconds');
  r := daily_match_search(a, s1, t + interval '61 seconds');
  v := (r ->> 'match_id')::uuid;
  IF r ->> 'status' <> 'matched' OR daily_match_search(b, s3, t + interval '62 seconds') ->> 'match_id' <> v::text
     OR daily_match_cancel(b, s3) ->> 'match_id' <> v::text THEN RAISE EXCEPTION 'BASARISIZ eşleşme %', r; END IF;
  IF (select array[player1_id, player2_id] @> array[a, b] and mode = 'training' from matches where id = v) IS NOT TRUE
     OR (select count(*) from match_players where match_id = v and energy = 5) <> 2
     OR (select count(*) from daily_match_plays where match_id = v) <> 2
     OR (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = a)
        <> (select array_agg((card_id, power) order by card_id) from match_hands where match_id = v and user_id = b)
     OR (select count(distinct user_card_id) from match_hands where match_id = v) <> 22
     OR exists (select 1 from match_hands h join user_cards c on c.id = h.user_card_id where h.match_id = v and c.owner_id in (a, b))
  THEN RAISE EXCEPTION 'BASARISIZ maç kurulumu'; END IF;
  IF _match_start_energy(v) <> 5 THEN RAISE EXCEPTION 'BASARISIZ enerji'; END IF;
  IF daily_match_state(b, t) ->> 'match_id' <> v::text OR (daily_match_state(b, t) ->> 'live_rivals')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION 'BASARISIZ rakibin durumu'; END IF;

  -- b kazanır: yalnız b'ye 50 altın. Rövanşta a kazanır: yalnız a'ya 50 altın
  perform surrender_match(a, v);
  perform match_turning_point(a, v);
  IF (select coins from users where id = a) <> v_a OR (select coins from users where id = b) <> v_b + 50
     OR (select won::text || coins from daily_match_plays where match_id = v and user_id = a) <> 'false0'
     OR (select won::text || coins from daily_match_plays where match_id = v and user_id = b) <> 'true50' THEN RAISE EXCEPTION 'BASARISIZ ödül b'; END IF;
  s1 := gen_random_uuid(); s3 := gen_random_uuid();
  perform daily_match_search(a, s1, t + interval '80 seconds');
  v := (daily_match_search(b, s3, t + interval '81 seconds') ->> 'match_id')::uuid;
  perform surrender_match(b, v);
  IF (select coins from users where id = a) <> v_a + 50 OR (select coins from users where id = b) <> v_b + 50
     OR (select coins from daily_match_plays where match_id = v and user_id = b) <> 0 THEN RAISE EXCEPTION 'BASARISIZ ödül a'; END IF;
  -- Üçüncü maç: ikisi de bugünü kazandı, yeni altın yok
  s1 := gen_random_uuid(); s3 := gen_random_uuid();
  perform daily_match_search(a, s1, t + interval '90 seconds');
  v := (daily_match_search(b, s3, t + interval '91 seconds') ->> 'match_id')::uuid;
  perform surrender_match(b, v);
  IF (select coins from users where id = a) <> v_a + 50 THEN RAISE EXCEPTION 'BASARISIZ ikinci ödeme'; END IF;

  -- Eski uygulama beklemez ve bekleyen oyuncuyu çekmez
  s1 := gen_random_uuid();
  perform daily_match_search(a, s1, t + interval '100 seconds');
  v := (daily_match_start(b, t + interval '101 seconds') ->> 'match_id')::uuid;
  IF NOT (select is_bot from users where id = (select player1_id from matches where id = v)) THEN RAISE EXCEPTION 'BASARISIZ eski uygulama'; END IF;
  perform surrender_match(b, v);
  -- Dereceli aramaya geçmiş oyuncu çekilmez
  insert into matchmaking_queue (user_id, deck_id, mmr, status, updated_at)
    values (a, (select id from decks where owner_id = a and is_active), 1000, 'searching', t + interval '101 seconds');
  IF daily_match_search(b, gen_random_uuid(), t + interval '102 seconds') ->> 'status' <> 'queued' THEN RAISE EXCEPTION 'BASARISIZ dereceli arayan çekildi'; END IF;
  delete from matchmaking_queue; delete from daily_match_queue;

  -- Anahtar kapalı: bekletmeden bot
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"daily_match_pvp_v1":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  r := daily_match_search(a, gen_random_uuid(), t + interval '120 seconds');
  IF r ->> 'status' <> 'matched' OR (daily_match_state(a, t) ->> 'live_rivals')::boolean THEN RAISE EXCEPTION 'BASARISIZ kapalı anahtar'; END IF;
  perform surrender_match(a, (r ->> 'match_id')::uuid);

  select md5(jsonb_agg(to_jsonb(u) - 'updated_at' - 'coins' order by u.id)::text
    || (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id in (a, b))::text
    || (select count(*) from user_chests where user_id in (a, b))::text) into v_sonra from users u where id in (a, b);
  IF v_once <> v_sonra THEN RAISE EXCEPTION 'BASARISIZ oyuncunun varlığı değişti'; END IF;
  IF exists (select 1 from economy_errors where context = 'daily_match') OR exists (select 1 from event_payout_problems() p where p.user_id in (a, b))
  THEN RAISE EXCEPTION 'BASARISIZ hata kaydı'; END IF;
END
$test$;
ROLLBACK;
