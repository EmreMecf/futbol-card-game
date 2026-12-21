-- =====================================================================
-- 092 MAC ENERJISI
-- =====================================================================
-- Kural:
--   * En cok 10 enerji; 30 dakikada 1 kendiliginden dolar.
--   * DERECELI maci KAYBEDEN 1 enerji harcar (teslim ve AFK dahil).
--     Galibiyet ve beraberlik enerji harcamaz.
--   * Enerjisi 0 olan oyuncu dereceli mac arayamaz. Antrenman, arkadas
--     maci ve ogretici serbesttir (odulsuz).
--   * Enerji icecegi (energy_drink) artik SANDIK HAKKINI degil mac
--     enerjisini doldurur: +3, gunde en fazla 2 kullanim. 20 elmasa satilir.
--
-- Uc ayri kavram vardir, karistirma:
--   match_players.energy : mac ICI taktik enerjisi (021)
--   reward_energy        : sandik hakki (029), DEGISMEDI
--   match_energy         : bu dosya, mac arama hakki
--
-- Kapatma: feature_flags icinde "match_energy": false olan yeni surum.
-- Tekrar calistirilabilir.
-- =====================================================================

insert into economy_config_versions (kind, version, payload, note)
values ('match_energy', 1, '{"max": 10, "refill_minutes": 30, "loss_cost": 1, "drink_gems": 20}',
        '092: mac enerjisi')
on conflict (kind, version) do nothing;

do $$
declare
  latest record;
begin
  if exists (select 1 from economy_config_versions
             where kind = 'feature_flags' and note = '092-match-energy-enable') then
    return;
  end if;
  select version, payload into latest
  from economy_config_versions
  where kind = 'feature_flags' and active_from <= now()
  order by version desc limit 1;
  if latest.version is null then
    return;
  end if;
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags',
          (select max(version) + 1 from economy_config_versions where kind = 'feature_flags'),
          latest.payload || '{"match_energy": true}'::jsonb,
          '092-match-energy-enable');
end $$;

create table if not exists match_energy (
  user_id        uuid primary key references users(id) on delete cascade,
  energy         int not null check (energy >= 0),
  -- Bir sonraki dolumun sayildigi an (enerji tam doluyken = son yazma)
  refill_anchor  timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
comment on table match_energy is '092: mac enerjisi (dereceli mac hakki). Tembel dolum; satir yoksa tam dolu.';

-- ---------------------------------------------------------------------
-- 1) DURUM (YAZMAZ)
-- ---------------------------------------------------------------------
create or replace function match_energy_state(p_user_id uuid)
returns jsonb
language plpgsql stable as $$
declare
  c         jsonb := economy_config('match_energy');
  v_max     int := coalesce((c ->> 'max')::int, 10);
  v_dk      int := coalesce((c ->> 'refill_minutes')::int, 30);
  r         match_energy%rowtype;
  d         item_definitions%rowtype;
  v_dolan   int := 0;
  v_enerji  int := v_max;
  v_sonraki timestamptz;
begin
  select * into r from match_energy where user_id = p_user_id;
  if found then
    v_dolan   := greatest(floor(extract(epoch from (now() - r.refill_anchor)) / (v_dk * 60))::int, 0);
    v_enerji  := least(v_max, r.energy + v_dolan);
    v_sonraki := case when v_enerji >= v_max then null
                      else r.refill_anchor + make_interval(mins => v_dk * (v_dolan + 1)) end;
  end if;
  select * into d from item_definitions where slug = 'energy_drink';
  return jsonb_build_object(
    'enabled', economy_flag('match_energy'),
    'energy', v_enerji, 'max', v_max, 'refill_minutes', v_dk, 'next_at', v_sonraki,
    'loss_cost', coalesce((c ->> 'loss_cost')::int, 1),
    'drinks', _item_qty(p_user_id, 'energy_drink'),
    'drink_max', coalesce(d.max_stack, 10),
    'drink_energy', coalesce((d.params ->> 'energy')::int, 3),
    'drink_gems', coalesce((c ->> 'drink_gems')::int, 20),
    'drinks_today', (select count(*)::int from economy_ledger
      where user_id = p_user_id and entry_type = 'item_use' and items ->> 'slug' = 'energy_drink'
        and created_at >= date_trunc('day', now())),
    'daily_limit', coalesce((d.params ->> 'daily_limit')::int, 2),
    'server_time', now());
end;
$$;

-- ---------------------------------------------------------------------
-- 2) DEGISTIR: once biriken dolum, sonra p_delta. 0 ile en cok arasi.
-- ---------------------------------------------------------------------
create or replace function _match_energy_change(p_user_id uuid, p_delta int)
returns int
language plpgsql as $$
declare
  c        jsonb := economy_config('match_energy');
  v_max    int := coalesce((c ->> 'max')::int, 10);
  v_dk     int := coalesce((c ->> 'refill_minutes')::int, 30);
  r        match_energy%rowtype;
  v_dolan  int;
  v_once   int;
  v_enerji int;
begin
  insert into match_energy (user_id, energy) values (p_user_id, v_max)
  on conflict (user_id) do nothing;
  select * into r from match_energy where user_id = p_user_id for update;

  v_dolan  := greatest(floor(extract(epoch from (now() - r.refill_anchor)) / (v_dk * 60))::int, 0);
  v_once   := least(v_max, r.energy + v_dolan);
  v_enerji := greatest(0, least(v_max, v_once + p_delta));

  update match_energy
  set energy        = v_enerji,
      -- Tam doluyken sayac durur; ilk harcamada simdi baslar
      refill_anchor = case when v_once >= v_max or v_enerji >= v_max then now()
                           else r.refill_anchor + make_interval(mins => v_dk * v_dolan) end,
      updated_at    = now()
  where user_id = p_user_id;
  return v_enerji;
end;
$$;

-- ---------------------------------------------------------------------
-- 3) DERECELI MAC BITTI: kaybeden harcar. Hata mac sonucunu bozmaz.
-- ---------------------------------------------------------------------
create or replace function _match_energy_on_finished()
returns trigger
language plpgsql as $$
begin
  if not economy_flag('match_energy') or new.mode in ('training', 'tutorial', 'friendly')
     or new.is_draw or new.loser_id is null
     or exists (select 1 from users where id = new.loser_id and is_bot) then
    return null;
  end if;
  begin
    perform _match_energy_change(new.loser_id,
                                 -coalesce((economy_config('match_energy') ->> 'loss_cost')::int, 1));
  exception when others then
    insert into economy_errors (context, user_id, source_id, error)
    values ('match_energy', new.loser_id, new.id::text, sqlerrm);
  end;
  return null;
end;
$$;

drop trigger if exists trg_match_energy_finished on matches;
create trigger trg_match_energy_finished
  after update of status on matches
  for each row
  when (new.status = 'finished' and old.status is distinct from 'finished')
  execute function _match_energy_on_finished();

-- ---------------------------------------------------------------------
-- 4) ESLESTIRME KAPISI (041 ile ayni, yalniz enerji kontrolu eklendi)
-- ---------------------------------------------------------------------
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
begin
  -- 092: enerjisi biten oyuncu dereceli mac arayamaz. Devam eden maci varsa
  -- engellenmez (find_match onu maca geri gonderir).
  if economy_flag('match_energy') and get_active_match_id(p_user_id) is null
     and (match_energy_state(p_user_id) ->> 'energy')::int < 1 then
    delete from matchmaking_queue where user_id = p_user_id and status = 'searching';
    raise exception 'no_match_energy: Enerjin bitti. Dolmasını bekle ya da enerji içeceği kullan.';
  end if;

  r := find_match(p_user_id, p_deck_id, p_protected_card_ids);

  if r ->> 'status' <> 'queued'
     or not economy_flag('bots_v1')
     or rules_card_transfer(current_rules_version()) then
    return r;
  end if;

  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  if not exists (select 1 from matchmaking_queue
                 where user_id = p_user_id and status = 'searching'
                   and created_at <= now() - make_interval(secs => bot_wait_seconds())) then
    return r;
  end if;

  v_bot   := _bot_pick(p_user_id);
  v_deck  := _bot_build_deck(v_bot, p_deck_id, p_user_id);
  v_match := _create_match(v_bot, v_deck, '{}', p_user_id, p_deck_id, p_protected_card_ids);

  update matchmaking_queue set status = 'matched', match_id = v_match where user_id = p_user_id;
  return json_build_object('status', 'matched', 'match_id', v_match);
end;
$$;

-- ---------------------------------------------------------------------
-- 5) ICECEK: ad, aciklama, kullanim ve elmasla satis
-- ---------------------------------------------------------------------
-- 044 adi "Sandik hakki paketi" yapmisti; yonetici degistirdiyse dokunma.
update item_definitions
set name = 'Enerji içeceği',
    description = '+3 maç enerjisi. Günde en fazla 2 kez kullanılır.'
where slug = 'energy_drink' and name in ('Sandık hakkı paketi', 'Enerji içeceği');

-- 034 ile ayni; yalniz energy_drink dali degisti
create or replace function use_item(p_user_id uuid, p_slug text, p_target jsonb, p_request_key text)
returns jsonb
language plpgsql as $$
declare
  d        item_definitions%rowtype;
  v_eski   economy_ledger%rowtype;
  c        user_chests%rowtype;
  v_kart   cards%rowtype;
  p        player_progress%rowtype;
  v_adet   int := 1;
  v_sonuc  jsonb;
  v_bugun  int;
  v_maliyet jsonb;
begin
  if not economy_flag('economy_v2_enabled') then
    raise exception 'economy_disabled: Bu ozellik henuz acik degil.';
  end if;
  perform pg_advisory_xact_lock(hashtext('user_items:' || p_user_id::text));
  select * into v_eski from economy_ledger where idempotency_key = 'item_use:' || p_user_id || ':' || p_request_key;
  if found then
    return v_eski.items -> 'result' || jsonb_build_object('replay', true);
  end if;

  select * into d from item_definitions where slug = p_slug and is_active;
  if not found then
    raise exception 'item_not_found: Item bulunamadi.';
  end if;

  case d.category
  when 'chest_key' then
    perform pg_advisory_xact_lock(hashtext('user_chests:' || p_user_id::text));
    select * into c from user_chests where id = (p_target ->> 'chest_id')::uuid and user_id = p_user_id for update;
    if not found then
      raise exception 'chest_not_found: Sandik bulunamadi.';
    end if;
    if c.location <> 'slot' or c.status not in ('sealed', 'unlocking')
       or (c.status = 'unlocking' and c.unlock_ready_at <= now()) then
      raise exception 'item_not_applicable: Bu sandiga anahtar kullanilamaz.';
    end if;
    v_adet := case when c.chest_type = 'legend' then coalesce((d.params ->> 'legend_cost')::int, 2) else 1 end;
    perform _item_take(p_user_id, p_slug, v_adet);
    update user_chests
    set status = 'unlocking', unlocked_by_item = true,
        unlock_started_at = coalesce(unlock_started_at, now()), unlock_ready_at = now()
    where id = c.id;
    v_sonuc := jsonb_build_object('chest_id', c.id, 'chest_ready', true);

  when 'chest_speedup' then
    perform pg_advisory_xact_lock(hashtext('user_chests:' || p_user_id::text));
    select * into c from user_chests
    where user_id = p_user_id and status = 'unlocking' and unlock_ready_at > now()
      and (p_target ->> 'chest_id' is null or id = (p_target ->> 'chest_id')::uuid)
    order by unlock_ready_at limit 1 for update;
    if not found then
      raise exception 'item_not_applicable: Kilidi acilan bir sandik yok.';
    end if;
    perform _item_take(p_user_id, p_slug, 1);
    update user_chests
    set unlock_ready_at = greatest(now(), unlock_ready_at - make_interval(secs => (d.params ->> 'seconds')::int))
    where id = c.id
    returning * into c;
    v_sonuc := jsonb_build_object('chest_id', c.id, 'unlock_ready_at', c.unlock_ready_at,
                                  'chest_ready', c.unlock_ready_at <= now());

  when 'energy_drink' then
    select count(*) into v_bugun from economy_ledger
    where user_id = p_user_id and entry_type = 'item_use' and items ->> 'slug' = p_slug
      and created_at >= date_trunc('day', now());
    if v_bugun >= coalesce((d.params ->> 'daily_limit')::int, 2) then
      raise exception 'daily_limit: Bugun bu itemi en fazla % kez kullanabilirsin.', (d.params ->> 'daily_limit');
    end if;
    if economy_flag('match_energy') then                                      -- 092: mac enerjisi
      -- Enerji doluyken icecek bosa gitmesin
      if (match_energy_state(p_user_id) ->> 'energy')::int >= (match_energy_state(p_user_id) ->> 'max')::int then
        raise exception 'energy_full: Enerjin zaten dolu.';
      end if;
      perform _item_take(p_user_id, p_slug, 1);
      v_sonuc := jsonb_build_object('match_energy', _match_energy_change(p_user_id, (d.params ->> 'energy')::int));
    else
      perform _item_take(p_user_id, p_slug, 1);
      v_sonuc := jsonb_build_object('energy', _reward_energy_add(p_user_id, (d.params ->> 'energy')::int));
    end if;

  when 'mastery_book' then
    select * into v_kart from cards where id = (p_target ->> 'card_id')::uuid;
    if not found or v_kart.tier::text <> (d.params ->> 'tier') then
      raise exception 'item_not_applicable: Bu kitap bu futbolcuya kullanilamaz (nadirlik).';
    end if;
    if not exists (select 1 from user_cards where owner_id = p_user_id and card_id = v_kart.id) then
      raise exception 'card_not_owned: Bu futbolcu koleksiyonunda yok.';
    end if;
    insert into player_progress (user_id, card_id) values (p_user_id, v_kart.id) on conflict do nothing;
    select * into p from player_progress where user_id = p_user_id and card_id = v_kart.id for update;
    v_maliyet := _level_cost(v_kart.tier, p.level);
    if v_maliyet is null then
      raise exception 'max_level: Futbolcu en yuksek seviyede.';
    end if;
    perform _item_take(p_user_id, p_slug, 1);
    update player_progress set copies = copies + (v_maliyet ->> 'copies')::int, updated_at = now()
    where user_id = p_user_id and card_id = v_kart.id;
    v_sonuc := jsonb_build_object('card_id', v_kart.id, 'copies_added', (v_maliyet ->> 'copies')::int);

  else
    -- Joker (seviye atlarken), indirim (seviye atlarken), etkinlik bileti
    -- (etkinlikler yok), kozmetik (giyilir) dogrudan kullanilmaz
    raise exception 'item_not_usable: Bu item dogrudan kullanilmaz.';
  end case;

  perform _ledger_add(p_user_id, 'item_use', 0,
    jsonb_build_object('slug', p_slug, 'qty', v_adet, 'target', coalesce(p_target, '{}'::jsonb), 'result', v_sonuc),
    'item', p_slug, 'item_use:' || p_user_id || ':' || p_request_key);
  return v_sonuc;
end;
$$;

-- 084 ile ayni; 'energy_drink' harcamasi satin alinan elmastan da dusulur
create or replace function _gem_add(p_user_id uuid, p_delta int, p_reason text, p_source text, p_key text)
returns int
language plpgsql as $$
declare
  v_gems int;
  v_paid int;
  v_eski gem_ledger%rowtype;
begin
  if unified_gem_wallet_enabled() then
    return _unified_gem_add(p_user_id,p_delta,p_reason,p_source,p_key,false,false);
  end if;
  -- Hızlı yol: anahtar zaten işlenmişse kilit almadan ilk sonucu döndür
  select * into v_eski from gem_ledger where idempotency_key = p_key;
  if found then
    return v_eski.gems_after;
  end if;
  select gems into v_gems from users where id = p_user_id for update;
  if not found then
    raise exception 'user_not_found: Oyuncu bulunamadi.';
  end if;
  -- Kilidi beklerken aynı anahtarla başka bir işlem bitmiş olabilir:
  -- READ COMMITTED'da bu sorgu yeni anlık görüntüyle onu görür.
  select * into v_eski from gem_ledger where idempotency_key = p_key;
  if found then
    return v_eski.gems_after;
  end if;
  if v_gems + p_delta < 0 then
    if p_reason not in ('chest_instant_open', 'gold_exchange', 'energy_drink') then
      raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %', -p_delta, v_gems;
    end if;
    -- 084: kalan kisim satin alinan elmastan (ayri defter satiri, ':paid')
    select paid_gems into v_paid from users where id = p_user_id;
    if v_gems + v_paid + p_delta < 0 then
      raise exception 'not_enough_gems: Yeterli elmas yok. Gerekli: %, mevcut: %', -p_delta, v_gems + v_paid;
    end if;
    perform _paid_gem_add(p_user_id, v_gems + p_delta, p_reason, p_source, p_key || ':paid');
    p_delta := -v_gems;
  end if;
  update users set gems = gems + p_delta where id = p_user_id;
  insert into gem_ledger (user_id, delta, gems_after, reason, source_id, idempotency_key)
  values (p_user_id, p_delta, v_gems + p_delta, p_reason, p_source, p_key);
  return v_gems + p_delta;
end;
$$;

-- p_expected_gems: oyuncunun gordugu fiyat. Gercek fiyat farkliysa dusulmez.
create or replace function buy_energy_drink(p_user_id uuid, p_expected_gems int, p_request_key text)
returns jsonb
language plpgsql as $$
declare
  v_key   text := 'energy_drink:' || p_user_id || ':' || p_request_key;
  v_fiyat int := coalesce((economy_config('match_energy') ->> 'drink_gems')::int, 20);
  v_max   int;
  v_replay boolean;
begin
  -- Kullanimi economy_v2_enabled ister (use_item): kullanilamayacak icecek satilmaz
  if not economy_flag('match_energy') or not economy_flag('economy_v2_enabled') then
    raise exception 'economy_disabled: Bu ozellik henuz acik degil.';
  end if;
  if coalesce(p_request_key, '') = '' then
    raise exception 'invalid_request: Istek anahtari eksik.';
  end if;
  -- use_item ve grant_item ile ayni kilit: canta siniri yarista asilmaz
  perform pg_advisory_xact_lock(hashtext('user_items:' || p_user_id::text));
  v_replay := exists (select 1 from gem_ledger where idempotency_key = v_key);
  if not v_replay then
    if p_expected_gems is distinct from v_fiyat then
      raise exception 'gem_cost_changed: Fiyat değişti: % elmas.', v_fiyat;
    end if;
    select max_stack into v_max from item_definitions where slug = 'energy_drink' and is_active;
    if not found then
      raise exception 'item_not_found: Item bulunamadi.';
    end if;
    if v_max is not null and _item_qty(p_user_id, 'energy_drink') >= v_max then
      raise exception 'item_stack_full: Çantanda en fazla % enerji içeceği olabilir.', v_max;
    end if;
    perform _gem_add(p_user_id, -v_fiyat, 'energy_drink', 'energy_drink', v_key);
    perform grant_item(p_user_id, 'energy_drink', 1, 'gem_shop', 'energy_drink', v_key);
  end if;
  return match_energy_state(p_user_id)
    || (select jsonb_build_object('gems_after', gems, 'paid_gems_after', paid_gems) from users where id = p_user_id)
    || jsonb_build_object('replay', v_replay);
end;
$$;
