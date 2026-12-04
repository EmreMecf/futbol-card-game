-- =====================================================================
-- 072 - HESAP SILME
-- =====================================================================
-- Oyuncu kendi hesabini siler (Apple ve Google magaza zorunlulugu).
--
-- YONTEM: users satiri SILINMEZ, kisisel veriden arindirilir. Cunku
--   * matches / match_players oyuncuya "on delete cascade" bagli: satiri
--     silmek RAKIPLERIN mac gecmisini de silerdi,
--   * satin alma kayitlari mali ve hukuki nedenlerle saklanir
--     (purchase_transactions "on delete restrict").
--
-- SILINEN: e-posta, sifre, kullanici adi, avatar, bagli Google/Apple
-- kimlikleri, oturum jetonlari (IP ve cihaz bilgisiyle), arkadasliklar,
-- davetler, bekleyen odalar ve kuyruk, takilan kozmetikler, emoji destesi
-- ve gonderimleri, deney atamalari, istek anahtarlari. Analitik olaylarin
-- oyuncu bagi koparilir.
-- SAKLANAN (adsiz hesaba bagli): satin alma ve iade kayitlari, ekonomi
-- defterleri, mac gecmisi, reklam odul oturumlari (suistimal onleme),
-- rizalarin gecmisi (ispat). Bakiyeler degistirilmez; hesaba erisilemez.
--
-- Yalniz bu fonksiyonu cagiran hesap etkilenir; migration veri degistirmez.
-- =====================================================================

alter table users add column if not exists deleted_at timestamptz;
comment on column users.deleted_at is '072: oyuncunun hesabini sildigi an. Dolu ise hesap adsizlastirilmistir.';

create or replace function account_deletion_info(p_user_id uuid)
returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'deleted', u.deleted_at is not null,
    'active_match', get_active_match_id(u.id) is not null,
    'is_admin', exists (select 1 from admin_users a where a.user_id = u.id and a.revoked_at is null),
    'providers', coalesce((select jsonb_agg(i.provider order by i.provider)
                           from user_identities i where i.user_id = u.id), '[]'::jsonb),
    'gems', u.gems,
    'paid_gems', u.paid_gems,
    'purchases', (select count(*)::int from purchase_transactions t where t.user_id = u.id))
  from users u where u.id = p_user_id;
$$;

-- Hesabi siler. Tekrar cagrilmasi zararsizdir. Kimlik dogrulamasi
-- (sifre ya da Google/Apple) CAGIRAN SUNUCUNUN gorevidir.
create or replace function delete_account(p_user_id uuid)
returns jsonb
language plpgsql as $$
declare
  u      users%rowtype;
  v_kod  text;
  v_ad   text;
begin
  -- Eslestirme ile ayni kilit: silinirken yeni mac kurulamaz
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  select * into u from users where id = p_user_id for update;
  if not found or u.is_bot then raise exception 'account_not_found: Hesap bulunamadi.'; end if;
  if u.deleted_at is not null then
    return jsonb_build_object('deleted', true, 'replay', true);
  end if;
  if exists (select 1 from admin_users where user_id = p_user_id and revoked_at is null) then
    raise exception 'account_admin: Yonetici hesabi silinmeden once yetki kaldirilmali.';
  end if;
  if get_active_match_id(p_user_id) is not null then
    raise exception 'account_active_match: Suren macini bitir ya da teslim ol, sonra tekrar dene.';
  end if;

  -- Bekleyen oda, davet, kuyruk
  for v_kod in select invite_code from friend_rooms
               where status = 'waiting' and (host_id = p_user_id or guest_id = p_user_id) loop
    perform friend_room_leave(p_user_id, v_kod);
  end loop;
  update friend_challenges set status = 'cancelled', responded_at = now()
  where status = 'pending' and (from_id = p_user_id or to_id = p_user_id);
  delete from matchmaking_queue where user_id = p_user_id;
  delete from friendships where user_low = p_user_id or user_high = p_user_id;

  -- Kimlik ve oturum
  delete from user_identities where user_id = p_user_id;
  delete from refresh_tokens where user_id = p_user_id;
  delete from idempotency_keys where user_id = p_user_id;

  -- Gorunum ve davranis verisi
  delete from user_equipped where user_id = p_user_id;
  delete from user_emote_deck where user_id = p_user_id;
  delete from match_emotes where user_id = p_user_id;
  delete from experiment_assignments where user_id = p_user_id;
  update monetization_events set user_id = null where user_id = p_user_id;

  -- Adsizlastir. is_banned: liderlik, arama, acik profil ve eslestirme
  -- bu hesabi zaten disarida birakir. Sifre ozeti hicbir sifreyle eslesmez.
  v_ad := 'silindi_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12);
  update users set
    email = 'silindi-' || id || '@silinmis.invalid',
    password_hash = '!silindi',
    username = v_ad,
    avatar_url = null,
    last_seen_at = null,
    is_banned = true,
    ban_reason = 'account_deleted',
    deleted_at = now(),
    updated_at = now()
  where id = p_user_id;

  return jsonb_build_object('deleted', true);
end;
$$;
