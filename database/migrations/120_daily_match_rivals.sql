-- =====================================================================
-- 120: GÜNÜN MAÇI'NDA GERÇEK RAKİP
-- =====================================================================
-- Proje sahibi onayladı ve açık istedi (25.12.2026).
--   * Oyuncu OYNA deyince 10 saniye gerçek rakip aranır; çıkmazsa bugünkü
--     gibi bot gelir. İki taraf aynı günün aynı hazır kartlarıyla oynar.
--   * Ödül aynı: günün İLK galibiyetine 50 altın, her oyuncuya ayrı.
--     Kupa, giriş enerjisi, sandık ve oyuncunun kendi kartları değişmez.
--   * Arama kimliği göndermeyen eski uygulama bugünkü gibi hemen botla oynar.
--   * Dereceli eşleştirme kuyruğuna ve kurallarına dokunulmaz.
--
-- Anahtar: daily_match_pvp_v1 (bu göç BİR KEZ açar). Kapalıyken herkes
-- bekletilmeden botla eşleşir.
-- =====================================================================

-- Aynı maçta artık iki oyuncunun da kaydı olabilir
alter table daily_match_plays drop constraint if exists daily_match_plays_pkey;
alter table daily_match_plays add constraint daily_match_plays_pkey primary key (match_id, user_id);

create table if not exists daily_match_queue (
  user_id    uuid primary key references users(id) on delete cascade,
  search_id  uuid not null,
  day        date not null,
  created_at timestamptz not null,
  seen_at    timestamptz not null            -- son yoklama
);
create index if not exists daily_match_queue_wait_idx on daily_match_queue (day, created_at);
comment on table daily_match_queue is '120: günün maçında rakip bekleyenler; kayıt en çok bir dakika yaşar.';

create or replace function _daily_match_wait_seconds() returns int language sql immutable as $$ select 10 $$;

-- 100 gövdesi + gerçek rakip. p_rival null ise rakip bottur. Hazır kartlar
-- iki durumda da bot hesabının üstünde durur.
drop function if exists _ready_match(uuid, int, uuid[]);
create or replace function _ready_match(p_user uuid, p_rules int, p_cards uuid[], p_rival uuid default null) returns uuid
language plpgsql as $$
declare
  c        cards%rowtype;
  v_bot    uuid := _bot_pick(p_user);
  v_rival  uuid := coalesce(p_rival, v_bot);                              -- 120
  v_deck   uuid;
  v_match  uuid;
  v_first  uuid := case when random() < 0.5 then p_user else v_rival end;
  v_uc     uuid;
  v_taraf  uuid;
begin
  delete from matchmaking_queue where user_id in (p_user, v_rival);       -- 120
  select id into v_deck from decks where owner_id = v_bot and is_active;
  if v_deck is null then
    insert into decks (owner_id, name, is_active) values (v_bot, 'Kadro', true) returning id into v_deck;
  end if;

  perform set_config('futbol.rules_version_override', p_rules::text, true);
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, mode)
  values (v_rival, p_user, v_first, v_first, now() + make_interval(secs => turn_timeout_seconds()), 'training')
  returning id into v_match;
  perform set_config('futbol.rules_version_override', '', true);
  -- Oyuncuların kendi kadrosu kullanılmaz: deste sütunu yalnız kayıt içindir
  insert into match_players (match_id, user_id, deck_id) values (v_match, v_rival, v_deck), (v_match, p_user, v_deck);

  for c in select * from cards where id = any (p_cards) order by position, power desc, id loop
    foreach v_taraf in array array[v_rival, p_user] loop
      -- Botun boşta kopyası varsa yeniden kullanılır
      select id into v_uc from user_cards
        where owner_id = v_bot and card_id = c.id and locked_match_id is null limit 1;
      if v_uc is null then
        insert into user_cards (owner_id, card_id) values (v_bot, c.id) returning id into v_uc;
      end if;
      update user_cards set locked_match_id = v_match where id = v_uc;
      insert into match_hands (match_id, user_id, user_card_id, card_id, position, tier, power, chemistry)
        values (v_match, v_taraf, v_uc, c.id, c.position, c.tier, c.power, 0);
      v_uc := null;
    end loop;
  end loop;
  return v_match;
end;
$$;

-- Maçı kurar. Çağıran, eşleştirme kilidini almış ve denetimleri yapmış olmalı.
create or replace function _daily_match_open(p_user uuid, p_rival uuid, p_day date) returns json
language plpgsql as $$
declare
  d       daily_match_modes%rowtype;
  v_match uuid;
begin
  select * into d from daily_match_modes where weekday = extract(isodow from p_day)::int;
  v_match := _ready_match(p_user, d.rules_version, array(select card_id from daily_match_cards(p_day)), p_rival);
  update match_players set energy = d.start_energy where match_id = v_match;
  insert into daily_match_plays (match_id, user_id, day)
    select v_match, u, p_day from unnest(array[p_user, p_rival]) u where u is not null;
  delete from daily_match_queue where user_id in (p_user, p_rival);
  perform feature_count('daily_match', 'played');
  perform feature_count('daily_match', case when p_rival is null then 'vs_bot' else 'vs_human' end);
  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'training');
end;
$$;

-- 106 denetimleri: süren maç varsa onun cevabı, yoksa null
create or replace function _daily_match_guard(p_user uuid, p_now timestamptz) returns json
language plpgsql as $$
declare
  v_active uuid;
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
  return null;
end;
$$;

-- Eski uygulama: beklemeden bot
create or replace function daily_match_start(p_user uuid, p_now timestamptz default now()) returns json
language plpgsql as $$
declare
  r json := _daily_match_guard(p_user, p_now);
begin
  return coalesce(r, _daily_match_open(p_user, null, _tr_day(p_now)));
end;
$$;

-- Rakip arar; istemci sonuç gelene kadar 2 saniyede bir yineler.
create or replace function daily_match_search(p_user uuid, p_search uuid, p_now timestamptz default now()) returns json
language plpgsql as $$
declare
  r       json := _daily_match_guard(p_user, p_now);
  v_day   date := _tr_day(p_now);
  -- Üç yoklamayı kaçıran bekleyen gitmiş sayılır
  v_alive timestamptz := p_now - interval '6 seconds';
  v_since timestamptz;
  v_rival uuid;
begin
  if r is not null then return r; end if;
  -- İptalden sonra yoldan gelen eski istek yeniden sıraya giremez (113)
  if exists (select 1 from matchmaking_cancelled where user_id = p_user and search_id = p_search) then
    return json_build_object('status', 'cancelled', 'match_id', null);
  end if;
  if not economy_flag('daily_match_pvp_v1') then
    return _daily_match_open(p_user, null, v_day);
  end if;

  delete from daily_match_queue where seen_at < p_now - interval '1 minute';
  insert into daily_match_queue as q (user_id, search_id, day, created_at, seen_at)
  values (p_user, p_search, v_day, p_now, p_now)
  on conflict (user_id) do update set
    -- Yeni arama ya da ara verilmiş arama: bekleme baştan başlar
    created_at = case when q.search_id = p_search and q.seen_at >= v_alive then q.created_at else p_now end,
    search_id = p_search, day = v_day, seen_at = p_now
  returning created_at into v_since;

  -- En uzun bekleyen uygun oyuncu
  select q.user_id into v_rival
  from daily_match_queue q join users u on u.id = q.user_id
  where q.user_id <> p_user and q.day = v_day and q.seen_at >= v_alive
    and not u.is_banned and u.deleted_at is null
    and get_active_match_id(q.user_id) is null
    and not users_blocked(p_user, q.user_id)
    -- Bu arada dereceli aramaya geçmiş oyuncu çekilmez
    and not exists (select 1 from matchmaking_queue m where m.user_id = q.user_id and m.status = 'searching'
                    and m.updated_at > q.seen_at)
  order by q.created_at, q.user_id limit 1;

  if v_rival is null and v_since > p_now - make_interval(secs => _daily_match_wait_seconds()) then
    return json_build_object('status', 'queued', 'match_id', null);
  end if;
  return _daily_match_open(p_user, v_rival, v_day);
end;
$$;

-- Yalnız bu aramayı bitirir. Maç o arada kurulduysa maçı döner.
create or replace function daily_match_cancel(p_user uuid, p_search uuid) returns json
language plpgsql as $$
declare
  v_active uuid;
begin
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  delete from matchmaking_cancelled where cancelled_at < now() - interval '1 hour';
  insert into matchmaking_cancelled (user_id, search_id) values (p_user, p_search) on conflict do nothing;
  delete from daily_match_queue where user_id = p_user and search_id = p_search;
  v_active := get_active_match_id(p_user);
  return json_build_object('status', case when v_active is null then 'cancelled' else 'matched' end, 'match_id', v_active);
end;
$$;

-- 115 gövdesi; altın yalnız ödenen oyuncunun satırına yazılır
create or replace function _event_payout_pay(p_kind text, p_period date, p_user uuid, p_match uuid) returns void
language plpgsql as $$
declare
  v_coins int := case p_kind when 'daily_match' then _daily_match_coins() when 'match_series' then _series_coins() end;
begin
  perform _ledger_add(p_user, p_kind, v_coins, '{}'::jsonb, p_kind, p_match::text, _event_payout_key(p_kind, p_period, p_user));
  if p_kind = 'daily_match' then
    update daily_match_plays set coins = v_coins where match_id = p_match and user_id = p_user;   -- 120
  else
    update match_series_plays set coins = v_coins where match_id = p_match;
  end if;
end;
$$;

-- 115 gövdesi; maçtaki her oyuncu için ayrı
create or replace function _daily_match_on_finished() returns trigger
language plpgsql as $$
declare
  p daily_match_plays%rowtype;
  v_ilk boolean;
begin
  for p in select * from daily_match_plays where match_id = new.id order by user_id loop          -- 120
    begin
      v_ilk := not exists (select 1 from daily_match_plays where user_id = p.user_id and day = p.day and won);
      update daily_match_plays set won = (new.winner_id is not distinct from p.user_id)
        where match_id = new.id and user_id = p.user_id;                                          -- 120
    exception when others then
      -- Maç sonucu bozulmaz; hata panelde görünür
      insert into economy_errors (context, user_id, source_id, error) values ('daily_match', p.user_id, new.id::text, sqlerrm);
      continue;
    end;
    -- 115: ayrı blok — ödeme hatası galibiyeti geri almaz
    if new.winner_id is distinct from p.user_id or not v_ilk then continue; end if;
    begin
      perform _event_payout_pay('daily_match', p.day, p.user_id, new.id);
      perform feature_count('daily_match', 'day_won');
    exception when others then
      insert into economy_errors (context, user_id, source_id, error) values ('daily_match', p.user_id, new.id::text, sqlerrm);
    end;
  end loop;
  return null;
end;
$$;

-- 115 gövdesi; ödeme kaydı kendi oyuncusunun satırıyla eşleşir
create or replace function event_payout_problems()
returns table (kind text, period date, user_id uuid, match_id uuid, problem text, finished_at timestamptz)
language sql stable as $$
  with haklar as (
    select distinct 'daily_match'::text as kind, d.day as period, d.user_id from daily_match_plays d where d.won
    union all
    select 'match_series', s.week, s.user_id from match_series_plays s where s.slot = 10 and s.points is not null
  ), sorunlar as (
    select h.kind, h.period, h.user_id, _event_payout_match(h.kind, h.period, h.user_id) as match_id, 'unpaid'::text as problem
    from haklar h where _event_payout_status(h.kind, h.period, h.user_id) = 'pending'
    union all
    select 'daily_match', d.day, d.user_id, d.match_id, 'win_not_saved' from daily_match_plays d join matches m on m.id = d.match_id
    where m.status = 'finished' and m.winner_id = d.user_id and d.won is not true
    union all
    select 'match_series', s.week, s.user_id, s.match_id, 'points_missing' from match_series_plays s join matches m on m.id = s.match_id
    where m.status = 'finished' and s.points is null
    union all
    select l.source_type, coalesce(d.day, s.week), l.user_id, coalesce(d.match_id, s.match_id), 'coins_mismatch'
    from economy_ledger l
    left join daily_match_plays d on l.source_type = 'daily_match' and d.match_id::text = l.source_id and d.user_id = l.user_id   -- 120
    left join match_series_plays s on l.source_type = 'match_series' and s.match_id::text = l.source_id
    where l.source_type in ('daily_match', 'match_series') and coalesce(d.coins, s.coins) = 0)
  select x.kind, x.period, x.user_id, x.match_id, x.problem, m.finished_at
  from sorunlar x left join matches m on m.id = x.match_id order by m.finished_at desc nulls last, x.user_id
$$;

-- 116 gövdesi; maçın iki kaydı da aynı günü taşır, biri yeter
create or replace function _match_start_energy(p_match uuid) returns int
language sql stable as $$
  select coalesce(
    (select d.start_energy from daily_match_plays p join daily_match_modes d on d.weekday = extract(isodow from p.day)::int
     where p.match_id = p_match limit 1),                                                          -- 120
    (select d.start_energy from match_series_plays p
     join daily_match_modes d on d.weekday = extract(isodow from _series_day(p.week, p.slot))::int
     where p.match_id = p_match),
    tactic_start_energy())::int
$$;

-- Ekran metni için: şu an gerçek rakip aranıyor mu? (115 gövdesi + live_rivals)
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
    'live_rivals', economy_flag('daily_match_pvp_v1'),                     -- 120
    'reward_status', _event_payout_status('daily_match', v_day, p_user),   -- 115
    'day', v_day, 'mode', d.code, 'server_time', p_now,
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

-- BİR KEZ açar (110 ile aynı yöntem): sonradan kapatılırsa yeniden açmaz
do $$
declare
  son record;
begin
  if exists (select 1 from economy_config_versions
             where kind = 'feature_flags' and note = '120-daily-match-pvp') then
    return;
  end if;
  select version, payload into son from economy_config_versions
  where kind = 'feature_flags' order by version desc limit 1;
  if son.version is null then
    return; -- bayrak tablosu hiç kurulmamış
  end if;
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', son.version + 1, son.payload || '{"daily_match_pvp_v1": true}'::jsonb, '120-daily-match-pvp');
end $$;
