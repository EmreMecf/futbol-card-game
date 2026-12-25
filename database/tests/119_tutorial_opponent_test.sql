-- 119 • 32 başlangıç kadrosu ve kataloğun alt sınırı. Veriler geri alınır.
begin;
insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', version + 1, payload || '{
  "tutorial_v1":true, "economy_v2_enabled":true, "ranked_rewards_v2":true,
  "duel_v4":true, "card_level_power":true
}'::jsonb, '119 test'
from economy_config_versions where kind = 'feature_flags' order by version desc limit 1;

do $$
declare
  h uuid; d uuid; m uuid; b uuid; r record; copy_id uuid;
  min_power int; bot_power int; player_power int; before_ids uuid[];
  base_version int := current_rules_version();
begin
  -- Her mevkideki en zayıf farklı oyuncuların toplamı, formasyonun alt sınırı.
  select sum(power) into min_power from (
    select c.power, c.position, row_number() over (partition by c.position order by c.power, c.id) as n
    from cards c where c.is_active and c.tier <> 'legend'
  ) v where n <= case position when 'GK' then 1 when 'FWD' then 2 else 4 end;
  for i in 0..32 loop
    perform setseed(i::float8 / 33);
    insert into users(email, password_hash, username)
      values ('tu119_' || i || '@test.local', 'x', 'tu119_' || i) returning id into h;
    if i = 0 then
      insert into decks(owner_id, name, is_active) values (h, 'Test', true) returning id into d;
      for r in
        select c.id, c.position, row_number() over (partition by c.position order by c.power, c.id) as n
        from cards c where c.is_active and c.tier <> 'legend'
      loop
        continue when r.n > (case r.position when 'GK' then 1 when 'FWD' then 2 else 4 end);
        insert into user_cards(owner_id, card_id) values (h, r.id) returning id into copy_id;
        insert into deck_cards(deck_id, user_card_id, slot_index) values
          (d, copy_id, (r.n + case r.position when 'GK' then -1 when 'DEF' then 0 when 'MID' then 4 else 8 end)::int);
      end loop;
    else
      perform grant_starter_pack(h);
      select id into strict d from decks where owner_id = h and is_active;
    end if;
    select array_agg(user_card_id order by user_card_id) into before_ids from deck_cards where deck_id = d;
    m := (start_tutorial_match(h, d) ->> 'match_id')::uuid;
    select player1_id into strict b from matches where id = m and mode = 'tutorial' and rules_version = 6;
    select sum(power) filter (where user_id = h), sum(power) filter (where user_id = b)
      into player_power, bot_power from match_hands where match_id = m;
    if bot_power is null or player_power is null or min_power is null
       or bot_power > greatest(min_power, player_power - 3 * squad_size())
       or (i = 0 and bot_power <> min_power) then
      raise exception 'TEST BASARISIZ: güç farkı %, oyuncu %, bot %, alt sınır %', i, player_power, bot_power, min_power;
    end if;
    if (select count(distinct card_id) from match_hands where match_id = m and user_id = b) <> squad_size()
       or exists (select 1 from match_hands mh join cards c on c.id = mh.card_id
                  where mh.match_id = m and mh.user_id = b and (not c.is_active or mh.power <> c.power))
       or exists (select position from match_hands where match_id = m group by position
                  having count(*) filter (where user_id = b) <> count(*) filter (where user_id = h))
       or (select array_agg(user_card_id order by user_card_id) from match_hands where match_id = m and user_id = h)
            is distinct from before_ids
       or current_rules_version() <> base_version
       or (start_tutorial_match(h, d) ->> 'match_id')::uuid is distinct from m then
      raise exception 'TEST BASARISIZ: kadro, kural ya da aynı maça dönüş %', i;
    end if;
  end loop;
end $$;
rollback;
