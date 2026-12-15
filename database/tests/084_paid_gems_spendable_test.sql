-- 084: satin alinan elmas sandik ve altinda da harcanir (once ucretsiz, sonra ucretli)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  v_chest uuid;
  v_cost int;
  v_altin int;
  v_coins int;
  r jsonb;
  v_hata text;
BEGIN
  -- ---------- Sandik: 5 ucretsiz + kalani ucretliden ----------
  update users set gems = 5, paid_gems = 200, paid_gems_debt = 0 where id = a;
  insert into user_chests (user_id, chest_type, rules_version, source_type, source_id, status, location, slot_no)
  values (a, 'gold', (select max(version) from economy_config_versions where kind = 'chest_rules'),
          'test', 'gem-084', 'sealed', 'slot',
          (select x from generate_series(1, 4) x
           where x not in (select slot_no from user_chests where user_id = a and location = 'slot'
                           and status in ('sealed', 'unlocking') and slot_no is not null)
           limit 1))
  returning id into v_chest;
  v_cost := gem_open_cost((select c from user_chests c where id = v_chest));
  IF v_cost <= 5 THEN RAISE EXCEPTION '084: test icin bedel 5ten buyuk olmali (%)', v_cost; END IF;
  r := open_chest_with_gems(a, v_chest, v_cost);
  IF (r ->> 'gems_spent')::int <> v_cost THEN RAISE EXCEPTION '084: sandik acilmali: %', r; END IF;
  -- Sandiktan cikan elmas ucretsiz cuzdana eklenir; ucretliden yalniz eksik kisim duser
  IF (select paid_gems from users where id = a) <> 200 - (v_cost - 5) THEN
    RAISE EXCEPTION '084: ucretliden % dusmeli, kalan %', v_cost - 5, (select paid_gems from users where id = a);
  END IF;
  IF (select gems from users where id = a) <> coalesce((r ->> 'gems')::int, 0) THEN
    RAISE EXCEPTION '084: ucretsiz elmas once bitmeli';
  END IF;
  IF NOT exists (select 1 from gem_ledger where idempotency_key = 'gem_open:' || v_chest || ':paid'
                 and currency = 'paid' and delta = -(v_cost - 5)) THEN
    RAISE EXCEPTION '084: ucretli harcama defterde ayri satir olmali';
  END IF;

  -- ---------- Altin takasi yalniz ucretli elmasla ----------
  update users set gems = 0, paid_gems = 200 where id = a;
  select (x ->> 'gems')::int, (x ->> 'coins')::int into v_altin, v_coins
  from jsonb_array_elements(_gem_rules() -> 'exchange') x where x ->> 'slug' = 'gold_small';
  r := buy_coins_with_gems(a, 'gold_small', '084-altin');
  IF (select paid_gems from users where id = a) <> 200 - v_altin OR (r ->> 'coins')::int <> v_coins THEN
    RAISE EXCEPTION '084: altin ucretli elmasla alinmali: %', r;
  END IF;
  -- Tekrar: ikinci kez dusmez
  r := buy_coins_with_gems(a, 'gold_small', '084-altin');
  IF (select paid_gems from users where id = a) <> 200 - v_altin THEN RAISE EXCEPTION '084: tekrar etkisiz olmali'; END IF;

  -- ---------- Toplam yetmezse hic dusmez ----------
  BEGIN
    perform _gem_add(a, -100000, 'chest_instant_open', '084x', '084-asiri');
    RAISE EXCEPTION '084: asiri harcama kabul edildi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'not_enough_gems:%' THEN RAISE; END IF;
  END;
  IF (select paid_gems from users where id = a) <> 200 - v_altin THEN RAISE EXCEPTION '084: red bakiyeyi degistirmemeli'; END IF;

  -- ---------- Diger nedenler ucretliye dokunmaz ----------
  BEGIN
    perform _gem_add(a, -1, 'purchase_refund', '084y', '084-iade');
    RAISE EXCEPTION '084: iade dusumu ucretliden yapilmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'not_enough_gems:%' THEN RAISE; END IF;
  END;

  -- ---------- Durum: hepsi harcanabilir ----------
  r := gem_status(a);
  IF (r ->> 'spendable_gems')::int <> 200 - v_altin OR (r ->> 'cosmetic_only_gems')::int <> 0 THEN
    RAISE EXCEPTION '084: durum: %', r;
  END IF;
END
$test$;
ROLLBACK;
