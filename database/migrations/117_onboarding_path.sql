-- =====================================================================
-- 117: YENİ OYUNCU YOLU — BAĞIMSIZ HEDEFLER VE SIRALI YOL AYRI
-- =====================================================================
-- Sorunlar:
--   * Panel, birbirinden bağımsız sayıları ardışık adım gibi çıkarıyordu;
--     kayıp eksi çıkabiliyordu (4 galibiyet, 10 paket -> -%150).
--   * "İlk paket" otomatik başlangıç paketini de sayıyordu.
--   * Huni günleri UTC, öteki rapor Türkiye gününe göreydi.
--   * Kısa akademiden çıkmak ile serbest hamleyi yapmak aynı olaydı.
-- Çözüm:
--   * _pack_source(): paketin nereden geldiği. Bilinemiyorsa 'unknown'.
--   * admin_onboarding_path(): aynı kişilerin zaman sırasıyla ilerlediği
--     yol. Her satırda pay ve payda; akademiyi atlayanlar ayrı yoldur.
--   * 'free_move' olayı yalnız serbest hamle oynanınca yazılır.
-- Yalnız okuma ve izinli olaya bir ad eklenir; oyuncu verisi değişmez.
-- Analitik izni kuralları aynıdır.
-- =====================================================================

alter table academy_events drop constraint if exists academy_events_event_check;
alter table academy_events add constraint academy_events_event_check
  check (event in ('skipped', 'paused', 'bot_match', 'core_completed', 'completed', 'replayed', 'free_move'));

-- 095 gövdesi + 'free_move'
create or replace function academy_event(p_user uuid, p_event_id uuid, p_event text, p_step int, p_exit boolean)
returns void
language plpgsql as $$
begin
  if p_event_id is null or p_event is null or p_step is null or p_exit is null
     or p_event not in ('skipped', 'paused', 'bot_match', 'core_completed', 'completed', 'replayed', 'free_move')
     or p_step < 0 or p_step > 17
     or (p_exit and p_event in ('paused', 'replayed', 'free_move')) then
    raise exception 'academy_invalid_event';
  end if;

  insert into academy_events (user_id, dedupe_key, event_id, event, step)
  select p_user,
          case p_event
            when 'paused' then 'paused:' || p_step
            when 'replayed' then 'replayed:' || (now() at time zone 'Europe/Istanbul')::date
            else p_event end,
          p_event_id, p_event, p_step
  where analytics_consent(p_user)
  on conflict do nothing;

  if p_exit then
    update user_academy set first_exit = p_event, first_exit_at = now()
    where user_id = p_user and first_exit is null;
  end if;
end;
$$;

-- Mağaza (altınla), günün teklifi, görev ödülü, otomatik başlangıç paketi
create or replace function _pack_source(p pack_openings) returns text
language sql stable as $$
  select case
    when p.pack_slug = 'starter' then 'starter'
    when p.coins_spent > 0 then 'store'
    when p.pack_slug like 'sbc\_%' then 'sbc'
    when exists (select 1 from daily_shop_purchases d where d.user_id = p.user_id and d.pack_slug = p.pack_slug
                 and d.created_at = p.created_at) then 'daily_shop'
    when exists (select 1 from sbc_completions s where s.user_id = p.user_id and s.completed_at = p.created_at) then 'sbc'
    else 'unknown' end
$$;

-- Maçın türü, oyuncunun gözünden
create or replace function _metric_match_kind(p_match uuid, p_user uuid) returns text
language sql stable as $$
  select case
    when exists (select 1 from daily_match_plays x where x.match_id = m.id)
      or exists (select 1 from match_series_plays x where x.match_id = m.id)
      or exists (select 1 from weekend_cup_matches x where x.match_id = m.id) then 'event'
    when m.mode = 'ranked' and exists (select 1 from users b where b.id in (m.player1_id, m.player2_id) and b.id <> p_user and b.is_bot) then 'ranked_bot'
    when m.mode = 'ranked' then 'ranked_human'
    else m.mode end
  from matches m where m.id = p_match
$$;

create or replace function admin_onboarding_path(p_actor uuid, p_days int default 30) returns jsonb
language plpgsql stable as $$
declare
  v_gun int := least(greatest(coalesce(p_days, 30), 1), 180);
  v_bugun date := _tr_day(now());
  v_ts timestamptz := (_tr_day(now()) - least(greatest(coalesce(p_days, 30), 1), 180) + 1)::timestamp at time zone 'Europe/Istanbul';
  r jsonb;
begin
  perform _admin_require(p_actor, 'viewer');

  with kohort as (
    select u.id, u.created_at as t0, _tr_day(u.created_at) as d0, ua.first_step_at as t1, analytics_consent(u.id) as izin,
      (select min(e.created_at) from academy_events e where e.user_id = u.id and e.event = 'free_move') as serbest,
      case when ua.first_exit = 'skipped' then 'skipped' when ua.user_id is null then 'none' else 'guided' end as yol
    from users u left join user_academy ua on ua.user_id = u.id
    where not u.is_bot and u.deleted_at is null and u.created_at >= v_ts
      and not exists (select 1 from metric_exclusions x where x.user_id = u.id)
      and not exists (select 1 from admin_users a where a.user_id = u.id and a.revoked_at is null)
  ), sirali as (
    -- Öğretici dışındaki ilk iki maç, başlama sırasıyla
    select k.id, m.id as match_id, m.created_at as basla, m.finished_at as bit, m.status::text as durum, m.loser_id,
           row_number() over (partition by k.id order by m.created_at, m.id) as no
    from kohort k join matches m on k.id in (m.player1_id, m.player2_id) and m.mode <> 'tutorial' and m.created_at >= k.t0
  ), sonu as (
    select x.user_id, x.match_id, x.ending from _metric_matches(v_ts) x join kohort k on k.id = x.user_id
  ), kisi as (
    select k.*, a.match_id as m1, a.basla as b1, a.bit as e1, a.loser_id as kaybeden, e1.ending as son1,
           b.basla as b2, e2.ending as son2,
           a.basla is not null and (k.yol <> 'guided' or a.basla >= k.t1) as basladi
    from kohort k
    left join sirali a on a.id = k.id and a.no = 1 left join sonu e1 on e1.user_id = k.id and e1.match_id = a.match_id
    left join sirali b on b.id = k.id and b.no = 2 left join sonu e2 on e2.user_id = k.id and e2.match_id = b.match_id
  ), adim as (
    select *,
      basladi and coalesce(son1 in ('played', 'opponent_left'), false) as bitirdi,
      -- 10 dakikası dolmamış oyuncu ikinci maç oranına girmez
      coalesce(e1 <= now() - interval '10 minutes', false) as olgun,
      coalesce(b2 >= e1 and b2 <= e1 + interval '10 minutes', false) as ikinci,
      coalesce(son2 in ('played', 'opponent_left'), false) as ikinci_bitti
    from kisi
  ), yollar as (
    select y.yol, jsonb_build_array(
      jsonb_build_object('key', 'registered', 'label', 'Kayıt oldu', 'num', count(k.id), 'den', count(k.id)),
      jsonb_build_object('key', 'guided_move', 'label', 'İlk yönlendirilmiş hamle', 'num', count(*) filter (where k.t1 is not null),
        'den', case when y.yol = 'guided' then count(k.id) end),
      jsonb_build_object('key', 'free_move', 'label', 'İlk serbest hamle (analitiğe izin verenler)',
        'num', count(*) filter (where k.izin and k.serbest >= k.t1), 'den', case when y.yol = 'guided' then count(*) filter (where k.izin and k.t1 is not null) end),
      jsonb_build_object('key', 'match_started', 'label', 'İlk öğretici dışı maça başladı', 'num', count(*) filter (where k.basladi),
        'den', case when y.yol = 'guided' then count(*) filter (where k.t1 is not null) else count(k.id) end),
      jsonb_build_object('key', 'match_finished', 'label', 'O maçı terk etmeden bitirdi', 'num', count(*) filter (where k.bitirdi), 'den', count(*) filter (where k.basladi)),
      jsonb_build_object('key', 'second_started', 'label', '10 dakika içinde ikinci maça başladı',
        'num', count(*) filter (where k.bitirdi and k.olgun and k.ikinci), 'den', count(*) filter (where k.bitirdi and k.olgun)),
      jsonb_build_object('key', 'second_finished', 'label', 'İkinci maçı terk etmeden bitirdi',
        'num', count(*) filter (where k.bitirdi and k.olgun and k.ikinci and k.ikinci_bitti), 'den', count(*) filter (where k.bitirdi and k.olgun and k.ikinci))) as adimlar
    from (values ('guided'), ('skipped')) y(yol) left join adim k on k.yol = y.yol group by y.yol
  ), rakip as (
    select _metric_match_kind(m1, id) as tur, * from adim where m1 is not null
  )
  select jsonb_build_object('days', v_gun, 'from', _tr_day(v_ts), 'to', v_bugun,
    'without_academy', (select count(*) from kohort where yol = 'none'),
    'paths', (select jsonb_object_agg(yol, adimlar) from yollar),
    'first_opponent', coalesce((select jsonb_agg(t order by t.kind) from (
      select tur as kind, count(*) as players, count(*) filter (where bitirdi) as finished,
        count(*) filter (where kaybeden = id) as lost, count(*) filter (where son1 = 'auto_left') as auto_left,
        count(*) filter (where bitirdi and olgun) as second_den, count(*) filter (where bitirdi and olgun and ikinci) as second_num,
        count(*) filter (where d0 + 1 < v_bugun) as d1_den,
        count(*) filter (where d0 + 1 < v_bugun and exists (select 1 from sonu s join matches m on m.id = s.match_id
          where s.user_id = rakip.id and s.ending in ('played', 'opponent_left') and _tr_day(m.finished_at) = d0 + 1)) as d1_num
      from rakip group by tur) t), '[]'::jsonb),
    'note', 'Aynı kişiler zaman sırasıyla izlenir; payda bir önceki adımı geçenlerdir. Bekleme süresi ve uygulama sürümü sunucuda saklanmaz: bu kırılımlar için veri yok. '
      || 'Bot ile oynayanlar daha uzun beklemiş olabilir; oran farkı tek başına neden göstermez.')
  into r;
  return r;
end;
$$;

-- 095 gövdesi; "117" satırları ve Türkiye takvimi
create or replace function admin_funnel(p_actor uuid, p_days int default 30) returns jsonb
language plpgsql stable as $$
declare
  v_gun int := least(greatest(coalesce(p_days, 30), 1), 180);
  v_bugun date := _tr_day(now());   -- 117: Türkiye takvimi
  v_bas date;
  v_sonuc jsonb;
begin
  perform _admin_require(p_actor, 'viewer');
  v_bas := v_bugun - v_gun + 1;

  with kohort as (
    select u.id, _tr_day(u.created_at) as d,
           coalesce(u.signup_platform, 'bilinmiyor') as platform,
           _signup_country(u.signup_locale) as ulke
    from users u
    where not u.is_bot and u.deleted_at is null and _tr_day(u.created_at) >= v_bas
      and not exists (select 1 from metric_exclusions x where x.user_id = u.id)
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
    select distinct o.uid as user_id, _tr_day(m.created_at) as day from matches m
    cross join lateral (values (m.player1_id), (m.player2_id)) o(uid)
    where m.created_at >= v_bas::timestamp at time zone 'Europe/Istanbul'
  ), kisi as (
    select k.id, k.platform, k.ulke,
      (exists (select 1 from user_academy ua where ua.user_id = k.id and (ua.step = -1 or ua.first_exit is not null))
        or exists (select 1 from user_tutorial ut where ut.user_id = k.id and ut.completed_at is not null)) as akademi,
      (select coalesce(ua.first_exit, 'in_progress') from user_academy ua where ua.user_id = k.id) as cikis,
      exists (select 1 from academy_events e where e.user_id = k.id and e.event = 'core_completed') as temel_bitti,
      exists (select 1 from academy_events e where e.user_id = k.id and e.event = 'completed') as tam_bitti,
      exists (select 1 from academy_events e where e.user_id = k.id and e.event = 'paused') as ara_verdi,
      exists (select 1 from academy_events e where e.user_id = k.id and e.event = 'replayed') as tekrar,
      coalesce(mc.mac, 0) as mac,
      coalesce(mc.galibiyet, 0) as galibiyet,
      exists (select 1 from pack_openings p where p.user_id = k.id and _pack_source(p) in ('store', 'daily_shop')) as paket,   -- 117
      case when k.d + 1 < v_bugun then
        exists (select 1 from aktif a where a.user_id = k.id and a.day = k.d + 1) end as d1,
      case when k.d + 7 < v_bugun then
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
      jsonb_build_object('key', 'academy_done', 'label', 'Akademiden çıktı (atlayan dahil)'),
      jsonb_build_object('key', 'first_match', 'label', 'İlk maçı bitirdi'),
      jsonb_build_object('key', 'first_win', 'label', 'İlk galibiyet'),
      jsonb_build_object('key', 'first_pack', 'label', 'Kendi isteğiyle paket aldı'),
      jsonb_build_object('key', 'five_matches', 'label', '5 maç oynadı')),
    'total', (select to_jsonb(o) - 'boyut' from ozet o where boyut = 'toplam'),
    'by_platform', coalesce((select jsonb_agg(to_jsonb(o) - 'boyut' order by o.registered desc)
                             from ozet o where boyut = 'platform'), '[]'::jsonb),
    'by_country', coalesce((select jsonb_agg(to_jsonb(o) - 'boyut' order by o.registered desc)
                            from (select * from ozet where boyut = 'ulke' order by registered desc limit 20) o), '[]'::jsonb),
    -- 095: ilk çıkış nedeni. Payda: akademi kaydı olan kohort oyuncusu.
    'academy', (select jsonb_build_object(
      'enrolled', count(cikis),
      'in_progress', count(*) filter (where cikis = 'in_progress'),
      'skipped', count(*) filter (where cikis = 'skipped'),
      'bot_match', count(*) filter (where cikis = 'bot_match'),
      'core_completed', count(*) filter (where cikis = 'core_completed'),
      'completed', count(*) filter (where cikis = 'completed'),
      'unknown', count(*) filter (where cikis = 'unknown'),
      -- Aşağıdakiler yalnız analitiğe izin verenlerden; payda budur
      'consented', count(*) filter (where cikis is not null and analytics_consent(id)),
      'ever_core_completed', count(*) filter (where temel_bitti),
      'ever_completed', count(*) filter (where tam_bitti),
      'ever_paused', count(*) filter (where ara_verdi),
      'ever_replayed', count(*) filter (where tekrar)) from kisi),
    -- Akademiden henüz çıkmamış oyuncular hangi adımda (0..17)
    'academy_stuck', coalesce((
      select jsonb_agg(jsonb_build_object('step', s.step, 'players', s.n) order by s.step)
      from (select ua.step, count(*) as n from user_academy ua join kohort k on k.id = ua.user_id
            where ua.step <> -1 and ua.first_exit is null group by ua.step) s), '[]'::jsonb),
    -- 117: paketin kaynağı. Başlangıç paketi otomatik verilir, hedef sayılmaz
    'pack_sources', coalesce((select jsonb_agg(jsonb_build_object('source', s.kaynak, 'players', s.oyuncu, 'packs', s.paket) order by s.kaynak)
      from (select _pack_source(p) as kaynak, count(distinct p.user_id) as oyuncu, count(*) as paket
            from pack_openings p join kohort k on k.id = p.user_id group by 1) s), '[]'::jsonb),
    'note', 'Platform ve ülke yalnız 090 sonrası kayıtlarda dolu; eski hesaplar "bilinmiyor" görünür. '
            || 'D1/D7: kayıttan 1/7 gün sonra maç oynayan; günü dolmamış oyuncu orana girmez.'
  ) into v_sonuc;

  return v_sonuc;
end;
$$;
