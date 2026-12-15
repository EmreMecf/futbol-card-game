-- =====================================================================
-- 083 - SEZON YOLU ELMASI SANDIKTA DA HARCANIR
-- =====================================================================
-- Urun karari (2026-12-15): Premium sezon yolundan gelen elmas artik
-- oyunda kazanilan (ucretsiz) elmas gibi verilir; sandigi erken acmada
-- da kullanilir. Magazadan gercek parayla alinan elmas (paketler) 081'deki
-- gibi YALNIZ kozmetikte kalir.
--
-- Not: premium yol odul turleri degismez (season_tiers 'paid_gems' kalir;
-- yalniz verilis bicimi degisir). Elmas yalniz sandik acmayi hizlandirir;
-- sandik hakki ve yuvalari ayni kalir.
--
-- Iade: premium iade edilirse sezon elmasi oyuncuda kalan ucretsiz
-- elmastan geri alinir; harcanmissa kalan kadar alinir ve kayda gecer
-- (sandik acilisi geri alinamaz). Iade geri alinirsa alinan kadar geri verilir.
--
-- Eski (ucretli olarak verilmis) sezon elmaslari icin
-- season_paid_gems_to_free() tanimlanir ama BU MIGRATION ONU CALISTIRMAZ:
-- mevcut bakiyeleri degistirdigi icin ayrica onayla calistirilir.
-- Bakiye, defter gecmisi ve diger kullanici verisi bu dosyada degismez.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Yardimci: iadede sezon elmasini ucretsiz kisimdan geri al
--    (harcanmissa kalan kadar). Alinan miktari dondurur.
-- ---------------------------------------------------------------------
create or replace function _season_gem_take(p_user_id uuid, p_amount int, p_source text, p_key text)
returns int
language plpgsql as $$
declare
  u   users%rowtype;
  v_n int;
  e   gem_ledger%rowtype;
begin
  select * into e from gem_ledger where idempotency_key = p_key;
  if found then return -e.delta; end if;
  select * into u from users where id = p_user_id for update;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  v_n := least(p_amount, greatest(0, case when unified_gem_wallet_enabled()
                                          then u.gems - u.cosmetic_only_gems else u.gems end));
  if v_n > 0 then
    perform _gem_add(p_user_id, -v_n, 'purchase_refund', p_source, p_key);
  end if;
  return v_n;
end;
$$;

-- ---------------------------------------------------------------------
-- 2) Eski sezon elmaslarini ucretsize cevir (ELLE, onayla calistirilir).
--    Yalniz premium yol talepleri; oyuncunun kalan ucretli/kozmetik
--    kismindan fazlasi cevrilmez. Tekrar calistirmak etkisizdir.
-- ---------------------------------------------------------------------
create or replace function season_paid_gems_to_free() returns int
language plpgsql as $$
declare
  c      season_claims%rowtype;
  u      users%rowtype;
  v_n    int;
  v_say  int := 0;
  v_tek  boolean := unified_gem_wallet_enabled();
begin
  for c in select * from season_claims
           where track = 'premium' and reward ->> 'type' = 'paid_gems'
             and result ? 'paid_gems' and not result ? 'gems'
           order by user_id, season_id, tier loop
    select * into u from users where id = c.user_id for update;
    v_n := least((c.result ->> 'paid_gems')::int, case when v_tek then u.cosmetic_only_gems else u.paid_gems end);
    if v_n > 0 then
      if v_tek then
        update users set cosmetic_only_gems = cosmetic_only_gems - v_n where id = u.id;
      else
        update users set paid_gems = paid_gems - v_n, gems = gems + v_n where id = u.id;
        insert into gem_ledger(user_id, delta, gems_after, reason, source_id, idempotency_key, currency)
        values (u.id, -v_n, u.paid_gems - v_n, 'season_gem_convert', '083',
                'season_convert:paid:' || c.user_id || ':' || c.season_id || ':' || c.tier, 'paid'),
               (u.id, v_n, u.gems + v_n, 'season_gem_convert', '083',
                'season_convert:free:' || c.user_id || ':' || c.season_id || ':' || c.tier, 'free');
      end if;
      v_say := v_say + 1;
    end if;
    -- Iade dogru cuzdandan geri alsin: talep artik ucretsiz elmas sayilir
    update season_claims set result = result || jsonb_build_object('gems', v_n, 'converted', true)
    where user_id = c.user_id and season_id = c.season_id and tier = c.tier and track = c.track;
  end loop;
  return v_say;
end;
$$;

-- ---------------------------------------------------------------------
-- 3) Odul verme: 080 ile ayni; yalniz 'paid_gems' dali ucretsiz elmas verir
-- ---------------------------------------------------------------------
create or replace function _season_grant(p_user_id uuid, p_season uuid, p_tier int, p_track text,
                                         p_auto boolean)
returns jsonb
language plpgsql as $$
declare
  r       jsonb;
  v_src   text := p_season || ':' || p_tier || ':' || p_track;
  v_key   text := 'season:' || p_season || ':' || p_tier || ':' || p_track || ':' || p_user_id;
  v_sonuc jsonb;
  v_eski  season_claims%rowtype;
  v_chest uuid;
begin
  select reward into r from season_tiers where season_id = p_season and tier = p_tier and track = p_track;
  if r is null then
    raise exception 'tier_not_found: Kademe bulunamadi.';
  end if;

  insert into season_claims (user_id, season_id, tier, track, reward, auto)
  values (p_user_id, p_season, p_tier, p_track, r, p_auto)
  on conflict do nothing;
  if not found then
    select * into v_eski from season_claims
    where user_id = p_user_id and season_id = p_season and tier = p_tier and track = p_track;
    return v_eski.result || jsonb_build_object('replay', true);
  end if;

  -- Sahip olunan kozmetik bos odul olmasin: guc vermeyen telafi
  if p_track = 'premium' and r ->> 'type' = 'item'
     and exists (select 1 from item_definitions where slug = r ->> 'slug' and kind = 'cosmetic' and overflow_coins = 0)
     and _item_qty(p_user_id, r ->> 'slug') > 0 then
    r := jsonb_build_object('type', 'style_points', 'amount', 100, 'instead_of', r ->> 'slug');
    update season_claims set reward = r
    where user_id = p_user_id and season_id = p_season and tier = p_tier and track = p_track;
  end if;

  case r ->> 'type'
  when 'coins' then
    perform _ledger_add(p_user_id, 'season_reward', (r ->> 'amount')::int,
                        jsonb_build_object('tier', p_tier, 'track', p_track),
                        'season_tier', v_src, v_key);
    v_sonuc := jsonb_build_object('coins', (r ->> 'amount')::int);
  when 'chest' then
    v_chest := _grant_chest(p_user_id, r ->> 'chest_type', 'season_tier', replace(v_src, ':', '_'));
    perform _ledger_add(p_user_id, 'season_reward', 0,
                        jsonb_build_object('tier', p_tier, 'track', p_track, 'chest_id', v_chest),
                        'season_tier', v_src, v_key);
    v_sonuc := jsonb_build_object('chest_id', v_chest, 'chest_type', r ->> 'chest_type');
  when 'item' then
    v_sonuc := grant_item(p_user_id, r ->> 'slug', (r ->> 'qty')::int, 'season_tier', v_src, v_key);
  when 'paid_gems' then
    -- 083: sezon elmasi oyunda kazanilan elmas gibi (sandikta da harcanir)
    perform _gem_add(p_user_id, (r ->> 'amount')::int, 'season_reward', v_src, v_key);
    v_sonuc := jsonb_build_object('gems', (r ->> 'amount')::int);
  when 'style_points' then
    perform _style_add(p_user_id, (r ->> 'amount')::int, 'season_reward', v_src, v_key);
    v_sonuc := jsonb_build_object('style_points', (r ->> 'amount')::int);
  else
    raise exception 'tier_not_found: Bilinmeyen odul turu.';
  end case;

  -- 080: additional free-track style reward; the base reward remains intact.
  if p_track='free' and r ? 'bonus_style_points' then
    if (r->>'bonus_style_points')::int not between 1 and 1000 then
      raise exception 'invalid_reward: Gecersiz stil puani.';
    end if;
    perform _style_add(p_user_id,(r->>'bonus_style_points')::int,'season_reward',v_src,v_key||':style_bonus');
    v_sonuc := v_sonuc || jsonb_build_object('bonus_style_points',(r->>'bonus_style_points')::int);
  end if;
  v_sonuc := jsonb_build_object('tier', p_tier, 'track', p_track, 'reward', r) || v_sonuc;
  update season_claims set result = v_sonuc
  where user_id = p_user_id and season_id = p_season and tier = p_tier and track = p_track;
  return v_sonuc;
end;
$$;

-- ---------------------------------------------------------------------
-- 4) Iade ve iade geri alma: 066 ile ayni; sezon elmasi talebin verilis
--    bicimine gore (ucretsiz / eski ucretli) geri alinir ve verilir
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
        if c.reward ->> 'type' = 'paid_gems' and c.result ? 'gems' then
          -- 083: ucretsiz verilen sezon elmasi; harcanmissa kalan kadar
          v_n := (c.result ->> 'gems')::int;
          if v_n > 0 and _season_gem_take(t.user_id, v_n, t.id::text,
                                          'refund:' || t.id || ':tier:' || c.tier || v_k) < v_n then
            perform _purchase_event(t.id, p_platform, p_store_tx, 'refund_season_gems_spent', false,
                                    'tier ' || c.tier);
          end if;
        elsif c.reward ->> 'type' = 'paid_gems' then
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
      if c.reward ->> 'type' = 'paid_gems' and c.result ? 'gems' then
        -- 083: iadede gercekten alinan kadar geri ver
        v_n := coalesce((select -delta from gem_ledger
                         where idempotency_key = 'refund:' || t.id || ':tier:' || c.tier
                               || case when t.reinstated_count > 0 then ':r' || t.reinstated_count else '' end), 0);
        if v_n > 0 then
          perform _gem_add(t.user_id, v_n, 'purchase_reinstate', t.id::text,
                           'reinstate:' || t.id || ':tier:' || c.tier || ':' || v_r);
        end if;
      elsif c.reward ->> 'type' = 'paid_gems' then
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

