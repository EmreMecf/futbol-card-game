-- 094: kayitta verilemeyen baslangic paketi bir kez tamamlanir
BEGIN;
DO $test$
DECLARE
  u uuid;
  v_kart int;
BEGIN
  insert into users (email, password_hash, username) values ('sp@test.local', 'x', 'dbtest_sp') returning id into u;

  IF NOT ensure_starter_pack(u) THEN RAISE EXCEPTION '094: kartsiz hesaba paket verilmedi'; END IF;
  select count(*) into v_kart from user_cards where owner_id = u;
  IF v_kart < squad_size() THEN RAISE EXCEPTION '094: eksik paket (% kart)', v_kart; END IF;
  IF (select count(*) from deck_cards dc join decks d on d.id = dc.deck_id where d.owner_id = u and d.is_active) <> squad_size() THEN
    RAISE EXCEPTION '094: baslangic kadrosu kurulmadi';
  END IF;

  -- Ikinci acilis ek kart uretmez
  IF ensure_starter_pack(u) THEN RAISE EXCEPTION '094: paket ikinci kez verildi'; END IF;
  IF (select count(*) from user_cards where owner_id = u) <> v_kart THEN RAISE EXCEPTION '094: kart sayisi degisti'; END IF;

  -- Kartlari sonradan biten oyuncu paketi yeniden alamaz
  delete from deck_cards where deck_id in (select id from decks where owner_id = u);
  delete from user_cards where owner_id = u;
  IF ensure_starter_pack(u) THEN RAISE EXCEPTION '094: kartlari biten oyuncuya yeniden verildi'; END IF;

  -- Askidaki / silinmis hesaba ve olmayan oyuncuya verilmez
  insert into users (email, password_hash, username, is_banned) values ('sp2@test.local', 'x', 'dbtest_sp2', true) returning id into u;
  IF ensure_starter_pack(u) OR ensure_starter_pack(gen_random_uuid()) THEN RAISE EXCEPTION '094: yetkisiz hesaba verildi'; END IF;

  RAISE NOTICE '094: TAMAM';
END $test$;
ROLLBACK;
