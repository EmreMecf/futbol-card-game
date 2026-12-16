-- 086: cesitli sezon yolu (surum 3), premium satis kapisi, premium iadesinde
-- altin / sandik / esya geri alma ve iade geri almada yalniz alinan kadar verme
BEGIN;
DO $test$
DECLARE
  b uuid := (select id from users where username = 'dbtest_2');
  k jsonb;
  s seasons%rowtype;
  r jsonb;
  v_coins int;
  v_chest uuid;
  v_joker int;
  v_ref int;
BEGIN
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', 993, '{"economy_v2_enabled": true}', 'test');
  -- Yeni sezon surum 3 ile olussun
  update seasons set ends_at = now() - interval '1 second', starts_at = least(starts_at, now() - interval '2 seconds')
  where ends_at > now();
  k := economy_config('season_rules');
  IF economy_config_version('season_rules') < 3 THEN RAISE EXCEPTION '086: surum 3 etkin olmali'; END IF;
  s := _current_season();

  -- ---------- Kademeler: 50 + 50, premium cesitli ----------
  IF (select count(*) from season_tiers where season_id = s.id) <> 100 THEN
    RAISE EXCEPTION '086: 100 kademe satiri beklenir';
  END IF;
  IF (select count(distinct reward ->> 'type') from season_tiers where season_id = s.id and track = 'premium') < 4 THEN
    RAISE EXCEPTION '086: premium yol en az 4 odul turu icermeli';
  END IF;
  IF (select coalesce(sum((reward ->> 'amount')::int), 0) from season_tiers
      where season_id = s.id and track = 'premium' and reward ->> 'type' = 'paid_gems') <> 150 THEN
    RAISE EXCEPTION '086: premium yol toplam 150 elmas vermeli';
  END IF;
  -- Satis kapisi: guclu odul olsa da acik
  IF NOT _season_premium_power_free(s.id) THEN RAISE EXCEPTION '086: premium satisi acik olmali'; END IF;

  -- ---------- Premium al, 12 kademe premium odulunu topla ----------
  update product_catalog set status = 'active' where id = 'season_pass_premium';
  perform set_monetization_config(jsonb_build_object('monetization_enabled', true, 'iap_enabled', true,
    'premium_season_pass_enabled', true, 'whitelist', jsonb_build_array(b::text)), 'dbtest', '086 testi');
  update users set gems = 0, paid_gems = 0, paid_gems_debt = 0 where id = b;
  perform dev_season_add_xp(b, 12 * (k ->> 'xp_per_tier')::int);
  r := purchase_grant_verified(b, 'android', 'season_pass_premium', 'GPA.086', 'h086', 'sandbox', 'purchased');
  IF r ->> 'status' <> 'granted' THEN RAISE EXCEPTION '086: premium acilmali: %', r; END IF;
  v_coins := (select coins from users where id = b);
  v_joker := _item_qty(b, 'joker_diamond');
  perform claim_season_reward(b, t, 'premium') from generate_series(1, 12) t
  where not exists (select 1 from season_claims c where c.user_id = b and c.season_id = s.id
                    and c.tier = t and c.track = 'premium');
  IF (select count(*) from season_claims where user_id = b and season_id = s.id and track = 'premium') <> 12 THEN
    RAISE EXCEPTION '086: 12 premium talep beklenir';
  END IF;
  -- Kademe 2/5/8 altin (3 x 195), 3 ve 12 altin sandik, 6 joker x2
  IF (select coins from users where id = b) - v_coins <> 585 THEN
    RAISE EXCEPTION '086: premium altin 585 olmali, gelen %', (select coins from users where id = b) - v_coins;
  END IF;
  IF _item_qty(b, 'joker_diamond') - v_joker <> 2 THEN RAISE EXCEPTION '086: joker verilmeli'; END IF;
  IF (select count(*) from user_chests where user_id = b and source_type = 'season_tier'
      and source_id like replace(s.id::text, ':', '_') || '%premium') <> 2 THEN
    RAISE EXCEPTION '086: 2 premium sandik beklenir';
  END IF;

  -- Kademe 12'nin sandigini ac: geri alinamaz olmali
  select (result ->> 'chest_id')::uuid into v_chest from season_claims
  where user_id = b and season_id = s.id and tier = 12 and track = 'premium';
  update user_chests set status = 'opened', opened_at = now() where id = v_chest;
  -- Altinin bir kismini harca, jokeri 1'e indir
  update users set coins = v_coins + 200 where id = b;
  perform _item_take(b, 'joker_diamond', 1 + v_joker);

  -- ---------- Iade ----------
  r := purchase_refund('android', 'GPA.086', 'refunded', 'test');
  IF NOT exists (select 1 from user_seasons where user_id = b and season_id = s.id and not premium) THEN
    RAISE EXCEPTION '086: premium kapanmali';
  END IF;
  -- Altin: elde kalan 200 + eski bakiye kadar alinir (en cok 585)
  v_ref := (select -sum(coins_delta) from economy_ledger where user_id = b and entry_type = 'purchase_refund');
  IF v_ref <> least(585, v_coins + 200) THEN RAISE EXCEPTION '086: altin iadesi %', v_ref; END IF;
  IF _item_qty(b, 'joker_diamond') <> 0 THEN RAISE EXCEPTION '086: kalan joker alinmali'; END IF;
  -- Acilmamis kademe 3 sandigi silinir, acilmis kademe 12 kalir
  IF exists (select 1 from user_chests c join season_claims sc on (sc.result ->> 'chest_id')::uuid = c.id
             where sc.user_id = b and sc.season_id = s.id and sc.tier = 3 and sc.track = 'premium') THEN
    RAISE EXCEPTION '086: acilmamis sandik silinmeli';
  END IF;
  IF NOT exists (select 1 from user_chests where id = v_chest) THEN RAISE EXCEPTION '086: acilmis sandik kalmali'; END IF;
  IF NOT exists (select 1 from purchase_verification_events where store_transaction_id = 'GPA.086'
                 and event = 'refund_chest_opened') THEN
    RAISE EXCEPTION '086: acilmis sandik kayda gecmeli';
  END IF;

  -- ---------- Iade geri alindi: alinan kadar geri ----------
  v_coins := (select coins from users where id = b);
  r := purchase_reinstate('android', 'GPA.086', 'test');
  IF (select coins from users where id = b) - v_coins <> v_ref THEN RAISE EXCEPTION '086: altin geri verilmeli'; END IF;
  IF _item_qty(b, 'joker_diamond') <> 1 THEN RAISE EXCEPTION '086: yalniz alinan 1 joker donmeli'; END IF;
  IF NOT exists (select 1 from user_chests c join season_claims sc on (sc.result ->> 'chest_id')::uuid = c.id
                 where sc.user_id = b and sc.season_id = s.id and sc.tier = 3 and sc.track = 'premium'
                   and c.status <> 'opened') THEN
    RAISE EXCEPTION '086: silinen sandik geri verilmeli';
  END IF;
  IF exists (select 1 from season_claims where user_id = b and season_id = s.id and result ? 'refund_coins') THEN
    RAISE EXCEPTION '086: iade notlari temizlenmeli';
  END IF;

  -- Ikinci iade yeniden calisir
  r := purchase_refund('android', 'GPA.086', 'refunded', 'test2');
  IF _item_qty(b, 'joker_diamond') <> 0 THEN RAISE EXCEPTION '086: ikinci iade jokeri almali'; END IF;
END
$test$;
ROLLBACK;
