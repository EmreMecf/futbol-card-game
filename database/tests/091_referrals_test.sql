-- 091: davet kodu, kod girme kurallari, 3 gercek mactan sonra odul
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');   -- davet eden
  b uuid := (select id from users where username = 'dbtest_2');   -- davet edilen
  c uuid;
  d_a uuid;
  d_b uuid;
  m uuid;
  v_kod text;
  r jsonb;
  v_hata text;
  v_gem_a int;
  v_gem_b int;
  i int;
BEGIN
  -- Kod kalici ve bicimi dogru
  v_kod := my_invite_code(a);
  IF v_kod !~ '^[A-HJKMNP-Z2-9]{8}$' THEN RAISE EXCEPTION '091: kod bicimi %', v_kod; END IF;
  IF my_invite_code(a) <> v_kod THEN RAISE EXCEPTION '091: kod degisti'; END IF;

  -- Kendi kodu girilemez
  BEGIN
    perform apply_invite_code(a, v_kod);
    RAISE EXCEPTION '091: kendi kodu kabul edildi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'referral_self:%' THEN RAISE; END IF;
  END;
  -- Olmayan kod
  BEGIN
    perform apply_invite_code(b, 'AAAAAAAA');
    RAISE EXCEPTION '091: olmayan kod kabul edildi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'referral_code_not_found:%' THEN RAISE; END IF;
  END;
  -- 7 gunden eski hesap giremez
  insert into users (email, password_hash, username, created_at)
  values ('eski@test.local', 'x', 'dbtest_eski', now() - interval '8 days') returning id into c;
  BEGIN
    perform apply_invite_code(c, v_kod);
    RAISE EXCEPTION '091: eski hesap kod girdi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'referral_too_late:%' THEN RAISE; END IF;
  END;

  -- Kucuk harf ve tire ile girilen kod da kabul edilir
  r := apply_invite_code(b, lower(substr(v_kod, 1, 4) || '-' || substr(v_kod, 5)));
  IF r ->> 'inviter_username' <> 'dbtest_1' OR (r ->> 'can_enter_code')::boolean THEN RAISE EXCEPTION '091: kod girme %', r; END IF;
  IF (r ->> 'my_progress')::int <> 0 THEN RAISE EXCEPTION '091: ilerleme %', r ->> 'my_progress'; END IF;
  -- Ikinci kez giremez
  BEGIN
    perform apply_invite_code(b, v_kod);
    RAISE EXCEPTION '091: ikinci kod kabul edildi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'referral_already_used:%' THEN RAISE; END IF;
  END;
  IF (referral_status(a) ->> 'invited')::int <> 1 THEN RAISE EXCEPTION '091: davet sayisi'; END IF;

  select gems into v_gem_a from users where id = a;
  select gems into v_gem_b from users where id = b;
  insert into decks (owner_id, name) values (a, 'T') returning id into d_a;
  insert into decks (owner_id, name) values (b, 'T') returning id into d_b;

  -- Bir mac olusturup bitiren yardimci: p_mod, tur sayisi, b'nin AFK serisi
  FOR i IN 1..5 LOOP
    insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, mode)
    values (a, b, a, a, 'active',
            case when i = 1 then 'friendly' else 'ranked' end) returning id into m;
    insert into match_players (match_id, user_id, deck_id, auto_streak) values
      (m, a, d_a, 0), (m, b, d_b, case when i = 2 then 2 else 0 end);
    -- 3. mac yalniz 2 tur surer; digerleri 3
    insert into match_rounds (match_id, round_number, winner_id)
    select m, g, a from generate_series(1, case when i = 3 then 2 else 3 end) g;
    update matches set status = 'finished', winner_id = a where id = m;

    -- Dostluk (1), AFK (2) ve kisa (3) maclar sayilmaz; 4. ve 5. sayilir
    IF i < 5 AND exists (select 1 from referrals where invitee_id = b and qualified_at is not null) THEN
      RAISE EXCEPTION '091: odul erken verildi (mac %)', i;
    END IF;
  END LOOP;
  IF _referral_real_matches(b) <> 2 THEN RAISE EXCEPTION '091: gercek mac sayisi %', _referral_real_matches(b); END IF;

  -- 3. gercek mac: antrenman
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, mode)
  values (b, a, b, b, 'active', 'training') returning id into m;
  insert into match_players (match_id, user_id, deck_id) values (m, a, d_a), (m, b, d_b);
  insert into match_rounds (match_id, round_number, winner_id) select m, g, b from generate_series(1, 4) g;
  update matches set status = 'finished', winner_id = b where id = m;

  IF NOT exists (select 1 from referrals where invitee_id = b and qualified_at is not null and inviter_rewarded) THEN
    RAISE EXCEPTION '091: odul verilmedi';
  END IF;
  IF (select gems from users where id = b) <> v_gem_b + 50 OR (select gems from users where id = a) <> v_gem_a + 50 THEN
    RAISE EXCEPTION '091: elmas a % -> %, b % -> %', v_gem_a, (select gems from users where id = a),
      v_gem_b, (select gems from users where id = b);
  END IF;

  -- Tekrar denemek ikinci odul vermez
  IF _referral_try_reward(b) THEN RAISE EXCEPTION '091: ikinci odul'; END IF;
  IF (select gems from users where id = b) <> v_gem_b + 50 THEN RAISE EXCEPTION '091: cift odul'; END IF;

  r := referral_status(a);
  IF (r ->> 'qualified')::int <> 1 OR (r ->> 'rewarded')::int <> 1 OR r -> 'recent' -> 0 ->> 'username' <> 'dbtest_2' THEN
    RAISE EXCEPTION '091: durum %', r;
  END IF;

  -- Davet eden siniri: 20 odulden sonra davet edilen yine alir, davet eden almaz
  update referrals set inviter_rewarded = true where invitee_id = b;
  FOR i IN 1..19 LOOP
    insert into users (email, password_hash, username) values ('s' || i || '@test.local', 'x', 'dbtest_s' || i)
    returning id into c;
    insert into referrals (invitee_id, inviter_id, code, qualified_at, inviter_rewarded) values (c, a, v_kod, now(), true);
  END LOOP;
  insert into users (email, password_hash, username) values ('son@test.local', 'x', 'dbtest_son') returning id into c;
  perform apply_invite_code(c, v_kod);
  insert into decks (owner_id, name) values (c, 'T') returning id into d_b;
  select gems into v_gem_a from users where id = a;
  FOR i IN 1..3 LOOP
    insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, mode)
    values (c, a, c, c, 'active', 'ranked') returning id into m;
    insert into match_players (match_id, user_id, deck_id) values (m, a, d_a), (m, c, d_b);
    insert into match_rounds (match_id, round_number, winner_id) select m, g, c from generate_series(1, 3) g;
    update matches set status = 'finished', winner_id = c where id = m;
  END LOOP;
  IF NOT exists (select 1 from referrals where invitee_id = c and qualified_at is not null and not inviter_rewarded) THEN
    RAISE EXCEPTION '091: sinir asildi';
  END IF;
  IF (select gems from users where id = a) <> v_gem_a THEN RAISE EXCEPTION '091: sinirdan sonra davet eden odul aldi'; END IF;

  RAISE NOTICE '091 GECTI';
END
$test$;
ROLLBACK;
