-- =====================================================================
-- 065 - REKLAM ÖDÜLÜ "STİL PUANI", GÖSTERİM ANINDA MAÇ KORUMASI, GİZLİLİK
--       TERCİHLERİ (Monetizasyon sertleştirme, Görev 1)
-- =====================================================================
-- 1) STİL PUANI (users.style_points + style_ledger): reklamdan gelen,
--    HESABA BAĞLI ve YALNIZ kozmetikte harcanabilen puan. Altına, elmasa,
--    sandığa, karta dönüşmez (güç zincirine girmez). Günlük altın ödülü
--    (060: 2 x 40 altın) yerine stil puanı: reklam artık altın enflasyonu
--    yaratmaz. Sandık hızlandırma (hesaba bağlı süre) aynen kalır.
--    Ayar değişikliği yeni ayar sürümüdür (eski sürüm durur, denetim kaydı).
-- 2) GÖSTERİM ANINDA MAÇ KORUMASI: reklam yüklenirken oyuncu maça girdiyse
--    istemcinin "shown" olayı oturumu iptal eder ve reklam AÇILMAZ (hak
--    düşmez). Oturum açılışındaki kontrol (060) aynen durur.
-- 3) GİZLİLİK TERCİHLERİ (KVKK): amaç başına (kişiselleştirilmiş reklam,
--    analitik) açık rıza geçmişi; değiştirilemez, en son kayıt geçerli.
--    Varsayılan: rıza YOK (kişiselleştirilmemiş reklam). Metin sürümü
--    kaydedilir; hukuki metin insan onayı bekler.
-- KULLANICI VERİSİ: yalnız yeni sütun (style_points = 0) ve tablolar.
-- Mevcut bakiye, kozmetik ve satın almalar değişmez. Tekrar çalıştırılabilir.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) STİL PUANI
-- ---------------------------------------------------------------------
alter table users add column if not exists style_points int not null default 0;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'users_style_points_nonnegative') then
    alter table users add constraint users_style_points_nonnegative check (style_points >= 0);
  end if;
end $$;
comment on column users.style_points is
  '065: reklamdan gelen hesaba bagli puan. Yalniz kozmetikte harcanir; altina/elmasa/sandiga donmez.';

create table if not exists style_ledger (
  id               bigint generated always as identity primary key,
  user_id          uuid not null references users(id) on delete cascade,
  delta            int  not null,
  points_after     int  not null check (points_after >= 0),
  reason           text not null check (reason ~ '^[a-z_]+$'),
  source_id        text not null,
  idempotency_key  text not null unique,
  created_at       timestamptz not null default now()
);
create index if not exists idx_style_ledger_user on style_ledger (user_id, created_at desc);

create or replace function _style_add(p_user_id uuid, p_delta int, p_reason text, p_source text, p_key text)
returns int
language plpgsql as $$
declare
  v_puan int;
  v_eski style_ledger%rowtype;
begin
  select * into v_eski from style_ledger where idempotency_key = p_key;
  if found then return v_eski.points_after; end if;
  select style_points into v_puan from users where id = p_user_id for update;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  select * into v_eski from style_ledger where idempotency_key = p_key;
  if found then return v_eski.points_after; end if;
  if v_puan + p_delta < 0 then
    raise exception 'not_enough_style_points: Yeterli stil puani yok. Gerekli: %, mevcut: %', -p_delta, v_puan;
  end if;
  update users set style_points = style_points + p_delta where id = p_user_id;
  insert into style_ledger (user_id, delta, points_after, reason, source_id, idempotency_key)
  values (p_user_id, p_delta, v_puan + p_delta, p_reason, p_source, p_key);
  return v_puan + p_delta;
end;
$$;

-- Reklam ödülü uygula: 060 + "style_points"
create or replace function _ad_apply_reward(s ad_sessions, p_chest text) returns text
language plpgsql as $$
declare
  c   user_chests%rowtype;
  v_dk int;
begin
  if (s.reward ->> 'type') = 'style_points' then
    perform _style_add(s.user_id, (s.reward ->> 'amount')::int, 'ad_reward', s.id::text, 'ad_reward:' || s.id);
    return 'granted';
  elsif (s.reward ->> 'type') = 'coins' then
    -- Eski ayar sürümüyle açılmış oturum (geçiş anı): hak kaybolmaz
    perform _ledger_add(s.user_id, 'ad_reward', (s.reward ->> 'amount')::int,
                        jsonb_build_object('placement', s.placement), 'ad_session', s.id::text, 'ad_reward:' || s.id);
    return 'granted';
  elsif (s.reward ->> 'type') = 'chest_minutes' then
    v_dk := (s.reward ->> 'amount')::int;
    if p_chest is not null and p_chest ~ '^[0-9a-f-]{36}$' then
      perform pg_advisory_xact_lock(hashtext('user_chests:' || s.user_id::text));
      select * into c from user_chests where id = p_chest::uuid and user_id = s.user_id for update;
      if found and c.location = 'slot' and c.status = 'unlocking' and c.unlock_ready_at > now() then
        update user_chests set unlock_ready_at = greatest(now(), unlock_ready_at - make_interval(mins => v_dk))
        where id = c.id;
        return 'granted';
      end if;
    end if;
    return 'credit';
  end if;
  raise exception 'invalid_reward: Bilinmeyen odul turu.';
end;
$$;

-- Oturum durumu: 060 + stil puani bakiyesi
create or replace function ad_session_status(p_user_id uuid, p_session uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'session_id', s.id, 'placement', s.placement, 'status', s.status, 'reward', s.reward,
    'target_id', s.target_id, 'reject_reason', s.reject_reason, 'expires_at', s.expires_at,
    'granted_at', s.granted_at,
    'coins_after', (select coins from users where id = s.user_id),
    'style_points_after', (select style_points from users where id = s.user_id))
  from ad_sessions s where s.id = p_session and s.user_id = p_user_id;
$$;

-- Ayar: günlük ödül ve maç sonu artık stil puanı (yeni sürüm + denetim)
do $$
begin
  if coalesce(monetization_config() -> 'placements' -> 'daily_reward' -> 'reward' ->> 'type', '') = 'coins' then
    perform set_monetization_config(jsonb_build_object('placements',
      monetization_config() -> 'placements'
      || '{"daily_reward": {"flag": "daily_reward_ads_enabled", "daily_limit": 2, "reward": {"type": "style_points", "amount": 10}},
           "post_match":   {"flag": "post_match_ads_enabled",   "daily_limit": 1, "reward": {"type": "style_points", "amount": 5}}}'::jsonb),
      'migration_065', 'Reklam odulu altin yerine stil puani (yalniz kozmetik)');
  end if;
end $$;

-- Kozmetik teklifi stil puanıyla da satılabilir (fiyat sunucuda)
alter table cosmetic_offers add column if not exists price_style int
  check (price_style is null or price_style between 1 and 10000);
alter table cosmetic_purchases add column if not exists style_spent int not null default 0;
do $$
begin
  if exists (select 1 from pg_constraint where conname = 'cosmetic_purchases_check') then
    alter table cosmetic_purchases drop constraint cosmetic_purchases_check;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'cosmetic_purchases_currency_check') then
    alter table cosmetic_purchases add constraint cosmetic_purchases_currency_check check (
      (style_spent = 0 and free_spent + paid_spent = price_gems)
      or (style_spent > 0 and free_spent = 0 and paid_spent = 0));
  end if;
end $$;

update cosmetic_offers set price_style = 100 where id = 'offer_frame_emerald' and price_style is null;
update cosmetic_offers set price_style = 160 where id = 'offer_frame_crimson' and price_style is null;

-- Mağaza listesi: + stil puanı ve teklifin stil fiyatı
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
      where o.status = 'active' and d.is_active
        and (o.starts_at is null or o.starts_at <= now()) and (o.ends_at is null or o.ends_at > now())),
      '[]'::jsonb))
  from users u where u.id = p_user_id;
$$;

-- Stil puanıyla al (yalnız price_style olan teklif). Tekrar güvenli.
create or replace function buy_cosmetic_with_style(p_user_id uuid, p_offer text, p_platform text, p_app_version text,
                                                   p_request_key text)
returns jsonb
language plpgsql as $$
declare
  o        cosmetic_offers%rowtype;
  u        users%rowtype;
  k        cosmetic_purchases%rowtype;
  v_sorun  text;
begin
  if p_request_key is null or char_length(p_request_key) not between 8 and 100 then
    raise exception 'invalid_request: Istek anahtari gecersiz.';
  end if;
  select * into u from users where id = p_user_id for update;
  if not found then raise exception 'user_not_found: Oyuncu bulunamadi.'; end if;
  select * into k from cosmetic_purchases where user_id = p_user_id and request_key = p_request_key;
  if found then
    return jsonb_build_object('purchase_id', k.id, 'item_slug', k.item_slug, 'replay', true,
                              'style_points', u.style_points);
  end if;
  select * into o from cosmetic_offers where id = p_offer;
  v_sorun := _cosmetic_offer_problem(p_user_id, o, p_platform, p_app_version);
  if v_sorun = 'already_owned' then
    raise exception 'already_owned: Bu kozmetige zaten sahipsin.';
  elsif v_sorun in ('offer_not_found', 'offer_not_active', 'offer_not_available') or o.price_style is null then
    raise exception 'offer_not_available: Bu teklif stil puaniyla satilmiyor.';
  elsif v_sorun is not null then
    raise exception 'shop_disabled: Kozmetik magazasi su an kapali (%).', v_sorun;
  end if;
  if u.style_points < o.price_style then
    raise exception 'not_enough_style_points: Yeterli stil puani yok. Gerekli: %, mevcut: %', o.price_style, u.style_points;
  end if;
  insert into cosmetic_purchases (user_id, offer_id, item_slug, price_gems, free_spent, paid_spent, style_spent, request_key)
  values (p_user_id, o.id, o.item_slug, o.price_gems, 0, 0, o.price_style, p_request_key)
  returning * into k;
  perform _style_add(p_user_id, -o.price_style, 'cosmetic_purchase', k.id::text, 'cosmetic_style:' || k.id);
  perform grant_item(p_user_id, o.item_slug, 1, 'cosmetic_shop', k.id::text, 'cosmetic:' || k.id);
  perform monetization_event(p_user_id, 'cosmetic_purchased', null, null,
    jsonb_build_object('offer', o.id, 'style', o.price_style));
  return jsonb_build_object('purchase_id', k.id, 'item_slug', o.item_slug, 'style_spent', o.price_style,
                            'style_points', (select style_points from users where id = p_user_id));
end;
$$;

-- ---------------------------------------------------------------------
-- 2) GÖSTERİM ANINDA MAÇ KORUMASI ("shown" olayı)
-- ---------------------------------------------------------------------
create or replace function ad_session_client_event(p_user_id uuid, p_session uuid, p_event text)
returns jsonb
language plpgsql as $$
declare
  s ad_sessions%rowtype;
begin
  if p_event not in ('shown', 'earned', 'closed', 'failed') then
    raise exception 'invalid_event: Gecersiz olay.';
  end if;
  select * into s from ad_sessions where id = p_session and user_id = p_user_id for update;
  if not found then raise exception 'ad_session_not_found: Reklam oturumu bulunamadi.'; end if;
  -- 065: reklam yüklenirken maç başladıysa reklam AÇILMAZ, hak düşmez
  if p_event = 'shown' and s.status = 'reserved' and get_active_match_id(p_user_id) is not null then
    update ad_sessions set status = 'cancelled', reject_reason = 'in_match' where id = s.id returning * into s;
    perform monetization_event(p_user_id, 'ad_blocked_in_match', s.placement, s.id, '{}'::jsonb);
    return ad_session_status(p_user_id, p_session) || jsonb_build_object('can_show', false, 'reason', 'in_match');
  end if;
  if p_event = 'earned' and s.status = 'reserved' then
    update ad_sessions set status = 'verifying' where id = s.id returning * into s;
  elsif p_event in ('closed', 'failed') and s.status = 'reserved' then
    update ad_sessions set status = 'cancelled' where id = s.id returning * into s;
  end if;
  perform monetization_event(p_user_id,
    case p_event when 'shown' then 'ad_started' when 'earned' then 'ad_completed'
                 when 'closed' then 'ad_closed' else 'ad_load_failed' end,
    s.placement, s.id, '{}'::jsonb);
  return ad_session_status(p_user_id, p_session)
         || jsonb_build_object('can_show', p_event <> 'shown' or s.status in ('reserved', 'verifying'));
end;
$$;

-- ---------------------------------------------------------------------
-- 3) GİZLİLİK TERCİHLERİ (KVKK açık rıza geçmişi)
-- ---------------------------------------------------------------------
create table if not exists user_privacy_consents (
  id              bigint generated always as identity primary key,
  user_id         uuid not null references users(id) on delete cascade,
  purpose         text not null check (purpose in ('personalized_ads', 'analytics')),
  granted         boolean not null,
  policy_version  text not null check (char_length(policy_version) between 1 and 40),
  source          text not null check (source in ('settings', 'first_run', 'ump')),
  platform        text,
  created_at      timestamptz not null default now()
);
create index if not exists idx_user_privacy_consents_user on user_privacy_consents (user_id, purpose, id desc);

create or replace function _privacy_consent_no_change() returns trigger
language plpgsql as $$
begin
  raise exception 'Riza kaydi degistirilemez; yeni kayit eklenir.';
end;
$$;
drop trigger if exists trg_privacy_consent_immutable on user_privacy_consents;
create trigger trg_privacy_consent_immutable before update on user_privacy_consents
  for each row execute function _privacy_consent_no_change();

-- Geçerli tercihler (kayıt yoksa: rıza yok)
create or replace function privacy_preferences(p_user_id uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'personalized_ads', coalesce((select granted from user_privacy_consents
                                  where user_id = p_user_id and purpose = 'personalized_ads' order by id desc limit 1), false),
    'analytics', coalesce((select granted from user_privacy_consents
                           where user_id = p_user_id and purpose = 'analytics' order by id desc limit 1), false),
    'policy_version', (select policy_version from user_privacy_consents where user_id = p_user_id order by id desc limit 1),
    'updated_at', (select max(created_at) from user_privacy_consents where user_id = p_user_id));
$$;

create or replace function set_privacy_preference(p_user_id uuid, p_purpose text, p_granted boolean,
                                                  p_policy_version text, p_source text, p_platform text)
returns jsonb
language plpgsql as $$
begin
  if p_purpose not in ('personalized_ads', 'analytics') then
    raise exception 'invalid_purpose: Gecersiz amac.';
  end if;
  if p_granted is null then raise exception 'invalid_purpose: Tercih bos olamaz.'; end if;
  insert into user_privacy_consents (user_id, purpose, granted, policy_version, source, platform)
  values (p_user_id, p_purpose, p_granted, coalesce(nullif(btrim(p_policy_version), ''), 'taslak-1'),
          coalesce(p_source, 'settings'), lower(p_platform));
  return privacy_preferences(p_user_id);
end;
$$;
