-- 123: Günün Maçı araması — yavaş ağda süre sıfırlanmaz, kopan oyuncu eşleşmez, gece yarısı kural değişmez.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  t timestamptz := '2027-01-05 10:00+03';
  s uuid; r json; v uuid; v_adim numeric; v_an numeric; v_saat text;
BEGIN
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags')
      || '{"economy_v2_enabled":true,"daily_match_v1":true,"daily_match_pvp_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());
  delete from matchmaking_queue; delete from daily_match_queue;

  -- Yoklama aralığı ne olursa olsun bot 20. saniyeden sonraki ilk yoklamada gelir
  FOREACH v_adim IN ARRAY array[2, 2.2, 4, 6.5, 9] LOOP
    s := gen_random_uuid(); v_an := 0; t := t + interval '10 minutes';
    LOOP
      r := daily_match_search(a, s, t + make_interval(secs => v_an::double precision));
      EXIT WHEN r ->> 'status' <> 'queued' OR v_an > 60;
      v_an := v_an + v_adim;
    END LOOP;
    IF r ->> 'status' <> 'matched' OR v_an < 20 OR v_an >= 20 + v_adim THEN
      RAISE EXCEPTION 'BASARISIZ % sn aralıkla sonuç % (%. sn)', v_adim, r ->> 'status', v_an; END IF;
    perform surrender_match(a, (r ->> 'match_id')::uuid);
  END LOOP;

  -- 7 saniyelik kopma ve uzun kopma: aynı arama kaldığı yerden sürer
  FOREACH v_an IN ARRAY array[7, 90] LOOP
    s := gen_random_uuid(); t := t + interval '10 minutes';
    perform daily_match_search(a, s, t);
    perform daily_match_search(a, s, t + interval '14 seconds');
    -- Arada başka oyuncunun araması bekleyen kaydı silmez
    perform daily_match_search(b, gen_random_uuid(), t + make_interval(secs => 14 + v_an::double precision - 0.5));
    v := get_active_match_id(b);
    IF v IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ kopan oyuncuyla eşleşti'; END IF;
    delete from daily_match_queue where user_id = b;
    r := daily_match_search(a, s, t + make_interval(secs => 14 + v_an::double precision));
    IF r ->> 'status' <> 'matched' THEN RAISE EXCEPTION 'BASARISIZ % sn kopmadan sonra %', v_an, r ->> 'status'; END IF;
    perform surrender_match(a, (r ->> 'match_id')::uuid);
  END LOOP;

  -- Süre dolduğu anda gerçek rakip varsa bot değil o gelir
  t := t + interval '10 minutes'; s := gen_random_uuid();
  perform daily_match_search(a, s, t);
  perform daily_match_search(a, s, t + interval '18 seconds');
  insert into user_blocks (blocker_id, blocked_id) values (b, a);
  perform daily_match_search(b, gen_random_uuid(), t + interval '19 seconds');
  delete from user_blocks where blocker_id = b and blocked_id = a;
  v := (daily_match_search(a, s, t + interval '20 seconds') ->> 'match_id')::uuid;
  IF NOT exists (select 1 from match_players where match_id = v and user_id = b) THEN RAISE EXCEPTION 'BASARISIZ rakip önceliği'; END IF;
  perform surrender_match(a, v);

  -- İptal, ilk istekten önce ulaşırsa geç gelen istek sıraya giremez
  s := gen_random_uuid();
  perform daily_match_cancel(a, s);
  IF daily_match_search(a, s, t + interval '1 minute') ->> 'status' <> 'cancelled' OR get_active_match_id(a) IS NOT NULL THEN
    RAISE EXCEPTION 'BASARISIZ önden giden iptal'; END IF;

  -- Gece yarısı: salı araması çarşambanın kuralıyla sürmez
  FOREACH v_saat IN ARRAY array['23:59:30', '23:59:50', '23:59:59'] LOOP
    s := gen_random_uuid(); t := ('2027-01-05 ' || v_saat || '+03')::timestamptz;
    r := daily_match_search(a, s, t, '2027-01-05');
    IF r ->> 'status' <> 'queued' THEN RAISE EXCEPTION 'BASARISIZ % başlangıç %', v_saat, r; END IF;
    IF v_saat = '23:59:30' THEN
      -- Bot günü bitmeden gelir ve maç o günün maçıdır
      r := daily_match_search(a, s, '2027-01-05 23:59:51+03', '2027-01-05');
      IF r ->> 'status' <> 'matched' OR (select day from daily_match_plays where match_id = (r ->> 'match_id')::uuid) <> '2027-01-05' THEN
        RAISE EXCEPTION 'BASARISIZ gün bitmeden maç %', r; END IF;
      -- Gece yarısını geçen maçın günü ve enerji kuralı değişmez, ödül o güne yazılır
      IF daily_match_state(a, '2027-01-06 00:00:05+03') ->> 'match_id' <> r ->> 'match_id' THEN RAISE EXCEPTION 'BASARISIZ süren maç'; END IF;
      v := (r ->> 'match_id')::uuid;
      perform surrender_match((select player1_id from matches where id = v), v);
      IF NOT (select won and coins = 50 and day = '2027-01-05' from daily_match_plays where match_id = v and user_id = a)
         OR (daily_match_state(a, '2027-01-06 00:00:05+03') ->> 'won_today')::boolean
         OR (select count(*) from economy_ledger where user_id = a and source_type = 'daily_match') <> 1 THEN
        RAISE EXCEPTION 'BASARISIZ ödülün günü'; END IF;
    ELSE
      r := daily_match_search(a, s, '2027-01-06 00:00:00+03', '2027-01-05');
      IF r ->> 'status' <> 'cancelled' OR get_active_match_id(a) IS NOT NULL OR exists (select 1 from daily_match_queue where user_id = a) THEN
        RAISE EXCEPTION 'BASARISIZ % aramasında gün değişti ama %', v_saat, r; END IF;
      -- Aynı arama yeniden sıraya giremez
      IF daily_match_search(a, s, '2027-01-06 00:00:05+03') ->> 'status' <> 'cancelled' THEN RAISE EXCEPTION 'BASARISIZ biten arama'; END IF;
    END IF;
  END LOOP;
  -- Gün bilgisi göndermeyen yapı da eski günün aramasını yeni kuralla sürdürmez
  s := gen_random_uuid();
  perform daily_match_search(a, s, '2027-01-05 23:59:59+03');
  IF daily_match_search(a, s, '2027-01-06 00:00:01+03') ->> 'status' <> 'cancelled' THEN RAISE EXCEPTION 'BASARISIZ günsüz arama'; END IF;
  -- Ekranda dünün kuralı açıkken yeni güne basan oyuncu
  IF daily_match_search(a, gen_random_uuid(), '2027-01-06 00:00:05+03', '2027-01-05') ->> 'status' <> 'cancelled'
     OR daily_match_search(a, gen_random_uuid(), '2027-01-06 00:01:00+03', '2027-01-06') ->> 'status' <> 'queued' THEN
    RAISE EXCEPTION 'BASARISIZ eski ekran'; END IF;
END
$test$;
ROLLBACK;
