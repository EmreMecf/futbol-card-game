-- 067: sezon kozmetik rotasyonu, bos odul telafisi, iade/gec alim/sezon sonu, deney limiti, analitik (geri alinir)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  k jsonb;
  s seasons%rowtype;
  s2 seasons%rowtype;
  r jsonb;
  e jsonb;
  v_t1 text;
  v_t1b text;
  v_dondu jsonb;
  v_stil int;
  v_sid uuid;
  i int;
  v_hata text;
BEGIN
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', 996, '{"economy_v2_enabled": true}', 'test');
  k := economy_config('season_rules');
  update users set created_at = now() - interval '3 days' where id in (a, b);

  -- ---------- ROTASYON: yeni sezon seti, suren sezon degismez ----------
  update seasons set ends_at = now() - interval '2 seconds', starts_at = now() - interval '30 days' where ends_at > now();
  s := _current_season();
  v_t1 := (select reward ->> 'slug' from season_tiers where season_id = s.id and track = 'premium' and tier = 1);
  IF v_t1 IS NULL OR NOT _season_premium_power_free(s.id) THEN RAISE EXCEPTION '067: yeni sezon gucsuz olmali'; END IF;
  select jsonb_agg(reward order by tier, track) into v_dondu from season_tiers where season_id = s.id;
  insert into season_cosmetic_overrides (season_number, tier1_slug, tier50_slug)
  values (s.number, 'frame_pass_jade', 'frame_pass_storm')
  on conflict (season_number) do update set tier1_slug = excluded.tier1_slug;
  IF (select jsonb_agg(reward order by tier, track) from season_tiers where season_id = s.id) <> v_dondu THEN
    RAISE EXCEPTION '067: suren sezonun tablosu degismemeli';
  END IF;
  BEGIN
    insert into season_cosmetic_overrides (season_number, tier1_slug, tier50_slug)
    values (999, 'chest_key', 'frame_pass_gold');
    RAISE EXCEPTION '067: kozmetik disi sezon odulu olmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_season_cosmetic:%' THEN RAISE; END IF;
  END;

  -- ---------- SAHIP OLUNAN KOZMETIK: telafi, bos odul yok ----------
  perform grant_item(a, v_t1, 1, 'test', 'x', '067-onceden');
  update product_catalog set status = 'active' where id = 'season_pass_premium';
  r := purchase_grant_verified(a, 'android', 'season_pass_premium', 'GPA.067S', 'h067s', 'sandbox', 'purchased');
  IF r ->> 'status' <> 'granted' THEN RAISE EXCEPTION '067: premium: %', r; END IF;
  perform dev_season_add_xp(a, 2 * (k ->> 'xp_per_tier')::int);
  v_stil := (select style_points from users where id = a);
  r := claim_season_reward(a, 1, 'premium');
  IF r -> 'reward' ->> 'type' <> 'style_points' OR (select style_points from users where id = a) <> v_stil + 100
     OR _item_qty(a, v_t1) <> 1 THEN
    RAISE EXCEPTION '067: sahip olunan cerceve yerine 100 stil puani: %', r;
  END IF;
  r := claim_season_reward(a, 1, 'premium');
  IF NOT coalesce((r ->> 'replay')::boolean, false) OR (select style_points from users where id = a) <> v_stil + 100 THEN
    RAISE EXCEPTION '067: telafi bir kez';
  END IF;
  perform purchase_refund('android', 'GPA.067S', 'refunded', 'test');
  IF (select style_points from users where id = a) <> v_stil THEN RAISE EXCEPTION '067: iade telafiyi de almali'; END IF;
  IF _item_qty(a, v_t1) <> 1 THEN RAISE EXCEPTION '067: onceden sahip olunan cerceve kalmali'; END IF;
  perform purchase_reinstate('android', 'GPA.067S', 'geri');
  IF (select style_points from users where id = a) <> v_stil + 100 THEN
    RAISE EXCEPTION '067: geri alma telafiyi geri vermeli';
  END IF;

  -- ---------- SEZON SONU: alinmamis premium otomatik; sonraki sezon farkli cerceve ----------
  update seasons set ends_at = now() - interval '1 second', starts_at = now() - interval '30 days' where id = s.id;
  perform close_due_seasons();
  IF (select count(*) from season_claims where user_id = a and season_id = s.id and track = 'premium') <> 2 THEN
    RAISE EXCEPTION '067: sezon sonu ulasilan premium otomatik verilmeli';
  END IF;
  s2 := _current_season();
  v_t1b := (select reward ->> 'slug' from season_tiers where season_id = s2.id and track = 'premium' and tier = 1);
  IF s2.id = s.id OR v_t1b = v_t1 THEN
    RAISE EXCEPTION '067: sonraki sezon farkli cerceve vermeli (% / %)', v_t1, v_t1b;
  END IF;
  IF _season_premium_owned(a, s2.id) THEN RAISE EXCEPTION '067: premium sonraki sezona tasinmamali'; END IF;
  -- Gec alim: odeme SUREN sezona baglanir
  r := purchase_grant_verified(b, 'android', 'season_pass_premium', 'GPA.067L', 'h067l', 'sandbox', 'purchased');
  IF (r -> 'contents' ->> 'season_id')::uuid <> s2.id THEN RAISE EXCEPTION '067: gec alim suren sezona: %', r; END IF;
  -- Sezon bittikten sonra gelen iade
  perform purchase_refund('android', 'GPA.067S', 'refunded', 'sezon sonrasi');
  IF _season_premium_owned(a, s.id) THEN RAISE EXCEPTION '067: kapanan sezonda da premium kalkmali'; END IF;

  -- ---------- DENEY: sunucu tarafi limit, tavani asamaz ----------
  perform set_monetization_config(jsonb_build_object('monetization_enabled', true, 'rewarded_ads_enabled', true,
    'daily_reward_ads_enabled', true, 'rollout_percent', 100, 'daily_rewarded_ad_limit', 3), 'dbtest', '067');
  insert into admin_users (user_id, role, granted_by) values (b, 'operator', 'dbtest')
  on conflict (user_id) do update set role = 'operator', revoked_at = null;
  BEGIN
    perform admin_create_experiment(b, 'asiri', '',
      '[{"name":"control","weight":50},{"name":"x","weight":50,"params":{"daily_rewarded_ad_limit":5}}]', 'asiri limit');
    RAISE EXCEPTION '067: 3 ustu limit reddedilmeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_experiment:%' THEN RAISE; END IF;
  END;
  perform admin_create_experiment(b, 'reklam_limiti', 'control / 2 / 3',
    '[{"name":"control","weight":0},{"name":"iki","weight":100,"params":{"daily_rewarded_ad_limit":2}},{"name":"uc","weight":0,"params":{"daily_rewarded_ad_limit":3}}]',
    'limit denemesi');
  perform admin_set_experiment_status(b, 'reklam_limiti', 'running', 'basla');
  e := ad_eligibility(a, 'daily_reward', 'android', '1.0.0');
  IF (e ->> 'global_limit')::int <> 2 OR (e ->> 'placement_limit')::int <> 2 THEN RAISE EXCEPTION '067: iki grubu: %', e; END IF;
  perform set_monetization_config('{"daily_rewarded_ad_limit": 1}', 'dbtest', 'tavan');
  IF (ad_eligibility(a, 'daily_reward', 'android', '1.0.0') ->> 'global_limit')::int <> 1 THEN
    RAISE EXCEPTION '067: deney genel limiti asmamali';
  END IF;
  perform set_monetization_config('{"daily_rewarded_ad_limit": 10}', 'dbtest', 'yuksek');
  perform experiment_variants_for(a);
  update experiment_assignments set variant = 'uc' where experiment_key = 'reklam_limiti' and user_id = a;
  IF _ad_global_limit(a) <> 3 THEN RAISE EXCEPTION '067: uc grubu 3: %', _ad_global_limit(a); END IF;
  -- Gercek oturumlarla: 3'ten fazla odul yok
  FOR i IN 1..3 LOOP
    v_sid := gen_random_uuid();
    insert into ad_sessions (id, user_id, placement, game_day, reward, status, expires_at)
    values (v_sid, a, 'daily_reward', game_day(), '{"type":"style_points","amount":10}', 'verifying', now() + interval '5 minutes');
    r := ad_ssv_grant('067-' || i, v_sid::text, a::text, 1, 'u', 1);
    IF r ->> 'outcome' <> 'granted' THEN RAISE EXCEPTION '067: % . odul verilmeli: %', i, r; END IF;
  END LOOP;
  v_sid := gen_random_uuid();
  insert into ad_sessions (id, user_id, placement, game_day, reward, status, expires_at)
  values (v_sid, a, 'daily_reward', game_day(), '{"type":"style_points","amount":10}', 'cancelled', now());
  r := ad_ssv_grant('067-4', v_sid::text, a::text, 1, 'u', 1);
  IF r ->> 'reason' <> 'daily_limit' THEN RAISE EXCEPTION '067: gec gelen 4. odul reddedilmeli: %', r; END IF;
  perform admin_set_experiment_status(b, 'reklam_limiti', 'stopped', 'bitti');
  -- 093: sabit tavan 3 yerine 10
  IF _ad_global_limit(a) <> 10 THEN RAISE EXCEPTION '067: deney yokken ayar gecerli (10)'; END IF;

  -- ---------- ANALITIK ----------
  r := admin_analytics(b, 30);
  IF r -> 'ads' ->> 'ecpm' IS NOT NULL OR r -> 'ads' ->> 'ad_revenue' IS NOT NULL THEN
    RAISE EXCEPTION '067: olmayan veri uydurulmamali';
  END IF;
  IF jsonb_array_length(r -> 'retention') <> 3 OR jsonb_array_length(r -> 'daily') <> 30 THEN
    RAISE EXCEPTION '067: analitik bicimi: %', r;
  END IF;
  perform purchase_grant_verified(a, 'ios', 'gems_starter_100', '670001', null, 'production', 'purchased', 40000000, 'TRY');
  r := admin_analytics(b, 30);
  IF (select (x ->> 'arppu_micros')::bigint from jsonb_array_elements(r -> 'monetization') x
      where x ->> 'currency' = 'TRY') IS DISTINCT FROM 40000000 THEN
    RAISE EXCEPTION '067: ARPPU: %', r -> 'monetization';
  END IF;
  r := admin_experiment_report(b, 'reklam_limiti');
  IF r -> 'verdicts' IS NULL OR jsonb_array_length(r -> 'variants') < 1 THEN RAISE EXCEPTION '067: rapor: %', r; END IF;
END
$test$;

-- Karar kurali: gelir artar, elde tutma duser -> basarisiz (sentetik kohort)
DO $karar$
DECLARE
  y uuid := (select id from users where username = 'dbtest_2');
  rakip uuid := (select id from users where username = 'dbtest_1');
  u uuid;
  r jsonb;
  i int;
  v_grup text;
BEGIN
  insert into admin_users (user_id, role, granted_by) values (y, 'viewer', 'dbtest')
  on conflict (user_id) do update set revoked_at = null;
  insert into monetization_experiments (key, variants, status, created_by, started_at)
  values ('karar_testi', '[{"name":"control","weight":50},{"name":"b","weight":50}]', 'running', 'test',
          now() - interval '10 days');
  FOR i IN 1..240 LOOP
    insert into users (email, password_hash, username, created_at)
    values ('k' || i || '@test.local', 'x', 'kk_' || i, now() - interval '10 days') returning id into u;
    v_grup := case when i <= 120 then 'control' else 'b' end;
    insert into experiment_assignments (experiment_key, user_id, variant, assigned_at)
    values ('karar_testi', u, v_grup, now() - interval '9 days');
    -- D1: kontrolde %50, b'de %25
    IF (v_grup = 'control' and i % 2 = 0) or (v_grup = 'b' and i % 4 = 0) THEN
      insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, created_at)
      values (u, rakip, u, u, 'finished', (current_date - 8) + interval '12 hours');
    END IF;
    IF v_grup = 'b' and i % 3 = 0 THEN
      insert into purchase_transactions (user_id, product_id, platform, store_transaction_id, environment, status,
                                         price_micros, currency)
      values (u, 'gems_starter_100', 'ios', 'karar-' || i, 'production', 'granted', 40000000, 'TRY');
    END IF;
  END LOOP;
  r := admin_experiment_report(y, 'karar_testi');
  IF (select x ->> 'verdict' from jsonb_array_elements(r -> 'verdicts') x where x ->> 'variant' = 'b')
     IS DISTINCT FROM 'failed_retention_down' THEN
    RAISE EXCEPTION '067: gelir artip elde tutma duserse basarisiz: %', r;
  END IF;
END
$karar$;
ROLLBACK;
