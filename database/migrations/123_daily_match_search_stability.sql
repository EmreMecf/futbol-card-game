-- =====================================================================
-- 123: GÜNÜN MAÇI ARAMASI — YAVAŞ AĞ VE GECE YARISI
-- =====================================================================
-- 1) SONSUZ ARAMA. 120, iki yoklama arası 6 saniyeyi geçince beklemeyi
--    baştan başlatıyordu. Yavaş ağda (4,5 sn cevap + 2 sn ara) süre hiç
--    dolmuyor, bot hiç gelmiyordu. Artık:
--      created_at = aramanın başlangıcı; aynı aramada HİÇ değişmez
--      seen_at    = son yoklama; yalnız başkasının bu oyuncuyu rakip
--                   olarak alıp alamayacağını belirler (6 sn, değişmedi)
--    Bekleyen kayıt bir dakika yerine on dakika durur ki uzun kopmadan
--    dönen arama süresini kaybetmesin.
-- 2) GECE YARISI. Arama gün değişince yeni günün kuralıyla sürüyordu; oyuncu
--    ekranda eski kuralı görürken başka maça giriyordu. Artık arama
--    başladığı güne aittir: gün değişirse eşleşmeden biter ('cancelled')
--    ve aynı kimlikle yeniden başlamaz. İstemci ekrandaki günü p_day ile
--    bildirir; bildirmeyen yapıda kuyruktaki gün kullanılır.
--    Başlamış maç etkilenmez: günü daily_match_plays.day'dedir (106).
-- 20 saniyelik gerçek rakip araması, ödüller ve kurallar değişmez.
-- =====================================================================

drop function if exists daily_match_search(uuid, uuid, timestamptz);

create or replace function daily_match_search(
  p_user uuid, p_search uuid, p_now timestamptz default now(), p_day date default null) returns json
language plpgsql as $$
declare
  r       json := _daily_match_guard(p_user, p_now);
  v_day   date := _tr_day(p_now);
  -- Üç yoklamayı kaçıran bekleyen gitmiş sayılır: rakip olarak çekilmez
  v_alive timestamptz := p_now - interval '6 seconds';
  v_since timestamptz;
  v_rival uuid;
begin
  if r is not null then return r; end if;
  -- İptalden sonra yoldan gelen eski istek yeniden sıraya giremez (113)
  if exists (select 1 from matchmaking_cancelled where user_id = p_user and search_id = p_search) then
    return json_build_object('status', 'cancelled', 'match_id', null);
  end if;
  -- 123: gün değişti; arama eşleşmeden biter
  if coalesce(p_day, v_day) <> v_day
     or exists (select 1 from daily_match_queue where user_id = p_user and search_id = p_search and day <> v_day) then
    insert into matchmaking_cancelled (user_id, search_id) values (p_user, p_search) on conflict do nothing;
    delete from daily_match_queue where user_id = p_user and search_id = p_search;
    return json_build_object('status', 'cancelled', 'match_id', null);
  end if;
  if not economy_flag('daily_match_pvp_v1') then
    return _daily_match_open(p_user, null, v_day);
  end if;

  delete from daily_match_queue where seen_at < p_now - interval '10 minutes' and user_id <> p_user;   -- 123
  insert into daily_match_queue as q (user_id, search_id, day, created_at, seen_at)
  values (p_user, p_search, v_day, p_now, p_now)
  on conflict (user_id) do update set
    -- 123: yalnız YENİ arama beklemeyi baştan başlatır
    created_at = case when q.search_id = p_search then q.created_at else p_now end,
    search_id = p_search, day = v_day, seen_at = p_now
  returning created_at into v_since;

  -- En uzun bekleyen uygun oyuncu
  select q.user_id into v_rival
  from daily_match_queue q join users u on u.id = q.user_id
  where q.user_id <> p_user and q.day = v_day and q.seen_at >= v_alive
    and not u.is_banned and u.deleted_at is null
    and get_active_match_id(q.user_id) is null
    and not users_blocked(p_user, q.user_id)
    -- Bu arada dereceli aramaya geçmiş oyuncu çekilmez
    and not exists (select 1 from matchmaking_queue m where m.user_id = q.user_id and m.status = 'searching'
                    and m.updated_at > q.seen_at)
  order by q.created_at, q.user_id limit 1;

  if v_rival is null and v_since > p_now - make_interval(secs => _daily_match_wait_seconds()) then
    return json_build_object('status', 'queued', 'match_id', null);
  end if;
  return _daily_match_open(p_user, v_rival, v_day);
end;
$$;

comment on table daily_match_queue is '120/123: günün maçında rakip bekleyenler; created_at aramanın başlangıcı, seen_at son yoklama.';
