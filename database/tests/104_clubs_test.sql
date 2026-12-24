-- 104: Kulüpler — kapalı, tek kulüp, davet, sınır, kaptan devri, uygun maç, hedef, tek ödül, ban/silme.
BEGIN;
-- 110 V2'yi açar; bu test kapalı hâlden başlar
INSERT INTO economy_config_versions (kind, version, payload, note)
SELECT 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"arena_hub_v1": false, "daily_match_v1": false,
  "match_series_v1": false, "weekend_cup_v1": false, "clubs_v1": false, "albums_v1": false, "friend_rematch_v1": false,
  "academy_v2": false, "turning_point_v1": false}'::jsonb, 'test: V2 kapali'
FROM economy_config_versions WHERE kind = 'feature_flags';
create function pg_temp.kod(p text) returns text language plpgsql as $$
declare v text; begin execute p; return 'OK'; exception when raise_exception then get stacked diagnostics v = message_text; return split_part(v, ':', 1); end $$;
-- Biten maç kurar: tur sayısı, mod, zaman; p_teslim = p1 kart bitmeden teslim oldu
create function pg_temp.mac(p1 uuid, p2 uuid, p_at timestamptz, p_tur int default 3, p_mod text default 'ranked', p_teslim boolean default false) returns uuid
language plpgsql as $$
declare v uuid; uc record;
begin
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, mode) values (p1, p2, p1, p1, now(), p_mod) returning id into v;
  insert into match_rounds(match_id, round_number) select v, g from generate_series(1, p_tur) g;
  if p_teslim then
    select u.id, c.id as card, c.position, c.tier, c.power into uc from user_cards u join cards c on c.id = u.card_id limit 1;
    insert into match_hands(match_id, user_id, user_card_id, card_id, position, tier, power) values (v, p1, uc.id, uc.card, uc.position, uc.tier, uc.power);
  end if;
  update matches set status = 'finished', winner_id = p2, loser_id = p1, finished_at = p_at where id = v;
  return v;
end $$;
DO $test$
DECLARE
  o uuid[]; a uuid; b uuid; c uuid; d uuid; e uuid; x uuid;
  t timestamptz := '2027-01-13 12:00+03';   -- çarşamba
  s jsonb; v uuid; m uuid; n int; i int; k int; v_kulup uuid; v_kulup2 uuid;
BEGIN
  delete from matchmaking_queue;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"clubs_v1":false,"economy_v2_enabled":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  FOR i IN 1..5 LOOP
    insert into users(email, password_hash, username) values ('t104_' || i || '@test.local', 'x', 't104_' || i) returning id into v;
    o := o || v;
  END LOOP;
  a := o[1]; b := o[2]; c := o[3]; d := o[4]; e := o[5];
  insert into friendships(user_low, user_high, requested_by, status) select least(a, y), greatest(a, y), a, 'accepted' from unnest(array[b, c, d]) y;

  -- Kapalı; açıkken de ilk maçtan önce görünmez
  IF club_state(a, t) <> '{"open": false}' OR pg_temp.kod(format('select club_create(%L, ''red'', ''wolves'')', a)) <> 'club_closed' THEN RAISE EXCEPTION 'BASARISIZ kapalı'; END IF;
  perform pg_temp.mac(a, b, t - interval '30 days');
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"clubs_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF (club_state(c, t) ->> 'open')::boolean OR NOT (club_state(a, t) ->> 'open')::boolean THEN RAISE EXCEPTION 'BASARISIZ ilk maç'; END IF;
  perform pg_temp.mac(c, d, t - interval '30 days'); perform pg_temp.mac(e, d, t - interval '30 days');
  IF exists (select 1 from club_contributions) THEN RAISE EXCEPTION 'BASARISIZ kulüpsüz katkı'; END IF;

  -- Kurma: listeden ad, tek kulüp
  IF pg_temp.kod(format('select club_create(%L, ''kufur'', ''wolves'')', a)) <> 'club_name_invalid' THEN RAISE EXCEPTION 'BASARISIZ ad'; END IF;
  s := club_create(a, 'red', 'wolves', t - interval '9 days'); v_kulup := (s #>> '{club,id}')::uuid;
  IF s #> '{club,name}' <> '["red", "wolves"]' OR NOT (s #>> '{club,captain}')::boolean OR s #>> '{club,target}' <> '15' OR jsonb_array_length(s #> '{club,friends}') <> 3 THEN RAISE EXCEPTION 'BASARISIZ kurma %', s; END IF;
  IF pg_temp.kod(format('select club_create(%L, ''red'', ''foxes'')', a)) <> 'club_already_member' OR (select count(*) from clubs) <> 1 THEN RAISE EXCEPTION 'BASARISIZ ikinci kulüp'; END IF;

  -- Davet: yalnız arkadaş, tekrar davet çoğalmaz, süre, ret, engel
  IF pg_temp.kod(format('select club_invite(%L, %L)', a, e)) <> 'club_not_friend' THEN RAISE EXCEPTION 'BASARISIZ yabancı'; END IF;
  perform club_invite(a, b, t - interval '9 days'); perform club_invite(a, b, t - interval '9 days');
  IF jsonb_array_length(club_state(b, t - interval '8 days') -> 'invites') <> 1 THEN RAISE EXCEPTION 'BASARISIZ davet'; END IF;
  select id into v from club_invites where to_id = b;
  IF jsonb_array_length(club_state(b, t) -> 'invites') <> 0 OR pg_temp.kod(format('select club_respond(%L, %L, true, %L)', b, v, t)) <> 'club_invite_gone' THEN RAISE EXCEPTION 'BASARISIZ süresi geçen davet'; END IF;
  IF pg_temp.kod(format('select club_respond(%L, %L, true, %L)', c, v, t - interval '8 days')) <> 'club_invite_gone' THEN RAISE EXCEPTION 'BASARISIZ başkasının daveti'; END IF;
  perform club_invite(a, b, t - interval '1 day'); select id into v from club_invites where to_id = b and status = 'pending';
  perform club_respond(b, v, false, t - interval '1 day');
  IF pg_temp.kod(format('select club_invite(%L, %L, %L)', a, b, t)) <> 'club_invite_wait' THEN RAISE EXCEPTION 'BASARISIZ ret sonrası'; END IF;
  perform club_invite(a, b, t + interval '3 days'); select id into v from club_invites where to_id = b and status = 'pending';
  insert into user_blocks values (b, a);
  IF jsonb_array_length(club_state(b, t) -> 'invites') <> 0 OR pg_temp.kod(format('select club_respond(%L, %L, true, %L)', b, v, t)) <> 'club_invite_gone' THEN RAISE EXCEPTION 'BASARISIZ engel'; END IF;
  delete from user_blocks;
  s := club_respond(b, v, true, t - interval '2 hours'); perform club_respond(b, v, true, t);
  IF jsonb_array_length(s #> '{club,members}') <> 2 OR (s #>> '{club,captain}')::boolean THEN RAISE EXCEPTION 'BASARISIZ katılım %', s; END IF;
  IF pg_temp.kod(format('select club_invite(%L, %L)', a, b)) <> 'club_friend_busy' THEN RAISE EXCEPTION 'BASARISIZ kulüpteki arkadaş'; END IF;

  -- Uygun maç: bir kez; kısa, teslim, dostluk ve otomatik oynanan sayılmaz
  m := pg_temp.mac(a, b, t);
  IF (select count(*) from club_contributions where match_id = m) <> 2 THEN RAISE EXCEPTION 'BASARISIZ katkı'; END IF;
  update matches set status = 'active' where id = m; update matches set status = 'finished' where id = m;
  IF (select count(*) from club_contributions) <> 2 THEN RAISE EXCEPTION 'BASARISIZ iki kez yazıldı'; END IF;
  perform pg_temp.mac(a, e, t, 2); perform pg_temp.mac(a, e, t, 3, 'friendly'); perform pg_temp.mac(a, e, t, 3, 'ranked', true);
  IF (select count(*) from club_contributions) <> 2 THEN RAISE EXCEPTION 'BASARISIZ uygunsuz maç sayıldı'; END IF;
  perform pg_temp.mac(e, a, t, 3, 'training', true);   -- rakip teslim oldu: sayılır
  IF club_state(a, t) #>> '{club,mine}' <> '2' THEN RAISE EXCEPTION 'BASARISIZ rakip teslimi'; END IF;

  -- Hedef: 4 kişi olunca 20; üye çıkarmak düşürmez
  FOREACH x IN ARRAY array[c, d] LOOP
    perform club_invite(a, x, t); select id into v from club_invites where to_id = x and status = 'pending'; perform club_respond(x, v, true, t);
  END LOOP;
  IF club_state(a, t) #>> '{club,target}' <> '20' THEN RAISE EXCEPTION 'BASARISIZ hedef 4 kişi'; END IF;
  IF pg_temp.kod(format('select club_manage(%L, %L, ''remove'')', b, d)) <> 'club_not_captain' THEN RAISE EXCEPTION 'BASARISIZ yetki'; END IF;
  FOR i IN 1..3 LOOP perform pg_temp.mac(d, e, t + interval '1 min'); END LOOP;     -- d: 3 katkı
  perform club_manage(a, d, 'remove', t + interval '2 min');
  IF club_state(a, t + interval '3 min') #>> '{club,target}' <> '20' OR club_state(a, t) #>> '{club,done}' <> '6' THEN RAISE EXCEPTION 'BASARISIZ çıkarma hedefi değiştirdi %', club_state(a, t); END IF;
  -- d başka kulübe girer; eski katkı taşınmaz
  s := club_create(d, 'blue', 'foxes', t + interval '3 min'); v_kulup2 := (s #>> '{club,id}')::uuid;
  IF s #>> '{club,done}' <> '0' THEN RAISE EXCEPTION 'BASARISIZ katkı taşındı'; END IF;

  IF pg_temp.kod(format('select club_claim(%L, %L)', a, t)) <> 'club_no_reward' THEN RAISE EXCEPTION 'BASARISIZ erken ödül'; END IF;
  FOR i IN 1..14 LOOP
    IF (club_state(a, t + interval '1 hour') #>> '{club,reached}')::boolean THEN RAISE EXCEPTION 'BASARISIZ erken ulaştı %', i; END IF;
    perform pg_temp.mac(a, e, t + make_interval(mins => 10 + i));
  END LOOP;
  s := club_state(a, t + interval '1 hour');
  IF NOT (s #>> '{club,reached}')::boolean OR s #>> '{club,done}' <> '20' OR s -> 'rewards' <> '["2027-01-11"]' THEN RAISE EXCEPTION 'BASARISIZ hedef %', s; END IF;
  -- Ulaşıldıktan sonra gelen üye hedefi geri açmaz
  insert into friendships(user_low, user_high, requested_by, status) values (least(a, e), greatest(a, e), a, 'accepted');
  perform club_invite(a, e, t + interval '1 hour'); select id into v from club_invites where to_id = e and status = 'pending'; perform club_respond(e, v, true, t + interval '1 hour');
  IF NOT (club_state(a, t + interval '2 hours') #>> '{club,reached}')::boolean OR club_state(a, t + interval '2 hours') #>> '{club,target}' <> '20' THEN RAISE EXCEPTION 'BASARISIZ yeni üye hedefi açtı'; END IF;

  -- Ödül: bir kez; katkısı az olan alamaz; çıkarılan d alır ama ikinci kulüpten tekrar alamaz
  select coins into n from users where id = a;
  s := club_claim(a, t + interval '2 hours');
  IF s ->> 'coins_added' <> '200' OR (s ->> 'coins_after')::int <> n + 200 OR (select coins from users where id = a) <> n + 200 THEN RAISE EXCEPTION 'BASARISIZ ödül'; END IF;
  FOREACH x IN ARRAY array[a, b, c, e] LOOP
    IF pg_temp.kod(format('select club_claim(%L, %L)', x, t + interval '2 hours')) <> 'club_no_reward' THEN RAISE EXCEPTION 'BASARISIZ hak etmeyen ödül %', x; END IF;
  END LOOP;
  perform club_claim(d, t + interval '2 hours');
  FOR i IN 1..15 LOOP perform pg_temp.mac(d, dbt.id, t + interval '3 hours') from (select id from users where username = 'dbtest_1') dbt; END LOOP;
  IF NOT (club_state(d, t + interval '4 hours') #>> '{club,reached}')::boolean OR pg_temp.kod(format('select club_claim(%L, %L)', d, t + interval '4 hours')) <> 'club_no_reward' THEN RAISE EXCEPTION 'BASARISIZ iki kulüpten iki ödül'; END IF;
  IF (select count(*) from economy_ledger where entry_type = 'club_goal') <> 2 THEN RAISE EXCEPTION 'BASARISIZ defter'; END IF;

  -- Hafta sınırı: pazar 23:59 bu hafta, pazartesi 00:00 yeni hafta; önceki haftanın ödülü alınabilir
  IF club_week('2027-01-17 23:59:59+03') <> '2027-01-11' OR club_week('2027-01-18 00:00+03') <> '2027-01-18' THEN RAISE EXCEPTION 'BASARISIZ hafta'; END IF;
  FOR i IN 1..3 LOOP perform pg_temp.mac(b, dbt.id, '2027-01-17 23:00+03') from (select id from users where username = 'dbtest_1') dbt; END LOOP;
  s := club_state(b, '2027-01-18 09:00+03');
  IF s #>> '{club,done}' <> '0' OR s -> 'rewards' <> '["2027-01-11"]' OR s #>> '{club,target}' <> '20' THEN RAISE EXCEPTION 'BASARISIZ yeni hafta %', s; END IF;
  IF club_state(b, '2027-01-25 09:00+03') -> 'rewards' <> '[]' THEN RAISE EXCEPTION 'BASARISIZ iki hafta önceki ödül'; END IF;
  perform club_claim(b, '2027-01-18 09:00+03');

  -- Tebrik: listeden, günde 5; engellenen görünmez
  IF pg_temp.kod(format('select club_cheer(%L, ''serbest metin'')', a)) <> 'club_cheer_invalid' THEN RAISE EXCEPTION 'BASARISIZ tebrik metni'; END IF;
  FOR i IN 1..5 LOOP s := club_cheer(a, 'well_done', t); END LOOP;
  IF s #>> '{club,cheers_left}' <> '0' OR pg_temp.kod(format('select club_cheer(%L, ''thanks'', %L)', a, t)) <> 'club_cheer_limit'
     OR club_state(a, t + interval '1 day') #>> '{club,cheers_left}' <> '5' THEN RAISE EXCEPTION 'BASARISIZ tebrik sınırı'; END IF;
  insert into user_blocks values (b, a);
  IF jsonb_array_length(club_state(b, t) #> '{club,cheers}') <> 0 OR jsonb_array_length(club_state(c, t) #> '{club,cheers}') <> 5 THEN RAISE EXCEPTION 'BASARISIZ engellinin tebriği'; END IF;

  -- Kaptan devri; ayrılan kaptandan en eski üyeye; ban; silme; son üye kapatır
  perform club_manage(a, c, 'transfer', t);
  IF (select captain_id from clubs where id = v_kulup) <> c OR pg_temp.kod(format('select club_manage(%L, %L, ''transfer'')', a, b)) <> 'club_not_captain' THEN RAISE EXCEPTION 'BASARISIZ devir'; END IF;
  perform club_leave(c, t);
  IF (select captain_id from clubs where id = v_kulup) <> a THEN RAISE EXCEPTION 'BASARISIZ ayrılan kaptan'; END IF;
  update users set is_banned = true where id = a;
  IF (select captain_id from clubs where id = v_kulup) <> b OR exists (select 1 from club_members where user_id = a and left_at is null) THEN RAISE EXCEPTION 'BASARISIZ ban'; END IF;
  select count(*) into k from club_contributions where club_id = v_kulup;
  perform delete_account(b);
  IF (select captain_id from clubs where id = v_kulup) <> e OR (select count(*) from club_contributions where club_id = v_kulup) <> k THEN RAISE EXCEPTION 'BASARISIZ silme'; END IF;
  insert into club_invites(club_id, from_id, to_id, expires_at) values (v_kulup, e, c, t + interval '1 day') returning id into v;
  s := club_leave(e, t);
  IF s -> 'club' <> 'null' OR (select closed_at from clubs where id = v_kulup) is null OR (select status from club_invites where id = v) <> 'cancelled' THEN RAISE EXCEPTION 'BASARISIZ kapanış'; END IF;
  IF pg_temp.kod(format('select club_leave(%L)', e)) <> 'club_not_member' THEN RAISE EXCEPTION 'BASARISIZ kulüpsüz ayrılma'; END IF;

  -- Doluluk
  insert into users(email, password_hash, username) select 't104x' || g || '@test.local', 'x', 't104x' || g from generate_series(1, 19) g;
  insert into club_members(club_id, user_id) select v_kulup2, id from users where username like 't104x%';
  insert into friendships(user_low, user_high, requested_by, status) values (least(c, d), greatest(c, d), c, 'accepted') on conflict do nothing;
  IF pg_temp.kod(format('select club_invite(%L, %L)', d, c)) <> 'club_full' THEN RAISE EXCEPTION 'BASARISIZ doluluk'; END IF;

  -- Geri alma: kapatınca görünmez, katkı yazılmaz, veri kalır; yeniden açınca sürer
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"clubs_v1":false}'::jsonb, 'test' from economy_config_versions where kind = 'feature_flags';
  select count(*) into k from club_contributions;
  perform pg_temp.mac(d, a, t);
  IF (club_state(d, t) ->> 'open')::boolean OR (select count(*) from club_contributions) <> k THEN RAISE EXCEPTION 'BASARISIZ kapatma'; END IF;
  IF exists (select 1 from economy_errors where context = 'club_contribution') THEN RAISE EXCEPTION 'BASARISIZ hata kaydı'; END IF;
END;
$test$;
ROLLBACK;
