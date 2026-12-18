-- =====================================================================
-- 090 — YENİ OYUNCU HUNİSİ (tanıtım ve reklam kararları için)
-- =====================================================================
-- Amaç: yeni gelen oyuncunun hangi adımda oyunu bıraktığını görmek.
-- Reklama para vermeden önce bu huninin sağlıklı olması gerekir.
--
--   1) users.signup_platform / users.signup_locale : kayıt anındaki
--      platform (android | ios | web | other) ve cihaz dili/bölgesi
--      (ör. "pt-BR"). Kişisel veri değildir; ülke/dil bazında huniyi
--      ayırmak için tutulur. Eski hesaplarda boş kalır (geriye dönük
--      doldurulmaz).
--   2) admin_funnel(actor, days) : son N günde kayıt olan gerçek
--      oyuncuların adım adım ilerlemesi; toplam, platform ve ülke kırılımı.
--
-- Adımlar (her biri öncekinden bağımsız sayılır):
--   registered    : kayıt oldu
--   academy_done  : kaptan akademisini (076) ya da eski öğreticiyi (042) bitirdi
--   first_match   : öğretici dışında en az 1 maçı bitirdi
--   first_win     : öğretici dışında en az 1 maç kazandı
--   first_pack    : en az 1 paket açtı (başlangıç paketi sayılmaz)
--   five_matches  : öğretici dışında en az 5 maç bitirdi
--   d1 / d7       : kayıttan 1 / 7 gün sonra maç oynadı. Günü dolmamış
--                   oyuncu bu orana girmez (_retention ile aynı tanım).
--
-- Kurallar:
--   * Okuma viewer rolü ister.
--   * Botlar ve hesabını silenler sayılmaz.
--   * Yalnız okuma yapar; hiçbir kaydı değiştirmez.
-- =====================================================================

alter table users add column if not exists signup_platform text;
alter table users add column if not exists signup_locale text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'users_signup_platform_check') then
    alter table users add constraint users_signup_platform_check
      check (signup_platform is null or signup_platform in ('android', 'ios', 'web', 'other'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'users_signup_locale_check') then
    alter table users add constraint users_signup_locale_check
      check (signup_locale is null or signup_locale ~ '^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8}){0,3}$');
  end if;
end $$;

comment on column users.signup_platform is '090: kayıt anındaki platform (android | ios | web | other).';
comment on column users.signup_locale is '090: kayıt anındaki cihaz dili ve bölgesi, BCP-47 (ör. tr-TR, pt-BR).';

create index if not exists idx_matches_p1_finished on matches (player1_id) where status = 'finished' and mode <> 'tutorial';
create index if not exists idx_matches_p2_finished on matches (player2_id) where status = 'finished' and mode <> 'tutorial';
create index if not exists idx_pack_openings_user on pack_openings (user_id);

-- Ülke: dil etiketinin bölge kısmı (pt-BR -> BR); yoksa dil (tr -> tr)
create or replace function _signup_country(p_locale text) returns text
language sql immutable as $$
  select case
    when p_locale is null then 'bilinmiyor'
    when p_locale ~ '-[A-Za-z]{2}(-|$)' then upper(substring(p_locale from '-([A-Za-z]{2})(?:-|$)'))
    else lower(split_part(p_locale, '-', 1))
  end;
$$;

create or replace function admin_funnel(p_actor uuid, p_days int default 30) returns jsonb
language plpgsql stable as $$
declare
  v_gun int := least(greatest(coalesce(p_days, 30), 1), 180);
  v_bas date;
  v_sonuc jsonb;
begin
  perform _admin_require(p_actor, 'viewer');
  v_bas := current_date - v_gun + 1;

  with kohort as (
    select u.id, u.created_at::date as d,
           coalesce(u.signup_platform, 'bilinmiyor') as platform,
           _signup_country(u.signup_locale) as ulke
    from users u
    where not u.is_bot and u.deleted_at is null and u.created_at::date >= v_bas
  ), maclar as (
    select x.uid, count(*) as mac, count(*) filter (where x.kazanan = x.uid) as galibiyet
    from (
      select m.player1_id as uid, m.winner_id as kazanan from matches m
      join kohort k on k.id = m.player1_id
      where m.status = 'finished' and m.mode <> 'tutorial'
      union all
      select m.player2_id, m.winner_id from matches m
      join kohort k on k.id = m.player2_id
      where m.status = 'finished' and m.mode <> 'tutorial'
    ) x group by x.uid
  ), aktif as (
    select a.user_id, a.day from _active_days(v_bas) a
  ), kisi as (
    select k.id, k.platform, k.ulke,
      (exists (select 1 from user_academy ua where ua.user_id = k.id and ua.step = -1)
        or exists (select 1 from user_tutorial ut where ut.user_id = k.id and ut.completed_at is not null)) as akademi,
      coalesce(mc.mac, 0) as mac,
      coalesce(mc.galibiyet, 0) as galibiyet,
      exists (select 1 from pack_openings p where p.user_id = k.id) as paket,
      case when k.d + 1 < current_date then
        exists (select 1 from aktif a where a.user_id = k.id and a.day = k.d + 1) end as d1,
      case when k.d + 7 < current_date then
        exists (select 1 from aktif a where a.user_id = k.id and a.day = k.d + 7) end as d7
    from kohort k left join maclar mc on mc.uid = k.id
  ), satir as (
    select 'toplam'::text as boyut, 'Tümü'::text as grup, * from kisi
    union all select 'platform', platform, * from kisi
    union all select 'ulke', ulke, * from kisi
  ), ozet as (
    select boyut, grup,
      count(*) as registered,
      count(*) filter (where akademi) as academy_done,
      count(*) filter (where mac >= 1) as first_match,
      count(*) filter (where galibiyet >= 1) as first_win,
      count(*) filter (where paket) as first_pack,
      count(*) filter (where mac >= 5) as five_matches,
      count(d1) as d1_cohort, count(*) filter (where d1) as d1_returned,
      count(d7) as d7_cohort, count(*) filter (where d7) as d7_returned
    from satir group by boyut, grup
  )
  select jsonb_build_object(
    'days', v_gun,
    'from', v_bas,
    'steps', jsonb_build_array(
      jsonb_build_object('key', 'registered', 'label', 'Kayıt oldu'),
      jsonb_build_object('key', 'academy_done', 'label', 'Akademiyi bitirdi'),
      jsonb_build_object('key', 'first_match', 'label', 'İlk maçı bitirdi'),
      jsonb_build_object('key', 'first_win', 'label', 'İlk galibiyet'),
      jsonb_build_object('key', 'first_pack', 'label', 'İlk paketi açtı'),
      jsonb_build_object('key', 'five_matches', 'label', '5 maç oynadı')),
    'total', (select to_jsonb(o) - 'boyut' from ozet o where boyut = 'toplam'),
    'by_platform', coalesce((select jsonb_agg(to_jsonb(o) - 'boyut' order by o.registered desc)
                             from ozet o where boyut = 'platform'), '[]'::jsonb),
    'by_country', coalesce((select jsonb_agg(to_jsonb(o) - 'boyut' order by o.registered desc)
                            from (select * from ozet where boyut = 'ulke' order by registered desc limit 20) o), '[]'::jsonb),
    -- Akademiyi bitirmeyenler hangi adımda kaldı (076: 0..17, -1 = bitti)
    'academy_stuck', coalesce((
      select jsonb_agg(jsonb_build_object('step', s.step, 'players', s.n) order by s.step)
      from (select ua.step, count(*) as n from user_academy ua join kohort k on k.id = ua.user_id
            where ua.step <> -1 group by ua.step) s), '[]'::jsonb),
    'note', 'Platform ve ülke yalnız 090 sonrası kayıtlarda dolu; eski hesaplar "bilinmiyor" görünür. '
            || 'D1/D7: kayıttan 1/7 gün sonra maç oynayan; günü dolmamış oyuncu orana girmez.'
  ) into v_sonuc;

  return v_sonuc;
end;
$$;
