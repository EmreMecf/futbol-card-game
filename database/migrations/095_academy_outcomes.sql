-- =====================================================================
-- 095 — AKADEMİDEN ÇIKIŞ NEDENİ (V2, bölüm A)
-- =====================================================================
-- Sorun: 076'da atlayan, bot maçına geçen ve bitiren oyuncu aynı -1 ile
-- kaydediliyordu; huni raporu hepsini "bitirdi" sayıyordu.
--
--   1) user_academy.first_exit: oyuncunun akademiden İLK çıkış nedeni.
--      Bir kez yazılır; tekrar oynama değiştirmez.
--        skipped | bot_match | core_completed | completed | unknown
--      Eski -1 kayıtlarında kanıt yok: 'unknown'. step değeri korunur.
--   2) academy_events: aynı olay bir kez yazılır. Çevrimdışı tekrar gönderim
--      event_id ile, iki cihaz dedupe_key ile elenir. Gizlilik metni gereği
--      YALNIZ kullanım analitiğine izin veren oyuncu için yazılır, 180 gün
--      saklanır; izin geri alınınca ya da hesap silinince silinir.
--      first_exit oyuncuyu akademiye yeniden zorlamamak için gereken ilerleme
--      kaydıdır, izne bağlı değildir.
--        paused   : adım başına bir kez
--        replayed : Türkiye gününe göre günde bir kez
--        diğerleri: hesap başına bir kez
--   3) admin_funnel: çıkış nedenleri ayrı sayılır. Eski alanlar durur.
--      Ölçüm dışı işaretli hesaplar (metric_exclusions) sayılmaz.
--   4) Özellik anahtarı: academy_v2 (tanımsız = KAPALI). Bu göç anahtarı
--      AÇMAZ; ölçüm iki akademide de çalışır.
--
-- Eski uygulama (1.0.1) yalnız step gönderir: davranışı aynıdır, -1
-- gönderirse neden 'unknown' olur.
-- Geri alma: academy_v2 anahtarını kapatmak yeterlidir; veri silinmez.
-- =====================================================================

alter table user_academy add column if not exists first_exit text;
alter table user_academy add column if not exists first_exit_at timestamptz;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'user_academy_first_exit_check') then
    alter table user_academy add constraint user_academy_first_exit_check
      check (first_exit is null or first_exit in ('skipped', 'bot_match', 'core_completed', 'completed', 'unknown'));
  end if;
end $$;

-- Eski çıkışların zamanı da bilinmiyor: first_exit_at boş kalır.
update user_academy set first_exit = 'unknown' where step = -1 and first_exit is null;

create table if not exists academy_events (
  user_id    uuid not null references users(id) on delete cascade,
  dedupe_key text not null,
  event_id   uuid not null,
  event      text not null check (event in ('skipped', 'paused', 'bot_match', 'core_completed', 'completed', 'replayed')),
  step       int  not null check (step between 0 and 17),
  created_at timestamptz not null default now(),
  primary key (user_id, dedupe_key),
  unique (user_id, event_id)
);

comment on table academy_events is '095: akademi olayları; aynı olay bir kez yazılır.';
comment on column user_academy.first_exit is '095: akademiden ilk çıkış nedeni; sonradan değişmez.';

-- Deneme hesapları raporları bozmasın: yönetici elle işaretler.
create table if not exists metric_exclusions (
  user_id    uuid primary key references users(id) on delete cascade,
  created_at timestamptz not null default now()
);
comment on table metric_exclusions is '095: ölçüm raporlarında sayılmayan deneme hesapları.';

create or replace function admin_set_metrics_excluded(p_actor uuid, p_user uuid, p_excluded boolean, p_reason text)
returns jsonb
language plpgsql as $$
declare
  v_label text;
  u users%rowtype;
begin
  v_label := _admin_require(p_actor, 'operator');
  select * into u from users where id = p_user;
  if not found or u.is_bot or u.deleted_at is not null then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  perform _admin_audit(v_label, case when p_excluded then 'metrics_exclude' else 'metrics_include' end,
    jsonb_build_object('user_id', u.id, 'username', u.username), p_reason);
  if p_excluded then
    insert into metric_exclusions (user_id) values (u.id) on conflict do nothing;
  else
    delete from metric_exclusions where user_id = u.id;
  end if;
  return jsonb_build_object('user_id', u.id, 'metrics_excluded', p_excluded);
end;
$$;

create or replace function academy_state(p_user uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'step', (select step from user_academy where user_id = p_user),
    'exit', (select first_exit from user_academy where user_id = p_user),
    'version', case when economy_flag('academy_v2') then 2 else 1 end);
$$;

-- p_exit: bu olay oyuncunun akademiden çıkışı mı? core_completed hem ara
-- başarı (serbest hamle bitti) hem çıkış (ana sayfaya döndü) olabilir.
create or replace function academy_event(p_user uuid, p_event_id uuid, p_event text, p_step int, p_exit boolean)
returns void
language plpgsql as $$
begin
  if p_event_id is null or p_event is null or p_step is null or p_exit is null
     or p_event not in ('skipped', 'paused', 'bot_match', 'core_completed', 'completed', 'replayed')
     or p_step < 0 or p_step > 17
     or (p_exit and p_event in ('paused', 'replayed')) then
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

-- 076'nın aynısı; tek fark: nedeni bildirilmeyen çıkış 'unknown' olur.
create or replace function academy_save(p_user uuid, p_step int) returns int
language plpgsql as $$
declare v_step int;
begin
  if p_step is null or p_step < -1 or p_step > 17 then
    raise exception 'academy_invalid_step';
  end if;
  update user_academy
  set step = case when step = -1 or p_step = -1 then -1 else greatest(step, p_step) end,
      first_exit = case when p_step = -1 then coalesce(first_exit, 'unknown') else first_exit end,
      first_exit_at = case when p_step = -1 and first_exit is null then now() else first_exit_at end,
      updated_at = now()
  where user_id = p_user returning step into v_step;
  return v_step;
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
    select a.user_id, a.day from _active_days(v_bas) a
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
      jsonb_build_object('key', 'academy_done', 'label', 'Akademiden çıktı (atlayan dahil)'),
      jsonb_build_object('key', 'first_match', 'label', 'İlk maçı bitirdi'),
      jsonb_build_object('key', 'first_win', 'label', 'İlk galibiyet'),
      jsonb_build_object('key', 'first_pack', 'label', 'İlk paketi açtı'),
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
    'note', 'Platform ve ülke yalnız 090 sonrası kayıtlarda dolu; eski hesaplar "bilinmiyor" görünür. '
            || 'D1/D7: kayıttan 1/7 gün sonra maç oynayan; günü dolmamış oyuncu orana girmez.'
  ) into v_sonuc;

  return v_sonuc;
end;
$$;

-- 180 günlük saklama (olaylar) ve hesap silme / izni geri alma
create or replace function _forget_behaviour(p_user uuid) returns void
language sql as $$
  delete from academy_events where user_id = p_user;
$$;

create or replace function purge_behaviour_events(p_days int default 180) returns int
language plpgsql as $$
declare n int;
begin
  delete from academy_events where created_at < now() - make_interval(days => p_days);
  get diagnostics n = row_count;
  return n;
end;
$$;

create or replace function _consent_behaviour() returns trigger
language plpgsql as $$
begin
  if new.purpose = 'analytics' and not new.granted then
    perform _forget_behaviour(new.user_id);
  end if;
  return null;
end;
$$;
drop trigger if exists trg_consent_behaviour on user_privacy_consents;
create trigger trg_consent_behaviour after insert on user_privacy_consents
for each row execute function _consent_behaviour();

create or replace function _deleted_behaviour() returns trigger
language plpgsql as $$
begin
  perform _forget_behaviour(new.id);
  return null;
end;
$$;
drop trigger if exists trg_deleted_behaviour on users;
create trigger trg_deleted_behaviour after update of deleted_at on users
for each row when (old.deleted_at is null and new.deleted_at is not null) execute function _deleted_behaviour();

-- 089'un aynısı; tek ek alan: metrics_excluded
create or replace function admin_player_detail(p_actor uuid, p_user uuid) returns jsonb
language plpgsql stable as $$
declare
  u users%rowtype;
  v_owner boolean;
begin
  perform _admin_require(p_actor, 'viewer');
  v_owner := _admin_role(p_actor) = 'owner';
  select * into u from users where id = p_user;
  if not found then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  return jsonb_build_object(
    'player', jsonb_build_object(
      'id', u.id, 'username', u.username,
      'email', case when v_owner then u.email::text else _admin_mask_email(u.email::text) end,
      'created_at', u.created_at, 'last_seen_at', u.last_seen_at,
      'online', coalesce(u.last_seen_at > now() - interval '10 minutes', false),
      'is_banned', u.is_banned, 'ban_reason', u.ban_reason, 'is_bot', u.is_bot, 'deleted_at', u.deleted_at,
      'mmr', u.mmr, 'wins', u.wins, 'losses', u.losses, 'draws', u.draws,
      'coins', u.coins, 'gems', u.gems, 'paid_gems', u.paid_gems, 'paid_gems_debt', u.paid_gems_debt,
      'cosmetic_only_gems', u.cosmetic_only_gems, 'style_points', u.style_points,
      'metrics_excluded', exists (select 1 from metric_exclusions x where x.user_id = u.id),   -- 095
      'cards', (select count(*) from user_cards c where c.owner_id = u.id),
      'friends', (select count(*) from friendships f where f.status = 'accepted' and u.id in (f.user_low, f.user_high)),
      'blocked_by', (select count(*) from user_blocks b where b.blocked_id = u.id)),
    'matches', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select m.id, m.mode, m.status::text status, m.created_at, m.finished_at,
               (select username from users o where o.id = case when m.player1_id = u.id then m.player2_id else m.player1_id end) opponent,
               case when m.is_draw then 'draw' when m.winner_id = u.id then 'win' when m.winner_id is null then null else 'loss' end result
        from matches m where u.id in (m.player1_id, m.player2_id)
        order by m.created_at desc limit 15) t),
    'gem_ledger', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select delta, gems_after, reason, source_id, created_at from gem_ledger
        where user_id = u.id order by created_at desc limit 20) t),
    'coin_ledger', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select entry_type, coins_delta, coins_after, source_type, created_at from economy_ledger
        where user_id = u.id and coins_delta <> 0 order by created_at desc limit 20) t),
    'purchases', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select product_id, platform, environment, status, price_micros, currency, created_at from purchase_transactions
        where user_id = u.id order by created_at desc limit 20) t),
    'reports', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select r.id, r.reason, r.status, r.details, r.created_at, r.resolution,
               (select username from users x where x.id = r.reporter_id) reporter
        from player_reports r where r.reported_id = u.id order by r.created_at desc limit 20) t),
    'admin_actions', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]'::jsonb) from (
        select actor, action, patch, reason, created_at from monetization_admin_audit
        where patch ->> 'user_id' = u.id::text order by created_at desc limit 20) t)
  );
end;
$$;
