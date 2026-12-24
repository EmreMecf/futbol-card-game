-- 102: rövanş — kapalı, çift onay, ret, süre, bağlantı kopması, seri sınırı, varlıkların değişmemesi.
BEGIN;
-- 110 V2'yi açar; bu test kapalı hâlden başlar
INSERT INTO economy_config_versions (kind, version, payload, note)
SELECT 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"arena_hub_v1": false, "daily_match_v1": false,
  "match_series_v1": false, "weekend_cup_v1": false, "clubs_v1": false, "albums_v1": false, "friend_rematch_v1": false,
  "academy_v2": false, "turning_point_v1": false}'::jsonb, 'test: V2 kapali'
FROM economy_config_versions WHERE kind = 'feature_flags';
-- Kural hatası bekleyen yardımcı
CREATE FUNCTION pg_temp.hata(p_sql text, p_kod text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v text;
BEGIN
  BEGIN EXECUTE p_sql; EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v = MESSAGE_TEXT; END;
  IF v IS NULL OR v NOT LIKE p_kod || ':%' THEN RAISE EXCEPTION 'BASARISIZ beklenen %, gelen %', p_kod, v; END IF;
END $$;
CREATE FUNCTION pg_temp.varlik(p uuid) RETURNS text LANGUAGE sql AS $$
  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' - 'last_seen_at' from users u where id = p),
    (select jsonb_agg(to_jsonb(x) - 'updated_at' order by x.id) from user_cards x where owner_id = p),
    (select jsonb_agg(to_jsonb(x) order by x.card_id) from player_progress x where user_id = p),
    (select count(*) from user_chests where user_id = p),
    (select jsonb_agg(to_jsonb(x)) from match_energy x where user_id = p),
    (select jsonb_agg(to_jsonb(x)) from referrals x where invitee_id = p),
    _referral_real_matches(p))::text) $$;
CREATE FUNCTION pg_temp.anahtar(p boolean) RETURNS void LANGUAGE sql AS $$
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true,"match_energy":true}'::jsonb
      || jsonb_build_object('friend_rematch_v1', p), 'test'
    from economy_config_versions where kind = 'feature_flags' $$;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  c uuid; da uuid; db uuid; m1 uuid; m2 uuid; m3 uuid; m4 uuid; v_oda uuid; v_kod text;
  s jsonb; t jsonb; va text; vb text; n int;
BEGIN
  select id into da from decks where owner_id = a and is_active;
  select id into db from decks where owner_id = b and is_active;
  insert into users(email, password_hash, username) values ('t102@test.local', 'x', 't102_c') returning id into c;
  insert into referrals(invitee_id, inviter_id, code) values (b, a, 'TESTKOD1') on conflict do nothing;
  perform pg_temp.anahtar(false);
  va := pg_temp.varlik(a); vb := pg_temp.varlik(b);

  -- 1. maç: her zamanki oda
  v_kod := friend_room_create(a) ->> 'code';
  perform friend_room_join(b, v_kod); perform friend_room_ready(a, v_kod, da); perform friend_room_ready(b, v_kod, db);
  select match_id, id into m1, v_oda from friend_rooms where invite_code = v_kod;
  perform pg_temp.anahtar(true);
  IF friend_rematch_state(a, m1) <> '{"open": false}' THEN RAISE EXCEPTION 'BASARISIZ süren maçta açık'; END IF;
  perform surrender_match(b, m1);

  -- Kapalı anahtar
  perform pg_temp.anahtar(false);
  IF friend_rematch_state(a, m1) <> '{"open": false}' OR exists (select 1 from friend_rematches) THEN RAISE EXCEPTION 'BASARISIZ kapalıyken açık'; END IF;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', a, m1), 'rematch_closed');
  perform pg_temp.anahtar(true);

  -- Yabancı oyuncu
  perform pg_temp.hata(format('select friend_rematch_state(%L, %L)', c, m1), 'match_not_found');
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', c, m1), 'match_not_found');
  perform pg_temp.hata(format('select friend_rematch_close(%L, %L)', c, m1), 'match_not_found');

  -- Açık: rakip henüz ekranda değil
  s := friend_rematch_state(a, m1);
  IF s ->> 'status' <> 'open' OR (s ->> 'game')::int <> 1 OR (s ->> 'opponent_here')::boolean
     OR s -> 'series' <> '{"wins":1,"losses":0,"draws":0}' OR s ->> 'opponent' <> 'dbtest_2' THEN RAISE EXCEPTION 'BASARISIZ açık %', s; END IF;

  -- İstek tek başına maç kurmaz; tekrar basmak bir şey değiştirmez
  s := friend_rematch_request(a, m1); t := friend_rematch_request(a, m1);
  IF s ->> 'status' <> 'pending' OR not (s ->> 'mine')::boolean OR (s ->> 'seconds_left')::int <> 60 OR t <> s THEN RAISE EXCEPTION 'BASARISIZ istek % %', s, t; END IF;
  IF get_active_match_id(a) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ tek onayla maç kuruldu'; END IF;
  s := friend_rematch_state(b, m1);
  IF (s ->> 'mine')::boolean OR s ->> 'status' <> 'pending' OR s -> 'series' <> '{"wins":0,"losses":1,"draws":0}' THEN RAISE EXCEPTION 'BASARISIZ gelen istek %', s; END IF;

  -- Bağlantı kopması: isteyen 15 saniyedir yok
  update friend_rematches set host_seen_at = now() - interval '16 seconds' where match_id = m1;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', b, m1), 'rematch_opponent_away');
  IF get_active_match_id(b) IS NOT NULL OR (select status from friend_rematches where match_id = m1) <> 'pending' THEN RAISE EXCEPTION 'BASARISIZ kopuk rakiple maç'; END IF;

  -- Süre aşımı: kabul edilemez, yeni istek sayılır; geri dönen oyuncu yeniden ister
  update friend_rematches set expires_at = now() where match_id = m1;
  IF friend_rematch_state(a, m1) ->> 'status' <> 'expired' THEN RAISE EXCEPTION 'BASARISIZ süre'; END IF;
  s := friend_rematch_request(b, m1);
  IF s ->> 'status' <> 'pending' OR not (s ->> 'mine')::boolean OR get_active_match_id(b) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ süre sonrası %', s; END IF;

  -- Kadro bozuk
  update decks set is_active = false where id = da;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', a, m1), 'rematch_deck');
  update decks set is_active = true where id = da;
  update decks set is_active = false where id = db;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', a, m1), 'rematch_opponent_deck');
  update decks set is_active = true where id = db;

  -- Kabul: aynı oda, tek dostluk maçı, yeni oda yok
  s := friend_rematch_request(a, m1); m2 := (s ->> 'match_id')::uuid;
  IF s ->> 'status' <> 'started' OR friend_rematch_state(b, m1) ->> 'match_id' <> m2::text OR friend_rematch_request(b, m1) ->> 'match_id' <> m2::text THEN RAISE EXCEPTION 'BASARISIZ kabul %', s; END IF;
  IF (select mode || status from matches where id = m2) <> 'friendlyactive' OR (select match_id from friend_rooms where id = v_oda) <> m2
     OR (select count(*) from friend_rooms where host_id in (a, b) or guest_id in (a, b)) <> 1
     OR (select count(*) from match_hands where match_id = m2) <> 22 THEN RAISE EXCEPTION 'BASARISIZ oda/maç'; END IF;
  -- Kapatma, kurulmuş maçı bozmaz
  IF friend_rematch_close(b, m1) ->> 'status' <> 'started' THEN RAISE EXCEPTION 'BASARISIZ geç ret'; END IF;
  -- Anahtar kapansa da kurulan maça geçilir
  perform pg_temp.anahtar(false);
  IF friend_rematch_state(b, m1) ->> 'status' <> 'started' THEN RAISE EXCEPTION 'BASARISIZ kapanınca maç kayboldu'; END IF;
  perform pg_temp.anahtar(true);

  -- 2. maç bitti: eski maçtan istek yok, seri 1-1, üçüncü maç kurulur
  perform surrender_match(a, m2);
  IF friend_rematch_state(a, m1) <> '{"open": false}' THEN RAISE EXCEPTION 'BASARISIZ eski maç açık'; END IF;
  s := friend_rematch_state(a, m2);
  IF (s ->> 'game')::int <> 2 OR s -> 'series' <> '{"wins":1,"losses":1,"draws":0}' THEN RAISE EXCEPTION 'BASARISIZ seri %', s; END IF;
  perform friend_rematch_request(b, m2);
  m3 := (friend_rematch_request(a, m2) ->> 'match_id')::uuid;
  perform surrender_match(b, m3);
  s := friend_rematch_state(a, m3);
  IF s ->> 'status' <> 'series_over' OR (s ->> 'game')::int <> 3 OR s -> 'series' <> '{"wins":2,"losses":1,"draws":0}' THEN RAISE EXCEPTION 'BASARISIZ seri sonu %', s; END IF;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', a, m3), 'rematch_closed');

  -- Puan, para, kart, sandık, enerji, davet ilerlemesi değişmedi
  IF pg_temp.varlik(a) <> va OR pg_temp.varlik(b) <> vb THEN RAISE EXCEPTION 'BASARISIZ varlık değişti'; END IF;

  -- Ret kesindir; iki tarafa da kapanır
  v_kod := friend_room_create(b) ->> 'code';
  perform friend_room_join(a, v_kod); perform friend_room_ready(b, v_kod, db); perform friend_room_ready(a, v_kod, da);
  select match_id into m4 from friend_rooms where invite_code = v_kod;
  perform surrender_match(a, m4);
  perform friend_rematch_request(a, m4);
  IF friend_rematch_close(b, m4) ->> 'status' <> 'closed' OR friend_rematch_state(a, m4) ->> 'status' <> 'closed'
     OR (friend_rematch_state(a, m4) ->> 'mine')::boolean THEN RAISE EXCEPTION 'BASARISIZ ret'; END IF;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', a, m4), 'rematch_closed');

  -- Beş dakika geçti; bekleyen istek süresince yaşar
  update friend_rematches set status = 'open' where match_id = m4;
  update matches set finished_at = now() - interval '5 minutes' where id = m4;
  IF friend_rematch_state(a, m4) ->> 'status' <> 'timeout' THEN RAISE EXCEPTION 'BASARISIZ 5 dk'; END IF;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', a, m4), 'rematch_closed');
  update friend_rematches set status = 'pending', by_host = true, expires_at = now() + interval '30 seconds' where match_id = m4;
  IF friend_rematch_state(a, m4) ->> 'status' <> 'pending' THEN RAISE EXCEPTION 'BASARISIZ bekleyen istek'; END IF;

  -- Başka maçtaki oyuncu ve engel
  update matches set status = 'active', finished_at = null where id = m3;
  perform pg_temp.hata(format('select friend_rematch_request(%L, %L)', a, m4), 'rematch_busy');
  update matches set status = 'finished', finished_at = now() where id = m3;
  perform block_player(b, a);
  IF friend_rematch_state(a, m4) <> '{"open": false}' THEN RAISE EXCEPTION 'BASARISIZ engelli'; END IF;

  -- Dereceli maçta yok
  update matches set mode = 'ranked' where id = m4;
  IF friend_rematch_state(b, m4) <> '{"open": false}' THEN RAISE EXCEPTION 'BASARISIZ dereceli'; END IF;

  select string_agg(event || '=' || x.n, ' ' order by event) into v_kod from feature_counters x where feature = 'friend_rematch';
  IF v_kod <> 'declined=1 game2_started=1 game3_started=1 offered=3 requested=4' THEN RAISE EXCEPTION 'BASARISIZ sayaç %', v_kod; END IF;
  RAISE NOTICE '102 OK';
END;
$test$;
ROLLBACK;
