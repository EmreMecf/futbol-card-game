-- =====================================================================
-- 121: GÜNÜN MAÇI'NDA GERÇEK RAKİP 20 SANİYE ARANIR
-- =====================================================================
-- 120 on saniye arıyordu; proje sahibi süreyi az buldu (25.12.2026).
-- Rakip çıkarsa yine hemen eşleşir; süre yalnız bot gelmeden önceki
-- beklemedir.
-- =====================================================================
create or replace function _daily_match_wait_seconds() returns int language sql immutable as $$ select 20 $$;
