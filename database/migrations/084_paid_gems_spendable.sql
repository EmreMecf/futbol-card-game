-- =====================================================================
-- 084 - SATIN ALINAN ELMAS SANDIK VE ALTINDA DA HARCANIR
-- =====================================================================
-- Urun karari (2026-12-16): magazadan gercek parayla alinan elmas artik
-- yalniz kozmetikte degil; sandigi erken acmada ve altin takasinda da
-- kullanilir (060-066 ve 081'deki "yalniz kozmetik" kurali kalkar).
--
-- Harcama sirasi: once oyunda kazanilan (ucretsiz) elmas, yetmezse
-- kalani satin alinan elmastan. Kozmetik alimi 062'deki gibi (once
-- ucretsiz, sonra ucretli). Iade ve borc mekanizmasi (061/066) aynen
-- calisir: harcanmis satin alinan elmas iade edilirse borca yazilir.
--
-- Not: sandik icerigi rastgeledir; gercek para -> elmas -> sandik yolu
-- acildigi icin magaza ve yasal tarafta cikma olasiliklarinin
-- gosterilmesi gerekir (bkz. docs).
-- Bakiye, defter gecmisi ve diger kullanici verisi bu dosyada degismez.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Ucretsiz cuzdan (tek cuzdan kapali): sandik/altin harcamasinda
--    ucretsiz elmas yetmezse kalan satin alinan elmastan dusulur
-- ---------------------------------------------------------------------
create or replace function _gem_add(p_user_id uuid, p_delta int, p_reason text, p_source text, p_key text)
returns int
language plpgsql as $$
declare
  v_gems int;
  v_paid int;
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
    if p_reason not in ('chest_instant_open', 'gold_exchange') then
      raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %', -p_delta, v_gems;
    end if;
    -- 084: kalan kisim satin alinan elmastan (ayri defter satiri, ':paid')
    select paid_gems into v_paid from users where id = p_user_id;
    if v_gems + v_paid + p_delta < 0 then
      raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %', -p_delta, v_gems + v_paid;
    end if;
    perform _paid_gem_add(p_user_id, v_gems + p_delta, p_reason, p_source, p_key || ':paid');
    p_delta := -v_gems;
  end if;
  update users set gems = gems + p_delta where id = p_user_id;
  insert into gem_ledger (user_id, delta, gems_after, reason, source_id, idempotency_key)
  values (p_user_id, p_delta, v_gems + p_delta, p_reason, p_source, p_key);
  return v_gems + p_delta;
end;
$$;

-- ---------------------------------------------------------------------
-- 2) Tek cuzdan: kozmetik disi harcama kozmetik kismina da girebilir
-- ---------------------------------------------------------------------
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
    -- 084: ucretsiz kisim yetmezse kalan, satin alinan (kozmetik) kisimdan
    v_only:=v_only+(v_free+p_delta);
  end if;
  update users set gems=gems+v_net,paid_gems_debt=v_debt,cosmetic_only_gems=least(v_only,gems+v_net)
  where id=p_user_id;
  insert into gem_ledger(user_id,delta,gems_after,reason,source_id,idempotency_key,currency)
    values(p_user_id,v_net,u.gems+v_net,p_reason,p_source,p_key,case when p_paid then 'paid' else 'free' end);
  return u.gems+v_net;
end;
$$;

-- ---------------------------------------------------------------------
-- 3) Durum: harcanabilir = tum elmas
-- ---------------------------------------------------------------------
create or replace function gem_status(p_user_id uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'gems', (select gems from users where id = p_user_id),
    'paid_gems', (select paid_gems from users where id = p_user_id),
    'unified_wallet', unified_gem_wallet_enabled(),
    -- 084: kozmetige ayrilmis kisim yok; hepsi her yerde harcanir
    'cosmetic_only_gems', 0,
    'spendable_gems', (select gems + paid_gems from users where id = p_user_id),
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
-- 4) Magaza aciklamalari (yalniz eski varsayilan metin degisir)
-- ---------------------------------------------------------------------
update product_catalog set description = 'Sandık açma, altın ve kozmetikte kullanılır.'
where category = 'GEM_PACK' and description = 'Kozmetik ürünlerde kullanılır.';
