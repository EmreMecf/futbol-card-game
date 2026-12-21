-- 093: enerji reklami, mac sonu altin/elmas secimi, sandik 30 dk, zorunlu reklam
BEGIN;
create function pg_temp.esit(p_ad text, p_gercek anyelement, p_beklenen anyelement) returns void
language plpgsql as $$
begin
  if p_gercek is distinct from p_beklenen then
    raise exception '093 %: beklenen %, gelen %', p_ad, p_beklenen, p_gercek;
  end if;
end $$;
create function pg_temp.neden(u uuid, p_yer text, p_hedef text default null) returns text language sql as
$$ select ad_eligibility(u, p_yer, 'ios', '1.0.0', p_hedef) ->> 'reason' $$;
-- Oturum ac + imzali geri cagri gelmis gibi ode
create function pg_temp.izle(u uuid, p_yer text, p_hedef text default null) returns text language plpgsql as $$
declare v uuid;
begin
  v := (ad_session_create(u, p_yer, 'ios', '1.0.0', p_hedef) ->> 'session_id')::uuid;
  return ad_ssv_grant('093-' || v, v::text, u::text, 1, 'unit', 1) ->> 'outcome';
end $$;
create function pg_temp.mac(a uuid, b uuid, p_mod text default 'ranked') returns text language plpgsql as $$
declare m uuid;
begin
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, mode)
  values (a, b, a, a, 'active', p_mod) returning id into m;
  update matches set status = 'finished', winner_id = a, is_draw = false, loser_id = b, finished_at = now() where id = m;
  return m::text;
end $$;

DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  m1 text; m2 text;
  c uuid;
  v_altin int; v_elmas int;
  s jsonb;
  v_hazir timestamptz;
BEGIN
  -- Bos kurulum: yerler tanimli ama hepsi kapali
  perform pg_temp.esit('kapali kurulum', pg_temp.neden(a, 'energy_refill'), 'monetization_disabled');
  perform pg_temp.esit('zorunlu reklam kapali', forced_ads_allowed(a, 'ios', '1.0.0'), false);

  perform set_monetization_config('{"monetization_enabled": true, "rewarded_ads_enabled": true, "rollout_percent": 100,
    "energy_refill_ads_enabled": true, "post_match_ads_enabled": true, "chest_speedup_ads_enabled": true,
    "interstitial_ads_enabled": true, "daily_rewarded_ad_limit": 10}'::jsonb, 'dbtest', '093');
  update users set created_at = now() - interval '3 days' where id in (a, b);
  delete from match_energy where user_id = a;

  -- ---------- ENERJI: yalniz 0 iken, +1, gunde 3 ----------
  perform pg_temp.esit('enerji varken yok', pg_temp.neden(a, 'energy_refill'), 'energy_not_empty');
  perform _match_energy_change(a, -10);
  perform pg_temp.esit('enerji bitince var', pg_temp.neden(a, 'energy_refill'), null);
  FOR i IN 1..3 LOOP
    perform pg_temp.esit('enerji odulu', pg_temp.izle(a, 'energy_refill'), 'granted');
    perform pg_temp.esit('+1 enerji', (match_energy_state(a) ->> 'energy')::int, 1);
    perform _match_energy_change(a, -1);
  END LOOP;
  perform pg_temp.esit('gunde 3', pg_temp.neden(a, 'energy_refill'), 'placement_limit');

  -- ---------- MAC SONU: altin YA DA elmas ----------
  m1 := pg_temp.mac(a, b); m2 := pg_temp.mac(a, b);
  select coins, gems into v_altin, v_elmas from users where id = a;
  perform pg_temp.esit('altin odulu', pg_temp.izle(a, 'post_match_coins', m1), 'granted');
  perform pg_temp.esit('+50 altin', (select coins from users where id = a), v_altin + 50);
  perform pg_temp.esit('ayni macta elmas yok', pg_temp.neden(a, 'post_match_gems', m1), 'match_not_eligible');
  perform pg_temp.esit('ayni macta ikinci altin yok', pg_temp.neden(a, 'post_match_coins', m1), 'match_not_eligible');
  perform pg_temp.esit('eski teklif de yok', pg_temp.neden(a, 'post_match', m1), 'match_not_eligible');
  perform pg_temp.esit('elmas odulu', pg_temp.izle(a, 'post_match_gems', m2), 'granted');
  perform pg_temp.esit('+2 elmas', (select gems from users where id = a), v_elmas + 2);
  perform pg_temp.esit('rakip kendi odulunu alir', pg_temp.neden(b, 'post_match_gems', m1), null);
  perform pg_temp.esit('arkadas macinda yok', pg_temp.neden(b, 'post_match_coins', pg_temp.mac(a, b, 'friendly')), 'match_not_eligible');
  -- Yarida kapatan oyuncu ayni mac icin digerini secebilir
  s := ad_session_create(b, 'post_match_coins', 'ios', '1.0.0', m1);
  perform pg_temp.esit('acik reklam varken digeri yok', pg_temp.neden(b, 'post_match_gems', m1), 'match_not_eligible');
  perform ad_session_client_event(b, (s ->> 'session_id')::uuid, 'closed');
  perform pg_temp.esit('kapatinca yeniden secer', pg_temp.neden(b, 'post_match_gems', m1), null);

  -- ---------- SANDIK: 30 dk ----------
  insert into user_chests (user_id, chest_type, rules_version, source_type, source_id, status, location, slot_no,
                           unlock_started_at, unlock_ready_at)
  values (b, 'gold', (select max(version) from economy_config_versions where kind = 'chest_rules'), 'test', '093',
          'unlocking', 'slot', (select g from generate_series(1, 4) g where g not in
            (select slot_no from user_chests where user_id = b and location = 'slot' and status in ('sealed', 'unlocking')
             and slot_no is not null) limit 1), now(), now() + interval '2 hours')
  returning id, unlock_ready_at into c, v_hazir;
  perform pg_temp.esit('sandik odulu', pg_temp.izle(b, 'chest_speedup', c::text), 'granted');
  perform pg_temp.esit('30 dk kisaldi', (select v_hazir - unlock_ready_at from user_chests where id = c), interval '30 minutes');

  -- ---------- ZORUNLU REKLAM ----------
  s := monetization_client_config(a, 'ios', '1.0.0');
  perform pg_temp.esit('zorunlu acik', (s ->> 'forced_ads')::boolean, true);
  perform pg_temp.esit('5 dakika', (s ->> 'forced_ad_interval_seconds')::int, 300);
  perform pg_temp.esit('web yok', forced_ads_allowed(a, 'web', '1.0.0'), false);
  update users set created_at = now() where id = b;
  perform pg_temp.esit('ilk 24 saat yok', forced_ads_allowed(b, 'ios', '1.0.0'), false);
  perform monetization_kill_switch('dbtest', 'test');
  perform pg_temp.esit('acil kapatma', forced_ads_allowed(a, 'ios', '1.0.0'), false);
END
$test$;
ROLLBACK;
