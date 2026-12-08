-- 078: all users can select the 5 free avatars, locked paid avatars are denied.
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username='dbtest_1');
  b uuid := (select id from users where username='dbtest_2');
  v_err text;
  v_coins int;
  v_gems int;
BEGIN
  IF (SELECT count(*) FROM item_definitions WHERE cosmetic_slot='avatar')<>20
    OR (SELECT count(*) FROM item_definitions WHERE cosmetic_slot='avatar' AND params->>'free'='true')<>5
    OR (SELECT count(*) FROM cosmetic_offers WHERE item_slug LIKE 'avatar_%')<>10
    OR (SELECT count(*) FROM item_definitions WHERE cosmetic_slot='avatar' AND params->>'pass'='true')<>5
    OR EXISTS(SELECT 1 FROM item_definitions WHERE cosmetic_slot='avatar' AND (overflow_coins<>0 OR kind<>'cosmetic'))
  THEN RAISE EXCEPTION '078 invalid avatar catalog'; END IF;
  SELECT coins,gems INTO v_coins,v_gems FROM users WHERE id=a;
  PERFORM equip_cosmetic(a,'avatar_01');
  PERFORM equip_cosmetic(a,'avatar_01');
  IF _item_qty(a,'avatar_01')<>1 OR equipped_avatars(ARRAY[a,b])->>a::text<>'avatar_01'
  THEN RAISE EXCEPTION '078 free equip and replay'; END IF;
  PERFORM equip_cosmetic(a,'avatar_05');
  IF equipped_avatars(ARRAY[a,b])->>a::text<>'avatar_05'
  THEN RAISE EXCEPTION '078 switch free avatar'; END IF;
  IF EXISTS(SELECT 1 FROM users WHERE id=a AND (coins<>v_coins OR gems<>v_gems))
  THEN RAISE EXCEPTION '078 free avatar charged balance'; END IF;
  BEGIN
    PERFORM equip_cosmetic(a,'avatar_06');
    RAISE EXCEPTION '078 unowned avatar allowed';
  EXCEPTION WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_err=MESSAGE_TEXT;
    IF v_err NOT LIKE 'not_enough_items:%' THEN RAISE; END IF;
  END;
  PERFORM grant_item(a,'avatar_06',1,'dbtest','078','078-avatar-six');
  PERFORM equip_cosmetic(a,'avatar_06');
  IF equipped_avatars(ARRAY[a,b])->>a::text<>'avatar_06'
  THEN RAISE EXCEPTION '078 owned premium equip failed'; END IF;
  IF equipped_avatars(ARRAY[b]) ? a::text THEN RAISE EXCEPTION '078 unrelated id returned'; END IF;
  RAISE NOTICE '078 OK: avatar catalog, free ownership, premium lock, public display';
END
$test$;
ROLLBACK;
