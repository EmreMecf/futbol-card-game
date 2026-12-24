-- 117: bağımsız hedef ile sıralı yol ayrı; paket kaynağı; rakip türü (GERİ ALINIR)
begin;
create function pg_temp.ok(p_ad text, p_dogru boolean) returns void language plpgsql as $$
begin
  if p_dogru is not true then raise exception 'TEST BASARISIZ: %', p_ad; end if;
end $$;
create function pg_temp.kisi(p_ad text, p_t timestamptz) returns uuid language plpgsql as $$
declare u uuid;
begin
  insert into users (email, password_hash, username, created_at) values (p_ad || '@test.local', 'x', p_ad, p_t) returning id into u;
  return u;
end $$;
-- Beş dakikalık bitmiş maç; p_hukmen: kaybeden bıraktı
create function pg_temp.mac(p1 uuid, p2 uuid, p_mode text, p_t timestamptz, p_kazanan uuid, p_hukmen boolean) returns uuid language plpgsql as $$
declare v uuid; c user_cards%rowtype; k cards%rowtype;
begin
  insert into matches (player1_id, player2_id, status, current_turn_id, lead_player_id, winner_id, loser_id, created_at, finished_at, rules_version, mode)
  values (p1, p2, 'finished', p1, p1, p_kazanan, case p_kazanan when p1 then p2 else p1 end, p_t, p_t + interval '5 minutes', 5, p_mode) returning id into v;
  select * into c from user_cards limit 1; select * into k from cards where id = c.card_id;
  insert into match_hands (match_id, user_id, user_card_id, card_id, position, tier, power, is_played, played_round)
  values (v, p1, c.id, k.id, k.position, k.tier, k.power, not p_hukmen, case when p_hukmen then null else 1 end);
  return v;
end $$;
create function pg_temp.satir(r jsonb, p_yol text, p_key text) returns text language sql as $$
  select (x ->> 'num') || '/' || coalesce(x ->> 'den', '-') from jsonb_array_elements(r -> 'paths' -> p_yol) x where x ->> 'key' = p_key $$;

do $$
declare
  yon uuid := (select id from users where username = 'dbtest_1'); insan uuid := (select id from users where username = 'dbtest_2');
  bot uuid := (select user_id from bot_rivals limit 1); t timestamptz := (_tr_day(now()) - 5)::timestamp at time zone 'Europe/Istanbul' + interval '12 hours';
  a uuid; b uuid; c uuid; d uuid; e uuid; m uuid; r jsonb; f jsonb; i int; u uuid;
begin
  insert into admin_users (user_id, role, granted_by) values (yon, 'viewer', 'test') on conflict (user_id) do update set role = 'viewer', revoked_at = null;
  update users set created_at = now() - interval '300 days';
  r := admin_onboarding_path(yon, 30);
  perform pg_temp.ok('boş raporda payda 0', pg_temp.satir(r, 'guided', 'match_started') = '0/0' and r -> 'first_opponent' = '[]');

  -- Talimattaki örnek: 10 kayıt, 4 galibiyet, 10 otomatik paket
  for i in 1..10 loop
    u := pg_temp.kisi('yol_' || i, t);
    insert into pack_openings (user_id, pack_slug, card_ids, tiers, created_at) values (u, 'starter', '{}', '{}', t);
    if i <= 4 then perform pg_temp.mac(u, bot, 'ranked', t + interval '1 hour', u, false); end if;
  end loop;
  f := admin_funnel(yon, 30) -> 'total';
  perform pg_temp.ok('otomatik paket hedef sayılmaz', (f ->> 'registered')::int = 10 and (f ->> 'first_win')::int = 4 and (f ->> 'first_pack')::int = 0);
  update users set created_at = now() - interval '300 days' where username like 'yol\_%';

  -- a: ders, serbest hamle, bot maçı, 3 dk sonra ikinci maç, ertesi gün maç
  a := pg_temp.kisi('yol_a', t); update user_academy set step = 4, first_step_at = t + interval '1 minute' where user_id = a;
  insert into user_privacy_consents (user_id, purpose, granted, policy_version, source, platform) values (a, 'analytics', true, 'test', 'settings', 'ios');
  perform academy_event(a, gen_random_uuid(), 'free_move', 4, false);
  perform pg_temp.mac(a, bot, 'ranked', t + interval '10 minutes', a, false);
  perform pg_temp.mac(a, insan, 'ranked', t + interval '18 minutes', insan, false);
  perform pg_temp.mac(a, bot, 'ranked', t + interval '1 day', a, false);
  -- b: ders, dersten çıktı (serbest hamle yok), gerçek rakibe karşı ilk maçı terk etti
  b := pg_temp.kisi('yol_b', t); update user_academy set step = 4, first_step_at = t + interval '1 minute' where user_id = b;
  insert into user_privacy_consents (user_id, purpose, granted, policy_version, source, platform) values (b, 'analytics', true, 'test', 'settings', 'ios');
  perform academy_event(b, gen_random_uuid(), 'core_completed', 4, true);
  perform pg_temp.mac(b, insan, 'ranked', t + interval '10 minutes', insan, true);
  perform pg_temp.mac(b, bot, 'ranked', t + interval '16 minutes', b, false);
  -- c: atladı, dostluk maçı bitirdi, ikinci maç 11 dakika sonra
  c := pg_temp.kisi('yol_c', t); update user_academy set step = -1, first_exit = 'skipped', first_exit_at = t where user_id = c;
  perform pg_temp.mac(c, insan, 'friendly', t + interval '5 minutes', c, false);
  perform pg_temp.mac(c, insan, 'ranked', t + interval '21 minutes', c, false);
  -- d: atladı, etkinlik maçı; e: ölçüm dışı
  d := pg_temp.kisi('yol_d', t); update user_academy set step = -1, first_exit = 'skipped', first_exit_at = t where user_id = d;
  m := pg_temp.mac(d, bot, 'training', t + interval '5 minutes', d, false); insert into daily_match_plays (match_id, user_id, day) values (m, d, _tr_day(t));
  e := pg_temp.kisi('yol_e', t); insert into metric_exclusions (user_id) values (e);
  insert into pack_openings (user_id, pack_slug, card_ids, tiers, coins_spent, created_at) values
    (a, 'starter', '{}', '{}', 0, t), (a, 'standard', '{}', '{}', 500, t), (b, 'standard', '{}', '{}', 0, t), (c, 'sbc_gold', '{}', '{}', 0, t), (d, 'squad', '{}', '{}', 0, t);
  insert into daily_shop_purchases (user_id, day, pack_slug, price_paid, created_at) values (b, _tr_day(t), 'standard', 400, t);

  r := admin_onboarding_path(yon, 30);
  perform pg_temp.ok('yönlendirilen yol ' || (r -> 'paths' ->> 'guided'),
    (select string_agg(pg_temp.satir(r, 'guided', k), ' ' order by o) from unnest(array['registered', 'guided_move', 'free_move', 'match_started', 'match_finished',
      'second_started', 'second_finished']) with ordinality z(k, o)) = '2/2 2/2 1/2 2/2 1/2 1/1 1/1');
  perform pg_temp.ok('atlayanların yolu ' || (r -> 'paths' ->> 'skipped'),
    (select string_agg(pg_temp.satir(r, 'skipped', k), ' ' order by o) from unnest(array['registered', 'free_move', 'match_started', 'match_finished',
      'second_started', 'second_finished']) with ordinality z(k, o)) = '2/2 0/- 2/2 2/2 0/2 0/0');
  perform pg_temp.ok('hiçbir geçiş %100''ü aşmaz', not exists (select 1 from jsonb_each(r -> 'paths') p, jsonb_array_elements(p.value) x where (x ->> 'num')::int > (x ->> 'den')::int));
  perform pg_temp.ok('ilk rakip türleri ' || (r ->> 'first_opponent'), (select string_agg((x ->> 'kind') || ':' || (x ->> 'players') || ':' || (x ->> 'finished') || ':' || (x ->> 'd1_num') || '/' || (x ->> 'd1_den'), ' ' order by x ->> 'kind')
    from jsonb_array_elements(r -> 'first_opponent') x) = 'event:1:1:0/1 friendly:1:1:0/1 ranked_bot:1:1:1/1 ranked_human:1:0:0/1');
  f := admin_funnel(yon, 30);
  perform pg_temp.ok('paket kaynakları ' || (f ->> 'pack_sources'), (select string_agg((x ->> 'source') || ':' || (x ->> 'packs'), ' ' order by x ->> 'source')
    from jsonb_array_elements(f -> 'pack_sources') x) = 'daily_shop:1 sbc:1 starter:1 store:1 unknown:1');
  perform pg_temp.ok('istekle paket: mağaza ve günün teklifi', (f -> 'total' ->> 'first_pack')::int = 2);
  begin
    perform admin_onboarding_path(insan, 30); raise exception 'TEST BASARISIZ: yetkisiz okudu';
  exception when raise_exception then if sqlerrm not like 'admin_forbidden:%' then raise; end if;
  end;
end $$;
rollback;
