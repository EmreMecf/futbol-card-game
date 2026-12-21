-- 092: mac enerjisi: kaybeden harcar, 0 iken dereceli yok, icecek ve elmasla satis
BEGIN;
create function pg_temp.esit(p_ad text, p_gercek anyelement, p_beklenen anyelement) returns void
language plpgsql as $$
begin
  if p_gercek is distinct from p_beklenen then
    raise exception '092 %: beklenen %, gelen %', p_ad, p_beklenen, p_gercek;
  end if;
end $$;
create function pg_temp.hata(p_ad text, p_sql text, p_kod text) returns void
language plpgsql as $$
declare v text;
begin
  begin
    execute p_sql;
  exception when raise_exception then
    get stacked diagnostics v = message_text;
    if v not like p_kod || ':%' then raise exception '092 %: beklenmeyen hata %', p_ad, v; end if;
    return;
  end;
  raise exception '092 %: hata bekleniyordu', p_ad;
end $$;
create function pg_temp.enerji(p uuid) returns int language sql as
$$ select (match_energy_state(p) ->> 'energy')::int $$;
-- Mac kurar ve bitirir: p_kazanan null ise beraberlik
create function pg_temp.mac(a uuid, b uuid, p_mod text, p_kazanan uuid) returns uuid
language plpgsql as $$
declare m uuid;
begin
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, mode)
  values (a, b, a, a, 'active', p_mod) returning id into m;
  update matches set status = 'finished', winner_id = p_kazanan, is_draw = p_kazanan is null,
    loser_id = case when p_kazanan = a then b when p_kazanan = b then a end where id = m;
  return m;
end $$;

DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  bot uuid;
  d uuid;
  m uuid;
  s jsonb;
  v_hak int;
  v_toplam int;
BEGIN
  perform pg_temp.esit('bayrak acik', economy_flag('match_energy'), true);
  insert into economy_config_versions (kind, version, payload)
  select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"economy_v2_enabled": true}'
  from economy_config_versions where kind = 'feature_flags';
  delete from match_energy where user_id in (a, b);
  s := match_energy_state(a);
  perform pg_temp.esit('baslangic', s ->> 'energy', '10');
  perform pg_temp.esit('dolum suresi', s ->> 'refill_minutes', '30');
  perform pg_temp.esit('tam doluyken sayac yok', s ->> 'next_at', null);

  -- Yalniz dereceli macin kaybedeni harcar
  v_hak := (reward_energy_state(b) ->> 'energy')::int;
  m := pg_temp.mac(a, b, 'ranked', a);
  perform pg_temp.esit('kazanan', pg_temp.enerji(a), 10);
  perform pg_temp.esit('kaybeden', pg_temp.enerji(b), 9);
  perform pg_temp.esit('sandik hakki ayri', (reward_energy_state(b) ->> 'energy')::int, v_hak);
  update matches set status = 'finished' where id = m;
  perform pg_temp.esit('ayni mac iki kez harcamaz', pg_temp.enerji(b), 9);
  perform pg_temp.mac(a, b, 'ranked', null);
  perform pg_temp.mac(a, b, 'friendly', a);
  perform pg_temp.mac(a, b, 'training', a);
  perform pg_temp.mac(a, b, 'tutorial', a);
  perform pg_temp.esit('beraberlik ve odulsuz maclar', pg_temp.enerji(b), 9);

  -- Gercek bitirme yolu: teslim (hukmen galip)
  select id into d from decks where owner_id = b limit 1;
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, mode)
  values (a, b, a, a, 'active', 'ranked') returning id into m;
  perform _finish_match(m, a);
  perform pg_temp.esit('teslim olan harcar', pg_temp.enerji(b), 8);

  -- Botun enerjisi tutulmaz
  insert into users (email, password_hash, username, is_bot)
  values ('bot92@test.local', 'x', 'dbtest_bot92', true) returning id into bot;
  perform pg_temp.mac(a, bot, 'ranked', a);
  perform pg_temp.esit('bot satiri yok', exists (select 1 from match_energy where user_id = bot), false);

  -- Dolum: 29 dk yok, 30 dk 1, uzun sure en cok 10
  update match_energy set energy = 0, refill_anchor = now() - interval '29 minutes' where user_id = b;
  perform pg_temp.esit('29 dk', pg_temp.enerji(b), 0);
  perform pg_temp.hata('enerjisiz arama', format('select find_match_or_bot(%L, %L)', b, d), 'no_match_energy');
  perform pg_temp.mac(a, b, 'ranked', a);
  perform pg_temp.esit('sifirin altina inmez', pg_temp.enerji(b), 0);
  perform pg_temp.esit('harcama sayaci sifirlamaz',
    (select refill_anchor from match_energy where user_id = b), now() - interval '29 minutes');
  update match_energy set refill_anchor = now() - interval '45 minutes' where user_id = b;
  s := match_energy_state(b);
  perform pg_temp.esit('45 dk', s ->> 'energy', '1');
  perform pg_temp.esit('sonraki 15 dk', (s ->> 'next_at')::timestamptz, now() + interval '15 minutes');
  update match_energy set refill_anchor = now() - interval '3 days' where user_id = b;
  perform pg_temp.esit('en cok 10', pg_temp.enerji(b), 10);

  -- Devam eden maci olan oyuncu enerjisiz de maca doner
  update match_energy set energy = 0, refill_anchor = now() where user_id = b;
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, status, mode)
  values (a, b, a, a, 'active', 'ranked') returning id into m;
  perform pg_temp.esit('maca donus', find_match_or_bot(b, d) ->> 'status', 'in_match');
  update matches set status = 'finished', is_draw = true where id = m;

  -- Icecek satisi: fiyat degisirse, elmas yetmezse, canta doluysa dusulmez
  update users set gems = 30, paid_gems = 15 where id = b;
  perform pg_temp.hata('fiyat', format('select buy_energy_drink(%L, 5, %L)', b, 'k1'), 'gem_cost_changed');
  s := buy_energy_drink(b, 20, 'k2');
  perform pg_temp.esit('icecek geldi', s ->> 'drinks', '1');
  perform pg_temp.esit('20 elmas dustu', (s ->> 'gems_after')::int + (s ->> 'paid_gems_after')::int, 25);
  s := buy_energy_drink(b, 20, 'k2');
  perform pg_temp.esit('tekrar istek', s ->> 'drinks', '1');
  -- 10 ucretsiz + 10 satin alinan elmas
  s := buy_energy_drink(b, 20, 'k3');
  perform pg_temp.esit('satin alinan elmas da harcanir', (s ->> 'gems_after')::int + (s ->> 'paid_gems_after')::int, 5);
  perform pg_temp.hata('elmas yok', format('select buy_energy_drink(%L, 20, %L)', b, 'k4'), 'not_enough_gems');
  perform pg_temp.esit('elmas yokken icecek yok', _item_qty(b, 'energy_drink'), 2);

  -- Kullanim: +3, gunde 2, doluyken bosa gitmez
  s := use_item(b, 'energy_drink', '{}', 'u92-1');
  perform pg_temp.esit('0 -> 3', s ->> 'match_energy', '3');
  perform use_item(b, 'energy_drink', '{}', 'u92-1');
  perform pg_temp.esit('tekrar kullanim yok', pg_temp.enerji(b), 3);
  perform use_item(b, 'energy_drink', '{}', 'u92-2');
  perform pg_temp.esit('3 -> 6', pg_temp.enerji(b), 6);
  perform grant_item(b, 'energy_drink', 10, 'test', 't92', 'g92');
  perform pg_temp.hata('gunluk sinir', format('select use_item(%L, %L, %L, %L)', b, 'energy_drink', '{}', 'u92-3'), 'daily_limit');
  update users set gems = 100 where id = b;
  perform pg_temp.hata('canta dolu', format('select buy_energy_drink(%L, 20, %L)', b, 'k5'), 'item_stack_full');
  perform pg_temp.esit('canta doluyken elmas dusmez', (select gems from users where id = b), 100);
  delete from match_energy where user_id = a;
  perform grant_item(a, 'energy_drink', 1, 'test', 't92a', 'g92a');
  perform pg_temp.hata('enerji dolu', format('select use_item(%L, %L, %L, %L)', a, 'energy_drink', '{}', 'u92-4'), 'energy_full');
  perform pg_temp.esit('doluyken icecek durur', _item_qty(a, 'energy_drink'), 1);

  -- Kapatma anahtari
  insert into economy_config_versions (kind, version, payload)
  select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"match_energy": false}'
  from economy_config_versions where kind = 'feature_flags';
  perform pg_temp.mac(a, b, 'ranked', a);
  perform pg_temp.esit('kapaliyken harcanmaz', pg_temp.enerji(b), 6);

  RAISE NOTICE '092 GECTI';
END
$test$;
ROLLBACK;
