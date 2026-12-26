-- 124: onaylanan paket oranları, değişmeyen kurallar ve gerçek çekiliş.
BEGIN;
DO $test$
DECLARE r record; n int; elmas int; efsane int; altin int; u uuid;
BEGIN
  FOR r IN SELECT * FROM (VALUES
    ('standard',85,5,1300,5,500), ('premium',420,30,3500,5,2500), ('squad',130,8,2200,11,4000),
    ('sbc_gold',500,30,9470,3,0), ('sbc_premium',1000,100,8900,5,0)) t(slug,elmas,efsane,altin,adet,fiyat) LOOP
    IF NOT EXISTS (select 1 from pack_types p where p.slug = r.slug and p.is_active and p.card_count = r.adet and p.price_coins = r.fiyat
        and (p.tier_weights ->> 'diamond')::int = r.elmas and (p.tier_weights ->> 'legend')::int = r.efsane
        and (p.tier_weights ->> 'gold')::int = r.altin
        and (select sum(value::int) from jsonb_each_text(p.tier_weights)) = 10000) THEN
      RAISE EXCEPTION 'BASARISIZ paket oranı: %', r.slug;
    END IF;
  END LOOP;
  IF (select tier_weights from pack_types where slug = 'starter') <> '{"gold":500,"bronze":6500,"silver":3000}'::jsonb THEN
    RAISE EXCEPTION 'BASARISIZ başlangıç paketi değişti'; END IF;

  -- Gerçek çekiliş: 20000 kartta beklenen Elmas 840 (±%25), Efsane 60 (±%60)
  select count(*) filter (where t = 'diamond'), count(*) filter (where t = 'legend'), count(*) filter (where t = 'gold')
    into elmas, efsane, altin
    from (select _roll_tier((select tier_weights from pack_types where slug = 'premium')) t from generate_series(1, 20000)) x;
  IF elmas NOT BETWEEN 630 AND 1050 OR efsane NOT BETWEEN 24 AND 96 OR altin NOT BETWEEN 6500 AND 7500 THEN
    RAISE EXCEPTION 'BASARISIZ çekiliş elmas=% efsane=% altın=%', elmas, efsane, altin; END IF;

  -- Paket açma çalışır; eldeki kartlar durur
  select id into u from users where username = 'dbtest_1';
  select count(*) into n from user_cards where owner_id = u;
  update users set coins = 500 where id = u;
  perform open_pack(u, 'standard');
  IF (select count(*) from user_cards where owner_id = u) < n THEN RAISE EXCEPTION 'BASARISIZ kart kayboldu'; END IF;
  IF (select coins from users where id = u) <> 0 THEN RAISE EXCEPTION 'BASARISIZ paket ücreti'; END IF;
END $test$;
ROLLBACK;
