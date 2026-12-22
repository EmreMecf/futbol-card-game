-- =====================================================================
-- 094 - VERILEMEYEN BASLANGIC PAKETINI TAMAMLAMA
-- =====================================================================
-- Kayit sirasinda baslangic paketi ayri bir islemle verilir; o islem hata
-- verirse hesap acilir ama kartsiz (kadrosuz) kalirdi. Sunucu artik profil
-- istenirken (uygulama her acildiginda) kartsiz hesap icin bu fonksiyonu
-- cagirir.
--
-- YALNIZ BIR KEZ: paket daha once verildiyse (pack_openings kaydi) kartlari
-- sonradan bitmis olsa bile yeniden verilmez. Oyuncu satiri kilitlenir;
-- ayni anda gelen iki istek iki paket uretemez.
-- =====================================================================
create or replace function ensure_starter_pack(p_user_id uuid)
returns boolean
language plpgsql as $$
begin
  perform 1 from users where id = p_user_id and not is_banned for update;
  if not found
     or exists (select 1 from user_cards where owner_id = p_user_id)
     or exists (select 1 from pack_openings where user_id = p_user_id and pack_slug = 'starter') then
    return false;
  end if;
  perform grant_starter_pack(p_user_id);
  return true;
end;
$$;

comment on function ensure_starter_pack(uuid) is
  '094: kayitta verilemeyen baslangic paketini bir kez tamamlar; verdiyse true.';
