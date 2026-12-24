-- =====================================================================
-- 104 — KULÜPLER (V2, özellik 08)
-- =====================================================================
--   * Üyelik davetle: üye, kendi arkadaşını davet eder. Herkes en çok BİR
--     kulüpte olur (kısmi benzersiz dizin). Kulüp en çok 20 kişi.
--   * Ad hazır kelimelerden seçilir (serbest metin yok); benzersiz değildir.
--   * Kaptan üye çıkarır ve kaptanlığı devreder. Kaptan ayrılırsa kaptanlık
--     en eski üyeye geçer; son üye ayrılınca kulüp kapanır.
--   * Haftalık hedef (pazartesi 00:00, Türkiye saati): kişi başı 5 uygun maç,
--     en az 3 kişilik. Kişi sayısı O HAFTA kulüpte bulunmuş farklı oyuncu
--     sayısıdır: üye çıkarmak hedefi düşürmez. Hedefe ulaşıldıktan sonra
--     katılan üye hedefi geri açmaz.
--   * Uygun maç: dereceli ya da antrenman, en az 3 tur; teslim olunan ve
--     otomatik oynanan maç sayılmaz. Dostluk maçı sayılmaz.
--   * Katkı maç + oyuncu başına BİR satırdır ve kazanıldığı kulüpte kalır.
--   * Ödül: hedefe ulaşan kulübe o hafta en az 3 maç katkı veren oyuncuya
--     200 altın. Oyuncu başına haftada bir kez (birincil anahtar): kulüp
--     değiştirmek ikinci ödülü açmaz, çıkarılan üye hakkını kaybetmez.
--     Bu ve önceki haftanın ödülü alınabilir.
--   * Tebrikler hazır listeden seçilir; günde 5.
--
-- Kilit: kulüp satırı `for no key update`. Maç bitişi kulüp kilidi ALMAZ
-- (katkının yabancı anahtarı bu kilitle çakışmaz), maç sonucu beklemez.
--
-- Anahtar: clubs_v1 (tanımsız = KAPALI; bu göç açmaz). Kapatmak veri silmez.
-- "club" adı kart özelliği (cards.club) ile ilgisizdir.
-- =====================================================================

create table if not exists clubs (
  id          uuid primary key default gen_random_uuid(),
  name_first  text not null check (name_first in ('red','blue','golden','iron','steel','swift','brave','northern','silver','green','unbeaten','young')),
  name_second text not null check (name_second in ('hawks','wolves','tigers','panthers','foxes','bears','dragons','ravens','knights','captains','rockets','strikers')),
  captain_id  uuid not null references users(id) on delete cascade,
  created_at  timestamptz not null default now(),
  closed_at   timestamptz
);
create index if not exists clubs_captain_idx on clubs (captain_id);

create table if not exists club_members (
  id         bigint generated always as identity primary key,
  club_id    uuid not null references clubs(id) on delete cascade,
  user_id    uuid not null references users(id) on delete cascade,
  joined_at  timestamptz not null default now(),
  left_at    timestamptz
);
comment on table club_members is '104: üyelik geçmişi. left_at boş = şu anki üyelik; oyuncu başına en çok bir tane.';
create unique index if not exists club_members_one_club on club_members (user_id) where left_at is null;
create index if not exists club_members_user_idx on club_members (user_id);
create index if not exists club_members_club_idx on club_members (club_id);

create table if not exists club_invites (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references clubs(id) on delete cascade,
  from_id      uuid not null references users(id) on delete cascade,
  to_id        uuid not null references users(id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'cancelled')),
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  responded_at timestamptz,
  check (from_id <> to_id)
);
create unique index if not exists club_invites_one_pending on club_invites (club_id, to_id) where status = 'pending';
create index if not exists club_invites_to_idx on club_invites (to_id);
create index if not exists club_invites_from_idx on club_invites (from_id);

create table if not exists club_contributions (
  match_id  uuid not null references matches(id) on delete cascade,
  user_id   uuid not null references users(id) on delete cascade,
  club_id   uuid not null references clubs(id) on delete cascade,
  week      date not null,
  at        timestamptz not null,
  primary key (match_id, user_id)
);
create index if not exists club_contributions_week_idx on club_contributions (club_id, week);
create index if not exists club_contributions_user_idx on club_contributions (user_id, week);

create table if not exists club_rewards (
  user_id     uuid not null references users(id) on delete cascade,
  week        date not null,
  club_id     uuid not null references clubs(id) on delete cascade,
  coins       int not null,
  claimed_at  timestamptz not null default now(),
  primary key (user_id, week)
);
create index if not exists club_rewards_club_idx on club_rewards (club_id);

create table if not exists club_cheers (
  id          bigint generated always as identity primary key,
  club_id     uuid not null references clubs(id) on delete cascade,
  user_id     uuid not null references users(id) on delete cascade,
  kind        text not null check (kind in ('well_done', 'great_match', 'thanks', 'keep_going', 'we_did_it', 'welcome')),
  created_at  timestamptz not null default now()
);
create index if not exists club_cheers_club_idx on club_cheers (club_id, id desc);
create index if not exists club_cheers_user_idx on club_cheers (user_id, created_at);

create or replace function _club_rules() returns jsonb
language sql immutable as $$
  select '{"max_members": 20, "matches_per_member": 5, "min_players": 3, "min_mine": 3,
           "coins": 200, "invite_days": 7, "max_invites": 20, "cheers_per_day": 5}'::jsonb
$$;

-- Haftanın pazartesisi (Türkiye saati)
create or replace function club_week(p_at timestamptz) returns date
language sql stable as $$ select date_trunc('week', _tr_day(p_at)::timestamp)::date $$;
create or replace function _club_week_start(p_week date) returns timestamptz
language sql stable as $$ select p_week::timestamp at time zone 'Europe/Istanbul' $$;

-- Haftanın durumu yalnız kayıtlardan hesaplanır (saklanan sayaç ve kilit yok).
-- Ulaşıldı: n. katkı geldiği anda n >= o ana kadarki kişi sayısının hedefi.
create or replace function club_progress(p_club uuid, p_week date, p_now timestamptz default now(),
                                         out done int, out target int, out reached boolean)
language plpgsql stable as $$
declare
  k jsonb := _club_rules();
  v_from timestamptz := _club_week_start(p_week);
  v_to   timestamptz := _club_week_start(p_week + 7);
begin
  select count(*) into done from club_contributions where club_id = p_club and week = p_week;
  select t.hedef into target
  from (select c.n, (k ->> 'matches_per_member')::int * greatest((k ->> 'min_players')::int,
               (select count(distinct m.user_id) from club_members m
                where m.club_id = p_club and m.joined_at <= c.at and (m.left_at is null or m.left_at >= v_from)))::int as hedef
        from (select at, row_number() over (order by at, match_id, user_id) as n
              from club_contributions where club_id = p_club and week = p_week) c) t
  where t.n >= t.hedef order by t.n limit 1;
  reached := target is not null;
  if not reached then
    target := (k ->> 'matches_per_member')::int * greatest((k ->> 'min_players')::int,
      (select count(distinct user_id) from club_members
       where club_id = p_club and joined_at <= p_now and joined_at < v_to and (left_at is null or left_at >= v_from)))::int;
  end if;
end;
$$;

-- Alınabilecek ödülün kulübü (o hafta en az N katkı + hedefe ulaşmış); yoksa boş
create or replace function _club_reward_source(p_user uuid, p_week date, p_now timestamptz) returns uuid
language sql stable as $$
  select x.club_id
  from (select club_id, count(*) as n from club_contributions where user_id = p_user and week = p_week group by club_id) x
  where x.n >= (_club_rules() ->> 'min_mine')::int
    and not exists (select 1 from club_rewards where user_id = p_user and week = p_week)
    and (select reached from club_progress(x.club_id, p_week, p_now))
  order by x.n desc, x.club_id limit 1
$$;

create or replace function club_state(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
declare
  k jsonb := _club_rules();
  c clubs%rowtype;
  v_week date := club_week(p_now);
  p record;
begin
  -- İlk öğretici dışı maçtan önce görünmez
  if not economy_flag('clubs_v1')
     or not exists (select 1 from matches m where m.status = 'finished' and m.mode <> 'tutorial'
                    and (m.player1_id = p_user or m.player2_id = p_user)) then
    return jsonb_build_object('open', false);
  end if;
  select cl.* into c from club_members m join clubs cl on cl.id = m.club_id where m.user_id = p_user and m.left_at is null;
  select * into p from club_progress(c.id, v_week, p_now);
  return jsonb_build_object(
    'open', true, 'server_time', p_now, 'rules', k,
    -- Alınmamış ödüller: kulüpten ayrılan oyuncuda da görünür
    'rewards', (select coalesce(jsonb_agg(w order by w), '[]'::jsonb) from (values (v_week - 7), (v_week)) h(w)
                where _club_reward_source(p_user, w, p_now) is not null),
    'invites', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'name', jsonb_build_array(cl.name_first, cl.name_second),
                         'from', u.username, 'expires_at', i.expires_at,
                         'size', (select count(*) from club_members m where m.club_id = cl.id and m.left_at is null))
                         order by i.created_at desc), '[]'::jsonb)
                from club_invites i join clubs cl on cl.id = i.club_id join users u on u.id = i.from_id
                where i.to_id = p_user and i.status = 'pending' and i.expires_at > p_now and cl.closed_at is null
                  and not users_blocked(p_user, i.from_id)),
    'club', case when c.id is not null then jsonb_build_object(
      'id', c.id, 'name', jsonb_build_array(c.name_first, c.name_second), 'captain', c.captain_id = p_user,
      'ends_at', _club_week_start(v_week + 7),
      'done', p.done, 'target', p.target, 'reached', p.reached,
      'mine', (select count(*) from club_contributions where club_id = c.id and week = v_week and user_id = p_user),
      'claimed', exists (select 1 from club_rewards where user_id = p_user and week = v_week),
      'members', (select jsonb_agg(jsonb_build_object('id', u.id, 'username', u.username, 'me', u.id = p_user,
                           'captain', u.id = c.captain_id,
                           'matches', (select count(*) from club_contributions x
                                       where x.club_id = c.id and x.week = v_week and x.user_id = u.id))
                           order by (u.id = c.captain_id) desc, m.joined_at, m.id)
                  from club_members m join users u on u.id = m.user_id where m.club_id = c.id and m.left_at is null),
      -- Davet edilebilir arkadaşlar: hiçbir kulüpte olmayanlar
      'friends', (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'username', u.username,
                           'invited', exists (select 1 from club_invites i where i.club_id = c.id and i.to_id = u.id
                                              and i.status = 'pending' and i.expires_at > p_now)) order by lower(u.username::text)), '[]'::jsonb)
                  from friendships f join users u on u.id = case when f.user_low = p_user then f.user_high else f.user_low end
                  where (f.user_low = p_user or f.user_high = p_user) and f.status = 'accepted' and not u.is_banned
                    and not exists (select 1 from club_members m where m.user_id = u.id and m.left_at is null)),
      'cheers', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'username', x.username, 'kind', x.kind,
                           'at', x.created_at, 'me', x.user_id = p_user) order by x.id desc), '[]'::jsonb)
                 from (select ch.*, u.username from club_cheers ch join users u on u.id = ch.user_id
                       where ch.club_id = c.id and not users_blocked(p_user, ch.user_id) order by ch.id desc limit 20) x),
      'cheers_left', greatest(0, (k ->> 'cheers_per_day')::int
                     - (select count(*) from club_cheers where user_id = p_user and created_at >= _tr_day(p_now)::timestamp at time zone 'Europe/Istanbul'))
    ) end);
end;
$$;

create or replace function _club_require_open(p_user uuid) returns void
language plpgsql stable as $$
begin
  if not (club_state(p_user) ->> 'open')::boolean then
    raise exception 'club_closed: Kulüpler şu an kapalı.';
  end if;
end;
$$;

-- Oyuncunun kulübünü kilitler; üyelik kilitten SONRA yeniden doğrulanır
create or replace function _club_lock_mine(p_user uuid) returns clubs
language plpgsql as $$
declare c clubs%rowtype;
begin
  select cl.* into c from clubs cl
  where cl.id = (select club_id from club_members where user_id = p_user and left_at is null) for no key update;
  if not found or not exists (select 1 from club_members where club_id = c.id and user_id = p_user and left_at is null) then
    raise exception 'club_not_member: Bir kulüpte değilsin.';
  end if;
  return c;
end;
$$;

create or replace function club_create(p_user uuid, p_first text, p_second text, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare v uuid;
begin
  perform _club_require_open(p_user);
  begin
    insert into clubs (name_first, name_second, captain_id, created_at) values (p_first, p_second, p_user, p_now) returning id into v;
    insert into club_members (club_id, user_id, joined_at) values (v, p_user, p_now);
  exception
    when unique_violation then raise exception 'club_already_member: Zaten bir kulüptesin.';
    when check_violation then raise exception 'club_name_invalid: Kulüp adı listeden seçilmeli.';
  end;
  perform feature_count('clubs', 'created');
  return club_state(p_user, p_now);
end;
$$;

create or replace function club_invite(p_user uuid, p_friend uuid, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare
  k jsonb := _club_rules();
  c clubs%rowtype;
begin
  perform _club_require_open(p_user);
  c := _club_lock_mine(p_user);
  if users_blocked(p_user, p_friend) or not exists (select 1 from friendships
     where user_low = least(p_user, p_friend) and user_high = greatest(p_user, p_friend) and status = 'accepted') then
    raise exception 'club_not_friend: Yalnız arkadaşlarını davet edebilirsin.';
  end if;
  if exists (select 1 from club_members where user_id = p_friend and left_at is null) then
    raise exception 'club_friend_busy: Arkadaşın zaten bir kulüpte.';
  end if;
  if (select count(*) from club_members where club_id = c.id and left_at is null) >= (k ->> 'max_members')::int then
    raise exception 'club_full: Kulüp dolu.';
  end if;
  update club_invites set status = 'cancelled' where club_id = c.id and status = 'pending' and expires_at <= p_now;
  if exists (select 1 from club_invites where club_id = c.id and to_id = p_friend and status = 'pending') then
    return club_state(p_user, p_now);
  end if;
  if exists (select 1 from club_invites where club_id = c.id and to_id = p_friend and status = 'declined'
             and responded_at > p_now - interval '3 days') then
    raise exception 'club_invite_wait: Arkadaşın daveti reddetti. Üç gün sonra yeniden davet edebilirsin.';
  end if;
  if (select count(*) from club_invites where club_id = c.id and status = 'pending') >= (k ->> 'max_invites')::int then
    raise exception 'club_invite_limit: Çok fazla bekleyen davet var.';
  end if;
  insert into club_invites (club_id, from_id, to_id, created_at, expires_at)
    values (c.id, p_user, p_friend, p_now, p_now + make_interval(days => (k ->> 'invite_days')::int));
  perform feature_count('clubs', 'invited');
  return club_state(p_user, p_now);
end;
$$;

create or replace function club_respond(p_user uuid, p_invite uuid, p_accept boolean, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare
  k jsonb := _club_rules();
  i club_invites%rowtype;
  c clubs%rowtype;
begin
  perform _club_require_open(p_user);
  select * into i from club_invites where id = p_invite and to_id = p_user;
  -- Kulüp kilidi davetten önce alınır (kapanan kulüp davetleri aynı sırayla iptal eder)
  select * into c from clubs where id = i.club_id for no key update;
  select * into i from club_invites where id = p_invite and to_id = p_user;
  if i.status = 'accepted' and p_accept and exists (select 1 from club_members where user_id = p_user and club_id = i.club_id and left_at is null) then
    return club_state(p_user, p_now);   -- tekrar gönderilen kabul
  end if;
  if i.id is null or i.status <> 'pending' or i.expires_at <= p_now or c.closed_at is not null or users_blocked(p_user, i.from_id) then
    raise exception 'club_invite_gone: Bu davet artık geçerli değil.';
  end if;
  if not p_accept then
    update club_invites set status = 'declined', responded_at = p_now where id = i.id;
    perform feature_count('clubs', 'declined');
    return club_state(p_user, p_now);
  end if;
  if (select count(*) from club_members where club_id = c.id and left_at is null) >= (k ->> 'max_members')::int then
    raise exception 'club_full: Kulüp dolu.';
  end if;
  begin
    insert into club_members (club_id, user_id, joined_at) values (c.id, p_user, p_now);
  exception when unique_violation then
    raise exception 'club_already_member: Zaten bir kulüptesin.';
  end;
  update club_invites set status = 'accepted', responded_at = p_now where id = i.id;
  perform feature_count('clubs', 'joined');
  return club_state(p_user, p_now);
end;
$$;

-- Üyeliği bitirir; kaptansa kaptanlık en eski üyeye geçer, kimse kalmadıysa kulüp kapanır.
-- Kulüp satırı çağıran tarafından kilitlenmiş olmalıdır.
create or replace function _club_end_membership(c clubs, p_user uuid, p_now timestamptz) returns void
language plpgsql as $$
declare v_next uuid;
begin
  update club_members set left_at = p_now where club_id = c.id and user_id = p_user and left_at is null;
  if c.captain_id <> p_user then return; end if;
  select user_id into v_next from club_members where club_id = c.id and left_at is null order by joined_at, id limit 1;
  if v_next is null then
    update clubs set closed_at = p_now where id = c.id;
    update club_invites set status = 'cancelled' where club_id = c.id and status = 'pending';
  else
    update clubs set captain_id = v_next where id = c.id;
  end if;
end;
$$;

create or replace function club_leave(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
begin
  perform _club_require_open(p_user);
  perform _club_end_membership(_club_lock_mine(p_user), p_user, p_now);
  perform feature_count('clubs', 'left');
  return club_state(p_user, p_now);
end;
$$;

-- Kaptan işlemleri: üye çıkar (remove) ya da kaptanlığı devret (transfer)
create or replace function club_manage(p_user uuid, p_member uuid, p_action text, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare c clubs%rowtype;
begin
  perform _club_require_open(p_user);
  c := _club_lock_mine(p_user);
  if c.captain_id <> p_user then raise exception 'club_not_captain: Bunu yalnız kaptan yapabilir.'; end if;
  if p_member = p_user or not exists (select 1 from club_members where club_id = c.id and user_id = p_member and left_at is null) then
    raise exception 'club_member_gone: Bu oyuncu kulüpte değil.';
  end if;
  if p_action = 'remove' then
    perform _club_end_membership(c, p_member, p_now);
    perform feature_count('clubs', 'removed');
  elsif p_action = 'transfer' then
    update clubs set captain_id = p_member where id = c.id;
    perform feature_count('clubs', 'transferred');
  else
    raise exception 'club_action_invalid: Geçersiz işlem.';
  end if;
  return club_state(p_user, p_now);
end;
$$;

create or replace function club_cheer(p_user uuid, p_kind text, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare c clubs%rowtype;
begin
  perform _club_require_open(p_user);
  -- Kulüp kilidi günlük sınırı eşzamanlı isteklerde de korur
  c := _club_lock_mine(p_user);
  if (club_state(p_user, p_now) #>> '{club,cheers_left}')::int < 1 then
    raise exception 'club_cheer_limit: Bugünkü tebrik hakkın bitti.';
  end if;
  begin
    insert into club_cheers (club_id, user_id, kind, created_at) values (c.id, p_user, p_kind, p_now);
  exception when check_violation then
    raise exception 'club_cheer_invalid: Tebrik listeden seçilmeli.';
  end;
  perform feature_count('clubs', 'cheer');
  return club_state(p_user, p_now);
end;
$$;

create or replace function club_claim(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql as $$
declare
  v_coins int := (_club_rules() ->> 'coins')::int;
  v_week date;
  v_club uuid;
  v_total int := 0;
begin
  perform _club_require_open(p_user);
  foreach v_week in array array[club_week(p_now) - 7, club_week(p_now)] loop
    v_club := _club_reward_source(p_user, v_week, p_now);
    continue when v_club is null;
    insert into club_rewards (user_id, week, club_id, coins, claimed_at) values (p_user, v_week, v_club, v_coins, p_now) on conflict do nothing;
    continue when not found;
    perform _ledger_add(p_user, 'club_goal', v_coins, jsonb_build_object('club_id', v_club), 'club_goal', v_week::text,
                        'club_goal:' || v_week || ':' || p_user);
    perform feature_count('clubs', 'reward_claimed');
    v_total := v_total + v_coins;
  end loop;
  if v_total = 0 then raise exception 'club_no_reward: Alınacak kulüp ödülü yok.'; end if;
  return club_state(p_user, p_now) || jsonb_build_object('coins_added', v_total,
    'coins_after', (select coins from users where id = p_user));
end;
$$;

-- Maç bitince üyelerin katkısı (maç başına bir kez)
create or replace function _club_on_finished() returns trigger
language plpgsql as $$
declare v_at timestamptz := coalesce(new.finished_at, now()); v_n int;
begin
  if not economy_flag('clubs_v1')
     or not exists (select 1 from club_members where user_id in (new.player1_id, new.player2_id) and left_at is null) then
    return null;
  end if;
  begin
    insert into club_contributions (match_id, user_id, club_id, week, at)
    select new.id, m.user_id, m.club_id, club_week(v_at), v_at
    from _metric_matches('-infinity') f join club_members m on m.user_id = f.user_id and m.left_at is null
    where f.match_id = new.id and f.ending in ('played', 'opponent_left')
      and (select count(*) from match_rounds r where r.match_id = new.id) >= 3
    on conflict do nothing;
    get diagnostics v_n = row_count;
    if v_n > 0 then perform feature_count('clubs', 'contribution'); end if;
  exception when others then
    -- Maç sonucu bozulmaz; hata panelde görünür
    insert into economy_errors (context, user_id, source_id, error) values ('club_contribution', null, new.id::text, sqlerrm);
  end;
  return null;
end;
$$;
drop trigger if exists trg_club_finished on matches;
create trigger trg_club_finished after update of status on matches
for each row when (new.status = 'finished' and old.status is distinct from 'finished' and new.mode in ('ranked', 'training'))
execute function _club_on_finished();

-- Askıya alınan ya da silinen hesap (072 is_banned de yazar) kulüpten çıkar;
-- kaptansız kulüp kalmaz. Anahtar kapalıyken de çalışır.
create or replace function _club_on_banned() returns trigger
language plpgsql as $$
declare c clubs%rowtype;
begin
  if exists (select 1 from club_members where user_id = new.id and left_at is null) then
    c := _club_lock_mine(new.id);
    perform _club_end_membership(c, new.id, now());
  end if;
  update club_invites set status = 'cancelled' where status = 'pending' and (from_id = new.id or to_id = new.id);
  return null;
end;
$$;
drop trigger if exists trg_club_banned on users;
create trigger trg_club_banned after update of is_banned on users
for each row when (new.is_banned and not old.is_banned) execute function _club_on_banned();

-- Hesap silinince davet ve tebrikler silinir (101 gövdesi + son iki satır).
-- Katkı ve üyelik geçmişi adsız hesapta kalır: silinirse arkadaşların hedefi bozulurdu.
create or replace function _deleted_behaviour() returns trigger
language plpgsql as $$
begin
  perform _forget_behaviour(new.id);
  delete from captain_attempts where user_id = new.id;
  delete from weekend_cup_runs where user_id = new.id;
  delete from user_showcase where user_id = new.id;
  delete from club_invites where from_id = new.id or to_id = new.id;
  delete from club_cheers where user_id = new.id;
  return null;
end;
$$;
