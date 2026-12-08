-- Regression: correct names, stable IDs/slug, position and rarity.
BEGIN;
DO $test$
DECLARE
  v_bad int;
BEGIN
  SELECT count(*) INTO v_bad
  FROM (VALUES
    ('bronz-defans-tom-baker', 'Tom Baker', 'Tessa Baker'),
    ('bronz-orta-alvaro-navarro', 'Alvaro Navarro', 'Alba Navarro'),
    ('bronz-orta-facundo-ortega', 'Facundo Ortega', 'Lucia Ortega'),
    ('bronz-forvet-julian-weber', 'Julian Weber', 'Julia Weber'),
    ('gumus-orta-emiliano-molina', 'Emiliano Molina', 'Emilia Molina'),
    ('gumus-forvet-theo-fontaine', 'Theo Fontaine', 'Thea Fontaine'),
    ('altin-defans-bruno-almeida', 'Bruno Almeida', 'Bruna Almeida'),
    ('altin-defans-joost-bos', 'Joost Bos', 'Jolien Bos'),
    ('altin-orta-moussa-sow', 'Moussa Sow', 'Awa Sow'),
    ('altin-orta-cenk-dogan', 'Cenk Dogan', 'Ceren Dogan'),
    ('altin-orta-niklas-krause', 'Niklas Krause', 'Nina Krause'),
    ('diamond-defans-volkan-aydin', 'Volkan Aydin', 'Selin Aydin'),
    ('diamond-defans-iker-castillo', 'Iker Castillo', 'Irene Castillo'),
    ('diamond-orta-maximilian-winkler', 'Maximilian Winkler', 'Mila Winkler'),
    ('diamond-orta-federico-bruno', 'Federico Bruno', 'Federica Bruno')
  ) v(slug, old_name, new_name)
  LEFT JOIN cards c ON c.slug = v.slug
  LEFT JOIN cards_identity_archive a ON a.card_id = c.id
  WHERE c.id IS NULL OR c.full_name IS DISTINCT FROM v.new_name
     OR a.card_id IS NULL OR a.slug IS DISTINCT FROM v.slug
     OR a.full_name IS DISTINCT FROM v.old_name
     OR a.position IS DISTINCT FROM c.position
     OR a.tier IS DISTINCT FROM c.tier;
  IF v_bad <> 0 THEN
    RAISE EXCEPTION '077: renamed card identity mismatch on % rows', v_bad;
  END IF;
  RAISE NOTICE '077 OK: 15 display names corrected without changing card identity';
END;
$test$;
ROLLBACK;
