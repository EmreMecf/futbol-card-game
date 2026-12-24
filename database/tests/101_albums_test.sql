-- 101: albümler — kapalı, kimlik esaslı ilerleme, eski sahiplik, kaynaklar, vitrin, hesap silme.
BEGIN;
-- 110 V2'yi açar; bu test kapalı hâlden başlar
INSERT INTO economy_config_versions (kind, version, payload, note)
SELECT 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"arena_hub_v1": false, "daily_match_v1": false,
  "match_series_v1": false, "weekend_cup_v1": false, "clubs_v1": false, "albums_v1": false, "friend_rematch_v1": false,
  "academy_v2": false, "turning_point_v1": false}'::jsonb, 'test: V2 kapali'
FROM economy_config_versions WHERE kind = 'feature_flags';
DO $test$
DECLARE
  a uuid; b uuid; s jsonb; v_hata text; r record; k uuid[]; v uuid; n int;
BEGIN
  insert into users(email, password_hash, username) values ('t101a@test.local', 'x', 't101_a') returning id into a;
  insert into users(email, password_hash, username) values ('t101b@test.local', 'x', 't101_b') returning id into b;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"albums_v1":false,"economy_v2_enabled":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  IF album_state(a) <> '{"open": false}'::jsonb THEN RAISE EXCEPTION 'BASARISIZ kapalı'; END IF;
  BEGIN perform showcase_save(a, '{}'); RAISE EXCEPTION 'BASARISIZ kapalıyken kaydetti';
  EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE 'album_closed:%' THEN RAISE; END IF; END;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"albums_v1":true}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';

  -- Üç set, altışar farklı oyuncu, mevki doğru, yalnız bronz ve gümüş
  select count(*) as adet, count(distinct c.id) as farkli,
         bool_and(c.position::text = (array['GK','MID','FWD'])[x.set_no] and c.tier in ('bronze','silver') and c.is_active) as dogru
    into r from album_catalog() x join cards c on c.slug = x.slug;
  IF r.adet <> 18 OR r.farkli <> 18 OR NOT r.dogru THEN RAISE EXCEPTION 'BASARISIZ katalog %', r; END IF;
  s := album_state(a);
  IF jsonb_path_query_array(s, '$.sets[*].total') <> '[6, 6, 6]' OR jsonb_path_query_array(s, '$.sets[*].done') <> '[0, 0, 0]' THEN
    RAISE EXCEPTION 'BASARISIZ boş albüm %', s -> 'sets'; END IF;

  select array_agg(c.id order by c.power) into k from album_catalog() x join cards c on c.slug = x.slug where x.set_no = 1;
  -- Kopya ve seviye fazladan ilerleme sağlamaz
  insert into user_cards(owner_id, card_id) values (a, k[1]), (a, k[1]), (a, k[1]);
  insert into player_progress(user_id, card_id, level, copies) values (a, k[1], 9, 50);
  IF (album_state(a) #>> '{sets,0,done}')::int <> 1 THEN RAISE EXCEPTION 'BASARISIZ kopya/seviye'; END IF;

  -- Eski sahiplik: ilerleme kaydı, devredilen ve görevde eritilen kart sayılır; kazanan taraf yalnız eldekini sayar
  insert into player_progress(user_id, card_id) values (a, k[2]);
  insert into user_cards(owner_id, card_id) values (b, k[3]) returning id into v;
  insert into card_transfers(user_card_id, card_id, from_user_id, to_user_id) values (v, k[3], a, b);
  insert into sbc_completions(user_id, challenge_id, burned_card_ids, burned_summary)
    select a, id, '{}', jsonb_build_array(jsonb_build_object('card_id', k[4])) from sbc_challenges limit 1;
  IF (album_state(a) #>> '{sets,0,done}')::int <> 4 OR (album_state(b) #>> '{sets,0,done}')::int <> 1 THEN
    RAISE EXCEPTION 'BASARISIZ eski sahiplik'; END IF;
  insert into user_cards(owner_id, card_id) select a, x from unnest(k[5:6]) x;
  IF (album_state(a) #>> '{sets,0,done}')::int <> 6 OR (album_state(a) #>> '{sets,1,done}')::int <> 0 THEN RAISE EXCEPTION 'BASARISIZ tam set'; END IF;
  -- Kart elden çıkınca albüm geri gitmez (görev eritmesinin yolu: ilerleme kaydı + özet)
  delete from user_cards where owner_id = a and card_id = k[1];
  IF (album_state(a) #>> '{sets,0,done}')::int <> 6 THEN RAISE EXCEPTION 'BASARISIZ geri gitti'; END IF;
  -- Katalogdan kaldırılan, alınmamış oyuncu istenmez; alınmış olan kalır
  update cards set is_active = false where id = k[2];
  IF (album_state(a) #>> '{sets,0,total}')::int <> 6 OR (album_state(b) #>> '{sets,0,total}')::int <> 5 THEN RAISE EXCEPTION 'BASARISIZ kaldırılan kart'; END IF;

  -- Kaynaklar canlı ayardan
  s := album_state(a) -> 'sources';
  IF s #> '{bronze,chests}' <> '["bronze", "silver", "gold"]' OR s #> '{silver,chests}' <> '["bronze", "silver", "gold", "legend"]'
     OR jsonb_array_length(s #> '{bronze,packs}') <> 3 OR s #> '{bronze,sbc}' <> 'true' THEN RAISE EXCEPTION 'BASARISIZ kaynak %', s; END IF;
  update pack_types set is_purchasable = false where slug <> 'standard';
  update sbc_challenges set is_active = false;
  insert into economy_config_versions(kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"economy_v2_enabled":false}'::jsonb, 'test'
    from economy_config_versions where kind = 'feature_flags';
  s := album_state(a) #> '{sources,bronze}';
  IF s -> 'chests' <> '[]' OR jsonb_array_length(s -> 'packs') <> 1 OR s -> 'sbc' <> 'false' THEN RAISE EXCEPTION 'BASARISIZ kapalı kaynak %', s; END IF;

  -- Vitrin: sıra korunur, değişir, sınırlar
  perform showcase_save(a, array[k[6], k[5]]);
  IF jsonb_path_query_array(profile_showcase(a), '$[*].card_id') <> jsonb_build_array(k[6], k[5]) THEN RAISE EXCEPTION 'BASARISIZ vitrin sırası'; END IF;
  FOR r IN select * from (values (array[k[5], k[5]], 'showcase_duplicate'), (array[k[1]], 'card_not_owned'),
                                 (array[k[5], k[6], k[1], k[2]], 'showcase_too_many')) t(ids, kod) LOOP
    BEGIN perform showcase_save(a, r.ids); RAISE EXCEPTION 'BASARISIZ kabul edildi %', r.kod;
    EXCEPTION WHEN raise_exception THEN GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT; IF v_hata NOT LIKE r.kod || ':%' THEN RAISE; END IF; END;
  END LOOP;
  IF jsonb_array_length(profile_showcase(a)) <> 2 THEN RAISE EXCEPTION 'BASARISIZ ret vitrini bozdu'; END IF;
  -- Elden çıkan kart vitrinde görünmez
  insert into card_transfers(user_card_id, card_id, from_user_id, to_user_id) select id, card_id, a, b from user_cards where owner_id = a and card_id = k[6];
  delete from user_cards where owner_id = a and card_id = k[6];
  IF jsonb_path_query_array(profile_showcase(a), '$[*].card_id') <> jsonb_build_array(k[5]) THEN RAISE EXCEPTION 'BASARISIZ elden çıkan kart'; END IF;
  perform album_open(a);
  n := (select fc.n from feature_counters fc where fc.feature = 'albums' and fc.event = 'opened_sets_1');
  IF n IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'BASARISIZ sayaç %', n; END IF;
  perform showcase_save(a, '{}');
  IF profile_showcase(a) <> '[]' THEN RAISE EXCEPTION 'BASARISIZ vitrin boşaltma'; END IF;

  -- Hesap silme vitrini de siler
  perform showcase_save(a, array[k[5]]);
  perform delete_account(a);
  IF exists (select 1 from user_showcase where user_id = a) THEN RAISE EXCEPTION 'BASARISIZ hesap silme'; END IF;
END
$test$;
ROLLBACK;
