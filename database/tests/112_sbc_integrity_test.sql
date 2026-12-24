-- 112: takas sonrası maç geçmişi aynen durur; arıza hiçbir şeyi yarım bırakmaz; tek anahtar tek sonuç.
BEGIN;
select setseed(0.112);
insert into economy_config_versions(kind, version, payload, note)
  select 'feature_flags', max(version) + 1, economy_config('feature_flags')
    || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true,"turning_point_v1":true}'::jsonb, 'test'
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

-- Bir maçın geçmişinin tamamı (iki oyuncunun gördüğü rakip kadro ve kırılma anı dahil)
create function pg_temp.iz(v uuid, a uuid, b uuid) returns text language sql as $$
  select md5(string_agg(x, '|' order by x)) from (
    select m::text x from matches m where id = v
    union all select h::text from match_hands h where match_id = v
    union all select k::text from match_moves k where match_id = v
    union all select r::text from match_rounds r where match_id = v
    union all select match_turning_point(a, v)::text union all select match_turning_point(b, v)::text
    union all select match_opponent_squad(b, v)::text) z
$$;

-- Ödülü bozuk görev: tüketimden sonra hata verir
create function pg_temp.bozuk() returns trigger language plpgsql as $$ begin raise exception 'odul arizasi'; end $$;

DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  d uuid := (select id from decks where owner_id = a and is_active);
  v uuid; v_pas bigint; ids uuid[]; yeni uuid[]; g uuid; g2 uuid; r json; r2 json; once text; album text; v_hata text;
  v_altin int; v_adet int; v_oynanan int; v_kopya uuid;
BEGIN
  insert into sbc_challenges (slug, name, requirements, rewards, max_completions, is_active)
    values ('test-serbest', 'Test', '[]', '[{"type":"coins","amount":70}]', null, true) returning id into g;
  insert into sbc_challenges (slug, name, requirements, rewards, max_completions, is_active)
    values ('test-tek', 'Test 2', '[]', '[{"type":"coins","amount":30}]', 1, true) returning id into g2;

  -- Üç tur oynanıp teslim edilen gerçek maç: elde oynanmış ve oynanmamış kart var
  v := pg_temp.oyna(a, b, 4);
  select count(*) filter (where is_played), array_agg(user_card_id) into v_oynanan, ids from match_hands where match_id = v and user_id = a;
  IF v_oynanan = 0 OR v_oynanan = 11 THEN RAISE EXCEPTION 'BASARISIZ hazırlık: oynanan %', v_oynanan; END IF;
  select array_agg(user_card_id order by slot_index) into ids from deck_cards where deck_id = d;

  -- Kadrodaki kart eritilemez
  BEGIN perform submit_sbc(a, g, ids); RAISE EXCEPTION 'BASARISIZ kadrodaki kart eridi';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'Kadrondaki%' THEN RAISE; END IF; END;

  -- Yeni kadro: aynı futbolcuların başka kopyaları; eskiler kadro dışı
  FOR i IN 1..11 LOOP
    insert into user_cards (owner_id, card_id) select a, card_id from user_cards where id = ids[i] returning id into v_kopya;
    yeni := yeni || v_kopya;
  END LOOP;
  perform deck_save_cards(a, d, yeni, true);
  IF validate_deck(a, d) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ yeni kadro: %', validate_deck(a, d); END IF;

  once := pg_temp.iz(v, a, b);
  select string_agg(x::text, ',' order by x::text) into album from album_collected(a) x;
  select coins into v_altin from users where id = a;
  select count(*) into v_adet from user_cards where owner_id = a;

  -- Ödül arızası: kart, altın ve kayıt yerinde kalır
  create trigger t_bozuk before insert on sbc_completions for each row execute function pg_temp.bozuk();
  BEGIN perform sbc_submit_once(a, g, ids, 'anahtar-arizali'); RAISE EXCEPTION 'BASARISIZ arıza yutuldu';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata <> 'odul arizasi' THEN RAISE; END IF; END;
  drop trigger t_bozuk on sbc_completions;
  IF (select count(*) from user_cards where owner_id = a) <> v_adet OR (select coins from users where id = a) <> v_altin
     OR exists (select 1 from idempotency_keys where key = 'anahtar-arizali') THEN RAISE EXCEPTION 'BASARISIZ arızada yarım değişiklik'; END IF;

  -- Takas: tam 11 kopya gider, ödül bir kez gelir
  r := sbc_submit_once(a, g, ids, 'anahtar-1');
  IF (r ->> 'burned_count')::int <> 11 OR (select count(*) from user_cards where owner_id = a) <> v_adet - 11
     OR (select count(*) from user_cards where id = any (yeni)) <> 11 OR (select coins from users where id = a) <> v_altin + 70 THEN
    RAISE EXCEPTION 'BASARISIZ takas %', r; END IF;
  -- Aynı anahtar: aynı cevap, ek değişiklik yok
  r2 := sbc_submit_once(a, g, ids, 'anahtar-1');
  IF r2::jsonb <> r::jsonb OR (select coins from users where id = a) <> v_altin + 70 OR (select count(*) from sbc_completions where user_id = a) <> 1 THEN
    RAISE EXCEPTION 'BASARISIZ tekrar'; END IF;
  -- Aynı anahtar başka içerikle: çakışma
  BEGIN perform sbc_submit_once(a, g, yeni, 'anahtar-1'); RAISE EXCEPTION 'BASARISIZ çakışma kabul edildi';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'idempotency_mismatch:%' THEN RAISE; END IF; END;
  -- Harcanan kart başka görevde kullanılamaz
  BEGIN perform submit_sbc(a, g2, ids); RAISE EXCEPTION 'BASARISIZ harcanan kart yine kullanıldı';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE '%size ait degil%' THEN RAISE; END IF; END;

  -- Geçmiş aynen durur: el, hamleler, sonuç, rakip kadrosu, kırılma anı, albüm
  IF pg_temp.iz(v, a, b) IS DISTINCT FROM once THEN RAISE EXCEPTION 'BASARISIZ maç geçmişi değişti'; END IF;
  IF (select count(*) from match_hands where match_id = v) <> 22 THEN RAISE EXCEPTION 'BASARISIZ el eksildi'; END IF;
  IF (select string_agg(x::text, ',' order by x::text) from album_collected(a) x) IS DISTINCT FROM album THEN RAISE EXCEPTION 'BASARISIZ albüm değişti'; END IF;

  -- Hamle yalnız o maçın elindeki kartla yazılabilir
  BEGIN
    insert into match_moves (match_id, user_id, round_number, user_card_id, is_lead) values (v, a, 99, yeni[1], true);
    RAISE EXCEPTION 'BASARISIZ elde olmayan kart hamleye yazıldı';
  EXCEPTION WHEN foreign_key_violation THEN NULL; END;

  -- Süren maçın kartı kadro dışına alınsa da eritilemez; pas ile tüketilen kart karışmaz
  v := _create_match(a, d, '{}', b, (select id from decks where owner_id = b and is_active), '{}');
  delete from deck_cards where deck_id = d;
  BEGIN perform submit_sbc(a, g, yeni); RAISE EXCEPTION 'BASARISIZ süren maçın kartı eridi';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'Devam eden%' THEN RAISE; END IF; END;
  insert into match_moves (match_id, user_id, round_number, is_pass, is_lead) values (v, a, 1, true, true) returning id into v_pas;
  perform surrender_match(a, v);
  r := submit_sbc(a, g2, yeni);
  IF exists (select 1 from match_moves where match_id = v and not is_pass and user_card_id is null)
     OR (select user_card_id from match_moves where id = v_pas) IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ pas karıştı'; END IF;
  -- Hak bitti
  BEGIN perform submit_sbc(a, g2, yeni); RAISE EXCEPTION 'BASARISIZ ikinci tamamlama';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE '%zaten tamamladiniz%' THEN RAISE; END IF; END;

  -- Paket: aynı anahtar bir kez öder, farklı anahtar ikinci satın almadır
  update users set coins = 100000 where id = a;
  r := open_pack_once(a, 'standard', 'paket-anahtar-1');
  r2 := open_pack_once(a, 'standard', 'paket-anahtar-1');
  IF r2::jsonb <> r::jsonb OR (select coins from users where id = a) <> 100000 - (r ->> 'coins_spent')::int THEN RAISE EXCEPTION 'BASARISIZ paket tekrarı'; END IF;
  perform open_pack_once(a, 'standard', 'paket-anahtar-2');
  IF (select coins from users where id = a) <> 100000 - 2 * (r ->> 'coins_spent')::int THEN RAISE EXCEPTION 'BASARISIZ ikinci paket'; END IF;

  -- Maç silinince el ve hamleler birlikte silinebilir
  delete from matches where id = v;
END
$test$;
ROLLBACK;
