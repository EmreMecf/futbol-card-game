-- =====================================================================
-- 086 - SEZON YOLU CESITLENDI (kural surum 3) + PREMIUM IADE KAPSAMI
-- =====================================================================
-- Urun karari (2026-12-16): 084'ten sonra satin alinan elmas sandikta da
-- harcandigi icin "premium yol guc vermez" kurali (063) anlamini yitirdi.
-- Premium yol artik altin, sandik, joker, ustalik kitabi, hizlandirici,
-- anahtar, enerji icecegi ve elmas verir; ucretsiz yol da cesitlendi.
--
-- 1) season_rules surum 3: yalniz BUNDAN SONRA olusan sezonlar kullanir.
--    Suren sezonun kademeleri (season_tiers) ve alinmis oduller degismez.
-- 2) _season_premium_power_free: premium yol varsa satis acik.
-- 3) Premium iadesi (karar: secenek a): altin ve elmas elde kalan kadar,
--    esya elde kalan kadar geri alinir; acilmamis sandik silinir. Harcanan
--    ya da acilan geri alinamaz, olay kaydina yazilir. Iade geri alinirsa
--    yalniz alinan kadar geri verilir.
-- 4) Premium Sezon Yolu urun aciklamasi.
-- Bakiye, defter gecmisi ve diger kullanici verisi bu dosyada degismez.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) SEZON KURALI SURUM 3
-- ---------------------------------------------------------------------
insert into economy_config_versions (kind, version, payload, note)
select 'season_rules', 3,
       v2.payload || jsonb_build_object('premium_power_free', false, 'tiers', $json$[
    {"tier": 1, "free": {"type": "coins", "amount": 80}, "premium": {"type": "item", "slug": "frame_pass_ice", "qty": 1}},
    {"tier": 2, "free": {"type": "item", "slug": "joker_gold", "qty": 2}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 3, "free": {"type": "chest", "chest_type": "silver"}, "premium": {"type": "chest", "chest_type": "gold"}},
    {"tier": 4, "free": {"type": "coins", "amount": 90}, "premium": {"type": "item", "slug": "chest_speedup_2h", "qty": 2}},
    {"tier": 5, "free": {"type": "item", "slug": "energy_drink", "qty": 1}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 6, "free": {"type": "coins", "amount": 100}, "premium": {"type": "item", "slug": "joker_diamond", "qty": 2}},
    {"tier": 7, "free": {"type": "item", "slug": "chest_speedup_2h", "qty": 1}, "premium": {"type": "item", "slug": "chest_key", "qty": 1}},
    {"tier": 8, "free": {"type": "item", "slug": "mastery_book_bronze", "qty": 1}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 9, "free": {"type": "chest", "chest_type": "silver"}, "premium": {"type": "item", "slug": "energy_drink", "qty": 2}},
    {"tier": 10, "free": {"type": "coins", "amount": 110}, "premium": {"type": "paid_gems", "amount": 25}},
    {"tier": 11, "free": {"type": "item", "slug": "joker_gold", "qty": 2}, "premium": {"type": "item", "slug": "mastery_book_gold", "qty": 1}},
    {"tier": 12, "free": {"type": "chest", "chest_type": "gold"}, "premium": {"type": "chest", "chest_type": "gold"}},
    {"tier": 13, "free": {"type": "coins", "amount": 110}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 14, "free": {"type": "item", "slug": "chest_key", "qty": 1}, "premium": {"type": "item", "slug": "chest_speedup_2h", "qty": 2}},
    {"tier": 15, "free": {"type": "paid_gems", "amount": 10}, "premium": {"type": "chest", "chest_type": "legend"}},
    {"tier": 16, "free": {"type": "coins", "amount": 120}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 17, "free": {"type": "chest", "chest_type": "silver"}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 18, "free": {"type": "item", "slug": "energy_drink", "qty": 1}, "premium": {"type": "item", "slug": "joker_diamond", "qty": 2}},
    {"tier": 19, "free": {"type": "coins", "amount": 120}, "premium": {"type": "item", "slug": "energy_drink", "qty": 2}},
    {"tier": 20, "free": {"type": "item", "slug": "mastery_book_silver", "qty": 1}, "premium": {"type": "paid_gems", "amount": 25}},
    {"tier": 21, "free": {"type": "chest", "chest_type": "silver"}, "premium": {"type": "chest", "chest_type": "gold"}},
    {"tier": 22, "free": {"type": "item", "slug": "joker_gold", "qty": 2}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 23, "free": {"type": "coins", "amount": 130}, "premium": {"type": "item", "slug": "chest_speedup_2h", "qty": 2}},
    {"tier": 24, "free": {"type": "chest", "chest_type": "gold"}, "premium": {"type": "item", "slug": "mastery_book_gold", "qty": 1}},
    {"tier": 25, "free": {"type": "item", "slug": "badge_s1_bronze", "qty": 1}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 26, "free": {"type": "coins", "amount": 130}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 27, "free": {"type": "item", "slug": "chest_speedup_2h", "qty": 1}, "premium": {"type": "chest", "chest_type": "gold"}},
    {"tier": 28, "free": {"type": "item", "slug": "joker_gold", "qty": 2}, "premium": {"type": "item", "slug": "chest_key", "qty": 1}},
    {"tier": 29, "free": {"type": "coins", "amount": 140}, "premium": {"type": "item", "slug": "energy_drink", "qty": 2}},
    {"tier": 30, "free": {"type": "paid_gems", "amount": 10}, "premium": {"type": "paid_gems", "amount": 25}},
    {"tier": 31, "free": {"type": "chest", "chest_type": "silver"}, "premium": {"type": "coins", "amount": 195}},
    {"tier": 32, "free": {"type": "coins", "amount": 140}, "premium": {"type": "item", "slug": "chest_speedup_2h", "qty": 2}},
    {"tier": 33, "free": {"type": "item", "slug": "mastery_book_silver", "qty": 1}, "premium": {"type": "chest", "chest_type": "gold"}},
    {"tier": 34, "free": {"type": "item", "slug": "chest_key", "qty": 1}, "premium": {"type": "coins", "amount": 210}},
    {"tier": 35, "free": {"type": "coins", "amount": 150}, "premium": {"type": "chest", "chest_type": "legend"}},
    {"tier": 36, "free": {"type": "chest", "chest_type": "gold"}, "premium": {"type": "item", "slug": "joker_diamond", "qty": 3}},
    {"tier": 37, "free": {"type": "item", "slug": "energy_drink", "qty": 1}, "premium": {"type": "coins", "amount": 210}},
    {"tier": 38, "free": {"type": "item", "slug": "joker_gold", "qty": 3}, "premium": {"type": "item", "slug": "mastery_book_diamond", "qty": 1}},
    {"tier": 39, "free": {"type": "coins", "amount": 150}, "premium": {"type": "chest", "chest_type": "gold"}},
    {"tier": 40, "free": {"type": "item", "slug": "chest_speedup_2h", "qty": 1}, "premium": {"type": "paid_gems", "amount": 25}},
    {"tier": 41, "free": {"type": "coins", "amount": 150}, "premium": {"type": "coins", "amount": 210}},
    {"tier": 42, "free": {"type": "chest", "chest_type": "silver"}, "premium": {"type": "coins", "amount": 210}},
    {"tier": 43, "free": {"type": "coins", "amount": 150}, "premium": {"type": "item", "slug": "chest_key", "qty": 1}},
    {"tier": 44, "free": {"type": "chest", "chest_type": "gold"}, "premium": {"type": "coins", "amount": 220}},
    {"tier": 45, "free": {"type": "paid_gems", "amount": 10}, "premium": {"type": "chest", "chest_type": "legend"}},
    {"tier": 46, "free": {"type": "coins", "amount": 150}, "premium": {"type": "coins", "amount": 220}},
    {"tier": 47, "free": {"type": "coins", "amount": 150}, "premium": {"type": "coins", "amount": 230}},
    {"tier": 48, "free": {"type": "coins", "amount": 150}, "premium": {"type": "coins", "amount": 240}},
    {"tier": 49, "free": {"type": "coins", "amount": 200}, "premium": {"type": "paid_gems", "amount": 50}},
    {"tier": 50, "free": {"type": "chest", "chest_type": "legend"}, "premium": {"type": "item", "slug": "frame_pass_gold", "qty": 1}}
  ]$json$::jsonb),
       '086: cesitli odul (ucretsiz + premium); premium guc verebilir'
from economy_config_versions v2
where v2.kind = 'season_rules' and v2.version = 2
on conflict (kind, version) do nothing;

-- ---------------------------------------------------------------------
-- 2) SATIS KAPISI: premium yol tanimliysa satilir (063 kurali kalkti)
-- ---------------------------------------------------------------------
create or replace function _season_premium_power_free(p_season uuid)
returns boolean
language sql stable as $$
  -- 086: ad geriye donuk uyum icin korundu; artik yalniz premium yolun varligini sorar
  select exists (select 1 from season_tiers where season_id = p_season and track = 'premium');
$$;

-- ---------------------------------------------------------------------
-- 3) IADE / IADE GERI ALMA (083 + altin, sandik, esya dallari)
-- ---------------------------------------------------------------------
-- Talebe iade notu yaz (geri almada ne kadar verilecegi)
create or replace function _season_refund_note(c season_claims, p_note jsonb)
returns void
language sql as $$
  update season_claims set result = coalesce(result, '{}'::jsonb) || p_note
  where user_id = c.user_id and season_id = c.season_id and tier = c.tier and track = c.track;
$$;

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
  v_q int;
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
          -- 086: elde kalan kadar alinir (harcanan geri alinamaz); geri almada
          -- yalniz alinan kadar verilsin diye talebe yazilir
          v_q := least(coalesce((c.reward ->> 'qty')::int, 1), _item_qty(t.user_id, c.reward ->> 'slug'));
          if v_q > 0 then
            perform _item_take(t.user_id, c.reward ->> 'slug', v_q);
          end if;
          delete from user_equipped where user_id = t.user_id and item_slug = c.reward ->> 'slug'
            and _item_qty(t.user_id, c.reward ->> 'slug') = 0;
          perform _season_refund_note(c, jsonb_build_object('refund_items', v_q));
          if v_q < coalesce((c.reward ->> 'qty')::int, 1) then
            perform _purchase_event(t.id, p_platform, p_store_tx, 'refund_item_missing', false, c.reward ->> 'slug');
          end if;
        elsif c.reward ->> 'type' = 'coins' then
          -- 086: altin; harcanmissa kalan kadar (altinda borc yok)
          v_q := least((c.reward ->> 'amount')::int, (select coins from users where id = t.user_id));
          if v_q > 0 then
            perform _ledger_add(t.user_id, 'purchase_refund', -v_q,
                                jsonb_build_object('tier', c.tier, 'track', 'premium'),
                                'purchase', t.id::text, 'refund:' || t.id || ':tier:' || c.tier || v_k);
          end if;
          perform _season_refund_note(c, jsonb_build_object('refund_coins', v_q));
          if v_q < (c.reward ->> 'amount')::int then
            perform _purchase_event(t.id, p_platform, p_store_tx, 'refund_season_coins_spent', false,
                                    'tier ' || c.tier);
          end if;
        elsif c.reward ->> 'type' = 'chest' then
          -- 086: acilmamis sandik silinir; acilmissa geri alinamaz
          delete from user_chests
          where id = nullif(c.result ->> 'chest_id', '')::uuid and user_id = t.user_id
            and status in ('sealed', 'unlocking', 'ready');
          if found then
            perform _season_refund_note(c, jsonb_build_object('refund_chest', true));
          else
            perform _season_refund_note(c, jsonb_build_object('refund_chest', false));
            perform _purchase_event(t.id, p_platform, p_store_tx, 'refund_chest_opened', false, 'tier ' || c.tier);
          end if;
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
  v_c uuid;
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
        -- 086: iadede alinan kadar (086 oncesi iadelerde tamami)
        v_n := coalesce((c.result ->> 'refund_items')::int, coalesce((c.reward ->> 'qty')::int, 1));
        if v_n > 0 then
          perform grant_item(t.user_id, c.reward ->> 'slug', v_n, 'purchase',
                             t.id::text, 'reinstate_tier:' || t.id || ':' || c.tier || ':' || v_r);
        end if;
      elsif c.reward ->> 'type' = 'coins' then
        v_n := coalesce((c.result ->> 'refund_coins')::int, 0);
        if v_n > 0 then
          perform _ledger_add(t.user_id, 'purchase_reinstate', v_n,
                              jsonb_build_object('tier', c.tier, 'track', 'premium'),
                              'purchase', t.id::text, 'reinstate:' || t.id || ':tier:' || c.tier || ':' || v_r);
        end if;
      elsif c.reward ->> 'type' = 'chest' and (c.result ->> 'refund_chest')::boolean then
        -- Silinen sandik yeniden verilir (ayni kaynak: eski satir silindi)
        v_c := _grant_chest(t.user_id, c.reward ->> 'chest_type', 'season_tier',
                            replace(c.season_id || ':' || c.tier || ':premium', ':', '_'));
        update season_claims set result = result || jsonb_build_object('chest_id', v_c)
        where user_id = c.user_id and season_id = c.season_id and tier = c.tier and track = c.track;
      end if;
      -- Sonraki iade yeni not yazsin
      update season_claims set result = result - 'refund_items' - 'refund_coins' - 'refund_chest'
      where user_id = c.user_id and season_id = c.season_id and tier = c.tier and track = c.track;
    end loop;
  end if;
  update purchase_transactions set status = 'granted', refunded_at = null, refunded_gems = 0,
         reinstated_count = v_r, failure_reason = null where id = t.id;
  perform _purchase_event(t.id, p_platform, p_store_tx, 'purchase_reinstated', true, p_reason);
  return jsonb_build_object('purchase_id', t.id, 'status', 'granted',
                            'paid_gems', (select paid_gems from users where id = t.user_id));
end;
$$;

-- ---------------------------------------------------------------------
-- 4) URUN ACIKLAMASI (yalniz eski varsayilan metin degisir)
-- ---------------------------------------------------------------------
update product_catalog
set description = 'Bu sezonun premium ödülleri: sandıklar, jokerler, altın, elmas ve kozmetikler.'
where id = 'season_pass_premium'
  and description = 'Bu sezonun premium yolu: ücretli elmas ve pas kozmetikleri. Maç gücü vermez.';
