-- V2 kabul: beraberlik, gece yarısını geçen maçın kadrosu, kulüp katkısının kapsamı, vitrinde kopya (GERİ ALINIR)
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin
  if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if;
end $$;
create function pg_temp.berabere(p_match uuid) returns void language sql as $$
  update matches set status = 'finished', is_draw = true, winner_id = null, loser_id = null, finished_at = now() where id = p_match;
  update user_cards set locked_match_id = null where locked_match_id = p_match $$;
create function pg_temp.bot(p_match uuid, p_ben uuid) returns uuid language sql as $$
  select case when player1_id = p_ben then player2_id else player1_id end from matches where id = p_match $$;
create function pg_temp.el(p_match uuid, p uuid) returns uuid[] language sql as $$
  select array_agg(card_id order by card_id) from match_hands where match_id = p_match and user_id = p $$;
create function pg_temp.mac(p1 uuid, p2 uuid, p_mod text, p_tur int default 3, p_etkinlik text default null) returns uuid language plpgsql as $$
declare v uuid;
begin
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, mode) values (p1, p2, p1, p1, now(), p_mod) returning id into v;
  insert into match_rounds (match_id, round_number) select v, g from generate_series(1, p_tur) g;
  if p_etkinlik = 'daily' then insert into daily_match_plays (match_id, user_id, day) values (v, p1, _tr_day(now())); end if;
  if p_etkinlik = 'series' then insert into match_series_plays (match_id, user_id, week, slot) values (v, p1, date '2020-01-06', 1); end if;
  if p_etkinlik = 'cup' then insert into weekend_cup_runs (user_id, weekend) values (p1, date '2020-01-04'); insert into weekend_cup_matches (match_id, user_id, weekend, stage) values (v, p1, date '2020-01-04', 1); end if;
  update matches set status = 'finished', winner_id = p1, loser_id = p2, finished_at = now() where id = v;
  return v;
end $$;

insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true, "duel_v4": true, "card_level_power": true,
  "daily_match_v1": true, "match_series_v1": true, "weekend_cup_v1": true, "clubs_v1": true, "albums_v1": true}'::jsonb, 'test'
from economy_config_versions where kind = 'feature_flags';

do $$
declare
  a uuid := (select id from users where username = 'dbtest_1'); b uuid := (select id from users where username = 'dbtest_2');
  v uuid; v2 uuid; s jsonb; n int; k uuid; x uuid; r record; v_bot uuid := (select user_id from bot_rivals limit 1); v_el uuid[];
begin
  delete from matchmaking_queue;
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, b, a, a, now(), 'finished', a, b, now());

  -- Beraberlik: gün kazanılmaz, altın verilmez, ücretsiz tekrar oynanır
  select coins into n from users where id = a;
  v := (daily_match_start(a, '2027-01-04 10:00+03') ->> 'match_id')::uuid;
  perform pg_temp.berabere(v);
  s := daily_match_state(a, '2027-01-04 11:00+03');
  perform pg_temp.ok('günün maçında beraberlik ' || s::text, s ->> 'won_today' = 'false' and s ->> 'match_id' is null and s ->> 'reward_status' = 'open'
    and (select coins from users where id = a) = n);

  -- Gece yarısını geçen maç: eski kadro ve kural kalır, yeni günün sayfası yeni kadroyu gösterir
  v := (daily_match_start(a, '2027-01-04 23:59:59+03') ->> 'match_id')::uuid; v_el := pg_temp.el(v, a);
  s := daily_match_state(a, '2027-01-05 00:00:00+03');
  perform pg_temp.ok('yeni gün başladı', s ->> 'day' = '2027-01-05' and s ->> 'mode' = 'full_energy' and s ->> 'won_today' = 'false');
  perform pg_temp.ok('eski maçın eli değişmedi', pg_temp.el(v, a) = v_el and v_el <>
    (select array_agg(c.id order by c.id) from jsonb_array_elements(s -> 'cards') y join cards c on c.slug = y ->> 'slug'));
  perform surrender_match(pg_temp.bot(v, a), v);
  perform pg_temp.ok('galibiyet eski güne yazıldı', (select day from daily_match_plays where match_id = v) = '2027-01-04'
    and daily_match_state(a, '2027-01-05 00:01+03') ->> 'won_today' = 'false' and daily_match_state(a, '2027-01-04 23:59:59+03') ->> 'won_today' = 'true');
  v2 := (daily_match_start(a, '2027-01-05 00:01+03') ->> 'match_id')::uuid;
  perform pg_temp.ok('yeni günün maçı yeni kadroyla', v2 <> v and pg_temp.el(v2, a) =
    (select array_agg(c.id order by c.id) from jsonb_array_elements(s -> 'cards') y join cards c on c.slug = y ->> 'slug'));
  perform surrender_match(a, v2);

  -- Kupa: beraberlikte bölüm geçilmez, ücretsiz tekrar aynı bölümü açar
  v := (weekend_cup_start(a, '2027-01-09 10:00+03') ->> 'match_id')::uuid; perform pg_temp.berabere(v);
  perform pg_temp.ok('kupada beraberlik', weekend_cup_state(a, '2027-01-09 11:00+03') ->> 'stage_won' = '0');
  v := (weekend_cup_start(a, '2027-01-09 11:00+03') ->> 'match_id')::uuid;
  perform pg_temp.ok('kupada tekrar aynı bölüm', (select stage from weekend_cup_matches where match_id = v) = 1);
  perform surrender_match(a, v);

  -- Kulüp katkısı: bugünkü kapsam. Özel etkinliklerin sayılması ÜRÜN KARARIDIR; değişirse bu tablo değişir.
  insert into clubs (id, name_first, name_second, captain_id) values (gen_random_uuid(), 'red', 'wolves', a) returning id into k;
  insert into club_members (club_id, user_id) values (k, a);
  for r in select * from (values ('dereceli insan', b, 'ranked', 3, null, 1), ('dereceli bot', v_bot, 'ranked', 3, null, 1), ('antrenman', v_bot, 'training', 3, null, 1),
      ('günün maçı', v_bot, 'training', 3, 'daily', 1), ('seri', v_bot, 'training', 3, 'series', 1), ('kupa', v_bot, 'training', 3, 'cup', 1),
      ('dostluk', b, 'friendly', 3, null, 0), ('iki turluk', b, 'ranked', 2, null, 0)) t(ad, rakip, mode, tur, etkinlik, beklenen) loop
    v := pg_temp.mac(a, r.rakip, r.mode, r.tur, r.etkinlik);
    perform pg_temp.ok('kulüp katkısı: ' || r.ad, (select count(*) from club_contributions where match_id = v and user_id = a) = r.beklenen);
  end loop;

  -- Vitrin: bir kopya gidince öteki kopya vitrini korur, son kopya gidince düşer
  select id into k from cards where is_active limit 1; delete from user_cards where owner_id = b and card_id = k and locked_match_id is null
    and not exists (select 1 from deck_cards d where d.user_card_id = user_cards.id);
  insert into users (email, password_hash, username) values ('t118@test.local', 'x', 't118') returning id into x;
  insert into user_cards (owner_id, card_id) values (x, k), (x, k);
  perform showcase_save(x, array[k]);
  delete from user_cards where id = (select id from user_cards where owner_id = x limit 1);
  perform pg_temp.ok('öteki kopya vitrinde', jsonb_array_length(profile_showcase(x)) = 1);
  delete from user_cards where owner_id = x;
  perform pg_temp.ok('son kopya vitrinden düştü', profile_showcase(x) = '[]');
end $$;
rollback;
