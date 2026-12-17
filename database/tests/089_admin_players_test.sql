-- 089: yonetim paneli oyuncular (ozet, liste, detay, bakiye, aski, ad)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  r jsonb;
  v_coins int;
  v_gems int;
  v_hata text;
BEGIN
  -- Yetkisiz okuyamaz
  BEGIN
    perform admin_players_overview(b);
    RAISE EXCEPTION '089: yetkisiz ozet';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;

  insert into admin_users (user_id, role, granted_by) values (a, 'viewer', 'test')
  on conflict (user_id) do update set role = 'viewer', revoked_at = null;

  -- ---------- Ozet ----------
  r := admin_players_overview(a);
  IF (r -> 'players' ->> 'total')::int < 2 THEN RAISE EXCEPTION '089: toplam oyuncu %', r -> 'players'; END IF;
  IF jsonb_array_length(r -> 'daily') <> 30 THEN RAISE EXCEPTION '089: 30 gunluk seri yok'; END IF;
  IF (r -> 'economy' ->> 'coins') IS NULL THEN RAISE EXCEPTION '089: ekonomi ozeti yok'; END IF;

  -- ---------- Liste ----------
  r := admin_players_list(a, 'dbtest_2', '', 'created', 1, 25);
  IF (r ->> 'total')::int <> 1 OR r -> 'rows' -> 0 ->> 'id' <> b::text THEN RAISE EXCEPTION '089: arama %', r; END IF;
  IF (r -> 'rows' -> 0 ->> 'email') NOT LIKE '%***@%' THEN RAISE EXCEPTION '089: viewer e-postayi maskesiz gordu'; END IF;
  r := admin_players_list(a, '', 'bots', 'mmr', 1, 5);
  IF exists (select 1 from jsonb_array_elements(r -> 'rows') x where (x ->> 'is_bot')::boolean = false) THEN
    RAISE EXCEPTION '089: bot filtresi';
  END IF;
  BEGIN
    perform admin_players_list(a, '', 'hepsi', 'created', 1, 25);
    RAISE EXCEPTION '089: gecersiz filtre kabul edildi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_request:%' THEN RAISE; END IF;
  END;

  -- ---------- Detay ----------
  r := admin_player_detail(a, b);
  IF r -> 'player' ->> 'username' <> 'dbtest_2' OR r -> 'matches' IS NULL THEN RAISE EXCEPTION '089: detay %', r -> 'player'; END IF;

  -- ---------- Bakiye: viewer ve operator veremez ----------
  BEGIN
    perform admin_grant(a, b, 100, 0, 'Test odulu', 'anahtar-0001');
    RAISE EXCEPTION '089: viewer bakiye verdi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;

  update admin_users set role = 'owner' where user_id = a;
  r := admin_player_detail(a, b);
  IF (r -> 'player' ->> 'email') LIKE '%***@%' THEN RAISE EXCEPTION '089: owner e-postayi tam gormeli'; END IF;

  select coins, gems into v_coins, v_gems from users where id = b;
  r := admin_grant(a, b, 500, 25, 'Turnuva odulu', 'anahtar-0002');
  IF (select coins from users where id = b) <> v_coins + 500 OR (select gems from users where id = b) <> v_gems + 25 THEN
    RAISE EXCEPTION '089: bakiye eklenmedi';
  END IF;
  -- Ayni istek tekrar: bakiye degismez
  r := admin_grant(a, b, 500, 25, 'Turnuva odulu', 'anahtar-0002');
  IF NOT (r ->> 'replay')::boolean OR (select coins from users where id = b) <> v_coins + 500 THEN
    RAISE EXCEPTION '089: tekrar eden istek iki kez uygulandi';
  END IF;
  IF NOT exists (select 1 from economy_ledger where user_id = b and entry_type = 'admin_grant' and coins_delta = 500)
     OR NOT exists (select 1 from gem_ledger where user_id = b and reason = 'admin_grant' and delta = 25) THEN
    RAISE EXCEPTION '089: deftere yazilmadi';
  END IF;
  IF (select count(*) from monetization_admin_audit where action = 'player_grant' and patch ->> 'user_id' = b::text) <> 1 THEN
    RAISE EXCEPTION '089: denetim kaydi';
  END IF;
  -- Duzeltme (eksi) ve sinirlar
  perform admin_grant(a, b, -100, 0, 'Hatali odul duzeltmesi', 'anahtar-0003');
  IF (select coins from users where id = b) <> v_coins + 400 THEN RAISE EXCEPTION '089: duzeltme'; END IF;
  BEGIN
    perform admin_grant(a, b, 0, -1000000, 'Asiri dusurme', 'anahtar-0004');
    RAISE EXCEPTION '089: sinir asildi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_amount:%' THEN RAISE; END IF;
  END;
  BEGIN
    perform admin_grant(a, b, 10, 0, 'x', 'anahtar-0005');
    RAISE EXCEPTION '089: gerekcesiz islem';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_reason:%' THEN RAISE; END IF;
  END;

  -- ---------- Aski ve ad ----------
  r := admin_set_ban(a, b, true, 'Hile kullanimi');
  IF NOT (select is_banned from users where id = b) THEN RAISE EXCEPTION '089: askiya alinmadi'; END IF;
  r := admin_set_ban(a, b, false, 'Itiraz kabul edildi');
  IF (select is_banned or ban_reason is not null from users where id = b) THEN RAISE EXCEPTION '089: aski kalkmadi'; END IF;
  BEGIN
    perform admin_set_ban(a, a, true, 'Kendini askiya alma');
    RAISE EXCEPTION '089: yonetici askiya alindi';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_request:%' THEN RAISE; END IF;
  END;
  r := admin_rename_player(a, b, 'Uygunsuz kullanici adi');
  IF (select username from users where id = b) NOT LIKE 'oyuncu\_%' THEN RAISE EXCEPTION '089: ad degismedi'; END IF;
  IF jsonb_array_length(admin_player_detail(a, b) -> 'admin_actions') < 5 THEN RAISE EXCEPTION '089: yonetici islemleri detayda yok'; END IF;

  RAISE NOTICE '089 GECTI';
END
$test$;
ROLLBACK;
