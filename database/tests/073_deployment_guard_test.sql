-- 073: test saglayici korumasi (geri alinan islem)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  v_hata text;
BEGIN
  update app_environment set stage = 'unset' where stage <> 'production';
  IF test_providers_permitted() THEN RAISE EXCEPTION '073: varsayilan kapali olmali'; END IF;
  BEGIN
    insert into purchase_transactions (user_id, product_id, platform, store_transaction_id, environment, status, contents)
    values (a, 'gems_starter_100', 'android', 'TEST.073', 'test', 'granted', '{}');
    RAISE EXCEPTION '073: damgasiz veritabaninda test satin alma yazilmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'test_purchase_forbidden:%' THEN RAISE; END IF;
  END;
  -- Sandbox (gercek magaza testi) her veritabaninda yazilabilir
  insert into purchase_transactions (user_id, product_id, platform, store_transaction_id, environment, status, contents)
  values (a, 'gems_starter_100', 'android', 'GPA.073S', 'sandbox', 'granted', '{}');

  update app_environment set stage = 'staging';
  IF NOT test_providers_permitted() THEN RAISE EXCEPTION '073: staging izinli olmali'; END IF;
  insert into purchase_transactions (user_id, product_id, platform, store_transaction_id, environment, status, contents)
  values (a, 'gems_starter_100', 'android', 'TEST.073b', 'test', 'granted', '{}');

  -- Gercek satin alma varsa test asamasina alinamaz
  update app_environment set stage = 'unset';
  insert into purchase_transactions (user_id, product_id, platform, store_transaction_id, environment, status, contents)
  values (a, 'gems_starter_100', 'android', 'GPA.073P', 'production', 'granted', '{}');
  BEGIN
    update app_environment set stage = 'staging';
    RAISE EXCEPTION '073: gercek satisli veritabani staging olmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'environment_locked:%' THEN RAISE; END IF;
  END;

  update app_environment set stage = 'production';
  FOR v_hata IN SELECT unnest(array['unset', 'local', 'staging']) LOOP
    BEGIN
      update app_environment set stage = v_hata;
      RAISE EXCEPTION '073: uretim damgasi geri alinmamali';
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM NOT LIKE 'environment_locked:%' THEN RAISE; END IF;
    END;
  END LOOP;
  BEGIN
    delete from app_environment;
    RAISE EXCEPTION '073: damga silinmemeli';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'environment_locked:%' THEN RAISE; END IF;
  END;
END
$test$;
ROLLBACK;
