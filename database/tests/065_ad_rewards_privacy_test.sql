-- 065: stil puanı (reklam ödülü, kozmetik alımı), maç sonu teklifi, gösterim anında maç koruması, rıza geçmişi
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  b uuid := (select id from users where username = 'dbtest_2');
  r jsonb;
  s1 uuid;
  v_match uuid;
  v_coins int;
  v_gems int;
  v_paid int;
  v_hata text;
BEGIN
  update users set created_at = now() - interval '3 days' where id in (a, b);
  perform set_monetization_config(jsonb_build_object('monetization_enabled', true, 'rewarded_ads_enabled', true,
    'daily_reward_ads_enabled', true, 'post_match_ads_enabled', true, 'cosmetic_shop_enabled', true,
    'rollout_percent', 100), 'dbtest', '065');
  v_coins := (select coins from users where id = a);
  v_gems := (select gems from users where id = a);
  v_paid := (select paid_gems from users where id = a);

  -- ---------- GÖSTERİM ANINDA MAÇ KORUMASI ----------
  s1 := (ad_session_create(a, 'daily_reward', 'android', '1.0.0') ->> 'session_id')::uuid;
  -- Reklam yüklenirken maç başlar
  perform find_match(b, (select id from decks where owner_id = b and is_active limit 1), '{}');
  perform find_match(a, (select id from decks where owner_id = a and is_active limit 1), '{}');
  v_match := get_active_match_id(a);
  IF v_match IS NULL THEN RAISE EXCEPTION '065: mac baslamadi'; END IF;
  r := ad_session_client_event(a, s1, 'shown');
  IF (r ->> 'can_show')::boolean OR r ->> 'reason' <> 'in_match' OR r ->> 'status' <> 'cancelled' THEN
    RAISE EXCEPTION '065: mac sirasinda reklam acilmamali: %', r;
  END IF;
  IF (ad_eligibility(a, 'daily_reward', 'android', '1.0.0') ->> 'used_today')::int <> 0 THEN
    RAISE EXCEPTION '065: engellenen reklam hak dusurmemeli';
  END IF;
  -- Maç sırasında yeni oturum da yok
  BEGIN
    perform ad_session_create(a, 'daily_reward', 'android', '1.0.0');
    RAISE EXCEPTION '065: mac sirasinda oturum acilmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'ad_not_eligible: in_match%' THEN RAISE; END IF;
  END;

  -- ---------- MAÇ SONU TEKLİFİ ----------
  perform surrender_match(b, v_match);
  s1 := (ad_session_create(a, 'post_match', 'android', '1.0.0', v_match::text) ->> 'session_id')::uuid;
  r := ad_session_client_event(a, s1, 'shown');
  IF NOT (r ->> 'can_show')::boolean THEN RAISE EXCEPTION '065: mac bittikten sonra gosterilebilmeli: %', r; END IF;
  perform ad_session_client_event(a, s1, 'earned');
  -- Maçın kendi ödülleri sayılmasın: bakiyeler reklam ödülünden hemen önce
  v_coins := (select coins from users where id = a);
  v_gems := (select gems from users where id = a);
  v_paid := (select paid_gems from users where id = a);
  r := ad_ssv_grant('tx-065-1', s1::text, a::text, 1, 'unit', 1);
  IF r ->> 'outcome' <> 'granted' OR (select style_points from users where id = a) <> 5 THEN
    RAISE EXCEPTION '065: mac sonu 5 stil puani vermeli: %', r;
  END IF;
  r := ad_session_status(a, s1);
  IF (r ->> 'style_points_after')::int <> 5 THEN RAISE EXCEPTION '065: durumda stil puani olmali: %', r; END IF;
  -- Güç zinciri değişmedi
  IF (select coins from users where id = a) <> v_coins OR (select gems from users where id = a) <> v_gems
     OR (select paid_gems from users where id = a) <> v_paid THEN
    RAISE EXCEPTION '065: reklam altin/elmas vermemeli';
  END IF;
  -- Maç başına bir kez
  BEGIN
    perform ad_session_create(a, 'post_match', 'android', '1.0.0', v_match::text);
    RAISE EXCEPTION '065: ayni mac icin ikinci teklif olmamali';
  EXCEPTION WHEN others THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata LIKE '065:%' THEN RAISE; END IF;
  END;

  -- ---------- STİL PUANIYLA KOZMETİK ----------
  BEGIN
    perform buy_cosmetic_with_style(a, 'offer_frame_emerald', 'android', '1.0.0', 'stil-0001');
    RAISE EXCEPTION '065: yetersiz puanla alinmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'not_enough_style_points:%' THEN RAISE; END IF;
  END;
  perform _style_add(a, 100, 'test', 'x', 'test-065-puan');
  BEGIN
    perform buy_cosmetic_with_style(a, 'offer_frame_neon', 'android', '1.0.0', 'stil-0002');
    RAISE EXCEPTION '065: stil fiyati olmayan teklif puanla satilmamali';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'offer_not_available:%' THEN RAISE; END IF;
  END;
  r := buy_cosmetic_with_style(a, 'offer_frame_emerald', 'android', '1.0.0', 'stil-0003');
  IF (r ->> 'style_spent')::int <> 100 OR (select style_points from users where id = a) <> 5
     OR _item_qty(a, 'frame_emerald') <> 1 OR (select gems from users where id = a) <> v_gems THEN
    RAISE EXCEPTION '065: stil puaniyla alinmali, elmas degismemeli: %', r;
  END IF;
  r := buy_cosmetic_with_style(a, 'offer_frame_emerald', 'android', '1.0.0', 'stil-0003');
  IF NOT coalesce((r ->> 'replay')::boolean, false) OR (select style_points from users where id = a) <> 5 THEN
    RAISE EXCEPTION '065: tekrar ikinci kez harcamamali';
  END IF;
  -- Elmasla alım eskisi gibi çalışır (kayıt kısıtı)
  update users set gems = 500 where id = a;
  perform buy_cosmetic(a, 'offer_frame_neon', 'android', '1.0.0', 'elmas-065-1');

  -- ---------- GİZLİLİK ----------
  r := privacy_preferences(a);
  IF (r ->> 'personalized_ads')::boolean OR (r ->> 'analytics')::boolean THEN
    RAISE EXCEPTION '065: varsayilan riza yok olmali: %', r;
  END IF;
  r := set_privacy_preference(a, 'personalized_ads', true, 'taslak-1', 'settings', 'android');
  r := set_privacy_preference(a, 'personalized_ads', false, 'taslak-1', 'settings', 'android');
  IF (r ->> 'personalized_ads')::boolean THEN RAISE EXCEPTION '065: son tercih gecerli olmali'; END IF;
  IF (select count(*) from user_privacy_consents where user_id = a) <> 2 THEN RAISE EXCEPTION '065: gecmis tutulmali'; END IF;
  BEGIN
    update user_privacy_consents set granted = true where user_id = a;
    RAISE EXCEPTION '065: riza kaydi degistirilememeli';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_hata = MESSAGE_TEXT;
    IF v_hata NOT LIKE 'Riza kaydi%' THEN RAISE; END IF;
  END;
END
$test$;
ROLLBACK;
