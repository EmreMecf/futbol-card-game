-- =====================================================================
-- 105 — HAFTALIK TAKTİK TURNUVASI (V2, özellik 09)
-- =====================================================================
--   * Hafta pazartesi 00:00 – pazartesi 00:00 (Türkiye saati). On pozisyon
--     herkeste aynı ve aynı sırada; haftanın ilk açılışında bir kez üretilir.
--   * Pozisyonlar Kaptanın Hamlesi tablosuna yazılır (098: week, slot dolu);
--     sonuç aynı işlevle, oyunun kendi kurallarıyla hesaplanır. Üretilen
--     pozisyon 098'in öğretim koşullarını sağlamıyorsa atılır.
--   * Kişi başına tek katılım: pozisyon başına İLK yanıt yazılır ve değişmez
--     (birincil anahtar). Kopan oyuncu kaldığı pozisyondan sürer.
--   * Doğru başına 100 puan. Doğru: elden çıkabilecek EN İYİ sonuç.
--   * Hafta bitene kadar doğru/yanlış, puan, sıra, konu ve çözüm DÖNMEZ.
--     Bitince bir hafta boyunca sıralama ve çözümler görünür.
--   * Eşit puana eşit sıra: rank() (1, 1, 3). Süre eşitliği bozmaz.
--   * Ödül, reklam, para, puan (MMR) ve maç kaydı YOK.
--
-- Anahtar: tactic_tournament_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Hafta işlevleri 104'ten: club_week, _club_week_start.
-- =====================================================================

alter table captain_questions add column if not exists week date;
alter table captain_questions add column if not exists slot smallint check (slot between 1 and 10);
create unique index if not exists captain_questions_week_slot on captain_questions (week, slot);
comment on column captain_questions.week is '105: turnuva haftası (pazartesi). Boş = günlük soru.';

-- Günlük soru yalnız kendi sorularından döner
create or replace function captain_question_for(p_day date) returns int
language sql stable as $$
  select ((p_day - date '2026-01-01') % n + n) % n
  from (select count(*)::int as n from captain_questions where week is null) s;
$$;

create table if not exists tactic_tournament_answers (
  user_id      uuid not null references users(id) on delete cascade,
  week         date not null,
  slot         smallint not null,
  card         smallint not null,
  tactic       text not null,
  correct      boolean not null,
  answered_at  timestamptz not null default now(),
  primary key (user_id, week, slot),
  foreign key (week, slot) references captain_questions (week, slot)
);
create index if not exists tactic_tournament_answers_week_idx on tactic_tournament_answers (week, slot);
comment on table tactic_tournament_answers is '105: turnuvanın ilk yanıtları; değişmez.';

-- Pozisyon öğretici mi? (098 testinin koşulları)
--   en iyi sonuç konunun dediği; hamlelerin en çok yarısı doğru; en güçlü
--   kartı taktiksiz oynamak yanlış; çözüm konunun kuralını gerçekten kullanır
create or replace function _position_ok(q captain_questions) returns boolean
language sql stable as $$
  with m as (select x.*, q.hand -> x.card ->> 'tier' as tier from _position_moves(q) x),
       b as (select max(result) as best, count(*) as n from m),
       w as (select m.* from m, b where m.result = b.best)
  select b.best = (case when q.theme = 'save_the_draw' then 0 else 1 end)
     and (select count(*) from w) * 2 <= b.n
     and (select max(result) from m where tactic = 'none' and my_power = (select max(my_power) from m)) < b.best
     and case q.theme
       when 'press_breaks_wall'     then q.opp_tactic = 'defensive_wall' and not exists (select 1 from w where tactic <> 'high_press')
       when 'press_raw_power'       then q.opp_tactic = 'none' and not exists (select 1 from w where tactic <> 'high_press')
       when 'counter_catches_press' then q.opp_tactic = 'high_press' and not exists (select 1 from w where tactic <> 'counter_attack')
       when 'wall_stops_counter'    then q.opp_tactic = 'counter_attack' and not exists (select 1 from w where tactic <> 'defensive_wall')
       when 'wall_when_defending'   then not q.am_lead and q.opp_tactic = 'none' and not exists (select 1 from w where tactic <> 'defensive_wall')
       when 'save_the_draw'         then true
       when 'legend_beats_power'    then q.opp_tier <> 'legend' and not exists (select 1 from w where tier <> 'legend')
       when 'legend_duel'           then q.opp_tier = 'legend' and not exists (select 1 from w where tier <> 'legend')
       else false end
  from b;
$$;

create or replace function _random_position_card(p_tier text) returns jsonb
language sql volatile as $$
  select jsonb_build_object('tier', p_tier, 'power', case p_tier
    when 'bronze' then 60 + floor(random() * 10)::int when 'silver' then 68 + floor(random() * 13)::int
    when 'gold' then 75 + floor(random() * 18)::int else 74 + floor(random() * 17)::int end)
$$;

-- Haftanın on pozisyonunu bir kez üretir. Rastgele üretilir ve saklanır:
-- önceden tahmin edilemez, sonra değişmez.
create or replace function tactic_tournament_prepare(p_week date) returns void
language plpgsql as $$
declare
  konu text[] := array['press_breaks_wall', 'counter_catches_press', 'legend_beats_power', 'wall_when_defending',
                       'wall_stops_counter', 'press_raw_power', 'save_the_draw', 'legend_duel'];
  q captain_questions%rowtype;
  v_opp jsonb;
  v_slot int := 0;
begin
  if (select count(*) from captain_questions where week = p_week) = 10 then return; end if;
  perform pg_advisory_xact_lock(hashtext('tactic_tournament_prepare'));
  if exists (select 1 from captain_questions where week = p_week) then return; end if;
  -- Sekiz konu birer kez, ikisi rastgele ikinci kez; sıra karışık
  konu := array(select k from unnest(konu || array(select k from unnest(konu) k order by random() limit 2)) k order by random());
  q.rules_version := 5;
  q.week := p_week;
  foreach q.theme in array konu loop
    v_slot := v_slot + 1;
    for i in 1..5000 loop
      if i = 5000 then raise exception 'Turnuva pozisyonu uretilemedi: %', q.theme; end if;
      q.position := (array['GK', 'DEF', 'MID', 'FWD']::card_position[])[1 + floor(random() * 4)::int];
      q.energy := 2 + floor(random() * 4)::int;
      q.am_lead := q.theme <> 'wall_when_defending' and random() < 0.5;
      q.opp_tactic := case q.theme
        when 'press_breaks_wall' then 'defensive_wall' when 'counter_catches_press' then 'high_press'
        when 'wall_stops_counter' then 'counter_attack' when 'press_raw_power' then 'none' when 'wall_when_defending' then 'none'
        else (array['none', 'high_press', 'counter_attack', 'defensive_wall'])[1 + floor(random() * 4)::int] end;
      v_opp := _random_position_card(case when q.theme = 'legend_duel' then 'legend' when random() < 0.6 then 'gold' else 'silver' end);
      q.opp_tier := (v_opp ->> 'tier')::card_tier;
      q.opp_power := (v_opp ->> 'power')::int;
      -- Kartlar güce göre dizilir: kartın yeri çözümü ele vermez
      q.hand := (select jsonb_agg(c order by (c ->> 'power')::int desc, c ->> 'tier') from (
        select distinct _random_position_card(case
          when g = 1 and q.theme in ('legend_beats_power', 'legend_duel') then 'legend'
          when random() < 0.5 then 'gold' when random() < 0.7 then 'silver' else 'bronze' end) as c
        from generate_series(1, 2 + floor(random() * 2)::int) g) h);
      continue when jsonb_array_length(q.hand) < 2;
      exit when _position_ok(q) and not exists (select 1 from captain_questions e
        where e.hand = q.hand and e.opp_power = q.opp_power and e.opp_tactic = q.opp_tactic);
    end loop;
    q.slot := v_slot;
    -- 1000'den başlar: günlük soru numaralarıyla karışmaz
    q.no := (select greatest(999, max(no)) + 1 from captain_questions);
    insert into captain_questions select q.*;
  end loop;
end;
$$;

-- Bir haftanın sıralaması; askıdaki ve silinen hesaplar yer almaz
create or replace function _tournament_ranking(p_week date)
returns table (user_id uuid, username text, score int, answered int, place int)
language sql stable as $$
  select u.id, u.username::text, a.puan, a.n, (rank() over (order by a.puan desc))::int
  from (select t.user_id, (count(*) filter (where t.correct) * 100)::int as puan, count(*)::int as n
        from tactic_tournament_answers t where t.week = p_week group by t.user_id) a
  join users u on u.id = a.user_id where not u.is_banned and u.deleted_at is null
$$;

create or replace function tactic_tournament_state(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
declare
  v_week date := club_week(p_now);
begin
  if not economy_flag('tactic_tournament_v1')
     or not exists (select 1 from matches m where m.status = 'finished' and m.mode <> 'tutorial'
                    and (m.player1_id = p_user or m.player2_id = p_user)) then
    return jsonb_build_object('open', false);
  end if;
  -- Doğru sayısı ve puan burada bilerek YOK
  return jsonb_build_object('open', true, 'week', v_week, 'server_time', p_now, 'ends_at', _club_week_start(v_week + 7), 'total', 10,
    'answered', (select count(*) from tactic_tournament_answers where user_id = p_user and week = v_week),
    'has_result', exists (select 1 from tactic_tournament_answers where week = v_week - 7),
    'played_last', exists (select 1 from tactic_tournament_answers where week = v_week - 7 and user_id = p_user));
end;
$$;

create or replace function _tournament_with_question(p_user uuid, p_now timestamptz) returns jsonb
language plpgsql stable as $$
declare
  v jsonb := tactic_tournament_state(p_user, p_now);
  q captain_questions%rowtype;
begin
  select * into q from captain_questions where week = (v ->> 'week')::date and slot = (v ->> 'answered')::int + 1;
  if not found then return v; end if;
  -- Konu adı çözümü ele verir; gönderilmez
  return v || jsonb_build_object('question', (captain_question_json(q) - 'theme') || jsonb_build_object('slot', q.slot));
end;
$$;

-- Haftanın sorularını hazırlar ve sıradaki soruyu verir. Oyuncu kaydı yazmaz.
create or replace function tactic_tournament_start(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
begin
  if not (tactic_tournament_state(p_user, p_now) ->> 'open')::boolean then
    return jsonb_build_object('open', false);
  end if;
  perform tactic_tournament_prepare(club_week(p_now));
  return _tournament_with_question(p_user, p_now);
end;
$$;

create or replace function tactic_tournament_answer(p_user uuid, p_week date, p_slot int, p_card int, p_tactic text,
                                                    p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare
  v jsonb := tactic_tournament_state(p_user, p_now);
  q captain_questions%rowtype;
  v_result int;
  v_new boolean;
begin
  if not (v ->> 'open')::boolean then raise exception 'tournament_closed: Turnuva şu an kapalı.'; end if;
  if p_week is distinct from (v ->> 'week')::date then
    raise exception 'tournament_ended: Bu haftanın turnuvası bitti.';
  end if;
  select * into q from captain_questions where week = p_week and slot = p_slot;
  if not found or p_slot > (v ->> 'answered')::int + 1 then raise exception 'tournament_wrong_slot: Sıradaki soruyu yanıtla.'; end if;
  select m.result into v_result from _position_moves(q) m where m.card = p_card and m.tactic = p_tactic;
  if not found then raise exception 'tournament_invalid_move: Bu hamle yapılamaz.'; end if;
  insert into tactic_tournament_answers (user_id, week, slot, card, tactic, correct, answered_at)
    values (p_user, p_week, p_slot, p_card, p_tactic, v_result = (select max(result) from _position_moves(q)), p_now)
    on conflict do nothing;
  v_new := found;
  if v_new and p_slot = 1 then perform feature_count('tactic_tournament', 'started'); end if;
  if v_new and p_slot = 10 then perform feature_count('tactic_tournament', 'finished'); end if;
  return _tournament_with_question(p_user, p_now)
    -- Yanlış: bu soruya daha önce BAŞKA bir yanıt yazılmış (iki cihaz)
    || jsonb_build_object('recorded', exists (select 1 from tactic_tournament_answers
         where user_id = p_user and week = p_week and slot = p_slot and card = p_card and tactic = p_tactic));
end;
$$;

-- BİTEN son haftanın sıralaması ve çözümleri; süren hafta için yanıt vermez
create or replace function tactic_tournament_result(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
declare
  v_week date := club_week(p_now) - 7;
begin
  if not (tactic_tournament_state(p_user, p_now) ->> 'open')::boolean then
    raise exception 'tournament_closed: Turnuva şu an kapalı.';
  end if;
  return jsonb_build_object('week', v_week, 'total', 10,
    'players', (select count(*) from _tournament_ranking(v_week)),
    'me', (select jsonb_build_object('place', r.place, 'score', r.score, 'answered', r.answered) from _tournament_ranking(v_week) r where r.user_id = p_user),
    'top', (select coalesce(jsonb_agg(jsonb_build_object('id', r.user_id, 'username', r.username, 'place', r.place, 'score', r.score, 'me', r.user_id = p_user)
                            order by r.place, lower(r.username)), '[]'::jsonb)
            from (select * from _tournament_ranking(v_week) order by place, lower(username) limit 50) r),
    'questions', (select coalesce(jsonb_agg(captain_question_json(q) || jsonb_build_object('slot', q.slot,
        'mine', (select _tournament_move_json(q, a.card, a.tactic) from tactic_tournament_answers a
                 where a.user_id = p_user and a.week = q.week and a.slot = q.slot),
        -- Birden çok doğru varsa en az enerji harcayan gösterilir
        'best', (select _tournament_move_json(q, m.card, m.tactic) from _position_moves(q) m
                 order by m.result desc, tactic_cost_for(q.rules_version, m.tactic), m.card limit 1)) order by q.slot), '[]'::jsonb)
      from captain_questions q where q.week = v_week and exists (select 1 from tactic_tournament_answers where week = v_week)));
end;
$$;

-- 098 yanıtıyla aynı biçim
create or replace function _tournament_move_json(q captain_questions, p_card int, p_tactic text) returns jsonb
language sql stable as $$
  select jsonb_build_object('card', m.card, 'tactic', m.tactic, 'result', m.result, 'first', true,
    'correct', m.result = (select max(result) from _position_moves(q)),
    'my_power', m.my_power, 'my_bonus', m.my_bonus, 'opp_power', q.opp_power, 'opp_bonus', m.opp_bonus)
  from _position_moves(q) m where m.card = p_card and m.tactic = p_tactic
$$;

-- Hesap silinince turnuva yanıtları da silinir (104 gövdesi + son satır)
create or replace function _deleted_behaviour() returns trigger
language plpgsql as $$
begin
  perform _forget_behaviour(new.id);
  delete from captain_attempts where user_id = new.id;
  delete from weekend_cup_runs where user_id = new.id;
  delete from user_showcase where user_id = new.id;
  delete from club_invites where from_id = new.id or to_id = new.id;
  delete from club_cheers where user_id = new.id;
  delete from tactic_tournament_answers where user_id = new.id;
  return null;
end;
$$;
