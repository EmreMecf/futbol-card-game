-- 095: iptal ve antrenman süren maçı görür, ikinci maç açılmaz.
-- Ayrı bağlantılarla gerçek yarış: scripts/esz-zamanli-yaris-testi.sh
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  da uuid := (select id from decks where owner_id = a and is_active);
  db uuid := (select id from decks where owner_id = b and is_active);
  r json; v text; n int;
BEGIN
  delete from matchmaking_queue;
  update users set mmr = 1000 where id in (a, b);
  delete from user_blocks where blocker_id in (a, b);
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || '{"economy_v2_enabled":true,"ranked_rewards_v2":true,"duel_v4":true,"card_level_power":true,"training_mode":true,"tutorial_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  -- Olağan iptal değişmedi
  IF find_match(a, da) ->> 'status' <> 'queued' OR cancel_matchmaking(a) ->> 'status' <> 'cancelled'
     OR cancel_matchmaking(a) ->> 'status' <> 'not_in_queue' THEN RAISE EXCEPTION 'BASARISIZ iptal'; END IF;
  -- Süren maç varken üç istek de o maçı döner
  perform find_match(a, da);
  -- Kadro gücü farkı (rastgele başlangıç kartları) beklemeyle aşılır
  update matchmaking_queue set created_at = now() - interval '30 minutes' where user_id = a;
  r := find_match(b, db); v := r ->> 'match_id';
  IF r ->> 'status' <> 'matched' THEN RAISE EXCEPTION 'BASARISIZ eşleşme %', r; END IF;
  IF cancel_matchmaking(a) ->> 'match_id' <> v OR start_training_match(a, da) ->> 'match_id' <> v
     OR start_tutorial_match(a, da) ->> 'match_id' <> v THEN RAISE EXCEPTION 'BASARISIZ süren maç'; END IF;
  select count(*) into n from matches where status = 'active' and a in (player1_id, player2_id);
  IF n <> 1 THEN RAISE EXCEPTION 'BASARISIZ % süren maç', n; END IF;
  perform surrender_match(a, v::uuid);
  -- Aramadan antrenmana geçiş kuyruktan çıkarır
  perform find_match(a, da);
  r := start_training_match(a, da);
  IF r ->> 'mode' <> 'training' OR exists (select 1 from matchmaking_queue where user_id = a) THEN RAISE EXCEPTION 'BASARISIZ geçiş %', r; END IF;
END
$test$;
ROLLBACK;
