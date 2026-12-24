-- 090: yeni oyuncu hunisi (kayit platformu/dili, adimlar, ulke kirilimi)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  c uuid;
  r jsonb;
  g jsonb;
  v_hata text;
BEGIN
  -- Yetkisiz okuyamaz
  BEGIN
    perform admin_funnel(b, 30);
    RAISE EXCEPTION '090: yetkisiz huni';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;

  insert into admin_users (user_id, role, granted_by) values (a, 'viewer', 'test')
  on conflict (user_id) do update set role = 'viewer', revoked_at = null;

  -- Gecersiz platform ve dil reddedilir
  BEGIN
    insert into users (email, password_hash, username, signup_platform) values ('h1@test.local', 'x', 'dbtest_h1', 'windows');
    RAISE EXCEPTION '090: gecersiz platform kabul edildi';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    insert into users (email, password_hash, username, signup_locale) values ('h2@test.local', 'x', 'dbtest_h2', 'tr_TR; drop');
    RAISE EXCEPTION '090: gecersiz dil kabul edildi';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  -- Brezilyali Android oyuncusu: akademiyi bitirdi, paket acti
  insert into users (email, password_hash, username, signup_platform, signup_locale)
  values ('br@test.local', 'x', 'dbtest_br', 'android', 'pt-BR') returning id into c;
  update user_academy set step = -1 where user_id = c;
  insert into pack_openings (user_id, pack_slug, card_ids, tiers, coins_spent) values (c, 'standard', '{}', '{}', 500);
  -- Turk iOS oyuncusu (yalniz dil, bolge yok) ve silinmis hesap (sayilmaz)
  insert into users (email, password_hash, username, signup_platform, signup_locale)
  values ('tr@test.local', 'x', 'dbtest_tr', 'ios', 'tr');
  insert into users (email, password_hash, username, signup_platform, signup_locale, deleted_at)
  values ('sil@test.local', 'x', 'dbtest_sil', 'ios', 'de-DE', now());

  r := admin_funnel(a, 30);
  IF jsonb_array_length(r -> 'steps') <> 6 THEN RAISE EXCEPTION '090: adim listesi %', r -> 'steps'; END IF;
  IF (r -> 'total' ->> 'registered')::int <> (select count(*) from users where not is_bot and deleted_at is null
      and created_at::date >= current_date - 29) THEN
    RAISE EXCEPTION '090: toplam kayit %', r -> 'total';
  END IF;

  select x into g from jsonb_array_elements(r -> 'by_country') x where x ->> 'grup' = 'BR';
  IF g IS NULL OR (g ->> 'registered')::int <> 1 OR (g ->> 'academy_done')::int <> 1 OR (g ->> 'first_pack')::int <> 1
     OR (g ->> 'first_match')::int <> 0 THEN
    RAISE EXCEPTION '090: BR satiri %', g;
  END IF;
  IF NOT exists (select 1 from jsonb_array_elements(r -> 'by_country') x where x ->> 'grup' = 'tr') THEN
    RAISE EXCEPTION '090: bolgesiz dil ayri grup olmali %', r -> 'by_country';
  END IF;
  IF exists (select 1 from jsonb_array_elements(r -> 'by_country') x where x ->> 'grup' = 'DE') THEN
    RAISE EXCEPTION '090: silinmis hesap sayildi';
  END IF;
  IF NOT exists (select 1 from jsonb_array_elements(r -> 'by_platform') x
                 where x ->> 'grup' = 'android' and (x ->> 'registered')::int >= 1) THEN
    RAISE EXCEPTION '090: platform kirilimi %', r -> 'by_platform';
  END IF;
  -- Bugun kayit olan D1 oranina girmez
  IF (g ->> 'd1_cohort')::int <> 0 THEN RAISE EXCEPTION '090: gunu dolmamis D1 kohortu'; END IF;

  -- Gun sinirlari
  IF (admin_funnel(a, 0) ->> 'days')::int <> 1 OR (admin_funnel(a, 999) ->> 'days')::int <> 180 THEN
    RAISE EXCEPTION '090: gun siniri';
  END IF;

  IF _signup_country('pt-BR') <> 'BR' OR _signup_country('zh-Hant-TW') <> 'TW' OR _signup_country('en') <> 'en'
     OR _signup_country(null) <> 'bilinmiyor' THEN
    RAISE EXCEPTION '090: ulke ayristirma';
  END IF;
  RAISE NOTICE '090 GECTI';
END
$test$;
ROLLBACK;
