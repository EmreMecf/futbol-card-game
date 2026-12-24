-- =====================================================================
-- 113: EŞLEŞTİRME GÜVENİLİRLİĞİ
-- =====================================================================
-- 1) ARAMA KİMLİĞİ. İptal işlendikten sonra yoldan gelen eski bir arama
--    isteği oyuncuyu yeniden kuyruğa sokuyor, haberi olmadan maç
--    kurulabiliyordu. Yeni istemci her aramaya bir kimlik verir; iptal
--    edilen kimlik bir daha kuyruğa giremez. Kimliksiz eski istemciler
--    bugünkü gibi çalışır.
-- 2) KUYRUK AYIKLAMA. Enerjisi biten ya da başka maça girmiş oyuncunun
--    kalan kaydı rakip olarak seçilmez.
-- 3) Enerjisi biten oyuncunun kendi kaydı artık API'de, ayrı işlemde
--    silinir: 092'deki silme, aynı işlemdeki hata yüzünden geri alınıyordu.
--
-- Rakip seçme kuralı, bekleme süreleri, puan, enerji ve ödül DEĞİŞMEZ.
-- =====================================================================
create table if not exists matchmaking_cancelled (
  user_id      uuid not null references users(id) on delete cascade,
  search_id    uuid not null,
  cancelled_at timestamptz not null default now(),
  primary key (user_id, search_id)
);
create index if not exists idx_matchmaking_cancelled_at on matchmaking_cancelled (cancelled_at);

create or replace function matchmaking_search(p_user uuid, p_deck uuid, p_protected uuid[], p_search uuid) returns json
language plpgsql as $$
begin
  -- İptal ile sıraya girer: ya önce kuyruğa girer ve iptal onu siler,
  -- ya da iptal önce işlenir ve istek burada durur
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  if get_active_match_id(p_user) is null
     and exists (select 1 from matchmaking_cancelled where user_id = p_user and search_id = p_search) then
    return json_build_object('status', 'cancelled', 'match_id', null);
  end if;
  return find_match_or_bot(p_user, p_deck, p_protected);
end;
$$;

create or replace function matchmaking_cancel(p_user uuid, p_search uuid) returns json
language plpgsql as $$
begin
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  delete from matchmaking_cancelled where cancelled_at < now() - interval '1 hour';
  insert into matchmaking_cancelled (user_id, search_id) values (p_user, p_search) on conflict do nothing;
  return cancel_matchmaking(p_user);
end;
$$;

-- 108 gövdesi; "113" satırları değişti
create or replace function find_match_or_bot(
  p_user_id uuid,
  p_deck_id uuid,
  p_protected_card_ids uuid[] default '{}'
)
returns json
language plpgsql as $$
declare
  r        json;
  v_bot    uuid;
  v_deck   uuid;
  v_match  uuid;
  v_level  smallint;
begin
  -- 092: enerjisi biten oyuncu dereceli mac arayamaz. Devam eden maci varsa
  -- engellenmez (find_match onu maca geri gonderir).
  if economy_flag('match_energy') and get_active_match_id(p_user_id) is null
     and (match_energy_state(p_user_id) ->> 'energy')::int < 1 then
    raise exception 'no_match_energy: Enerjin bitti. Dolmasını bekle ya da enerji içeceği kullan.';
  end if;

  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));     -- 113
  delete from matchmaking_queue q                                        -- 113
  where q.status = 'searching' and q.user_id <> p_user_id
    and (get_active_match_id(q.user_id) is not null
         or economy_flag('match_energy')
            and exists (select 1 from match_energy e where e.user_id = q.user_id and e.energy < 1)
            and (match_energy_state(q.user_id) ->> 'energy')::int < 1);

  r := find_match(p_user_id, p_deck_id, p_protected_card_ids);

  if r ->> 'status' <> 'queued'
     or not economy_flag('bots_v1')
     or rules_card_transfer(current_rules_version()) then
    return r;
  end if;

  if not exists (select 1 from matchmaking_queue
                 where user_id = p_user_id and status = 'searching'
                   and created_at <= now() - make_interval(secs => _rival_wait_seconds(p_user_id, created_at))) then
    return r;
  end if;

  v_level := _rival_level(p_user_id);
  v_bot   := _rival_pick(p_user_id);
  v_deck  := _bot_build_deck2(v_bot, p_deck_id, p_user_id, (select guc from _rival_params(v_level)));
  v_match := _create_match(v_bot, v_deck, '{}', p_user_id, p_deck_id, p_protected_card_ids);
  insert into match_bot_level (match_id, level) values (v_match, v_level);

  update matchmaking_queue set status = 'matched', match_id = v_match where user_id = p_user_id;
  return json_build_object('status', 'matched', 'match_id', v_match);
end;
$$;
