-- =====================================================================
-- 124: PAKET ORANLARI — ELMAS VE EFSANE DAHA ZOR (kullanıcı onaylı, 26.12.2026)
-- =====================================================================
-- Ucuz paket alıp zayıf kartları kart takasında vermek, takasın ödül
-- paketleri yüzünden elit karta en ucuz yoldu; elmasla altın alan oyuncu
-- kısa sürede birkaç Efsane topluyordu. Çözüm: kart sayısı, fiyat ve takas
-- koşulları aynı; Elmas ve Efsane oranı düşer.
--
-- Mağaza paketlerinde Altın oranı DEĞİŞMEZ; düşen pay Bronz ve Gümüşe gider.
-- Takas paketlerinde yalnız Altın ve üstü olduğundan pay Altına gider.
-- Ağırlıklar on binde birdir, her paketin toplamı 10000'dir. Mağaza ekranı
-- oranları buradan okur. Sandıklar ve oyuncuların kartları değişmez.
-- =====================================================================

update pack_types p set
  tier_weights = y.agirlik,
  description  = coalesce(y.aciklama, p.description)
from (values
  ('standard',    '{"bronze":5610,"silver":3000,"gold":1300,"diamond":85,"legend":5}'::jsonb,
                  'Legend çıkma ihtimali iki binde bir.'),
  -- "En az bir Altın" yazıyordu; açılışta böyle bir garanti yok
  ('premium',     '{"bronze":2000,"silver":4050,"gold":3500,"diamond":420,"legend":30}',
                  'Belirgin şekilde daha yüksek ihtimaller.'),
  ('squad',       '{"bronze":4162,"silver":3500,"gold":2200,"diamond":130,"legend":8}', null),
  ('sbc_gold',    '{"gold":9470,"diamond":500,"legend":30}', null),
  ('sbc_premium', '{"gold":8900,"diamond":1000,"legend":100}',
                  'Görev ödülü. Bütün kartlar Altın ve üstü.')
) y(slug, agirlik, aciklama)
where p.slug = y.slug;
