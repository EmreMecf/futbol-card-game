-- 068: yeni kozmetikler satilir, giyilir; guc ve altin degismez (geri alinir)
-- Sonraki migration'larin TASLAK teklifleri (071) sayilmaz
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  v_coins int;
  v_guc text;
  r jsonb;
  o record;
BEGIN
  IF (select count(*) from cosmetic_offers o2 join item_definitions d on d.slug = o2.item_slug
      where d.cosmetic_slot in ('card_back', 'stadium', 'kit', 'goal', 'intro', 'reveal')
        and o2.status = 'active') <> 9 THEN
    RAISE EXCEPTION '068: 9 yeni teklif olmali';
  END IF;
  IF exists (select 1 from cosmetic_offers o2 join item_definitions d on d.slug = o2.item_slug
             where d.kind <> 'cosmetic' or d.overflow_coins <> 0) THEN
    RAISE EXCEPTION '068: magazada yalniz telafisi 0 kozmetik';
  END IF;
  perform set_monetization_config(jsonb_build_object('monetization_enabled', true, 'cosmetic_shop_enabled', true,
    'whitelist', jsonb_build_array(a::text)), 'dbtest', '068');
  update users set gems = 5000 where id = a;
  v_coins := (select coins from users where id = a);
  v_guc := (select string_agg(card_id::text || ':' || coalesce(level, 1), ',' order by card_id)
            from player_progress where user_id = a);
  FOR o IN select o2.id, o2.item_slug from cosmetic_offers o2 join item_definitions d on d.slug = o2.item_slug
           where d.cosmetic_slot in ('card_back', 'stadium', 'kit', 'goal', 'intro', 'reveal')
             and o2.status = 'active' LOOP
    perform buy_cosmetic(a, o.id, 'android', '1.0.0', 'k068-' || o.id);
    perform equip_cosmetic(a, o.item_slug);
  END LOOP;
  IF (select count(*) from user_equipped where user_id = a
      and slot in ('card_back', 'stadium', 'kit', 'goal', 'intro', 'reveal')) <> 6 THEN
    RAISE EXCEPTION '068: alti yeni yuva giyilmis olmali';
  END IF;
  IF (select coins from users where id = a) <> v_coins
     OR (select string_agg(card_id::text || ':' || coalesce(level, 1), ',' order by card_id)
         from player_progress where user_id = a) IS DISTINCT FROM v_guc THEN
    RAISE EXCEPTION '068: kozmetik altin ya da gucu degistirmemeli';
  END IF;
END
$test$;
ROLLBACK;