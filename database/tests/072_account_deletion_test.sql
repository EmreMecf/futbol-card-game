-- 072: hesap silme — adsizlastirma, saklanan kayitlar, rakip verisi, engeller (geri alinan islem)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  v_mac uuid;
  v_hata text;
  r jsonb;
  v_b jsonb;
  v_coins int;
  v_paid int;
BEGIN
  insert into user_identities (user_id, provider, provider_subject, email) values (a, 'google', 'sub-072', 't1@test.local');
  insert into refresh_tokens (user_id, token_hash, expires_at, ip_address) values (a, 'ozet-072', now() + interval '1 day', '10.0.0.1');
  insert into friendships (user_low, user_high, requested_by, status)
    values (least(a, b), greatest(a, b), a, 'accepted');
  perform grant_item(a, 'frame_neon', 1, 'dbtest', 'x', 'dbtest-072');
  perform equip_cosmetic(a, 'frame_neon');
  perform set_emote_deck(a, array['captain_clap']);
  insert into purchase_transactions (user_id, product_id, platform, store_transaction_id, environment, status, contents)
    values (a, 'gems_starter_100', 'android', 'GPA.072', 'sandbox', 'granted', '{"paid_gems": 100}');
  update users set paid_gems = 42 where id = a;

  v_mac := _create_match(a, (select id from decks where owner_id = a and is_active), '{}',
                         b, (select id from decks where owner_id = b and is_active), '{}');

  -- ---------- SUREN MAC ENGELLER ----------
  IF NOT (account_deletion_info(a) ->> 'active_match')::boolean THEN RAISE EXCEPTION '072: suren mac bildirilmeli'; END IF;
  BEGIN
    perform delete_account(a);
    RAISE EXCEPTION '072: suren macta silinmemeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'account_active_match:%' THEN RAISE; END IF;
  END;
  update matches set status = 'finished', winner_id = b, loser_id = a, finished_at = now() where id = v_mac;

  -- ---------- YONETICI ENGELLENIR ----------
  insert into admin_users (user_id, role, granted_by) values (a, 'viewer', 'dbtest');
  BEGIN
    perform delete_account(a);
    RAISE EXCEPTION '072: yonetici silinmemeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'account_admin:%' THEN RAISE; END IF;
  END;
  update admin_users set revoked_at = now() where user_id = a;

  -- ---------- SILME ----------
  v_b := (select to_jsonb(u) from users u where id = b);
  v_coins := (select coins from users where id = a);
  r := delete_account(a);
  IF NOT (r ->> 'deleted')::boolean OR r ? 'replay' THEN RAISE EXCEPTION '072: silinmeli: %', r; END IF;

  IF exists (select 1 from users where id = a and (email::text like '%test.local%' or username = 'dbtest_1'
             or avatar_url is not null or not is_banned or deleted_at is null or password_hash <> '!silindi')) THEN
    RAISE EXCEPTION '072: kisisel veri kalmamali';
  END IF;
  IF exists (select 1 from user_identities where user_id = a) OR exists (select 1 from refresh_tokens where user_id = a)
     OR exists (select 1 from friendships where a in (user_low, user_high))
     OR exists (select 1 from user_equipped where user_id = a) OR exists (select 1 from user_emote_deck where user_id = a) THEN
    RAISE EXCEPTION '072: bagli kisisel kayitlar silinmeli';
  END IF;

  -- ---------- SAKLANANLAR ----------
  IF NOT exists (select 1 from purchase_transactions where user_id = a and store_transaction_id = 'GPA.072') THEN
    RAISE EXCEPTION '072: satin alma kaydi saklanmali';
  END IF;
  IF NOT exists (select 1 from matches where id = v_mac and player2_id = b) THEN
    RAISE EXCEPTION '072: rakibin mac gecmisi silinmemeli';
  END IF;
  IF (select coins from users where id = a) <> v_coins OR (select paid_gems from users where id = a) <> 42 THEN
    RAISE EXCEPTION '072: bakiyeler degistirilmemeli';
  END IF;
  IF (select to_jsonb(u) from users u where id = b) <> v_b THEN RAISE EXCEPTION '072: diger oyuncu etkilenmemeli'; END IF;

  -- ---------- GORUNMEZLIK ----------
  IF exists (select 1 from jsonb_array_elements(search_players(b, 'silindi')::jsonb -> 'players') p) THEN
    RAISE EXCEPTION '072: silinen hesap aramada cikmamali';
  END IF;
  IF public_profile(b, a) IS NOT NULL AND (public_profile(b, a)::jsonb ->> 'username') IS NOT NULL THEN
    RAISE EXCEPTION '072: silinen hesabin profili gorunmemeli';
  END IF;

  -- Tekrar zararsiz
  IF NOT (delete_account(a) ->> 'replay')::boolean THEN RAISE EXCEPTION '072: tekrar zararsiz olmali'; END IF;
  -- Ayni e-posta yeniden kayit olabilir
  insert into users (email, password_hash, username) values ('t1@test.local', 'x', 'dbtest_yeni');

  BEGIN
    perform delete_account(gen_random_uuid());
    RAISE EXCEPTION '072: olmayan hesap';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'account_not_found:%' THEN RAISE; END IF;
  END;
END
$test$;
ROLLBACK;
