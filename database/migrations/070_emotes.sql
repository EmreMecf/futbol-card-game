-- =====================================================================
-- 070 - ANIMASYONLU EMOJILER
-- =====================================================================
-- * Emoji = kozmetik item (category 'emote', slot 'emote'). Satis ve
--   sahiplik mevcut sistemle: cosmetic_offers + buy_cosmetic + grant_item.
--   Yeni satin alma altyapisi YOK.
-- * params.free = true olanlar herkesin (envanter satiri yazilmaz).
-- * Deste (en fazla deck_max emoji) user_emote_deck tablosunda.
-- * Mac ici gonderim send_emote ile dogrulanir; rakibe yalniz emoji
--   kimligi gider. Mac durumu, sira, sure ve sonuc DEGISMEZ.
-- * VARSAYILAN: emoji sistemi KAPALI (emote_settings.enabled = false),
--   teklifler TASLAK. Fiyatlar onaylanmamistir; yonetici yayina alir.
-- KULLANICI VERISI: yalniz yeni tablo ve katalog satiri.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) KATALOG (client: assets/v21/emotes/<slug>.gif ile ayni slug)
-- ---------------------------------------------------------------------
insert into item_definitions (slug, kind, category, name, description, max_stack, duration_seconds, cosmetic_slot,
                              overflow_coins, params, sort_order) values
  ('captain_thumbsup', 'cosmetic', 'emote', 'Kaptan: Süper', 'Efsane Kaptan başparmak kaldırır.',
   null, null, 'emote', 0, '{"shop": true, "free": true, "rarity": "common", "duration_ms": 1600}', 200),
  ('captain_clap', 'cosmetic', 'emote', 'Kaptan: Alkış', 'Efsane Kaptan alkışlar.',
   null, null, 'emote', 0, '{"shop": true, "free": true, "rarity": "common", "duration_ms": 1600}', 201),
  ('captain_laugh', 'cosmetic', 'emote', 'Kaptan: Kahkaha', 'Efsane Kaptan güler.',
   null, null, 'emote', 0, '{"shop": true, "free": true, "rarity": "common", "duration_ms": 1600}', 202),
  ('captain_shocked', 'cosmetic', 'emote', 'Kaptan: Şaşkın', 'Efsane Kaptan şaşırır.',
   null, null, 'emote', 0, '{"shop": true, "free": true, "rarity": "common", "duration_ms": 1600}', 203),
  ('captain_cry', 'cosmetic', 'emote', 'Kaptan: Gözyaşı', 'Efsane Kaptan ağlar.',
   null, null, 'emote', 0, '{"shop": true, "rarity": "rare", "duration_ms": 1600}', 204),
  ('captain_angry', 'cosmetic', 'emote', 'Kaptan: Öfke', 'Efsane Kaptan köpürür.',
   null, null, 'emote', 0, '{"shop": true, "rarity": "rare", "duration_ms": 1600}', 205),
  ('captain_victory', 'cosmetic', 'emote', 'Kaptan: Kupa', 'Efsane Kaptan kupayı kaldırır.',
   null, null, 'emote', 0, '{"shop": true, "rarity": "epic", "duration_ms": 1600}', 206),
  ('sticker_football', 'cosmetic', 'emote', 'Alkışlayan Top', 'Neşeli futbol topu alkışlar.',
   null, null, 'emote', 0, '{"shop": true, "rarity": "common", "duration_ms": 1440}', 207),
  ('sticker_gift', 'cosmetic', 'emote', 'Sürpriz Kutu', 'Hediye kutusundan kalp çıkar.',
   null, null, 'emote', 0, '{"shop": true, "rarity": "rare", "duration_ms": 1440}', 208),
  ('sticker_trophy', 'cosmetic', 'emote', 'Dans Eden Kupa', 'Altın kupa sevinçle zıplar.',
   null, null, 'emote', 0, '{"shop": true, "rarity": "epic", "duration_ms": 1440}', 209)
on conflict (slug) do nothing;

-- Teklifler TASLAK: fiyatlar oneridir, onaylanmadan satilmaz
insert into cosmetic_offers (id, item_slug, price_gems, status, sort_order) values
  ('offer_captain_cry', 'captain_cry', 80, 'draft', 90),
  ('offer_captain_angry', 'captain_angry', 80, 'draft', 91),
  ('offer_captain_victory', 'captain_victory', 150, 'draft', 92),
  ('offer_sticker_football', 'sticker_football', 50, 'draft', 93),
  ('offer_sticker_gift', 'sticker_gift', 70, 'draft', 94),
  ('offer_sticker_trophy', 'sticker_trophy', 120, 'draft', 95)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- 2) TABLOLAR
-- ---------------------------------------------------------------------
create table if not exists emote_settings (
  id           boolean primary key default true check (id),
  enabled      boolean not null default false,
  deck_max     int not null default 8     check (deck_max between 1 and 12),
  cooldown_ms  int not null default 3000  check (cooldown_ms between 1000 and 60000),
  match_limit  int not null default 30    check (match_limit between 1 and 200),
  display_ms   int not null default 1800  check (display_ms between 800 and 5000),
  updated_at   timestamptz not null default now()
);
insert into emote_settings (id) values (true) on conflict do nothing;
comment on table emote_settings is '070: emoji ayarlari (tek satir). Varsayilan kapali.';

create table if not exists user_emote_deck (
  user_id    uuid not null references users(id) on delete cascade,
  position   int  not null check (position between 1 and 12),
  item_slug  text not null references item_definitions(slug),
  primary key (user_id, position),
  unique (user_id, item_slug)
);
create index if not exists idx_user_emote_deck_item on user_emote_deck (item_slug);
comment on table user_emote_deck is '070: macta kullanilacak emojiler. Satir yoksa ucretsiz emojiler.';

create table if not exists match_emotes (
  id         bigint generated always as identity primary key,
  match_id   uuid not null references matches(id) on delete cascade,
  user_id    uuid not null references users(id) on delete cascade,
  item_slug  text not null references item_definitions(slug),
  created_at timestamptz not null default now()
);
create index if not exists idx_match_emotes_match on match_emotes (match_id, user_id, created_at desc);
create index if not exists idx_match_emotes_user on match_emotes (user_id);
create index if not exists idx_match_emotes_item on match_emotes (item_slug);
comment on table match_emotes is '070: gonderilen emojiler (bekleme ve mac basi sinir icin). Mac durumunu etkilemez.';

-- ---------------------------------------------------------------------
-- 3) SAHIPLIK VE DESTE
-- ---------------------------------------------------------------------
create or replace function _emote_owned(p_user_id uuid, p_slug text)
returns boolean
language sql stable as $$
  select exists (
    select 1 from item_definitions d
    where d.slug = p_slug and d.kind = 'cosmetic' and d.cosmetic_slot = 'emote' and d.is_active
      and (coalesce((d.params ->> 'free')::boolean, false) or _item_qty(p_user_id, d.slug) > 0));
$$;

-- Etkin deste: kayitli ve hala sahip olunanlar; hic yoksa ucretsizler
create or replace function _emote_deck(p_user_id uuid)
returns text[]
language plpgsql stable as $$
declare
  v_max int := (select deck_max from emote_settings);
  v     text[];
begin
  select array_agg(x.item_slug order by x.position) into v
  from (select item_slug, position from user_emote_deck
        where user_id = p_user_id and _emote_owned(p_user_id, item_slug)
        order by position limit v_max) x;
  if v is null then
    select array_agg(x.slug order by x.sort_order) into v
    from (select slug, sort_order from item_definitions
          where cosmetic_slot = 'emote' and is_active and coalesce((params ->> 'free')::boolean, false)
          order by sort_order limit v_max) x;
  end if;
  return coalesce(v, '{}');
end;
$$;

create or replace function emote_overview(p_user_id uuid)
returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'enabled', s.enabled, 'deck_max', s.deck_max, 'cooldown_ms', s.cooldown_ms,
    'match_limit', s.match_limit, 'display_ms', s.display_ms,
    'deck', to_jsonb(_emote_deck(p_user_id)),
    'emotes', coalesce((
      select jsonb_agg(jsonb_build_object(
          'slug', d.slug, 'name', d.name, 'description', d.description,
          'rarity', coalesce(d.params ->> 'rarity', 'common'),
          'duration_ms', coalesce((d.params ->> 'duration_ms')::int, 1600),
          'free', coalesce((d.params ->> 'free')::boolean, false),
          'owned', _emote_owned(p_user_id, d.slug))
        order by d.sort_order, d.slug)
      from item_definitions d where d.cosmetic_slot = 'emote' and d.is_active), '[]'::jsonb))
  from emote_settings s;
$$;

-- Desteyi bastan yazar (tekrar cagrilmasi zararsiz)
create or replace function set_emote_deck(p_user_id uuid, p_slugs text[])
returns jsonb
language plpgsql as $$
declare
  v_max int := (select deck_max from emote_settings);
  v_n   int := coalesce(array_length(p_slugs, 1), 0);
  s     text;
begin
  perform 1 from users where id = p_user_id for update;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  if v_n < 1 then raise exception 'emote_deck_empty: Destede en az bir emoji olmali.'; end if;
  if v_n > v_max then raise exception 'emote_deck_full: Destede en fazla % emoji olabilir.', v_max; end if;
  if (select count(distinct x) from unnest(p_slugs) x) <> v_n then
    raise exception 'invalid_emote: Ayni emoji iki kez eklenemez.';
  end if;
  foreach s in array p_slugs loop
    if s is null or not _emote_owned(p_user_id, s) then
      raise exception 'emote_not_owned: Bu emojiye sahip degilsin.';
    end if;
  end loop;
  delete from user_emote_deck where user_id = p_user_id;
  insert into user_emote_deck (user_id, position, item_slug)
  select p_user_id, x.sira::int, x.slug from unnest(p_slugs) with ordinality x(slug, sira);
  return jsonb_build_object('deck', to_jsonb(p_slugs));
end;
$$;

-- Emoji giyme yuvasina takilmaz; destesi var
create or replace function equip_cosmetic(p_user_id uuid, p_slug text)
returns jsonb
language plpgsql as $$
declare
  d item_definitions%rowtype;
begin
  select * into d from item_definitions where slug = p_slug;
  if not found or d.kind <> 'cosmetic' or d.cosmetic_slot = 'emote' then
    raise exception 'item_not_applicable: Bu item giyilemez.';
  end if;
  if _item_qty(p_user_id, p_slug) < 1 then
    raise exception 'not_enough_items: Bu kozmetige sahip degilsin.';
  end if;
  insert into user_equipped (user_id, slot, item_slug) values (p_user_id, d.cosmetic_slot, p_slug)
  on conflict (user_id, slot) do update set item_slug = excluded.item_slug, equipped_at = now();
  return jsonb_build_object('slot', d.cosmetic_slot, 'item_slug', p_slug);
end;
$$;

-- ---------------------------------------------------------------------
-- 4) MAC ICI GONDERIM
-- ---------------------------------------------------------------------
-- Hata firlatmaz: {"ok": false, "code": ..., "retry_after_ms": ...}
-- Basarida rakibe pg_notify('match_events') gider.
create or replace function send_emote(p_user_id uuid, p_match_id uuid, p_slug text)
returns jsonb
language plpgsql as $$
declare
  s       emote_settings%rowtype;
  m       matches%rowtype;
  v_son   timestamptz;
  v_sayi  int;
  v_kalan int;
  v_rakip uuid;
begin
  select * into s from emote_settings;
  if not s.enabled then return jsonb_build_object('ok', false, 'code', 'emotes_disabled'); end if;
  -- Mac satiri KILITLENMEZ: emoji hamle islemlerini bekletmez
  select * into m from matches where id = p_match_id;
  if not found or p_user_id not in (m.player1_id, m.player2_id) then
    return jsonb_build_object('ok', false, 'code', 'match_not_found');
  end if;
  if m.status <> 'active' then return jsonb_build_object('ok', false, 'code', 'match_not_active'); end if;
  if p_slug is null or not exists (select 1 from item_definitions
                                   where slug = p_slug and cosmetic_slot = 'emote' and is_active) then
    return jsonb_build_object('ok', false, 'code', 'invalid_emote');
  end if;
  if not _emote_owned(p_user_id, p_slug) then
    return jsonb_build_object('ok', false, 'code', 'emote_not_owned');
  end if;
  if not (p_slug = any(_emote_deck(p_user_id))) then
    return jsonb_build_object('ok', false, 'code', 'emote_not_equipped');
  end if;

  -- Ayni oyuncunun es zamanli iki istegi bekleme suresini asamaz
  perform pg_advisory_xact_lock(hashtext('emote:' || p_user_id::text));
  select max(created_at), count(*)::int into v_son, v_sayi
  from match_emotes where match_id = p_match_id and user_id = p_user_id;
  if v_sayi >= s.match_limit then return jsonb_build_object('ok', false, 'code', 'emote_rate_limited'); end if;
  if v_son is not null then
    v_kalan := ceil(s.cooldown_ms - extract(epoch from (clock_timestamp() - v_son)) * 1000);
    if v_kalan > 0 then
      return jsonb_build_object('ok', false, 'code', 'emote_cooldown', 'retry_after_ms', v_kalan);
    end if;
  end if;

  insert into match_emotes (match_id, user_id, item_slug, created_at)
  values (p_match_id, p_user_id, p_slug, clock_timestamp());
  v_rakip := case when m.player1_id = p_user_id then m.player2_id else m.player1_id end;
  perform pg_notify('match_events', json_build_object(
    'event', 'emote_received', 'match_id', p_match_id, 'target', v_rakip, 'from', p_user_id,
    'emote_id', p_slug, 'at', now())::text);
  return jsonb_build_object('ok', true, 'retry_after_ms', s.cooldown_ms);
end;
$$;

-- ---------------------------------------------------------------------
-- 5) YONETIM
-- ---------------------------------------------------------------------
create or replace function admin_emote_settings(p_actor uuid)
returns jsonb
language plpgsql stable as $$
begin
  perform _admin_require(p_actor, 'viewer');
  return (select to_jsonb(s) - 'id' from emote_settings s)
    || jsonb_build_object('sent_last_24h',
         (select count(*)::int from match_emotes where created_at > now() - interval '24 hours'));
end;
$$;

create or replace function admin_set_emote_settings(p_actor uuid, p_patch jsonb, p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'operator');
  v_eski   jsonb;
  k        text;
begin
  if p_patch is null or jsonb_typeof(p_patch) <> 'object' then
    raise exception 'invalid_config: Yama bir nesne olmali.';
  end if;
  for k in select jsonb_object_keys(p_patch) loop
    if k not in ('enabled', 'deck_max', 'cooldown_ms', 'match_limit', 'display_ms') then
      raise exception 'invalid_config: Bilinmeyen alan %.', k;
    end if;
  end loop;
  select to_jsonb(s) - 'id' into v_eski from emote_settings s for update;
  perform _admin_audit(v_etiket, 'emote_settings', jsonb_build_object('patch', p_patch, 'from', v_eski), p_reason);
  update emote_settings set
    enabled     = coalesce((p_patch ->> 'enabled')::boolean, enabled),
    deck_max    = coalesce((p_patch ->> 'deck_max')::int, deck_max),
    cooldown_ms = coalesce((p_patch ->> 'cooldown_ms')::int, cooldown_ms),
    match_limit = coalesce((p_patch ->> 'match_limit')::int, match_limit),
    display_ms  = coalesce((p_patch ->> 'display_ms')::int, display_ms),
    updated_at  = now();
  return (select to_jsonb(s) - 'id' from emote_settings s);
exception
  when check_violation or invalid_text_representation or numeric_value_out_of_range then
    raise exception 'invalid_config: Deger aralik disinda ya da gecersiz.';
end;
$$;

-- Teklif: 064'e kampanya BASLANGICI eklendi
create or replace function admin_update_cosmetic_offer(p_actor uuid, p_offer text, p_patch jsonb, p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_etiket text := _admin_require(p_actor, 'operator');
  o cosmetic_offers%rowtype;
  k text;
begin
  select * into o from cosmetic_offers where id = p_offer for update;
  if not found then raise exception 'offer_not_found: Teklif bulunamadi.'; end if;
  if p_patch is null or jsonb_typeof(p_patch) <> 'object' then
    raise exception 'invalid_offer: Yama bir nesne olmali.';
  end if;
  for k in select jsonb_object_keys(p_patch) loop
    if k not in ('price_gems', 'status', 'featured', 'starts_at', 'ends_at', 'sort_order') then
      raise exception 'invalid_offer: Bilinmeyen alan %.', k;
    end if;
  end loop;
  perform _admin_audit(v_etiket, 'cosmetic_offer',
    jsonb_build_object('offer', p_offer, 'patch', p_patch,
                       'from', jsonb_build_object('price_gems', o.price_gems, 'status', o.status,
                                                  'featured', o.featured, 'starts_at', o.starts_at, 'ends_at', o.ends_at)), p_reason);
  update cosmetic_offers set
    price_gems = coalesce((p_patch ->> 'price_gems')::int, price_gems),
    status     = coalesce(p_patch ->> 'status', status),
    featured   = coalesce((p_patch ->> 'featured')::boolean, featured),
    starts_at  = case when p_patch ? 'starts_at' then (p_patch ->> 'starts_at')::timestamptz else starts_at end,
    ends_at    = case when p_patch ? 'ends_at' then (p_patch ->> 'ends_at')::timestamptz else ends_at end,
    sort_order = coalesce((p_patch ->> 'sort_order')::int, sort_order)
  where id = p_offer
  returning * into o;
  return to_jsonb(o);
end;
$$;

-- ---------------------------------------------------------------------
-- 6) BASKASININ CERCEVESI (liderlik, arkadaslar, mac): yalniz gorsel kimlik
-- ---------------------------------------------------------------------
create or replace function equipped_frames(p_ids uuid[])
returns jsonb
language sql stable as $$
  select coalesce(jsonb_object_agg(user_id, item_slug), '{}'::jsonb)
  from user_equipped where slot = 'frame' and user_id = any(p_ids[1:100]);
$$;
