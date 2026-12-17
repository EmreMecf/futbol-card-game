-- 088: kullanici adi suzgeci, engelleme, bildirme, yonetici cozumu
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  r jsonb;
  v_rapor uuid;
  v_hata text;
BEGIN
  -- ---------- Kullanici adi suzgeci ----------
  IF username_allowed('OSAMA BİN LADİN') OR username_allowed('h1tl3r_fan') OR username_allowed('Orospu.Cocugu')
     OR username_allowed('amk') OR username_allowed('Admin') OR username_allowed('FuckYou99') THEN
    RAISE EXCEPTION '088: uygunsuz ad kabul edildi';
  END IF;
  IF NOT (username_allowed('KartalGolcu') AND username_allowed('Nazim10') AND username_allowed('Amina')
          AND username_allowed('Scunthorpe') AND username_allowed('TopKrali') AND username_allowed('badmintonci')
          AND username_allowed('Gotham')) THEN
    RAISE EXCEPTION '088: masum ad reddedildi';
  END IF;
  BEGIN
    insert into users (email, password_hash, username) values ('x088@ornek.com', 'x', 'Osama Bin Ladin');
    RAISE EXCEPTION '088: tetikleyici calismadi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'username_not_allowed:%' THEN RAISE; END IF;
  END;
  -- Var olan ad degismeden kalan guncellemeler etkilenmez
  update users set coins = coins where id = a;

  -- ---------- Engelleme ----------
  perform friend_request(a, b);
  r := block_player(a, b);
  IF NOT users_blocked(b, a) THEN RAISE EXCEPTION '088: engel iki yonlu olmali'; END IF;
  IF exists (select 1 from friendships where user_low = least(a, b) and user_high = greatest(a, b)) THEN
    RAISE EXCEPTION '088: engelde arkadaslik silinmeli';
  END IF;
  BEGIN
    perform friend_request(b, a);
    RAISE EXCEPTION '088: engelliye istek gitti';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'player_blocked:%' THEN RAISE; END IF;
  END;
  IF jsonb_array_length(blocked_players(a)) <> 1 THEN RAISE EXCEPTION '088: engel listesi'; END IF;
  BEGIN
    perform block_player(a, a);
    RAISE EXCEPTION '088: kendini engelleme';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'block_self:%' THEN RAISE; END IF;
  END;
  perform unblock_player(a, b);
  IF users_blocked(a, b) THEN RAISE EXCEPTION '088: engel kaldirilamadi'; END IF;
  perform friend_request(b, a);

  -- ---------- Dereceli eslesme: engelli cift eslesmez ----------
  IF position('users_blocked(p_user_id, q.user_id)' in pg_get_functiondef('find_match(uuid,uuid,uuid[])'::regprocedure)) = 0 THEN
    RAISE EXCEPTION '088: find_match engel kosulu yok';
  END IF;

  -- ---------- Bildirme ----------
  r := report_player(a, b, 'offensive_username', 'Uygunsuz ad', null);
  v_rapor := (r ->> 'report_id')::uuid;
  IF (report_player(a, b, 'offensive_username', 'tekrar', null) ->> 'replay')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION '088: ayni acik bildirim tekrarlanmamali';
  END IF;
  BEGIN
    perform report_player(a, b, 'kotu', null, null);
    RAISE EXCEPTION '088: gecersiz neden kabul edildi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_reason:%' THEN RAISE; END IF;
  END;
  IF (select reported_username from player_reports where id = v_rapor) <> 'dbtest_2' THEN
    RAISE EXCEPTION '088: bildirildigi andaki ad saklanmali';
  END IF;

  -- ---------- Yonetici: yetkisiz red, yeniden adlandirma ----------
  BEGIN
    perform admin_resolve_report(a, v_rapor, 'rename', 'deneme');
    RAISE EXCEPTION '088: yetkisiz cozum';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;
  insert into admin_users (user_id, role, granted_by) values (a, 'operator', 'test')
  on conflict (user_id) do update set role = 'operator', revoked_at = null;
  r := admin_resolve_report(a, v_rapor, 'rename', 'Uygunsuz kullanici adi');
  IF (select username from users where id = b) NOT LIKE 'oyuncu\_%' THEN RAISE EXCEPTION '088: yeniden adlandirilmadi'; END IF;
  IF (select status from player_reports where id = v_rapor) <> 'resolved' THEN RAISE EXCEPTION '088: bildirim kapanmali'; END IF;
  IF (admin_list(a, 'reports', '{}'::jsonb) ->> 'total')::int < 1 THEN RAISE EXCEPTION '088: panel listesi bos'; END IF;
  IF NOT exists (select 1 from monetization_admin_audit where action = 'player_report_rename') THEN
    RAISE EXCEPTION '088: denetim kaydi yok';
  END IF;
END
$test$;
ROLLBACK;
