-- =====================================================================
-- 103 — HAREKETLİ KART GÖRÜNÜMLERİ (V2, özellik 07)
-- =====================================================================
-- Var olan "kart görünümü" yuvasına (card_skin, 034) üç hareketli tema.
--   * Kuzey Işıkları ÜCRETSİZDİR: her oyuncu kuşanabilir. İlk kuşanmada
--     sunucu envantere yazar (078'deki ücretsiz avatar yolu).
--   * Kor Alevi ve Kuyruklu Yıldız yalnız sahip olunca kuşanılır. Mağaza
--     teklifleri TASLAKTIR; fiyat öneridir, yönetici onaylamadan satılmaz.
--     Yeni para birimi ve reklam yolu yoktur.
--   * Yalnız görüntüdür: güç, mevki, süre ve maç kuralı değişmez.
--
-- Anahtar: animated_cards_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Kapalıyken temalar katalogda, giyilenlerde ve mağazada görünmez,
-- kuşanılamaz. Sahiplik ve seçim SİLİNMEZ; anahtar açılınca geri gelir.
-- Ölçüm: feature_counters (097), oyuncu bilgisi içermez.
-- Tekrar çalıştırılabilir.
-- =====================================================================

insert into item_definitions (slug, kind, category, name, description, cosmetic_slot, overflow_coins, params, sort_order) values
  ('card_skin_aurora', 'cosmetic', 'card_skin', 'Kart görünümü: Kuzey Işıkları',
   'Kartının arkasında yavaşça dalgalanan ışıklar.', 'card_skin', 0,
   '{"free": true, "animated": true, "flag": "animated_cards_v1"}', 140),
  ('card_skin_ember', 'cosmetic', 'card_skin', 'Kart görünümü: Kor Alevi',
   'Kartının arkasında yükselen kor taneleri.', 'card_skin', 0,
   '{"shop": true, "animated": true, "flag": "animated_cards_v1"}', 141),
  ('card_skin_comet', 'cosmetic', 'card_skin', 'Kart görünümü: Kuyruklu Yıldız',
   'Kartının arkasından süzülen yıldızlar.', 'card_skin', 0,
   '{"shop": true, "animated": true, "flag": "animated_cards_v1"}', 142)
on conflict (slug) do nothing;

-- 1.0.1 bu temaları çizemez: teklif açılsa da eski sürüm satın alamaz
insert into app_assets (slug, cosmetic_slot, category, min_app_version)
select slug, cosmetic_slot, category, '1.0.2' from item_definitions
where slug in ('card_skin_aurora', 'card_skin_ember', 'card_skin_comet')
on conflict (slug) do nothing;

insert into cosmetic_offers (id, item_slug, price_gems, status, sort_order) values
  ('offer_card_skin_ember', 'card_skin_ember', 150, 'draft', 90),
  ('offer_card_skin_comet', 'card_skin_comet', 150, 'draft', 91)
on conflict (id) do nothing;

-- Eşyanın bağlı olduğu özellik anahtarı açık mı (anahtarı yoksa hep açık)
create or replace function item_open(p_params jsonb) returns boolean
language sql stable as $$
  select p_params ->> 'flag' is null or economy_flag(p_params ->> 'flag')
$$;

-- 034 gövdesi + item_open süzgeci (katalog ve giyilenler)
create or replace function item_inventory(p_user_id uuid)
returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'catalog', coalesce((select jsonb_agg(jsonb_build_object(
        'slug', d.slug, 'kind', d.kind, 'category', d.category, 'name', d.name, 'description', d.description,
        'max_stack', d.max_stack, 'duration_seconds', d.duration_seconds, 'cosmetic_slot', d.cosmetic_slot,
        'overflow_coins', d.overflow_coins, 'params', d.params, 'sort_order', d.sort_order)
      order by d.sort_order) from item_definitions d where d.is_active and item_open(d.params)), '[]'::jsonb),
    'items', coalesce((select jsonb_agg(jsonb_build_object(
        'slug', x.item_slug, 'quantity', x.q, 'expires_at', x.e) order by x.item_slug, x.e)
      from (select item_slug, sum(quantity)::int q, expires_at e from user_items
            where user_id = p_user_id and quantity > 0 and (expires_at is null or expires_at > now())
            group by item_slug, expires_at) x), '[]'::jsonb),
    'equipped', coalesce((select jsonb_object_agg(e.slot, e.item_slug)
      from user_equipped e join item_definitions d on d.slug = e.item_slug
      where e.user_id = p_user_id and item_open(d.params)), '{}'::jsonb),
    'energy_drinks_today', (select count(*)::int from economy_ledger
      where user_id = p_user_id and entry_type = 'item_use' and items ->> 'slug' = 'energy_drink'
        and created_at >= date_trunc('day', now())),
    'enabled', economy_flag('economy_v2_enabled'),
    'server_time', now())
$$;

-- 078 gövdesi + kapalı özellik reddi + ücretsiz kart teması + sayaç
create or replace function equip_cosmetic(p_user_id uuid, p_slug text)
returns jsonb language plpgsql as $$
declare
  d item_definitions%rowtype;
begin
  select * into d from item_definitions where slug = p_slug and is_active;
  if not found or d.kind <> 'cosmetic' or d.cosmetic_slot = 'emote' or not item_open(d.params) then
    raise exception 'item_not_applicable: Bu item giyilemez.';
  end if;
  if d.cosmetic_slot in ('avatar', 'card_skin') and d.params ->> 'free' = 'true' and _item_qty(p_user_id, p_slug) < 1 then
    perform grant_item(p_user_id, p_slug, 1, d.cosmetic_slot || '_free', p_slug,
                       d.cosmetic_slot || '_free:' || p_user_id || ':' || p_slug);
  end if;
  if _item_qty(p_user_id, p_slug) < 1 then
    raise exception 'not_enough_items: Bu kozmetige sahip degilsin.';
  end if;
  insert into user_equipped (user_id, slot, item_slug) values (p_user_id, d.cosmetic_slot, p_slug)
  on conflict (user_id, slot) do update set item_slug = excluded.item_slug, equipped_at = now();
  if d.params ->> 'flag' = 'animated_cards_v1' then
    perform feature_count('animated_cards', 'equipped_' || replace(p_slug, 'card_skin_', ''));
  end if;
  return jsonb_build_object('slot', d.cosmetic_slot, 'item_slug', p_slug);
end;
$$;

-- 065 gövdesi + item_open süzgeci
create or replace function cosmetic_shop(p_user_id uuid, p_platform text, p_app_version text)
returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'enabled', monetization_gate(p_user_id, 'cosmetic_shop_enabled', p_platform, p_app_version) is null,
    'gems', u.gems,
    'paid_gems', u.paid_gems,
    'style_points', u.style_points,
    'offers', coalesce((
      select jsonb_agg(jsonb_build_object(
          'id', o.id, 'item_slug', o.item_slug, 'name', d.name, 'description', d.description,
          'slot', d.cosmetic_slot, 'category', d.category, 'price_gems', o.price_gems,
          'price_style', o.price_style,
          'featured', o.featured, 'ends_at', o.ends_at,
          'owned', _item_qty(p_user_id, o.item_slug) > 0,
          'equipped', exists (select 1 from user_equipped e where e.user_id = p_user_id and e.item_slug = o.item_slug))
        order by o.featured desc, o.sort_order, o.id)
      from cosmetic_offers o join item_definitions d on d.slug = o.item_slug
      where o.status = 'active' and d.is_active and item_open(d.params)
        and (o.starts_at is null or o.starts_at <= now()) and (o.ends_at is null or o.ends_at > now())),
      '[]'::jsonb))
  from users u where u.id = p_user_id;
$$;

-- 074 gövdesi + kapalı özellik satılmaz (elmas da stil puanı da bu denetimden geçer)
create or replace function _cosmetic_offer_problem(p_user_id uuid, o cosmetic_offers, p_platform text, p_app_version text)
returns text
language sql stable as $$
  select coalesce(
    case when o.id is null then 'offer_not_found' end,
    case when o.status <> 'active' then 'offer_not_active' end,
    case when (o.starts_at is not null and o.starts_at > now()) or (o.ends_at is not null and o.ends_at <= now())
              or not (select item_open(d.params) from item_definitions d where d.slug = o.item_slug)
         then 'offer_not_available' end,
    monetization_gate(p_user_id, 'cosmetic_shop_enabled', p_platform, p_app_version),
    case when exists (select 1 from app_assets a where a.slug = o.item_slug
                      and not _version_ge(p_app_version, a.min_app_version)) then 'app_version_too_old' end,
    case when _item_qty(p_user_id, o.item_slug) > 0 then 'already_owned' end);
$$;
