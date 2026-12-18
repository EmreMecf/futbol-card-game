-- =====================================================================
-- 091 — ARKADAŞINI DAVET ET (davet kodu ve ödülü)
-- =====================================================================
-- Her oyuncunun kalıcı, kısa bir davet kodu vardır (ör. "K7M2QX9A").
-- Yeni gelen oyuncu bu kodu girerse iki hesap bağlanır. Davet edilen
-- oyuncu 3 GERÇEK maç bitirince ikisi de ödül alır.
--
-- Kurallar (hepsi burada; sunucu ve uygulama yalnız taşır):
--   * Kod yalnız hesap açıldıktan sonraki 7 gün içinde girilebilir.
--   * Bir hesap yalnız bir kez davet edilmiş sayılır; kendi kodu girilemez.
--   * Bot ve silinmiş hesabın kodu geçersizdir.
--   * "Gerçek maç": bitmiş dereceli ya da antrenman maçı, en az 3 tur
--     sürmüş ve oyuncu üst üste 2 turu otomatik oynamamış (AFK değil).
--     Dostluk maçı sayılmaz: iki hesap birbiriyle oynayarak ödül çıkaramaz.
--   * Ödül: davet edilen 50 elmas, davet eden 50 elmas (ÜCRETSİZ elmas).
--     Davet eden en çok 20 davet için ödül alır; sonrası yine sayılır
--     ama ödül vermez. Davet edilen kendi ödülünü her durumda alır.
--   * Ödül tek seferdir (idempotency anahtarı); defterlere (gem_ledger)
--     iz bırakır. Ödül hatası maçın bitmesini engellemez, economy_errors'a
--     yazılır.
-- =====================================================================

alter table users add column if not exists invite_code text;
create unique index if not exists idx_users_invite_code on users (invite_code) where invite_code is not null;
comment on column users.invite_code is '091: oyuncunun kalıcı davet kodu (8 harf/rakam, karışan harfler yok). İlk istendiğinde üretilir.';

create table if not exists referrals (
  invitee_id    uuid primary key references users(id) on delete cascade,
  inviter_id    uuid not null references users(id) on delete cascade,
  code          text not null,
  created_at    timestamptz not null default now(),
  qualified_at  timestamptz,
  inviter_rewarded boolean not null default false,
  check (invitee_id <> inviter_id)
);
create index if not exists idx_referrals_inviter on referrals (inviter_id, created_at desc);

-- Sabitler tek yerde
create or replace function _referral_rules() returns jsonb
language sql immutable as $$
  select jsonb_build_object('invitee_gems', 50, 'inviter_gems', 50, 'inviter_cap', 20,
                            'matches_needed', 3, 'entry_days', 7);
$$;

-- Karışabilen harfler (0/O, 1/I/L) yok
create or replace function _new_invite_code() returns text
language plpgsql volatile as $$
declare
  v_harf constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_kod text;
begin
  loop
    select string_agg(substr(v_harf, 1 + floor(random() * length(v_harf))::int, 1), '')
      into v_kod from generate_series(1, 8);
    exit when not exists (select 1 from users where invite_code = v_kod);
  end loop;
  return v_kod;
end;
$$;

create or replace function my_invite_code(p_user uuid) returns text
language plpgsql as $$
declare v_kod text;
begin
  select invite_code into v_kod from users where id = p_user;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  if v_kod is not null then return v_kod; end if;
  -- Aynı anda iki istek: biri yazar, diğeri yazılanı okur
  perform 1 from users where id = p_user for update;
  select invite_code into v_kod from users where id = p_user;
  if v_kod is null then
    v_kod := _new_invite_code();
    update users set invite_code = v_kod where id = p_user;
  end if;
  return v_kod;
end;
$$;

-- Oyuncunun "gerçek" maç sayısı (yukarıdaki tanım)
create or replace function _referral_real_matches(p_user uuid) returns int
language sql stable as $$
  select count(*)::int from matches m
  join match_players mp on mp.match_id = m.id and mp.user_id = p_user
  where (m.player1_id = p_user or m.player2_id = p_user)
    and m.status = 'finished' and m.mode in ('ranked', 'training')
    and coalesce(mp.auto_streak, 0) < 2
    and (select count(*) from match_rounds r where r.match_id = m.id) >= 3;
$$;

create or replace function referral_status(p_user uuid) returns jsonb
language plpgsql as $$
declare
  k jsonb := _referral_rules();
  u users%rowtype;
  r referrals%rowtype;
  v_davetci text;
begin
  select * into u from users where id = p_user;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  select * into r from referrals where invitee_id = p_user;
  if found then
    select username into v_davetci from users where id = r.inviter_id;
  end if;
  return jsonb_build_object(
    'code', my_invite_code(p_user),
    'rules', k,
    'invited', (select count(*) from referrals where inviter_id = p_user),
    'qualified', (select count(*) from referrals where inviter_id = p_user and qualified_at is not null),
    'rewarded', (select count(*) from referrals where inviter_id = p_user and inviter_rewarded),
    'recent', coalesce((
      select jsonb_agg(jsonb_build_object('username', x.username, 'joined_at', x.created_at,
                                          'qualified', x.qualified_at is not null) order by x.created_at desc)
      from (select iu.username, rf.created_at, rf.qualified_at from referrals rf
            join users iu on iu.id = rf.invitee_id
            where rf.inviter_id = p_user and iu.deleted_at is null
            order by rf.created_at desc limit 20) x), '[]'::jsonb),
    'invited_by', v_davetci,
    'my_progress', case when r.invitee_id is null or r.qualified_at is not null then null
                        else least(_referral_real_matches(p_user), (k ->> 'matches_needed')::int) end,
    'can_enter_code', r.invitee_id is null and not u.is_bot
                      and u.created_at > now() - make_interval(days => (k ->> 'entry_days')::int),
    'entry_deadline', u.created_at + make_interval(days => (k ->> 'entry_days')::int));
end;
$$;

-- Ödülü dener: davet edilen yeterli gerçek maç bitirdiyse iki tarafa verir.
create or replace function _referral_try_reward(p_invitee uuid) returns boolean
language plpgsql as $$
declare
  k jsonb := _referral_rules();
  r referrals%rowtype;
  v_davetci_ok boolean;
begin
  select * into r from referrals where invitee_id = p_invitee for update;
  if not found or r.qualified_at is not null then return false; end if;
  if _referral_real_matches(p_invitee) < (k ->> 'matches_needed')::int then return false; end if;

  perform _gem_add(p_invitee, (k ->> 'invitee_gems')::int, 'referral_invitee', r.inviter_id::text,
                   'referral:' || p_invitee || ':invitee');

  select (not u.is_bot and u.deleted_at is null
          and (select count(*) from referrals x where x.inviter_id = r.inviter_id and x.inviter_rewarded)
              < (k ->> 'inviter_cap')::int)
    into v_davetci_ok from users u where u.id = r.inviter_id for update;
  if coalesce(v_davetci_ok, false) then
    perform _gem_add(r.inviter_id, (k ->> 'inviter_gems')::int, 'referral_inviter', p_invitee::text,
                     'referral:' || p_invitee || ':inviter');
  end if;

  update referrals set qualified_at = now(), inviter_rewarded = coalesce(v_davetci_ok, false)
  where invitee_id = p_invitee;
  return true;
end;
$$;

create or replace function apply_invite_code(p_user uuid, p_code text) returns jsonb
language plpgsql as $$
declare
  k jsonb := _referral_rules();
  u users%rowtype;
  v_kod text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  v_davetci users%rowtype;
begin
  select * into u from users where id = p_user for update;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  if exists (select 1 from referrals where invitee_id = p_user) then
    raise exception 'referral_already_used: Zaten bir davet kodu kullandın.';
  end if;
  if u.is_bot or u.created_at <= now() - make_interval(days => (k ->> 'entry_days')::int) then
    raise exception 'referral_too_late: Davet kodu yalnız hesap açıldıktan sonraki 7 gün içinde girilebilir.';
  end if;
  if length(v_kod) <> 8 then
    raise exception 'referral_code_not_found: Davet kodu bulunamadı.';
  end if;
  select * into v_davetci from users where invite_code = v_kod;
  if not found or v_davetci.is_bot or v_davetci.deleted_at is not null then
    raise exception 'referral_code_not_found: Davet kodu bulunamadı.';
  end if;
  if v_davetci.id = p_user then
    raise exception 'referral_self: Kendi davet kodunu giremezsin.';
  end if;

  insert into referrals (invitee_id, inviter_id, code) values (p_user, v_davetci.id, v_kod);
  -- Kodu geç giren ama maçlarını zaten oynamış oyuncu hemen ödül alır
  perform _referral_try_reward(p_user);
  return referral_status(p_user) || jsonb_build_object('inviter_username', v_davetci.username);
end;
$$;

-- Maç bitince iki oyuncu için de ödülü dene
create or replace function _referral_on_match_finished() returns trigger
language plpgsql as $$
declare v_oyuncu uuid;
begin
  foreach v_oyuncu in array array[new.player1_id, new.player2_id] loop
    if exists (select 1 from referrals where invitee_id = v_oyuncu and qualified_at is null) then
      begin
        perform _referral_try_reward(v_oyuncu);
      exception when others then
        insert into economy_errors (context, user_id, source_id, error)
        values ('referral_reward', v_oyuncu, new.id::text, sqlerrm);
      end;
    end if;
  end loop;
  return null;
end;
$$;

drop trigger if exists trg_referral_match_finished on matches;
create trigger trg_referral_match_finished
  after update of status on matches
  for each row
  when (new.status = 'finished' and old.status is distinct from 'finished' and new.mode in ('ranked', 'training'))
  execute function _referral_on_match_finished();
