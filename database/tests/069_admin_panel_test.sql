-- 069: yonetici hesabi, kilit, TOTP tekrari, oturum omru, yeniden dogrulama, rol yonetimi, listeler (geri alinir)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  r jsonb;
  s jsonb;
  v_hata text;
  i int;
  v_kaynak text;
BEGIN
  r := admin_credential_set('dbtest_1', 'Patron', 'hash-a', 'enc-a', 'owner', 'cli');
  perform admin_credential_set('dbtest_2', 'izleyici', 'hash-b', 'enc-b', 'viewer', 'cli');
  IF admin_auth_lookup('PATRON') ->> 'password_hash' <> 'hash-a' THEN RAISE EXCEPTION '069: giris adi buyuk/kucuk duyarsiz'; END IF;
  IF admin_auth_lookup('yok') IS NOT NULL THEN RAISE EXCEPTION '069: olmayan hesap bos'; END IF;

  -- ---------- TOTP TEKRARI + OTURUM ----------
  perform admin_auth_success(a, 100, 'th1', 'ch1', '1.1.1.1', 'test');
  BEGIN
    perform admin_auth_success(a, 100, 'th2', 'ch2', null, null);
    RAISE EXCEPTION '069: ayni TOTP adimi ikinci kez gecmemeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'totp_reused:%' THEN RAISE; END IF;
  END;
  s := admin_session_check('th1');
  IF s ->> 'role' <> 'owner' OR NOT (s ->> 'reauth_fresh')::boolean THEN RAISE EXCEPTION '069: oturum: %', s; END IF;
  update admin_sessions set reauth_at = now() - interval '6 minutes' where token_hash = 'th1';
  IF (admin_session_check('th1') ->> 'reauth_fresh')::boolean THEN RAISE EXCEPTION '069: 5 dk sonra yeniden dogrulama gerekli'; END IF;
  BEGIN
    perform admin_session_reauth('th1', 100);
    RAISE EXCEPTION '069: yeniden dogrulamada eski kod gecmemeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'totp_reused:%' THEN RAISE; END IF;
  END;
  perform admin_session_reauth('th1', 101);
  IF NOT (admin_session_check('th1') ->> 'reauth_fresh')::boolean THEN RAISE EXCEPTION '069: yeniden dogrulama'; END IF;
  -- Bosta kalma ve mutlak omur
  update admin_sessions set last_seen_at = now() - interval '16 minutes' where token_hash = 'th1';
  IF admin_session_check('th1') IS NOT NULL THEN RAISE EXCEPTION '069: 15 dk bosta oturum duser'; END IF;
  update admin_sessions set last_seen_at = now(), expires_at = now() - interval '1 second' where token_hash = 'th1';
  IF admin_session_check('th1') IS NOT NULL THEN RAISE EXCEPTION '069: mutlak omur'; END IF;
  update admin_sessions set expires_at = now() + interval '1 hour' where token_hash = 'th1';
  perform admin_session_revoke('th1');
  IF admin_session_check('th1') IS NOT NULL THEN RAISE EXCEPTION '069: cikis'; END IF;

  -- ---------- KILIT ----------
  FOR i IN 1..4 LOOP perform admin_auth_fail('izleyici', '2.2.2.2'); END LOOP;
  IF (admin_auth_lookup('izleyici') ->> 'locked')::boolean THEN RAISE EXCEPTION '069: 4 denemede kilit yok'; END IF;
  perform admin_auth_fail('izleyici', '2.2.2.2');
  IF NOT (admin_auth_lookup('izleyici') ->> 'locked')::boolean THEN RAISE EXCEPTION '069: 5 denemede kilit'; END IF;
  BEGIN
    perform admin_auth_success(b, 500, 'th-k', 'c', null, null);
    RAISE EXCEPTION '069: kilitli hesap giremez';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;
  perform admin_auth_fail('olmayan', null);  -- hata vermez
  perform admin_unlock(a, 'izleyici', 'kilit acma');
  perform admin_auth_success(b, 501, 'th-b', 'c', null, null);

  -- ---------- ROL ----------
  BEGIN
    perform admin_set_role(b, 'patron', 'viewer', 'yetkisiz');
    RAISE EXCEPTION '069: viewer rol degistiremez';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;
  BEGIN
    perform admin_set_role(a, 'patron', 'viewer', 'kendini dusur');
    RAISE EXCEPTION '069: son owner kaldirilamaz';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'last_owner:%' THEN RAISE; END IF;
  END;
  perform admin_set_role(a, 'izleyici', 'operator', 'yukselt');
  IF admin_session_check('th-b') IS NOT NULL THEN RAISE EXCEPTION '069: rol degisince oturum duser'; END IF;
  perform admin_set_role(a, 'izleyici', null, 'geri al');
  IF admin_auth_lookup('izleyici') IS NOT NULL THEN RAISE EXCEPTION '069: rolu alinan giremez'; END IF;

  -- ---------- LISTELER ----------
  perform purchase_grant_verified(a, 'android', 'gems_starter_100', 'GPA.069', 'h069', 'sandbox', 'purchased');
  perform purchase_refund('android', 'GPA.069', 'refunded', 'test');
  perform purchase_record_failure(a, 'android', 'GPA.BAD', 'invalid_receipt');
  FOREACH v_kaynak IN ARRAY ARRAY['purchases','refunds','errors','ad_sessions','audit','products','offers','seasons','segments','admins'] LOOP
    r := admin_list(a, v_kaynak, '{}', 1, 5);
    IF r -> 'rows' IS NULL OR (r ->> 'total')::int < 0 THEN RAISE EXCEPTION '069: liste %: %', v_kaynak, r; END IF;
    perform admin_list(a, v_kaynak, '{"q": "x", "status": "yok", "from": "2020-01-01"}', 2, 5);
  END LOOP;
  r := admin_list(a, 'purchases', '{"q": "GPA.069"}', 1, 5);
  IF (r ->> 'total')::int <> 1 OR r -> 'rows' -> 0 ->> 'status' <> 'refunded' OR (r -> 'rows' -> 0) ? 'purchase_token_hash' THEN
    RAISE EXCEPTION '069: satin alma araması: %', r;
  END IF;
  IF (admin_list(a, 'errors', '{"q": "GPA.BAD"}') ->> 'total')::int < 1 THEN RAISE EXCEPTION '069: hata kaydi listede'; END IF;
  r := admin_list(a, 'products', '{}', 1, 2);
  IF jsonb_array_length(r -> 'rows') <> 2 OR (r ->> 'total')::int < 5 THEN RAISE EXCEPTION '069: sayfalama: %', r; END IF;
  -- Enjeksiyon denemesi yalniz metindir
  IF (admin_list(a, 'purchases', jsonb_build_object('q', ''' or 1=1 --')) ->> 'total')::int <> 0 THEN
    RAISE EXCEPTION '069: enjeksiyon';
  END IF;
  BEGIN
    perform admin_list(a, 'users', '{}');
    RAISE EXCEPTION '069: bilinmeyen liste reddedilmeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_resource:%' THEN RAISE; END IF;
  END;
  perform admin_credential_set('dbtest_2', 'izleyici', 'hash-b', 'enc-b', 'viewer', 'cli');
  BEGIN
    perform admin_list(b, 'admins', '{}');
    RAISE EXCEPTION '069: yonetici listesi yalniz owner';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;
END
$test$;
ROLLBACK;
