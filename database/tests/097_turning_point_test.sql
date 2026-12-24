-- 097: kırılma anı. Rastgele oynanmış gerçek maçlarda kayıtla karşılaştırır.
BEGIN;
-- 110 V2'yi açar; bu test kapalı hâlden başlar
INSERT INTO economy_config_versions (kind, version, payload, note)
SELECT 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"arena_hub_v1": false, "daily_match_v1": false,
  "match_series_v1": false, "weekend_cup_v1": false, "clubs_v1": false, "albums_v1": false, "friend_rematch_v1": false,
  "academy_v2": false, "turning_point_v1": false}'::jsonb, 'test: V2 kapali'
FROM economy_config_versions WHERE kind = 'feature_flags';
select setseed(0.097);
insert into economy_config_versions(kind, version, payload, note)
  select 'feature_flags', max(version) + 1, economy_config('feature_flags')
    || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true}'::jsonb, 'test'
  from economy_config_versions where kind = 'feature_flags';

-- Rastgele kart ve rastgele (enerjisi yeten) taktikle sonuna kadar oynatır
create function pg_temp.oyna(p_a uuid, p_b uuid, p_teslim int) returns uuid
language plpgsql as $$
declare
  v uuid := _create_match(p_a, (select id from decks where owner_id = p_a and is_active), '{}',
                          p_b, (select id from decks where owner_id = p_b and is_active), '{}');
  m matches%rowtype; p uuid; v_card uuid; v_tac text; i int := 0;
begin
  loop
    select * into m from matches where id = v;
    exit when m.status <> 'active' or i > 80; i := i + 1;
    if m.round_number = p_teslim then perform surrender_match(p_a, v); exit; end if;
    if m.phase = 'position' then
      perform choose_position(m.lead_player_id, v, (select position from match_hands
        where match_id = v and user_id = m.lead_player_id and not is_played order by random() limit 1));
    else
      foreach p in array array[m.player1_id, m.player2_id] loop
        continue when (select status from matches where id = v) <> 'active'
          or exists (select 1 from match_moves where match_id = v and round_number = m.round_number and user_id = p);
        select user_card_id into v_card from match_hands
          where match_id = v and user_id = p and not is_played and position = m.required_position order by random() limit 1;
        select x into v_tac from unnest(array['none','high_press','counter_attack','defensive_wall']) x
          where tactic_cost_for(m.rules_version, x) <= (select energy from match_players where match_id = v and user_id = p)
          order by random() limit 1;
        perform play_card(p, v, v_card, v_tac);
      end loop;
    end if;
  end loop;
  return v;
end $$;

DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  v uuid; u uuid; t jsonb; o jsonb; mv match_moves%rowtype; op match_moves%rowtype; rd match_rounds%rowtype;
  v_canli int; i int; bulunan int := 0; cevrilen int := 0; iz text;
BEGIN
  v := _create_match(a, (select id from decks where owner_id = a and is_active), '{}', b, (select id from decks where owner_id = b and is_active), '{}');
  perform surrender_match(a, v);
  IF match_turning_point(a, v) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ anahtar kapalı'; END IF;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"turning_point_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF match_turning_point(a, v) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ hiç tur oynanmamış maç'; END IF;

  FOR i IN 1..40 LOOP
    v := pg_temp.oyna(a, b, case when i % 8 = 0 then 3 else 0 end);
    IF (select rules_version from matches where id = v) <> 5 THEN RAISE EXCEPTION 'BASARISIZ sürüm 5 değil'; END IF;
    iz := (select md5(string_agg(x::text, '|' order by x::text)) from (
      select m::text x from matches m where id = v union all select h::text from match_hands h where match_id = v
      union all select p::text from match_players p where match_id = v union all select k::text from match_moves k where match_id = v) z);
    FOREACH u IN ARRAY array[a, b] LOOP
      t := match_turning_point(u, v);
      CONTINUE WHEN t IS NULL;
      bulunan := bulunan + 1;
      select * into mv from match_moves where match_id = v and round_number = (t ->> 'round')::int and user_id = u;
      select * into op from match_moves where match_id = v and round_number = (t ->> 'round')::int and user_id <> u;
      select * into rd from match_rounds where match_id = v and round_number = (t ->> 'round')::int;
      -- Oynanan hamle seçenekler arasında ve hesabı kayıtla aynı
      select x into o from jsonb_array_elements(t -> 'options') x
        where x ->> 'card' = mv.user_card_id::text and x ->> 'tactic' = mv.tactic;
      IF o IS NULL OR (o ->> 'result')::int <> (case when rd.is_draw then 0 when rd.winner_id = u then 1 else -1 end)
         OR (o ->> 'my_total')::int <> mv.power + coalesce(mv.chemistry, 0) + mv.tactic_bonus
         OR (o ->> 'opponent_total')::int <> op.power + coalesce(op.chemistry, 0) + op.tactic_bonus
         OR t -> 'result' <> o -> 'result' THEN RAISE EXCEPTION 'BASARISIZ kayıtla uyuşmuyor % %', t, o; END IF;
      IF t -> 'opponent' ->> 'tactic' <> op.tactic THEN RAISE EXCEPTION 'BASARISIZ rakip taktiği'; END IF;
      -- Seçenekler: yalnız kendi elinden, doğru mevkiden, o turda duran kartlar
      IF exists (select 1 from jsonb_array_elements(t -> 'options') x
                 where not exists (select 1 from match_hands h where h.match_id = v and h.user_id = u and h.user_card_id::text = x ->> 'card'
                                   and h.position = mv.position and coalesce(h.played_round, 99) >= mv.round_number)) THEN
        RAISE EXCEPTION 'BASARISIZ yabancı kart %', t; END IF;
      -- Gizli bilgi: rakibin elindeki hiçbir kart kimliği dönmez
      IF exists (select 1 from match_hands h where h.match_id = v and h.user_id <> u and position(h.user_card_id::text in t::text) > 0) THEN
        RAISE EXCEPTION 'BASARISIZ rakip kartı sızdı %', t; END IF;
      IF (t ->> 'can_win')::boolean <> exists (select 1 from jsonb_array_elements(t -> 'options') x where x ->> 'result' = '1') THEN
        RAISE EXCEPTION 'BASARISIZ can_win'; END IF;
      IF (t ->> 'result')::int < 1 AND (t ->> 'can_win')::boolean THEN cevrilen := cevrilen + 1; END IF;
      IF exists (select 1 from jsonb_array_elements(t -> 'options') x where tactic_cost_for(5, x ->> 'tactic') > (t ->> 'energy')::int) THEN
        RAISE EXCEPTION 'BASARISIZ enerji %', t; END IF;
      IF jsonb_array_length(t -> 'cards') < 1 THEN RAISE EXCEPTION 'BASARISIZ kart listesi'; END IF;
    END LOOP;
    IF iz <> (select md5(string_agg(x::text, '|' order by x::text)) from (
      select m::text x from matches m where id = v union all select h::text from match_hands h where match_id = v
      union all select p::text from match_players p where match_id = v union all select k::text from match_moves k where match_id = v) z) THEN
      RAISE EXCEPTION 'BASARISIZ kayıt değişti'; END IF;
  END LOOP;
  IF bulunan < 60 OR cevrilen < 10 THEN RAISE EXCEPTION 'BASARISIZ az örnek: % / %', bulunan, cevrilen; END IF;

  -- Yabancı göremez
  BEGIN
    perform match_turning_point(gen_random_uuid(), v);
    RAISE EXCEPTION 'BASARISIZ yabancı gördü';
  EXCEPTION WHEN raise_exception THEN IF sqlerrm <> 'Bu macin oyuncusu degilsiniz.' THEN RAISE; END IF; END;
  BEGIN
    perform match_turning_point(null, v);
    RAISE EXCEPTION 'BASARISIZ boş kullanıcı gördü';
  EXCEPTION WHEN raise_exception THEN IF sqlerrm <> 'Bu macin oyuncusu degilsiniz.' THEN RAISE; END IF; END;

  -- Eksik kayıt: tahmin yok
  v := pg_temp.oyna(a, b, 0);
  IF match_turning_point(a, v) IS NULL THEN RAISE EXCEPTION 'BASARISIZ tam kayıt boş'; END IF;
  delete from match_moves where match_id = v and round_number = 1 and user_id = b;
  IF match_turning_point(a, v) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ eksik hamleyle sonuç verdi'; END IF;
  -- Tutarsız kayıt
  v := pg_temp.oyna(a, b, 0);
  update match_moves set power = power + 60 where match_id = v and tier <> 'legend' and user_id = b;
  update match_moves set power = 1 where match_id = v and user_id = a;
  update match_rounds set winner_id = a, is_draw = false where match_id = v;
  IF match_turning_point(a, v) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ tutarsız kayıtla sonuç verdi'; END IF;

  -- Süren maçta hiçbir şey dönmez
  v := _create_match(a, (select id from decks where owner_id = a and is_active), '{}', b, (select id from decks where owner_id = b and is_active), '{}');
  IF match_turning_point(a, v) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ süren maç'; END IF;

  perform feature_count('turning_point', 'deneme'); perform feature_count('turning_point', 'deneme');
  IF (select n from feature_counters where feature = 'turning_point' and event = 'deneme') <> 2 THEN RAISE EXCEPTION 'BASARISIZ sayaç'; END IF;
  RAISE NOTICE '097 GECTI: % an, % tanesi çevrilebilirdi', bulunan, cevrilen;
END
$test$;
ROLLBACK;
