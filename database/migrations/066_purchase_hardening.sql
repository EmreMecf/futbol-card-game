-- =====================================================================
-- 066 - SATIN ALMA SERTLESTIRME (Gorev 2)
-- =====================================================================
-- 1) ADET: Google coklu adet / iade edilebilir adet. Odul adetle carpilir.
-- 2) KALICI TESLIM BILDIRIMI KUYRUGU (purchase_store_jobs): odul ile AYNI
--    islemde kuyruga girer; sunucu odulden hemen sonra kapansa da onay
--    kaybolmaz. Basarisizlikta artan beklemeyle yeniden denenir, Google'in
--    3 gunluk otomatik iade penceresi dolunca "dead" olur (kayit kalir).
--    Jeton yalniz is acikken saklanir; biten/olu iste silinir.
-- 3) KISMI IADE (adet bazli / oransal), IADENIN GERI ALINMASI (Apple
--    REFUND_REVERSED) ve bekleyen odemenin iptali.
-- 4) MUTABAKAT icin son denetim zamani.
-- KULLANICI VERISI: yalniz yeni sutun/tablo. Tekrar calistirilabilir.
-- =====================================================================

alter table purchase_transactions add column if not exists quantity int not null default 1 check (quantity between 1 and 100);
alter table purchase_transactions add column if not exists refunded_gems int not null default 0 check (refunded_gems >= 0);
alter table purchase_transactions add column if not exists reinstated_count int not null default 0;
alter table purchase_transactions add column if not exists last_reconciled_at timestamptz;
create index if not exists idx_purchase_reconcile
  on purchase_transactions (platform, last_reconciled_at nulls first)
  where status in ('granted', 'acknowledged');

create table if not exists purchase_store_jobs (
  id                uuid primary key default gen_random_uuid(),
  purchase_id       uuid not null references purchase_transactions(id) on delete cascade,
  kind              text not null check (kind in ('acknowledge')),
  platform          text not null,
  store_product_id  text not null,
  purchase_token    text,
  status            text not null default 'pending' check (status in ('pending', 'done', 'dead')),
  attempts          int  not null default 0,
  next_attempt_at   timestamptz not null default now(),
  last_error        text,
  created_at        timestamptz not null default now(),
  finished_at       timestamptz,
  unique (purchase_id, kind),
  check (status = 'pending' or purchase_token is null)
);
create index if not exists idx_purchase_store_jobs_due on purchase_store_jobs (next_attempt_at) where status = 'pending';

-- ---------------------------------------------------------------------
-- ODUL: 063 surumu + adet + teslim bildirimi kuyrugu
-- ---------------------------------------------------------------------
drop function if exists purchase_grant_verified(uuid, text, text, text, text, text, text, bigint, text);

create or replace function purchase_grant_verified(
  p_user_id uuid, p_platform text, p_store_product text, p_store_tx text, p_token_hash text,
  p_environment text, p_state text, p_price_micros bigint default null, p_currency text default null,
  p_quantity int default 1, p_ack_token text default null)
returns jsonb
language plpgsql as $$
declare
  p      product_catalog%rowtype;
  t      purchase_transactions%rowtype;
  s      seasons%rowtype;
  v_n    int;
  v_adet int := coalesce(p_quantity, 1);
  v_red  text;
  i      record;
begin
  if p_store_tx is null or char_length(p_store_tx) not between 1 and 200 then
    raise exception 'invalid_purchase: Islem kimligi gecersiz.';
  end if;
  if v_adet not between 1 and 100 then raise exception 'invalid_purchase: Adet gecersiz.'; end if;
  perform pg_advisory_xact_lock(hashtext('purchase:' || p_platform || ':' || p_store_tx));
  p := _product_for_store(p_platform, p_store_product);
  if p.id is null then
    perform _purchase_event(null, p_platform, p_store_tx, 'grant_rejected', false, 'product_not_found');
    raise exception 'product_not_found: Urun bulunamadi.';
  end if;

  select * into t from purchase_transactions where platform = p_platform and store_transaction_id = p_store_tx for update;
  if not found and p_token_hash is not null then
    select * into t from purchase_transactions where purchase_token_hash = p_token_hash for update;
  end if;
  if found then
    if t.user_id <> p_user_id then
      perform _purchase_event(t.id, p_platform, p_store_tx, 'cross_account_blocked', false, p_user_id::text);
      raise exception 'purchase_belongs_to_another_account: Bu satin alma baska bir hesaba ait.';
    end if;
    if t.store_transaction_id like 'pending:%' and p_store_tx not like 'pending:%' then
      update purchase_transactions set store_transaction_id = p_store_tx where id = t.id returning * into t;
    end if;
    if t.status in ('granted', 'acknowledged', 'refunded', 'revoked', 'failed', 'cancelled')
       or (t.status = 'pending' and p_state = 'pending') then
      return jsonb_build_object('purchase_id', t.id, 'status', t.status, 'replay', true,
                                'paid_gems', (select paid_gems from users where id = p_user_id));
    end if;
  else
    insert into purchase_transactions (user_id, product_id, platform, store_transaction_id, purchase_token_hash,
                                       environment, status, price_micros, currency, contents)
    values (p_user_id, p.id, p_platform, p_store_tx, p_token_hash, coalesce(p_environment, 'production'),
            'verification_required', p_price_micros, p_currency, p.contents)
    returning * into t;
  end if;

  if p_state = 'pending' then
    update purchase_transactions set status = 'pending' where id = t.id;
    perform _purchase_event(t.id, p_platform, p_store_tx, 'purchase_pending', true, null);
    return jsonb_build_object('purchase_id', t.id, 'status', 'pending');
  end if;

  -- Adet: elmas icerigi carpilir (yalniz tuketilebilir urunde anlamli)
  if p.product_type <> 'consumable' then v_adet := 1; end if;
  update purchase_transactions set status = 'verified', verified_at = now(), quantity = v_adet,
    contents = case when contents ? 'paid_gems'
                    then contents || jsonb_build_object('paid_gems', (p.contents ->> 'paid_gems')::int * v_adet)
                    else contents end
  where id = t.id returning * into t;
  if p.purchase_limit is not null and _purchase_count(p_user_id, p.id) > p.purchase_limit then
    v_red := 'limit_exceeded';
  end if;

  if v_red is null and t.contents ? 'season_premium' then
    s := _current_season();
    if not _season_premium_power_free(s.id) then
      v_red := 'season_not_eligible';
    elsif _season_premium_owned(p_user_id, s.id) then
      v_red := 'already_owned';
    end if;
  end if;

  if v_red is not null then
    update purchase_transactions set status = 'failed', failure_reason = v_red || '_refund_required' where id = t.id;
    perform _purchase_event(t.id, p_platform, p_store_tx, 'grant_rejected', false, v_red || '_refund_required');
    return jsonb_build_object('purchase_id', t.id, 'status', 'failed', 'reason', v_red);
  end if;

  v_n := coalesce((t.contents ->> 'paid_gems')::int, 0);
  if v_n > 0 then
    perform _paid_gem_add(p_user_id, v_n, 'purchase', t.id::text, 'purchase:' || t.id);
  end if;
  for i in select x ->> 'slug' as slug, coalesce((x ->> 'qty')::int, 1) as qty
           from jsonb_array_elements(coalesce(t.contents -> 'items', '[]'::jsonb)) x loop
    perform grant_item(p_user_id, i.slug, i.qty, 'purchase', t.id::text, 'purchase_item:' || t.id || ':' || i.slug);
  end loop;
  if t.contents ? 'season_premium' then
    insert into user_seasons (user_id, season_id, premium) values (p_user_id, s.id, true)
    on conflict (user_id, season_id) do update set premium = true, updated_at = now();
    update purchase_transactions set contents = contents || jsonb_build_object('season_id', s.id, 'season_number', s.number)
    where id = t.id returning * into t;
  end if;
  update purchase_transactions set status = 'granted', granted_at = now() where id = t.id;
  -- Teslim bildirimi odulle AYNI islemde kuyruga girer
  if p_ack_token is not null then
    insert into purchase_store_jobs (purchase_id, kind, platform, store_product_id, purchase_token, next_attempt_at)
    values (t.id, 'acknowledge', p_platform, p_store_product, p_ack_token, now() + interval '1 minute')
    on conflict (purchase_id, kind) do nothing;
  end if;
  perform _purchase_event(t.id, p_platform, p_store_tx, 'purchase_granted', true, null);
  perform monetization_event(p_user_id, 'purchase_granted', null, null, jsonb_build_object('product', p.id));
  return jsonb_build_object('purchase_id', t.id, 'status', 'granted', 'contents', t.contents,
                            'paid_gems', (select paid_gems from users where id = p_user_id));
end;
$$;

-- Onaylandi: 061 + acik isi kapat
create or replace function purchase_mark_acknowledged(p_purchase uuid) returns void
language sql as $$
  update purchase_transactions set status = 'acknowledged', acknowledged_at = now()
  where id = p_purchase and status = 'granted';
  update purchase_store_jobs set status = 'done', finished_at = now(), purchase_token = null
  where purchase_id = p_purchase and kind = 'acknowledge' and status = 'pending';
$$;

-- Vadesi gelen isleri kirala (es zamanli isciler ayni isi almaz)
create or replace function purchase_jobs_claim(p_limit int default 20) returns jsonb
language sql as $$
  with al as (
    select id from purchase_store_jobs
    where status = 'pending' and next_attempt_at <= now()
    order by next_attempt_at
    for update skip locked
    limit least(greatest(p_limit, 1), 100)
  ), kirala as (
    update purchase_store_jobs j set next_attempt_at = now() + interval '5 minutes'
    from al where j.id = al.id
    returning j.*
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'job_id', id, 'purchase_id', purchase_id, 'platform', platform,
           'store_product_id', store_product_id, 'purchase_token', purchase_token, 'attempts', attempts)), '[]'::jsonb)
  from kirala;
$$;

create or replace function purchase_job_failed(p_job uuid, p_error text) returns text
language plpgsql as $$
declare
  j purchase_store_jobs%rowtype;
begin
  select * into j from purchase_store_jobs where id = p_job and status = 'pending' for update;
  if not found then return 'closed'; end if;
  if j.created_at < now() - interval '3 days' then
    update purchase_store_jobs set status = 'dead', finished_at = now(), purchase_token = null,
           attempts = attempts + 1, last_error = left(p_error, 200) where id = j.id;
    perform _purchase_event(j.purchase_id, j.platform, null, 'acknowledge_gave_up', false, p_error);
    return 'dead';
  end if;
  update purchase_store_jobs set attempts = attempts + 1, last_error = left(p_error, 200),
         next_attempt_at = now() + least(make_interval(mins => (2 ^ least(attempts, 10))::int), interval '6 hours')
  where id = j.id;
  return 'pending';
end;
$$;

-- ---------------------------------------------------------------------
-- IADE: tam (063 + kismi iade ve geri alma sonrasi dogru anahtar)
-- ---------------------------------------------------------------------
create or replace function purchase_refund(p_platform text, p_store_tx text, p_kind text, p_reason text)
returns jsonb
language plpgsql as $$
declare
  t   purchase_transactions%rowtype;
  v_n int;
  v_s uuid;
  v_k text;
  i   record;
  c   season_claims%rowtype;
begin
  if p_kind not in ('refunded', 'revoked') then raise exception 'invalid_refund: Gecersiz iade turu.'; end if;
  perform pg_advisory_xact_lock(hashtext('purchase:' || p_platform || ':' || p_store_tx));
  select * into t from purchase_transactions where platform = p_platform and store_transaction_id = p_store_tx for update;
  if not found then
    perform _purchase_event(null, p_platform, p_store_tx, 'refund_unknown_purchase', false, p_reason);
    return jsonb_build_object('status', 'unknown');
  end if;
  if t.status in ('refunded', 'revoked') then
    return jsonb_build_object('purchase_id', t.id, 'status', t.status, 'replay', true);
  end if;
  v_k := case when t.reinstated_count > 0 then ':r' || t.reinstated_count else '' end;
  if t.status in ('granted', 'acknowledged') then
    -- Kismi iadeyle zaten geri alinan kisim tekrar alinmaz
    v_n := greatest(0, coalesce((t.contents ->> 'paid_gems')::int, 0) - t.refunded_gems);
    if v_n > 0 then
      perform _paid_gem_add(t.user_id, -v_n, 'purchase_refund', t.id::text, 'refund:' || t.id || v_k, true);
    end if;
    for i in select x ->> 'slug' as slug, coalesce((x ->> 'qty')::int, 1) as qty
             from jsonb_array_elements(coalesce(t.contents -> 'items', '[]'::jsonb)) x loop
      begin
        perform _item_take(t.user_id, i.slug, i.qty);
        delete from user_equipped where user_id = t.user_id and item_slug = i.slug and _item_qty(t.user_id, i.slug) = 0;
      exception when others then
        perform _purchase_event(t.id, p_platform, p_store_tx, 'refund_item_missing', false, i.slug);
      end;
    end loop;
    v_s := nullif(t.contents ->> 'season_id', '')::uuid;
    if v_s is not null then
      update user_seasons set premium = false, updated_at = now() where user_id = t.user_id and season_id = v_s;
      for c in select * from season_claims where user_id = t.user_id and season_id = v_s and track = 'premium' loop
        if c.reward ->> 'type' = 'paid_gems' then
          perform _paid_gem_add(t.user_id, -((c.reward ->> 'amount')::int), 'purchase_refund', t.id::text,
                                'refund:' || t.id || ':tier:' || c.tier || v_k, true);
        elsif c.reward ->> 'type' = 'item' then
          begin
            perform _item_take(t.user_id, c.reward ->> 'slug', coalesce((c.reward ->> 'qty')::int, 1));
            delete from user_equipped where user_id = t.user_id and item_slug = c.reward ->> 'slug';
          exception when others then
            perform _purchase_event(t.id, p_platform, p_store_tx, 'refund_item_missing', false, c.reward ->> 'slug');
          end;
        end if;
      end loop;
    end if;
  end if;
  update purchase_transactions
  set status = p_kind, refunded_at = now(), failure_reason = left(p_reason, 200),
      refunded_gems = case when t.status in ('granted', 'acknowledged')
                           then coalesce((t.contents ->> 'paid_gems')::int, 0) else refunded_gems end
  where id = t.id;
  update purchase_store_jobs set status = 'done', finished_at = now(), purchase_token = null
  where purchase_id = t.id and status = 'pending';
  perform _purchase_event(t.id, p_platform, p_store_tx, 'purchase_' || p_kind, true, p_reason);
  perform monetization_event(t.user_id, 'purchase_refunded', null, null, jsonb_build_object('product', t.product_id));
  return jsonb_build_object('purchase_id', t.id, 'status', p_kind,
                            'paid_gems', (select paid_gems from users where id = t.user_id),
                            'paid_gems_debt', (select paid_gems_debt from users where id = t.user_id));
end;
$$;

-- KISMI IADE: adet bazli (p_units = TOPLAM iade edilen adet) ya da oransal
-- (p_share_milli = TOPLAM iade orani, 100000 = %100). Tekrar gelirse yalniz
-- fark alinir. Tumu iade edildiyse tam iade akisina gecer.
create or replace function purchase_partial_refund(p_platform text, p_store_tx text, p_units int,
                                                   p_share_milli int, p_reason text)
returns jsonb
language plpgsql as $$
declare
  t        purchase_transactions%rowtype;
  v_toplam int;
  v_oran   numeric;
  v_hedef  int;
  v_fark   int;
begin
  perform pg_advisory_xact_lock(hashtext('purchase:' || p_platform || ':' || p_store_tx));
  select * into t from purchase_transactions where platform = p_platform and store_transaction_id = p_store_tx for update;
  if not found then
    perform _purchase_event(null, p_platform, p_store_tx, 'refund_unknown_purchase', false, p_reason);
    return jsonb_build_object('status', 'unknown');
  end if;
  if t.status not in ('granted', 'acknowledged') then
    return jsonb_build_object('purchase_id', t.id, 'status', t.status, 'replay', true);
  end if;
  v_oran := case when p_units is not null then p_units::numeric / t.quantity
                 else p_share_milli::numeric / 100000 end;
  if v_oran is null or v_oran <= 0 then
    raise exception 'invalid_refund: Iade orani gecersiz.';
  end if;
  v_toplam := coalesce((t.contents ->> 'paid_gems')::int, 0);
  if v_oran >= 1 or v_toplam = 0 then
    -- Elmassiz urunde (kozmetik, premium) kismi iade bolunemez: kayda gecer,
    -- yalniz tam iade urunu geri alir
    if v_oran >= 1 then return purchase_refund(p_platform, p_store_tx, 'refunded', p_reason); end if;
    perform _purchase_event(t.id, p_platform, p_store_tx, 'partial_refund_not_divisible', false, p_reason);
    return jsonb_build_object('purchase_id', t.id, 'status', t.status, 'removed', 0);
  end if;
  -- Adet bazlida tam sayi aritmetigi (1/3 gibi oranlarda yuvarlama kaybi olmasin)
  v_hedef := case when p_units is not null then (v_toplam * p_units) / t.quantity
                  else floor(v_toplam * v_oran)::int end;
  v_fark := v_hedef - t.refunded_gems;
  if v_fark <= 0 then
    return jsonb_build_object('purchase_id', t.id, 'status', t.status, 'replay', true, 'removed', 0);
  end if;
  perform _paid_gem_add(t.user_id, -v_fark, 'purchase_refund', t.id::text,
                        'refund_part:' || t.id || ':' || t.reinstated_count || ':' || v_hedef, true);
  update purchase_transactions set refunded_gems = v_hedef where id = t.id;
  perform _purchase_event(t.id, p_platform, p_store_tx, 'purchase_partial_refund', true, p_reason);
  return jsonb_build_object('purchase_id', t.id, 'status', t.status, 'removed', v_fark,
                            'paid_gems', (select paid_gems from users where id = t.user_id),
                            'paid_gems_debt', (select paid_gems_debt from users where id = t.user_id));
end;
$$;

-- IADE GERI ALINDI (magaza iadeyi iptal etti): icerik yeniden verilir
create or replace function purchase_reinstate(p_platform text, p_store_tx text, p_reason text)
returns jsonb
language plpgsql as $$
declare
  t   purchase_transactions%rowtype;
  v_s uuid;
  v_n int;
  v_r int;
  i   record;
  c   season_claims%rowtype;
begin
  perform pg_advisory_xact_lock(hashtext('purchase:' || p_platform || ':' || p_store_tx));
  select * into t from purchase_transactions where platform = p_platform and store_transaction_id = p_store_tx for update;
  if not found then return jsonb_build_object('status', 'unknown'); end if;
  if t.status not in ('refunded', 'revoked') or t.granted_at is null then
    return jsonb_build_object('purchase_id', t.id, 'status', t.status, 'replay', true);
  end if;
  v_r := t.reinstated_count + 1;
  v_n := t.refunded_gems;
  if v_n > 0 then
    perform _paid_gem_add(t.user_id, v_n, 'purchase_reinstate', t.id::text, 'reinstate:' || t.id || ':' || v_r);
  end if;
  for i in select x ->> 'slug' as slug, coalesce((x ->> 'qty')::int, 1) as qty
           from jsonb_array_elements(coalesce(t.contents -> 'items', '[]'::jsonb)) x loop
    perform grant_item(t.user_id, i.slug, i.qty, 'purchase', t.id::text,
                       'reinstate_item:' || t.id || ':' || i.slug || ':' || v_r);
  end loop;
  v_s := nullif(t.contents ->> 'season_id', '')::uuid;
  if v_s is not null then
    insert into user_seasons (user_id, season_id, premium) values (t.user_id, v_s, true)
    on conflict (user_id, season_id) do update set premium = true, updated_at = now();
    for c in select * from season_claims where user_id = t.user_id and season_id = v_s and track = 'premium' loop
      if c.reward ->> 'type' = 'paid_gems' then
        perform _paid_gem_add(t.user_id, (c.reward ->> 'amount')::int, 'purchase_reinstate', t.id::text,
                              'reinstate:' || t.id || ':tier:' || c.tier || ':' || v_r);
      elsif c.reward ->> 'type' = 'item' then
        perform grant_item(t.user_id, c.reward ->> 'slug', coalesce((c.reward ->> 'qty')::int, 1), 'purchase',
                           t.id::text, 'reinstate_tier:' || t.id || ':' || c.tier || ':' || v_r);
      end if;
    end loop;
  end if;
  update purchase_transactions set status = 'granted', refunded_at = null, refunded_gems = 0,
         reinstated_count = v_r, failure_reason = null where id = t.id;
  perform _purchase_event(t.id, p_platform, p_store_tx, 'purchase_reinstated', true, p_reason);
  return jsonb_build_object('purchase_id', t.id, 'status', 'granted',
                            'paid_gems', (select paid_gems from users where id = t.user_id));
end;
$$;

-- Bekleyen odeme magazada iptal edildi (odul hic verilmedi)
create or replace function purchase_cancel_pending(p_token_hash text, p_reason text) returns int
language plpgsql as $$
declare
  n int := 0;
  t record;
begin
  for t in update purchase_transactions set status = 'cancelled', failure_reason = left(p_reason, 200)
           where purchase_token_hash = p_token_hash and status = 'pending'
           returning id, platform, store_transaction_id loop
    perform _purchase_event(t.id, t.platform, t.store_transaction_id, 'purchase_cancelled', true, p_reason);
    n := n + 1;
  end loop;
  return n;
end;
$$;

-- Mutabakat: en uzun suredir denetlenmeyen islemler (sirayla doner)
create or replace function purchase_reconcile_batch(p_platform text, p_limit int default 50, p_days int default 90)
returns jsonb
language sql as $$
  with al as (
    select id from purchase_transactions
    where platform = p_platform and status in ('granted', 'acknowledged')
      and created_at > now() - make_interval(days => p_days)
      and (last_reconciled_at is null or last_reconciled_at < now() - interval '1 day')
    order by last_reconciled_at nulls first, created_at
    for update skip locked
    limit least(greatest(p_limit, 1), 200)
  ), isaretle as (
    update purchase_transactions t set last_reconciled_at = now() from al where t.id = al.id
    returning t.store_transaction_id
  )
  select coalesce(jsonb_agg(store_transaction_id), '[]'::jsonb) from isaretle;
$$;
