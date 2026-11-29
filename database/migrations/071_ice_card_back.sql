-- =====================================================================
-- 071 - BUZ KRISTALI KART ARKASI
-- =====================================================================
-- Teslim edilen gorselin (assets/v21/items/card_back_ice.png) katalog
-- satiri. Yalniz gorsel; mac gucu yok. Teklif TASLAK: fiyat oneridir,
-- yonetici onaylayip yayina alir.
-- KULLANICI VERISI: yalniz katalog satiri.
-- =====================================================================
insert into item_definitions (slug, kind, category, name, description, max_stack, duration_seconds, cosmetic_slot,
                              overflow_coins, params, sort_order) values
  ('card_back_ice', 'cosmetic', 'card_back', 'Kart arkası: Buz Kristali',
   'Paket açılışında buz kristalli kart sırtı.', null, null, 'card_back', 0, '{"shop": true}', 129)
on conflict (slug) do nothing;

insert into cosmetic_offers (id, item_slug, price_gems, status, sort_order) values
  ('offer_card_back_ice', 'card_back_ice', 120, 'draft', 52)
on conflict (id) do nothing;
