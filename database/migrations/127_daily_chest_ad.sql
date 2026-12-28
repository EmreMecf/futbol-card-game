-- =====================================================================
-- 127 - GUNLUK SANDIK: sayaci beklemeden reklamla acma
-- =====================================================================
-- Kullanici istegi (28.12.2026): bugunku ucretsiz sandigi alan oyuncu,
-- sayac bitmeden bir sandik daha almak isterse odullu reklam izler.
--  * Gunde 1 bronz sandik; sayi ve tur 'placements.daily_chest' ayarindadir.
--  * Ucretsiz sandik alinmadan teklif edilmez.
--  * Seriyi ve ertesi gunun ucretsiz sandigini etkilemez.
--  * Gunluk toplam odullu reklam siniri DEGISMEZ; bu reklam da ona sayilir.
--  * Anahtari gunluk odul reklamiyla ortaktir (daily_reward_ads_enabled).
-- Odulu yine yalniz imzali AdMob geri cagrisi (SSV) verir. Eski surumler
-- yeni yeri tanimaz ve gostermez. Kullanici verisi degismez.
-- Tekrar calistirilabilir.
-- =====================================================================

alter table ad_sessions drop constraint if exists ad_sessions_placement_check;
alter table ad_sessions add constraint ad_sessions_placement_check check (placement in
  ('daily_reward', 'chest_speedup', 'post_match', 'post_match_coins', 'post_match_gems', 'energy_refill',
   'daily_chest'));

-- 093 + gunluk sandik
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
  elsif p_placement = 'daily_chest' then
    if not economy_flag('daily_loop') then return 'daily_disabled'; end if;
    -- Ucretsiz sandik duruyorken reklam izletilmez
    if not exists (select 1 from daily_chest_claims where user_id = p_user_id and day = game_day()) then
      return 'free_chest_waiting';
    end if;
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

-- 093 + sandik odulu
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
  elsif (s.reward ->> 'type') = 'chest' then
    -- Kaynak kimligi reklam oturumudur: ayni oturum ikinci sandik vermez
    perform _grant_chest(s.user_id, s.reward ->> 'chest_type', 'daily_ad', s.id::text);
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

-- 093 + gunluk sandik
create or replace function ad_status(p_user_id uuid, p_platform text, p_app_version text) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'placements', jsonb_build_object(
      'daily_reward', ad_eligibility(p_user_id, 'daily_reward', p_platform, p_app_version),
      'chest_speedup', ad_eligibility(p_user_id, 'chest_speedup', p_platform, p_app_version),
      'post_match', ad_eligibility(p_user_id, 'post_match', p_platform, p_app_version),
      'post_match_coins', ad_eligibility(p_user_id, 'post_match_coins', p_platform, p_app_version),
      'post_match_gems', ad_eligibility(p_user_id, 'post_match_gems', p_platform, p_app_version),
      'energy_refill', ad_eligibility(p_user_id, 'energy_refill', p_platform, p_app_version),
      'daily_chest', ad_eligibility(p_user_id, 'daily_chest', p_platform, p_app_version)),
    'credits', coalesce((
      select jsonb_agg(jsonb_build_object('session_id', s.id, 'reward', s.reward, 'verified_at', s.verified_at))
      from ad_sessions s
      where s.user_id = p_user_id and s.status = 'credit'
        and s.verified_at >= now() - make_interval(days => coalesce((monetization_config() ->> 'credit_valid_days')::int, 7))),
      '[]'::jsonb),
    'resets_at', next_game_day_at());
$$;

-- ---------------------------------------------------------------------
-- AYAR (bir kez; sonradan panelden degistirilen deger ezilmez)
-- ---------------------------------------------------------------------
do $$
declare
  c jsonb := monetization_config();
begin
  if c -> 'placements' ? 'daily_chest' then return; end if;
  perform set_monetization_config(jsonb_build_object('placements', (c -> 'placements')
    || '{"daily_chest": {"flag": "daily_reward_ads_enabled", "daily_limit": 1,
         "reward": {"type": "chest", "chest_type": "bronze", "amount": 1}}}'::jsonb),
    'migration_127', 'Gunluk sandik: sayaci beklemeden reklamla acma (gunde 1 bronz)');
end $$;
