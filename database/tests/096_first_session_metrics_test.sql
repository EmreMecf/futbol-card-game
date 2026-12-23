-- 096: kayıttan ilk hamleye, ilk 24 saat, ikinci maç, D1/D7, terk ayrımı
BEGIN;
-- Kayıttan p_gun gün + p_sure sonra başlayıp 5 dakika süren bitmiş maç
create function pg_temp.mac(p1 uuid, p2 uuid, p_mode text, p_basla timestamptz, p_kazanan uuid, p_hukmen boolean, p_seri int default 0) returns uuid
language plpgsql as $$
declare v uuid; d uuid := (select id from decks limit 1); c user_cards%rowtype; k cards%rowtype;
begin
  insert into matches(player1_id, player2_id, status, current_turn_id, lead_player_id, winner_id, loser_id, created_at, finished_at, rules_version, mode)
  values (p1, p2, 'finished', p1, p1, p_kazanan, case p_kazanan when p1 then p2 else p1 end, p_basla, p_basla + interval '5 minutes', 5, p_mode) returning id into v;
  insert into match_players(match_id, user_id, deck_id, auto_streak) values
    (v, p1, d, case when p_kazanan = p2 then p_seri else 0 end), (v, p2, d, case when p_kazanan = p1 then p_seri else 0 end);
  select * into c from user_cards limit 1; select * into k from cards where id = c.card_id;
  insert into match_hands(match_id, user_id, user_card_id, card_id, position, tier, power, is_played, played_round)
  values (v, p1, c.id, k.id, k.position, k.tier, k.power, not p_hukmen, case when p_hukmen then null else 1 end);
  return v;
end $$;

DO $test$
DECLARE
  yon uuid := (select id from users where username = 'dbtest_1');
  rakip uuid := (select id from users where username = 'dbtest_2');
  a uuid; b uuid; c uuid; d uuid; y uuid;
  t0 timestamptz := (_tr_day(now()) - 10)::timestamp at time zone 'Europe/Istanbul' + interval '23 hours 30 minutes';
  o jsonb; s jsonb; g1 jsonb; g7 jsonb; o1 jsonb; o7 jsonb;
BEGIN
  insert into admin_users (user_id, role, granted_by) values (yon, 'viewer', 'test')
  on conflict (user_id) do update set role = 'viewer', revoked_at = null;
  -- Var olan hesaplar kohort dışında kalsın; yalnız deneme oyuncuları sayılsın
  update users set created_at = now() - interval '300 days';
  o := admin_first_session(yon, 30);
  IF (o ->> 'registered')::int <> 0 OR o -> 'match_24h' ->> 'den' <> '0' OR o -> 'first_action' ->> 'median_seconds' IS NOT NULL
     OR o -> 'returns' <> '[]' THEN RAISE EXCEPTION 'BASARISIZ boş rapor %', o; END IF;

  insert into users(email,password_hash,username,created_at) values ('fs_a@test.local','x','dbtest_fs_a',t0) returning id into a;
  insert into users(email,password_hash,username,created_at) values ('fs_b@test.local','x','dbtest_fs_b',t0) returning id into b;
  insert into users(email,password_hash,username,created_at) values ('fs_c@test.local','x','dbtest_fs_c',now() - interval '1 minute') returning id into c;
  insert into users(email,password_hash,username,created_at) values ('fs_d@test.local','x','dbtest_fs_d',t0) returning id into d;
  insert into metric_exclusions(user_id) values (d);

  -- İlk ders geçilince an yazılır, sonra değişmez
  perform academy_save(a, 1);
  IF (select first_step_at from user_academy where user_id = a) IS NULL THEN RAISE EXCEPTION 'BASARISIZ ilk adım anı'; END IF;
  update user_academy set first_step_at = t0 + interval '60 seconds' where user_id = a;
  perform academy_save(a, 2);
  IF (select first_step_at from user_academy where user_id = a) <> t0 + interval '60 seconds' THEN RAISE EXCEPTION 'BASARISIZ ilk adım değişti'; END IF;
  -- Hiç ders geçmeden atlayanın ilk hamlesi yok
  perform academy_save(b, -1);

  -- a: gece 23.30 kayıt. 23.40 antrenman bitirdi, 23.50 ikinci maç. Türkiye'de ertesi gün maç yaptı.
  perform pg_temp.mac(a, rakip, 'training', t0 + interval '10 minutes', a, false);
  perform pg_temp.mac(a, rakip, 'ranked', t0 + interval '20 minutes', rakip, true);              -- teslim
  perform pg_temp.mac(a, rakip, 'ranked', t0 + interval '1 hour', rakip, true, 2);                -- D1, hamle yapmadı
  perform pg_temp.mac(a, rakip, 'friendly', t0 + interval '2 hours', a, true);                    -- D1, rakip bıraktı
  -- b: yalnız öğretici ve teslim: "maç bitirdi" sayılmaz
  perform pg_temp.mac(b, rakip, 'tutorial', t0 + interval '10 minutes', b, false);
  perform pg_temp.mac(b, rakip, 'ranked', t0 + interval '30 minutes', rakip, true);
  -- d ölçüm dışı
  perform pg_temp.mac(d, rakip, 'ranked', t0 + interval '30 minutes', d, false);

  -- İzin: a verdi, b vermedi
  insert into user_app_days values (a, _tr_day(t0)), (a, _tr_day(t0) + 7);
  o := admin_first_session(yon, 30);
  IF (o ->> 'registered')::int <> 3 THEN RAISE EXCEPTION 'BASARISIZ kayıt %', o; END IF;
  s := o -> 'first_action';
  IF s <> '{"num":1,"den":3,"median_seconds":60,"p75_seconds":60}' THEN RAISE EXCEPTION 'BASARISIZ ilk hamle %', s; END IF;
  s := o -> 'match_24h';   -- c'nin 24 saati dolmadı
  IF s <> '{"num":1,"den":2,"ranked":0,"training":1,"friendly":0}' THEN RAISE EXCEPTION 'BASARISIZ 24 saat %', s; END IF;
  s := o -> 'second_match_10m';
  IF s <> '{"num":1,"den":1}' THEN RAISE EXCEPTION 'BASARISIZ ikinci maç %', s; END IF;
  IF o -> 'returns' <> '[{"day":1,"match_num":1,"match_den":2,"open_num":0,"open_den":1},
                         {"day":7,"match_num":0,"match_den":2,"open_num":1,"open_den":1}]' THEN RAISE EXCEPTION 'BASARISIZ dönüş %', o -> 'returns'; END IF;
  IF o -> 'endings' <> '[{"mode":"friendly","total":1,"played":0,"opponent_left":1,"surrendered":0,"auto_left":0},
                         {"mode":"ranked","total":3,"played":0,"opponent_left":0,"surrendered":2,"auto_left":1},
                         {"mode":"training","total":1,"played":1,"opponent_left":0,"surrendered":0,"auto_left":0}]' THEN
    RAISE EXCEPTION 'BASARISIZ bitişler %', o -> 'endings'; END IF;

  -- Günü dolmamış oyuncu paydaya girmez: dün kaydolan D1'de yok
  insert into users(email,password_hash,username,created_at)
    values ('fs_y@test.local','x','dbtest_fs_y',(_tr_day(now()) - 1)::timestamp at time zone 'Europe/Istanbul') returning id into y;
  IF (admin_first_session(yon, 30) -> 'returns' -> 0 ->> 'match_den')::int <> 2 THEN RAISE EXCEPTION 'BASARISIZ dolmamış gün'; END IF;

  -- Uygulama günü: izin yoksa yazılmaz; izin verilince o gün yazılır, günde bir satır
  perform record_app_day(c);
  IF exists(select 1 from user_app_days where user_id = c) THEN RAISE EXCEPTION 'BASARISIZ izinsiz gün'; END IF;
  insert into user_privacy_consents(user_id, purpose, granted, policy_version, source, platform) values (c, 'analytics', true, 'test', 'settings', 'ios');
  perform record_app_day(c); perform record_app_day(c);
  IF (select count(*) from user_app_days where user_id = c and day = _tr_day(now())) <> 1 THEN RAISE EXCEPTION 'BASARISIZ gün sayısı'; END IF;
  -- İlk 8 günden sonra yazılmaz
  insert into user_privacy_consents(user_id, purpose, granted, policy_version, source, platform) values (b, 'analytics', true, 'test', 'settings', 'ios');
  IF exists(select 1 from user_app_days where user_id = b) THEN RAISE EXCEPTION 'BASARISIZ 8 günden sonra'; END IF;
  insert into user_privacy_consents(user_id, purpose, granted, policy_version, source, platform) values (c, 'analytics', false, 'test', 'settings', 'ios');
  IF exists(select 1 from user_app_days where user_id = c) THEN RAISE EXCEPTION 'BASARISIZ izin geri alma'; END IF;
  insert into user_app_days values (a, current_date - 200);
  IF purge_behaviour_events() < 1 THEN RAISE EXCEPTION 'BASARISIZ saklama sayısı'; END IF;
  IF exists(select 1 from user_app_days where day < current_date - 190) THEN RAISE EXCEPTION 'BASARISIZ saklama'; END IF;

  BEGIN
    perform admin_first_session(rakip, 30);
    RAISE EXCEPTION 'BASARISIZ yetkisiz okudu';
  EXCEPTION WHEN raise_exception THEN IF sqlerrm NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF; END;
  RAISE NOTICE '096 GECTI';
END
$test$;
ROLLBACK;
