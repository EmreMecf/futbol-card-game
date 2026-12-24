-- =====================================================================
-- 106 — GÜNÜN MAÇI (V2)
-- =====================================================================
-- Günlük soru (098) ve taktik turnuvası (105) yerine OYNANAN etkinlik.
-- Her gün başka kuralla, hazır ve eşit kartlarla, bota karşı kısa bir maç.
--   * Günü SUNUCU belirler (_tr_day, Türkiye saati); kural haftanın gününe
--     bağlıdır, o gün herkeste aynı kural ve aynı 11 kart vardır.
--   * İstendiği kadar oynanır. Günün ilk galibiyeti o günü tamamlar;
--     hafta (pazartesi–pazar) tamamlanan gün sayısıyla izlenir.
--   * Süre bitmeden BAŞLAYAN maç, gece yarısından sonra bitse de başladığı
--     güne sayılır.
--   * Ödül: günün İLK galibiyetine 50 altın (proje sahibi onayladı,
--     24.12.2026). Elmas, kart, puan, enerji ve sandık değişmez; oyuncunun
--     kendi kartlarına dokunulmaz (_ready_match, 100).
--
-- Anahtar: daily_match_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Ölçüm: feature_counters (097), oyuncu bilgisi içermez.
-- =====================================================================

insert into game_rule_versions
  (version, name, description, tactics_enabled, card_transfer, win_progress_copies, no_energy_chest,
   simultaneous, wall_cost, early_finish_cards, position_seconds, pick_seconds, level_power)
values
  (8, 'Gunun maci (simsek)',  '106: surum 4 akisi; 6 kartta bitis, secim 10 sn', true,  false, 0, 'bronze', true, 2, 6,  5, 10, false),
  (9, 'Gunun maci (saf guc)', '106: surum 4 akisi; taktik yok',                  false, false, 0, 'bronze', true, 2, 12, 5, 15, false)
on conflict (version) do nothing;

create table if not exists daily_match_modes (
  weekday       smallint primary key check (weekday between 1 and 7),  -- 1 = pazartesi
  code          text not null unique,
  rules_version int not null references game_rule_versions(version),
  start_energy  smallint not null check (start_energy between 0 and 5),
  -- Kadroda önce bu sınıflar kullanılır; null: her sınıftan karışık
  tiers         card_tier[]
);
create index if not exists daily_match_modes_rules_version_idx on daily_match_modes (rules_version);
comment on table daily_match_modes is '106: haftanın gününe göre dönen maç kuralları.';
insert into daily_match_modes (weekday, code, rules_version, start_energy, tiers) values
  (1, 'lightning',   8, 2, '{gold}'),            -- Şimşek: 6 kart toplayan kazanır
  (2, 'full_energy', 4, 5, '{silver}'),          -- Enerji Yağmuru: 5 enerjiyle başla
  (3, 'raw_power',   9, 0, '{diamond,gold}'),    -- Saf Güç: taktik yok
  (4, 'mixed',       4, 3, null),                -- Karışık Kadro: bronzdan efsaneye
  (5, 'frenzy',      8, 5, '{diamond}'),         -- Çılgın Düello: kısa maç, tam enerji
  (6, 'legends',     4, 3, '{legend,diamond}'),  -- Efsaneler Gecesi
  (7, 'bronze_cup',  8, 3, '{bronze}')           -- Mahalle Maçı: bronz kartlar, kısa maç
on conflict (weekday) do nothing;

create table if not exists daily_match_plays (
  match_id  uuid primary key references matches(id) on delete cascade,
  user_id   uuid not null references users(id) on delete cascade,
  day       date not null,
  won       boolean,
  -- Bu maçın verdiği altın (yalnız günün ilk galibiyeti)
  coins     int not null default 0 check (coins >= 0)
);
create index if not exists daily_match_plays_user_idx on daily_match_plays (user_id, day);
comment on table daily_match_plays is '106: günün maçı kaydı; günü maçın BAŞLADIĞI an belirler.';

create or replace function _daily_match_coins() returns int language sql immutable as $$ select 50 $$;

-- O günün 11 kartı: herkeste ve iki tarafta aynı
create or replace function daily_match_cards(p_day date)
returns table (card_id uuid, slug text, name text, "position" card_position, tier card_tier, power int)
language sql stable as $$
  with need as (
    select formation_slot_position(s) as pos, count(*) as n from generate_series(0, squad_size() - 1) s group by 1
  ), m as (
    select tiers from daily_match_modes where weekday = extract(isodow from p_day)::int
  ), pool as (
    select c.*, case when m.tiers is null
        -- Karışık: önce her sınıftan bir kart, sonra ikinciler
        then row_number() over (partition by c.position, c.tier order by md5(c.id::text || p_day::text))
        else coalesce(array_position(m.tiers, c.tier), 99) end as oncelik
    from cards c cross join m where c.is_active
  ), ranked as (
    select p.*, row_number() over (partition by p.position order by p.oncelik, md5(p.id::text || p_day::text)) as sira
    from pool p
  )
  select r.id, r.slug, r.full_name, r.position, r.tier, r.power
  from ranked r join need on need.pos = r.position and r.sira <= need.n
  order by r.position, r.power desc
$$;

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
    'open', true, 'reward_coins', _daily_match_coins(), 'day', v_day, 'mode', d.code, 'server_time', p_now,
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
  update match_players set energy = d.start_energy where match_id = v_match;
  insert into daily_match_plays (match_id, user_id, day) values (v_match, p_user, v_day);
  perform feature_count('daily_match', 'played');
  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'training');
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
    if new.winner_id is not distinct from p.user_id and v_ilk then
      -- Anahtar oyuncu + gün: aynı gün ikinci kez ödenmez
      perform _ledger_add(p.user_id, 'daily_match', _daily_match_coins(), '{}'::jsonb, 'daily_match', new.id::text,
                          'daily_match:' || p.day || ':' || p.user_id);
      update daily_match_plays set coins = _daily_match_coins() where match_id = new.id;
      perform feature_count('daily_match', 'day_won');
    end if;
  exception when others then
    -- Maç sonucu bozulmaz; hata panelde görünür
    insert into economy_errors (context, user_id, source_id, error) values ('daily_match', p.user_id, new.id::text, sqlerrm);
  end;
  return null;
end;
$$;
drop trigger if exists trg_daily_match_finished on matches;
create trigger trg_daily_match_finished after update of status on matches
for each row when (new.status = 'finished' and old.status is distinct from 'finished' and new.mode = 'training')
execute function _daily_match_on_finished();

-- Hesap silinince günün maçı kaydı da silinir (105 gövdesi + son satır)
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
  delete from daily_match_plays where user_id = new.id;
  return null;
end;
$$;
