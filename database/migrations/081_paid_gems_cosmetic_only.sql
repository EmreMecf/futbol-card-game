-- =====================================================================
-- 081 - TEK CUZDANDA SATIN ALINAN ELMAS YALNIZ KOZMETIKTE
-- =====================================================================
-- 079 tek cuzdani acinca ucretli ve ucretsiz elmas ayni bakiyede
-- toplaniyordu; satin alinan elmas altin takasina ve sandik acmaya da
-- gidebiliyordu (altin -> kart paketi). Kural (060-066): gercek parayla
-- alinan elmas YALNIZ kozmetige harcanir.
--
-- Oyuncu tek bakiye gormeye devam eder. users.cosmetic_only_gems, bu
-- bakiyenin satin alma kaynakli (yalniz kozmetikte harcanabilen) kismidir:
--   * satin alma / iade geri alma / ucretli sezon odulu -> bu kisma eklenir
--   * kozmetik alimi ve iade -> once bu kisimdan duser
--   * altin takasi, sandik acma ve diger harcamalar -> yalniz kalan
--     (ucretsiz) kisimdan; yetmezse reddedilir
--
-- Tek cuzdan acilmamis veritabaninda (varsayilan) davranis degismez.
-- Daha once acilmis veritabaninda kisim defterden yeniden hesaplanir;
-- bakiye, defter ve diger kullanici verisi DEGISMEZ.
-- =====================================================================

alter table users add column if not exists cosmetic_only_gems int not null default 0;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'users_cosmetic_only_gems_check') then
    alter table users add constraint users_cosmetic_only_gems_check
      check (cosmetic_only_gems >= 0 and cosmetic_only_gems <= gems);
  end if;
end $$;
comment on column users.cosmetic_only_gems is
  '081: gems icindeki satin alma kaynakli kisim; yalniz kozmetikte harcanir.';

-- ---------------------------------------------------------------------
-- 1) Tek cuzdana gecis: birlesen ucretli elmas kozmetik kismina yazilir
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
  update users set gems=gems+paid_gems,
                   cosmetic_only_gems=cosmetic_only_gems+paid_gems,
                   paid_gems=0
  where paid_gems>0;
  update gem_wallet_config set unified=true,activated_at=now() where singleton;
  return true;
end;
$$;

-- ---------------------------------------------------------------------
-- 2) Tek cuzdan hareketi (079 ile ayni imza, ayni bakiye ve borc sonucu;
--    ek olarak kozmetik kismi izlenir ve kozmetik disi harcamada korunur)
create or replace function _unified_gem_add(p_user_id uuid,p_delta int,p_reason text,p_source text,p_key text,
  p_paid boolean,p_to_debt boolean) returns int
language plpgsql as $$
declare
  u users%rowtype;
  e gem_ledger%rowtype;
  v_net int;
  v_debt int;
  v_limit int;
  v_only int;
  v_free int;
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
  v_only:=u.cosmetic_only_gems;
  v_free:=u.gems-u.cosmetic_only_gems;
  if p_delta>=0 then
    if p_paid then
      v_net:=greatest(0,p_delta-v_debt);
      v_debt:=greatest(0,v_debt-p_delta);
      v_only:=v_only+v_net;
    end if;
  elsif p_paid or p_reason='cosmetic_purchase' then
    -- Kozmetik alimi ve iade: once satin alma kaynakli kisim
    if u.gems::bigint+p_delta<0 then
      if not p_to_debt then
        raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %',-p_delta,u.gems;
      end if;
      v_net:=-u.gems;
      v_debt:=v_debt+(-p_delta-u.gems);
    end if;
    v_only:=greatest(0,v_only+v_net);
  elsif u.gems::bigint+p_delta<0 then
    raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %',-p_delta,u.gems;
  elsif v_free+p_delta<0 then
    raise exception 'paid_gems_cosmetic_only: Satin alinan elmas yalniz kozmetikte kullanilir. Gerekli: %, kullanilabilir: %',
      -p_delta,v_free;
  end if;
  update users set gems=gems+v_net,paid_gems_debt=v_debt,cosmetic_only_gems=least(v_only,gems+v_net)
  where id=p_user_id;
  insert into gem_ledger(user_id,delta,gems_after,reason,source_id,idempotency_key,currency)
    values(p_user_id,v_net,u.gems+v_net,p_reason,p_source,p_key,case when p_paid then 'paid' else 'free' end);
  return u.gems+v_net;
end;
$$;

-- ---------------------------------------------------------------------
-- 3) Durum: oyuncu tek bakiye gorur; kozmetik disi harcanabilir miktar ayrica
create or replace function gem_status(p_user_id uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'gems', (select gems from users where id = p_user_id),
    'paid_gems', (select paid_gems from users where id = p_user_id),
    'unified_wallet', unified_gem_wallet_enabled(),
    'cosmetic_only_gems', (select cosmetic_only_gems from users where id = p_user_id),
    'spendable_gems', (select gems - cosmetic_only_gems from users where id = p_user_id),
    'exchange', _gem_rules() -> 'exchange',
    'chest_gems', _gem_rules() -> 'chest',
    'open_seconds_per_gem', (_gem_rules() ->> 'open_seconds_per_gem')::int,
    'open_costs', coalesce((
      select jsonb_object_agg(c.id::text, gem_open_cost(c))
      from user_chests c
      where c.user_id = p_user_id and c.location = 'slot' and gem_open_cost(c) is not null
    ), '{}'::jsonb));
$$;

-- ---------------------------------------------------------------------
-- 4) Kozmetik kismini defterden yeniden kur (tek cuzdan aciksa).
--    Yalniz cosmetic_only_gems yazilir; bakiye ve defter degismez.
--    Gecmiste satin alinan elmasla yapilmis kozmetik disi harcama geri
--    alinmaz; o kisim artik ucretsiz sayilmaz, yalniz bundan sonrasi korunur.
create or replace function _rebuild_cosmetic_only_gems() returns int
language plpgsql as $$
declare
  v_basla timestamptz;
  v_user uuid;
  e record;
  p bigint;
  v_free bigint;
  v_yeni int;
  v_sayi int := 0;
begin
  if not unified_gem_wallet_enabled() then return 0; end if;
  lock table users in share row exclusive mode;
  select activated_at into v_basla from gem_wallet_config where singleton;
  for v_user in select distinct user_id from gem_ledger where created_at >= v_basla loop
    p := 0;
    for e in select delta, gems_after, reason, currency from gem_ledger
             where user_id = v_user and created_at >= v_basla order by id loop
      if e.reason = 'wallet_merge' then
        if e.currency = 'free' then p := p + e.delta; end if;
      elsif e.delta >= 0 then
        if e.currency = 'paid' then p := p + e.delta; end if;
      elsif e.currency = 'paid' or e.reason = 'cosmetic_purchase' then
        p := greatest(0, p + e.delta);
      else
        v_free := (e.gems_after - e.delta) - p;
        if -e.delta > v_free then p := greatest(0, p - (-e.delta - v_free)); end if;
      end if;
    end loop;
    update users set cosmetic_only_gems = least(greatest(p, 0), gems)::int
    where id = v_user and cosmetic_only_gems <> least(greatest(p, 0), gems)::int;
    if found then v_sayi := v_sayi + 1; end if;
  end loop;
  return v_sayi;
end;
$$;

do $$ begin perform _rebuild_cosmetic_only_gems(); end $$;
