-- 098: Kaptanın Hamlesi. Sorular gerçek kurallarla, gün sınırı açık saatlerle denenir.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  v uuid; s jsonb; r jsonb; q captain_questions%rowtype; i int; d date; n int; best int; hata text;
  gece timestamptz := '2027-03-10 20:59:30+00'; -- Türkiye 23:59:30
  sabah timestamptz := '2027-03-10 21:00:30+00'; -- Türkiye 00:00:30, ertesi gün
  dogru record; yanlis record;
BEGIN
  delete from matches where player1_id = a or player2_id = a;
  -- SORULAR: her birinin tek anlamlı bir öğrettiği var
  IF (select count(*) from captain_questions) <> 14 THEN RAISE EXCEPTION 'BASARISIZ soru sayısı'; END IF;
  FOR q IN select * from captain_questions LOOP
    select max(result), count(*) into best, n from captain_moves(q.no);
    IF best <> (case when q.theme = 'save_the_draw' then 0 else 1 end) THEN RAISE EXCEPTION 'BASARISIZ soru % en iyi sonuç %', q.no, best; END IF;
    IF (select count(*) from captain_moves(q.no) where result = best) * 2 > n THEN RAISE EXCEPTION 'BASARISIZ soru % fazla kolay', q.no; END IF;
    -- En güçlü kartı taktiksiz oynamak hiçbir soruda doğru değil
    IF (select result from captain_moves(q.no) where tactic = 'none' order by my_power desc limit 1) = best THEN
      RAISE EXCEPTION 'BASARISIZ soru % düşünmeden çözülüyor', q.no; END IF;
    -- Konu, çözümün gerçekten yaptığı iş
    IF (case q.theme
      when 'press_breaks_wall' then q.opp_tactic = 'defensive_wall' and not exists (select 1 from captain_moves(q.no) where result = best and tactic <> 'high_press')
      when 'press_raw_power' then q.opp_tactic = 'none' and not exists (select 1 from captain_moves(q.no) where result = best and tactic <> 'high_press')
      when 'counter_catches_press' then q.opp_tactic = 'high_press' and not exists (select 1 from captain_moves(q.no) where result = best and tactic <> 'counter_attack')
      when 'wall_stops_counter' then q.opp_tactic = 'counter_attack' and not exists (select 1 from captain_moves(q.no) where result = best and tactic <> 'defensive_wall')
      when 'wall_when_defending' then not q.am_lead and not exists (select 1 from captain_moves(q.no) where result = best and tactic <> 'defensive_wall')
      when 'save_the_draw' then best = 0
      when 'legend_beats_power' then not exists (select 1 from captain_moves(q.no) m where result = best and q.hand -> m.card ->> 'tier' <> 'legend')
      when 'legend_duel' then q.opp_tier = 'legend' and not exists (select 1 from captain_moves(q.no) m where result = best and q.hand -> m.card ->> 'tier' <> 'legend')
      else false end) is not true THEN RAISE EXCEPTION 'BASARISIZ soru % konusu %', q.no, q.theme; END IF;
  END LOOP;
  -- Ardışık 14 gün 14 farklı soru; eski tarih de geçerli
  IF (select count(distinct captain_question_for(date '2026-12-25' + g)) from generate_series(0, 13) g) <> 14
     OR captain_question_for(date '2025-12-31') <> 13 THEN RAISE EXCEPTION 'BASARISIZ gün sırası'; END IF;

  -- Anahtar kapalı, sonra maçı olmayan oyuncu
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"captain_daily_v1":false}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  v := _create_match(a, (select id from decks where owner_id = a and is_active), '{}', b, (select id from decks where owner_id = b and is_active), '{}');
  perform surrender_match(b, v);
  IF captain_state(a) <> '{"open": false}' OR captain_start(a) <> '{"open": false}' THEN RAISE EXCEPTION 'BASARISIZ kapalı anahtar'; END IF;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"captain_daily_v1":true}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  update matches set mode = 'tutorial' where id = v;
  IF (captain_start(a, gece) ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ öğretici maçı yetti'; END IF;
  update matches set mode = 'training' where id = v;
  IF (captain_state(gen_random_uuid()) ->> 'open')::boolean OR (captain_state(null) ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ yabancı'; END IF;
  IF exists (select 1 from captain_attempts) THEN RAISE EXCEPTION 'BASARISIZ erken kayıt'; END IF;

  -- Başlama: gün Türkiye günü, iki oyuncuya aynı soru, tekrar açmak kaydı bozmaz
  s := captain_start(a, gece);
  IF s ->> 'day' <> '2027-03-10' OR s -> 'question' <> captain_start(b, gece) -> 'question' OR captain_start(a, gece) <> s
     OR (select count(*) from captain_attempts where user_id = a) <> 1 THEN RAISE EXCEPTION 'BASARISIZ başlama %', s; END IF;
  IF s::text ~ 'correct": true|solution' THEN RAISE EXCEPTION 'BASARISIZ çözüm sızdı'; END IF;
  select * into dogru from captain_moves(captain_question_for('2027-03-10')) order by result desc limit 1;
  select * into yanlis from captain_moves(captain_question_for('2027-03-10')) order by result limit 1;

  -- Geçersiz istekler yazmaz
  FOR i IN 1..5 LOOP
    BEGIN
      hata := null;
      CASE i
        WHEN 1 THEN perform captain_answer(a, '2027-03-10', 9, 'none', false, gece);
        WHEN 2 THEN perform captain_answer(a, '2027-03-10', 0, 'uydurma', false, gece);
        WHEN 3 THEN perform captain_answer(a, '2027-03-11', 0, 'none', false, gece);
        WHEN 4 THEN perform captain_answer(a, null, 0, 'none', false, gece);
        WHEN 5 THEN perform captain_answer(a, '2027-03-10', 0, 'none', false, gece + interval '2 days');
      END CASE;
    EXCEPTION WHEN raise_exception THEN hata := sqlerrm;
    END;
    IF hata is null OR hata !~ '^captain_[a-z_]+: ' THEN RAISE EXCEPTION 'BASARISIZ geçersiz istek % %', i, hata; END IF;
  END LOOP;
  IF exists (select 1 from captain_attempts where tries > 0) THEN RAISE EXCEPTION 'BASARISIZ geçersiz istek yazdı'; END IF;

  -- GECE YARISI: 23:59:30'da başlayan deneme 00:00:30'da yanıtlandı -> eski güne yazılır, yeni gün boş kalır
  r := captain_answer(a, '2027-03-10', yanlis.card, yanlis.tactic, true, sabah);
  IF (r -> 'answer' ->> 'correct')::boolean OR not (r -> 'answer' ->> 'first')::boolean OR r ->> 'day' <> '2027-03-11'
     OR (r ->> 'answered')::boolean OR (r ->> 'played')::int <> 1 THEN RAISE EXCEPTION 'BASARISIZ gece yarısı %', r; END IF;
  -- Ücretsiz tekrar: ilk yanıt değişmez
  r := captain_answer(a, '2027-03-10', dogru.card, dogru.tactic, false, sabah);
  IF not (r -> 'answer' ->> 'correct')::boolean OR (r -> 'answer' ->> 'first')::boolean OR (r ->> 'played')::int <> 1 OR (r ->> 'first_correct')::int <> 0
     THEN RAISE EXCEPTION 'BASARISIZ tekrar %', r; END IF;
  IF not exists (select 1 from captain_attempts where user_id = a and day = '2027-03-10' and not first_correct and hint_used and tries = 2
                 and first_tactic = yanlis.tactic and solved_at is not null) THEN RAISE EXCEPTION 'BASARISIZ kayıt'; END IF;
  -- Yeni gün, yeni soru
  IF captain_start(a, sabah) -> 'question' = s -> 'question' THEN RAISE EXCEPTION 'BASARISIZ yeni gün sorusu'; END IF;

  -- Kaçırılan günler ilerlemeyi silmez; dizi 7 yanıtta biter, ertesi gün kapanır
  FOREACH i IN ARRAY array[1, 4, 5, 9, 20, 21] LOOP
    d := date '2027-03-10' + i;
    perform captain_start(a, (d + time '12:00') at time zone 'Europe/Istanbul');
    select * into dogru from captain_moves(captain_question_for(d)) order by result desc limit 1;
    r := captain_answer(a, d, dogru.card, dogru.tactic, false, (d + time '12:00') at time zone 'Europe/Istanbul');
  END LOOP;
  IF (r ->> 'played')::int <> 7 OR (r ->> 'first_correct')::int <> 6 OR not (r ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ dizi sonu %', r; END IF;
  IF (captain_start(a, (d + 1 + time '12:00') at time zone 'Europe/Istanbul') ->> 'open')::boolean
     OR (select count(*) from captain_attempts where user_id = a) <> 7 THEN RAISE EXCEPTION 'BASARISIZ sekizinci soru'; END IF;

  -- Sayaçlar: ilk yanıtlar bir kez
  IF (select jsonb_object_agg(fc.event, fc.n) from feature_counters fc where feature = 'captain_daily')
     <> '{"started":8,"answered":7,"first_correct":6,"hint_before_answer":1,"solved_on_retry":1,"series_completed":1}'::jsonb
     THEN RAISE EXCEPTION 'BASARISIZ sayaç %', (select jsonb_object_agg(fc.event, fc.n) from feature_counters fc where feature = 'captain_daily'); END IF;

  -- Ödül yok
  IF exists (select 1 from information_schema.columns where table_name = 'captain_attempts' and column_name ~ 'reward|coin|gem|xp') THEN RAISE EXCEPTION 'BASARISIZ ödül'; END IF;
  -- Yönetim raporu yetki ister
  BEGIN
    hata := null; perform admin_feature_counters(b);
  EXCEPTION WHEN others THEN hata := sqlerrm; END;
  IF hata is null THEN RAISE EXCEPTION 'BASARISIZ yetkisiz rapor'; END IF;
  -- Hesap silinince kayıt gider
  update users set deleted_at = now() where id = a;
  IF exists (select 1 from captain_attempts where user_id = a) THEN RAISE EXCEPTION 'BASARISIZ silme'; END IF;
END
$test$;
ROLLBACK;
