-- 081: tek cuzdanda satin alinan elmas yalniz kozmetikte harcanir.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username='dbtest_1');
  b uuid := (select id from users where username='dbtest_2');
  r jsonb;
  v_satir bigint;
BEGIN
  update users set gems=10,paid_gems=500,paid_gems_debt=0 where id=a;
  update users set gems=0,paid_gems=0,paid_gems_debt=0 where id=b;
  IF NOT enable_unified_gem_wallet() THEN RAISE EXCEPTION '081 activation'; END IF;
  IF (select gems from users where id=a)<>510 OR (select cosmetic_only_gems from users where id=a)<>500
  THEN RAISE EXCEPTION '081 merge must mark purchased gems cosmetic-only'; END IF;
  r:=gem_status(a);
  IF (r->>'gems')::int<>510 OR (r->>'spendable_gems')::int<>10 OR (r->>'cosmetic_only_gems')::int<>500
  THEN RAISE EXCEPTION '081 status: %',r; END IF;

  -- Altin takasi ve sandik acma satin alinan elmasa dokunamaz
  select count(*) into v_satir from gem_ledger where user_id=a;
  BEGIN
    perform buy_coins_with_gems(a,'gold_large','081-gold-1');
    RAISE EXCEPTION '081 gold exchange used purchased gems';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'paid_gems_cosmetic_only:%' THEN RAISE; END IF;
  END;
  BEGIN
    perform _gem_add(a,-20,'chest_instant_open','081c1','081-chest-1');
    RAISE EXCEPTION '081 chest open used purchased gems';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'paid_gems_cosmetic_only:%' THEN RAISE; END IF;
  END;
  BEGIN
    perform _gem_add(a,-600,'chest_instant_open','081c9','081-chest-9');
    RAISE EXCEPTION '081 overspend accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'not_enough_gems:%' THEN RAISE; END IF;
  END;
  IF (select gems from users where id=a)<>510 OR (select count(*) from gem_ledger where user_id=a)<>v_satir
  THEN RAISE EXCEPTION '081 rejected spend changed the wallet'; END IF;

  -- Ucretsiz kisim harcanabilir; satin alinan kisim yerinde kalir
  perform _gem_add(a,-10,'chest_instant_open','081c2','081-chest-2');
  IF (select gems from users where id=a)<>500 OR (select cosmetic_only_gems from users where id=a)<>500
  THEN RAISE EXCEPTION '081 free chest spend'; END IF;
  perform _gem_add(a,150,'chest','081earn','081-earn');
  r:=buy_coins_with_gems(a,'gold_large','081-gold-2');
  IF (r->>'gems_after')::int<>530 OR (select cosmetic_only_gems from users where id=a)<>500
  THEN RAISE EXCEPTION '081 free gold spend: %',r; END IF;

  -- Yeni satin alma kozmetik kismina eklenir
  perform set_monetization_config(jsonb_build_object('monetization_enabled',true,'iap_enabled',true,
    'gem_packs_enabled',true,'cosmetic_shop_enabled',true,'whitelist',jsonb_build_array(a::text)),
    'dbtest','081 cosmetic-only gems');
  update product_catalog set status='active' where id='gems_starter_100';
  r:=purchase_grant_verified(a,'android','gems_starter_100','081.GPA1','081hash1','sandbox','purchased');
  IF r->>'status'<>'granted' OR (select gems from users where id=a)<>630
      OR (select cosmetic_only_gems from users where id=a)<>600
  THEN RAISE EXCEPTION '081 purchase credit: %',r; END IF;

  -- Kozmetik once satin alinan kisimdan, iade de oradan duser
  r:=buy_cosmetic(a,'offer_avatar_06','android','1.0.0','081-cosmetic');
  IF (select gems from users where id=a)<>530 OR (select cosmetic_only_gems from users where id=a)<>500
  THEN RAISE EXCEPTION '081 cosmetic spend: %',r; END IF;
  perform purchase_refund('android','081.GPA1','refunded','081 test');
  IF (select gems from users where id=a)<>430 OR (select cosmetic_only_gems from users where id=a)<>400
  THEN RAISE EXCEPTION '081 refund'; END IF;

  -- Borc: iade bakiyeyi asarsa kozmetik kismi sifirlanir, borc kalir
  perform _paid_gem_add(b,50,'purchase','081','081-b-buy');
  perform _gem_add(b,30,'chest','081b','081-b-earn');
  IF (select cosmetic_only_gems from users where id=b)<>50 THEN RAISE EXCEPTION '081 b credit'; END IF;
  perform _paid_gem_add(b,-100,'purchase_refund','081','081-b-refund',true);
  IF (select gems from users where id=b)<>0 OR (select cosmetic_only_gems from users where id=b)<>0
      OR (select paid_gems_debt from users where id=b)<>20
  THEN RAISE EXCEPTION '081 refund to debt'; END IF;
  perform _paid_gem_add(b,25,'purchase','081','081-b-repay');
  IF (select gems from users where id=b)<>5 OR (select cosmetic_only_gems from users where id=b)<>5
      OR (select paid_gems_debt from users where id=b)<>0
  THEN RAISE EXCEPTION '081 debt repayment'; END IF;

  -- Defterden yeniden kurulum ayni sonucu verir (081 oncesi acilmis cuzdan)
  update users set cosmetic_only_gems=0 where id in (a,b);
  perform _rebuild_cosmetic_only_gems();
  IF (select cosmetic_only_gems from users where id=a)<>400 OR (select cosmetic_only_gems from users where id=b)<>5
  THEN RAISE EXCEPTION '081 ledger rebuild: a=% b=%',
    (select cosmetic_only_gems from users where id=a),(select cosmetic_only_gems from users where id=b); END IF;
  IF EXISTS (select 1 from users where cosmetic_only_gems<0 or cosmetic_only_gems>gems)
  THEN RAISE EXCEPTION '081 invariant'; END IF;
  RAISE NOTICE '081 OK: purchased gems are cosmetic-only in the unified wallet';
END
$test$;
ROLLBACK;
