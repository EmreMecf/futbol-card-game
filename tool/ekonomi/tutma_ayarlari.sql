-- tutma_simulasyonu.py'nin okuduğu ayar kopyası. Göçleri tam olan YEREL
-- veritabanında çalıştırılır:
--   psql -X -At -f tool/ekonomi/tutma_ayarlari.sql > tool/ekonomi/tutma_ayarlari.json
select jsonb_pretty(jsonb_build_object(
  'sandik', (select payload - 'extras' - 'extras_book_tiers' from economy_config_versions where kind = 'chest_rules' order by version desc limit 1),
  'seviye', (select payload from economy_config_versions where kind = 'level_rules' order by version desc limit 1),
  'mac_enerjisi', (select payload from economy_config_versions where kind = 'match_energy' order by version desc limit 1),
  'odul_enerjisi', (select payload from economy_config_versions where kind = 'reward_energy' order by version desc limit 1),
  'baslangic_altini', (select column_default::int from information_schema.columns where table_schema = 'public' and table_name = 'users' and column_name = 'coins'),
  'paketler', (select jsonb_object_agg(slug, jsonb_build_object('fiyat', price_coins, 'kart', card_count, 'oran', tier_weights)) from pack_types),
  'kartlar', (select jsonb_object_agg(tier, n) from (select tier, count(*) n from cards group by tier) k),
  'albumler', (select jsonb_agg(jsonb_build_object('no', a, 'seviye', t)) from (select c.set_no a, k.tier t from album_catalog() c join cards k on k.slug = c.slug) x)
));
