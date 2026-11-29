-- =====================================================================
-- 069 - YONETIM PANELI: AYRI GIRIS, IKI ASAMALI DOGRULAMA, OTURUM (Gorev 3)
-- =====================================================================
-- * Yonetici girisi oyuncu girisinden AYRIDIR: kendi kullanici adi, bcrypt
--   parolasi ve TOTP anahtari (sunucuda AES-GCM ile sifreli). Hesap yalniz
--   sunucu komutuyla (bin/admin_setup.dart) olusturulur.
-- * 5 hatali denemede 15 dakika kilit; ayni TOTP kodu ikinci kez gecmez.
-- * Oturum: rastgele jeton (yalniz ozeti saklanir), 15 dk bosta / 8 saat
--   mutlak omur; kritik islem icin son 5 dakikada yeniden dogrulama.
-- * Rol yonetimi yalniz owner; son owner kaldirilamaz.
-- * Listeler sayfali ve filtreli; jeton, parola, magaza jetonu DONMEZ.
-- KULLANICI VERISI: yalniz yeni tablo/fonksiyon. Tekrar calistirilabilir.
-- =====================================================================

create table if not exists admin_credentials (
  user_id          uuid primary key references admin_users(user_id) on delete cascade,
  login            text not null unique check (login ~ '^[a-z0-9._-]{3,60}$'),
  password_hash    text not null,
  totp_secret_enc  text not null,
  totp_last_step   bigint not null default 0,
  failed_attempts  int not null default 0,
  locked_until     timestamptz,
  disabled         boolean not null default false,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create table if not exists admin_sessions (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references admin_credentials(user_id) on delete cascade,
  token_hash    text not null unique,
  csrf_hash     text not null,
  created_at    timestamptz not null default now(),
  last_seen_at  timestamptz not null default now(),
  expires_at    timestamptz not null,
  reauth_at     timestamptz,
  ip            text,
  user_agent    text,
  revoked_at    timestamptz
);
create index if not exists idx_admin_sessions_user on admin_sessions (user_id);

create table if not exists admin_auth_events (
  id          bigint generated always as identity primary key,
  user_id     uuid references users(id) on delete set null,
  login       text,
  event       text not null check (event ~ '^[a-z_]+$'),
  ip          text,
  created_at  timestamptz not null default now()
);
create index if not exists idx_admin_auth_events_time on admin_auth_events (created_at desc);
create index if not exists idx_admin_auth_events_user on admin_auth_events (user_id);

-- Hesap olustur / parolayi ve TOTP'yi yenile (yalniz sunucu komutu)
create or replace function admin_credential_set(p_username text, p_login text, p_password_hash text,
                                                p_totp_enc text, p_role text, p_by text)
returns jsonb
language plpgsql as $$
declare
  v_id uuid := (select id from users where username = p_username);
begin
  if v_id is null then raise exception 'user_not_found: Oyuncu bulunamadi: %', p_username; end if;
  if p_role not in ('viewer', 'operator', 'owner') then raise exception 'invalid_role: Gecersiz rol.'; end if;
  insert into admin_users (user_id, role, granted_by) values (v_id, p_role, p_by)
  on conflict (user_id) do update set role = excluded.role, granted_by = excluded.granted_by,
    granted_at = now(), revoked_at = null;
  insert into admin_credentials (user_id, login, password_hash, totp_secret_enc)
  values (v_id, lower(p_login), p_password_hash, p_totp_enc)
  on conflict (user_id) do update set login = excluded.login, password_hash = excluded.password_hash,
    totp_secret_enc = excluded.totp_secret_enc, totp_last_step = 0, failed_attempts = 0, locked_until = null,
    disabled = false, updated_at = now();
  update admin_sessions set revoked_at = now() where user_id = v_id and revoked_at is null;
  insert into monetization_admin_audit (actor, action, patch, reason)
  values (left(p_by, 100), 'admin_credential', jsonb_build_object('login', lower(p_login), 'role', p_role),
          'Yonetici hesabi sunucu komutuyla olusturuldu/yenilendi');
  return jsonb_build_object('user_id', v_id, 'login', lower(p_login), 'role', p_role);
end;
$$;

-- Giris icin bilgiler (yoksa / kapaliysa / kilitliyse neden)
create or replace function admin_auth_lookup(p_login text) returns jsonb
language sql stable as $$
  select jsonb_build_object('user_id', c.user_id, 'password_hash', c.password_hash,
           'totp_secret_enc', c.totp_secret_enc, 'totp_last_step', c.totp_last_step,
           'locked', coalesce(c.locked_until > now(), false), 'role', _admin_role(c.user_id))
  from admin_credentials c
  where c.login = lower(p_login) and not c.disabled and _admin_role(c.user_id) is not null;
$$;

create or replace function admin_auth_fail(p_login text, p_ip text) returns void
language plpgsql as $$
declare
  c admin_credentials%rowtype;
begin
  select * into c from admin_credentials where login = lower(p_login) for update;
  insert into admin_auth_events (user_id, login, event, ip) values (c.user_id, left(lower(p_login), 60), 'login_failed', p_ip);
  if c.user_id is null then return; end if;
  update admin_credentials set
    failed_attempts = case when locked_until is not null and locked_until <= now() then 1 else failed_attempts + 1 end,
    locked_until = case when (case when locked_until is not null and locked_until <= now() then 1
                                   else failed_attempts + 1 end) >= 5 then now() + interval '15 minutes' end
  where user_id = c.user_id;
end;
$$;

-- Basarili giris: TOTP adimi ilerlemeli (tekrar yok); oturum acilir
create or replace function admin_auth_success(p_user uuid, p_step bigint, p_token_hash text, p_csrf_hash text,
                                              p_ip text, p_agent text)
returns jsonb
language plpgsql as $$
declare
  c admin_credentials%rowtype;
begin
  select * into c from admin_credentials where user_id = p_user for update;
  if not found or c.disabled or _admin_role(p_user) is null or coalesce(c.locked_until > now(), false) then
    raise exception 'admin_forbidden: Giris yapilamaz.';
  end if;
  if p_step <= c.totp_last_step then raise exception 'totp_reused: Bu kod kullanildi; yeni kodu bekle.'; end if;
  update admin_credentials set totp_last_step = p_step, failed_attempts = 0, locked_until = null where user_id = p_user;
  insert into admin_sessions (user_id, token_hash, csrf_hash, expires_at, reauth_at, ip, user_agent)
  values (p_user, p_token_hash, p_csrf_hash, now() + interval '8 hours', now(), p_ip, left(p_agent, 200));
  insert into admin_auth_events (user_id, login, event, ip) values (p_user, c.login, 'login', p_ip);
  return jsonb_build_object('role', _admin_role(p_user), 'login', c.login);
end;
$$;

-- Her istekte: gecerli oturum mu (ve son gorulme tazelenir)
create or replace function admin_session_check(p_token_hash text) returns jsonb
language plpgsql as $$
declare
  s admin_sessions%rowtype;
  c admin_credentials%rowtype;
begin
  select * into s from admin_sessions where token_hash = p_token_hash;
  if not found or s.revoked_at is not null or s.expires_at <= now()
     or s.last_seen_at <= now() - interval '15 minutes' then
    return null;
  end if;
  select * into c from admin_credentials where user_id = s.user_id;
  if c.disabled or _admin_role(s.user_id) is null then return null; end if;
  update admin_sessions set last_seen_at = now() where id = s.id;
  return jsonb_build_object('user_id', s.user_id, 'role', _admin_role(s.user_id), 'login', c.login,
    'csrf_hash', s.csrf_hash, 'reauth_fresh', coalesce(s.reauth_at > now() - interval '5 minutes', false),
    'totp_secret_enc', c.totp_secret_enc, 'totp_last_step', c.totp_last_step, 'expires_at', s.expires_at);
end;
$$;

create or replace function admin_session_reauth(p_token_hash text, p_step bigint) returns void
language plpgsql as $$
declare
  s admin_sessions%rowtype;
  n int;
begin
  select * into s from admin_sessions where token_hash = p_token_hash and revoked_at is null;
  if not found then raise exception 'admin_forbidden: Oturum yok.'; end if;
  update admin_credentials set totp_last_step = p_step, failed_attempts = 0
  where user_id = s.user_id and totp_last_step < p_step;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'totp_reused: Bu kod kullanildi; yeni kodu bekle.'; end if;
  update admin_sessions set reauth_at = now() where id = s.id;
  insert into admin_auth_events (user_id, event) values (s.user_id, 'reauth');
end;
$$;

create or replace function admin_session_revoke(p_token_hash text) returns void
language sql as $$
  update admin_sessions set revoked_at = now() where token_hash = p_token_hash and revoked_at is null;
$$;

-- Rol ver / geri al (yalniz owner). Giris hesabi olan yonetici icin.
create or replace function admin_set_role(p_actor uuid, p_login text, p_role text, p_reason text) returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'owner');
  c admin_credentials%rowtype;
  v_eski text;
begin
  perform pg_advisory_xact_lock(hashtext('admin_roles'));
  select * into c from admin_credentials where login = lower(p_login) for update;
  if not found then raise exception 'admin_not_found: Yonetici bulunamadi.'; end if;
  if p_role is not null and p_role not in ('viewer', 'operator', 'owner') then
    raise exception 'invalid_role: Gecersiz rol.';
  end if;
  v_eski := _admin_role(c.user_id);
  if v_eski = 'owner' and p_role is distinct from 'owner'
     and (select count(*) from admin_users where role = 'owner' and revoked_at is null) <= 1 then
    raise exception 'last_owner: Son owner rolu kaldirilamaz.';
  end if;
  perform _admin_audit(v_etiket, 'admin_role',
    jsonb_build_object('login', c.login, 'from', v_eski, 'to', p_role), p_reason);
  if p_role is null then
    update admin_users set revoked_at = now() where user_id = c.user_id;
  else
    update admin_users set role = p_role, revoked_at = null, granted_by = v_etiket, granted_at = now()
    where user_id = c.user_id;
  end if;
  update admin_sessions set revoked_at = now() where user_id = c.user_id and revoked_at is null;
  return jsonb_build_object('login', c.login, 'role', p_role);
end;
$$;

create or replace function admin_unlock(p_actor uuid, p_login text, p_reason text) returns void
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'owner');
begin
  perform _admin_audit(v_etiket, 'admin_unlock', jsonb_build_object('login', lower(p_login)), p_reason);
  update admin_credentials set failed_attempts = 0, locked_until = null where login = lower(p_login);
  if not found then raise exception 'admin_not_found: Yonetici bulunamadi.'; end if;
end;
$$;

-- ---------------------------------------------------------------------
-- LISTELER (sayfali, filtreli)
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
