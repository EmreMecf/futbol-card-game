-- =====================================================================
-- 067 - SEZONA GORE PAS KOZMETIKLERI, BOS ODUL TELAFISI, DENEYE GORE
--       REKLAM LIMITI VE ANALITIK (Gorev 5 + 6)
-- =====================================================================
-- 1) SEZON ODULU: 1. ve 50. premium kademenin pas cercevesi sezon numarasina
--    gore doner (season_cosmetic_sets) ya da o sezon icin elle tanimlanir
--    (season_cosmetic_overrides). Yalniz YENI sezon tablosu yazilirken
--    uygulanir; suren sezonlarin dondurulmus tablolari DEGISMEZ.
-- 2) BOS ODUL YOK: premium yolda zaten sahip olunan kozmetik yerine guc
--    vermeyen telafi (100 stil puani). Iadede geri alinir.
-- 3) DENEY: grup parametresi "daily_rewarded_ad_limit". Etkin limit =
--    en kucugu(deney, genel ayar, 3). Deney guvenlik tavanini ASAMAZ.
-- 4) ANALITIK: yalniz veritabanindaki gercek veriden. Olmayan veri (reklam
--    geliri, eCPM) null + aciklama; uydurulmaz. Aktiflik tanimi: o gun mac
--    oynamis olmak.
-- KULLANICI VERISI: yalniz yeni tablo/satir. Tekrar calistirilabilir.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) SEZON KOZMETIKLERI
-- ---------------------------------------------------------------------
insert into item_definitions (slug, kind, category, name, description, max_stack, duration_seconds, cosmetic_slot,
                              overflow_coins, params, sort_order) values
  ('frame_pass_ember', 'cosmetic', 'profile_frame', 'Profil çerçevesi: Kor Ateş',
   'Premium sezon yolunun ilk ödülü.', null, null, 'frame', 0, '{"pass": true}', 112),
  ('frame_pass_royal', 'cosmetic', 'profile_frame', 'Profil çerçevesi: Kraliyet Moru',
   'Premium sezon yolunun son ödülü.', null, null, 'frame', 0, '{"pass": true}', 113),
  ('frame_pass_jade', 'cosmetic', 'profile_frame', 'Profil çerçevesi: Yeşim',
   'Premium sezon yolunun ilk ödülü.', null, null, 'frame', 0, '{"pass": true}', 114),
  ('frame_pass_storm', 'cosmetic', 'profile_frame', 'Profil çerçevesi: Gök Gürültüsü',
   'Premium sezon yolunun son ödülü.', null, null, 'frame', 0, '{"pass": true}', 115)
on conflict (slug) do nothing;

create table if not exists season_cosmetic_sets (
  position    int primary key check (position >= 0),
  tier1_slug  text not null references item_definitions(slug),
  tier50_slug text not null references item_definitions(slug)
);
insert into season_cosmetic_sets (position, tier1_slug, tier50_slug) values
  (0, 'frame_pass_ice', 'frame_pass_gold'),
  (1, 'frame_pass_ember', 'frame_pass_royal'),
  (2, 'frame_pass_jade', 'frame_pass_storm')
on conflict (position) do nothing;

create table if not exists season_cosmetic_overrides (
  season_number int primary key check (season_number > 0),
  tier1_slug    text not null references item_definitions(slug),
  tier50_slug   text not null references item_definitions(slug),
  created_at    timestamptz not null default now()
);
create index if not exists idx_season_sets_tier1 on season_cosmetic_sets (tier1_slug);
create index if not exists idx_season_sets_tier50 on season_cosmetic_sets (tier50_slug);
create index if not exists idx_season_overrides_tier1 on season_cosmetic_overrides (tier1_slug);
create index if not exists idx_season_overrides_tier50 on season_cosmetic_overrides (tier50_slug);

create or replace function _season_cosmetic_check() returns trigger
language plpgsql as $$
begin
  if exists (select 1 from (values (new.tier1_slug), (new.tier50_slug)) x(s)
             where not exists (select 1 from item_definitions d
                               where d.slug = x.s and d.kind = 'cosmetic' and d.overflow_coins = 0)) then
    raise exception 'invalid_season_cosmetic: Yalniz telafisi 0 olan kozmetik.';
  end if;
  return new;
end;
$$;
drop trigger if exists trg_season_sets_check on season_cosmetic_sets;
create trigger trg_season_sets_check before insert or update on season_cosmetic_sets
  for each row execute function _season_cosmetic_check();
drop trigger if exists trg_season_overrides_check on season_cosmetic_overrides;
create trigger trg_season_overrides_check before insert or update on season_cosmetic_overrides
  for each row execute function _season_cosmetic_check();

-- Yeni sezon tablosu yazilirken pas cercevesi o sezonun setiyle degisir
create or replace function _season_tier_rotate() returns trigger
language plpgsql as $$
declare
  v_no  int;
  v_s1  text;
  v_s50 text;
begin
  if new.track <> 'premium' or new.reward ->> 'type' <> 'item'
     or new.reward ->> 'slug' not in ('frame_pass_ice', 'frame_pass_gold') then
    return new;
  end if;
  select number into v_no from seasons where id = new.season_id;
  select tier1_slug, tier50_slug into v_s1, v_s50 from season_cosmetic_overrides where season_number = v_no;
  if v_s1 is null then
    select tier1_slug, tier50_slug into v_s1, v_s50 from season_cosmetic_sets
    order by position offset ((v_no - 1) % greatest((select count(*) from season_cosmetic_sets), 1)) limit 1;
  end if;
  if v_s1 is not null then
    new.reward := jsonb_set(new.reward, '{slug}',
      to_jsonb(case when new.reward ->> 'slug' = 'frame_pass_ice' then v_s1 else v_s50 end));
  end if;
  return new;
end;
$$;
drop trigger if exists trg_season_tier_rotate on season_tiers;
create trigger trg_season_tier_rotate before insert on season_tiers
  for each row execute function _season_tier_rotate();

-- ---------------------------------------------------------------------
-- 2) ODUL VER: 063 + premium yolda sahip olunan kozmetik yerine telafi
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
    perform _paid_gem_add(p_user_id, (r ->> 'amount')::int, 'season_reward', v_src, v_key);
    v_sonuc := jsonb_build_object('paid_gems', (r ->> 'amount')::int);
  when 'style_points' then
    perform _style_add(p_user_id, (r ->> 'amount')::int, 'season_reward', v_src, v_key);
    v_sonuc := jsonb_build_object('style_points', (r ->> 'amount')::int);
  else
    raise exception 'tier_not_found: Bilinmeyen odul turu.';
  end case;

  v_sonuc := jsonb_build_object('tier', p_tier, 'track', p_track, 'reward', r) || v_sonuc;
  update season_claims set result = v_sonuc
  where user_id = p_user_id and season_id = p_season and tier = p_tier and track = p_track;
  return v_sonuc;
end;
$$;

-- Iadede stil puani telafisi de geri alinir (harcanmissa kalan kadar)
create or replace function _season_claim_style_reversal() returns trigger
language plpgsql as $$
declare
  c     record;
  v_var int;
begin
  if new.status in ('refunded', 'revoked') and old.status in ('granted', 'acknowledged')
     and new.contents ? 'season_id' then
    for c in select * from season_claims where user_id = new.user_id and season_id = (new.contents ->> 'season_id')::uuid
             and track = 'premium' and reward ->> 'type' = 'style_points' loop
      select style_points into v_var from users where id = new.user_id for update;
      if least(v_var, (c.reward ->> 'amount')::int) > 0 then
        perform _style_add(new.user_id, -least(v_var, (c.reward ->> 'amount')::int), 'purchase_refund', new.id::text,
                           'refund_style:' || new.id || ':' || c.tier || ':' || new.reinstated_count);
      end if;
    end loop;
  elsif new.status = 'granted' and old.status in ('refunded', 'revoked') and new.contents ? 'season_id' then
    for c in select * from season_claims where user_id = new.user_id and season_id = (new.contents ->> 'season_id')::uuid
             and track = 'premium' and reward ->> 'type' = 'style_points' loop
      perform _style_add(new.user_id, (c.reward ->> 'amount')::int, 'purchase_reinstate', new.id::text,
                         'reinstate_style:' || new.id || ':' || c.tier || ':' || new.reinstated_count);
    end loop;
  end if;
  return null;
end;
$$;
drop trigger if exists trg_season_claim_style_reversal on purchase_transactions;
create trigger trg_season_claim_style_reversal after update of status on purchase_transactions
  for each row execute function _season_claim_style_reversal();

-- Premium yol gucsuzluk kontrolu degismez: style_points yalniz telafi olarak
-- season_claims'e yazilir, season_tiers'a degil.

-- ---------------------------------------------------------------------
-- 3) DENEY PARAMETRESI: gunluk reklam limiti
-- ---------------------------------------------------------------------
create or replace function _ad_hard_cap() returns int language sql immutable as $$ select 3 $$;

create or replace function _experiment_variants_valid(p jsonb) returns boolean
language sql immutable as $$
  select jsonb_typeof(p) = 'array'
     and jsonb_array_length(p) between 2 and 5
     and not exists (select 1 from jsonb_array_elements(p) v
                     where coalesce(v ->> 'name', '') !~ '^[a-z0-9_]{1,30}$'
                        or jsonb_typeof(v -> 'weight') <> 'number'
                        or (v ->> 'weight')::numeric not between 0 and 100
                        or (v ->> 'weight')::numeric <> trunc((v ->> 'weight')::numeric)
                        or (v ? 'params' and (
                              jsonb_typeof(v -> 'params') <> 'object'
                              or exists (select 1 from jsonb_object_keys(v -> 'params') k
                                         where k <> 'daily_rewarded_ad_limit')
                              or (v -> 'params' ? 'daily_rewarded_ad_limit' and (
                                    jsonb_typeof(v -> 'params' -> 'daily_rewarded_ad_limit') <> 'number'
                                    or (v -> 'params' ->> 'daily_rewarded_ad_limit') !~ '^[0-3]$')))))
     and (select count(distinct v ->> 'name') from jsonb_array_elements(p) v) = jsonb_array_length(p)
     and (select sum((v ->> 'weight')::int) from jsonb_array_elements(p) v) = 100;
$$;

-- Oyuncunun grubu, YAZMADAN (kalici atama varsa o; yoksa ayni deterministik dilim)
create or replace function _experiment_peek(p_user_id uuid, e monetization_experiments) returns text
language plpgsql stable as $$
declare
  v_var   text;
  v_dilim int;
  v_top   int := 0;
  g       jsonb;
begin
  select variant into v_var from experiment_assignments where experiment_key = e.key and user_id = p_user_id;
  if found then return v_var; end if;
  v_dilim := monetization_bucket(p_user_id, 'experiment:' || e.key);
  for g in select * from jsonb_array_elements(e.variants) loop
    v_top := v_top + (g ->> 'weight')::int;
    if v_dilim < v_top then return g ->> 'name'; end if;
  end loop;
  return null;
end;
$$;

-- Calisan deneylerin bu oyuncuya verdigi reklam limiti (en kisitlayicisi)
create or replace function _experiment_ad_limit(p_user_id uuid) returns int
language sql stable as $$
  select min((g -> 'params' ->> 'daily_rewarded_ad_limit')::int)
  from monetization_experiments e
  cross join lateral jsonb_array_elements(e.variants) g
  where e.status = 'running' and g ->> 'name' = _experiment_peek(p_user_id, e)
    and g -> 'params' ? 'daily_rewarded_ad_limit';
$$;

-- Etkin gunluk limit: deney < genel ayar < sabit tavan
create or replace function _ad_global_limit(p_user_id uuid) returns int
language sql stable as $$
  select greatest(0, least(
    coalesce((monetization_config() ->> 'daily_rewarded_ad_limit')::int, 0),
    coalesce(_experiment_ad_limit(p_user_id), _ad_hard_cap()),
    _ad_hard_cap()));
$$;

-- Yerlesim limiti: deney genel limiti yukseltirse yerlesimler de toplamda ona
-- uyabilsin diye gunluk odul yerlesimi genel limite kadar genisler
create or replace function _ad_placement_limit(p_user_id uuid, p_placement text) returns int
language sql stable as $$
  select case
    when _experiment_ad_limit(p_user_id) is not null and p_placement = 'daily_reward'
      then _ad_global_limit(p_user_id)
    else coalesce((_ad_placement(p_placement) ->> 'daily_limit')::int, 0) end;
$$;

create or replace function ad_eligibility(p_user_id uuid, p_placement text, p_platform text, p_app_version text,
                                          p_target text default null)
returns jsonb
language plpgsql stable as $$
declare
  c       jsonb := monetization_config();
  p       jsonb := _ad_placement(p_placement);
  u       users%rowtype;
  v_neden text;
  v_genel int;
  v_yer   int;
  v_glim  int;
  v_plim  int;
begin
  select * into u from users where id = p_user_id;
  v_neden := case when not found or u.is_banned then 'account_not_eligible'
                  when p is null then 'unknown_placement' end;
  v_genel := _ad_used_today(p_user_id, null);
  v_yer   := _ad_used_today(p_user_id, p_placement);
  v_glim  := _ad_global_limit(p_user_id);
  v_plim  := _ad_placement_limit(p_user_id, p_placement);
  if v_neden is null then
    v_neden := coalesce(monetization_gate(p_user_id, 'rewarded_ads_enabled', p_platform, p_app_version),
                        monetization_gate(p_user_id, p ->> 'flag', p_platform, p_app_version));
  end if;
  if v_neden is null and get_active_match_id(p_user_id) is not null then v_neden := 'in_match'; end if;
  if v_neden is null and not coalesce((c ->> 'first_session_ads_enabled')::boolean, false)
     and u.created_at > now() - make_interval(hours => coalesce((c ->> 'first_session_hours')::int, 24)) then
    v_neden := 'first_session';
  end if;
  if v_neden is null and v_genel >= v_glim then v_neden := 'daily_limit'; end if;
  if v_neden is null and v_yer >= v_plim then v_neden := 'placement_limit'; end if;
  if v_neden is null then v_neden := _ad_target_problem(p_user_id, p_placement, p_target); end if;
  return jsonb_build_object(
    'placement', p_placement,
    'eligible', v_neden is null,
    'reason', v_neden,
    'reward', coalesce(p -> 'reward', '{}'::jsonb),
    'remaining_today', greatest(0, least(v_glim - v_genel, v_plim - v_yer)),
    'placement_limit', v_plim,
    'global_limit', v_glim,
    'used_today', v_genel,
    'resets_at', next_game_day_at());
end;
$$;

-- Gec gelen geri cagri da ayni etkin limitle sayilir (060 ad_ssv_grant icindeki
-- yeniden sayim). Atama kalici yazilsin diye oturum acilisinda cagirilir.
create or replace function _ad_session_experiments() returns trigger
language plpgsql as $$
begin
  perform experiment_variants_for(new.user_id);
  return new;
end;
$$;
drop trigger if exists trg_ad_session_experiments on ad_sessions;
create trigger trg_ad_session_experiments before insert on ad_sessions
  for each row execute function _ad_session_experiments();

-- Gec gelen geri cagri da etkin limitle sayilir: 060 ad_ssv_grant; yeniden
-- sayimda _ad_global_limit / _ad_placement_limit kullanir
create or replace function ad_ssv_grant(p_transaction_id text, p_session text, p_ssv_user text,
                                        p_reward_amount int, p_ad_unit text, p_key_id bigint)
returns jsonb
language plpgsql as $$
declare
  s        ad_sessions%rowtype;
  c        jsonb := monetization_config();
  v_sonuc  text;
  v_onceki ad_sessions%rowtype;
begin
  if p_transaction_id is null or char_length(p_transaction_id) not between 1 and 200 then
    raise exception 'invalid_ssv: transaction_id gecersiz.';
  end if;
  -- Aynı işlem daha önce işlendiyse aynı cevap (Google yeniden denemeleri)
  select * into v_onceki from ad_sessions where ssv_transaction_id = p_transaction_id;
  if found then
    insert into ad_ssv_events (transaction_id, key_id, session_id, ssv_user_id, ad_unit, reward_amount, signature_valid, outcome)
    values (p_transaction_id, p_key_id, v_onceki.id, p_ssv_user, p_ad_unit, p_reward_amount, true, 'duplicate');
    perform monetization_event(v_onceki.user_id, 'ad_reward_duplicate_blocked', v_onceki.placement, v_onceki.id, '{}');
    return jsonb_build_object('outcome', 'duplicate', 'status', v_onceki.status, 'session_id', v_onceki.id);
  end if;

  if p_session is null or p_session !~ '^[0-9a-f-]{36}$' then
    v_sonuc := 'session_not_found';
  else
    select * into s from ad_sessions where id = p_session::uuid for update;
    if not found then
      v_sonuc := 'session_not_found';
    elsif p_ssv_user is distinct from s.user_id::text then
      v_sonuc := 'user_mismatch';
    elsif s.status in ('granted', 'credit') then
      v_sonuc := 'session_already_rewarded';
    elsif s.status = 'rejected' then
      v_sonuc := 'session_rejected';
    elsif s.created_at < now() - make_interval(secs => coalesce((c ->> 'ssv_grace_seconds')::int, 3600)) then
      v_sonuc := 'session_expired';
    end if;
  end if;

  if v_sonuc is null then
    perform pg_advisory_xact_lock(hashtext('ads:' || s.user_id::text));
    -- Rezervasyon düşmüşse (süre doldu / istemci kapattı) sınır yeniden sayılır
    if not (s.status = 'verifying' or (s.status = 'reserved' and s.expires_at > now())) then
      if _ad_used_today(s.user_id, null, s.id) >= _ad_global_limit(s.user_id)
         or _ad_used_today(s.user_id, s.placement, s.id) >= _ad_placement_limit(s.user_id, s.placement) then
        v_sonuc := 'daily_limit';
      end if;
    end if;
  end if;

  if v_sonuc is not null then
    insert into ad_ssv_events (transaction_id, key_id, session_id, ssv_user_id, ad_unit, reward_amount, signature_valid, outcome)
    values (p_transaction_id, p_key_id, case when s.id is not null then s.id end, p_ssv_user, p_ad_unit, p_reward_amount, true, v_sonuc);
    if s.id is not null and v_sonuc in ('daily_limit', 'session_expired') then
      update ad_sessions set status = 'rejected', reject_reason = v_sonuc, ssv_transaction_id = p_transaction_id,
                             verified_at = now() where id = s.id;
    end if;
    perform monetization_event(s.user_id, 'ad_verification_failed', s.placement, s.id, jsonb_build_object('reason', v_sonuc));
    return jsonb_build_object('outcome', 'rejected', 'reason', v_sonuc);
  end if;

  v_sonuc := _ad_apply_reward(s, s.target_id);
  update ad_sessions
  set status = v_sonuc, ssv_transaction_id = p_transaction_id, ssv_ad_unit = p_ad_unit,
      verified_at = now(), granted_at = case when v_sonuc = 'granted' then now() end
  where id = s.id;
  insert into ad_ssv_events (transaction_id, key_id, session_id, ssv_user_id, ad_unit, reward_amount, signature_valid, outcome)
  values (p_transaction_id, p_key_id, s.id, p_ssv_user, p_ad_unit, p_reward_amount, true, v_sonuc);
  perform monetization_event(s.user_id, 'ad_verification_received', s.placement, s.id, '{}');
  perform monetization_event(s.user_id, 'ad_reward_granted', s.placement, s.id, jsonb_build_object('status', v_sonuc));
  return jsonb_build_object('outcome', v_sonuc, 'session_id', s.id);
end;
$$;

-- ---------------------------------------------------------------------
-- 4) ANALITIK
-- ---------------------------------------------------------------------
create index if not exists idx_matches_created on matches (created_at);

-- Gun bazinda aktif (mac oynayan) gercek oyuncular
create or replace function _active_days(p_from date) returns table (user_id uuid, day date)
language sql stable as $$
  select distinct x.uid, x.d from (
    select m.player1_id as uid, m.created_at::date as d from matches m where m.created_at >= p_from
    union all
    select m.player2_id, m.created_at::date from matches m where m.created_at >= p_from
  ) x join users u on u.id = x.uid and not u.is_bot;
$$;

-- Kayit gunune gore D1/D7/D30: kohort gunu + N gununde mac oynayanlar.
-- Gunu henuz dolmamis kohort sayilmaz (retention null)
create or replace function _retention(p_from date, p_day int) returns jsonb
language sql stable as $$
  with kohort as (
    select id, created_at::date as d from users
    where not is_bot and created_at::date >= p_from and created_at::date + p_day < current_date
  ), donen as (
    select count(*) as n from kohort k
    where exists (select 1 from _active_days(p_from) a where a.user_id = k.id and a.day = k.d + p_day)
  )
  select jsonb_build_object('day', p_day, 'cohort', (select count(*) from kohort), 'returned', (select n from donen),
    'rate', case when (select count(*) from kohort) > 0
                 then round((select n from donen)::numeric / (select count(*) from kohort), 4) end);
$$;

create or replace function admin_analytics(p_actor uuid, p_days int default 30) returns jsonb
language plpgsql stable as $$
declare
  v_gun int := least(greatest(coalesce(p_days, 30), 1), 180);
  v_bas date;
begin
  perform _admin_require(p_actor, 'viewer');
  v_bas := current_date - v_gun + 1;
  return jsonb_build_object(
    'days', v_gun,
    'from', v_bas,
    'definitions', jsonb_build_object(
      'active', 'O gun en az bir mac oynayan, bot olmayan oyuncu',
      'revenue', 'Tahmini: uretim satin alimlarinin magaza fiyati (vergi/komisyon dahil degil)'),
    'retention', jsonb_build_array(_retention(v_bas, 1), _retention(v_bas, 7), _retention(v_bas, 30)),
    'daily', coalesce((
      select jsonb_agg(jsonb_build_object('day', g.d,
               'dau', (select count(*) from _active_days(v_bas) a where a.day = g.d),
               'new_users', (select count(*) from users where not is_bot and created_at::date = g.d)) order by g.d)
      from (select generate_series(v_bas, current_date, interval '1 day')::date as d) g), '[]'::jsonb),
    -- Para birimi basina: farkli birimler toplanmaz
    'monetization', coalesce((
      with aktif as (select count(*) as gun_oyuncu, count(distinct user_id) as oyuncu from _active_days(v_bas)),
      satis as (
        select currency, sum(price_micros) as mikro, count(distinct user_id) as odeyen, count(*) as adet
        from purchase_transactions
        where environment = 'production' and status in ('granted', 'acknowledged') and created_at >= v_bas
          and price_micros is not null and currency is not null
        group by currency)
      select jsonb_agg(jsonb_build_object(
        'currency', s.currency, 'revenue_micros', s.mikro, 'purchases', s.adet, 'payers', s.odeyen,
        'arpdau_micros', case when a.gun_oyuncu > 0 then round(s.mikro / a.gun_oyuncu)::bigint end,
        'arppu_micros', case when s.odeyen > 0 then round(s.mikro / s.odeyen)::bigint end,
        'conversion', case when a.oyuncu > 0 then round(s.odeyen::numeric / a.oyuncu, 4) end))
      from satis s cross join aktif a), '[]'::jsonb),
    'purchases_without_price', (select count(*) from purchase_transactions
      where environment = 'production' and status in ('granted', 'acknowledged') and created_at >= v_bas
        and price_micros is null),
    'ads', (select jsonb_build_object(
      'requests', count(*) filter (where event = 'ad_requested'),
      'shown', count(*) filter (where event = 'ad_started'),
      'load_or_show_failed', count(*) filter (where event = 'ad_load_failed'),
      'rewarded', count(*) filter (where event = 'ad_reward_granted'),
      'fill_rate_client', case when count(*) filter (where event in ('ad_started', 'ad_load_failed')) > 0
        then round((count(*) filter (where event = 'ad_started'))::numeric
                   / count(*) filter (where event in ('ad_started', 'ad_load_failed')), 4) end,
      'fill_rate_note', 'Istemci olaylarindan: gosterilen / (gosterilen + yuklenemeyen ya da gosterilemeyen)',
      'ecpm', null, 'ad_revenue', null,
      'ecpm_note', 'Reklam geliri veritabaninda yok; AdMob raporlama API''si bagli degil')
      from monetization_events where created_at >= v_bas),
    -- Ucretli / ucretsiz oyuncu ilerlemesi ve galibiyet orani (nedensellik degil)
    'segments', coalesce((
      with odeyen as (select distinct user_id from purchase_transactions
                      where status in ('granted', 'acknowledged') and environment = 'production'),
      mac as (
        select x.uid, count(*) as mac, count(*) filter (where x.kazanan = x.uid) as galibiyet from (
          select player1_id as uid, winner_id as kazanan from matches
          where status = 'finished' and mode = 'ranked' and created_at >= v_bas
          union all
          select player2_id, winner_id from matches
          where status = 'finished' and mode = 'ranked' and created_at >= v_bas) x
        group by x.uid)
      select jsonb_agg(jsonb_build_object('segment', s.segment, 'players', s.n, 'matches', s.mac,
               'win_rate', case when s.mac > 0 then round(s.galibiyet::numeric / s.mac, 4) end,
               'avg_mmr', s.mmr, 'avg_cards', s.kart))
      from (
        select case when o.user_id is not null then 'payer' else 'free' end as segment,
               count(*) as n, coalesce(sum(m.mac), 0) as mac, coalesce(sum(m.galibiyet), 0) as galibiyet,
               round(avg(u.mmr)) as mmr,
               round(avg((select count(*) from user_cards c where c.owner_id = u.id)), 1) as kart
        from users u left join odeyen o on o.user_id = u.id left join mac m on m.uid = u.id
        where not u.is_bot
        group by 1) s), '[]'::jsonb),
    'segment_note', 'Ucretli ve ucretsiz oyuncular rastgele atanmadi: fark nedensellik gostermez');
end;
$$;

-- DENEY RAPORU: grup basina oyuncu, gelir, D1/D7 (atamadan sonra) ve karar.
-- "Gelir artti ama elde tutma dustu" = basarisiz.
create or replace function admin_experiment_report(p_actor uuid, p_key text) returns jsonb
language plpgsql stable as $$
declare
  e        monetization_experiments%rowtype;
  v_grup   jsonb;
  v_kontrol jsonb;
  v_karar  jsonb := '[]'::jsonb;
  g        jsonb;
  v_min    constant int := 100;
  v_sonuc  text;
begin
  perform _admin_require(p_actor, 'viewer');
  select * into e from monetization_experiments where key = p_key;
  if not found then raise exception 'experiment_not_found: Deney bulunamadi.'; end if;

  with atama as (
    select a.variant, a.user_id, a.assigned_at::date as d from experiment_assignments a where a.experiment_key = p_key
  ), aktif as (
    select * from _active_days(coalesce((select min(d) from atama), current_date))
  ), kisi as (
    select t.variant, t.user_id,
      case when t.d + 1 < current_date then
        exists (select 1 from aktif x where x.user_id = t.user_id and x.day = t.d + 1) end as d1,
      case when t.d + 7 < current_date then
        exists (select 1 from aktif x where x.user_id = t.user_id and x.day = t.d + 7) end as d7,
      (select count(*) from ad_sessions s where s.user_id = t.user_id and s.status in ('granted', 'credit')
         and s.created_at >= t.d) as odul,
      (select coalesce(sum(price_micros), 0) from purchase_transactions p where p.user_id = t.user_id
         and p.environment = 'production' and p.status in ('granted', 'acknowledged') and p.created_at >= t.d) as gelir
    from atama t
  )
  select coalesce(jsonb_agg(to_jsonb(s) order by s.variant), '[]'::jsonb) into v_grup from (
    select variant, count(*) as players,
      count(d1) as d1_cohort, round(avg(d1::int), 4) as d1_rate,
      count(d7) as d7_cohort, round(avg(d7::int), 4) as d7_rate,
      sum(odul) as ad_rewards, round(avg(odul), 3) as ad_rewards_per_player,
      count(*) filter (where gelir > 0) as payers, sum(gelir) as revenue_micros,
      round(avg(gelir)) as revenue_per_player_micros
    from kisi group by variant) s;

  select x into v_kontrol from jsonb_array_elements(v_grup) x where x ->> 'variant' = 'control';
  for g in select x from jsonb_array_elements(v_grup) x where x ->> 'variant' <> 'control' loop
    -- Gelir sinyali: satin alma geliri + reklam odulu (gelir vekili)
    v_sonuc := case
      when v_kontrol is null then 'no_control'
      when least((g ->> 'd1_cohort')::int, (v_kontrol ->> 'd1_cohort')::int) < v_min then 'insufficient_data'
      when ((g ->> 'revenue_per_player_micros')::numeric > (v_kontrol ->> 'revenue_per_player_micros')::numeric
            or (g ->> 'ad_rewards_per_player')::numeric > (v_kontrol ->> 'ad_rewards_per_player')::numeric)
           and ((g ->> 'd1_rate')::numeric < (v_kontrol ->> 'd1_rate')::numeric
                or ((g ->> 'd7_cohort')::int >= v_min and (v_kontrol ->> 'd7_cohort')::int >= v_min
                    and (g ->> 'd7_rate')::numeric < (v_kontrol ->> 'd7_rate')::numeric))
        then 'failed_retention_down'
      when (g ->> 'd1_rate')::numeric < (v_kontrol ->> 'd1_rate')::numeric then 'worse_retention'
      else 'no_retention_loss' end;
    v_karar := v_karar || jsonb_build_object('variant', g ->> 'variant', 'verdict', v_sonuc);
  end loop;

  return jsonb_build_object('experiment', to_jsonb(e), 'variants', v_grup, 'verdicts', v_karar,
    'min_cohort', v_min,
    'note', 'Karar nokta tahminidir; istatistiksel anlamlilik testi yapilmaz. Gelir tahminidir.');
end;
$$;
