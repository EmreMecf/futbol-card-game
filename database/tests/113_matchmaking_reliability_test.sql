-- 113: iptal edilen arama kuyruğa dönmez; enerjisiz ya da maçtaki kayıt rakip seçilmez; gerçek oyuncu önce gelir.
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin
  if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if;
end $$;
create function pg_temp.oyuncu(p_ad text, p_mmr int) returns uuid language plpgsql as $$
declare u uuid;
begin
  insert into users (email, password_hash, username, mmr) values (p_ad || '@test.local', 'x', p_ad, p_mmr) returning id into u;
  perform grant_starter_pack(u);
  return u;
end $$;
create function pg_temp.deste(p_u uuid) returns uuid language sql as $$ select id from decks where owner_id = p_u and is_active $$;
-- Kayıt p_sn saniyedir bekliyor, son yoklaması şimdi
create function pg_temp.bekledi(p_u uuid, p_sn numeric) returns void language sql as $$
  update matchmaking_queue set created_at = now() - make_interval(secs => p_sn), updated_at = now() where user_id = p_u $$;
create function pg_temp.bitir() returns void language sql as $$
  update matches set status = 'cancelled' where status = 'active';
  update user_cards set locked_match_id = null where locked_match_id is not null;
  delete from matchmaking_queue $$;

insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', 990, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true,
  "duel_v4": true, "card_level_power": true, "bots_v1": true, "training_mode": true, "match_energy": true}'::jsonb, 'test 113';

do $$
declare
  a uuid := pg_temp.oyuncu('ml_a', 1000); b uuid := pg_temp.oyuncu('ml_b', 1000);
  s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid(); r json; m uuid; v_mod text; i int; n int;
begin
  -- iptal edilen arama
  r := matchmaking_search(a, pg_temp.deste(a), '{}', s1);
  perform pg_temp.ok('arama kuyrukta', r ->> 'status' = 'queued');
  perform matchmaking_cancel(a, s1);
  r := matchmaking_search(a, pg_temp.deste(a), '{}', s1);
  perform pg_temp.ok('iptalden sonra gelen eski istek kuyruğa girmez', r ->> 'status' = 'cancelled'
    and not exists (select 1 from matchmaking_queue where user_id = a));
  r := matchmaking_search(b, pg_temp.deste(b), '{}', gen_random_uuid());
  perform pg_temp.ok('hayalet maç yok', r ->> 'status' = 'queued');
  update matchmaking_queue set deck_power = null; -- kadro gücü farkı bu testin konusu değil
  r := matchmaking_search(a, pg_temp.deste(a), '{}', s2);
  perform pg_temp.ok('yeni arama çalışır, gerçek rakiple eşleşir', r ->> 'status' = 'matched');
  m := (r ->> 'match_id')::uuid;
  r := matchmaking_cancel(a, s2);
  perform pg_temp.ok('kesinleşen eşleşme iptal edilemez, maça döner', (r ->> 'match_id')::uuid = m);
  r := matchmaking_search(a, pg_temp.deste(a), '{}', s2);
  perform pg_temp.ok('iptal kimliği maça dönüşü engellemez', r ->> 'status' = 'in_match');

  -- enerji
  insert into match_energy (user_id, energy, refill_anchor) values (a, 0, now()), (b, 0, now())
    on conflict (user_id) do update set energy = 0, refill_anchor = now();
  r := find_match_or_bot(a, pg_temp.deste(a), '{}');
  perform pg_temp.ok('sıfır enerjiyle süren maça dönülür', (r ->> 'match_id')::uuid = m);
  perform pg_temp.bitir();
  insert into matchmaking_queue (user_id, deck_id, mmr, status) values (b, pg_temp.deste(b), 1000, 'searching');
  update match_energy set energy = 10 where user_id = a;
  r := find_match_or_bot(a, pg_temp.deste(a), '{}');
  perform pg_temp.ok('enerjisiz oyuncunun kaydı rakip olmaz', r ->> 'status' = 'queued' and not exists (select 1 from matchmaking_queue where user_id = b));
  update match_energy set energy = 10 where user_id = b;

  -- maçtaki oyuncunun kalmış kaydı
  perform pg_temp.bitir();
  r := start_training_match(b, pg_temp.deste(b));
  insert into matchmaking_queue (user_id, deck_id, mmr, status) values (b, pg_temp.deste(b), 1000, 'searching');
  r := find_match_or_bot(a, pg_temp.deste(a), '{}');
  perform pg_temp.ok('maçtaki oyuncu ikinci maça çekilmez', r ->> 'status' = 'queued'
    and (select count(*) from matches where status = 'active' and b in (player1_id, player2_id)) = 1);

  -- gerçek oyuncu 31. saniyede gelirse bot değil o seçilir; 32'de bile önce gerçek oyuncu
  foreach n in array array[31, 32, 45] loop
    perform pg_temp.bitir();
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    r := find_match_or_bot(b, pg_temp.deste(b), '{}');
    perform pg_temp.bitir();
    r := find_match_or_bot(a, pg_temp.deste(a), '{}'); perform pg_temp.bekledi(a, n);
    insert into matchmaking_queue (user_id, deck_id, mmr, deck_power, status) values (b, pg_temp.deste(b), 1000, deck_power(pg_temp.deste(a)), 'searching');
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    perform pg_temp.ok(n || '. saniyede gerçek oyuncu önce', (select b in (player1_id, player2_id) from matches where id = (r ->> 'match_id')::uuid));
  end loop;

  -- bot eşiği tam sınırda: eşikten önce yok, eşikte var
  for i in 1..8 loop
    perform pg_temp.bitir();
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    update matchmaking_queue set created_at = now() - make_interval(secs => i * 0.001) where user_id = a;
    n := _rival_wait_seconds(a, (select created_at from matchmaking_queue where user_id = a));
    perform pg_temp.ok('eşik 11-18 arasında', n between 11 and 18);
  end loop;
  for i in 11..18 loop
    perform pg_temp.bitir();
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    -- Bekleme eşiği tam i olan bir başlangıç zamanı bul
    update matchmaking_queue set created_at = (select t from (select now() - make_interval(secs => i - 0.5) - make_interval(secs => g * 0.0001) as t from generate_series(1, 2000) g) z
      where _rival_wait_seconds(a, t) = i limit 1) where user_id = a;
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    perform pg_temp.ok('eşik ' || i || ': yarım saniye önce bot yok', r ->> 'status' = 'queued');
    update matchmaking_queue set created_at = (select t from (select now() - make_interval(secs => i + 0.2) - make_interval(secs => g * 0.0001) as t from generate_series(1, 2000) g) z
      where _rival_wait_seconds(a, t) = i limit 1) where user_id = a;
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    perform pg_temp.ok('eşik ' || i || ': bot geldi', r ->> 'status' = 'matched');
  end loop;

  -- uzak puan: 'combined' ve 'mmr' süre dolunca zorla eşleştirmez, 32. saniyede bot gelir
  perform pg_temp.bitir();
  if matchmaking_mode() = 'combined' then
    update users set mmr = 3000 where id = b;
    r := find_match_or_bot(b, pg_temp.deste(b), '{}');
    r := find_match_or_bot(a, pg_temp.deste(a), '{}'); perform pg_temp.bekledi(a, 31.5);
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    perform pg_temp.ok('uzak rakiple 31. saniyede zorla eşleşme yok', r ->> 'status' = 'queued');
    perform pg_temp.bekledi(a, 32.5);
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    perform pg_temp.ok('32. saniyede bot', (select exists (select 1 from match_bot_level where match_id = (r ->> 'match_id')::uuid)));
  end if;

  -- kart transferli kurallarda bot yok
  perform pg_temp.bitir();
  insert into economy_config_versions (kind, version, payload, note)
  select 'feature_flags', 991, economy_config('feature_flags') || '{"economy_v2_enabled": false, "ranked_rewards_v2": false, "duel_v4": false, "card_level_power": false}'::jsonb, 'test 113';
  if rules_card_transfer(current_rules_version()) then
    r := find_match_or_bot(a, pg_temp.deste(a), '{}'); perform pg_temp.bekledi(a, 60);
    r := find_match_or_bot(a, pg_temp.deste(a), '{}');
    perform pg_temp.ok('transferli kuralda bot yok', r ->> 'status' = 'queued');
  else raise exception 'TEST BASARISIZ: transferli kural hazırlanamadı';
  end if;
end $$;
rollback;
