-- =====================================================================
-- 093 - REKLAM YERLERI: enerji, mac sonu altin/elmas, zorunlu reklam
-- =====================================================================
-- Kullanici karari (21.12.2026):
--  1) ENERJI BITINCE: odullu reklam +1 mac enerjisi (gunde 3).
--     Yalniz enerji 0 iken.
--  2) MAC SONU: oyuncu secer, 50 altin YA DA 2 elmas. Yalniz dereceli
--     mac, mac basina bir odul, her biri gunde 3. Eski surumler stil puani teklifini
--     ('post_match') gormeye devam eder (dugme yazisi sabit).
--  3) SANDIK: reklam suresi 10 dk yerine 30 dk kisaltir.
--  4) ZORUNLU REKLAM: en az 5 dakikada bir, YALNIZ dogal arada (mac
--     sonucundan cikarken, sandik acilisi kapaninca). Mac sirasinda ve
--     yeni hesabin ilk 24 saatinde yok. Suresi ayardan degisir.
--  5) Gunluk odullu reklam tavani 3 yerine 10 (yeni yerler sigsin).
--
-- Odullu reklami yine yalniz imzali AdMob geri cagrisi (SSV) oder.
-- Yeni yerler yalniz odullu reklami ZATEN acik olan ortamda acilir;
-- bos kurulumda her sey kapali kalir. Kullanici verisi degismez.
-- Tekrar calistirilabilir.
-- =====================================================================

alter table ad_sessions drop constraint if exists ad_sessions_placement_check;
alter table ad_sessions add constraint ad_sessions_placement_check check (placement in
  ('daily_reward', 'chest_speedup', 'post_match', 'post_match_coins', 'post_match_gems', 'energy_refill'));

create or replace function _ad_hard_cap() returns int language sql immutable as $$ select 10 $$;

-- 060 + enerji reklami anahtari ve zorunlu reklam araligi
create or replace function set_monetization_config(p_patch jsonb, p_actor text, p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_eski   int;
  v_yeni   jsonb;
  v_ver    int;
  k        text;
  v_bool   text[] := array['monetization_enabled','rewarded_ads_enabled','interstitial_ads_enabled','banner_ads_enabled',
                           'native_ads_enabled','iap_enabled','gem_packs_enabled','cosmetic_shop_enabled',
                           'starter_pack_enabled','premium_season_pass_enabled','daily_reward_ads_enabled',
                           'chest_speedup_ads_enabled','post_match_ads_enabled','first_session_ads_enabled',
                           'ranked_match_ads_enabled','energy_refill_ads_enabled','paid_gems_chest_open_enabled',
                           'ad_server_verification_required','purchase_server_verification_required'];
  v_int    jsonb := '{"daily_rewarded_ad_limit":[0,10],"session_ttl_seconds":[60,3600],"ssv_grace_seconds":[300,86400],
                      "credit_valid_days":[1,30],"first_session_hours":[0,168],"rollout_percent":[0,100],
                      "interstitial_interval_seconds":[120,3600]}';
begin
  if p_patch is null or jsonb_typeof(p_patch) <> 'object' then
    raise exception 'invalid_config: Yama bir nesne olmali.';
  end if;
  perform pg_advisory_xact_lock(hashtext('monetization_config'));
  for k in select jsonb_object_keys(p_patch) loop
    if k = any(v_bool) then
      if jsonb_typeof(p_patch -> k) <> 'boolean' then raise exception 'invalid_config: % mantiksal olmali.', k; end if;
    elsif v_int ? k then
      if jsonb_typeof(p_patch -> k) <> 'number'
         or (p_patch ->> k)::numeric not between (v_int -> k ->> 0)::numeric and (v_int -> k ->> 1)::numeric
         or (p_patch ->> k)::numeric <> trunc((p_patch ->> k)::numeric) then
        raise exception 'invalid_config: % % ile % arasinda tam sayi olmali.', k, v_int -> k ->> 0, v_int -> k ->> 1;
      end if;
    elsif k in ('platforms', 'whitelist') then
      if jsonb_typeof(p_patch -> k) <> 'array' then raise exception 'invalid_config: % dizi olmali.', k; end if;
    elsif k = 'min_app_version' then
      if (p_patch ->> k) !~ '^[0-9]+(\.[0-9]+){0,3}$' then raise exception 'invalid_config: surum bicimi gecersiz.'; end if;
    elsif k = 'placements' then
      if jsonb_typeof(p_patch -> k) <> 'object' then raise exception 'invalid_config: placements nesne olmali.'; end if;
    else
      raise exception 'invalid_config: bilinmeyen anahtar %.', k;
    end if;
  end loop;
  if p_actor is null or char_length(p_actor) = 0 or p_reason is null or char_length(p_reason) < 3 then
    raise exception 'invalid_config: Degisikligi yapan ve gerekce zorunlu.';
  end if;
  v_eski := economy_config_version('monetization');
  v_yeni := coalesce(monetization_config(), '{}'::jsonb) || p_patch;
  v_ver := coalesce(v_eski, 0) + 1;
  insert into economy_config_versions (kind, version, payload, note)
  values ('monetization', v_ver, v_yeni, left(p_actor || ': ' || p_reason, 200));
  insert into monetization_admin_audit (actor, action, from_version, to_version, patch, reason)
  values (p_actor, 'config_change', v_eski, v_ver, p_patch, p_reason);
  return jsonb_build_object('version', v_ver, 'config', v_yeni);
end;
$$;

-- 060 + enerji ve mac sonu odul secimi
create or replace function _ad_target_problem(p_user_id uuid, p_placement text, p_target text) returns text
language plpgsql stable as $$
declare
  c user_chests%rowtype;
  m matches%rowtype;
begin
  if p_placement = 'chest_speedup' then
    if p_target is null or p_target !~ '^[0-9a-f-]{36}$' then return 'chest_not_eligible'; end if;
    select * into c from user_chests where id = p_target::uuid and user_id = p_user_id;
    if not found or c.location <> 'slot' or c.status <> 'unlocking' or c.unlock_ready_at <= now() + interval '60 seconds' then
      return 'chest_not_eligible';
    end if;
  elsif p_placement = 'energy_refill' then
    if not economy_flag('match_energy') then return 'energy_disabled'; end if;
    if (match_energy_state(p_user_id) ->> 'energy')::int > 0 then return 'energy_not_empty'; end if;
  elsif p_placement in ('post_match', 'post_match_coins', 'post_match_gems') then
    if p_target is null or p_target !~ '^[0-9a-f-]{36}$' then return 'match_not_eligible'; end if;
    select * into m from matches where id = p_target::uuid;
    if not found or p_user_id not in (m.player1_id, m.player2_id) or m.status <> 'finished'
       or m.finished_at < now() - interval '30 minutes' then
      return 'match_not_eligible';
    end if;
    -- Altin/elmas yalniz dereceli macta (arkadas maci ve antrenman odul vermez)
    if p_placement <> 'post_match' and m.mode <> 'ranked' then return 'match_not_eligible'; end if;
    -- Mac basina TEK odul: altin ya da elmas (oturum acilisi oyuncu kilidiyle sirali)
    if exists (select 1 from ad_sessions s
               where s.user_id = p_user_id and s.target_id = p_target
                 and s.placement in ('post_match', 'post_match_coins', 'post_match_gems')
                 and (s.status in ('verifying', 'granted', 'credit')
                      or (s.status = 'reserved' and s.expires_at > now()))) then
      return 'match_not_eligible';
    end if;
  end if;
  return null;
end;
$$;

-- 065 + elmas ve mac enerjisi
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
    perform _ledger_add(s.user_id, 'ad_reward', (s.reward ->> 'amount')::int,
                        jsonb_build_object('placement', s.placement), 'ad_session', s.id::text, 'ad_reward:' || s.id);
    return 'granted';
  elsif (s.reward ->> 'type') = 'gems' then
    perform _gem_add(s.user_id, (s.reward ->> 'amount')::int, 'ad_reward', s.id::text, 'ad_reward:' || s.id);
    return 'granted';
  elsif (s.reward ->> 'type') = 'match_energy' then
    perform _match_energy_change(s.user_id, (s.reward ->> 'amount')::int);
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

-- 065 + elmas bakiyesi
create or replace function ad_session_status(p_user_id uuid, p_session uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'session_id', s.id, 'placement', s.placement, 'status', s.status, 'reward', s.reward,
    'target_id', s.target_id, 'reject_reason', s.reject_reason, 'expires_at', s.expires_at,
    'granted_at', s.granted_at,
    'coins_after', (select coins from users where id = s.user_id),
    'gems_after', (select gems from users where id = s.user_id),
    'style_points_after', (select style_points from users where id = s.user_id))
  from ad_sessions s where s.id = p_session and s.user_id = p_user_id;
$$;

-- 060 + yeni yerler
create or replace function ad_status(p_user_id uuid, p_platform text, p_app_version text) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'placements', jsonb_build_object(
      'daily_reward', ad_eligibility(p_user_id, 'daily_reward', p_platform, p_app_version),
      'chest_speedup', ad_eligibility(p_user_id, 'chest_speedup', p_platform, p_app_version),
      'post_match', ad_eligibility(p_user_id, 'post_match', p_platform, p_app_version),
      'post_match_coins', ad_eligibility(p_user_id, 'post_match_coins', p_platform, p_app_version),
      'post_match_gems', ad_eligibility(p_user_id, 'post_match_gems', p_platform, p_app_version),
      'energy_refill', ad_eligibility(p_user_id, 'energy_refill', p_platform, p_app_version)),
    'credits', coalesce((
      select jsonb_agg(jsonb_build_object('session_id', s.id, 'reward', s.reward, 'verified_at', s.verified_at))
      from ad_sessions s
      where s.user_id = p_user_id and s.status = 'credit'
        and s.verified_at >= now() - make_interval(days => coalesce((monetization_config() ->> 'credit_valid_days')::int, 7))),
      '[]'::jsonb),
    'resets_at', next_game_day_at());
$$;

-- Zorunlu (gecis) reklam bu oyuncuya acik mi
create or replace function forced_ads_allowed(p_user_id uuid, p_platform text, p_app_version text)
returns boolean
language sql stable as $$
  select monetization_gate(p_user_id, 'interstitial_ads_enabled', p_platform, p_app_version) is null
     and exists (select 1 from users u where u.id = p_user_id and not u.is_banned
                 and (coalesce((monetization_config() ->> 'first_session_ads_enabled')::boolean, false)
                      or u.created_at <= now() - make_interval(
                           hours => coalesce((monetization_config() ->> 'first_session_hours')::int, 24))));
$$;

-- 064 + zorunlu reklam
create or replace function monetization_client_config(p_user_id uuid, p_platform text, p_app_version text)
returns jsonb
language sql as $$
  select jsonb_build_object(
    'rewarded_ads', monetization_gate(p_user_id, 'rewarded_ads_enabled', p_platform, p_app_version) is null,
    'daily_reward_ads', monetization_gate(p_user_id, 'daily_reward_ads_enabled', p_platform, p_app_version) is null,
    'chest_speedup_ads', monetization_gate(p_user_id, 'chest_speedup_ads_enabled', p_platform, p_app_version) is null,
    'post_match_ads', monetization_gate(p_user_id, 'post_match_ads_enabled', p_platform, p_app_version) is null,
    'forced_ads', forced_ads_allowed(p_user_id, p_platform, p_app_version),
    'forced_ad_interval_seconds', coalesce((monetization_config() ->> 'interstitial_interval_seconds')::int, 300),
    'personalized_ads', (privacy_preferences(p_user_id) ->> 'personalized_ads')::boolean,
    'iap', monetization_gate(p_user_id, 'iap_enabled', p_platform, p_app_version) is null,
    'ad_server_verification_required', coalesce((monetization_config() ->> 'ad_server_verification_required')::boolean, true),
    'config_version', economy_config_version('monetization'),
    'experiments', case when monetization_gate(p_user_id, 'monetization_enabled', p_platform, p_app_version) is null
                        then experiment_variants_for(p_user_id) else '{}'::jsonb end);
$$;

-- ---------------------------------------------------------------------
-- AYAR (bir kez; sonradan panelden degistirilen deger ezilmez)
-- ---------------------------------------------------------------------
do $$
declare
  c jsonb := monetization_config();
  v jsonb;
begin
  if c -> 'placements' ? 'energy_refill' then return; end if;
  v := jsonb_build_object(
    'interstitial_interval_seconds', 300,
    'placements', jsonb_set(c -> 'placements', '{chest_speedup,reward,amount}', '30'::jsonb)
      || '{"energy_refill":    {"flag": "energy_refill_ads_enabled", "daily_limit": 3, "reward": {"type": "match_energy", "amount": 1}},
          "post_match_coins": {"flag": "post_match_ads_enabled",    "daily_limit": 3, "reward": {"type": "coins", "amount": 50}},
          "post_match_gems":  {"flag": "post_match_ads_enabled",    "daily_limit": 3, "reward": {"type": "gems", "amount": 2}}}'::jsonb);
  if coalesce((c ->> 'monetization_enabled')::boolean, false) and coalesce((c ->> 'rewarded_ads_enabled')::boolean, false) then
    v := v || '{"energy_refill_ads_enabled": true, "interstitial_ads_enabled": true, "daily_rewarded_ad_limit": 10}'::jsonb;
  end if;
  perform set_monetization_config(v, 'migration_093', 'Enerji, mac sonu altin/elmas, zorunlu reklam, sandik 30 dk');
end $$;
