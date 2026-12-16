-- 083: sezon yolu elmasi ucretsiz elmas; sandikta harcanir, iade/geri alma, eski kayit cevirme
BEGIN;
-- 086: bu test 063/083 kuralini (surum 2) dener; surum 2'nin kopyasi bu islemde en yeni
insert into economy_config_versions (kind, version, payload, note)
select 'season_rules', 990, payload, 'test: surum 2 kopyasi' from economy_config_versions
where kind = 'season_rules' and version = 2;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  k jsonb;
  s seasons%rowtype;
  r jsonb;
  v_chest uuid;
  v_cost int;
  v_gems int;
  v_ref int;
BEGIN
  k := economy_config('season_rules');
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', 994, '{"economy_v2_enabled": true}', 'test');
  update seasons set ends_at = now() - interval '1 second', starts_at = least(starts_at, now() - interval '2 seconds')
  where ends_at > now();
  s := _current_season();
  update product_catalog set status = 'active' where id = 'season_pass_premium';
  perform set_monetization_config(jsonb_build_object('monetization_enabled', true, 'iap_enabled', true,
    'premium_season_pass_enabled', true, 'whitelist', jsonb_build_array(a::text, b::text)), 'dbtest', '083 testi');

  -- ---------- Sezon elmasi ucretsiz cuzdana gelir ----------
  update users set gems = 0, paid_gems = 0 where id = b;
  perform dev_season_add_xp(b, 12 * (k ->> 'xp_per_tier')::int);
  r := purchase_grant_verified(b, 'android', 'season_pass_premium', 'GPA.083', 'h083', 'sandbox', 'purchased');
  IF r ->> 'status' <> 'granted' THEN RAISE EXCEPTION '083: premium acilmali: %', r; END IF;
  -- Yalniz premium yolu al: ucretsiz yol odulleri hesabi karistirmasin
  perform claim_season_reward(b, t, 'premium') from generate_series(1, 12) t;
  IF (select paid_gems from users where id = b) <> 0 THEN RAISE EXCEPTION '083: sezon elmasi ucretli olmamali'; END IF;
  IF (select gems from users where id = b) <> 70 THEN
    RAISE EXCEPTION '083: premium yoldan 70 ucretsiz elmas beklenir, gelen %', (select gems from users where id = b);
  END IF;
  IF exists (select 1 from season_claims where user_id = b and season_id = s.id and track = 'premium'
             and reward ->> 'type' = 'paid_gems' and not result ? 'gems') THEN
    RAISE EXCEPTION '083: talep sonucu ucretsiz elmas olarak kaydedilmeli';
  END IF;

  -- ---------- Sandik sezon elmasiyla acilir ----------
  insert into user_chests (user_id, chest_type, rules_version, source_type, source_id, status, location, slot_no)
  values (b, 'bronze', (select max(version) from economy_config_versions where kind = 'chest_rules'),
          'test', 'gem-083', 'sealed', 'slot',
          (select x from generate_series(1, 4) x
           where x not in (select slot_no from user_chests where user_id = b and location = 'slot'
                           and status in ('sealed', 'unlocking') and slot_no is not null)
           limit 1))
  returning id into v_chest;
  v_cost := gem_open_cost((select c from user_chests c where id = v_chest));
  r := open_chest_with_gems(b, v_chest, v_cost);
  IF (r ->> 'gems_spent')::int <> v_cost THEN RAISE EXCEPTION '083: sandik sezon elmasiyla acilmali: %', r; END IF;

  -- ---------- Iade: harcanan geri alinamaz, kalan alinir ----------
  update users set gems = 10 where id = b;
  r := purchase_refund('android', 'GPA.083', 'refunded', 'test');
  IF (select gems from users where id = b) <> 0 OR (select paid_gems_debt from users where id = b) <> 0 THEN
    RAISE EXCEPTION '083: iadede kalan 10 elmas alinmali, borc yazilmamali: % / %',
      (select gems from users where id = b), (select paid_gems_debt from users where id = b);
  END IF;
  IF NOT exists (select 1 from purchase_verification_events where store_transaction_id = 'GPA.083'
                 and event = 'refund_season_gems_spent') THEN
    RAISE EXCEPTION '083: harcanmis sezon elmasi kayda gecmeli';
  END IF;
  v_ref := (select -sum(delta) from gem_ledger where user_id = b and reason = 'purchase_refund');
  IF v_ref <> 10 THEN RAISE EXCEPTION '083: iade defteri 10 olmali, %', v_ref; END IF;

  -- ---------- Iade geri alindi: alinan kadar geri verilir ----------
  r := purchase_reinstate('android', 'GPA.083', 'test');
  IF (select gems from users where id = b) <> 10 OR NOT _season_premium_owned(b, s.id) THEN
    RAISE EXCEPTION '083: geri almada 10 elmas ve premium donmeli, gelen %', (select gems from users where id = b);
  END IF;
  -- Ikinci iade de yeni anahtarla calisir
  r := purchase_refund('android', 'GPA.083', 'refunded', 'test2');
  IF (select gems from users where id = b) <> 0 THEN RAISE EXCEPTION '083: ikinci iade de almali'; END IF;

  -- ---------- Eski (ucretli verilmis) sezon elmasi cevrilir ----------
  v_gems := (select gems from users where id = a);
  update users set paid_gems = 25 where id = a;
  insert into season_claims (user_id, season_id, tier, track, reward, auto, result)
  values (a, s.id, 40, 'premium', '{"type": "paid_gems", "amount": 20}', false, '{"paid_gems": 20}'),
         (a, s.id, 41, 'premium', '{"type": "paid_gems", "amount": 5}', false, '{"paid_gems": 5}');
  -- Kozmetik alimiyla 5'i harcanmis olsun: yalniz kalan kadar cevrilir
  update users set paid_gems = 20 where id = a;
  IF season_paid_gems_to_free() < 1 THEN RAISE EXCEPTION '083: cevirme yapilmali'; END IF;
  IF (select paid_gems from users where id = a) <> 0 OR (select gems from users where id = a) <> v_gems + 20 THEN
    RAISE EXCEPTION '083: kalan 20 ucretli elmas ucretsize gecmeli: % / %',
      (select paid_gems from users where id = a), (select gems from users where id = a) - v_gems;
  END IF;
  IF exists (select 1 from season_claims where user_id = a and season_id = s.id and track = 'premium'
             and tier in (40, 41) and not result ? 'gems') THEN
    RAISE EXCEPTION '083: cevrilen talep isaretlenmeli';
  END IF;
  IF season_paid_gems_to_free() <> 0 OR (select gems from users where id = a) <> v_gems + 20 THEN
    RAISE EXCEPTION '083: tekrar calistirmak etkisiz olmali';
  END IF;
  -- Defter dengeli: ucretli -20, ucretsiz +20
  IF (select coalesce(sum(delta), 0) from gem_ledger where user_id = a and reason = 'season_gem_convert') <> 0 THEN
    RAISE EXCEPTION '083: cevirme defteri dengeli olmali';
  END IF;
END
$test$;
ROLLBACK;
