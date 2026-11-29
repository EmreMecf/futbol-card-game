-- =====================================================================
-- 075 - ANALITIK RIZASI
-- =====================================================================
-- Oyuncu "kullanim analitigi" rizasi vermediyse reklam hunisi olaylari
-- OYUNCUYA BAGLANMADAN (user_id ve oturum kimligi bos) yazilir: toplam
-- sayilar (doluluk gibi) hesaplanabilir, kisi izlenemez.
-- Hizmetin calismasi icin gereken kayitlar (satin alma, reklam odul
-- oturumu, suistimal onleme) rizaya bagli DEGILDIR. Hangi olayin hangi
-- hukuki sebebe girdigi avukat onayi ister (PRIVACY_AND_CONSENT.md).
-- Gecmis kayitlar degistirilmez.
-- =====================================================================

create or replace function analytics_consent(p_user_id uuid)
returns boolean
language sql stable as $$
  select coalesce((select granted from user_privacy_consents
                   where user_id = p_user_id and purpose = 'analytics'
                   order by id desc limit 1), false);
$$;

-- Davranis olaylari (reklam hunisi)
create or replace function _behavioural_event(p_event text)
returns boolean
language sql immutable as $$
  select p_event in ('ad_eligibility_checked', 'ad_requested', 'ad_started', 'ad_completed', 'ad_closed',
                     'ad_load_failed');
$$;

create or replace function monetization_event(p_user_id uuid, p_event text, p_placement text, p_session uuid,
                                              p_props jsonb)
returns void
language sql as $$
  insert into monetization_events (user_id, event, placement, session_id, props)
  select case when x.adsiz then null else p_user_id end, p_event, p_placement,
         case when x.adsiz then null else p_session end,
         case when x.adsiz then '{}'::jsonb else coalesce(p_props, '{}'::jsonb) end
  from (select _behavioural_event(p_event) and not analytics_consent(p_user_id) as adsiz) x;
$$;
