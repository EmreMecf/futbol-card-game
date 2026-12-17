-- =====================================================================
-- 088 - OYUNCU GUVENLIGI: KULLANICI ADI FILTRESI, ENGELLEME, BILDIRME
-- =====================================================================
-- App Store 1.2 (kullanici icerigi) ve 2.1 incelemesi: oyuncular birbirinin
-- kullanici adini gorur (profil, arkadas, rakip). Gerekenler:
--   1) Uygunsuz kullanici adi suzgeci: yeni hesap ve ad degisikligi.
--      Mevcut adlar DEGISMEZ; yonetici bildirim uzerine yeniden adlandirir.
--   2) Engelleme: engelleyen/engellenen arasinda arkadaslik, istek, dostluk
--      maci daveti, oda ve dereceli eslesme olmaz; arkadaslik silinir.
--   3) Bildirme: neden + istege bagli aciklama; yonetim panelinde liste,
--      cozum (yok say / coz / yeniden adlandir / hesabi askiya al), denetim.
-- Bakiye ve ekonomi verisine dokunulmaz.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) KULLANICI ADI SUZGECI
-- ---------------------------------------------------------------------
create table if not exists username_blocklist (
  term  text primary key check (term ~ '^[a-z]{2,30}$'),
  mode  text not null check (mode in ('contains', 'word'))
);
comment on table username_blocklist is
  '088: yasak kullanici adi terimleri. contains: bitisik adin icinde gecerse; word: adin tamami ya da bir kelimesi ise (kisa kelimelerde yanlis pozitifi onler).';

insert into username_blocklist (term, mode) values
  -- Terör / nefret (adin icinde gecmesi yeter)
  ('osama', 'contains'), ('binladin', 'contains'), ('ladin', 'word'), ('hitler', 'contains'),
  ('nazi', 'word'), ('nazist', 'contains'), ('alkaide', 'contains'), ('alqaeda', 'contains'),
  ('isid', 'word'), ('isis', 'word'), ('daes', 'word'), ('daesh', 'contains'), ('pkk', 'word'),
  ('taliban', 'contains'), ('cihatci', 'contains'), ('jihad', 'contains'), ('terorist', 'contains'),
  ('terrorist', 'contains'), ('kkk', 'word'), ('holocaust', 'contains'), ('soykirim', 'contains'),
  -- Türkçe küfür ve cinsel içerik
  ('orospu', 'contains'), ('siktir', 'contains'), ('sikis', 'contains'), ('sikik', 'contains'),
  ('sikerim', 'contains'), ('sikeyim', 'contains'), ('amcik', 'contains'),
  ('aminako', 'contains'), ('amk', 'word'), ('aq', 'word'), ('yarrak', 'contains'), ('yarak', 'word'),
  ('pic', 'word'), ('pezevenk', 'contains'), ('kahpe', 'contains'), ('kaltak', 'contains'),
  ('gavat', 'contains'), ('ibne', 'contains'), ('gotveren', 'contains'),
  ('gotos', 'contains'), ('got', 'word'), ('sik', 'word'), ('yavsak', 'contains'), ('serefsiz', 'contains'),
  ('dalyarak', 'contains'), ('fahise', 'contains'), ('porno', 'contains'), ('seks', 'word'),
  ('tecavuz', 'contains'), ('pedofil', 'contains'), ('ananisik', 'contains'), ('anan', 'word'),
  -- İngilizce
  ('fuck', 'contains'), ('fuk', 'word'), ('shit', 'contains'), ('bitch', 'contains'), ('cunt', 'word'),
  ('nigger', 'contains'), ('nigga', 'contains'), ('faggot', 'contains'), ('fag', 'word'),
  ('whore', 'contains'), ('slut', 'contains'), ('rape', 'word'), ('rapist', 'contains'),
  ('pedo', 'word'), ('porn', 'contains'), ('penis', 'contains'), ('vagina', 'contains'),
  ('dick', 'word'), ('cock', 'word'), ('pussy', 'contains'), ('asshole', 'contains'),
  ('retard', 'contains'), ('motherfucker', 'contains'), ('sex', 'word'), ('kys', 'word'),
  -- Resmî görünen adlar
  ('admin', 'word'), ('administrator', 'contains'), ('moderator', 'contains'), ('yonetici', 'word'),
  ('destek', 'word'), ('support', 'word'), ('official', 'word'), ('resmi', 'word'),
  ('futbolcardarena', 'contains')
on conflict (term) do nothing;

-- Türkçe harfler ve rakam/simge yerine harf (0->o, 1->i, 3->e, 4->a, 5->s, 7->t, @->a, $->s)
create or replace function _username_words(p_name text) returns text[]
language sql immutable as $$
  select coalesce(array_agg(translate(w, '013457@$', 'oieasta' || 's')) filter (where w <> ''), '{}')
  from regexp_split_to_table(
         lower(translate(coalesce(p_name, ''), 'İIıŞşĞğÜüÖöÇçÂâÎîÛû', 'iiissgguuooccaaiiuu')),
         '[^a-z0-9@$]+') as w
$$;

create or replace function username_allowed(p_name text) returns boolean
language sql stable as $$
  with k as (select _username_words(p_name) as w),
       b as (select array_to_string(k.w, '') as bitisik, k.w from k)
  select not exists (
    select 1 from username_blocklist t, b
    where (t.mode = 'contains' and position(t.term in b.bitisik) > 0)
       or (t.mode = 'word' and (t.term = any(b.w) or t.term = b.bitisik))
  )
$$;

create or replace function _username_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' or new.username is distinct from old.username then
    -- Sistem adlari (silinen hesap, yonetici yeniden adlandirmasi) suzgece takilmaz
    if not coalesce(new.is_bot, false) and new.username !~ '^(silindi|oyuncu)_[0-9a-f]+$'
       and not username_allowed(new.username) then
      raise exception 'username_not_allowed: Bu kullanici adi kullanilamaz. Lutfen baska bir ad sec.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_username_guard on users;
create trigger trg_username_guard before insert or update of username on users
  for each row execute function _username_guard();

-- ---------------------------------------------------------------------
-- 2) ENGELLEME
-- ---------------------------------------------------------------------
create table if not exists user_blocks (
  blocker_id  uuid not null references users(id) on delete cascade,
  blocked_id  uuid not null references users(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index if not exists idx_user_blocks_blocked on user_blocks (blocked_id);
comment on table user_blocks is '088: oyuncu engelleme. Iki yonlu etkilesim kapanir (arkadaslik, davet, eslesme).';

create or replace function users_blocked(p_a uuid, p_b uuid) returns boolean
language sql stable as $$
  select exists (select 1 from user_blocks
                 where (blocker_id = p_a and blocked_id = p_b) or (blocker_id = p_b and blocked_id = p_a))
$$;

create or replace function block_player(p_user uuid, p_target uuid) returns jsonb
language plpgsql as $$
begin
  if p_user = p_target then raise exception 'block_self: Kendini engelleyemezsin.'; end if;
  if not exists (select 1 from users where id = p_target and not coalesce(is_bot, false)) then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  if (select count(*) from user_blocks where blocker_id = p_user) >= 1000 then
    raise exception 'block_limit: En fazla 1000 oyuncu engellenebilir.';
  end if;
  insert into user_blocks (blocker_id, blocked_id) values (p_user, p_target) on conflict do nothing;
  delete from friendships where user_low = least(p_user, p_target) and user_high = greatest(p_user, p_target);
  update friend_challenges set status = 'cancelled', responded_at = now()
  where status = 'pending' and ((from_id = p_user and to_id = p_target) or (from_id = p_target and to_id = p_user));
  return jsonb_build_object('blocked', true, 'player_id', p_target);
end;
$$;

create or replace function unblock_player(p_user uuid, p_target uuid) returns jsonb
language sql as $$
  with d as (delete from user_blocks where blocker_id = p_user and blocked_id = p_target returning 1)
  select jsonb_build_object('blocked', false, 'player_id', p_target)
$$;

create or replace function blocked_players(p_user uuid) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'username', u.username, 'blocked_at', b.created_at)
                            order by b.created_at desc), '[]'::jsonb)
  from user_blocks b join users u on u.id = b.blocked_id
  where b.blocker_id = p_user
$$;

-- Engelli cift arasinda yeni arkadaslik / davet / oda olusmaz
create or replace function _block_guard_pair() returns trigger
language plpgsql as $$
declare
  a uuid;
  b uuid;
begin
  if tg_table_name = 'friendships' then
    a := new.user_low; b := new.user_high;
  elsif tg_table_name = 'friend_challenges' then
    a := new.from_id; b := new.to_id;
  else
    if new.guest_id is null or new.guest_id is not distinct from old.guest_id then return new; end if;
    a := new.host_id; b := new.guest_id;
  end if;
  if users_blocked(a, b) then
    raise exception 'player_blocked: Bu oyuncuyla etkilesim kapali (engellendi).';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_block_guard on friendships;
create trigger trg_block_guard before insert on friendships for each row execute function _block_guard_pair();
drop trigger if exists trg_block_guard on friend_challenges;
create trigger trg_block_guard before insert on friend_challenges for each row execute function _block_guard_pair();
drop trigger if exists trg_block_guard on friend_rooms;
create trigger trg_block_guard before update of guest_id on friend_rooms for each row execute function _block_guard_pair();

-- ---------------------------------------------------------------------
-- 3) BILDIRME
-- ---------------------------------------------------------------------
create table if not exists player_reports (
  id           uuid primary key default gen_random_uuid(),
  reporter_id  uuid references users(id) on delete set null,
  reported_id  uuid not null references users(id) on delete cascade,
  reason       text not null check (reason in ('offensive_username', 'harassment', 'cheating', 'other')),
  details      text check (details is null or char_length(details) <= 500),
  match_id     uuid,
  reported_username text not null,
  status       text not null default 'open' check (status in ('open', 'resolved', 'dismissed')),
  created_at   timestamptz not null default now(),
  resolved_at  timestamptz,
  resolved_by  text,
  resolution   text
);
create index if not exists idx_player_reports_open on player_reports (created_at desc) where status = 'open';
create index if not exists idx_player_reports_reporter on player_reports (reporter_id, created_at desc);
create index if not exists idx_player_reports_reported on player_reports (reported_id, status);
comment on table player_reports is
  '088: oyuncu bildirimleri. Yonetim panelinde incelenir (hedef: 24 saat). Bildirildigi andaki kullanici adi saklanir.';

create or replace function report_player(p_user uuid, p_target uuid, p_reason text, p_details text, p_match uuid)
returns jsonb
language plpgsql as $$
declare
  v_ad   text;
  v_id   uuid;
begin
  if p_user = p_target then raise exception 'report_self: Kendini bildiremezsin.'; end if;
  select username into v_ad from users where id = p_target;
  if v_ad is null then raise exception 'player_not_found: Oyuncu bulunamadi.'; end if;
  if p_reason not in ('offensive_username', 'harassment', 'cheating', 'other') then
    raise exception 'invalid_reason: Gecersiz bildirim nedeni.';
  end if;
  -- Ayni oyuncu icin acik bildirim varsa tekrar kayit acilmaz
  select id into v_id from player_reports
  where reporter_id = p_user and reported_id = p_target and status = 'open' and reason = p_reason;
  if v_id is not null then
    return jsonb_build_object('report_id', v_id, 'status', 'open', 'replay', true);
  end if;
  if (select count(*) from player_reports where reporter_id = p_user and created_at > now() - interval '1 day') >= 20 then
    raise exception 'report_limit: Bugun cok fazla bildirim gonderdin. Yarin tekrar dene.';
  end if;
  insert into player_reports (reporter_id, reported_id, reason, details, match_id, reported_username)
  values (p_user, p_target, p_reason, nullif(left(btrim(coalesce(p_details, '')), 500), ''), p_match, v_ad)
  returning id into v_id;
  return jsonb_build_object('report_id', v_id, 'status', 'open');
end;
$$;

-- Yonetici: bildirimi coz. Islemler: dismiss, resolve, rename (adi
-- "oyuncu_xxxxxxxx" yapar), ban (hesabi askiya alir). Ayni oyuncunun diger
-- acik bildirimleri de ayni sonucla kapanir. Gerekce denetim kaydina yazilir.
create or replace function admin_resolve_report(p_actor uuid, p_report uuid, p_action text, p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'operator');
  r        player_reports%rowtype;
  v_yeni   text;
  v_durum  text;
  v_n      int;
begin
  if p_action not in ('dismiss', 'resolve', 'rename', 'ban') then
    raise exception 'invalid_action: Gecersiz islem.';
  end if;
  select * into r from player_reports where id = p_report for update;
  if not found then raise exception 'report_not_found: Bildirim bulunamadi.'; end if;
  perform _admin_audit(v_etiket, 'player_report_' || p_action,
                       jsonb_build_object('report_id', r.id, 'player_id', r.reported_id,
                                          'username', r.reported_username, 'reason', r.reason), p_reason);
  if p_action = 'rename' then
    v_yeni := 'oyuncu_' || substr(md5(r.reported_id::text || clock_timestamp()::text), 1, 8);
    update users set username = v_yeni where id = r.reported_id;
  elsif p_action = 'ban' then
    update users set is_banned = true, ban_reason = left(p_reason, 200) where id = r.reported_id;
    delete from matchmaking_queue where user_id = r.reported_id;
  end if;
  v_durum := case p_action when 'dismiss' then 'dismissed' else 'resolved' end;
  update player_reports
  set status = v_durum, resolved_at = now(), resolved_by = v_etiket,
      resolution = p_action || ': ' || left(p_reason, 200)
  where status = 'open' and (id = r.id or (p_action <> 'dismiss' and reported_id = r.reported_id));
  get diagnostics v_n = row_count;
  return jsonb_build_object('report_id', r.id, 'status', v_durum, 'closed', v_n, 'new_username', v_yeni);
end;
$$;

-- ---------------------------------------------------------------------
-- 4) DERECELI ESLESME: engelli cift eslesmez (053 ile ayni, tek kosul eklendi)
-- ---------------------------------------------------------------------
create or replace function find_match(p_user_id uuid, p_deck_id uuid, p_protected_card_ids uuid[] DEFAULT '{}'::uuid[])
 RETURNS json
 LANGUAGE plpgsql
AS $$
declare
  v_err       text;
  v_mmr       int;
  v_banned    boolean;
  v_active    uuid;
  v_opponent  record;
  v_match_id  uuid;
  v_mode      text := matchmaking_mode();
  v_power     numeric;                             -- ESLESTIRME MODU (024)
  v_my_wait   int := 0;
  v_population int := 0;
begin
  select mmr, is_banned into v_mmr, v_banned
  from users where id = p_user_id;

  if not found then
    raise exception 'Kullanici bulunamadi.';
  end if;

  if v_banned then
    raise exception 'Hesabiniz askiya alinmis. Mac aranamaz.';
  end if;

  -- Zaten devam eden maci varsa direkt oraya yonlendir
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;

  -- Deste ve koruma dogrulamasi (ISTEMCIYE GUVENME)
  v_err := validate_deck(p_user_id, p_deck_id);
  if v_err is not null then
    raise exception '%', v_err;
  end if;

  v_err := validate_protection(p_user_id, p_deck_id, p_protected_card_ids);
  if v_err is not null then
    raise exception '%', v_err;
  end if;

  -- -------------------------------------------------------------------
  -- KRITIK BOLGE (Race Condition korumasi)
  -- -------------------------------------------------------------------
  -- Iki oyuncu ayni milisaniyede "Mac Ara" derse ikisi de birbirini
  -- gormeyip kuyrukta kalabilir ya da bir oyuncu iki maca birden girebilir.
  -- Bu advisory lock sayesinde eslestirme kodu ayni anda tek bir
  -- transaction tarafindan calistirilir. Transaction bitince otomatik acilir.
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));

  -- ESLESTIRME MODU (024): kadro gucu ve BENIM bekleme surem
  -- (find_match her 4 sn yeniden cagriliyor; ilk giris zamani korunuyor)
  v_power := deck_power(p_deck_id);
  select (extract(epoch from (now() - created_at)) / 10)::int
  into v_my_wait
  from matchmaking_queue
  where user_id = p_user_id and status = 'searching';
  v_my_wait := coalesce(v_my_wait, 0);

  -- Prevent simultaneous requests from generating two matches for one player.
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;

  -- Bayat kuyruk kayitlarini temizle (uygulama kapanmis olabilir)
  -- 053: istemci aramada her 4 sn yokluyor; 20 sn sessiz kalan kayit
  -- uygulamasi kapanmis bir oyuncudur (eskiden 2 dk: hayalet rakip).
  delete from matchmaking_queue
  where status = 'searching'
    and updated_at < now() - interval '20 seconds';

  -- Real-time population counts only live searching entries, not registered users.
  select count(*) into v_population from matchmaking_queue
  where status = 'searching';

  -- Uygun rakip ara: MMR farki en yakin olan, esitlikte en uzun bekleyen.
  -- Bekleme suresi arttikca MMR toleransi genisler (her 10 sn'de +50).
  select q.user_id, q.deck_id, q.protected_card_ids
  into v_opponent
  from matchmaking_queue q
  where q.status = 'searching'
    and q.user_id <> p_user_id
    and not users_blocked(p_user_id, q.user_id)  -- 088
    and (
      -- 'mmr' (BUGUNKU KURAL, varsayilan): degismedi
      (v_mode = 'mmr' and abs(q.mmr - v_mmr) <=
        200 + (extract(epoch from (now() - q.created_at)) / 10)::int * 50)
      or
      -- 'adaptive': population-aware MMR window; max 30s on sparse queue.
      -- For a new user at 1000 MMR and another at 1000, immediate match.
      (v_mode = 'adaptive' and abs(q.mmr - v_mmr) <=
         case
           when v_population < 5 then
             case when greatest(extract(epoch from now() - q.created_at),v_my_wait * 10) >= 30 then 2147483647
                  when greatest(extract(epoch from now() - q.created_at),v_my_wait * 10) >= 20 then 1200
                  when greatest(extract(epoch from now() - q.created_at),v_my_wait * 10) >= 10 then 600
                  else 300 end
           else
             case when greatest(extract(epoch from now() - q.created_at),v_my_wait * 10) >= 60 then 2147483647
                  when greatest(extract(epoch from now() - q.created_at),v_my_wait * 10) >= 40 then 1000
                  when greatest(extract(epoch from now() - q.created_at),v_my_wait * 10) >= 20 then 500
                  else 200 end
         end)
      or
      -- 'combined' (ALTERNATIF, onay bekliyor): MMR + kadro gucu.
      -- Uzaklik = |dMMR|/100 + |dGuc|/1.5; sinir 2 + 0.5 x bekleme adimi
      -- (iki tarafin uzun bekleyeni esas alinir). Simulasyon:
      -- packages/tactics_prototype/lib/src/matchmaking.dart
      (v_mode = 'combined' and
        abs(q.mmr - v_mmr) / 100.0
          + abs(coalesce(q.deck_power, v_power) - v_power) / 1.5
        <= 2 + 0.5 * greatest(
             (extract(epoch from (now() - q.created_at)) / 10)::int,
             v_my_wait))
    )
  order by
    case when v_mode = 'combined'
         then abs(q.mmr - v_mmr) / 100.0
              + abs(coalesce(q.deck_power, v_power) - v_power) / 1.5
         when v_mode = 'adaptive'
         then abs(q.mmr - v_mmr) / 100.0
              + abs(coalesce(q.deck_power, v_power) - v_power) / 2.0
         else abs(q.mmr - v_mmr) end asc,
    q.created_at asc
  limit 1
  for update skip locked;

  if found then
    -- Rakibin destesi hala gecerli mi? (bu arada kart kaybetmis olabilir)
    v_err := validate_deck(v_opponent.user_id, v_opponent.deck_id);

    if v_err is not null then
      -- Rakibin destesi bozulmus: kuyruktan dusur
      update matchmaking_queue
      set status = 'cancelled'
      where user_id = v_opponent.user_id;
    else
      v_match_id := _create_match(
        v_opponent.user_id, v_opponent.deck_id, v_opponent.protected_card_ids,
        p_user_id,          p_deck_id,          p_protected_card_ids
      );

      -- Bekleyen oyuncuya haber ver (NOTIFY trigger'i devreye girer)
      update matchmaking_queue
      set status = 'matched', match_id = v_match_id
      where user_id = v_opponent.user_id;

      update matchmaking_queue
      set status = 'matched', match_id = v_match_id
      where user_id = p_user_id;

      return json_build_object('status', 'matched', 'match_id', v_match_id);
    end if;
  end if;

  -- Rakip yok -> kuyruga gir
  insert into matchmaking_queue (user_id, deck_id, protected_card_ids, mmr, deck_power, status, match_id)
  values (p_user_id, p_deck_id, p_protected_card_ids, v_mmr, v_power, 'searching', null)
  on conflict (user_id) do update
  set deck_id            = excluded.deck_id,
      protected_card_ids = excluded.protected_card_ids,
      mmr                = excluded.mmr,
      deck_power         = excluded.deck_power,
      status             = 'searching',
      match_id           = null,
      updated_at         = now();

  return json_build_object('status', 'queued', 'match_id', null);
end;
$$
;

-- ---------------------------------------------------------------------
-- 5) YONETIM PANELI LISTESI: 'reports' (069 ile ayni, bir kaynak eklendi)
-- ---------------------------------------------------------------------
create or replace function admin_list(p_actor uuid, p_resource text, p_filters jsonb default '{}'::jsonb,
                                      p_page int default 1, p_size int default 25)
returns jsonb
language plpgsql stable as $$
declare
  f       jsonb := coalesce(p_filters, '{}'::jsonb);
  v_boy   int := least(greatest(coalesce(p_size, 25), 1), 500);
  v_atla  int := (greatest(coalesce(p_page, 1), 1) - 1) * least(greatest(coalesce(p_size, 25), 1), 500);
  v_ara   text := nullif(btrim(coalesce(f ->> 'q', '')), '');
  v_durum text := nullif(f ->> 'status', '');
  v_bas   timestamptz := nullif(f ->> 'from', '')::timestamptz;
  v_sql   text;
  v_rows  jsonb;
  v_n     bigint;
begin
  perform _admin_require(p_actor, case when p_resource = 'admins' then 'owner' else 'viewer' end);
  v_sql := case p_resource
    when 'purchases' then
      'select t.id, t.created_at, u.username, t.product_id, t.platform, t.environment, t.status, t.quantity,
              t.price_micros, t.currency, t.refunded_gems, t.failure_reason, t.store_transaction_id
       from purchase_transactions t join users u on u.id = t.user_id
       where ($1 is null or u.username ilike ''%'' || $1 || ''%'' or t.product_id ilike ''%'' || $1 || ''%''
              or t.store_transaction_id = $1)
         and ($2 is null or t.status = $2) and ($3 is null or t.created_at >= $3)'
    when 'refunds' then
      'select t.id, t.refunded_at as created_at, u.username, t.product_id, t.platform, t.status, t.refunded_gems,
              t.failure_reason, u.paid_gems_debt
       from purchase_transactions t join users u on u.id = t.user_id
       where (t.status in (''refunded'', ''revoked'') or t.refunded_gems > 0)
         and ($1 is null or u.username ilike ''%'' || $1 || ''%'') and ($2 is null or t.status = $2)
         and ($3 is null or coalesce(t.refunded_at, t.created_at) >= $3)'
    when 'errors' then
      'select * from (
         select created_at, ''purchase'' as source, event as kind, platform || '' '' || coalesce(store_transaction_id, '''') as ref,
                detail from purchase_verification_events where not ok
         union all
         select received_at, ''ssv'', outcome, coalesce(transaction_id, ''''), case when signature_valid then '''' else ''gecersiz imza'' end
         from ad_ssv_events where outcome not in (''granted'', ''credit'', ''duplicate'')
         union all
         select created_at, ''economy'', context, coalesce(source_id, ''''), error from economy_errors where resolved_at is null
         union all
         select coalesce(finished_at, created_at), ''store_job'', status, purchase_id::text, last_error
         from purchase_store_jobs where status = ''dead'' or attempts > 0
       ) e
       where ($1 is null or e.ref ilike ''%'' || $1 || ''%'' or e.detail ilike ''%'' || $1 || ''%'')
         and ($2 is null or e.source = $2) and ($3 is null or e.created_at >= $3)'
    when 'ad_sessions' then
      'select s.id, s.created_at, u.username, s.placement, s.status, s.reward, s.reject_reason, s.client_platform
       from ad_sessions s join users u on u.id = s.user_id
       where ($1 is null or u.username ilike ''%'' || $1 || ''%'') and ($2 is null or s.status = $2)
         and ($3 is null or s.created_at >= $3)'
    when 'audit' then
      'select id, created_at, actor, action, from_version, to_version, patch, reason from monetization_admin_audit
       where ($1 is null or actor ilike ''%'' || $1 || ''%'' or reason ilike ''%'' || $1 || ''%'')
         and ($2 is null or action = $2) and ($3 is null or created_at >= $3)'
    when 'products' then
      'select id, category, status, product_type, name, contents, purchase_limit, platforms, google_product_id,
              apple_product_id, sort_order as sira, created_at,
              (select count(*) from purchase_transactions t where t.product_id = p.id
                 and t.status in (''granted'', ''acknowledged'')) as satis
       from product_catalog p
       where ($1 is null or id ilike ''%'' || $1 || ''%'' or name ilike ''%'' || $1 || ''%'')
         and ($2 is null or status = $2 or category = $2) and ($3 is null or created_at >= $3)'
    when 'offers' then
      'select o.id, o.item_slug, d.name, d.cosmetic_slot, o.price_gems, o.price_style, o.status, o.featured,
              o.ends_at, o.created_at,
              (select count(*) from cosmetic_purchases c where c.offer_id = o.id) as satis
       from cosmetic_offers o join item_definitions d on d.slug = o.item_slug
       where ($1 is null or o.id ilike ''%'' || $1 || ''%'' or d.name ilike ''%'' || $1 || ''%'')
         and ($2 is null or o.status = $2 or d.cosmetic_slot = $2) and ($3 is null or o.created_at >= $3)'
    when 'seasons' then
      'select s.number, s.name, s.status, s.starts_at as created_at, s.ends_at, s.rules_version,
              _season_premium_power_free(s.id) as power_free,
              (select count(*) from user_seasons u where u.season_id = s.id) as players,
              (select count(*) from user_seasons u where u.season_id = s.id and u.premium) as premium_players,
              (select reward ->> ''slug'' from season_tiers t where t.season_id = s.id and t.track = ''premium'' and t.tier = 1) as frame_tier1
       from seasons s
       where ($1 is null or s.name ilike ''%'' || $1 || ''%'') and ($2 is null or s.status = $2)
         and ($3 is null or s.starts_at >= $3)'
    when 'segments' then
      'select u.username, u.created_at, u.mmr, u.wins, u.losses, u.gems, u.paid_gems, u.style_points,
              coalesce(p.n, 0) as satin_alim, coalesce(a.n, 0) as reklam_odulu, m.son as son_mac,
              case when coalesce(p.n, 0) > 0 then ''payer''
                   when m.son is null or m.son < now() - interval ''7 days'' then ''inactive''
                   when coalesce(a.n, 0) > 0 then ''ad_viewer''
                   when u.created_at > now() - interval ''7 days'' then ''new'' else ''free'' end as segment
       from users u
       left join (select user_id, count(*) as n from purchase_transactions
                  where status in (''granted'', ''acknowledged'') group by user_id) p on p.user_id = u.id
       left join (select user_id, count(*) as n from ad_sessions where status in (''granted'', ''credit'')
                  group by user_id) a on a.user_id = u.id
       left join lateral (select max(created_at) as son from matches
                  where player1_id = u.id or player2_id = u.id) m on true
       where not u.is_bot and ($1 is null or u.username ilike ''%'' || $1 || ''%'')
         and ($3 is null or u.created_at >= $3)
         and ($2 is null or $2 = case when coalesce(p.n, 0) > 0 then ''payer''
                   when m.son is null or m.son < now() - interval ''7 days'' then ''inactive''
                   when coalesce(a.n, 0) > 0 then ''ad_viewer''
                   when u.created_at > now() - interval ''7 days'' then ''new'' else ''free'' end)'
    when 'reports' then
      'select r.id, r.created_at, r.status, r.reason, r.reported_username, u.username as current_username,
              u.is_banned, coalesce(m.username, ''(silinmis)'') as reporter, r.details, r.match_id,
              (select count(*) from player_reports o where o.reported_id = r.reported_id and o.status = ''open'') as open_reports,
              r.resolved_at, r.resolved_by, r.resolution
       from player_reports r join users u on u.id = r.reported_id
       left join users m on m.id = r.reporter_id
       where ($1 is null or r.reported_username ilike ''%'' || $1 || ''%'' or u.username ilike ''%'' || $1 || ''%''
              or m.username ilike ''%'' || $1 || ''%'')
         and ($2 is null or r.status = $2 or r.reason = $2) and ($3 is null or r.created_at >= $3)'
    when 'admins' then
      'select c.login, u.username, coalesce(_admin_role(c.user_id), ''revoked'') as role, c.disabled, c.locked_until,
              c.created_at, (select max(created_at) from admin_auth_events e where e.user_id = c.user_id and e.event = ''login'') as last_login
       from admin_credentials c join users u on u.id = c.user_id
       where ($1 is null or c.login ilike ''%'' || $1 || ''%'') and ($2 is null or _admin_role(c.user_id) = $2)
         and ($3 is null or c.created_at >= $3)'
  end;
  if v_sql is null then raise exception 'invalid_resource: Bilinmeyen liste.'; end if;
  execute 'select count(*) from (' || v_sql || ') x' into v_n using v_ara, v_durum, v_bas;
  execute 'select coalesce(jsonb_agg(to_jsonb(x)), ''[]''::jsonb) from (select * from (' || v_sql || ') y order by '
          || case p_resource when 'products' then 'sira, id' when 'seasons' then 'number desc'
                             when 'offers' then 'id' else 'created_at desc nulls last' end
          || ' limit $4 offset $5) x'
    into v_rows using v_ara, v_durum, v_bas, v_boy, v_atla;
  return jsonb_build_object('rows', v_rows, 'total', v_n, 'page', greatest(coalesce(p_page, 1), 1), 'size', v_boy);
end;
$$;
