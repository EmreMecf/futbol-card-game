-- 074: yonetim katalogu, asset/surum kapisi, sezon odulu atama (geri alinan islem)
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  r jsonb;
  s seasons%rowtype;
  yeni seasons%rowtype;
  v_eski jsonb;
  v_hata text;
  v_n int;
BEGIN
  IF (select count(*) from item_definitions d where d.kind = 'cosmetic'
      and not exists (select 1 from app_assets x where x.slug = d.slug)) <> 0 THEN
    RAISE EXCEPTION '074: mevcut her kozmetik asset listesinde olmali';
  END IF;

  -- ---------- YETKI ----------
  BEGIN
    perform admin_cosmetic_catalog(a);
    RAISE EXCEPTION '074: rolsuz okuyamaz';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;
  insert into admin_users (user_id, role, granted_by) values (a, 'viewer', 'dbtest');
  r := admin_cosmetic_catalog(a);
  IF jsonb_array_length(r -> 'items') < 20 THEN RAISE EXCEPTION '074: katalog: %', r; END IF;
  BEGIN
    perform admin_update_cosmetic(a, 'frame_neon', '{"name": "X Y"}', 'deneme');
    RAISE EXCEPTION '074: viewer degistiremez';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'admin_forbidden:%' THEN RAISE; END IF;
  END;
  update admin_users set role = 'operator' where user_id = a;

  -- ---------- DUZENLEME ----------
  perform admin_update_cosmetic(a, 'frame_neon', '{"name": "Neon Mor", "rarity": "epic", "sort_order": 7}', 'dbtest');
  IF NOT exists (select 1 from item_definitions where slug = 'frame_neon' and name = 'Neon Mor'
                 and params ->> 'rarity' = 'epic' and sort_order = 7 and params ->> 'shop' = 'true') THEN
    RAISE EXCEPTION '074: duzenleme uygulanmali, diger alanlar korunmali';
  END IF;
  FOR v_hata IN SELECT unnest(array['{"price_gems": 1}', '{"kind": "consumable"}', '{"rarity": "x"}',
                                    '{"name": "<img>"}', '{"sort_order": "-1"}', '{}']) LOOP
    BEGIN
      perform admin_update_cosmetic(a, 'frame_neon', v_hata::jsonb, 'dbtest');
      RAISE EXCEPTION '074: reddedilmeliydi: %', v_hata;
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM NOT LIKE 'invalid_item:%' THEN RAISE; END IF;
    END;
  END LOOP;
  BEGIN
    perform admin_update_cosmetic(a, 'chest_key', '{"name": "Anahtar"}', 'dbtest');
    RAISE EXCEPTION '074: guc veren esya duzenlenemez';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'item_not_found:%' THEN RAISE; END IF;
  END;

  -- ---------- OLUSTURMA: yalniz paketli gorsel ----------
  BEGIN
    perform admin_create_cosmetic(a, 'frame_hayali', 'Hayali', 'Yok', 'rare', 'dbtest');
    RAISE EXCEPTION '074: gorselsiz urun olusturulamaz';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'asset_missing:%' THEN RAISE; END IF;
  END;
  insert into app_assets (slug, cosmetic_slot, category, min_app_version)
    values ('frame_yeni', 'frame', 'profile_frame', '2.0.0');
  perform admin_create_cosmetic(a, 'frame_yeni', 'Yeni Cerceve', 'Test cercevesi', 'rare', 'dbtest');
  perform admin_create_cosmetic_offer(a, 'offer_frame_yeni', 'frame_yeni', 100, 'dbtest');
  IF (select status from cosmetic_offers where id = 'offer_frame_yeni') <> 'draft' THEN
    RAISE EXCEPTION '074: yeni teklif taslak olmali';
  END IF;
  BEGIN
    perform admin_create_cosmetic_offer(a, 'offer_frame_yeni', 'frame_yeni', 100, 'dbtest');
    RAISE EXCEPTION '074: tekrar kimlik';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'offer_exists:%' THEN RAISE; END IF;
  END;

  -- ---------- SURUM KAPISI ----------
  perform admin_update_cosmetic_offer(a, 'offer_frame_yeni', '{"status": "active"}', 'dbtest');
  perform set_monetization_config(jsonb_build_object('monetization_enabled', true, 'cosmetic_shop_enabled', true,
    'whitelist', jsonb_build_array(b::text)), 'dbtest', '074');
  update users set gems = 500 where id = b;
  BEGIN
    perform buy_cosmetic(b, 'offer_frame_yeni', 'android', '1.0.0', 'k074-eski-surum');
    RAISE EXCEPTION '074: eski surume satilmamali';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'shop_disabled:%app_version_too_old%' THEN RAISE; END IF;
  END;
  IF (select gems from users where id = b) <> 500 THEN RAISE EXCEPTION '074: elmas dusmemeli'; END IF;
  perform buy_cosmetic(b, 'offer_frame_yeni', 'android', '2.0.0', 'k074-yeni-surum');
  -- Gorseli silinen urun yayina alinamaz
  delete from app_assets where slug = 'frame_neon';
  update cosmetic_offers set status = 'paused' where id = 'offer_frame_neon';
  BEGIN
    perform admin_update_cosmetic_offer(a, 'offer_frame_neon', '{"status": "active"}', 'dbtest');
    RAISE EXCEPTION '074: gorselsiz teklif acilamaz';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'asset_missing:%' THEN RAISE; END IF;
  END;

  -- ---------- SEZON ODULU ----------
  insert into economy_config_versions (kind, version, payload, note)
    values ('feature_flags', 997, '{"economy_v2_enabled": true}', 'dbtest 074');
  s := _current_season();
  v_eski := (select jsonb_agg(to_jsonb(t) order by t.tier, t.track) from season_tiers t where season_id = s.id);
  BEGIN
    perform admin_set_season_reward(a, s.number, 3, 'captain_victory', 'dbtest');
    RAISE EXCEPTION '074: baslamis sezon degismemeli';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'season_frozen:%' THEN RAISE; END IF;
  END;
  FOR v_hata IN SELECT unnest(array['captain_clap', 'chest_key', 'yok_boyle']) LOOP
    BEGIN
      perform admin_set_season_reward(a, s.number + 1, 3, v_hata, 'dbtest');
      RAISE EXCEPTION '074: uygunsuz odul: %', v_hata;
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM NOT LIKE 'invalid_season_cosmetic:%' THEN RAISE; END IF;
    END;
  END LOOP;
  perform admin_set_season_reward(a, s.number + 1, 3, 'captain_victory', 'dbtest');
  perform admin_set_season_reward(a, s.number + 1, 1, 'captain_cry', 'dbtest');  -- cerceve kademesi de ezilir
  perform admin_set_season_reward(a, s.number + 1, 4, 'captain_angry', 'dbtest');
  perform admin_set_season_reward(a, s.number + 1, 4, null, 'dbtest');
  update seasons set ends_at = now() - interval '1 second', starts_at = least(starts_at, now() - interval '2 seconds')
  where id = s.id;
  yeni := _current_season();
  IF yeni.number <> s.number + 1 THEN RAISE EXCEPTION '074: yeni sezon acilmali'; END IF;
  IF (select reward ->> 'slug' from season_tiers where season_id = yeni.id and track = 'premium' and tier = 3)
       <> 'captain_victory'
     OR (select reward ->> 'slug' from season_tiers where season_id = yeni.id and track = 'premium' and tier = 1)
       <> 'captain_cry' THEN
    RAISE EXCEPTION '074: atanan odul yeni sezonda olmali';
  END IF;
  IF (select reward ->> 'slug' from season_tiers where season_id = yeni.id and track = 'premium' and tier = 4)
       = 'captain_angry' THEN
    RAISE EXCEPTION '074: kaldirilan atama uygulanmamali';
  END IF;
  select count(*) into v_n from season_tiers where season_id = yeni.id and track = 'free'
    and reward ->> 'slug' in ('captain_victory', 'captain_cry');
  IF v_n <> 0 THEN RAISE EXCEPTION '074: ucretsiz yol degismemeli'; END IF;
  IF (select jsonb_agg(to_jsonb(t) order by t.tier, t.track) from season_tiers t where season_id = s.id) <> v_eski THEN
    RAISE EXCEPTION '074: eski sezon tablosu degismemeli';
  END IF;
END
$test$;
ROLLBACK;
