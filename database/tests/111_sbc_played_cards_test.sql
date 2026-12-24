-- 111: kart takası — oynanmış kart eritilir, ödül gelir, maç geçmişi durur; kilitli ve kadrodaki kart korunur.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  g record; m uuid; ids uuid[]; r json; v_hata text; v_altin int; v_once text; v_gecmis text;
BEGIN
  FOR g IN select * from sbc_challenges where is_active order by sort_order LOOP
    -- Şartı sağlayan 11 kart, formasyon sırasıyla
    ids := '{}';
    FOR i IN 0..10 LOOP
      insert into user_cards (owner_id, card_id)
      select a, c.id from cards c
      where c.is_active and c.position = formation_slot_position(i)
        and c.tier = (case g.slug when 'bronz-temizligi' then 'bronze' when 'altin-standart' then 'gold' else 'silver' end)::card_tier
        and (g.slug <> 'lig-uzmani' or c.league = 'Anadolu Ligi' or i in (0, 9, 10))
      order by (g.slug = 'altin-standart')::int * c.power desc,
               (select count(*) from user_cards x join cards y on y.id = x.card_id where x.id = any (ids) and y.nationality = c.nationality), c.id
      limit 1 returning ids || id into ids;
    END LOOP;
    IF cardinality(ids) <> 11 THEN RAISE EXCEPTION 'BASARISIZ kart hazırlığı %', g.slug; END IF;

    -- Kartların hepsi bitmiş bir maçta oynanmış
    insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
      values (a, b, a, a, now(), 'finished', a, b, now()) returning id into m;
    insert into match_hands (match_id, user_id, user_card_id, card_id, position, tier, power, is_played, played_round)
      select m, a, uc.id, c.id, c.position, c.tier, c.power, true, x.ord
      from unnest(ids) with ordinality x(id, ord) join user_cards uc on uc.id = x.id join cards c on c.id = uc.card_id;
    insert into match_moves (match_id, user_id, round_number, user_card_id, card_id, position, tier, power, is_lead)
      select m, a, x.ord, uc.id, c.id, c.position, c.tier, c.power, true
      from unnest(ids) with ordinality x(id, ord) join user_cards uc on uc.id = x.id join cards c on c.id = uc.card_id;
    select md5(jsonb_agg(to_jsonb(x) order by id)::text) into v_once from match_moves x where match_id = m;

    -- Süren maçta kilitli kart hâlâ eritilemez
    update user_cards set locked_match_id = m where id = ids[1];
    BEGIN perform submit_sbc(a, g.id, ids); RAISE EXCEPTION 'BASARISIZ kilitli kart eridi';
    EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'Devam eden%' THEN RAISE; END IF; END;
    update user_cards set locked_match_id = null where id = ids[1];

    select coins into v_altin from users where id = a;
    r := submit_sbc(a, g.id, ids);
    IF r ->> 'status' <> 'ok' OR (r ->> 'burned_count')::int <> 11 OR exists (select 1 from user_cards where id = any (ids)) THEN
      RAISE EXCEPTION 'BASARISIZ % %', g.slug, r; END IF;
    IF (select coins from users where id = a) - v_altin
         <> coalesce((select sum((o ->> 'amount')::int) from jsonb_array_elements(g.rewards) o where o ->> 'type' = 'coins'), 0) THEN
      RAISE EXCEPTION 'BASARISIZ altın %', g.slug; END IF;
    IF exists (select 1 from jsonb_array_elements(g.rewards) o where o ->> 'type' = 'pack')
       AND (select count(*) from json_array_elements(r -> 'rewards') o where json_array_length(o -> 'cards') > 0) <> 1 THEN
      RAISE EXCEPTION 'BASARISIZ paket % %', g.slug, r; END IF;

    -- Maç geçmişi: hamleler ve el, kopya kimlikleriyle aynen durur (112)
    select md5(jsonb_agg(to_jsonb(x) order by id)::text) into v_gecmis from match_moves x where match_id = m;
    IF v_gecmis IS DISTINCT FROM v_once OR (select count(*) from match_hands where match_id = m and user_card_id = any (ids)) <> 11 THEN
      RAISE EXCEPTION 'BASARISIZ maç geçmişi %', g.slug; END IF;
  END LOOP;

  -- Kadrodaki kart korunur
  select array_agg(dc.user_card_id order by dc.slot_index) into ids from deck_cards dc join decks d on d.id = dc.deck_id where d.owner_id = a and d.is_active;
  BEGIN perform submit_sbc(a, (select id from sbc_challenges where slug = 'bronz-temizligi'), ids); RAISE EXCEPTION 'BASARISIZ kadrodaki kart eridi';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'Kadrondaki%' THEN RAISE; END IF; END;
END
$test$;
ROLLBACK;
