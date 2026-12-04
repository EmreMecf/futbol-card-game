-- 075: analitik rizasi (geri alinan islem)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  s uuid := gen_random_uuid();
  n0 int := (select count(*) from monetization_events);
BEGIN
  IF analytics_consent(a) THEN RAISE EXCEPTION '075: varsayilan riza yok olmali'; END IF;
  perform monetization_event(a, 'ad_started', 'post_match', s, '{"x": 1}');
  IF exists (select 1 from monetization_events where user_id = a and event = 'ad_started')
     OR exists (select 1 from monetization_events where session_id = s) THEN
    RAISE EXCEPTION '075: rizasiz olay oyuncuya baglanmamali';
  END IF;
  IF (select count(*) from monetization_events) <> n0 + 1 THEN RAISE EXCEPTION '075: adsiz sayim korunmali'; END IF;
  -- Hizmet kaydi rizaya bagli degil
  perform monetization_event(a, 'purchase_granted', null, null, '{}');
  IF NOT exists (select 1 from monetization_events where user_id = a and event = 'purchase_granted') THEN
    RAISE EXCEPTION '075: satin alma kaydi baglanmali';
  END IF;
  perform set_privacy_preference(a, 'analytics', true, 'taslak-1', 'settings', 'android');
  perform monetization_event(a, 'ad_started', 'post_match', s, '{"x": 1}');
  IF NOT exists (select 1 from monetization_events where user_id = a and session_id = s) THEN
    RAISE EXCEPTION '075: riza verilince baglanmali';
  END IF;
  perform set_privacy_preference(a, 'analytics', false, 'taslak-1', 'settings', 'android');
  perform monetization_event(a, 'ad_closed', 'post_match', s, '{}');
  IF exists (select 1 from monetization_events where user_id = a and event = 'ad_closed') THEN
    RAISE EXCEPTION '075: riza geri alininca baglanmamali';
  END IF;
END
$test$;
ROLLBACK;
