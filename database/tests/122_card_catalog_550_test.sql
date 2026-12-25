-- 122: 550 kartlık katalog — dağılım, güç aralığı, özellikler, albüm ağırlığı ve gerçek çekiliş.
BEGIN;
DO $test$
DECLARE r record; n int; v int; v_top int;
BEGIN
  FOR r IN SELECT * FROM (VALUES ('bronze',300,45,62),('silver',130,63,74),('gold',80,75,85),('diamond',30,86,92),('legend',10,93,99)) t(tier,adet,alt,ust) LOOP
    select count(*), count(*) filter (where power between r.alt and r.ust) into n, v from cards where is_active and tier::text = r.tier;
    IF n <> r.adet OR v <> r.adet THEN RAISE EXCEPTION 'BASARISIZ dağılım % adet=% aralıkta=%', r.tier, n, v; END IF;
  END LOOP;
  IF (select count(distinct full_name) from cards where is_active) <> 550 THEN RAISE EXCEPTION 'BASARISIZ aynı ad'; END IF;
  IF exists (select 1 from cards where is_active and (shooting is null or pace is null or physical is null or defending is null
             or dribbling is null or acceleration is null or nationality is null or league is null or club is null)) THEN
    RAISE EXCEPTION 'BASARISIZ boş alan'; END IF;
  -- Lig ve kulüp adları mevcut kurgu adlardan; 087 öncesi gerçek marka dönmez
  IF exists (select 1 from cards where is_active and league in ('La Liga','Serie A','Bundesliga','Ligue 1','Eredivisie','Premier Lig','Super Lig'))
     OR (select count(distinct (league, club)) from cards where is_active) <> 29 THEN RAISE EXCEPTION 'BASARISIZ lig/kulüp'; END IF;

  -- Albüm kartı 6 kat; diğerleri seviyenin temel ağırlığında
  select count(*) into n from cards c join album_catalog() a on a.slug = c.slug
    where c.drop_weight = case c.tier when 'bronze' then 720 when 'silver' then 660 end;
  IF n <> 18 THEN RAISE EXCEPTION 'BASARISIZ albüm ağırlığı %', n; END IF;
  IF exists (select 1 from cards c where c.is_active and c.slug not in (select slug from album_catalog())
             and c.drop_weight <> case c.tier when 'bronze' then 120 when 'silver' then 110 when 'gold' then 100 when 'diamond' then 80 else 60 end) THEN
    RAISE EXCEPTION 'BASARISIZ temel ağırlık'; END IF;

  -- Gerçek çekiliş: bronzda 12 albüm kartı 6 kat -> beklenen pay 72/360 = %20 (ağırlıksız %4)
  select count(*) filter (where c.slug in (select slug from album_catalog())), count(*) into n, v_top
    from generate_series(1, 3000) i cross join lateral (select _chest_pick_card('bronze'::card_tier, null::card_position) id where i > 0) k
    join cards c on c.id = k.id where c.tier = 'bronze';
  IF v_top <> 3000 OR n NOT BETWEEN 480 AND 720 THEN RAISE EXCEPTION 'BASARISIZ çekiliş payı %/%', n, v_top; END IF;
END $test$;
ROLLBACK;
