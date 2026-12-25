-- =====================================================================
-- 118: ETKİNLİK VE EŞLEŞTİRME KURALLARI (proje sahibinin kararı, 25.12.2026)
-- =====================================================================
--   1) Haftalık seri: on maçın onunu da bırakan (teslim olan ya da oyunu
--      terk edip otomatik oynanan) oyuncu 100 altını almaz. Bir maçı bile
--      oynayan alır. Ödenmiş altın geri alınmaz.
--      reward_status = 'forfeited'.
--   2) Kulüp katkısı: yalnız dereceli maç sayılır. Günün Maçı, seri, kupa
--      ve antrenman sayılmaz. Önceden kazanılmış katkı kalır.
--   3) Adaptif eşleştirme: puan farkı bekleme uzadıkça 400'e kadar açılır,
--      daha fazla açılmaz. Eskiden 30/60 saniyede sınır kalkıyordu.
--      Uygun rakip yoksa bot gelir.
--   4) Bot bekleme süresi: yalnız eşleşebileceği biri arıyorsa uzar.
-- Geçmişte ödenmemiş ödüller ödenmez (karar): bu göç hiçbir ödeme yapmaz.
-- =====================================================================

-- 1) SERİ ------------------------------------------------------------------
create or replace function _series_forfeited(p_user uuid, p_week date) returns boolean
language sql stable as $$
  select count(*) = 10 from match_series_plays s
  cross join lateral (select f.ending from _metric_matches('-infinity') f where f.match_id = s.match_id and f.user_id = s.user_id) e
  where s.user_id = p_user and s.week = p_week and e.ending in ('surrendered', 'auto_left')
$$;

-- 115 gövdesi + 'forfeited'
create or replace function _event_payout_status(p_kind text, p_period date, p_user uuid) returns text
language sql stable as $$
  select case
    when exists (select 1 from economy_ledger where idempotency_key = _event_payout_key(p_kind, p_period, p_user)) then 'paid'
    when p_kind = 'match_series' and _series_forfeited(p_user, p_period) then 'forfeited'   -- 118
    when exists (select 1 from daily_match_plays where p_kind = 'daily_match' and user_id = p_user and day = p_period and won)
      or exists (select 1 from match_series_plays where p_kind = 'match_series' and user_id = p_user and week = p_period
                 and slot = 10 and points is not null) then 'pending'
    else 'open' end
$$;

-- 107 gövdesi + bırakılan seri ödenmez
create or replace function _match_series_on_finished() returns trigger
language plpgsql as $$
declare
  p match_series_plays%rowtype;
begin
  select * into p from match_series_plays where match_id = new.id and points is null;
  if not found then return null; end if;
  begin
    update match_series_plays
      set points = case when new.winner_id is null then 50 when new.winner_id = p.user_id then 100 else 0 end
      where match_id = new.id;
  exception when others then
    -- Maç sonucu bozulmaz; hata panelde görünür
    insert into economy_errors (context, user_id, source_id, error) values ('match_series', p.user_id, new.id::text, sqlerrm);
  end;
  if p.slot <> 10 then return null; end if;
  if _series_forfeited(p.user_id, p.week) then return null; end if;   -- 118
  -- Maçlar sırayla ve tek tek oynandığı için onuncu biterken ötekiler bitmiştir.
  -- Ayrı blok: ödeme hatası maçın puanını geri almaz.
  begin
    -- Anahtar oyuncu + hafta: aynı hafta ikinci kez ödenmez
    perform _ledger_add(p.user_id, 'match_series', _series_coins(), '{}'::jsonb, 'match_series', new.id::text,
                        'match_series:' || p.week || ':' || p.user_id);
    update match_series_plays set coins = _series_coins() where match_id = new.id;
    perform feature_count('match_series', 'finished');
  exception when others then
    insert into economy_errors (context, user_id, source_id, error) values ('match_series', p.user_id, new.id::text, sqlerrm);
  end;
  return null;
end;
$$;

-- 2) KULÜP KATKISI: yalnız dereceli ----------------------------------------
drop trigger if exists trg_club_finished on matches;
create trigger trg_club_finished after update of status on matches
for each row when (new.status = 'finished' and old.status is distinct from 'finished' and new.mode = 'ranked')
execute function _club_on_finished();

-- 3) PUAN FARKI SINIRI -----------------------------------------------------
create or replace function _match_rating_cap() returns int language sql immutable as $$ select 400 $$;

-- 088 gövdesi; yalnız adaptif puan aralığı değişti
create or replace function find_match(p_user_id uuid, p_deck_id uuid, p_protected_card_ids uuid[] DEFAULT '{}'::uuid[])
 RETURNS json
 LANGUAGE plpgsql
AS $$
declare
  v_err       text;
  v_mmr       int;
  v_banned    boolean;
  v_active    uuid;
  v_opponent  record;
  v_match_id  uuid;
  v_mode      text := matchmaking_mode();
  v_power     numeric;                             -- ESLESTIRME MODU (024)
  v_my_wait   int := 0;
  v_population int := 0;
begin
  select mmr, is_banned into v_mmr, v_banned
  from users where id = p_user_id;

  if not found then
    raise exception 'Kullanici bulunamadi.';
  end if;

  if v_banned then
    raise exception 'Hesabiniz askiya alinmis. Mac aranamaz.';
  end if;

  -- Zaten devam eden maci varsa direkt oraya yonlendir
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;

  -- Deste ve koruma dogrulamasi (ISTEMCIYE GUVENME)
  v_err := validate_deck(p_user_id, p_deck_id);
  if v_err is not null then
    raise exception '%', v_err;
  end if;

  v_err := validate_protection(p_user_id, p_deck_id, p_protected_card_ids);
  if v_err is not null then
    raise exception '%', v_err;
  end if;

  -- -------------------------------------------------------------------
  -- KRITIK BOLGE (Race Condition korumasi)
  -- -------------------------------------------------------------------
  -- Iki oyuncu ayni milisaniyede "Mac Ara" derse ikisi de birbirini
  -- gormeyip kuyrukta kalabilir ya da bir oyuncu iki maca birden girebilir.
  -- Bu advisory lock sayesinde eslestirme kodu ayni anda tek bir
  -- transaction tarafindan calistirilir. Transaction bitince otomatik acilir.
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));

  -- ESLESTIRME MODU (024): kadro gucu ve BENIM bekleme surem
  -- (find_match her 4 sn yeniden cagriliyor; ilk giris zamani korunuyor)
  v_power := deck_power(p_deck_id);
  select (extract(epoch from (now() - created_at)) / 10)::int
  into v_my_wait
  from matchmaking_queue
  where user_id = p_user_id and status = 'searching';
  v_my_wait := coalesce(v_my_wait, 0);

  -- Prevent simultaneous requests from generating two matches for one player.
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;

  -- Bayat kuyruk kayitlarini temizle (uygulama kapanmis olabilir)
  -- 053: istemci aramada her 4 sn yokluyor; 20 sn sessiz kalan kayit
  -- uygulamasi kapanmis bir oyuncudur (eskiden 2 dk: hayalet rakip).
  delete from matchmaking_queue
  where status = 'searching'
    and updated_at < now() - interval '20 seconds';

  -- Real-time population counts only live searching entries, not registered users.
  select count(*) into v_population from matchmaking_queue
  where status = 'searching';

  -- Uygun rakip ara: MMR farki en yakin olan, esitlikte en uzun bekleyen.
  -- Bekleme suresi arttikca MMR toleransi genisler (her 10 sn'de +50).
  select q.user_id, q.deck_id, q.protected_card_ids
  into v_opponent
  from matchmaking_queue q
  where q.status = 'searching'
    and q.user_id <> p_user_id
    and not users_blocked(p_user_id, q.user_id)  -- 088
    and (
      -- 'mmr' (BUGUNKU KURAL, varsayilan): degismedi
      (v_mode = 'mmr' and abs(q.mmr - v_mmr) <=
        200 + (extract(epoch from (now() - q.created_at)) / 10)::int * 50)
      or
      -- 'adaptive': population-aware MMR window; capped (118).
      -- For a new user at 1000 MMR and another at 1000, immediate match.
      (v_mode = 'adaptive' and abs(q.mmr - v_mmr) <=
         case   -- 118: sınır genişler ama kalkmaz
           when greatest(extract(epoch from now() - q.created_at), v_my_wait * 10)
                >= case when v_population < 5 then 10 else 40 end then _match_rating_cap()
           when v_population < 5
                or greatest(extract(epoch from now() - q.created_at), v_my_wait * 10) >= 20 then 300
           else 200
         end)
      or
      -- 'combined' (ALTERNATIF, onay bekliyor): MMR + kadro gucu.
      -- Uzaklik = |dMMR|/100 + |dGuc|/1.5; sinir 2 + 0.5 x bekleme adimi
      -- (iki tarafin uzun bekleyeni esas alinir). Simulasyon:
      -- packages/tactics_prototype/lib/src/matchmaking.dart
      (v_mode = 'combined' and
        abs(q.mmr - v_mmr) / 100.0
          + abs(coalesce(q.deck_power, v_power) - v_power) / 1.5
        <= 2 + 0.5 * greatest(
             (extract(epoch from (now() - q.created_at)) / 10)::int,
             v_my_wait))
    )
  order by
    case when v_mode = 'combined'
         then abs(q.mmr - v_mmr) / 100.0
              + abs(coalesce(q.deck_power, v_power) - v_power) / 1.5
         when v_mode = 'adaptive'
         then abs(q.mmr - v_mmr) / 100.0
              + abs(coalesce(q.deck_power, v_power) - v_power) / 2.0
         else abs(q.mmr - v_mmr) end asc,
    q.created_at asc
  limit 1
  for update skip locked;

  if found then
    -- Rakibin destesi hala gecerli mi? (bu arada kart kaybetmis olabilir)
    v_err := validate_deck(v_opponent.user_id, v_opponent.deck_id);

    if v_err is not null then
      -- Rakibin destesi bozulmus: kuyruktan dusur
      update matchmaking_queue
      set status = 'cancelled'
      where user_id = v_opponent.user_id;
    else
      v_match_id := _create_match(
        v_opponent.user_id, v_opponent.deck_id, v_opponent.protected_card_ids,
        p_user_id,          p_deck_id,          p_protected_card_ids
      );

      -- Bekleyen oyuncuya haber ver (NOTIFY trigger'i devreye girer)
      update matchmaking_queue
      set status = 'matched', match_id = v_match_id
      where user_id = v_opponent.user_id;

      update matchmaking_queue
      set status = 'matched', match_id = v_match_id
      where user_id = p_user_id;

      return json_build_object('status', 'matched', 'match_id', v_match_id);
    end if;
  end if;

  -- Rakip yok -> kuyruga gir
  insert into matchmaking_queue (user_id, deck_id, protected_card_ids, mmr, deck_power, status, match_id)
  values (p_user_id, p_deck_id, p_protected_card_ids, v_mmr, v_power, 'searching', null)
  on conflict (user_id) do update
  set deck_id            = excluded.deck_id,
      protected_card_ids = excluded.protected_card_ids,
      mmr                = excluded.mmr,
      deck_power         = excluded.deck_power,
      status             = 'searching',
      match_id           = null,
      updated_at         = now();

  return json_build_object('status', 'queued', 'match_id', null);
end;
$$
;

-- ---------------------------------------------------------------------
-- 5) YONETIM PANELI LISTESI: 'reports' (069 ile ayni, bir kaynak eklendi)
-- ---------------------------------------------------------------------
create or replace function admin_list(p_actor uuid, p_resource text, p_filters jsonb default '{}'::jsonb,
                                      p_page int default 1, p_size int default 25)
returns jsonb
language plpgsql stable as $$
declare
  f       jsonb := coalesce(p_filters, '{}'::jsonb);
  v_boy   int := least(greatest(coalesce(p_size, 25), 1), 500);
  v_atla  int := (greatest(coalesce(p_page, 1), 1) - 1) * least(greatest(coalesce(p_size, 25), 1), 500);
  v_ara   text := nullif(btrim(coalesce(f ->> 'q', '')), '');
  v_durum text := nullif(f ->> 'status', '');
  v_bas   timestamptz := nullif(f ->> 'from', '')::timestamptz;
  v_sql   text;
  v_rows  jsonb;
  v_n     bigint;
begin
  perform _admin_require(p_actor, case when p_resource = 'admins' then 'owner' else 'viewer' end);
  v_sql := case p_resource
    when 'purchases' then
      'select t.id, t.created_at, u.username, t.product_id, t.platform, t.environment, t.status, t.quantity,
              t.price_micros, t.currency, t.refunded_gems, t.failure_reason, t.store_transaction_id
       from purchase_transactions t join users u on u.id = t.user_id
       where ($1 is null or u.username ilike ''%'' || $1 || ''%'' or t.product_id ilike ''%'' || $1 || ''%''
              or t.store_transaction_id = $1)
         and ($2 is null or t.status = $2) and ($3 is null or t.created_at >= $3)'
    when 'refunds' then
      'select t.id, t.refunded_at as created_at, u.username, t.product_id, t.platform, t.status, t.refunded_gems,
              t.failure_reason, u.paid_gems_debt
       from purchase_transactions t join users u on u.id = t.user_id
       where (t.status in (''refunded'', ''revoked'') or t.refunded_gems > 0)
         and ($1 is null or u.username ilike ''%'' || $1 || ''%'') and ($2 is null or t.status = $2)
         and ($3 is null or coalesce(t.refunded_at, t.created_at) >= $3)'
    when 'errors' then
      'select * from (
         select created_at, ''purchase'' as source, event as kind, platform || '' '' || coalesce(store_transaction_id, '''') as ref,
                detail from purchase_verification_events where not ok
         union all
         select received_at, ''ssv'', outcome, coalesce(transaction_id, ''''), case when signature_valid then '''' else ''gecersiz imza'' end
         from ad_ssv_events where outcome not in (''granted'', ''credit'', ''duplicate'')
         union all
         select created_at, ''economy'', context, coalesce(source_id, ''''), error from economy_errors where resolved_at is null
         union all
         select coalesce(finished_at, created_at), ''store_job'', status, purchase_id::text, last_error
         from purchase_store_jobs where status = ''dead'' or attempts > 0
       ) e
       where ($1 is null or e.ref ilike ''%'' || $1 || ''%'' or e.detail ilike ''%'' || $1 || ''%'')
         and ($2 is null or e.source = $2) and ($3 is null or e.created_at >= $3)'
    when 'ad_sessions' then
      'select s.id, s.created_at, u.username, s.placement, s.status, s.reward, s.reject_reason, s.client_platform
       from ad_sessions s join users u on u.id = s.user_id
       where ($1 is null or u.username ilike ''%'' || $1 || ''%'') and ($2 is null or s.status = $2)
         and ($3 is null or s.created_at >= $3)'
    when 'audit' then
      'select id, created_at, actor, action, from_version, to_version, patch, reason from monetization_admin_audit
       where ($1 is null or actor ilike ''%'' || $1 || ''%'' or reason ilike ''%'' || $1 || ''%'')
         and ($2 is null or action = $2) and ($3 is null or created_at >= $3)'
    when 'products' then
      'select id, category, status, product_type, name, contents, purchase_limit, platforms, google_product_id,
              apple_product_id, sort_order as sira, created_at,
              (select count(*) from purchase_transactions t where t.product_id = p.id
                 and t.status in (''granted'', ''acknowledged'')) as satis
       from product_catalog p
       where ($1 is null or id ilike ''%'' || $1 || ''%'' or name ilike ''%'' || $1 || ''%'')
         and ($2 is null or status = $2 or category = $2) and ($3 is null or created_at >= $3)'
    when 'offers' then
      'select o.id, o.item_slug, d.name, d.cosmetic_slot, o.price_gems, o.price_style, o.status, o.featured,
              o.ends_at, o.created_at,
              (select count(*) from cosmetic_purchases c where c.offer_id = o.id) as satis
       from cosmetic_offers o join item_definitions d on d.slug = o.item_slug
       where ($1 is null or o.id ilike ''%'' || $1 || ''%'' or d.name ilike ''%'' || $1 || ''%'')
         and ($2 is null or o.status = $2 or d.cosmetic_slot = $2) and ($3 is null or o.created_at >= $3)'
    when 'seasons' then
      'select s.number, s.name, s.status, s.starts_at as created_at, s.ends_at, s.rules_version,
              _season_premium_power_free(s.id) as power_free,
              (select count(*) from user_seasons u where u.season_id = s.id) as players,
              (select count(*) from user_seasons u where u.season_id = s.id and u.premium) as premium_players,
              (select reward ->> ''slug'' from season_tiers t where t.season_id = s.id and t.track = ''premium'' and t.tier = 1) as frame_tier1
       from seasons s
       where ($1 is null or s.name ilike ''%'' || $1 || ''%'') and ($2 is null or s.status = $2)
         and ($3 is null or s.starts_at >= $3)'
    when 'segments' then
      'select u.username, u.created_at, u.mmr, u.wins, u.losses, u.gems, u.paid_gems, u.style_points,
              coalesce(p.n, 0) as satin_alim, coalesce(a.n, 0) as reklam_odulu, m.son as son_mac,
              case when coalesce(p.n, 0) > 0 then ''payer''
                   when m.son is null or m.son < now() - interval ''7 days'' then ''inactive''
                   when coalesce(a.n, 0) > 0 then ''ad_viewer''
                   when u.created_at > now() - interval ''7 days'' then ''new'' else ''free'' end as segment
       from users u
       left join (select user_id, count(*) as n from purchase_transactions
                  where status in (''granted'', ''acknowledged'') group by user_id) p on p.user_id = u.id
       left join (select user_id, count(*) as n from ad_sessions where status in (''granted'', ''credit'')
                  group by user_id) a on a.user_id = u.id
       left join lateral (select max(created_at) as son from matches
                  where player1_id = u.id or player2_id = u.id) m on true
       where not u.is_bot and ($1 is null or u.username ilike ''%'' || $1 || ''%'')
         and ($3 is null or u.created_at >= $3)
         and ($2 is null or $2 = case when coalesce(p.n, 0) > 0 then ''payer''
                   when m.son is null or m.son < now() - interval ''7 days'' then ''inactive''
                   when coalesce(a.n, 0) > 0 then ''ad_viewer''
                   when u.created_at > now() - interval ''7 days'' then ''new'' else ''free'' end)'
    when 'reports' then
      'select r.id, r.created_at, r.status, r.reason, r.reported_username, u.username as current_username,
              u.is_banned, coalesce(m.username, ''(silinmis)'') as reporter, r.details, r.match_id,
              (select count(*) from player_reports o where o.reported_id = r.reported_id and o.status = ''open'') as open_reports,
              r.resolved_at, r.resolved_by, r.resolution
       from player_reports r join users u on u.id = r.reported_id
       left join users m on m.id = r.reporter_id
       where ($1 is null or r.reported_username ilike ''%'' || $1 || ''%'' or u.username ilike ''%'' || $1 || ''%''
              or m.username ilike ''%'' || $1 || ''%'')
         and ($2 is null or r.status = $2 or r.reason = $2) and ($3 is null or r.created_at >= $3)'
    when 'admins' then
      'select c.login, u.username, coalesce(_admin_role(c.user_id), ''revoked'') as role, c.disabled, c.locked_until,
              c.created_at, (select max(created_at) from admin_auth_events e where e.user_id = c.user_id and e.event = ''login'') as last_login
       from admin_credentials c join users u on u.id = c.user_id
       where ($1 is null or c.login ilike ''%'' || $1 || ''%'') and ($2 is null or _admin_role(c.user_id) = $2)
         and ($3 is null or c.created_at >= $3)'
  end;
  if v_sql is null then raise exception 'invalid_resource: Bilinmeyen liste.'; end if;
  execute 'select count(*) from (' || v_sql || ') x' into v_n using v_ara, v_durum, v_bas;
  execute 'select coalesce(jsonb_agg(to_jsonb(x)), ''[]''::jsonb) from (select * from (' || v_sql || ') y order by '
          || case p_resource when 'products' then 'sira, id' when 'seasons' then 'number desc'
                             when 'offers' then 'id' else 'created_at desc nulls last' end
          || ' limit $4 offset $5) x'
    into v_rows using v_ara, v_durum, v_bas, v_boy, v_atla;
  return jsonb_build_object('rows', v_rows, 'total', v_n, 'page', greatest(coalesce(p_page, 1), 1), 'size', v_boy);
end;
$$;

-- 4) 108 gövdesi + puan sınırı
create or replace function _rival_wait_seconds(p_user uuid, p_since timestamptz) returns int
language sql stable as $$
  select case when exists (select 1 from matchmaking_queue q
                           where q.status = 'searching' and q.user_id <> p_user
                             and q.updated_at >= now() - interval '20 seconds'
                             and abs(q.mmr - (select mmr from users where id = p_user)) <= _match_rating_cap()   -- 118
                             and not users_blocked(p_user, q.user_id))
              then 32
              else 11 + abs(hashtext(p_user::text || p_since::text)) % 8 end
$$;
