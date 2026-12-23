-- =====================================================================
-- 096 — İLK OTURUM VE GERİ DÖNÜŞ ÖLÇÜMÜ (V2, bölüm A / 8)
-- =====================================================================
--   1) user_academy.first_step_at : ilk dersin geçildiği an.
--   2) user_app_days : uygulamanın açıldığı Türkiye günü. Yalnız analitiğe
--      izin verenler, yalnız kayıttan sonraki ilk 8 gün (D1/D7 için yeter).
--   3) admin_first_session : her oran pay, payda ve gözlem aralığıyla.
--
-- Uygulama kayıttan önce ölçülmez: başlangıç anı KAYIT'tır.
-- Maç: öğretici dışındaki maç. "Bitirdi": maç bitti ve oyuncu terk etmedi.
-- Geri alma: yalnız okuma ve ek kayıt; kapatmak için sunucu eski sürüme alınır.
-- =====================================================================

alter table user_academy add column if not exists first_step_at timestamptz;

create or replace function _academy_first_step() returns trigger
language plpgsql as $$
begin
  if new.first_step_at is null and old.step = 0 and new.step >= 1 then
    new.first_step_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists trg_academy_first_step on user_academy;
create trigger trg_academy_first_step before update on user_academy
for each row execute function _academy_first_step();

create table if not exists user_app_days (
  user_id uuid not null references users(id) on delete cascade,
  day     date not null,
  primary key (user_id, day)
);
comment on table user_app_days is '096: uygulamanın açıldığı Türkiye günü (izin verenler, ilk 8 gün).';

create or replace function _tr_day(p timestamptz) returns date
language sql stable as $$ select (p at time zone 'Europe/Istanbul')::date $$;

create or replace function record_app_day(p_user uuid) returns void
language sql as $$
  insert into user_app_days (user_id, day)
  select u.id, _tr_day(now()) from users u
  where u.id = p_user and not u.is_bot and u.deleted_at is null
    and _tr_day(now()) - _tr_day(u.created_at) <= 8
    and analytics_consent(u.id)
  on conflict do nothing;
$$;

create or replace function _forget_behaviour(p_user uuid) returns void
language sql as $$
  delete from academy_events where user_id = p_user;
  delete from user_app_days where user_id = p_user;
$$;

create or replace function purge_behaviour_events(p_days int default 180) returns int
language plpgsql as $$
declare n int; k int;
begin
  delete from academy_events where created_at < now() - make_interval(days => p_days);
  get diagnostics n = row_count;
  delete from user_app_days where day < _tr_day(now()) - p_days;
  get diagnostics k = row_count;
  return n + k;
end;
$$;

-- İzin kayıttan sonra, uygulama açıkken verilir: o gün de sayılır.
create or replace function _consent_behaviour() returns trigger
language plpgsql as $$
begin
  if new.purpose = 'analytics' then
    if new.granted then perform record_app_day(new.user_id);
    else perform _forget_behaviour(new.user_id); end if;
  end if;
  return null;
end;
$$;

-- Oyuncu gözünden maçlar (öğretici hariç). Elde kart varken ve erken bitiş
-- eşiğine ulaşılmadan kapanan maç hükmen bitmiştir (teslim ya da üst üste
-- iki otomatik hamle).
create or replace function _metric_matches(p_from timestamptz)
returns table (user_id uuid, match_id uuid, mode text, started timestamptz, finished timestamptz, ending text)
language sql stable as $$
  select o.uid, m.id, m.mode, m.created_at, m.finished_at,
    case
      when not exists (select 1 from match_hands h where h.match_id = m.id and not h.is_played)
        or greatest(m.p1_captured_count, m.p2_captured_count) >= g.early_finish_cards then 'played'
      when coalesce(mp.auto_streak, 0) >= 2 then 'auto_left'
      when m.loser_id = o.uid then 'surrendered'
      when m.winner_id = o.uid then 'opponent_left'
      else 'played' end
  from matches m
  cross join lateral (values (m.player1_id), (m.player2_id)) o(uid)
  left join game_rule_versions g on g.version = m.rules_version
  left join match_players mp on mp.match_id = m.id and mp.user_id = o.uid
  where m.mode <> 'tutorial' and m.status = 'finished' and m.created_at >= p_from;
$$;

create or replace function admin_first_session(p_actor uuid, p_days int default 30) returns jsonb
language plpgsql stable as $$
declare
  v_gun int := least(greatest(coalesce(p_days, 30), 1), 180);
  v_bugun date := _tr_day(now());
  v_bas date;
  v_ts timestamptz;
  r jsonb;
begin
  perform _admin_require(p_actor, 'viewer');
  v_bas := v_bugun - v_gun + 1;
  v_ts := v_bas::timestamp at time zone 'Europe/Istanbul';

  with kohort as (
    select u.id, u.created_at as t0, _tr_day(u.created_at) as d0 from users u
    where not u.is_bot and u.deleted_at is null and u.created_at >= v_ts
      and not exists (select 1 from metric_exclusions x where x.user_id = u.id)
      and not exists (select 1 from admin_users a where a.user_id = u.id and a.revoked_at is null)
  ), mac as (
    select x.* from _metric_matches(v_ts) x join kohort k on k.id = x.user_id
  ), biten as (
    select * from mac where ending in ('played', 'opponent_left')
  ), ilk as (
    select distinct on (user_id) * from biten order by user_id, finished, match_id
  ), ilk_hamle as (
    select k.id, extract(epoch from least(
      (select ua.first_step_at from user_academy ua where ua.user_id = k.id),
      (select min(mv.created_at) from match_moves mv where mv.user_id = k.id)) - k.t0) as sn
    from kohort k
  ), gunler as (
    select k.id, n.n,
      exists (select 1 from user_app_days a where a.user_id = k.id and a.day = k.d0) as izlenen,
      exists (select 1 from user_app_days a where a.user_id = k.id and a.day = k.d0 + n.n) as acti,
      exists (select 1 from biten b where b.user_id = k.id and _tr_day(b.finished) = k.d0 + n.n) as oynadi
    from kohort k cross join (values (1), (7)) n(n)
    where k.d0 + n.n < v_bugun
  )
  select jsonb_build_object(
    'days', v_gun, 'from', v_bas, 'to', v_bugun, 'registered', (select count(*) from kohort),
    'first_action', (select jsonb_build_object('num', count(sn), 'den', count(*),
        'median_seconds', round(percentile_cont(0.5) within group (order by sn)),
        'p75_seconds', round(percentile_cont(0.75) within group (order by sn))) from ilk_hamle),
    'match_24h', (select jsonb_build_object('den', count(*),
        'num', count(*) filter (where i.finished <= k.t0 + interval '24 hours'),
        'ranked', count(*) filter (where i.finished <= k.t0 + interval '24 hours' and i.mode = 'ranked'),
        'training', count(*) filter (where i.finished <= k.t0 + interval '24 hours' and i.mode = 'training'),
        'friendly', count(*) filter (where i.finished <= k.t0 + interval '24 hours' and i.mode = 'friendly'))
      from kohort k left join ilk i on i.user_id = k.id where k.t0 <= now() - interval '24 hours'),
    'second_match_10m', (select jsonb_build_object('den', count(*),
        'num', count(*) filter (where exists (select 1 from matches m
          where i.user_id in (m.player1_id, m.player2_id) and m.mode <> 'tutorial' and m.id <> i.match_id
            and m.created_at >= i.finished and m.created_at <= i.finished + interval '10 minutes')))
      from ilk i where i.finished <= now() - interval '10 minutes'),
    'returns', (select coalesce(jsonb_agg(t order by t.day), '[]'::jsonb) from (
        select n as day, count(*) as match_den, count(*) filter (where oynadi) as match_num,
               count(*) filter (where izlenen) as open_den, count(*) filter (where izlenen and acti) as open_num
        from gunler group by n) t),
    'endings', (select coalesce(jsonb_agg(t order by t.mode), '[]'::jsonb) from (
        select mode, count(*) as total, count(*) filter (where ending = 'played') as played,
               count(*) filter (where ending = 'opponent_left') as opponent_left,
               count(*) filter (where ending = 'surrendered') as surrendered,
               count(*) filter (where ending = 'auto_left') as auto_left
        from mac group by mode) t)
  ) into r;
  return r;
end;
$$;
