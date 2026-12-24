-- =====================================================================
-- DERECELİ BOT DENGESİ — TAM OYUN MOTORU, YAPAY OYUNCU (insan verisi değil)
-- =====================================================================
--   psql -d <silinebilir_yerel_db> -v tarz=rastgele -v n=25 -v surum=990 -v tohum=0.1 -f tool/ekonomi/bot_denge.sql
--
-- tarz: rastgele  = mevki, kart ve taktik rastgele
--       guclu     = hep en güçlü kart, enerjisi yettikçe taktik
--       saklayan  = en güçlü kart; enerjiyi son beş tura saklar
-- n: seviye başına maç. Tek işlemde 50'den çok maç yavaşlar; çok örnek için
-- tohumu değiştirip yinele (tool/ekonomi/bot_denge.sh).
-- surum: eş zamanlı koşumlarda farklı olsun. Süre aşımı yoktur: hamleler peş peşe yapılır.
-- Sonunda her şey GERİ ALINIR.
-- =====================================================================
begin;
set local client_min_messages = warning;
set local synchronous_commit = off;
select set_config('sim.tarz', :'tarz', true), set_config('sim.n', :'n', true), set_config('sim.tohum', :'tohum', true);
alter table matches disable trigger trg_matches_updated_at;
insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', :surum, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true,
  "duel_v4": true, "card_level_power": true, "bots_v1": true, "match_energy": false}'::jsonb, 'denge';
create temp table mac (lv int, kazandi boolean, berabere boolean, guc_farki numeric, puan int);
create temp table karar (lv int, aday int, en_iyi boolean, enerji int, taktik text);

do $$
declare
  tarz text := current_setting('sim.tarz'); u uuid; dk uuid; b uuid; mm uuid; lv int; i int; j int; e int; be int; tk text;
  m matches%rowtype; v_pos card_position; v_k uuid; bk record; v_mmr int;
begin
  perform setseed(current_setting('sim.tohum')::float8);
  for lv in -2..1 loop
    insert into users (email, password_hash, username) values (gen_random_uuid() || '@t.local', 'x', 's' || substr(md5(random()::text), 1, 12)) returning id into u;
    perform grant_starter_pack(u);
    select id into dk from decks where owner_id = u and is_active;
    for i in 1..current_setting('sim.n')::int loop
      select mmr into v_mmr from users where id = u;
      b := _rival_pick(u);
      mm := _create_match(b, _bot_build_deck2(b, dk, u, (select guc from _rival_params(lv::smallint))), '{}', u, dk, '{}');
      insert into match_bot_level values (mm, lv);
      insert into mac (lv, guc_farki) select lv, avg(power + coalesce(chemistry, 0)) filter (where user_id = b) - avg(power + coalesce(chemistry, 0)) filter (where user_id = u)
        from match_hands where match_id = mm;
      for j in 1..80 loop
        select * into m from matches where id = mm;
        exit when m.status <> 'active';
        if m.phase = 'position' and m.lead_player_id = u then
          select x.position into v_pos from match_hands x where x.match_id = mm and x.user_id = u and not x.is_played
            and exists (select 1 from match_hands o where o.match_id = mm and o.user_id = b and not o.is_played and o.position = x.position)
            order by case when tarz = 'rastgele' then random() else -(x.power + coalesce(x.chemistry, 0)) end limit 1;
          perform choose_position(u, mm, v_pos);
        elsif m.phase = 'pick' and not exists (select 1 from match_moves where match_id = mm and round_number = m.round_number and user_id = u) then
          select user_card_id into v_k from match_hands where match_id = mm and user_id = u and not is_played and position = m.required_position
            order by case when tarz = 'rastgele' then random() else -(power + coalesce(chemistry, 0)) end limit 1;
          select energy into e from match_players where match_id = mm and user_id = u;
          tk := case when tarz = 'saklayan' and m.round_number < 7 then 'none' else _bot_tactic(m.rules_version, e, m.lead_player_id = u) end;
          perform play_card(u, mm, v_k, tk);
        elsif m.phase = 'pick' then
          select energy into be from match_players where match_id = mm and user_id = b;
          select count(*) as n, max(power + coalesce(chemistry, 0)) as g into bk from match_hands
            where match_id = mm and user_id = b and not is_played and position = m.required_position;
          update matches set updated_at = now() - interval '1 minute' where id = mm;
          perform _bot_act(mm);
          insert into karar select lv, bk.n, power + coalesce(chemistry, 0) = bk.g, be, tactic from match_moves
            where match_id = mm and user_id = b and round_number = m.round_number;
        else
          update matches set updated_at = now() - interval '1 minute' where id = mm;
          perform _bot_act(mm);
        end if;
      end loop;
      update mac z set kazandi = (m.winner_id = u), berabere = m.is_draw, puan = (select mmr from users where id = u) - v_mmr where kazandi is null and berabere is null;
      -- Seviye başına bağımsız maç: oyuncu hep 1000 puanda başlar
      update users set mmr = 1000 where id = u;
    end loop;
  end loop;
end $$;

-- Ham satırlar: M = maç, K = bot kart kararı
\pset format unaligned
\pset tuples_only on
select 'M', :'tarz', lv, coalesce(kazandi, false)::int, berabere::int, round(guc_farki, 2), puan from mac;
select 'K', :'tarz', lv, aday, en_iyi::int, enerji, taktik from karar;
rollback;
