-- =====================================================================
-- 111: MAÇTA OYNANMIŞ KART DA TAKAS EDİLEBİLİR
-- =====================================================================
-- Hata: match_moves.user_card_id bağı silmeyi engelliyordu. Kart bir kez
-- bile oynandıysa submit_sbc() 23503 ile duruyor, oyuncu "Sunucuda bir
-- sorun oluştu" görüyordu (işlem geri alındığı için kart kaybolmuyordu).
--
-- Çözüm: kart eritilince hamledeki kopya kimliği boşalır. Hamlenin kartı,
-- mevkisi, sınıfı ve gücü ayrı sütunlarda durur; pas geçilen hamle
-- is_pass ile ayırt edilir. Süren maçtaki kart zaten kilitlidir, eritilmez.
--
-- Ayrıca görev adları ve açıklamaları doğru Türkçe yazılır (018 gibi).
-- Şartlara ve ödüllere dokunulmaz.
-- =====================================================================
alter table match_moves drop constraint if exists match_moves_user_card_id_fkey;
alter table match_moves add constraint match_moves_user_card_id_fkey
  foreign key (user_card_id) references user_cards(id) on delete set null;

update sbc_challenges g set name = y.ad, description = y.aciklama
from (values
  ('bronz-temizligi',    'Bronz Temizliği',    'Elinde biriken bronz kartları değerlendirme zamanı.'),
  ('gumus-yukseltme',    'Gümüş Yükseltme',    '11 gümüş kart ver, karşılığında paket kazan.'),
  ('uluslararasi-kadro', 'Uluslararası Kadro', 'Farklı uyruklardan en az 6 oyunculu bir kadro kur.'),
  ('lig-uzmani',         'Lig Uzmanı',         'Aynı ligden en az 8 kart topla.'),
  ('altin-standart',     'Altın Standart',     'Sadece altın ve üstü kartlar, yüksek güç. Ciddi bir yatırım.')
) y(slug, ad, aciklama)
where g.slug = y.slug;
