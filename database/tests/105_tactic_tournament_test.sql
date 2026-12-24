-- 105: Haftalık taktik turnuvası — aynı on pozisyon, tek katılım, ilk yanıt, gizlilik, 800 puan, eşit sıra.
BEGIN;
create function pg_temp.kod(p text) returns text language plpgsql as $$
declare v text; begin execute p; return 'OK'; exception when raise_exception then get stacked diagnostics v = message_text; return split_part(v, ':', 1); end $$;
-- p_dogru: bu kadar soru doğru, kalanı yanlış yanıtlanır
create function pg_temp.oyna(p_user uuid, p_dogru int, p_kac int, p_now timestamptz) returns jsonb language plpgsql as $$
declare w date := club_week(p_now); s int; m record; r jsonb;
begin
  for s in 1..p_kac loop
    select x.* into m from captain_questions q cross join lateral _position_moves(q) x where q.week = w and q.slot = s
      order by case when s <= p_dogru then -x.result else x.result end limit 1;
    r := tactic_tournament_answer(p_user, w, s, m.card, m.tactic, p_now);
  end loop;
  return r;
end $$;
DO $test$
DECLARE
  o uuid[]; a uuid; b uuid; c uuid; d uuid; e uuid; v uuid;
  t timestamptz := '2027-01-13 12:00+03'; w date := '2027-01-11';
  son timestamptz := '2027-01-18 00:00+03';
  s jsonb; r jsonb; q captain_questions%rowtype; m record; n int; g int; v_once text;
BEGIN
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"tactic_tournament_v1":false}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  FOR g IN 1..5 LOOP
    insert into users(email, password_hash, username) values ('t105_' || g || '@test.local', 'x', 't105_' || g) returning id into v; o := o || v;
  END LOOP;
  a := o[1]; b := o[2]; c := o[3]; d := o[4]; e := o[5];
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    select x, y, x, x, now(), 'finished', x, y, now() from (values (a, b), (c, d)) z(x, y);

  -- Kapalı / ilk maçtan önce
  IF tactic_tournament_start(a, t) <> '{"open": false}' OR pg_temp.kod(format('select tactic_tournament_answer(%L,%L,1,0,''none'')', a, w)) <> 'tournament_closed'
     OR pg_temp.kod(format('select tactic_tournament_result(%L)', a)) <> 'tournament_closed' OR exists (select 1 from captain_questions where week is not null)
     THEN RAISE EXCEPTION 'BASARISIZ kapalı'; END IF;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"tactic_tournament_v1":true}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  IF (tactic_tournament_state(e, t) ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ maçsız oyuncu'; END IF;

  -- Üretim: 30 hafta, her biri on geçerli ve farklı pozisyon, sekiz konunun hepsi
  FOR g IN 0..29 LOOP perform tactic_tournament_prepare(w + 7 * g); END LOOP;
  FOR q IN select * from captain_questions where week is not null LOOP
    IF NOT _position_ok(q) THEN RAISE EXCEPTION 'BASARISIZ pozisyon %', to_jsonb(q); END IF;
  END LOOP;
  IF (select count(*) from (select week from captain_questions where week is not null group by week
        having count(*) = 10 and count(distinct slot) = 10 and count(distinct theme) = 8) x) <> 30
     OR (select count(distinct (hand, opp_power, opp_tactic)) from captain_questions where week is not null) <> 300 THEN RAISE EXCEPTION 'BASARISIZ üretim'; END IF;
  -- Doğru kartın yeri belli bir yere yığılmaz
  select count(*) filter (where x.kart = 0) into n from (select (select y.card from _position_moves(z) y order by y.result desc, random() limit 1) as kart
    from captain_questions z where week is not null) x;
  IF n > 240 THEN RAISE EXCEPTION 'BASARISIZ çözüm hep ilk kartta (%/300)', n; END IF;
  -- Tekrar hazırlamak değiştirmez; günlük soru etkilenmez
  v_once := (select md5(string_agg(z::text, '|' order by no)) from captain_questions z);
  perform tactic_tournament_prepare(w);
  IF v_once <> (select md5(string_agg(z::text, '|' order by no)) from captain_questions z) THEN RAISE EXCEPTION 'BASARISIZ sorular değişti'; END IF;
  IF (select max(captain_question_for(date '2027-01-01' + x)) from generate_series(0, 60) x) <> 13 THEN RAISE EXCEPTION 'BASARISIZ günlük soruya karıştı'; END IF;

  -- Herkese aynı soru; konu ve çözüm sızmaz
  s := tactic_tournament_start(a, t);
  IF s -> 'question' <> tactic_tournament_start(b, t) -> 'question' OR s #>> '{question,slot}' <> '1' OR s -> 'question' ? 'theme'
     OR s::text ~ 'correct|score|best|"result"' THEN RAISE EXCEPTION 'BASARISIZ başlangıç %', s; END IF;

  -- Geçersiz istekler yazmaz
  IF pg_temp.kod(format('select tactic_tournament_answer(%L,%L,2,0,''none'',%L)', a, w, t)) <> 'tournament_wrong_slot'
     OR pg_temp.kod(format('select tactic_tournament_answer(%L,%L,1,9,''none'',%L)', a, w, t)) <> 'tournament_invalid_move'
     OR pg_temp.kod(format('select tactic_tournament_answer(%L,%L,1,0,''uydurma'',%L)', a, w, t)) <> 'tournament_invalid_move'
     OR pg_temp.kod(format('select tactic_tournament_answer(%L,%L,11,0,''none'',%L)', a, w, t)) <> 'tournament_wrong_slot'
     OR pg_temp.kod(format('select tactic_tournament_answer(%L,%L,1,0,''none'',%L)', a, w + 7, t)) <> 'tournament_ended'
     OR pg_temp.kod(format('select tactic_tournament_answer(%L,null,1,0,''none'',%L)', a, t)) <> 'tournament_ended'
     OR exists (select 1 from tactic_tournament_answers) THEN RAISE EXCEPTION 'BASARISIZ geçersiz istek'; END IF;

  -- İlk yanıt değişmez: yanlıştan sonra doğru gönderilse de kayıt yanlış kalır
  select * into q from captain_questions where week = w and slot = 1;
  select * into m from _position_moves(q) order by result limit 1;
  r := tactic_tournament_answer(b, w, 1, m.card, m.tactic, t);
  IF NOT (r ->> 'recorded')::boolean OR r #>> '{question,slot}' <> '2' OR r::text ~ 'correct|score' THEN RAISE EXCEPTION 'BASARISIZ yanıt %', r; END IF;
  IF NOT (tactic_tournament_answer(b, w, 1, m.card, m.tactic, t) ->> 'recorded')::boolean THEN RAISE EXCEPTION 'BASARISIZ aynı yanıtın tekrarı'; END IF;
  select * into m from _position_moves(q) order by result desc limit 1;
  IF (tactic_tournament_answer(b, w, 1, m.card, m.tactic, t) ->> 'recorded')::boolean
     OR (select correct from tactic_tournament_answers where user_id = b and slot = 1) THEN RAISE EXCEPTION 'BASARISIZ ikinci yanıt'; END IF;
  -- Kopma sonrası: 2. sorudan sürer
  IF tactic_tournament_start(b, t + interval '3 days') #>> '{question,slot}' <> '2' THEN RAISE EXCEPTION 'BASARISIZ devam'; END IF;

  -- Sekiz doğru tam 800; a ve c eşit, d daha az; b yarım bıraktı (0)
  r := pg_temp.oyna(a, 8, 10, t); perform pg_temp.oyna(c, 8, 10, son - interval '1 second'); perform pg_temp.oyna(d, 5, 7, t);
  IF r ? 'question' OR r ->> 'answered' <> '10' OR r::text ~ 'correct|score' THEN RAISE EXCEPTION 'BASARISIZ bitiş %', r; END IF;
  -- Hafta bitmeden sonuç yok
  r := tactic_tournament_result(a, son - interval '1 second');
  IF r ->> 'week' <> '2027-01-04' OR r -> 'questions' <> '[]' OR r -> 'top' <> '[]' OR r -> 'me' <> 'null' THEN RAISE EXCEPTION 'BASARISIZ erken sonuç %', r; END IF;
  -- Hafta sınırı: geç yanıt reddedilir
  IF pg_temp.kod(format('select tactic_tournament_answer(%L,%L,8,0,''none'',%L)', d, w, son)) <> 'tournament_ended' THEN RAISE EXCEPTION 'BASARISIZ geç yanıt'; END IF;

  r := tactic_tournament_result(a, son);
  IF r #>> '{me,score}' <> '800' OR r #>> '{me,place}' <> '1' OR tactic_tournament_result(c, son) #>> '{me,place}' <> '1'
     OR tactic_tournament_result(d, son) -> 'me' <> '{"place": 3, "score": 500, "answered": 7}'
     OR tactic_tournament_result(b, son) -> 'me' <> '{"place": 4, "score": 0, "answered": 1}' OR r ->> 'players' <> '4' THEN RAISE EXCEPTION 'BASARISIZ sıralama %', r -> 'top'; END IF;
  -- Çözümler doğru ve oyuncunun yanıtı yanında
  IF jsonb_array_length(r -> 'questions') <> 10 OR exists (select 1 from jsonb_array_elements(r -> 'questions') x where not (x #>> '{best,correct}')::boolean or x ->> 'theme' is null)
     OR (select count(*) from jsonb_array_elements(r -> 'questions') x where (x #>> '{mine,correct}')::boolean) <> 8 THEN RAISE EXCEPTION 'BASARISIZ çözüm'; END IF;
  IF tactic_tournament_result(d, son) #> '{questions,9,mine}' <> 'null' THEN RAISE EXCEPTION 'BASARISIZ yanıtsız soru'; END IF;
  -- Yeni hafta yeni sorular
  IF tactic_tournament_start(a, son) #>> '{question,slot}' <> '1' OR (tactic_tournament_state(a, son) ->> 'has_result')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'BASARISIZ yeni hafta'; END IF;

  -- Askıdaki ve silinen hesap listede yok
  update users set is_banned = true where id = c;
  IF tactic_tournament_result(d, son) #>> '{me,place}' <> '2' THEN RAISE EXCEPTION 'BASARISIZ askıdaki hesap'; END IF;
  perform delete_account(d);
  IF exists (select 1 from tactic_tournament_answers where user_id = d) THEN RAISE EXCEPTION 'BASARISIZ silme'; END IF;
  -- Ödül yok; sayaç bir kez
  IF exists (select 1 from economy_ledger where user_id = any(o)) OR (select jsonb_object_agg(event, fc.n) from feature_counters fc where feature = 'tactic_tournament') <> '{"started": 4, "finished": 2}' THEN RAISE EXCEPTION 'BASARISIZ sayaç/ödül'; END IF;
  -- Geri alma: veri kalır
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"tactic_tournament_v1":false}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  IF (tactic_tournament_state(a, son) ->> 'open')::boolean OR NOT exists (select 1 from tactic_tournament_answers) THEN RAISE EXCEPTION 'BASARISIZ geri alma'; END IF;
END;
$test$;
ROLLBACK;
