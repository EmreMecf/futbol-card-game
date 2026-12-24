-- =====================================================================
-- 107 — HAFTALIK MAÇ SERİSİ (V2)
-- =====================================================================
-- Haftalık soru turnuvasının (105) yerine OYNANAN seri.
--   * Hafta pazartesi 00:00 – pazartesi 00:00 (Türkiye saati). On maç,
--     herkeste aynı sıra, aynı kural ve aynı hazır kartlarla; rakip bot.
--   * Her maç BİR KEZ oynanır: başlayan maç sayılır, tekrar edilmez.
--   * Galibiyet 100, beraberlik 50, yenilgi 0 puan. Eşit puana eşit sıra.
--   * Hafta bitmeden BAŞLAYAN maç, sonra bitse de başladığı haftaya sayılır.
--   * On maçı da oynayana haftada BİR KEZ 100 altın (proje sahibi onayladı,
--     24.12.2026); sonuçlar fark etmez. Elmas, kart, enerji, sandık, MMR yok.
--
-- Kurallar ve kartlar 106'dan (daily_match_modes, daily_match_cards), maç
-- kurma 100'den (_ready_match), hafta 104'ten (club_week, _club_week_start).
-- Anahtar: match_series_v1 (tanımsız = KAPALI; bu göç açmaz).
-- =====================================================================

create table if not exists match_series_plays (
  user_id     uuid not null references users(id) on delete cascade,
  week        date not null,
  slot        smallint not null check (slot between 1 and 10),
  -- Maç kaydı silinse de hak geri gelmez
  match_id    uuid unique references matches(id) on delete set null,
  points      smallint check (points in (0, 50, 100)),   -- null: sürüyor
  -- Bu maçın verdiği altın (yalnız haftanın onuncu maçı)
  coins       int not null default 0 check (coins >= 0),
  started_at  timestamptz not null default now(),
  primary key (user_id, week, slot)
);
create index if not exists match_series_plays_week_idx on match_series_plays (week);
comment on table match_series_plays is '107: haftalık serinin maçları; haftayı maçın BAŞLADIĞI an belirler.';

create or replace function _series_coins() returns int language sql immutable as $$ select 100 $$;

-- Maçın kuralını ve kartlarını veren gün: haftanın günü kuralı seçer
-- (1 pazartesi … 7 pazar, 8-10 yeniden baştan). Geçmişe kaydırılır ki
-- kartlar Günün Maçı'nın ve öteki haftaların kartlarıyla aynı olmasın.
create or replace function _series_day(p_week date, p_slot int) returns date
language sql immutable as $$ select p_week + p_slot - 1 - case when p_slot <= 7 then 7000 else 14000 end $$;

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
    'open', true, 'reward_coins', _series_coins(), 'week', v_week, 'server_time', p_now, 'ends_at', _club_week_start(v_week + 7),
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
  update match_players set energy = d.start_energy where match_id = v_match;
  insert into match_series_plays (user_id, week, slot, match_id, started_at) values (p_user, v_week, v_slot, v_match, p_now);
  if v_slot = 1 then perform feature_count('match_series', 'started'); end if;
  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'training');
end;
$$;

create or replace function _match_series_on_finished() returns trigger
language plpgsql as $$
declare
  p match_series_plays%rowtype;
begin
  select * into p from match_series_plays where match_id = new.id and points is null;
  if not found then return null; end if;
  begin
    update match_series_plays
      set points = case when new.winner_id is null then 50 when new.winner_id = p.user_id then 100 else 0 end
      where match_id = new.id;
  exception when others then
    -- Maç sonucu bozulmaz; hata panelde görünür
    insert into economy_errors (context, user_id, source_id, error) values ('match_series', p.user_id, new.id::text, sqlerrm);
  end;
  if p.slot <> 10 then return null; end if;
  -- Maçlar sırayla ve tek tek oynandığı için onuncu biterken ötekiler bitmiştir.
  -- Ayrı blok: ödeme hatası maçın puanını geri almaz.
  begin
    -- Anahtar oyuncu + hafta: aynı hafta ikinci kez ödenmez
    perform _ledger_add(p.user_id, 'match_series', _series_coins(), '{}'::jsonb, 'match_series', new.id::text,
                        'match_series:' || p.week || ':' || p.user_id);
    update match_series_plays set coins = _series_coins() where match_id = new.id;
    perform feature_count('match_series', 'finished');
  exception when others then
    insert into economy_errors (context, user_id, source_id, error) values ('match_series', p.user_id, new.id::text, sqlerrm);
  end;
  return null;
end;
$$;
drop trigger if exists trg_match_series_finished on matches;
create trigger trg_match_series_finished after update of status on matches
for each row when (new.status = 'finished' and old.status is distinct from 'finished' and new.mode = 'training')
execute function _match_series_on_finished();

-- Askıdaki ve silinen hesaplar sıralamada yer almaz
create or replace function _series_ranking(p_week date)
returns table (user_id uuid, username text, score int, played int, place int)
language sql stable as $$
  select u.id, u.username::text, a.puan, a.n, (rank() over (order by a.puan desc))::int
  from (select t.user_id, coalesce(sum(t.points), 0)::int as puan, count(*)::int as n
        from match_series_plays t where t.week = p_week group by t.user_id) a
  join users u on u.id = a.user_id where not u.is_banned and u.deleted_at is null
$$;

-- Süren haftanın ya da (p_last) geçen haftanın sıralaması
create or replace function match_series_ranking(p_user uuid, p_last boolean default false, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
begin
  if not (match_series_state(p_user, p_now) ->> 'open')::boolean then
    raise exception 'series_closed: Maç serisi şu an kapalı.';
  end if;
  return (with r as materialized (select * from _series_ranking(club_week(p_now) - case when p_last then 7 else 0 end))
    select jsonb_build_object('players', (select count(*) from r),
      'me', (select jsonb_build_object('place', place, 'score', score, 'played', played) from r where user_id = p_user),
      'top', coalesce((select jsonb_agg(jsonb_build_object('id', x.user_id, 'username', x.username, 'place', x.place,
                                 'score', x.score, 'played', x.played, 'me', x.user_id = p_user) order by x.place, lower(x.username))
                       from (select * from r order by place, lower(username) limit 50) x), '[]'::jsonb)));
end;
$$;

-- Hesap silinince seri kaydı da silinir (106 gövdesi + son satır)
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
  delete from match_series_plays where user_id = new.id;
  return null;
end;
$$;
