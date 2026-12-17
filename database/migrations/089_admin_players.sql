-- =====================================================================
-- 089 — YÖNETİM PANELİ: OYUNCULAR
-- =====================================================================
-- Panelden oyuncu topluluğunu görmek ve tek tek oyuncuyu yönetmek:
--   1) admin_players_overview : üye, çevrimiçi, aktif, maç, kuyruk, ekonomi
--                               özeti + son 30 günün kayıt ve maç grafiği
--   2) admin_players_list     : arama, filtre, sıralama, sayfa
--   3) admin_player_detail    : bakiye, istatistik, son maçlar, defterler,
--                               satın almalar, bildirimler, yönetici işlemleri
--   4) admin_grant            : altın / elmas ver ya da düzelt (owner)
--   5) admin_set_ban          : askıya al / aç (operator)
--   6) admin_rename_player    : uygunsuz adı oyuncu_xxxx yap (operator)
--
-- Kurallar:
--   * Okuma viewer; askı ve ad operator; bakiye yalnız owner.
--   * Değiştiren her işlem gerekçe ister ve değiştirilemez denetim kaydına
--     (monetization_admin_audit) oyuncu kimliğiyle yazılır.
--   * Bakiye mevcut defterlerden geçer (economy_ledger / gem_ledger):
--     iz kalır, idempotency anahtarı aynı isteğin iki kez uygulanmasını önler.
--     Verilen elmas ÜCRETSİZ elmastır (satın alınmış elmas sayılmaz).
--   * E-posta: owner tam görür, diğer roller maskeli.
--   * "Çevrimiçi" uygulamayla aynı tanım: son görülme 10 dakika içinde.
-- =====================================================================

create index if not exists idx_users_created_at on users (created_at desc);
create index if not exists idx_users_last_seen on users (last_seen_at desc nulls last);
create index if not exists idx_matches_created_at on matches (created_at desc);
create index if not exists idx_admin_audit_user on monetization_admin_audit ((patch ->> 'user_id'));
create index if not exists idx_admin_audit_grant_key on monetization_admin_audit ((patch ->> 'key')) where action = 'player_grant';

-- E-postayı maskele: em***@gmail.com
create or replace function _admin_mask_email(p_email text) returns text
language sql immutable as $$
  select case
    when p_email is null or position('@' in p_email) = 0 then null
    else left(split_part(p_email, '@', 1), 2) || '***@' || split_part(p_email, '@', 2)
  end
$$;

-- Gerçek oyuncu: bot değil, silinmemiş
create or replace function _admin_real_player(u users) returns boolean
language sql immutable as $$
  select not u.is_bot and u.deleted_at is null
$$;

-- ---------------------------------------------------------------------
-- 1) ÖZET
-- ---------------------------------------------------------------------
create or replace function admin_players_overview(p_actor uuid) returns jsonb
language plpgsql stable as $$
declare
  v_bugun timestamptz := date_trunc('day', now());
begin
  perform _admin_require(p_actor, 'viewer');
  return jsonb_build_object(
    'generated_at', now(),
    'players', (select jsonb_build_object(
        'total',      count(*),
        'new_today',  count(*) filter (where created_at >= v_bugun),
        'new_7d',     count(*) filter (where created_at >= now() - interval '7 days'),
        'new_30d',    count(*) filter (where created_at >= now() - interval '30 days'),
        'online_now', count(*) filter (where last_seen_at > now() - interval '10 minutes'),
        'active_24h', count(*) filter (where last_seen_at > now() - interval '24 hours'),
        'active_7d',  count(*) filter (where last_seen_at > now() - interval '7 days'),
        'active_30d', count(*) filter (where last_seen_at > now() - interval '30 days'),
        'banned',     count(*) filter (where is_banned))
      from users u where _admin_real_player(u)),
    'deleted', (select count(*) from users where deleted_at is not null),
    'open_reports', (select count(*) from player_reports where status = 'open'),
    'bots',    (select count(*) from users where is_bot),
    'live', jsonb_build_object(
      'matches_active', (select count(*) from matches where status = 'active'),
      'players_in_match', (select count(distinct p) from (
          select player1_id p from matches where status = 'active'
          union all select player2_id from matches where status = 'active') x
          join users u on u.id = x.p and not u.is_bot),
      'in_queue', (select count(*) from matchmaking_queue where status = 'searching')),
    'matches', (select jsonb_build_object(
        'today', count(*) filter (where created_at >= v_bugun),
        'last_7d', count(*) filter (where created_at >= now() - interval '7 days'),
        'finished_7d', count(*) filter (where status = 'finished' and created_at >= now() - interval '7 days'))
      from matches where created_at >= now() - interval '7 days'),
    'economy', (select jsonb_build_object(
        'coins', coalesce(sum(coins), 0),
        'gems', coalesce(sum(gems), 0),
        'paid_gems', coalesce(sum(paid_gems), 0))
      from users u where _admin_real_player(u)),
    'daily', (select coalesce(jsonb_agg(jsonb_build_object('day', g.gun::date, 'signups', coalesce(k.n, 0),
                'matches', coalesce(m.n, 0)) order by g.gun), '[]'::jsonb)
      from generate_series(v_bugun - interval '29 days', v_bugun, interval '1 day') g(gun)
      left join (select date_trunc('day', created_at) gun, count(*) n from users u
                 where _admin_real_player(u) and created_at >= v_bugun - interval '29 days' group by 1) k on k.gun = g.gun
      left join (select date_trunc('day', created_at) gun, count(*) n from matches
                 where created_at >= v_bugun - interval '29 days' group by 1) m on m.gun = g.gun),
    'top_players', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (
        select id, username, mmr, wins, losses, draws from users u
        where _admin_real_player(u) and not is_banned order by mmr desc, wins desc limit 10) t),
    'recent_signups', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (
        select id, username, created_at from users u
        where _admin_real_player(u) order by created_at desc limit 8) t)
  );
end;
$$;

-- ---------------------------------------------------------------------
-- 2) LİSTE
-- ---------------------------------------------------------------------
-- p_status: '' (gerçek oyuncular) | online | active7 | new7 | banned | bots | deleted | all
-- p_sort:   created | seen | mmr | coins | gems | matches
create or replace function admin_players_list(p_actor uuid, p_q text default '', p_status text default '',
                                              p_sort text default 'created', p_page int default 1, p_size int default 25)
returns jsonb
language plpgsql stable as $$
declare
  v_owner boolean;
  v_q text := nullif(btrim(coalesce(p_q, '')), '');
  v_size int := least(greatest(coalesce(p_size, 25), 1), 500);
  v_page int := greatest(coalesce(p_page, 1), 1);
  v_total bigint;
  v_rows jsonb;
begin
  perform _admin_require(p_actor, 'viewer');
  v_owner := _admin_role(p_actor) = 'owner';
  if coalesce(p_status, '') not in ('', 'online', 'active7', 'new7', 'banned', 'bots', 'deleted', 'all') then
    raise exception 'invalid_request: Gecersiz filtre.';
  end if;
  if coalesce(p_sort, 'created') not in ('created', 'seen', 'mmr', 'coins', 'gems', 'matches') then
    raise exception 'invalid_request: Gecersiz siralama.';
  end if;

  with secili as (
    select u.* from users u
    where (case coalesce(p_status, '')
             when '' then _admin_real_player(u)
             when 'online' then _admin_real_player(u) and u.last_seen_at > now() - interval '10 minutes'
             when 'active7' then _admin_real_player(u) and u.last_seen_at > now() - interval '7 days'
             when 'new7' then _admin_real_player(u) and u.created_at > now() - interval '7 days'
             when 'banned' then u.is_banned
             when 'bots' then u.is_bot
             when 'deleted' then u.deleted_at is not null
             else true end)
      and (v_q is null
           or u.username ilike '%' || v_q || '%'
           or u.email::text ilike '%' || v_q || '%'
           or u.id::text = v_q)
  )
  select (select count(*) from secili),
         coalesce(jsonb_agg(satir order by sira1 desc nulls last, sira2 desc), '[]'::jsonb)
  into v_total, v_rows
  from (
    select jsonb_build_object(
             'id', s.id, 'username', s.username,
             'email', case when v_owner then s.email::text else _admin_mask_email(s.email::text) end,
             'created_at', s.created_at, 'last_seen_at', s.last_seen_at,
             'online', coalesce(s.last_seen_at > now() - interval '10 minutes', false),
             'mmr', s.mmr, 'wins', s.wins, 'losses', s.losses, 'draws', s.draws,
             'matches', s.wins + s.losses + s.draws,
             'coins', s.coins, 'gems', s.gems, 'paid_gems', s.paid_gems,
             'is_banned', s.is_banned, 'is_bot', s.is_bot, 'deleted', s.deleted_at is not null,
             'open_reports', (select count(*) from player_reports r where r.reported_id = s.id and r.status = 'open')
           ) satir,
           case coalesce(p_sort, 'created')
             when 'seen' then extract(epoch from s.last_seen_at)
             when 'mmr' then s.mmr
             when 'coins' then s.coins
             when 'gems' then s.gems + s.paid_gems
             when 'matches' then s.wins + s.losses + s.draws
             else extract(epoch from s.created_at) end::numeric sira1,
           extract(epoch from s.created_at)::numeric sira2
    from secili s
    order by sira1 desc nulls last, sira2 desc
    offset (v_page - 1) * v_size limit v_size
  ) t;

  return jsonb_build_object('total', v_total, 'page', v_page, 'size', v_size, 'rows', v_rows);
end;
$$;

-- ---------------------------------------------------------------------
-- 3) DETAY
-- ---------------------------------------------------------------------
create or replace function admin_player_detail(p_actor uuid, p_user uuid) returns jsonb
language plpgsql stable as $$
declare
  u users%rowtype;
  v_owner boolean;
begin
  perform _admin_require(p_actor, 'viewer');
  v_owner := _admin_role(p_actor) = 'owner';
  select * into u from users where id = p_user;
  if not found then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  return jsonb_build_object(
    'player', jsonb_build_object(
      'id', u.id, 'username', u.username,
      'email', case when v_owner then u.email::text else _admin_mask_email(u.email::text) end,
      'created_at', u.created_at, 'last_seen_at', u.last_seen_at,
      'online', coalesce(u.last_seen_at > now() - interval '10 minutes', false),
      'is_banned', u.is_banned, 'ban_reason', u.ban_reason, 'is_bot', u.is_bot, 'deleted_at', u.deleted_at,
      'mmr', u.mmr, 'wins', u.wins, 'losses', u.losses, 'draws', u.draws,
      'coins', u.coins, 'gems', u.gems, 'paid_gems', u.paid_gems, 'paid_gems_debt', u.paid_gems_debt,
      'cosmetic_only_gems', u.cosmetic_only_gems, 'style_points', u.style_points,
      'cards', (select count(*) from user_cards c where c.owner_id = u.id),
      'friends', (select count(*) from friendships f where f.status = 'accepted' and u.id in (f.user_low, f.user_high)),
      'blocked_by', (select count(*) from user_blocks b where b.blocked_id = u.id)),
    'matches', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select m.id, m.mode, m.status::text status, m.created_at, m.finished_at,
               (select username from users o where o.id = case when m.player1_id = u.id then m.player2_id else m.player1_id end) opponent,
               case when m.is_draw then 'draw' when m.winner_id = u.id then 'win' when m.winner_id is null then null else 'loss' end result
        from matches m where u.id in (m.player1_id, m.player2_id)
        order by m.created_at desc limit 15) t),
    'gem_ledger', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select delta, gems_after, reason, source_id, created_at from gem_ledger
        where user_id = u.id order by created_at desc limit 20) t),
    'coin_ledger', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select entry_type, coins_delta, coins_after, source_type, created_at from economy_ledger
        where user_id = u.id and coins_delta <> 0 order by created_at desc limit 20) t),
    'purchases', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select product_id, platform, environment, status, price_micros, currency, created_at from purchase_transactions
        where user_id = u.id order by created_at desc limit 20) t),
    'reports', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select r.id, r.reason, r.status, r.details, r.created_at, r.resolution,
               (select username from users x where x.id = r.reporter_id) reporter
        from player_reports r where r.reported_id = u.id order by r.created_at desc limit 20) t),
    'admin_actions', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select actor, action, patch, reason, created_at from monetization_admin_audit
        where patch ->> 'user_id' = u.id::text order by created_at desc limit 20) t)
  );
end;
$$;

-- ---------------------------------------------------------------------
-- 4) ALTIN / ELMAS VER (owner)
-- ---------------------------------------------------------------------
-- p_coins / p_gems: pozitif = ver, negatif = düzelt (bakiye eksiye inemez).
-- p_key: istemcinin ürettiği tekil anahtar; aynı istek iki kez gelirse
-- ikincisi bakiyeye dokunmaz (replay: true).
create or replace function admin_grant(p_actor uuid, p_user uuid, p_coins int, p_gems int, p_reason text, p_key text)
returns jsonb
language plpgsql as $$
declare
  v_label text;
  u users%rowtype;
  v_coins int := coalesce(p_coins, 0);
  v_gems int := coalesce(p_gems, 0);
  v_key text;
begin
  v_label := _admin_require(p_actor, 'owner');
  if p_key is null or p_key !~ '^[A-Za-z0-9_-]{8,80}$' then
    raise exception 'invalid_request: Istek anahtari gecersiz.';
  end if;
  v_key := 'admin_grant:' || p_key;
  perform pg_advisory_xact_lock(hashtext(v_key));
  -- Aynı istek daha önce uygulandıysa tekrar uygulama
  if exists (select 1 from monetization_admin_audit where action = 'player_grant' and patch ->> 'key' = v_key) then
    select * into u from users where id = p_user;
    return jsonb_build_object('replay', true, 'user_id', p_user, 'coins', u.coins, 'gems', u.gems);
  end if;
  if v_coins = 0 and v_gems = 0 then
    raise exception 'invalid_amount: Altin ya da elmas miktari gir.';
  end if;
  if abs(v_coins) > 1000000 or abs(v_gems) > 100000 then
    raise exception 'invalid_amount: Tek seferde en fazla 1.000.000 altin ve 100.000 elmas.';
  end if;
  select * into u from users where id = p_user for update;
  if not found or u.deleted_at is not null then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  if u.is_bot then
    raise exception 'invalid_request: Botlara bakiye verilmez.';
  end if;
  if u.coins + v_coins < 0 then
    raise exception 'invalid_amount: Oyuncunun altini yetmiyor (mevcut %).', u.coins;
  end if;
  if u.gems + v_gems < 0 then
    raise exception 'invalid_amount: Oyuncunun ucretsiz elmasi yetmiyor (mevcut %).', u.gems;
  end if;

  perform _admin_audit(v_label, 'player_grant',
    jsonb_build_object('user_id', u.id, 'username', u.username, 'coins', v_coins, 'gems', v_gems, 'key', v_key), p_reason);
  if v_coins <> 0 then
    perform _ledger_add(u.id, 'admin_grant', v_coins, '{}'::jsonb, 'admin', v_label, v_key || ':coins');
  end if;
  if v_gems <> 0 then
    perform _gem_add(u.id, v_gems, 'admin_grant', v_label, v_key || ':gems');
  end if;
  select * into u from users where id = p_user;
  return jsonb_build_object('replay', false, 'user_id', u.id, 'username', u.username, 'coins', u.coins, 'gems', u.gems);
end;
$$;

-- ---------------------------------------------------------------------
-- 5) ASKIYA AL / AÇ (operator)
-- ---------------------------------------------------------------------
create or replace function admin_set_ban(p_actor uuid, p_user uuid, p_banned boolean, p_reason text) returns jsonb
language plpgsql as $$
declare
  v_label text;
  u users%rowtype;
begin
  v_label := _admin_require(p_actor, 'operator');
  select * into u from users where id = p_user for update;
  if not found or u.deleted_at is not null or u.is_bot then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  if exists (select 1 from admin_users a where a.user_id = u.id and a.revoked_at is null) then
    raise exception 'invalid_request: Yonetici hesabi askiya alinamaz; once yetkisini kaldir.';
  end if;
  perform _admin_audit(v_label, case when p_banned then 'player_ban' else 'player_unban' end,
    jsonb_build_object('user_id', u.id, 'username', u.username), p_reason);
  update users set is_banned = p_banned,
                   ban_reason = case when p_banned then left(btrim(p_reason), 300) else null end
  where id = u.id;
  if p_banned then
    delete from matchmaking_queue where user_id = u.id;
  end if;
  return jsonb_build_object('user_id', u.id, 'is_banned', p_banned);
end;
$$;

-- ---------------------------------------------------------------------
-- 6) UYGUNSUZ ADI DEĞİŞTİR (operator)
-- ---------------------------------------------------------------------
create or replace function admin_rename_player(p_actor uuid, p_user uuid, p_reason text) returns jsonb
language plpgsql as $$
declare
  v_label text;
  u users%rowtype;
  v_yeni text;
begin
  v_label := _admin_require(p_actor, 'operator');
  select * into u from users where id = p_user for update;
  if not found or u.deleted_at is not null or u.is_bot then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  v_yeni := 'oyuncu_' || left(md5(u.id::text || clock_timestamp()::text), 8);
  perform _admin_audit(v_label, 'player_rename',
    jsonb_build_object('user_id', u.id, 'from', u.username, 'to', v_yeni), p_reason);
  update users set username = v_yeni where id = u.id;
  return jsonb_build_object('user_id', u.id, 'username', v_yeni);
end;
$$;
