-- 127: gunluk sandigi sayac bitmeden reklamla acma
BEGIN;
create function pg_temp.esit(p_ad text, p_gercek anyelement, p_beklenen anyelement) returns void
language plpgsql as $$
begin
  if p_gercek is distinct from p_beklenen then
    raise exception '127 %: beklenen %, gelen %', p_ad, p_beklenen, p_gercek;
  end if;
end $$;
create function pg_temp.neden(u uuid) returns text language sql as
$$ select ad_eligibility(u, 'daily_chest', 'ios', '1.1.0') ->> 'reason' $$;
create function pg_temp.bayrak(p_v int, p_json text) returns void language sql as $$
  insert into economy_config_versions (kind, version, payload, note)
  select 'feature_flags', p_v,
         (select payload from economy_config_versions where kind = 'feature_flags' order by version desc limit 1) || p_json::jsonb,
         'test'
$$;

DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  v uuid;
  v_once jsonb;
  n int;
BEGIN
  perform set_monetization_config('{"monetization_enabled": true, "rewarded_ads_enabled": true, "rollout_percent": 100,
    "daily_reward_ads_enabled": true, "daily_rewarded_ad_limit": 10}'::jsonb, 'dbtest', '127');
  perform pg_temp.bayrak(990, '{"economy_v2_enabled": true, "daily_loop": false}');
  update users set created_at = now() - interval '3 days' where id = a;
  delete from daily_chest_claims where user_id = a;
  perform pg_temp.esit('gunluk dongu kapali', pg_temp.neden(a), 'daily_disabled');
  perform pg_temp.bayrak(991, '{"daily_loop": true}');

  perform pg_temp.esit('ucretsiz sandik dururken yok', pg_temp.neden(a), 'free_chest_waiting');
  perform claim_daily_chest(a);
  perform pg_temp.esit('alininca acilir', pg_temp.neden(a), null);
  perform pg_temp.esit('ekran ozetinde var', ad_status(a, 'ios', '1.1.0') #>> '{placements,daily_chest,eligible}', 'true');
  v_once := daily_status(a);

  -- Yarida kapatan hakkini kaybetmez ve sandik almaz
  v := (ad_session_create(a, 'daily_chest', 'ios', '1.1.0') ->> 'session_id')::uuid;
  perform ad_session_client_event(a, v, 'closed');
  perform pg_temp.esit('kapatinca hak durur', pg_temp.neden(a), null);

  -- Dogrulanan reklam bir bronz sandik verir; ayni geri cagri ikinciyi vermez
  v := (ad_session_create(a, 'daily_chest', 'ios', '1.1.0') ->> 'session_id')::uuid;
  perform pg_temp.esit('odul', ad_ssv_grant('127-1', v::text, a::text, 1, 'unit', 1) ->> 'outcome', 'granted');
  perform pg_temp.esit('ayni islem', ad_ssv_grant('127-1', v::text, a::text, 1, 'unit', 1) ->> 'outcome', 'duplicate');
  perform pg_temp.esit('ayni oturum', ad_ssv_grant('127-2', v::text, a::text, 1, 'unit', 1) ->> 'outcome', 'rejected');
  select count(*) into n from user_chests where user_id = a and source_type = 'daily_ad' and chest_type = 'bronze';
  perform pg_temp.esit('tek bronz sandik', n, 1);

  perform pg_temp.esit('gunde 1', pg_temp.neden(a), 'placement_limit');
  perform pg_temp.esit('seri ve ucretsiz sandik ayni', daily_status(a), v_once);
END
$test$;
ROLLBACK;
