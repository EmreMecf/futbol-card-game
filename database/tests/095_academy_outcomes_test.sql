-- 095: akademiden çıkış nedeni, tekilleştirme, eski istemci, huni
BEGIN;
-- 110 V2'yi açar; bu test kapalı hâlden başlar
INSERT INTO economy_config_versions (kind, version, payload, note)
SELECT 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"arena_hub_v1": false, "daily_match_v1": false,
  "match_series_v1": false, "weekend_cup_v1": false, "clubs_v1": false, "albums_v1": false, "friend_rematch_v1": false,
  "academy_v2": false, "turning_point_v1": false}'::jsonb, 'test: V2 kapali'
FROM economy_config_versions WHERE kind = 'feature_flags';
DO $test$
DECLARE
  yon uuid := (select id from users where username = 'dbtest_1');
  a uuid; b uuid; c uuid; d uuid; f uuid;
  e1 uuid := gen_random_uuid();
  r jsonb;
BEGIN
  insert into users(email,password_hash,username,signup_platform,signup_locale) values
    ('ak_a@test.local','x','dbtest_ak_a','ios','fi-FI') returning id into a;
  insert into users(email,password_hash,username,signup_platform,signup_locale) values
    ('ak_b@test.local','x','dbtest_ak_b','ios','fi-FI') returning id into b;
  insert into users(email,password_hash,username,signup_platform,signup_locale) values
    ('ak_c@test.local','x','dbtest_ak_c','ios','fi-FI') returning id into c;
  insert into users(email,password_hash,username) values ('ak_d@test.local','x','dbtest_ak_d') returning id into d;
  insert into users(email,password_hash,username) values ('ak_f@test.local','x','dbtest_ak_f') returning id into f;

  -- Analitiğe izin: a, b, c, f. d izin vermez.
  insert into user_privacy_consents(user_id, purpose, granted, policy_version, source, platform)
    select u, 'analytics', true, 'test', 'settings', 'ios' from unnest(array[a, b, c, f]) u;

  -- Anahtar varsayılan KAPALI
  IF academy_state(a) <> '{"step":0,"exit":null,"version":1}'::jsonb THEN RAISE EXCEPTION 'BASARISIZ ilk durum %', academy_state(a); END IF;

  -- Atlama; aynı olay çevrimdışı tekrar ve ikinci cihazdan gelir
  perform academy_event(a, e1, 'skipped', 2, true);
  perform academy_event(a, e1, 'skipped', 2, true);
  perform academy_event(a, gen_random_uuid(), 'skipped', 3, true);
  perform academy_save(a, -1);
  IF (select count(*) from academy_events where user_id = a) <> 1 THEN RAISE EXCEPTION 'BASARISIZ çift olay'; END IF;
  IF (select (first_exit, step) from user_academy where user_id = a) <> ('skipped'::text, -1) THEN RAISE EXCEPTION 'BASARISIZ atlama nedeni'; END IF;
  -- Sonradan tekrar oynayıp bitirse de ilk neden değişmez
  perform academy_event(a, gen_random_uuid(), 'replayed', 0, false);
  perform academy_event(a, gen_random_uuid(), 'replayed', 0, false);
  perform academy_event(a, gen_random_uuid(), 'completed', 17, true);
  IF (select first_exit from user_academy where user_id = a) <> 'skipped' THEN RAISE EXCEPTION 'BASARISIZ ilk neden değişti'; END IF;
  IF (select count(*) from academy_events where user_id = a and event = 'replayed') <> 1 THEN RAISE EXCEPTION 'BASARISIZ tekrar günde bir'; END IF;

  -- Bot maçına geçen: adım korunur, ders 5'ten sürebilir
  perform academy_save(b, 4);
  perform academy_event(b, gen_random_uuid(), 'core_completed', 4, false);
  IF (select first_exit from user_academy where user_id = b) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ çıkış olmayan olay çıkış sayıldı'; END IF;
  perform academy_event(b, gen_random_uuid(), 'bot_match', 4, true);
  perform academy_save(b, 5);
  IF (academy_state(b) - 'version') <> '{"step":5,"exit":"bot_match"}'::jsonb THEN RAISE EXCEPTION 'BASARISIZ bot %', academy_state(b); END IF;

  -- Ara veren: çıkmış sayılmaz; adım başına bir kez
  perform academy_event(c, gen_random_uuid(), 'paused', 1, false);
  perform academy_event(c, gen_random_uuid(), 'paused', 1, false);
  perform academy_event(c, gen_random_uuid(), 'paused', 2, false);
  IF (select count(*) from academy_events where user_id = c) <> 2 OR (select first_exit from user_academy where user_id = c) IS NOT NULL THEN
    RAISE EXCEPTION 'BASARISIZ ara verme'; END IF;

  -- Eski istemci: yalnız -1 gönderir
  perform academy_save(d, 3);
  IF academy_save(d, -1) <> -1 OR (select first_exit from user_academy where user_id = d) <> 'unknown' THEN RAISE EXCEPTION 'BASARISIZ eski istemci'; END IF;

  -- İzin vermeyenin adımları yazılmaz ama çıkış kaydı çalışır
  update user_academy set step = 0, first_exit = null, first_exit_at = null where user_id = d;
  perform academy_event(d, gen_random_uuid(), 'paused', 1, false);
  perform academy_event(d, gen_random_uuid(), 'skipped', 1, true);
  IF exists(select 1 from academy_events where user_id = d) THEN RAISE EXCEPTION 'BASARISIZ izinsiz olay yazıldı'; END IF;
  IF (select first_exit from user_academy where user_id = d) <> 'skipped' THEN RAISE EXCEPTION 'BASARISIZ izinsiz çıkış'; END IF;
  update user_academy set step = -1, first_exit = 'unknown' where user_id = d;

  -- Akademi kaydı olmayan eski hesap: olay yazılır, kayıt açılmaz
  delete from user_academy where user_id = f;
  perform academy_event(f, gen_random_uuid(), 'replayed', 0, false);
  perform academy_event(f, gen_random_uuid(), 'completed', 17, true);
  IF academy_state(f) ->> 'step' IS NOT NULL OR exists(select 1 from user_academy where user_id = f) THEN RAISE EXCEPTION 'BASARISIZ eski hesap kaydedildi'; END IF;

  -- Geçersiz olay
  FOR r IN select * from jsonb_array_elements('[["bitti",1,false],["paused",1,true],["skipped",18,true],["skipped",-1,true]]') LOOP
    BEGIN
      perform academy_event(b, gen_random_uuid(), r ->> 0, (r ->> 1)::int, (r ->> 2)::boolean);
      RAISE EXCEPTION 'BASARISIZ geçersiz olay kabul edildi %', r;
    EXCEPTION WHEN raise_exception THEN
      IF sqlerrm <> 'academy_invalid_event' THEN RAISE; END IF;
    END;
  END LOOP;

  -- Huni: nedenler ayrı, eski alan duruyor
  insert into admin_users (user_id, role, granted_by) values (yon, 'viewer', 'test')
  on conflict (user_id) do update set role = 'viewer', revoked_at = null;
  r := admin_funnel(yon, 30);
  IF (r -> 'academy' ->> 'skipped')::int <> (select count(*) from user_academy where first_exit = 'skipped')
     OR (r -> 'academy' ->> 'bot_match')::int < 1 OR (r -> 'academy' ->> 'unknown')::int < 1
     OR (r -> 'academy' ->> 'ever_completed')::int < 1 OR (r -> 'academy' ->> 'ever_paused')::int < 1 THEN
    RAISE EXCEPTION 'BASARISIZ huni %', r -> 'academy';
  END IF;
  IF (r -> 'academy' ->> 'enrolled')::int <> (select sum((r -> 'academy' ->> k)::int)
      from unnest(array['in_progress','skipped','bot_match','core_completed','completed','unknown']) k) THEN
    RAISE EXCEPTION 'BASARISIZ nedenler toplamı %', r -> 'academy';
  END IF;
  IF NOT exists (select 1 from jsonb_array_elements(r -> 'by_country') x
                 where x ->> 'grup' = 'FI' and (x ->> 'registered')::int = 3 and (x ->> 'academy_done')::int = 2) THEN
    RAISE EXCEPTION 'BASARISIZ ülke satırı %', r -> 'by_country';
  END IF;

  -- Deneme hesabı ölçüm dışı: yetki ister, denetime yazılır, sayılmaz
  BEGIN
    perform admin_set_metrics_excluded(yon, c, true, 'deneme hesabı');
    RAISE EXCEPTION 'BASARISIZ viewer işaretledi';
  EXCEPTION WHEN raise_exception THEN IF sqlerrm NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF; END;
  update admin_users set role = 'operator' where user_id = yon;
  perform admin_set_metrics_excluded(yon, c, true, 'deneme hesabı');
  IF (admin_player_detail(yon, c) -> 'player' ->> 'metrics_excluded')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'BASARISIZ ayrıntı'; END IF;
  IF (admin_funnel(yon, 30) -> 'academy' ->> 'enrolled')::int <> (r -> 'academy' ->> 'enrolled')::int - 1 THEN RAISE EXCEPTION 'BASARISIZ ölçüm dışı sayıldı'; END IF;
  perform admin_set_metrics_excluded(yon, c, false, 'geri al');

  -- İzin geri alınınca, süre dolunca ve hesap silinince olaylar silinir
  insert into user_privacy_consents(user_id, purpose, granted, policy_version, source, platform) values (c, 'analytics', false, 'test', 'settings', 'ios');
  IF exists(select 1 from academy_events where user_id = c) THEN RAISE EXCEPTION 'BASARISIZ izin geri alma'; END IF;
  update academy_events set created_at = now() - interval '181 days' where user_id = a and event = 'replayed';
  IF purge_behaviour_events() <> 1 THEN RAISE EXCEPTION 'BASARISIZ saklama süresi'; END IF;
  perform delete_account(a);
  IF exists(select 1 from academy_events where user_id = a) THEN RAISE EXCEPTION 'BASARISIZ hesap silme'; END IF;

  -- Anahtar açılınca sürüm 2
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"academy_v2":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF academy_state(b) ->> 'version' <> '2' THEN RAISE EXCEPTION 'BASARISIZ sürüm 2'; END IF;
  RAISE NOTICE '095 GECTI';
END
$test$;
ROLLBACK;
