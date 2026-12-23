-- 099: iptal/antrenman süren maçı görür; deney grubu sabittir, yalnız açıkken sayılır.
-- Ayrı bağlantılarla gerçek yarış: scripts/esz-zamanli-yaris-testi.sh
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  da uuid := (select id from decks where owner_id = a and is_active);
  db uuid := (select id from decks where owner_id = b and is_active);
  r json; v uuid; n int; g text := early_training_arm(a);
BEGIN
  delete from matchmaking_queue;
  -- Önceki testlerin bıraktığı puan farkı ya da engel eşleşmeyi bozmasın
  update users set mmr = 1000 where id in (a, b);
  delete from user_blocks where blocker_id in (a, b);
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true,"training_mode":true,"early_training_v1":false}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  r := find_match(a, da);
  IF r ->> 'status' <> 'queued' OR cancel_matchmaking(a) ->> 'status' <> 'cancelled' OR cancel_matchmaking(a) ->> 'status' <> 'not_in_queue' THEN RAISE EXCEPTION 'BASARISIZ iptal'; END IF;
  IF exists (select 1 from feature_counters where feature = 'early_training') THEN RAISE EXCEPTION 'BASARISIZ kapalıyken sayaç'; END IF;

  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"early_training_v1":true}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  -- Arama + bırakma, sonra arama + eşleşme: süren maç iptal edilemez, antrenman ikinci maç açmaz
  perform find_match(a, da); perform find_match(a, da); perform cancel_matchmaking(a);
  perform find_match(a, da);
  -- Kadro gücü farkı (rastgele başlangıç kartları) beklemeyle aşılır
  update matchmaking_queue set created_at = now() - interval '30 minutes' where user_id = a;
  r := find_match(b, db); v := (r ->> 'match_id')::uuid;
  IF r ->> 'status' <> 'matched' THEN RAISE EXCEPTION 'BASARISIZ eşleşme %', r; END IF;
  IF cancel_matchmaking(a) ->> 'match_id' <> v::text OR start_training_match(a, da) ->> 'match_id' <> v::text THEN RAISE EXCEPTION 'BASARISIZ süren maç'; END IF;
  select count(*) into n from matches where status = 'active' and a in (player1_id, player2_id);
  IF n <> 1 THEN RAISE EXCEPTION 'BASARISIZ % süren maç', n; END IF;
  perform surrender_match(a, v);
  -- Aramadan antrenmana tek adımda geçiş; hazırlık ekranından antrenman sayılmaz
  perform find_match(a, da);
  r := start_training_match(a, da);
  IF r ->> 'mode' <> 'training' OR exists (select 1 from matchmaking_queue where user_id = a) THEN RAISE EXCEPTION 'BASARISIZ geçiş %', r; END IF;
  perform surrender_match(a, (r ->> 'match_id')::uuid);
  r := start_training_match(a, da); perform surrender_match(a, (r ->> 'match_id')::uuid);
  IF (select jsonb_object_agg(fc.event, fc.n) from feature_counters fc where feature = 'early_training')
     <> jsonb_build_object(g || '_search', 3, g || '_left', 1, g || '_matched', 1, g || '_training', 1) THEN
    RAISE EXCEPTION 'BASARISIZ sayaç %', (select jsonb_object_agg(fc.event, fc.n) from feature_counters fc where feature = 'early_training'); END IF;

  -- Gruplar dengeli ve sabit
  select count(*) filter (where early_training_arm(md5(i::text)::uuid) = 'early') into n from generate_series(1, 4000) i;
  IF n not between 1850 and 2150 THEN RAISE EXCEPTION 'BASARISIZ grup dağılımı %', n; END IF;
END
$test$;
ROLLBACK;
