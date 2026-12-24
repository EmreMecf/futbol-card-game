-- 114: dereceli bot — karar, süre, havuz, kadro ve geçmiş puan (GERİ ALINIR)
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin
  if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if;
end $$;
create function pg_temp.oyuncu(p_ad text, p_mmr int) returns uuid language plpgsql as $$
declare u uuid;
begin
  insert into users (email, password_hash, username, mmr) values (p_ad || '@test.local', 'x', p_ad, p_mmr) returning id into u;
  perform grant_starter_pack(u);
  return u;
end $$;
create function pg_temp.deste(p_u uuid) returns uuid language sql as $$ select id from decks where owner_id = p_u and is_active $$;
-- Beklemeyi atlayıp bot maçı kurar
create function pg_temp.bot_maci(p_u uuid) returns uuid language plpgsql as $$
declare r json;
begin
  r := find_match_or_bot(p_u, pg_temp.deste(p_u), '{}');
  update matchmaking_queue set created_at = now() - interval '40 seconds', updated_at = now() where user_id = p_u;
  r := find_match_or_bot(p_u, pg_temp.deste(p_u), '{}');
  return (r ->> 'match_id')::uuid;
end $$;
create function pg_temp.gecmis(p_u uuid, p_bot uuid, p_s text) returns smallint language plpgsql as $$
declare i int; c text;
begin
  delete from matches where p_u in (player1_id, player2_id);
  for i in 1..length(p_s) loop
    c := substr(p_s, i, 1);
    insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, is_draw, created_at, finished_at)
    values (p_u, p_bot, p_u, p_u, now(), 'finished',
            case c when 'G' then p_u when 'M' then p_bot end, case c when 'G' then p_bot when 'M' then p_u end,
            c = 'B', now() + make_interval(mins => i), now() + interval '1 hour');   -- bitişler EŞİT
  end loop;
  return _rival_level(p_u);
end $$;
-- Aynı tohumla botun kararı; hamle geri alınır
create function pg_temp.karar(p_m uuid, p_bot uuid, p_tohum float8) returns text language plpgsql as $$
declare s text;
begin
  begin
    perform setseed(p_tohum);
    perform _bot_act(p_m);
    select mm.user_card_id || ':' || mm.tactic into s from match_moves mm where mm.match_id = p_m and mm.user_id = p_bot order by mm.id desc limit 1;
    raise exception using errcode = 'P0099', message = coalesce(s, 'hamle yok');
  exception when sqlstate 'P0099' then return sqlerrm;
  end;
end $$;

insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', 990, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true,
  "duel_v4": true, "card_level_power": true, "bots_v1": true, "training_mode": true, "match_energy": true}'::jsonb, 'test 114';
alter table matches disable trigger trg_matches_updated_at;

do $$
declare
  a uuid := pg_temp.oyuncu('rb_a', 1200); y uuid := pg_temp.oyuncu('rb_y', 1000);
  b uuid; m uuid; m2 uuid; r json; k int; i int; n int; v numeric; t text; ilk text;
  v_kart uuid[]; v_once int; v_puan int; x matches%rowtype; v_bekle int; v_en int := 0;
begin
  -- ---- kadro ve havuz ----
  perform pg_temp.ok('havuzda en az 72 hesap, hepsi bot, hepsinin avatarı var',
    (select count(*) >= 72 and bool_and(u.is_bot) and count(e.item_slug) = count(*) from bot_rivals v join users u on u.id = v.user_id
     left join user_equipped e on e.user_id = v.user_id and e.slot = 'avatar'));
  m := pg_temp.bot_maci(a);
  select * into x from matches where id = m;
  b := x.player1_id;
  perform pg_temp.ok('kadro 1-4-4-2, 11 ayrı futbolcu, pasif kart yok',
    (select string_agg(c, '-' order by p) = '1-4-4-2' from (select position p, count(*)::text c from match_hands where match_id = m and user_id = b group by 1) z)
    and (select count(distinct c.full_name) = 11 and bool_and(c.is_active) from match_hands h join cards c on c.id = h.card_id where h.match_id = m and h.user_id = b));

  -- ---- süre: 5+3 sn'lik mevki aşamasını bot her maçta kendisi seçer ----
  update matches set phase = 'position', lead_player_id = b, current_turn_id = b, required_position = null where id = m;
  for i in 1..40 loop
    update matches set round_number = i where id = m;
    v_bekle := null;
    for k in 0..8 loop      -- aşama k saniye önce başladı, son an 8. saniye
      update matches set updated_at = now() - make_interval(secs => k), turn_deadline = now() + make_interval(secs => 8 - k),
                         phase = 'position', required_position = null where id = m;
      if _bot_act(m) then v_bekle := k; exit; end if;
    end loop;
    perform pg_temp.ok('tur ' || i || ': bot son andan önce seçti', v_bekle between 2 and 6);
    v_en := greatest(v_en, v_bekle);
  end loop;
  perform pg_temp.ok('uzun düşünme sınıra çekildi', v_en = 6);
  update matches set round_number = 1, phase = 'position', required_position = null, updated_at = now() - interval '1 minute',
                     turn_deadline = now() + interval '5 seconds' where id = m;
  perform pg_temp.ok('bot mevkiyi seçti', _bot_act(m));
  perform pg_temp.ok('kart seçimine geçildi', (select phase from matches where id = m) = 'pick');
  perform pg_temp.ok('bot kartını oynadı', _bot_act(m));
  perform pg_temp.ok('aynı turda ikinci hamle yok', not _bot_act(m));
  perform pg_temp.ok('tek hamle kayıtlı', (select count(*) from match_moves where match_id = m) = 1);

  -- ---- gizli hamle kararı değiştirmez ----
  delete from match_moves where match_id = m; update match_hands set is_played = false, played_round = null where match_id = m;
  update matches set phase = 'pick', required_position = 'DEF', round_number = 1, updated_at = now() - interval '1 minute',
                     turn_deadline = now() + interval '9 seconds' where id = m;
  update match_players set energy = 3 where match_id = m;
  for i in 1..20 loop
    ilk := pg_temp.karar(m, b, i / 21.0);
    perform pg_temp.ok('karar üretildi', ilk like '%:%');
    for t in select unnest(array['none', 'high_press', 'defensive_wall']) loop
      -- rakibin kapalı hamlesi ve elindeki güçler değişir
      begin
        update match_hands set power = 40 + (i * 7) % 55 where match_id = m and user_id = a and position = 'DEF';
        insert into match_moves (match_id, user_id, round_number, user_card_id, card_id, position, tier, power, chemistry, is_lead, is_pass, tactic)
        select m, a, 1, user_card_id, card_id, position, tier, power, chemistry, false, false, 'none' from match_hands
          where match_id = m and user_id = a and position = 'DEF' order by md5(user_card_id::text || t) limit 1;
        update match_moves set tactic = t where match_id = m and user_id = a;
        raise exception using errcode = 'P0098', message = pg_temp.karar(m, b, i / 21.0);
      exception when sqlstate 'P0098' then
        perform pg_temp.ok('gizli hamle kararı değiştirmez', sqlerrm = ilk);
      end;
    end loop;
  end loop;

  -- ---- karar oranları: p parametresi ile fiili oran ayrı şeydir ----
  update match_hands h set power = 50 + 5 * z.rn, chemistry = 0 from (select user_card_id, row_number() over (order by user_card_id) rn from match_hands
    where match_id = m and user_id = b and position = 'DEF') z where h.match_id = m and h.user_card_id = z.user_card_id;
  perform setseed(0.114);
  foreach v in array array[0.30, 0.45, 0.50, 0.65] loop
    select count(*) filter (where h.power = 70) into n from generate_series(1, 10000) g
      join lateral (select _rival_card(m, b, 'DEF', v + g * 0) c) q on true join match_hands h on h.match_id = m and h.user_card_id = q.c;
    -- 10.000 çekilişte ±0,02 dört standart sapmadır
    perform pg_temp.ok('p=' || v || ' en güçlü kart oranı ' || n, abs(n / 10000.0 - (v + (1 - v) ^ 4 / 4)) < 0.02);
  end loop;
  foreach v in array array[0.20, 0.40, 0.50, 0.70] loop
    select count(*) filter (where _rival_tactic(x.rules_version, 3, g % 2 = 0, v) <> 'none') into n from generate_series(1, 10000) g;
    perform pg_temp.ok('p=' || v || ' taktik oranı ' || n, abs(n / 10000.0 - v * 0.6) < 0.02);
    perform pg_temp.ok('enerji yoksa taktik yok', not exists (select 1 from generate_series(1, 200) g where _rival_tactic(x.rules_version, 0, g % 2 = 0, v) <> 'none'));
  end loop;
  update match_hands set power = 60 where match_id = m and user_id = b and position = 'DEF';
  perform pg_temp.ok('beraber güçlerde her kart gelebilir',
    (select count(distinct _rival_card(m, b, 'DEF', 1.0 + g * 0)) = 4 from generate_series(1, 300) g));
  perform pg_temp.ok('tek aday: o kart', _rival_card(m, b, 'GK', 0.0) = (select user_card_id from match_hands where match_id = m and user_id = b and position = 'GK'));

  -- ---- geçmiş maçta rakibin puanı değişmez ----
  update matches set phase = 'position', required_position = null where id = m;
  perform surrender_match(a, m);
  r := get_match_result(a, m); v_puan := (r -> 'opponent' ->> 'mmr')::int;
  perform pg_temp.ok('o maçtaki puan kayıtlı', v_puan = (select mmr_after from match_players where match_id = m and user_id = b));
  update users set mmr = 2500 where id = b;      -- bot başka oyuncuyla eşleşti
  r := get_match_result(a, m);
  perform pg_temp.ok('eski sonuç ekranı değişmez', (r -> 'opponent' ->> 'mmr')::int = v_puan);

  -- ---- havuz: insan, silinmiş, engelli ve maçtaki hesap seçilmez ----
  delete from bot_rivals;
  insert into bot_rivals values (y);                                          -- yanlışlıkla eklenen gerçek oyuncu
  v_once := (select count(*) from users where is_bot);
  b := _rival_pick(a);
  perform pg_temp.ok('gerçek oyuncu bot seçilmez, puanı yazılmaz', b <> y and (select mmr from users where id = y) = 1000);
  perform pg_temp.ok('açılan hesabın avatarı var', exists (select 1 from user_equipped where user_id = b and slot = 'avatar'));
  perform pg_temp.ok('boş bot varken havuz büyümez', (select count(distinct _rival_pick(a)) = 1 from generate_series(1, 10))
    and (select count(*) from users where is_bot) = v_once + 1);
  update users set deleted_at = now() where id = b;
  perform pg_temp.ok('silinmiş bot seçilmez', _rival_pick(a) <> b);

  -- ---- kadro kurulamazsa maç, enerji ve kilit değişmez ----
  select energy into v_once from match_energy where user_id = a;
  n := (select count(*) from matches);
  update cards set is_active = false where position = 'GK';
  perform pg_temp.ok('bot maçı kurulmaz', pg_temp.bot_maci(a) is null);
  perform pg_temp.ok('yarım maç, kilit ve enerji kaybı yok', (select count(*) from matches) = n
    and (select energy from match_energy where user_id = a) is not distinct from v_once
    and not exists (select 1 from user_cards where owner_id = a and locked_match_id is not null)
    and exists (select 1 from matchmaking_queue where user_id = a and status = 'searching')
    and exists (select 1 from economy_errors where context = 'bot_match' and user_id = a and error like 'bot_unavailable%'));
  update cards set is_active = true where position = 'GK';
  m2 := pg_temp.bot_maci(a);
  perform pg_temp.ok('kart dönünce maç kurulur', m2 is not null);
  perform surrender_match(a, m2);

  -- ---- zorluk sırası: eşit bitiş zamanı, ilk üç maç, puan sınırı ----
  select id into b from users where is_bot and deleted_at is null limit 1;
  update users set mmr = 1624 where id = y;
  perform pg_temp.ok('0 maç', pg_temp.gecmis(y, b, '') = -2);
  perform pg_temp.ok('2 maç', pg_temp.gecmis(y, b, 'GG') = -2);
  perform pg_temp.ok('3 galibiyet', pg_temp.gecmis(y, b, 'GGG') = 1);
  perform pg_temp.ok('eşit bitişte sıra: MGGG', pg_temp.gecmis(y, b, 'MGGG') = 1);
  perform pg_temp.ok('eşit bitişte sıra: GGGM', pg_temp.gecmis(y, b, 'GGGM') = -1);
  perform pg_temp.ok('GGGMBM', pg_temp.gecmis(y, b, 'GGGMBM') = -2);
  perform pg_temp.ok('MMMMMMMGGG: düşük oran seriden önce', pg_temp.gecmis(y, b, 'MMMMMMMGGG') = -1);
  perform pg_temp.ok('1624', pg_temp.gecmis(y, b, 'GMGMGG') = 0);
  update users set mmr = 1625 where id = y;
  perform pg_temp.ok('1625', pg_temp.gecmis(y, b, 'GMGMGG') = 1);
end $$;
rollback;
