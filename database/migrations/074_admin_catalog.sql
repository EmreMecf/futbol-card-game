-- =====================================================================
-- 074 - YONETIM: KOZMETIK KATALOGU VE SEZON ODULU ATAMA
-- =====================================================================
-- * app_assets: UYGULAMADA PAKETLI gorseller ve onlari tasiyan en dusuk
--   uygulama surumu. Yonetici yalniz buradaki kimlikten urun olusturur,
--   yalniz buradaki urun satisa acilir, eski surum istemciye satilmaz.
--   Satir yalniz yeni gorsel iceren surumun migration'iyla eklenir.
-- * Urun adi, aciklamasi, nadirligi ve sirasi duzenlenir. Fiyat ve
--   kampanya teklifte (mevcut admin_update_cosmetic_offer); yeni teklif
--   TASLAK acilir.
-- * Sezon odulu atama YALNIZ henuz baslamamis sezonlarin PREMIUM yolu
--   icindir. Baslamis sezonun odul tablosu degismez; ucretsiz yol
--   ekonomisi degismez.
-- KULLANICI VERISI: degismez; mevcut sahiplikler korunur.
-- =====================================================================

create table if not exists app_assets (
  slug             text primary key check (slug ~ '^[a-z0-9_]{3,60}$'),
  cosmetic_slot    text not null,
  category         text not null check (category ~ '^[a-z_]+$'),
  min_app_version  text not null default '1.0.0' check (min_app_version ~ '^[0-9]+(\.[0-9]+){0,3}$'),
  created_at       timestamptz not null default now()
);
comment on table app_assets is '074: uygulamada paketli kozmetik gorselleri. Satilabilen ve olusturulabilen kimlikler.';

-- Bugun katalogda olan her kozmetik uygulamada cizilir (istemci testi denetler)
insert into app_assets (slug, cosmetic_slot, category)
select slug, cosmetic_slot, category from item_definitions where kind = 'cosmetic'
on conflict (slug) do nothing;

-- Satisa acilacak teklifin gorseli uygulamada olmali
-- (ad sirasi: 062 "yalniz kozmetik" denetiminden SONRA calisir)
create or replace function _cosmetic_offer_asset_check() returns trigger
language plpgsql as $$
begin
  if new.status = 'active' and not exists (select 1 from app_assets where slug = new.item_slug) then
    raise exception 'asset_missing: Uygulamada gorseli olmayan urun satisa acilamaz.';
  end if;
  return new;
end;
$$;
drop trigger if exists trg_cosmetic_offer_zz_asset on cosmetic_offers;
create trigger trg_cosmetic_offer_zz_asset before insert or update of status, item_slug on cosmetic_offers
  for each row execute function _cosmetic_offer_asset_check();

-- 062'ye ek: gorseli tasimayan eski surume satilmaz
create or replace function _cosmetic_offer_problem(p_user_id uuid, o cosmetic_offers, p_platform text, p_app_version text)
returns text
language sql stable as $$
  select coalesce(
    case when o.id is null then 'offer_not_found' end,
    case when o.status <> 'active' then 'offer_not_active' end,
    case when (o.starts_at is not null and o.starts_at > now()) or (o.ends_at is not null and o.ends_at <= now())
         then 'offer_not_available' end,
    monetization_gate(p_user_id, 'cosmetic_shop_enabled', p_platform, p_app_version),
    case when exists (select 1 from app_assets a where a.slug = o.item_slug
                      and not _version_ge(p_app_version, a.min_app_version)) then 'app_version_too_old' end,
    case when _item_qty(p_user_id, o.item_slug) > 0 then 'already_owned' end);
$$;

-- ---------------------------------------------------------------------
-- SEZON ODULU ATAMA
-- ---------------------------------------------------------------------
create table if not exists season_reward_overrides (
  season_number int  not null check (season_number between 1 and 1000),
  tier          int  not null check (tier between 1 and 100),
  item_slug     text not null references item_definitions(slug),
  created_at    timestamptz not null default now(),
  primary key (season_number, tier)
);
create index if not exists idx_season_reward_overrides_item on season_reward_overrides (item_slug);
comment on table season_reward_overrides is
  '074: baslamamis sezonlarin premium yolunda belirli kademeye atanan kozmetik. Sezon acilirken uygulanir.';

create or replace function _season_reward_override() returns trigger
language plpgsql as $$
declare
  d item_definitions%rowtype;
begin
  if new.track <> 'premium' then return new; end if;
  select i.* into d
  from season_reward_overrides o
  join seasons s on s.number = o.season_number and s.id = new.season_id
  join item_definitions i on i.slug = o.item_slug and i.is_active
  where o.tier = new.tier;
  if found then
    new.reward := jsonb_build_object('type', 'item', 'slug', d.slug, 'qty', 1, 'name', d.name, 'category', d.category);
  end if;
  return new;
end;
$$;
-- Ad sirasi: 067'nin cerceve dondurmesinden SONRA calisir
drop trigger if exists trg_season_tier_zz_override on season_tiers;
create trigger trg_season_tier_zz_override before insert on season_tiers
  for each row execute function _season_reward_override();

-- ---------------------------------------------------------------------
-- YONETIM
-- ---------------------------------------------------------------------
create or replace function admin_cosmetic_catalog(p_actor uuid)
returns jsonb
language plpgsql stable as $$
begin
  perform _admin_require(p_actor, 'viewer');
  return jsonb_build_object(
    'items', coalesce((select jsonb_agg(jsonb_build_object(
        'slug', d.slug, 'name', d.name, 'description', d.description, 'slot', d.cosmetic_slot,
        'rarity', d.params ->> 'rarity', 'sort_order', d.sort_order, 'is_active', d.is_active,
        'min_app_version', a.min_app_version, 'has_asset', a.slug is not null,
        'owners', (select count(*)::int from user_items u where u.item_slug = d.slug and u.quantity > 0),
        'offers', (select count(*)::int from cosmetic_offers o where o.item_slug = d.slug))
      order by d.sort_order, d.slug)
      from item_definitions d left join app_assets a on a.slug = d.slug where d.kind = 'cosmetic'), '[]'::jsonb),
    'unused_assets', coalesce((select jsonb_agg(jsonb_build_object('slug', a.slug, 'slot', a.cosmetic_slot,
        'category', a.category, 'min_app_version', a.min_app_version) order by a.slug)
      from app_assets a where not exists (select 1 from item_definitions d where d.slug = a.slug)), '[]'::jsonb),
    'season_rewards', coalesce((select jsonb_agg(jsonb_build_object(
        'season_number', o.season_number, 'tier', o.tier, 'slug', o.item_slug,
        'applied', exists (select 1 from seasons s where s.number = o.season_number))
      order by o.season_number, o.tier) from season_reward_overrides o), '[]'::jsonb),
    'last_season', (select max(number) from seasons));
end;
$$;

create or replace function _admin_text(p text, p_min int, p_max int, p_alan text) returns text
language plpgsql immutable as $$
begin
  if p is null or char_length(btrim(p)) not between p_min and p_max or p ~ '[[:cntrl:]<>]' then
    raise exception 'invalid_item: % % ile % karakter arasi duz metin olmali.', p_alan, p_min, p_max;
  end if;
  return btrim(p);
end;
$$;

create or replace function admin_create_cosmetic(p_actor uuid, p_slug text, p_name text, p_description text,
                                                 p_rarity text, p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'operator');
  a app_assets%rowtype;
begin
  select * into a from app_assets where slug = p_slug;
  if not found then raise exception 'asset_missing: Bu kimlikte paketli gorsel yok.'; end if;
  if exists (select 1 from item_definitions where slug = p_slug) then
    raise exception 'item_exists: Bu urun zaten var.';
  end if;
  if p_rarity is null or p_rarity not in ('common', 'rare', 'epic', 'legendary') then
    raise exception 'invalid_item: Nadirlik common, rare, epic ya da legendary olmali.';
  end if;
  perform _admin_audit(v_etiket, 'cosmetic_create', jsonb_build_object('slug', p_slug, 'name', p_name,
    'rarity', p_rarity), p_reason);
  -- Telafi 0: elmas -> altin yolu acilmaz
  insert into item_definitions (slug, kind, category, name, description, cosmetic_slot, overflow_coins, params,
                                sort_order)
  values (a.slug, 'cosmetic', a.category, _admin_text(p_name, 2, 60, 'Ad'),
          _admin_text(p_description, 2, 200, 'Aciklama'), a.cosmetic_slot, 0,
          jsonb_build_object('shop', true, 'rarity', p_rarity), 500);
  return jsonb_build_object('slug', a.slug);
end;
$$;

create or replace function admin_update_cosmetic(p_actor uuid, p_slug text, p_patch jsonb, p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'operator');
  d item_definitions%rowtype;
  k text;
begin
  select * into d from item_definitions where slug = p_slug and kind = 'cosmetic' for update;
  if not found then raise exception 'item_not_found: Urun bulunamadi.'; end if;
  if p_patch is null or jsonb_typeof(p_patch) <> 'object' or p_patch = '{}'::jsonb then
    raise exception 'invalid_item: Yama bos olmayan bir nesne olmali.';
  end if;
  for k in select jsonb_object_keys(p_patch) loop
    if k not in ('name', 'description', 'rarity', 'sort_order') then
      raise exception 'invalid_item: Bilinmeyen alan %.', k;
    end if;
  end loop;
  if p_patch ? 'rarity' and coalesce(p_patch ->> 'rarity', '') not in ('common', 'rare', 'epic', 'legendary') then
    raise exception 'invalid_item: Nadirlik common, rare, epic ya da legendary olmali.';
  end if;
  if p_patch ? 'sort_order' and coalesce(p_patch ->> 'sort_order', '') !~ '^[0-9]{1,5}$' then
    raise exception 'invalid_item: Sira 0-99999 arasi tam sayi olmali.';
  end if;
  perform _admin_audit(v_etiket, 'cosmetic_update', jsonb_build_object('slug', p_slug, 'patch', p_patch,
    'from', jsonb_build_object('name', d.name, 'description', d.description, 'rarity', d.params ->> 'rarity',
                               'sort_order', d.sort_order)), p_reason);
  update item_definitions set
    name        = case when p_patch ? 'name' then _admin_text(p_patch ->> 'name', 2, 60, 'Ad') else name end,
    description = case when p_patch ? 'description'
                       then _admin_text(p_patch ->> 'description', 2, 200, 'Aciklama') else description end,
    params      = case when p_patch ? 'rarity' then jsonb_set(params, '{rarity}', p_patch -> 'rarity') else params end,
    sort_order  = coalesce((p_patch ->> 'sort_order')::int, sort_order)
  where slug = p_slug;
  return jsonb_build_object('slug', p_slug);
end;
$$;

-- Yeni teklif her zaman TASLAK; yayina alma mevcut teklif guncellemesiyle
create or replace function admin_create_cosmetic_offer(p_actor uuid, p_offer text, p_slug text, p_price int,
                                                       p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'operator');
begin
  if p_offer is null or p_offer !~ '^offer_[a-z0-9_]{3,50}$' then
    raise exception 'invalid_offer: Teklif kimligi offer_ ile baslamali (a-z, 0-9, _).';
  end if;
  if p_price is null or p_price not between 1 and 5000 then
    raise exception 'invalid_offer: Elmas fiyati 1-5000 arasi olmali.';
  end if;
  if not exists (select 1 from item_definitions d join app_assets a on a.slug = d.slug
                 where d.slug = p_slug and d.kind = 'cosmetic' and d.overflow_coins = 0) then
    raise exception 'asset_missing: Satilabilir ve gorseli olan bir kozmetik secin.';
  end if;
  if exists (select 1 from cosmetic_offers where id = p_offer) then
    raise exception 'offer_exists: Bu teklif kimligi kullaniliyor.';
  end if;
  perform _admin_audit(v_etiket, 'cosmetic_offer_create',
    jsonb_build_object('offer', p_offer, 'slug', p_slug, 'price_gems', p_price), p_reason);
  insert into cosmetic_offers (id, item_slug, price_gems, status) values (p_offer, p_slug, p_price, 'draft');
  return jsonb_build_object('offer', p_offer, 'status', 'draft');
end;
$$;

-- p_slug null: atamayi kaldir
create or replace function admin_set_season_reward(p_actor uuid, p_season int, p_tier int, p_slug text,
                                                   p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'operator');
begin
  -- Sezon acilisiyla ayni kilit: atama sirasinda sezon baslayamaz
  perform pg_advisory_xact_lock(hashtext('seasons:create'));
  if p_season is null or p_season <= coalesce((select max(number) from seasons), 0) then
    raise exception 'season_frozen: Baslamis sezonun odul tablosu degistirilemez.';
  end if;
  if p_tier is null or p_tier not between 1 and 100 then
    raise exception 'invalid_item: Kademe 1-100 arasi olmali.';
  end if;
  perform _admin_audit(v_etiket, 'season_reward',
    jsonb_build_object('season', p_season, 'tier', p_tier, 'slug', p_slug), p_reason);
  if p_slug is null or p_slug = '' then
    delete from season_reward_overrides where season_number = p_season and tier = p_tier;
  else
    if not exists (select 1 from item_definitions d join app_assets a on a.slug = d.slug
                   where d.slug = p_slug and d.kind = 'cosmetic' and d.is_active and d.overflow_coins = 0
                     and not coalesce((d.params ->> 'free')::boolean, false)) then
      raise exception 'invalid_season_cosmetic: Gorseli olan, ucretsiz olmayan, telafisi 0 bir kozmetik secin.';
    end if;
    insert into season_reward_overrides (season_number, tier, item_slug) values (p_season, p_tier, p_slug)
    on conflict (season_number, tier) do update set item_slug = excluded.item_slug;
  end if;
  return jsonb_build_object('season', p_season, 'tier', p_tier, 'slug', p_slug);
end;
$$;
