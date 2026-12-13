-- 079: canonical wallet, migration conservation, spend limits, refunds, replay.
-- 081 ile: satin alinan elmas yalniz kozmetikte; bu yuzden a ucretsiz 200 elmasla baslar.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username='dbtest_1');
  b uuid := (select id from users where username='dbtest_2');
  r jsonb;
  k bigint;
  balance int;
BEGIN
  update users set gems=200,paid_gems=2900,paid_gems_debt=0 where id=a;
  update users set gems=5,paid_gems=7,paid_gems_debt=3 where id=b;
  select sum(gems::bigint+paid_gems) into k from users;
  IF NOT enable_unified_gem_wallet() THEN RAISE EXCEPTION '079 activation'; END IF;
  IF (select sum(gems::bigint+paid_gems) from users)<>k
      OR EXISTS(select 1 from users where paid_gems<>0)
      OR (select gems from users where id=a)<>3100
      OR (select gems from users where id=b)<>12
      OR (select paid_gems_debt from users where id=b)<>3
  THEN RAISE EXCEPTION '079 balance migration lost value'; END IF;
  IF enable_unified_gem_wallet() OR (select gems from users where id=a)<>3100
  THEN RAISE EXCEPTION '079 duplicate activation'; END IF;
  IF (select sum(delta) from gem_ledger where reason='wallet_merge')<>0
  THEN RAISE EXCEPTION '079 transfer not balanced'; END IF;

  perform set_monetization_config(jsonb_build_object('monetization_enabled',true,'iap_enabled',true,
    'gem_packs_enabled',true,'cosmetic_shop_enabled',true,'whitelist',jsonb_build_array(a::text)),
    'dbtest','079 unified wallet');
  update product_catalog set status='active' where id='gems_starter_100';
  r:=purchase_grant_verified(a,'android','gems_starter_100','079.GPA1','079hash1','sandbox','purchased');
  IF r->>'status'<>'granted' OR (select gems from users where id=a)<>3200
  THEN RAISE EXCEPTION '079 store credit: %',r; END IF;
  perform purchase_grant_verified(a,'android','gems_starter_100','079.GPA1','079hash1','sandbox','purchased');
  IF (select gems from users where id=a)<>3200 THEN RAISE EXCEPTION '079 purchase replay'; END IF;

  r:=buy_coins_with_gems(a,'gold_large','079-exchange-1');
  IF (r->>'gems_after')::int<>3080 THEN RAISE EXCEPTION '079 unified gold spend: %',r; END IF;
  perform buy_coins_with_gems(a,'gold_large','079-exchange-1');
  IF (select gems from users where id=a)<>3080 THEN RAISE EXCEPTION '079 exchange replay'; END IF;
  BEGIN
    perform buy_coins_with_gems(a,'gold_small','079-exchange-2');
    RAISE EXCEPTION '079 exchange limit not enforced';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'daily_limit:%' THEN RAISE; END IF;
  END;
  perform _gem_add(a,-10,'chest_instant_open','079c1','079-chest-1');
  perform _gem_add(a,-10,'chest_instant_open','079c2','079-chest-2');
  BEGIN
    perform _gem_add(a,-10,'chest_instant_open','079c3','079-chest-3');
    RAISE EXCEPTION '079 chest limit not enforced';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'daily_limit:%' THEN RAISE; END IF;
  END;
  perform _gem_add(a,5,'chest','079earn','079-earn');
  IF (select gems from users where id=a)<>3065 THEN RAISE EXCEPTION '079 earn balance'; END IF;
  r:=buy_cosmetic(a,'offer_avatar_06','android','1.0.0','079-cosmetic');
  IF _item_qty(a,'avatar_06')<>1 OR (select gems from users where id=a)<>2965
  THEN RAISE EXCEPTION '079 cosmetic spend: %',r; END IF;
  perform purchase_refund('android','079.GPA1','refunded','079 test');
  IF (select gems from users where id=a)<>2865 THEN RAISE EXCEPTION '079 refund'; END IF;
  perform purchase_refund('android','079.GPA1','refunded','079 replay');
  IF (select gems from users where id=a)<>2865 THEN RAISE EXCEPTION '079 refund replay'; END IF;

  perform _paid_gem_add(b,-20,'purchase_refund','079','079-debt',true);
  IF (select gems from users where id=b)<>0 OR (select paid_gems_debt from users where id=b)<>11
  THEN RAISE EXCEPTION '079 refund debt'; END IF;
  perform _paid_gem_add(b,20,'purchase','079','079-debt-repay');
  IF (select gems from users where id=b)<>9 OR (select paid_gems_debt from users where id=b)<>0
  THEN RAISE EXCEPTION '079 debt repayment'; END IF;
  r:=gem_status(a);
  IF (r->>'gems')::int<>2865 OR (r->>'paid_gems')::int<>0 OR r->>'unified_wallet'<>'true'
  THEN RAISE EXCEPTION '079 canonical status: %',r; END IF;
  RAISE NOTICE '079 OK: migration, purchase, replay, limits, cosmetics, refunds, debt';
END
$test$;
ROLLBACK;
