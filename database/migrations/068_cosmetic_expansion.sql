-- =====================================================================
-- 068 - YENI KOZMETIK TURLERI (Gorev 4)
-- =====================================================================
-- Kart arkasi, stadyum temasi, forma, gol kutlamasi, mac girisi, kart acilis
-- efekti. Yalniz oyunda GERCEKTEN cizilenler satilir (istemci testi bu
-- dosyadaki satirlari cizim fonksiyonlariyla karsilastirir). Telafi 0 altin
-- (elmas -> altin yolu kapali). Magaza bayragi kapali kaldikca gorunmez.
-- KULLANICI VERISI: yalniz katalog satiri; mevcut kozmetikler korunur.
-- =====================================================================
insert into item_definitions (slug, kind, category, name, description, max_stack, duration_seconds, cosmetic_slot,
                              overflow_coins, params, sort_order) values
  ('card_back_nebula', 'cosmetic', 'card_back', 'Kart arkası: Nebula',
   'Paket açılışında kendi kart sırtın.', null, null, 'card_back', 0, '{"shop": true}', 120),
  ('card_back_gold', 'cosmetic', 'card_back', 'Kart arkası: Altın Yaldız',
   'Paket açılışında altın kart sırtı.', null, null, 'card_back', 0, '{"shop": true}', 121),
  ('stadium_sunset', 'cosmetic', 'stadium_theme', 'Stadyum: Gün Batımı',
   'Ana sayfa ve maç ekranında gün batımı göğü.', null, null, 'stadium', 0, '{"shop": true}', 122),
  ('stadium_aurora', 'cosmetic', 'stadium_theme', 'Stadyum: Kuzey Işıkları',
   'Ana sayfa ve maç ekranında yeşil-mavi gök.', null, null, 'stadium', 0, '{"shop": true}', 123),
  ('kit_royal', 'cosmetic', 'kit', 'Forma: Kraliyet', 'Profil avatarında mor forma renkleri.',
   null, null, 'kit', 0, '{"shop": true}', 124),
  ('kit_flame', 'cosmetic', 'kit', 'Forma: Alev', 'Profil avatarında kırmızı forma renkleri.',
   null, null, 'kit', 0, '{"shop": true}', 125),
  ('goal_flames', 'cosmetic', 'goal_anim', 'Gol kutlaması: Alevler',
   'Turu kazandığında alevli kutlama.', null, null, 'goal', 0, '{"shop": true}', 126),
  ('intro_lightning', 'cosmetic', 'match_intro', 'Maç girişi: Yıldırım',
   'Maçın başında yıldırım girişi.', null, null, 'intro', 0, '{"shop": true}', 127),
  ('reveal_shockwave', 'cosmetic', 'reveal_effect', 'Açılış efekti: Halka Dalgası',
   'Paket açarken kartın çevresinde dalga.', null, null, 'reveal', 0, '{"shop": true}', 128)
on conflict (slug) do nothing;

insert into cosmetic_offers (id, item_slug, price_gems, price_style, sort_order) values
  ('offer_card_back_nebula', 'card_back_nebula', 100, 180, 50),
  ('offer_card_back_gold', 'card_back_gold', 140, null, 51),
  ('offer_stadium_sunset', 'stadium_sunset', 150, null, 60),
  ('offer_stadium_aurora', 'stadium_aurora', 150, null, 61),
  ('offer_kit_royal', 'kit_royal', 80, 120, 70),
  ('offer_kit_flame', 'kit_flame', 80, 120, 71),
  ('offer_goal_flames', 'goal_flames', 160, null, 80),
  ('offer_intro_lightning', 'intro_lightning', 160, null, 81),
  ('offer_reveal_shockwave', 'reveal_shockwave', 120, null, 82)
on conflict (id) do nothing;