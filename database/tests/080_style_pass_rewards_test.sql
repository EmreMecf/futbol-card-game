-- 080: free Pass style bonuses, existing rewards preserved, repeat safe.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username='dbtest_1');
  s seasons%rowtype;
  r jsonb;
  k jsonb;
  prior int;
  c int;
  g int;
BEGIN
  insert into economy_config_versions(kind,version,payload,note)
  values ('feature_flags',996,'{"economy_v2_enabled":true}','080 test');
  update seasons set ends_at=now()-interval '2 seconds',starts_at=now()-interval '30 days' where ends_at>now();
  s:=_current_season();
  IF (select count(*) from season_tiers where season_id=s.id and track='free'
    and reward->>'bonus_style_points'='30')<>5
    OR EXISTS(select 1 from season_tiers where season_id=s.id and track='premium' and reward ? 'bonus_style_points')
    THEN RAISE EXCEPTION '080 incorrect bonus schedule'; END IF;
  k:=economy_config('season_rules');
  perform dev_season_add_xp(a,10*(k->>'xp_per_tier')::int);
  select style_points,coins,gems into prior,c,g from users where id=a;
  r:=claim_season_reward(a,10,'free');
  IF (r->>'bonus_style_points')::int IS DISTINCT FROM 30
    OR (select style_points from users where id=a)<>prior+30
    THEN RAISE EXCEPTION '080 style grant missing: %',r; END IF;
  IF (r->'reward'->>'type') IS DISTINCT FROM
    (select reward->>'type' from season_tiers where season_id=s.id and tier=10 and track='free')
    THEN RAISE EXCEPTION '080 base reward replaced'; END IF;
  perform claim_season_reward(a,10,'free');
  IF (select style_points from users where id=a)<>prior+30
    THEN RAISE EXCEPTION '080 duplicate bonus'; END IF;
  IF (select count(*) from cosmetic_offers where item_slug between 'avatar_06' and 'avatar_10' and price_style=200)<>5
    OR (select count(*) from cosmetic_offers where item_slug between 'avatar_11' and 'avatar_15' and price_style=400)<>5
    THEN RAISE EXCEPTION '080 avatar style prices'; END IF;
  update users set style_points=200 where id=a;
  perform set_monetization_config(jsonb_build_object('monetization_enabled',true,'cosmetic_shop_enabled',true,
    'whitelist',jsonb_build_array(a::text)),'dbtest','080 style redemption');
  select coins,gems into c,g from users where id=a;
  perform buy_cosmetic_with_style(a,'offer_avatar_06','android','1.0.0','080-style-avatar');
  IF _item_qty(a,'avatar_06')<>1 OR (select style_points from users where id=a)<>0
    OR EXISTS(select 1 from users where id=a and (coins<>c or gems<>g))
    THEN RAISE EXCEPTION '080 style redemption invalid'; END IF;
  RAISE NOTICE '080 OK: free pass bonuses, replay, style-only redemption';
END
$test$;
ROLLBACK;
