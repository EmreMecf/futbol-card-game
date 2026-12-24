-- =====================================================================
-- 098 — KAPTANIN HAMLESİ (V2, özellik 03)
-- =====================================================================
-- İlk öğretici dışı maçtan sonra, yedi günlük taktik sorusu dizisi.
--   * Günü SUNUCU belirler (_tr_day, Türkiye saati). O gün herkese aynı soru.
--   * 14 soru sırayla döner; dizi 7 soruyla biter. Kaçırılan gün ilerlemeyi
--     silmez. 14 günden uzun ara veren oyuncu aynı soruyu yeniden görebilir.
--   * Deneme başladığı güne yazılır; ertesi günün sonuna kadar yanıtlanabilir.
--   * İlk yanıt değişmez; sonraki denemeler sınırsız ve ücretsizdir.
--   * Ödül, reklam, para, puan ve maç kaydı YOK.
--   * Sonuç maçın kendi işlevleriyle hesaplanır (tactic_bonus, compare_cards,
--     tactic_cost_for). Doğru yanıt: elden çıkabilecek EN İYİ sonuç.
--
-- Anahtar: captain_daily_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Ölçüm: feature_counters (097), oyuncu bilgisi içermez.
-- =====================================================================

create table if not exists captain_questions (
  no            smallint primary key check (no >= 0),
  theme         text not null,
  rules_version int not null default 5 references game_rule_versions(version),
  position      card_position not null,
  energy        int not null check (energy between 0 and 5),
  am_lead       boolean not null,
  opp_tier      card_tier not null,
  opp_power     int not null,
  opp_tactic    text not null check (is_valid_tactic(opp_tactic)),
  hand          jsonb not null check (jsonb_typeof(hand) = 'array' and jsonb_array_length(hand) between 2 and 3)
);
comment on table captain_questions is '098: gün sırasıyla dönen taktik soruları (no = gün mod soru sayısı).';

insert into captain_questions (no, theme, position, energy, am_lead, opp_tier, opp_power, opp_tactic, hand) values
  ( 0, 'press_breaks_wall',    'MID', 3, true,  'gold',   80, 'defensive_wall', '[{"tier":"gold","power":82},{"tier":"silver","power":78}]'),
  ( 1, 'counter_catches_press','DEF', 2, false, 'gold',   84, 'high_press',     '[{"tier":"gold","power":82},{"tier":"silver","power":70}]'),
  ( 2, 'legend_beats_power',   'FWD', 2, true,  'gold',   92, 'defensive_wall', '[{"tier":"gold","power":88},{"tier":"legend","power":74}]'),
  ( 3, 'wall_when_defending',  'GK',  2, false, 'silver', 79, 'none',           '[{"tier":"gold","power":75},{"tier":"silver","power":72}]'),
  ( 4, 'wall_stops_counter',   'MID', 3, false, 'gold',   80, 'counter_attack', '[{"tier":"gold","power":80},{"tier":"silver","power":73}]'),
  ( 5, 'press_raw_power',      'FWD', 3, true,  'gold',   85, 'none',           '[{"tier":"gold","power":78},{"tier":"silver","power":75}]'),
  ( 6, 'save_the_draw',        'DEF', 2, true,  'gold',   84, 'defensive_wall', '[{"tier":"gold","power":88},{"tier":"silver","power":84}]'),
  ( 7, 'counter_catches_press','FWD', 3, true,  'silver', 78, 'high_press',     '[{"tier":"gold","power":76},{"tier":"silver","power":72},{"tier":"bronze","power":64}]'),
  ( 8, 'legend_duel',          'MID', 3, false, 'legend', 82, 'none',           '[{"tier":"gold","power":90},{"tier":"legend","power":80}]'),
  ( 9, 'wall_stops_counter',   'GK',  2, true,  'silver', 77, 'counter_attack', '[{"tier":"silver","power":76},{"tier":"bronze","power":72}]'),
  (10, 'press_breaks_wall',    'DEF', 4, false, 'gold',   86, 'defensive_wall', '[{"tier":"gold","power":81},{"tier":"silver","power":76}]'),
  (11, 'wall_when_defending',  'MID', 2, false, 'silver', 82, 'none',           '[{"tier":"gold","power":77},{"tier":"silver","power":74}]'),
  (12, 'press_raw_power',      'DEF', 3, false, 'gold',   88, 'none',           '[{"tier":"gold","power":81},{"tier":"silver","power":79}]'),
  (13, 'wall_stops_counter',   'FWD', 5, false, 'gold',   82, 'counter_attack', '[{"tier":"gold","power":82},{"tier":"silver","power":75}]')
on conflict (no) do nothing;

create table if not exists captain_attempts (
  user_id       uuid not null references users(id) on delete cascade,
  day           date not null,
  question_no   smallint not null references captain_questions(no),
  started_at    timestamptz not null default now(),
  hint_used     boolean not null default false, -- ilk yanıttan önce ipucu açıldı
  first_card    smallint,
  first_tactic  text,
  first_correct boolean,
  answered_at   timestamptz,
  solved_at     timestamptz,
  tries         int not null default 0,
  primary key (user_id, day)
);
-- 059 kuralı: her yabancı anahtarın dizini var
create index if not exists captain_questions_rules_version_idx on captain_questions (rules_version);
create index if not exists captain_attempts_question_no_idx on captain_attempts (question_no);
comment on table captain_attempts is '098: oyuncunun günlük sorusu; ilk yanıt değişmez.';

create or replace function captain_series_length() returns int language sql immutable as $$ select 7 $$;

-- Bir kart + taktik denemesinin sonucu; geçersiz hamlede satır dönmez.
-- Kayıtlı olmayan bir pozisyonu da değerlendirir (105 üretirken kullanır).
create or replace function _position_moves(q captain_questions)
returns table (card int, tactic text, my_power int, my_bonus int, opp_bonus int, result int)
language sql stable as $$
  select (h.i - 1)::int, x.kod, (h.k ->> 'power')::int,
         tactic_bonus(x.kod, q.opp_tactic, q.am_lead),
         tactic_bonus(q.opp_tactic, x.kod, not q.am_lead),
         compare_cards((h.k ->> 'tier')::card_tier, (h.k ->> 'power')::int + tactic_bonus(x.kod, q.opp_tactic, q.am_lead),
                       q.opp_tier, q.opp_power + tactic_bonus(q.opp_tactic, x.kod, not q.am_lead))
  from jsonb_array_elements(q.hand) with ordinality h(k, i)
  cross join unnest(array['none', 'high_press', 'counter_attack', 'defensive_wall']) x(kod)
  where tactic_cost_for(q.rules_version, x.kod) <= q.energy;
$$;
create or replace function captain_moves(p_no int)
returns table (card int, tactic text, my_power int, my_bonus int, opp_bonus int, result int)
language sql stable as $$
  select m.* from captain_questions q cross join lateral _position_moves(q) m where q.no = p_no;
$$;

create or replace function captain_question_json(q captain_questions) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'theme', q.theme, 'position', q.position, 'energy', q.energy, 'am_lead', q.am_lead, 'hand', q.hand,
    'opponent', jsonb_build_object('tier', q.opp_tier, 'power', q.opp_power, 'tactic', q.opp_tactic),
    'costs', (select jsonb_object_agg(x, tactic_cost_for(q.rules_version, x))
              from unnest(array['none', 'high_press', 'counter_attack', 'defensive_wall']) x));
$$;

create or replace function captain_question_for(p_day date) returns int
language sql stable as $$
  select ((p_day - date '2026-01-01') % n + n) % n from (select count(*)::int as n from captain_questions) s;
$$;

-- Ana sayfa şeridi: yalnız okur
create or replace function captain_state(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
declare
  v_day date := _tr_day(p_now);
  v_played int;
  a captain_attempts%rowtype;
begin
  if not economy_flag('captain_daily_v1')
     or not exists (select 1 from matches m where m.status = 'finished' and m.mode <> 'tutorial'
                    and (m.player1_id = p_user or m.player2_id = p_user)) then
    return jsonb_build_object('open', false);
  end if;
  select count(*) into v_played from captain_attempts where user_id = p_user and answered_at is not null;
  select * into a from captain_attempts where user_id = p_user and day = v_day;
  return jsonb_build_object(
    -- Dizi bitince son gün özeti görünür, ertesi gün kapanır
    'open', v_played < captain_series_length() or a.answered_at is not null,
    'day', v_day, 'played', least(v_played, captain_series_length()), 'length', captain_series_length(),
    'first_correct', (select count(*) from captain_attempts where user_id = p_user and first_correct),
    'answered', a.answered_at is not null, 'solved', a.solved_at is not null,
    'first_was_correct', a.first_correct);
end;
$$;

-- Soruyu açar; deneme bu güne bağlanır. Tekrar çağırmak kaydı değiştirmez.
create or replace function captain_start(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare
  v_state jsonb := captain_state(p_user, p_now);
  v_day date := _tr_day(p_now);
  v_no int;
  q captain_questions%rowtype;
begin
  if not (v_state ->> 'open')::boolean then return v_state; end if;
  insert into captain_attempts (user_id, day, question_no, started_at)
    values (p_user, v_day, captain_question_for(v_day), p_now) on conflict do nothing;
  if found then perform feature_count('captain_daily', 'started'); end if;
  select question_no into v_no from captain_attempts where user_id = p_user and day = v_day;
  select * into q from captain_questions where no = v_no;
  return v_state || jsonb_build_object('question', captain_question_json(q));
end;
$$;

create or replace function captain_answer(p_user uuid, p_day date, p_card int, p_tactic text,
                                          p_hint boolean default false, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare
  a captain_attempts%rowtype;
  m record;
  v_ok boolean;
  v_first boolean;
begin
  if not economy_flag('captain_daily_v1') then
    raise exception 'captain_closed: Günün sorusu şu an kapalı.';
  end if;
  -- Aynı anda gelen iki yanıttan yalnız biri "ilk" olur
  select * into a from captain_attempts where user_id = p_user and day = p_day for update;
  if not found then raise exception 'captain_attempt_not_found: Önce soruyu aç.'; end if;
  if p_day < _tr_day(p_now) - 1 then raise exception 'captain_day_closed: Bu sorunun süresi doldu.'; end if;

  select * into m from captain_moves(a.question_no) x where x.card = p_card and x.tactic = p_tactic;
  if not found then raise exception 'captain_invalid_move: Bu hamle yapılamaz.'; end if;
  v_ok := m.result = (select max(result) from captain_moves(a.question_no));
  v_first := a.answered_at is null;

  update captain_attempts set tries = tries + 1,
    hint_used     = case when v_first then coalesce(p_hint, false) else hint_used end,
    first_card    = case when v_first then p_card else first_card end,
    first_tactic  = case when v_first then p_tactic else first_tactic end,
    first_correct = case when v_first then v_ok else first_correct end,
    answered_at   = coalesce(answered_at, p_now),
    solved_at     = case when v_ok then coalesce(solved_at, p_now) else solved_at end
  where user_id = p_user and day = p_day;

  if v_first then
    perform feature_count('captain_daily', 'answered');
    if v_ok then perform feature_count('captain_daily', 'first_correct'); end if;
    if p_hint then perform feature_count('captain_daily', 'hint_before_answer'); end if;
    if (select count(*) from captain_attempts where user_id = p_user and answered_at is not null) = captain_series_length() then
      perform feature_count('captain_daily', 'series_completed');
    end if;
  elsif v_ok and a.solved_at is null then
    perform feature_count('captain_daily', 'solved_on_retry');
  end if;

  return captain_state(p_user, p_now) || jsonb_build_object('answer', jsonb_build_object(
    'card', m.card, 'tactic', m.tactic, 'correct', v_ok, 'first', v_first, 'result', m.result,
    'my_power', m.my_power, 'my_bonus', m.my_bonus,
    'opp_power', (select opp_power from captain_questions where no = a.question_no), 'opp_bonus', m.opp_bonus));
end;
$$;

-- Hesap silinince günlük soru kaydı da silinir (095 tetikleyicisi)
create or replace function _deleted_behaviour() returns trigger
language plpgsql as $$
begin
  perform _forget_behaviour(new.id);
  delete from captain_attempts where user_id = new.id;
  return null;
end;
$$;

-- Yönetim paneli: özellik sayaçları (097 ve sonrası)
create or replace function admin_feature_counters(p_actor uuid, p_days int default 30) returns jsonb
language plpgsql stable as $$
declare v_days int := least(greatest(coalesce(p_days, 30), 1), 180);
begin
  perform _admin_require(p_actor, 'viewer');
  return jsonb_build_object('days', v_days, 'rows', coalesce((
    select jsonb_agg(to_jsonb(s) order by s.feature, s.event) from (
      select feature, event, sum(n) as total,
             coalesce(sum(n) filter (where day > _tr_day(now()) - 7), 0) as last7
      from feature_counters where day > _tr_day(now()) - v_days group by feature, event) s), '[]'::jsonb));
end;
$$;
