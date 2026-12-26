-- =====================================================================
-- 125: GÜNÜN TEKLİFİ — TEKLİF KİMLİĞİ VE SİPARİŞ SONUCU
-- =====================================================================
-- 1) GECE YARISI. Alış, isteğin geldiği günün teklifini uyguluyordu: oyuncu
--    23.59'da gördüğü paketi onaylayıp 00.01'de başka paketi başka fiyata
--    alabiliyordu. Artık teklifin sunucuda üretilen bir kimliği vardır
--    (gün:paket:fiyat). İstemci onayladığı kimliği gönderir; o an geçerli
--    teklif değilse 'offer_changed' döner, altın ve kart hareketi olmaz.
-- 2) KAYBOLAN CEVAP. İstek anahtarı ve sonuç, altın düşümüyle AYNI işlemde
--    daily_shop_purchases satırına yazılır. daily_offer_order yalnız sorar.
-- Kimlik ya da anahtar göndermeyen eski uygulama aynen çalışır.
-- Fiyat, indirim, paket seçimi ve günde bir hakkı değişmez.
-- =====================================================================

alter table daily_shop_purchases add column if not exists request_key text;
alter table daily_shop_purchases add column if not exists result jsonb;
comment on column daily_shop_purchases.request_key is '125: alışı yapan isteğin Idempotency-Key değeri (eski kayıtlarda boş)';
comment on column daily_shop_purchases.result is '125: alış cevabı; cevabı kaybolan istemciye yeniden verilir';

-- 044 gövdesi; tek fark offer_id
create or replace function daily_shop_offer(p_day date default null) returns jsonb
language sql stable as $$
  with k as (select _daily_rules() r),
       liste as (select array(select jsonb_array_elements_text((select r from k) -> 'shop_packs')) a),
       secim as (select (select a from liste)[1 + abs(hashtext('daily_shop:' || coalesce(p_day, game_day())::text))
                                               % cardinality((select a from liste))] as slug),
       teklif as (
         select coalesce(p_day, game_day()) as gun, p.slug, p.name, p.card_count, p.price_coins,
                ((select r from k) ->> 'shop_discount_pct')::int as indirim,
                p.price_coins * (100 - ((select r from k) ->> 'shop_discount_pct')::int) / 100 as fiyat
         from pack_types p, secim
         where p.slug = secim.slug and p.is_active)
  select jsonb_build_object(
    'day', gun, 'pack_slug', slug, 'name', name, 'card_count', card_count,
    'price', price_coins, 'discount_pct', indirim, 'discounted_price', fiyat,
    'offer_id', gun || ':' || slug || ':' || fiyat)
  from teklif
$$;

-- Saklı alış cevabı; bakiye o anki değil GÜNCEL altındır (112 ile aynı kural)
create or replace function _daily_offer_replay(p_user_id uuid, p_key text) returns jsonb
language sql stable as $$
  select jsonb_set(d.result, '{pack,coins_left}', to_jsonb(u.coins))
  from daily_shop_purchases d join users u on u.id = d.user_id
  where d.user_id = p_user_id and d.request_key = p_key and d.result is not null
$$;

drop function if exists buy_daily_offer(uuid);
create or replace function buy_daily_offer(p_user_id uuid, p_offer_id text default null, p_key text default null) returns jsonb
language plpgsql as $$
declare
  o       jsonb;
  v_gun   date := game_day();
  v_sonuc jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('daily_shop:' || p_user_id::text));
  v_sonuc := _daily_offer_replay(p_user_id, p_key);
  if v_sonuc is not null then return v_sonuc; end if;

  if not economy_flag('daily_shop') then
    raise exception 'shop_disabled: Gunun teklifi kapali.';
  end if;
  if exists (select 1 from daily_shop_purchases where user_id = p_user_id and day = v_gun) then
    raise exception 'offer_used: Gunun teklifini bugun zaten aldin.';
  end if;
  o := daily_shop_offer(v_gun);
  if o is null then
    raise exception 'offer_missing: Bugun teklif yok.';
  end if;
  if p_offer_id is not null and p_offer_id <> o ->> 'offer_id' then
    raise exception 'offer_changed: Günün teklifi yenilendi. Altının harcanmadı; yeni paketi ve fiyatı görüp tekrar onayla.';
  end if;
  -- once ode (yetmezse _ledger_add reddeder), sonra paketi ucretsiz ac
  perform _ledger_add(p_user_id, 'daily_shop', -(o ->> 'discounted_price')::int, o,
                      'daily_shop', v_gun::text, 'daily_shop:' || v_gun || ':' || p_user_id);
  v_sonuc := jsonb_build_object('offer', o, 'pack', open_pack(p_user_id, o ->> 'pack_slug', true)::jsonb);
  insert into daily_shop_purchases (user_id, day, pack_slug, price_paid, request_key, result)
  values (p_user_id, v_gun, o ->> 'pack_slug', (o ->> 'discounted_price')::int, p_key, v_sonuc);
  return v_sonuc;
end;
$$;

-- Cevabı kaybolan alış yapıldı mı? Hiçbir şey satın almaz; null = yapılmadı.
-- Aynı kilit: işlenmekte olan alış bitmeden "yapılmadı" denmez.
create or replace function daily_offer_order(p_user_id uuid, p_key text) returns jsonb
language plpgsql as $$
begin
  perform pg_advisory_xact_lock(hashtext('daily_shop:' || p_user_id::text));
  return _daily_offer_replay(p_user_id, p_key);
end;
$$;
