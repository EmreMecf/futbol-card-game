-- 077: Correct display names of 15 fictional footballers with female character art.
-- Visually reviewed current catalog portraits, see test/ui_v21/v21_characters_test.dart.
-- Do not edit 010, slugs, IDs, stats, tiers, positions, art, or ownership.
DO $migration$
DECLARE
  r record;
BEGIN
  FOR r IN SELECT * FROM (VALUES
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
  ) AS v(slug, old_name, new_name)
  LOOP
    IF NOT EXISTS (SELECT 1 FROM cards c WHERE c.slug = r.slug
                   AND c.full_name IN (r.old_name, r.new_name)) THEN
      RAISE EXCEPTION '077: missing or unexpected card identity: %', r.slug;
    END IF;
    IF EXISTS (SELECT 1 FROM cards c WHERE c.slug <> r.slug AND c.full_name = r.new_name) THEN
      RAISE EXCEPTION '077: name collision: %', r.new_name;
    END IF;
    UPDATE cards c SET full_name = r.new_name
    WHERE c.slug = r.slug AND c.full_name = r.old_name;
  END LOOP;
END;
$migration$;
