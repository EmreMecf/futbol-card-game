-- 112: do not conflate event completion with receipt of the reward.
alter table match_players add column if not exists initial_energy int;
-- No retroactive payouts. Only newly failed payments enter the retry queue.
create table if not exists event_reward_pending (
  user_id uuid not null references users(id) on delete cascade,
  kind text not null check(kind in ('daily_match','match_series')),
  period_start date not null,
  match_id uuid not null references matches(id) on delete cascade,
  amount int not null check(amount>0),
  due_at timestamptz not null default now(),
  attempts int not null default 0,
  primary key(user_id,kind,period_start)
);
create index if not exists idx_event_reward_due on event_reward_pending(due_at);
create index if not exists idx_event_reward_match on event_reward_pending(match_id);

create or replace function _settle_event_reward(p event_reward_pending) returns void
language plpgsql as $$
begin
  perform _ledger_add(p.user_id, p.kind, p.amount, '{}'::jsonb, p.kind, p.match_id::text,
    p.kind || ':' || to_char(p.period_start,'YYYY-MM-DD') || ':' || p.user_id);
  if p.kind='daily_match' then
    update daily_match_plays set coins=p.amount where match_id=p.match_id and user_id=p.user_id and won and day=p.period_start;
  else
    update match_series_plays set coins=p.amount where match_id=p.match_id and user_id=p.user_id and slot=10 and week=p.period_start;
  end if;
  if not found then raise exception 'Event reward no longer matches play'; end if;
  perform feature_count(p.kind, case when p.kind='daily_match' then 'day_won' else 'finished' end);
  delete from event_reward_pending where user_id=p.user_id and kind=p.kind and period_start=p.period_start;
exception when others then
  update event_reward_pending set attempts=attempts+1, due_at=now()+make_interval(mins=>least(60,attempts+1))
    where user_id=p.user_id and kind=p.kind and period_start=p.period_start;
  if p.attempts in (0,5,24) then
    insert into economy_errors(context,user_id,source_id,error) values (p.kind,p.user_id,p.match_id::text,sqlerrm);
  end if;
end $$;

create or replace function repair_event_rewards() returns int language plpgsql as $$
declare r event_reward_pending; n int:=0;
begin
  for r in select q.* from event_reward_pending q join users u on u.id=q.user_id
     where q.due_at<=now() and u.deleted_at is null and not u.is_banned
     order by due_at limit 25 for update of q skip locked loop
    perform _settle_event_reward(r);
    n:=n+1;
  end loop;
  return n;
end $$;

create or replace function _daily_match_on_finished() returns trigger language plpgsql as $$
declare p daily_match_plays; r event_reward_pending;
begin
  update daily_match_plays set won=(new.winner_id is not distinct from user_id)
    where match_id=new.id and won is null returning * into p;
  if not found or not p.won then return null; end if;
  perform 1 from users where id=p.user_id for update;
  if exists (select from daily_match_plays where user_id=p.user_id and day=p.day and coins>0) then return null; end if;
  insert into event_reward_pending(user_id,kind,period_start,match_id,amount)
    values(p.user_id,'daily_match',p.day,new.id,_daily_match_coins()) on conflict do nothing returning * into r;
  if found then perform _settle_event_reward(r); end if;
  return null;
exception when others then
  insert into economy_errors(context,user_id,source_id,error) values ('daily_match',p.user_id,new.id::text,sqlerrm);
  return null;
end $$;

create or replace function _match_series_on_finished() returns trigger language plpgsql as $$
declare p match_series_plays; r event_reward_pending;
begin
  update match_series_plays set points=case when new.winner_id is null then 50 when new.winner_id=user_id then 100 else 0 end
    where match_id=new.id and points is null returning * into p;
  if not found or p.slot<>10 or p.coins>0 then return null; end if;
  insert into event_reward_pending(user_id,kind,period_start,match_id,amount)
    values(p.user_id,'match_series',p.week,new.id,_series_coins()) on conflict do nothing returning * into r;
  if found then perform _settle_event_reward(r); end if;
  return null;
exception when others then
  insert into economy_errors(context,user_id,source_id,error) values ('match_series',p.user_id,new.id::text,sqlerrm);
  return null;
end $$;

create or replace function daily_match_state(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
declare
  v_day   date := _tr_day(p_now);
  v_week  date := date_trunc('week', _tr_day(p_now)::timestamp)::date;
  d       daily_match_modes%rowtype;
begin
  -- İlk öğretici dışı maçtan önce görünmez
  if not economy_flag('daily_match_v1')
     or not exists (select 1 from matches m where m.status = 'finished' and m.mode <> 'tutorial'
                    and (m.player1_id = p_user or m.player2_id = p_user)) then
    return jsonb_build_object('open', false);
  end if;
  select * into d from daily_match_modes where weekday = extract(isodow from v_day)::int;
  return jsonb_build_object(
    'open', true, 'reward_coins', _daily_match_coins(),
    'reward_paid', exists(select from daily_match_plays where user_id=p_user and day=v_day and coins>0), 'day', v_day, 'mode', d.code, 'server_time', p_now,
    'ends_at', (v_day + 1)::timestamp at time zone 'Europe/Istanbul',
    'won_today', exists (select 1 from daily_match_plays where user_id = p_user and day = v_day and won),
    -- Bu hafta tamamlanan günler (1 = pazartesi)
    'week_days', coalesce((select jsonb_agg(x order by x) from (
      select distinct extract(isodow from day)::int as x from daily_match_plays
      where user_id = p_user and won and day >= v_week and day < v_week + 7) g), '[]'::jsonb),
    'week', (select jsonb_agg(code order by weekday) from daily_match_modes),
    'match_id', (select p.match_id from daily_match_plays p join matches m on m.id = p.match_id
                 where p.user_id = p_user and m.status = 'active' limit 1),
    'cards', (select jsonb_agg(jsonb_build_object('slug', c.slug, 'name', c.name, 'position', c.position, 'tier', c.tier, 'power', c.power))
              from daily_match_cards(v_day) c));
end;
$$;

create or replace function match_series_state(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
declare
  v_week date := club_week(p_now);
  v_next int;
begin
  -- İlk öğretici dışı maçtan önce görünmez
  if not economy_flag('match_series_v1')
     or not exists (select 1 from matches m where m.status = 'finished' and m.mode <> 'tutorial'
                    and (m.player1_id = p_user or m.player2_id = p_user)) then
    return jsonb_build_object('open', false);
  end if;
  select coalesce(max(slot), 0) + 1 into v_next from match_series_plays where user_id = p_user and week = v_week;
  return jsonb_build_object(
    'open', true, 'reward_coins', _series_coins(),
    'reward_paid', exists(select from match_series_plays where user_id=p_user and week=v_week and slot=10 and coins>0), 'week', v_week, 'server_time', p_now, 'ends_at', _club_week_start(v_week + 7),
    'matches', (select jsonb_agg(jsonb_build_object('slot', s, 'mode', d.code, 'played', p.slot is not null, 'points', p.points) order by s)
                from generate_series(1, 10) s
                join daily_match_modes d on d.weekday = extract(isodow from _series_day(v_week, s))::int
                left join match_series_plays p on p.user_id = p_user and p.week = v_week and p.slot = s),
    'match_id', (select p.match_id from match_series_plays p join matches m on m.id = p.match_id
                 where p.user_id = p_user and m.status = 'active' limit 1),
    'cards', case when v_next > 10 or exists (select from match_series_plays z join matches m on m.id=z.match_id where z.user_id=p_user and m.status='active') then '[]'::jsonb else
      (select jsonb_agg(jsonb_build_object('slug', c.slug, 'name', c.name, 'position', c.position, 'tier', c.tier, 'power', c.power))
       from daily_match_cards(_series_day(v_week, v_next)) c) end);
end;
$$;

create or replace function daily_match_start(p_user uuid, p_now timestamptz default now()) returns json
language plpgsql as $$
declare
  v_day    date := _tr_day(p_now);
  d        daily_match_modes%rowtype;
  v_active uuid;
  v_match  uuid;
begin
  -- Eşleştirme kilidi: aynı anda canlı maç ya da ikinci etkinlik maçı kurulmaz
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  v_active := get_active_match_id(p_user);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;
  if (select is_banned from users where id = p_user) then
    raise exception 'Hesabiniz askiya alinmis.';
  end if;
  if not (daily_match_state(p_user, p_now) ->> 'open')::boolean then
    raise exception 'daily_match_closed: Günün maçı şu an kapalı.';
  end if;
  select * into d from daily_match_modes where weekday = extract(isodow from v_day)::int;
  v_match := _ready_match(p_user, d.rules_version, array(select card_id from daily_match_cards(v_day)));
  update match_players set energy = d.start_energy, initial_energy = d.start_energy where match_id = v_match;
  insert into daily_match_plays (match_id, user_id, day) values (v_match, p_user, v_day);
  perform feature_count('daily_match', 'played');
  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'training');
end;
$$;

create or replace function match_series_start(p_user uuid, p_now timestamptz default now()) returns json
language plpgsql as $$
declare
  v_week   date := club_week(p_now);
  v_slot   int;
  v_day    date;
  d        daily_match_modes%rowtype;
  v_active uuid;
  v_match  uuid;
begin
  -- Eşleştirme kilidi: aynı anda canlı maç ya da ikinci etkinlik maçı kurulmaz
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  v_active := get_active_match_id(p_user);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;
  if (select is_banned from users where id = p_user) then
    raise exception 'Hesabiniz askiya alinmis.';
  end if;
  if not (match_series_state(p_user, p_now) ->> 'open')::boolean then
    raise exception 'series_closed: Maç serisi şu an kapalı.';
  end if;
  select coalesce(max(slot), 0) + 1 into v_slot from match_series_plays where user_id = p_user and week = v_week;
  if v_slot > 10 then
    raise exception 'series_completed: Bu haftanın on maçını oynadın.';
  end if;
  v_day := _series_day(v_week, v_slot);
  select * into d from daily_match_modes where weekday = extract(isodow from v_day)::int;
  v_match := _ready_match(p_user, d.rules_version, array(select card_id from daily_match_cards(v_day)));
  update match_players set energy = d.start_energy, initial_energy = d.start_energy where match_id = v_match;
  insert into match_series_plays (user_id, week, slot, match_id, started_at) values (p_user, v_week, v_slot, v_match, p_now);
  if v_slot = 1 then perform feature_count('match_series', 'started'); end if;
  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'training');
end;
$$;

create or replace function match_turning_point(p_user uuid, p_match uuid) returns jsonb
language plpgsql stable as $$
declare
  m        matches%rowtype;
  t        record;
  v_energy int := tactic_start_energy();
  v_pot    int := 0;
  v_stake  int;
  v_next   int := 1;
  v_cmp    int;
  v_opts   jsonb;
  v_can    boolean;
  v_rank   int[];
  v_best   int[];
  v_out    jsonb;
begin
  select * into m from matches where id = p_match;
  if not found or (p_user in (m.player1_id, m.player2_id)) is not true then
    raise exception 'Bu macin oyuncusu degilsiniz.';
  end if;
  if not economy_flag('turning_point_v1') or m.status <> 'finished' or not rules_tactics_enabled(m.rules_version) then
    return null;
  end if;

  -- Read the initial energy saved at kickoff, never infer it from the final hand.
  select initial_energy into v_energy from match_players where match_id=p_match and user_id=p_user;
  if v_energy is null then
    if exists(select from daily_match_plays where match_id=p_match)
       or exists(select from match_series_plays where match_id=p_match) then return null; end if;
    v_energy := tactic_start_energy();
  end if;
  for t in
    select r.round_number as no, r.winner_id, r.is_draw, cardinality(r.cards_won) as won,
           a.user_card_id as my_card, a.is_pass as my_pass, a.tactic as my_tactic, a.tactic_bonus as my_bonus,
           a.is_lead, a.position, a.tier as my_tier, a.power + coalesce(a.chemistry, 0) as my_power,
           b.id as opp_move, b.is_pass as opp_pass, b.tactic as opp_tactic, b.tactic_bonus as opp_bonus,
           b.is_lead as opp_lead, b.tier as opp_tier, b.power + coalesce(b.chemistry, 0) as opp_power,
           c.full_name as opp_name, c.slug as opp_slug
    from match_rounds r
    left join match_moves a on a.match_id = r.match_id and a.round_number = r.round_number and a.user_id = p_user
    left join match_moves b on b.match_id = r.match_id and b.round_number = r.round_number and b.user_id <> p_user
    left join cards c on c.id = b.card_id
    where r.match_id = p_match order by r.round_number
  loop
    -- Zincir kopuksa o anki enerji ve masadaki kart bilinemez
    if t.no <> v_next or t.my_tactic is null or t.opp_move is null
       or tactic_cost_for(m.rules_version, t.my_tactic) > v_energy then
      return null;
    end if;
    v_next := v_next + 1;
    v_stake := v_pot + (not t.my_pass)::int + (not t.opp_pass)::int;
    if not t.is_draw and t.won <> v_stake then return null; end if;
    v_pot := case when t.is_draw then v_stake else 0 end;

    if not t.my_pass and not t.opp_pass then
      if t.my_power is null or t.opp_power is null or t.my_tier is null or t.opp_tier is null then return null; end if;
      v_cmp := compare_cards(t.my_tier, t.my_power + tactic_bonus(t.my_tactic, t.opp_tactic, t.is_lead),
                             t.opp_tier, t.opp_power + tactic_bonus(t.opp_tactic, t.my_tactic, t.opp_lead));
      if v_cmp <> (case when t.is_draw then 0 when t.winner_id = p_user then 1 else -1 end) then return null; end if;

      select jsonb_agg(jsonb_build_object('card', o.user_card_id, 'tactic', o.kod, 'my_total', o.benim,
                                          'opponent_total', o.onun, 'result', o.sonuc) order by o.guc desc, o.user_card_id, o.sira),
             coalesce(bool_or(o.sonuc = 1), false)
      into v_opts, v_can
      from (
        select h.user_card_id, x.kod, x.sira, h.power + coalesce(h.chemistry, 0) as guc,
               h.power + coalesce(h.chemistry, 0) + tactic_bonus(x.kod, t.opp_tactic, t.is_lead) as benim,
               t.opp_power + tactic_bonus(t.opp_tactic, x.kod, t.opp_lead) as onun,
               compare_cards(h.tier, h.power + coalesce(h.chemistry, 0) + tactic_bonus(x.kod, t.opp_tactic, t.is_lead),
                             t.opp_tier, t.opp_power + tactic_bonus(t.opp_tactic, x.kod, t.opp_lead)) as sonuc
        from match_hands h
        cross join (values ('none', 0), ('high_press', 1), ('counter_attack', 2), ('defensive_wall', 3)) x(kod, sira)
        where h.match_id = p_match and h.user_id = p_user and h.position = t.position
          and (h.played_round is null or h.played_round >= t.no)
          and tactic_cost_for(m.rules_version, x.kod) <= v_energy
      ) o;

      -- Oynanan kart elde yoksa (kart sonradan silinmiş) karşılaştırma eksiktir
      if v_opts @> jsonb_build_array(jsonb_build_object('card', t.my_card, 'tactic', t.my_tactic)) then
        v_rank := array[(v_cmp < 1 and v_can)::int, v_stake, t.no];
        if v_best is null or v_rank > v_best then
          v_best := v_rank;
          v_out := jsonb_build_object(
            'round', t.no, 'at_stake', v_stake, 'result', v_cmp, 'am_lead', t.is_lead,
            'position', t.position, 'energy', v_energy, 'can_win', v_can,
            'mine', jsonb_build_object('card', t.my_card, 'tactic', t.my_tactic,
              'bonus', t.my_bonus, 'total', t.my_power + t.my_bonus),
            'opponent', jsonb_build_object('name', t.opp_name, 'slug', t.opp_slug, 'tier', t.opp_tier,
              'power', t.opp_power, 'tactic', t.opp_tactic, 'bonus', t.opp_bonus, 'total', t.opp_power + t.opp_bonus),
            'options', v_opts);
        end if;
      end if;
    end if;

    v_energy := least(tactic_max_energy(), v_energy - tactic_cost_for(m.rules_version, t.my_tactic) + tactic_energy_per_round());
  end loop;

  if v_out is null then return null; end if;
  return v_out || jsonb_build_object('cards', (
    select jsonb_agg(jsonb_build_object('id', h.user_card_id, 'name', c.full_name, 'slug', c.slug, 'tier', h.tier,
                                        'power', h.power + coalesce(h.chemistry, 0)) order by h.power + coalesce(h.chemistry, 0) desc, h.user_card_id)
    from match_hands h join cards c on c.id = h.card_id
    where h.match_id = p_match
      and h.user_card_id::text in (select x ->> 'card' from jsonb_array_elements(v_out -> 'options') x)));
end;
$$;

