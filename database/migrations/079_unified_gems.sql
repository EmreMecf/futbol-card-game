-- 079: one spendable wallet, activated explicitly during isolated staging bootstrap.
-- Keep historic paid/free ledger provenance and refund debt, not a second spendable wallet.
create table if not exists gem_wallet_config (
  singleton boolean primary key default true check(singleton),
  unified boolean not null default false,
  activated_at timestamptz,
  gold_daily_limit int not null default 1 check(gold_daily_limit between 1 and 100),
  chest_daily_limit int not null default 2 check(chest_daily_limit between 1 and 100)
);
insert into gem_wallet_config(singleton) values(true) on conflict do nothing;

create or replace function unified_gem_wallet_enabled() returns boolean
language sql stable as $$
  select coalesce((select unified from gem_wallet_config where singleton),false)
$$;

-- Run in a maintenance window. No user/ledger changes if already activated.
-- Transfer entries are balanced; historical transaction records are untouched.
create or replace function enable_unified_gem_wallet() returns boolean
language plpgsql as $$
begin
  lock table users in share row exclusive mode;
  perform 1 from gem_wallet_config where singleton for update;
  if unified_gem_wallet_enabled() then return false; end if;
  if exists(select 1 from users where gems::bigint+paid_gems::bigint>2147483647) then
    raise exception 'wallet_overflow: Elmas bakiyesi tasiyor.';
  end if;
  insert into gem_ledger(user_id,delta,gems_after,reason,source_id,idempotency_key,currency)
    select id,-paid_gems,0,'wallet_merge','079','wallet_merge:paid:'||id,'paid'
    from users where paid_gems>0;
  insert into gem_ledger(user_id,delta,gems_after,reason,source_id,idempotency_key,currency)
    select id,paid_gems,gems+paid_gems,'wallet_merge','079','wallet_merge:free:'||id,'free'
    from users where paid_gems>0;
  update users set gems=gems+paid_gems,paid_gems=0 where paid_gems>0;
  update gem_wallet_config set unified=true,activated_at=now() where singleton;
  return true;
end;
$$;

create or replace function _unified_gem_add(p_user_id uuid,p_delta int,p_reason text,p_source text,p_key text,
  p_paid boolean,p_to_debt boolean) returns int
language plpgsql as $$
declare
  u users%rowtype;
  e gem_ledger%rowtype;
  v_net int;
  v_debt int;
  v_limit int;
begin
  select * into u from users where id=p_user_id for update;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  select * into e from gem_ledger where idempotency_key=p_key;
  if found then
    if e.user_id<>p_user_id then raise exception 'invalid_request: Istek anahtari gecersiz.'; end if;
    return u.gems;
  end if;
  if u.paid_gems<>0 then raise exception 'wallet_inconsistent: Elmas cuzdanini yenile.'; end if;
  if p_delta<0 and p_reason in ('gold_exchange','chest_instant_open') then
    select case p_reason when 'gold_exchange' then gold_daily_limit else chest_daily_limit end into v_limit
      from gem_wallet_config where singleton;
    if (select count(*) from gem_ledger where user_id=p_user_id and reason=p_reason
        and delta<0 and created_at>=date_trunc('day',now() at time zone 'UTC') at time zone 'UTC')>=v_limit then
      raise exception 'daily_limit: Gunluk elmas harcama sinirina ulastin.';
    end if;
  end if;
  v_net:=p_delta;
  v_debt:=u.paid_gems_debt;
  if p_paid and p_delta>=0 then
    v_net:=greatest(0,p_delta-v_debt);
    v_debt:=greatest(0,v_debt-p_delta);
  elsif p_delta<0 and u.gems::bigint+p_delta<0 then
    if not p_to_debt then
      raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %',-p_delta,u.gems;
    end if;
    v_net:=-u.gems;
    v_debt:=v_debt+(-p_delta-u.gems);
  end if;
  update users set gems=gems+v_net,paid_gems_debt=v_debt where id=p_user_id;
  insert into gem_ledger(user_id,delta,gems_after,reason,source_id,idempotency_key,currency)
    values(p_user_id,v_net,u.gems+v_net,p_reason,p_source,p_key,case when p_paid then 'paid' else 'free' end);
  return u.gems+v_net;
end;
$$;

create or replace function _gem_add(p_user_id uuid, p_delta int, p_reason text, p_source text, p_key text)
returns int
language plpgsql as $$
declare
  v_gems int;
  v_eski gem_ledger%rowtype;
begin
  if unified_gem_wallet_enabled() then
    return _unified_gem_add(p_user_id,p_delta,p_reason,p_source,p_key,false,false);
  end if;
  -- Hızlı yol: anahtar zaten işlenmişse kilit almadan ilk sonucu döndür
  select * into v_eski from gem_ledger where idempotency_key = p_key;
  if found then
    return v_eski.gems_after;
  end if;
  select gems into v_gems from users where id = p_user_id for update;
  if not found then
    raise exception 'user_not_found: Oyuncu bulunamadi.';
  end if;
  -- Kilidi beklerken aynı anahtarla başka bir işlem bitmiş olabilir:
  -- READ COMMITTED'da bu sorgu yeni anlık görüntüyle onu görür.
  select * into v_eski from gem_ledger where idempotency_key = p_key;
  if found then
    return v_eski.gems_after;
  end if;
  if v_gems + p_delta < 0 then
    raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %', -p_delta, v_gems;
  end if;
  update users set gems = gems + p_delta where id = p_user_id;
  insert into gem_ledger (user_id, delta, gems_after, reason, source_id, idempotency_key)
  values (p_user_id, p_delta, v_gems + p_delta, p_reason, p_source, p_key);
  return v_gems + p_delta;
end;
$$;

create or replace function _paid_gem_add(p_user_id uuid, p_delta int, p_reason text, p_source text, p_key text,
                                         p_to_debt boolean default false)
returns int
language plpgsql as $$
declare
  v_gems int;
  v_borc int;
  v_eski gem_ledger%rowtype;
  v_net  int;
  v_yeni_borc int;
begin
  if unified_gem_wallet_enabled() then
    return _unified_gem_add(p_user_id,p_delta,p_reason,p_source,p_key,true,p_to_debt);
  end if;
  select * into v_eski from gem_ledger where idempotency_key = p_key;
  if found then return v_eski.gems_after; end if;
  select paid_gems, paid_gems_debt into v_gems, v_borc from users where id = p_user_id for update;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  select * into v_eski from gem_ledger where idempotency_key = p_key;
  if found then return v_eski.gems_after; end if;

  if p_delta >= 0 then
    v_net := greatest(0, p_delta - v_borc);
    v_yeni_borc := greatest(0, v_borc - p_delta);
  elsif v_gems + p_delta >= 0 then
    v_net := p_delta;
    v_yeni_borc := v_borc;
  elsif p_to_debt then
    v_net := -v_gems;
    v_yeni_borc := v_borc + (-p_delta - v_gems);
  else
    raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %', -p_delta, v_gems;
  end if;

  update users set paid_gems = paid_gems + v_net, paid_gems_debt = v_yeni_borc where id = p_user_id;
  insert into gem_ledger (user_id, delta, gems_after, reason, source_id, idempotency_key, currency)
  values (p_user_id, v_net, v_gems + v_net, p_reason, p_source, p_key, 'paid');
  return v_gems + v_net;
end;
$$;

create or replace function gem_status(p_user_id uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'gems', (select gems from users where id = p_user_id),
    'paid_gems', (select paid_gems from users where id = p_user_id),
    'unified_wallet', unified_gem_wallet_enabled(),
    'exchange', _gem_rules() -> 'exchange',
    'chest_gems', _gem_rules() -> 'chest',
    'open_seconds_per_gem', (_gem_rules() ->> 'open_seconds_per_gem')::int,
    'open_costs', coalesce((
      select jsonb_object_agg(c.id::text, gem_open_cost(c))
      from user_chests c
      where c.user_id = p_user_id and c.location = 'slot' and gem_open_cost(c) is not null
    ), '{}'::jsonb));
$$;
