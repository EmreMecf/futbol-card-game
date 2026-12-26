-- 125: gece yarısı fiyat değişimi, kaybolan cevap ve eski uygulama.
BEGIN;
DO $test$
DECLARE u uuid; u2 uuid; o jsonb; dun text; r jsonb; r2 jsonb; altin int; kart int;
BEGIN
  insert into economy_config_versions (kind, version, payload, note)
    select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{"daily_shop":true}', 'test'
    from economy_config_versions where kind = 'feature_flags';
  select id into u from users where username = 'dbtest_1';
  select id into u2 from users where username = 'dbtest_2';
  update users set coins = 50000 where id in (u, u2);
  select count(*) into kart from user_cards where owner_id = u;
  o := daily_shop_offer();
  dun := daily_shop_offer(game_day() - 1) ->> 'offer_id';
  IF o ->> 'offer_id' <> game_day() || ':' || (o ->> 'pack_slug') || ':' || (o ->> 'discounted_price')
     OR daily_shop_status(u) ->> 'offer_id' <> o ->> 'offer_id' THEN RAISE EXCEPTION 'BASARISIZ kimlik: %', o; END IF;

  -- 23.59'da görülen teklif 00.01'de onaylanır; ya da fiyat bu arada değişir
  FOREACH dun IN ARRAY ARRAY[dun, (o ->> 'day') || ':' || (o ->> 'pack_slug') || ':1'] LOOP
    BEGIN
      perform buy_daily_offer(u, dun, 'anahtar-eski');
      RAISE EXCEPTION 'BASARISIZ eski teklif satıldı: %', dun;
    EXCEPTION WHEN raise_exception THEN
      IF sqlerrm NOT LIKE 'offer_changed:%' THEN RAISE; END IF;
    END;
  END LOOP;
  IF (select coins from users where id = u) <> 50000 OR (select count(*) from user_cards where owner_id = u) <> kart
     OR exists (select 1 from daily_shop_purchases where user_id = u)
     OR exists (select 1 from economy_ledger where user_id = u and entry_type = 'daily_shop') THEN
    RAISE EXCEPTION 'BASARISIZ geçersiz alış iz bıraktı'; END IF;
  IF daily_offer_order(u, 'anahtar-eski') IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ olmayan sipariş bulundu'; END IF;

  -- Yeni teklif onaylanır; cevap kaybolur ve sorulur
  r := buy_daily_offer(u, o ->> 'offer_id', 'anahtar-1');
  altin := (select coins from users where id = u);
  IF altin <> 50000 - (o ->> 'discounted_price')::int THEN RAISE EXCEPTION 'BASARISIZ fiyat %', altin; END IF;
  select count(*) into kart from user_cards where owner_id = u;
  update users set coins = coins - 7 where id = u;   -- arada başka harcama
  r2 := daily_offer_order(u, 'anahtar-1');
  IF r2 -> 'pack' -> 'cards' <> r -> 'pack' -> 'cards' OR (r2 -> 'pack' ->> 'coins_left')::int <> altin - 7 THEN
    RAISE EXCEPTION 'BASARISIZ sipariş sonucu %', r2 -> 'pack' ->> 'coins_left'; END IF;
  -- Aynı anahtarla tekrar: yeni alış değil, ilk sonuç (teklif kimliği değişmiş olsa da)
  r2 := buy_daily_offer(u, o ->> 'offer_id', 'anahtar-1');
  IF r2 -> 'pack' -> 'cards' <> r -> 'pack' -> 'cards' OR (select coins from users where id = u) <> altin - 7
     OR (select count(*) from user_cards where owner_id = u) <> kart THEN RAISE EXCEPTION 'BASARISIZ tekrar harcadı'; END IF;
  -- Başka oyuncu bu anahtarla sonucu göremez
  IF daily_offer_order(u2, 'anahtar-1') IS NOT NULL THEN RAISE EXCEPTION 'BASARISIZ başkasının siparişi görünüyor'; END IF;
  BEGIN
    perform buy_daily_offer(u, o ->> 'offer_id', 'anahtar-2');
    RAISE EXCEPTION 'BASARISIZ günde ikinci alış';
  EXCEPTION WHEN raise_exception THEN IF sqlerrm NOT LIKE 'offer_used:%' THEN RAISE; END IF; END;

  -- Eski uygulama ve eski sunucu: kimlik yok
  perform buy_daily_offer(u2);
  IF (select count(*) from daily_shop_purchases where user_id = u2) <> 1 THEN RAISE EXCEPTION 'BASARISIZ eski istemci'; END IF;
END $test$;
ROLLBACK;
