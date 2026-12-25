-- 108: rakip bulunamayınca gelen botlar (GERİ ALINIR)
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin
  if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if;
  raise notice 'OK  %', p_ad;
end $$;
create function pg_temp.oyuncu(p_ad text) returns uuid language plpgsql as $$
declare u uuid;
begin
  insert into users (email, password_hash, username) values (p_ad || '@test.local', 'x', p_ad) returning id into u;
  perform grant_starter_pack(u);
  return u;
end $$;
create function pg_temp.ara(p_u uuid, p_sn int) returns json language plpgsql as $$
begin
  update matchmaking_queue set created_at = now() - make_interval(secs => p_sn), updated_at = now() where user_id = p_u;
  return find_match_or_bot(p_u, (select id from decks where owner_id = p_u and is_active), '{}');
end $$;
-- s: G = galibiyet, M = mağlubiyet, B = beraberlik; ilk harf en eski maç
create function pg_temp.gecmis(p_u uuid, p_bot uuid, p_s text) returns smallint language plpgsql as $$
declare i int; c text;
begin
  delete from matches where p_u in (player1_id, player2_id);
  for i in 1..length(p_s) loop
    c := substr(p_s, i, 1);
    insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, is_draw, finished_at)
    values (p_u, p_bot, p_u, p_u, now(), 'finished',
            case c when 'G' then p_u when 'M' then p_bot end, case c when 'G' then p_bot when 'M' then p_u end,
            c = 'B', now() + make_interval(mins => i));
  end loop;
  return _rival_level(p_u);
end $$;

insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', 990, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true,
  "duel_v4": true, "card_level_power": true, "bots_v1": true, "training_mode": true, "match_energy": false}'::jsonb, 'test 108';

do $$
begin
  perform pg_temp.ok('109 botları bir kez açtı', (select count(*) = 1 and bool_and((payload ->> 'bots_v1')::boolean)
    from economy_config_versions where note = '109-bots-enable'));
end $$;

do $$
declare
  h uuid := pg_temp.oyuncu('rk_h1'); h2 uuid := pg_temp.oyuncu('rk_h2');
  b uuid; m uuid; r json; onceki uuid[] := '{}'; i int;
begin
  perform pg_temp.ok('havuzda en az 60 hesap, hepsinin avatarı var',
    (select count(*) >= 60 and count(*) = count(e.item_slug) from bot_rivals v
     left join user_equipped e on e.user_id = v.user_id and e.slot = 'avatar'));
  perform pg_temp.ok('uydurma istatistik yok',
    not exists (select 1 from bot_rivals v join users u on u.id = v.user_id where u.wins + u.losses + u.draws > 0));

  -- bekleme
  r := pg_temp.ara(h, 0);
  r := pg_temp.ara(h, 10);
  perform pg_temp.ok('10. saniyede bot yok', r ->> 'status' = 'queued');
  insert into matchmaking_queue (user_id, deck_id, protected_card_ids, mmr, status)
  select h2, d.id, '{}', 9000, 'searching' from decks d where d.owner_id = h2 and d.is_active;
  perform pg_temp.ok('uzak puanlı arayan beklemeyi uzatmaz (118)', _rival_wait_seconds(h, now()) between 11 and 18);
  update matchmaking_queue set mmr = (select mmr from users where id = h) where user_id = h2;
  perform pg_temp.ok('denk arayan varsa 32 sn beklenir', _rival_wait_seconds(h, now()) = 32);
  delete from matchmaking_queue where user_id = h2;
  perform pg_temp.ok('kimse yoksa 11-18 sn', _rival_wait_seconds(h, now()) between 11 and 18);
  r := pg_temp.ara(h, 18);
  m := (r ->> 'match_id')::uuid;
  select player1_id into b from matches where id = m;
  perform pg_temp.ok('18. saniyede rakip geldi, havuzdan', exists (select 1 from bot_rivals where user_id = b));
  perform pg_temp.ok('dereceli maç; seviye kaydı var, yeni oyuncuya en kolayı',
    (select x.mode = 'ranked' and l.level = -2 from matches x join match_bot_level l on l.match_id = x.id where x.id = m));
  perform pg_temp.ok('oyuncuya giden yanıtta bot olduğu yazmaz', get_match_state(h, m)::text !~* 'bot');
  perform pg_temp.ok('kadroda aynı kart iki kez yok',
    (select count(*) = 11 and count(distinct card_id) = 11 from match_hands where match_id = m and user_id = b));
  perform surrender_match(h, m);

  -- üst üste aynı rakip gelmez
  for i in 1..8 loop
    r := pg_temp.ara(h, 0); r := pg_temp.ara(h, 18); m := (r ->> 'match_id')::uuid;
    select player1_id into b from matches where id = m;
    perform pg_temp.ok('rakip ' || i || ' farklı', not (b = any (onceki)));
    onceki := onceki || b;
    update matches set created_at = now() + make_interval(secs => i) where id = m;
    perform surrender_match(h, m);
  end loop;

  -- engelleme
  perform block_player(h, b);
  perform pg_temp.ok('engellenen rakip bir daha seçilmez', users_blocked(h, b)
    and not exists (select 1 from generate_series(1, 30) where _rival_pick(h) = b));

  -- antrenman bu hesapları kullanmaz
  r := start_training_match(h, (select id from decks where owner_id = h and is_active));
  select player1_id into b from matches where id = (r ->> 'match_id')::uuid;
  perform pg_temp.ok('antrenman botu havuzdan değil', not exists (select 1 from bot_rivals where user_id = b));
  perform surrender_match(h, (r ->> 'match_id')::uuid);

  -- zorluk
  select user_id into b from bot_rivals limit 1;
  update users set mmr = 1200 where id = h2;
  perform pg_temp.ok('yeni oyuncu: çok kolay', pg_temp.gecmis(h2, b, 'GG') = -2);
  perform pg_temp.ok('iki yenilgi: çok kolay', pg_temp.gecmis(h2, b, 'GGGMM') = -2);
  perform pg_temp.ok('beraberlik yenilgi serisini bozmaz', pg_temp.gecmis(h2, b, 'GGGMBM') = -2);
  perform pg_temp.ok('bir yenilgi: kolay', pg_temp.gecmis(h2, b, 'GGGGM') = -1);
  perform pg_temp.ok('son on maçı kötü: kolay', pg_temp.gecmis(h2, b, 'MMMMG') = -1);
  perform pg_temp.ok('dengeli: denk', pg_temp.gecmis(h2, b, 'GMGMGG') = 0);
  perform pg_temp.ok('üç galibiyet: zor', pg_temp.gecmis(h2, b, 'MGGG') = 1);
  update users set mmr = 1700 where id = h2;
  perform pg_temp.ok('Master: bir basamak zor', pg_temp.gecmis(h2, b, 'GMGMGG') = 1);
  perform pg_temp.ok('Master: üst sınır aşılmaz', pg_temp.gecmis(h2, b, 'MGGG') = 1);
  perform pg_temp.ok('bot sıralamada yok',
    not exists (select 1 from get_leaderboard(200, 0) l join bot_rivals v on v.user_id = l.user_id));
end $$;
rollback;
