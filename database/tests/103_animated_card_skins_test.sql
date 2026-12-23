-- 103: hareketli kart temaları — kapalı, ücretsiz tema, sahiplik, mağaza taslağı, geri alma, varlık.
BEGIN;
CREATE FUNCTION pg_temp.hata(p_sql text, p_kod text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v text;
BEGIN
  BEGIN EXECUTE p_sql; EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v = MESSAGE_TEXT; END;
  IF v IS NULL OR v NOT LIKE p_kod || ':%' THEN RAISE EXCEPTION 'BASARISIZ beklenen %, gelen %', p_kod, v; END IF;
END $$;
CREATE FUNCTION pg_temp.anahtar(p boolean) RETURNS void LANGUAGE sql AS $$
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || jsonb_build_object('economy_v2_enabled', true, 'animated_cards_v1', p), 'test'
    from economy_config_versions where kind = 'feature_flags' $$;
CREATE FUNCTION pg_temp.tema(p uuid) RETURNS int LANGUAGE sql AS $$
  select count(*)::int from jsonb_array_elements(item_inventory(p) -> 'catalog') x where x -> 'params' ->> 'flag' = 'animated_cards_v1' $$;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  v_once text; v_kat int; v text; o cosmetic_offers%rowtype;
BEGIN
  perform pg_temp.anahtar(false);
  v_kat := jsonb_array_length(item_inventory(a) -> 'catalog');
  select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a))::text) into v_once;

  -- Kapalı: katalogda yok, ücretsiz tema bile kuşanılamaz
  IF pg_temp.tema(a) <> 0 THEN RAISE EXCEPTION 'BASARISIZ kapalıyken görünüyor'; END IF;
  perform pg_temp.hata(format('select equip_cosmetic(%L, %L)', a, 'card_skin_aurora'), 'item_not_applicable');

  -- Açık: üç tema, eski katalog aynı
  perform pg_temp.anahtar(true);
  IF pg_temp.tema(a) <> 3 OR jsonb_array_length(item_inventory(a) -> 'catalog') <> v_kat + 3 THEN RAISE EXCEPTION 'BASARISIZ katalog'; END IF;

  -- Ücretsiz tema: iki kez kuşanmak tek sahiplik, altın vermez
  perform equip_cosmetic(a, 'card_skin_aurora'); perform equip_cosmetic(a, 'card_skin_aurora');
  IF item_inventory(a) -> 'equipped' ->> 'card_skin' <> 'card_skin_aurora' OR _item_qty(a, 'card_skin_aurora') <> 1
     OR (select count(*) from economy_ledger where user_id = a and idempotency_key like '%card_skin_free%') <> 1 THEN RAISE EXCEPTION 'BASARISIZ ücretsiz tema'; END IF;

  -- Sahip olunmayan tema kuşanılamaz, seçim değişmez
  FOREACH v IN ARRAY array['card_skin_ember', 'card_skin_comet', 'card_skin_night'] LOOP
    perform pg_temp.hata(format('select equip_cosmetic(%L, %L)', a, v), 'not_enough_items');
  END LOOP;
  IF item_inventory(a) -> 'equipped' ->> 'card_skin' <> 'card_skin_aurora' THEN RAISE EXCEPTION 'BASARISIZ seçim bozuldu'; END IF;
  -- Para, puan ve kartlar değişmedi
  IF v_once <> (select md5(jsonb_build_array((select to_jsonb(u) - 'updated_at' from users u where id = a),
    (select jsonb_agg(to_jsonb(x) order by x.id) from user_cards x where owner_id = a))::text)) THEN RAISE EXCEPTION 'BASARISIZ varlık değişti'; END IF;

  -- Teklifler taslak; yayına alınsa da anahtar kapalıyken ve 1.0.1'e satılmaz
  IF (select count(*) from cosmetic_offers where item_slug like 'card_skin_%' and status = 'draft') <> 2 THEN RAISE EXCEPTION 'BASARISIZ taslak'; END IF;
  update cosmetic_offers set status = 'active' where id = 'offer_card_skin_ember' returning * into o;
  IF _cosmetic_offer_problem(a, o, 'android', '1.0.2') in ('offer_not_active', 'offer_not_available') THEN RAISE EXCEPTION 'BASARISIZ açık teklif'; END IF;
  IF not cosmetic_shop(a, 'android', '1.0.2') -> 'offers' @> '[{"item_slug": "card_skin_ember"}]' THEN RAISE EXCEPTION 'BASARISIZ mağaza'; END IF;
  IF _version_ge('1.0.1', (select min_app_version from app_assets where slug = 'card_skin_ember')) THEN RAISE EXCEPTION 'BASARISIZ eski sürüm'; END IF;
  perform pg_temp.anahtar(false);
  IF _cosmetic_offer_problem(a, o, 'android', '1.0.2') <> 'offer_not_available'
     OR cosmetic_shop(a, 'android', '1.0.2') -> 'offers' @> '[{"item_slug": "card_skin_ember"}]' THEN RAISE EXCEPTION 'BASARISIZ kapalıyken satılıyor'; END IF;

  -- Geri alma: seçim görünmez ama silinmez
  IF item_inventory(a) -> 'equipped' ? 'card_skin' OR not exists (select 1 from user_equipped where user_id = a and item_slug = 'card_skin_aurora') THEN RAISE EXCEPTION 'BASARISIZ geri alma'; END IF;
  perform pg_temp.anahtar(true);
  IF item_inventory(a) -> 'equipped' ->> 'card_skin' <> 'card_skin_aurora' THEN RAISE EXCEPTION 'BASARISIZ geri gelmedi'; END IF;

  -- Çıkarma ve eski tema
  perform unequip_cosmetic(a, 'card_skin');
  IF item_inventory(a) -> 'equipped' ? 'card_skin' THEN RAISE EXCEPTION 'BASARISIZ çıkarma'; END IF;
  perform grant_item(a, 'card_skin_night', 1, 'test', 't', 't103');
  perform equip_cosmetic(a, 'card_skin_night');
  IF (select string_agg(event || '=' || n, ' ' order by event) from feature_counters where feature = 'animated_cards') <> 'equipped_aurora=2' THEN RAISE EXCEPTION 'BASARISIZ sayaç'; END IF;
  RAISE NOTICE '103 OK';
END;
$test$;
ROLLBACK;
