-- 070: emoji katalogu, sahiplik, deste, satin alma, mac ici gonderim (geri alinan islem)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  v_mac uuid;
  r jsonb;
  v_hata text;
  v_gems int;
  v_once jsonb;
BEGIN
  -- ---------- VARSAYILAN: KAPALI VE TASLAK ----------
  r := emote_overview(a);
  IF (r ->> 'enabled')::boolean THEN RAISE EXCEPTION '070: emoji sistemi varsayilan kapali olmali'; END IF;
  IF jsonb_array_length(r -> 'emotes') <> 10 THEN RAISE EXCEPTION '070: 10 emoji olmali: %', r; END IF;
  IF r -> 'deck' <> '["captain_thumbsup","captain_clap","captain_laugh","captain_shocked"]'::jsonb THEN
    RAISE EXCEPTION '070: varsayilan deste ucretsiz emojiler olmali: %', r -> 'deck';
  END IF;
  IF exists (select 1 from cosmetic_offers o join item_definitions d on d.slug = o.item_slug
             where d.cosmetic_slot = 'emote' and o.status <> 'draft') THEN
    RAISE EXCEPTION '070: emoji teklifleri taslak olmali';
  END IF;

  v_mac := _create_match(a, (select id from decks where owner_id = a and is_active), '{}',
                         b, (select id from decks where owner_id = b and is_active), '{}');
  IF send_emote(a, v_mac, 'captain_clap') ->> 'code' <> 'emotes_disabled' THEN
    RAISE EXCEPTION '070: kapaliyken gonderilmemeli';
  END IF;
  update emote_settings set enabled = true;

  -- ---------- SAHIPLIK VE DESTE ----------
  BEGIN
    perform set_emote_deck(a, array['captain_cry']);
    RAISE EXCEPTION '070: sahip olunmayan desteye giremez';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'emote_not_owned:%' THEN RAISE; END IF;
  END;
  BEGIN
    perform set_emote_deck(a, array['captain_clap', 'captain_clap']);
    RAISE EXCEPTION '070: tekrar reddedilmeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_emote:%' THEN RAISE; END IF;
  END;
  BEGIN
    perform set_emote_deck(a, array[]::text[]);
    RAISE EXCEPTION '070: bos deste reddedilmeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'emote_deck_empty:%' THEN RAISE; END IF;
  END;
  update emote_settings set deck_max = 1;
  BEGIN
    perform set_emote_deck(a, array['captain_clap', 'captain_laugh']);
    RAISE EXCEPTION '070: deste siniri asilamaz';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'emote_deck_full:%' THEN RAISE; END IF;
  END;
  update emote_settings set deck_max = 8;
  BEGIN
    perform equip_cosmetic(a, 'captain_clap');
    RAISE EXCEPTION '070: emoji giyme yuvasina takilmaz';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'item_not_applicable:%' THEN RAISE; END IF;
  END;

  -- ---------- SATIN ALMA (mevcut kozmetik altyapisi) ----------
  perform set_monetization_config(jsonb_build_object('monetization_enabled', true, 'cosmetic_shop_enabled', true,
    'whitelist', jsonb_build_array(a::text)), 'dbtest', 'emoji testi');
  update users set gems = 100, paid_gems = 0, paid_gems_debt = 0 where id = a;
  BEGIN
    perform buy_cosmetic(a, 'offer_captain_cry', 'android', '1.0.0', 'emoji-0001');
    RAISE EXCEPTION '070: taslak teklif satilmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'offer_not_available:%' THEN RAISE; END IF;
  END;
  update cosmetic_offers set status = 'active' where id = 'offer_captain_cry';
  r := buy_cosmetic(a, 'offer_captain_cry', 'android', '1.0.0', 'emoji-0002');
  v_gems := (select gems from users where id = a);
  IF v_gems <> 20 THEN RAISE EXCEPTION '070: elmas 100 -> 20 olmali: %', v_gems; END IF;
  r := buy_cosmetic(a, 'offer_captain_cry', 'android', '1.0.0', 'emoji-0002');
  IF NOT (r ->> 'replay')::boolean OR (select gems from users where id = a) <> 20 THEN
    RAISE EXCEPTION '070: tekrar istek ikinci kez harcamamali';
  END IF;
  BEGIN
    perform buy_cosmetic(a, 'offer_captain_cry', 'android', '1.0.0', 'emoji-0003');
    RAISE EXCEPTION '070: mukerrer satin alma engellenmeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'already_owned:%' THEN RAISE; END IF;
  END;

  -- Sahip ama destede degil
  IF send_emote(a, v_mac, 'captain_cry') ->> 'code' <> 'emote_not_equipped' THEN
    RAISE EXCEPTION '070: destede olmayan gonderilemez';
  END IF;
  perform set_emote_deck(a, array['captain_cry', 'captain_clap']);

  -- ---------- GONDERIM ----------
  v_once := (select to_jsonb(m) from matches m where id = v_mac);
  IF send_emote(a, v_mac, 'captain_victory') ->> 'code' <> 'emote_not_owned' THEN
    RAISE EXCEPTION '070: sahip olunmayan gonderilemez';
  END IF;
  IF send_emote(a, v_mac, 'chest_key') ->> 'code' <> 'invalid_emote' THEN
    RAISE EXCEPTION '070: emoji olmayan reddedilmeli';
  END IF;
  IF send_emote(gen_random_uuid(), v_mac, 'captain_clap') ->> 'code' <> 'match_not_found' THEN
    RAISE EXCEPTION '070: katilimci olmayan gonderemez';
  END IF;
  r := send_emote(a, v_mac, 'captain_cry');
  IF NOT (r ->> 'ok')::boolean THEN RAISE EXCEPTION '070: gonderim basarili olmali: %', r; END IF;
  r := send_emote(a, v_mac, 'captain_clap');
  IF r ->> 'code' <> 'emote_cooldown' OR (r ->> 'retry_after_ms')::int NOT BETWEEN 1 AND 3000 THEN
    RAISE EXCEPTION '070: bekleme suresi uygulanmali: %', r;
  END IF;
  -- Rakibin bekleme suresi ayridir
  IF NOT (send_emote(b, v_mac, 'captain_clap') ->> 'ok')::boolean THEN
    RAISE EXCEPTION '070: rakip gonderebilmeli';
  END IF;
  update match_emotes set created_at = now() - interval '1 minute' where match_id = v_mac;
  update emote_settings set match_limit = 2;
  IF NOT (send_emote(a, v_mac, 'captain_clap') ->> 'ok')::boolean THEN
    RAISE EXCEPTION '070: bekleme bitince gonderilmeli';
  END IF;
  update match_emotes set created_at = now() - interval '1 minute' where match_id = v_mac;
  IF send_emote(a, v_mac, 'captain_clap') ->> 'code' <> 'emote_rate_limited' THEN
    RAISE EXCEPTION '070: mac basi sinir uygulanmali';
  END IF;
  IF (select to_jsonb(m) from matches m where id = v_mac) <> v_once THEN
    RAISE EXCEPTION '070: emoji mac satirini degistirmemeli';
  END IF;
  update emote_settings set match_limit = 30;
  update matches set status = 'cancelled' where id = v_mac;
  IF send_emote(a, v_mac, 'captain_clap') ->> 'code' <> 'match_not_active' THEN
    RAISE EXCEPTION '070: biten mac kabul edilmemeli';
  END IF;

  -- ---------- YONETIM ----------
  BEGIN
    perform admin_set_emote_settings(a, '{"enabled": false}', 'deneme');
    RAISE EXCEPTION '070: rolsuz degistiremez';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;
  insert into admin_users (user_id, role, granted_by) values (a, 'operator', 'dbtest');
  BEGIN
    perform admin_set_emote_settings(a, '{"cooldown_ms": 1}', 'cok kisa');
    RAISE EXCEPTION '070: aralik disi reddedilmeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'invalid_config:%' THEN RAISE; END IF;
  END;
  r := admin_set_emote_settings(a, '{"cooldown_ms": 5000, "enabled": false}', 'dbtest');
  IF (r ->> 'cooldown_ms')::int <> 5000 OR (r ->> 'enabled')::boolean THEN
    RAISE EXCEPTION '070: ayar degismeli: %', r;
  END IF;
  IF NOT exists (select 1 from monetization_admin_audit where action = 'emote_settings' and reason = 'dbtest') THEN
    RAISE EXCEPTION '070: denetim kaydi olmali';
  END IF;
  perform admin_update_cosmetic_offer(a, 'offer_captain_angry',
    '{"status": "active", "starts_at": "2999-01-01T00:00:00Z"}', 'dbtest');
  IF exists (select 1 from jsonb_array_elements(cosmetic_shop(a, 'android', '1.0.0') -> 'offers') o
             where o ->> 'id' = 'offer_captain_angry') THEN
    RAISE EXCEPTION '070: baslamamis kampanya listelenmemeli';
  END IF;

  -- ---------- SAHIPLIK GERI ALINIRSA (iade) ----------
  update matches set status = 'active' where id = v_mac;
  update emote_settings set enabled = true;
  update match_emotes set created_at = now() - interval '1 minute' where match_id = v_mac;
  perform set_emote_deck(a, array['captain_cry', 'captain_clap']);
  delete from user_items where user_id = a and item_slug = 'captain_cry';
  IF _emote_deck(a) <> array['captain_clap'] THEN RAISE EXCEPTION '070: geri alinan emoji desteden dusmeli'; END IF;
  IF send_emote(a, v_mac, 'captain_cry') ->> 'code' <> 'emote_not_owned' THEN
    RAISE EXCEPTION '070: geri alinan emoji gonderilemez';
  END IF;
  -- Katalogdan kaldirilan emoji
  update item_definitions set is_active = false where slug = 'captain_clap';
  IF send_emote(a, v_mac, 'captain_clap') ->> 'code' <> 'invalid_emote' THEN
    RAISE EXCEPTION '070: pasif emoji gonderilemez';
  END IF;
  update item_definitions set is_active = true where slug = 'captain_clap';
  -- Baskasinin destesi benim gonderimimi etkilemez
  IF send_emote(b, v_mac, 'captain_cry') ->> 'code' <> 'emote_not_owned' THEN
    RAISE EXCEPTION '070: baskasinin emojisi gonderilemez';
  END IF;
  update matches set status = 'cancelled' where id = v_mac;
  update emote_settings set enabled = false;

  -- ---------- SEZON ODULU OLARAK EMOJI ----------
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags', 996, '{"economy_v2_enabled": true}', 'dbtest 070');
  perform set_config('dbtest.sezon', (_current_season()).id::text, true);
  update season_tiers set reward = '{"type": "item", "slug": "captain_victory", "qty": 1, "name": "Kaptan: Kupa", "category": "emote"}'
  where season_id = current_setting('dbtest.sezon')::uuid and track = 'free' and tier = 1;
  perform dev_season_add_xp(b, 5000);
  IF _emote_owned(b, 'captain_victory') THEN RAISE EXCEPTION '070: odul alinmadan sahip olunmamali'; END IF;
  perform claim_season_reward(b, 1, 'free');
  perform claim_season_reward(b, 1, 'free');
  IF NOT _emote_owned(b, 'captain_victory') OR _item_qty(b, 'captain_victory') <> 1 THEN
    RAISE EXCEPTION '070: sezon odulu emoji bir kez verilmeli';
  END IF;
  perform set_emote_deck(b, array['captain_victory']);

  -- ---------- CERCEVE TOPLU SORGU ----------
  perform grant_item(b, 'frame_neon', 1, 'dbtest', 'x', 'dbtest-070-frame');
  perform equip_cosmetic(b, 'frame_neon');
  IF equipped_frames(array[a, b]) ->> b::text <> 'frame_neon' THEN
    RAISE EXCEPTION '070: giyilen cerceve donmeli';
  END IF;
END
$test$;
ROLLBACK;
