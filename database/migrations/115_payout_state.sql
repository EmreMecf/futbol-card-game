-- =====================================================================
-- 115: ÖDÜLÜN GERÇEK DURUMU (Günün Maçı ve Maç Serisi)
-- =====================================================================
-- Sorunlar:
--   * Uygulama "aldın" yazısını maçların bitmesinden çıkarıyordu; ödeme
--     hata verse de "aldın" görünüyordu.
--   * Günün Maçı'nda galibiyet işareti ile ödeme aynı bloktaydı: ödeme
--     hatası galibiyeti de siliyordu.
-- Çözüm:
--   * Hak ediş (oynanan/kazanılan maç) ile ödeme (economy_ledger kaydı)
--     ayrı okunur. reward_status: open (henüz hak yok), pending (hak var,
--     ödeme yok), paid (altın hesapta).
--   * Hak anahtarı değişmedi: ödül türü + dönem + oyuncu. Dönem, maçın
--     BAŞLADIĞI gün/haftadır. Aynı hak iki kez ödenmez.
--   * event_payout_problems(): salt okunur sorun listesi.
--   * event_payout_retry(): TEK hakkı güvenle yeniden işler. Kendiliğinden
--     çağrılmaz; canlı ödemeleri yeniden işlemek ayrı karardır.
-- Ödül miktarları ve koşulları aynıdır (50 / 100 altın).
-- =====================================================================

create or replace function _event_payout_key(p_kind text, p_period date, p_user uuid) returns text
language sql immutable as $$ select p_kind || ':' || p_period || ':' || p_user $$;

-- Hak eden maç: günün ilk galibiyeti ya da haftanın biten onuncu maçı
create or replace function _event_payout_match(p_kind text, p_period date, p_user uuid) returns uuid
language sql stable as $$
  select x.match_id from (
    select d.match_id from daily_match_plays d
    where p_kind = 'daily_match' and d.user_id = p_user and d.day = p_period and d.won
    union all
    select s.match_id from match_series_plays s
    where p_kind = 'match_series' and s.user_id = p_user and s.week = p_period and s.slot = 10 and s.points is not null) x
  left join matches m on m.id = x.match_id
  order by m.finished_at nulls last, x.match_id limit 1
$$;

create or replace function _event_payout_status(p_kind text, p_period date, p_user uuid) returns text
language sql stable as $$
  select case
    when exists (select 1 from economy_ledger where idempotency_key = _event_payout_key(p_kind, p_period, p_user)) then 'paid'
    when exists (select 1 from daily_match_plays where p_kind = 'daily_match' and user_id = p_user and day = p_period and won)
      or exists (select 1 from match_series_plays where p_kind = 'match_series' and user_id = p_user and week = p_period
                 and slot = 10 and points is not null) then 'pending'
    else 'open' end
$$;

-- Ödemeyi yapar; aynı hak için ikinci çağrı altın eklemez
create or replace function _event_payout_pay(p_kind text, p_period date, p_user uuid, p_match uuid) returns void
language plpgsql as $$
declare
  v_coins int := case p_kind when 'daily_match' then _daily_match_coins() when 'match_series' then _series_coins() end;
begin
  perform _ledger_add(p_user, p_kind, v_coins, '{}'::jsonb, p_kind, p_match::text, _event_payout_key(p_kind, p_period, p_user));
  if p_kind = 'daily_match' then
    update daily_match_plays set coins = v_coins where match_id = p_match;
  else
    update match_series_plays set coins = v_coins where match_id = p_match;
  end if;
end;
$$;

create or replace function _daily_match_on_finished() returns trigger
language plpgsql as $$
declare
  p daily_match_plays%rowtype;
  v_ilk boolean;
begin
  select * into p from daily_match_plays where match_id = new.id;
  if not found then return null; end if;
  begin
    v_ilk := not exists (select 1 from daily_match_plays where user_id = p.user_id and day = p.day and won);
    update daily_match_plays set won = (new.winner_id is not distinct from p.user_id) where match_id = new.id;
  exception when others then
    -- Maç sonucu bozulmaz; hata panelde görünür
    insert into economy_errors (context, user_id, source_id, error) values ('daily_match', p.user_id, new.id::text, sqlerrm);
    return null;
  end;
  -- 115: ayrı blok — ödeme hatası galibiyeti geri almaz
  if new.winner_id is distinct from p.user_id or not v_ilk then return null; end if;
  begin
    perform _event_payout_pay('daily_match', p.day, p.user_id, new.id);
    perform feature_count('daily_match', 'day_won');
  exception when others then
    insert into economy_errors (context, user_id, source_id, error) values ('daily_match', p.user_id, new.id::text, sqlerrm);
  end;
  return null;
end;
$$;

-- Tek hakkı yeniden işler. Hak yoksa ödemez; ödenmişse yalnız durumu döner.
create or replace function event_payout_retry(p_kind text, p_period date, p_user uuid) returns text
language plpgsql as $$
declare
  v_match uuid;
begin
  if p_kind is null or p_kind not in ('daily_match', 'match_series') then
    raise exception 'Bilinmeyen ödül türü: %', p_kind;
  end if;
  perform 1 from users where id = p_user for update;   -- aynı anda iki çağrı sıraya girer
  if _event_payout_status(p_kind, p_period, p_user) = 'pending' then
    v_match := _event_payout_match(p_kind, p_period, p_user);
    perform _event_payout_pay(p_kind, p_period, p_user, v_match);
  end if;
  return _event_payout_status(p_kind, p_period, p_user);
end;
$$;

-- SALT OKUNUR rapor. problem:
--   unpaid        hak edilmiş, ödeme kaydı yok
--   win_not_saved maçı kazanmış ama galibiyet işareti yok (115 öncesi hata)
--   points_missing seri maçı bitmiş, puanı yazılmamış
--   coins_mismatch ödeme kaydı var, maç satırında altın yok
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
    left join daily_match_plays d on l.source_type = 'daily_match' and d.match_id::text = l.source_id
    left join match_series_plays s on l.source_type = 'match_series' and s.match_id::text = l.source_id
    where l.source_type in ('daily_match', 'match_series') and coalesce(d.coins, s.coins) = 0)
  select x.kind, x.period, x.user_id, x.match_id, x.problem, m.finished_at
  from sorunlar x left join matches m on m.id = x.match_id order by m.finished_at desc nulls last, x.user_id
$$;

-- 106 gövdesi + reward_status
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

-- 107 gövdesi + reward_status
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
    'reward_status', _event_payout_status('match_series', v_week, p_user),   -- 115
    'week', v_week, 'server_time', p_now, 'ends_at', _club_week_start(v_week + 7),
    'matches', (select jsonb_agg(jsonb_build_object('slot', s, 'mode', d.code, 'played', p.slot is not null, 'points', p.points) order by s)
                from generate_series(1, 10) s
                join daily_match_modes d on d.weekday = extract(isodow from _series_day(v_week, s))::int
                left join match_series_plays p on p.user_id = p_user and p.week = v_week and p.slot = s),
    'match_id', (select p.match_id from match_series_plays p join matches m on m.id = p.match_id
                 where p.user_id = p_user and m.status = 'active' limit 1),
    'cards', case when v_next > 10 then '[]'::jsonb else
      (select jsonb_agg(jsonb_build_object('slug', c.slug, 'name', c.name, 'position', c.position, 'tier', c.tier, 'power', c.power))
       from daily_match_cards(_series_day(v_week, v_next)) c) end);
end;
$$;
