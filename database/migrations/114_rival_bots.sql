-- =====================================================================
-- 114: DERECELİ BOTLAR — HAVUZ, KADRO, SÜRE VE GEÇMİŞ
-- =====================================================================
-- ZORLUK DEĞİŞMEDİ: _rival_params aynı; kart ve taktik seçimi 108'deki
-- formülle ayrı işlevlere taşındı (ölçülebilsin diye). Fiili oranlar
-- docs/BOT_RAKIP.md'de.
--
-- 1) SÜRE: bot mevkiyi süre dolmadan seçer.
-- 2) HAVUZ: yalnız silinmemiş, engelsiz bot hesapları; hepsi son sekiz
--    rakip arasındaysa yeni hesap açmak yerine boş olanlardan biri gelir.
--    Yeni hesap yalnız bütün botlar maçtayken açılır, avatarı olur.
-- 3) KADRO: kaldırılmış (pasif) kart seçilmez; 11 kart çıkmazsa maç
--    kurulmaz ve gerçek rakip araması sürer.
-- 4) GEÇMİŞ: maç sonucu rakibin O MAÇTAKİ puanını gösterir. Bot, yeni
--    rakibine göre puan alınca eski maçın ekranı değişiyordu.
-- 5) Aynı anda biten maçlarda son maç sırası kararlı.
-- Antrenman ve öğretici botunun kart ve taktik seçimi aynıdır.
-- =====================================================================

-- 108 eklerken adı alınmış hesaplar atlanmış olabilir: havuz 72'ye tamamlanır
do $$
declare v_id uuid;
begin
  while (select count(*) from bot_rivals) < 72 loop
    insert into users (email, password_hash, username, is_bot, mmr)
    values ('bot-' || gen_random_uuid() || '@bot.invalid', '!bot-giris-yok', _bot_random_username(), true,
            1000 + floor(random() * 700)::int)
    returning id into v_id;
    insert into bot_rivals (user_id) values (v_id);
  end loop;
  perform equip_cosmetic(r.user_id, 'avatar_0' || 1 + abs(hashtext(r.user_id::text)) % 5) from bot_rivals r
  where not exists (select 1 from user_equipped e where e.user_id = r.user_id and e.slot = 'avatar');
end $$;

create or replace function _rival_pick(p_user uuid) returns uuid
language plpgsql as $$
declare
  v_bot uuid;
  v_mmr int := (select mmr from users where id = p_user);
  v_tekrar boolean;
begin
  -- Önce son sekiz rakip dışından, yoksa onlardan biri
  foreach v_tekrar in array array[false, true] loop
    select u.id into v_bot from users u
    where u.id in (
      select k.id from users k
      join bot_rivals r on r.user_id = k.id
      where k.is_bot and k.deleted_at is null and not k.is_banned
        and get_active_match_id(k.id) is null
        and not users_blocked(p_user, k.id)
        and (v_tekrar or k.id not in (
              select case when m.player1_id = p_user then m.player2_id else m.player1_id end
              from matches m
              where p_user in (m.player1_id, m.player2_id) and m.mode = 'ranked'
              order by m.created_at desc limit 8))
      order by abs(k.mmr - v_mmr), k.id
      limit 8)
    order by random() limit 1
    for update skip locked;
    exit when v_bot is not null;
  end loop;

  if v_bot is null then
    insert into users (email, password_hash, username, is_bot)
    values ('bot-' || gen_random_uuid() || '@bot.invalid', '!bot-giris-yok', _bot_random_username(), true)
    returning id into v_bot;
    insert into bot_rivals (user_id) values (v_bot);
    perform equip_cosmetic(v_bot, 'avatar_0' || 1 + abs(hashtext(v_bot::text)) % 5);
  end if;

  update users
  set mmr = greatest(v_mmr + (floor(random() * 101) - 50)::int, 0),
      last_seen_at = now()
  where id = v_bot;
  return v_bot;
end;
$$;

-- ---------------------------------------------------------------------
-- ZORLUK SIRASI (108 kuralı; belgelendi ve sıralama kararlı yapıldı)
-- ---------------------------------------------------------------------
--   1. üçten az maç ya da son galibiyetten beri iki+ yenilgi  -> -2
--      (aradaki beraberlik seriyi bozmaz: GGGMBM -> -2)
--   2. son galibiyetten beri bir yenilgi ya da son on maçın
--      yarısından azı galibiyet                               -> -1
--      (3 galibiyet serisinden ÖNCE bakılır: MMMMMMMGGG -> -1)
--   3. üst üste üç galibiyet                                  ->  1
--   4. ötekiler                                               ->  0
create or replace function _rival_level(p_user uuid) returns smallint
language sql stable as $$
  with son as (
    select row_number() over (order by m.finished_at desc, m.created_at desc, m.id desc) as n,
           case when m.is_draw then 0 when m.winner_id = p_user then 1 else -1 end as s
    from matches m
    where p_user in (m.player1_id, m.player2_id) and m.mode = 'ranked' and m.status = 'finished'
    order by m.finished_at desc, m.created_at desc, m.id desc limit 10
  ), o as (
    select count(*) as mac,
           count(*) filter (where s = 1) as galibiyet,
           count(*) filter (where n < coalesce((select min(n) from son where s = 1), 99)  and s = -1) as yenilgi_serisi,
           count(*) filter (where n < coalesce((select min(n) from son where s <> 1), 99)) as galibiyet_serisi
    from son
  )
  select least(1, case
           when mac < 3 or yenilgi_serisi >= 2 then -2
           when yenilgi_serisi = 1 or (mac >= 5 and galibiyet * 2 < mac) then -1
           when galibiyet_serisi >= 3 then 1
           else 0 end
         + case when (select mmr from users where id = p_user) >= 1625 then 1 else 0 end)::smallint
  from o
$$;

-- ---------------------------------------------------------------------
-- KARARLAR (108 formülü aynen)
-- ---------------------------------------------------------------------
-- p_best, kart başına ayrı çekilir: en güçlü kartın seçilme oranı
-- p + (1-p)^n / n'dir (n uygun kart). Yalnız botun kendi eline bakar.
create or replace function _rival_card(p_match uuid, p_bot uuid, p_pos card_position, p_best numeric) returns uuid
language sql as $$
  select user_card_id from match_hands
  where match_id = p_match and user_id = p_bot and not is_played and position = p_pos
  order by (power + coalesce(chemistry, 0)) * case when random() < p_best then -1 else 0 end, random()
  limit 1
$$;

-- _bot_tactic kendisi de %40 'none' döner: fiili kullanım p_prob x 0,60
create or replace function _rival_tactic(p_version int, p_energy int, p_lead boolean, p_prob numeric) returns text
language sql as $$
  select case when random() < p_prob then _bot_tactic(p_version, p_energy, p_lead) else 'none' end
$$;

-- 108 gövdesi; "114" satırları değişti
create or replace function _bot_act(p_match_id uuid) returns boolean
language plpgsql as $$
declare
  m       matches%rowtype;
  v_bot   uuid;
  v_lead  boolean;
  v_pos   card_position;
  v_card  uuid;
  v_enerji int;
  p       record;                                                        -- 108
  v_sure  int;                                                           -- 108
begin
  select * into m from matches where id = p_match_id and status = 'active' for update skip locked;
  if not found then
    return false;
  end if;
  select u.id into v_bot from users u where u.id in (m.player1_id, m.player2_id) and u.is_bot;
  if v_bot is null then
    return false;
  end if;
  select y.* into p from match_bot_level l, _rival_params(l.level) y where l.match_id = m.id; -- 108
  -- insan gibi dusun (son degisiklikten bu yana)
  v_sure := _bot_think_seconds(m.id, m.round_number, m.phase);
  if p.guc is not null then                                              -- 108: 2-9 sn
    v_sure := v_sure + abs(hashtext(m.round_number || coalesce(m.phase, '') || m.id::text)) % 5;
  end if;
  if now() - m.updated_at < make_interval(secs => v_sure)
     -- 114: 9 sn'lik düşünme 5+3 sn'lik mevki aşamasını aşıyor, mevkiyi süre
     -- aşımı seçiyordu. Seviyeli bot son 2 saniyeye kalmadan oynar.
     and (p.guc is null or now() < m.turn_deadline - interval '2 seconds') then
    return false;
  end if;

  v_lead := (m.lead_player_id = v_bot);
  select energy into v_enerji from match_players where match_id = m.id and user_id = v_bot;

  if rules_simultaneous(m.rules_version) then
    if m.phase = 'position' then
      if not v_lead then
        return false;
      end if;
      -- iki tarafin da karti olan mevkilerden, %75 en guclu kartimin mevkii
      select h.position into v_pos from match_hands h
      where h.match_id = m.id and h.user_id = v_bot and not h.is_played
        and exists (select 1 from match_hands o where o.match_id = m.id and o.user_id <> v_bot
                    and not o.is_played and o.position = h.position)
      order by case when random() < coalesce(p.en_iyi, 0.75)             -- 108
                    then -(h.power + coalesce(h.chemistry, 0)) else random() * 100 end
      limit 1;
      if v_pos is null then
        return false;   -- zamanlayici otomatik secer
      end if;
      perform choose_position(v_bot, m.id, v_pos);
      return true;
    end if;
    -- secim asamasi
    if exists (select 1 from match_moves where match_id = m.id and round_number = m.round_number and user_id = v_bot) then
      return false;
    end if;
    if p.guc is null then
      v_card := _bot_card(m.id, v_bot, m.required_position, v_lead);
    else                                                                 -- 108
      v_card := _rival_card(m.id, v_bot, m.required_position, p.en_iyi);   -- 114
    end if;
    if v_card is null then
      return false;
    end if;
    perform play_card(v_bot, m.id, v_card,
                      case when p.guc is not null then _rival_tactic(m.rules_version, v_enerji, v_lead, p.taktik) -- 114
                           else _bot_tactic(m.rules_version, v_enerji, v_lead) end);
    return true;
  end if;

  -- sirali kurallar (surum 1-3)
  if m.current_turn_id <> v_bot then
    return false;
  end if;
  v_lead := (m.required_position is null);
  v_card := _bot_card(m.id, v_bot, m.required_position, v_lead);
  if v_card is null and v_lead then
    return false;
  end if;
  perform play_card(v_bot, m.id, v_card,
                    case when v_card is null then 'none' else _bot_tactic(m.rules_version, v_enerji, v_lead) end);
  return true;
end;
$$;

-- 108 gövdesi; "114" satırları değişti
create or replace function _bot_build_deck2(p_bot uuid, p_against_deck uuid, p_against_user uuid, p_offset int)
returns uuid
language plpgsql as $$
declare
  v_deck   uuid;
  v_v5     boolean := rules_level_power(current_rules_version());
  v_mmr    int := (select mmr from users where id = p_against_user);
  r        record;
  v_card   uuid;
  v_uc     uuid;
  v_secili uuid[] := '{}';
  v_kart   uuid[] := '{}';                                               -- 108
begin
  select id into v_deck from decks where owner_id = p_bot and is_active;
  if v_deck is null then
    insert into decks (owner_id, name, is_active) values (p_bot, 'Kadro', true) returning id into v_deck;
  end if;
  delete from deck_cards where deck_id = v_deck;

  for r in
    select c.position, c.tier,
           c.power + case when v_v5 then card_level_bonus(p_against_user, c.id, v_mmr) else 0 end
             + p_offset as etkin   -- 042: ogretici botu icin guc kaydirma
    from deck_cards dc
    join user_cards uc on uc.id = dc.user_card_id
    join cards c on c.id = uc.card_id
    where dc.deck_id = p_against_deck
  loop
    -- ayni mevki + sinif, etkin guc +-3; yoksa ayni mevki + sinif en yakin; yoksa ayni mevki
    select c.id into v_card from cards c
    where c.is_active and c.position = r.position and c.tier = r.tier and abs(c.power - r.etkin) <= 3   -- 114
      and not (c.id = any (v_kart))                                      -- 108
    order by random() limit 1;
    if v_card is null then
      select c.id into v_card from cards c
      where c.is_active and c.position = r.position and c.tier = r.tier   -- 114
        and not (c.id = any (v_kart))                                    -- 108
      order by abs(c.power - r.etkin), random() limit 1;
    end if;
    if v_card is null then
      select c.id into v_card from cards c
      where c.is_active and c.position = r.position and c.tier <> 'legend'   -- 114
        and not (c.id = any (v_kart))                                    -- 108
      order by abs(c.power - r.etkin), random() limit 1;
    end if;
    if v_card is null then                                               -- 114
      raise exception 'bot_unavailable: Rakip kadrosu şu an kurulamadı. Biraz sonra tekrar dene.';
    end if;
    v_kart := v_kart || v_card;                                          -- 108

    select uc.id into v_uc from user_cards uc
    where uc.owner_id = p_bot and uc.card_id = v_card and uc.locked_match_id is null
      and not (uc.id = any (v_secili))
    limit 1;
    if v_uc is null then
      insert into user_cards (owner_id, card_id) values (p_bot, v_card) returning id into v_uc;
    end if;
    v_secili := v_secili || v_uc;
    insert into deck_cards (deck_id, user_card_id) values (v_deck, v_uc);
    v_card := null; v_uc := null;
  end loop;

  if cardinality(v_kart) <> squad_size() then                            -- 114
    raise exception 'bot_unavailable: Rakip kadrosu şu an kurulamadı. Biraz sonra tekrar dene.';
  end if;
  return v_deck;
end;
$$;

-- 113 gövdesi; "114" satırları değişti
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

  begin                                                                  -- 114
    v_level := _rival_level(p_user_id);
    v_bot   := _rival_pick(p_user_id);
    v_deck  := _bot_build_deck2(v_bot, p_deck_id, p_user_id, (select guc from _rival_params(v_level)));
    v_match := _create_match(v_bot, v_deck, '{}', p_user_id, p_deck_id, p_protected_card_ids);
    insert into match_bot_level (match_id, level) values (v_match, v_level);
  exception when others then
    -- 114: bot hazırlanamadıysa yarım maç kalmaz; gerçek rakip araması sürer
    insert into economy_errors (context, user_id, error) values ('bot_match', p_user_id, sqlerrm);
    return r;
  end;

  update matchmaking_queue set status = 'matched', match_id = v_match where user_id = p_user_id;
  return json_build_object('status', 'matched', 'match_id', v_match);
end;
$$;

-- Son gövde; yalnız rakibin puanı değişti
create or replace function get_match_result(p_user_id uuid, p_match_id uuid)
 RETURNS json
 LANGUAGE plpgsql
 STABLE
AS $function$
declare
  m       matches%rowtype;
  v_opp   uuid;
  v_kazandim boolean;
begin
  select * into m from matches where id = p_match_id;

  if not found or p_user_id not in (m.player1_id, m.player2_id) then
    raise exception 'Bu macin oyuncusu degilsiniz.';
  end if;

  if m.status <> 'finished' then
    raise exception 'Bu mac henuz bitmedi.';
  end if;

  v_opp := _opponent_of(m, p_user_id);
  v_kazandim := (m.winner_id = p_user_id);

  return json_build_object(
    'match_id',       m.id,
    'is_draw',        m.is_draw,
    'did_i_win',      v_kazandim,
    'my_score',       case when m.player1_id = p_user_id
                           then m.p1_captured_count else m.p2_captured_count end,
    'opponent_score', case when m.player1_id = p_user_id
                           then m.p2_captured_count else m.p1_captured_count end,
    'total_rounds',   m.round_number - 1,
    'finished_at',    m.finished_at,

    'opponent', (
      select json_build_object('id', u.id, 'username', u.username,
                               'avatar_url', u.avatar_url,
                               -- 114: o maçtaki puanı; sonraki maçları eski ekranı değiştirmez
                               'mmr', coalesce(p.mmr_after, p.mmr_before, u.mmr))
      from users u left join match_players p on p.match_id = m.id and p.user_id = u.id
      where u.id = v_opp
    ),

    -- ---- KAYBEDILEN KARTLAR (bu macta benden gidenler) ----
    'cards_lost', (
      select coalesce(json_agg(
        json_build_object(
          'user_card_id', ct.user_card_id,
          'card_id',      c.id,
          'full_name',    c.full_name,
          'position',     c.position,
          'tier',         c.tier,
          'power',        c.power,
          'image_url',    c.image_url,
          'nationality',  c.nationality,
          'league',       c.league,
          'club',         c.club,
          'attributes',   card_attributes_json(
            c.shooting, c.pace, c.physical,
            c.defending, c.dribbling, c.acceleration
          )
        ) order by tier_rank(c.tier) desc, c.power desc
      ), '[]'::json)
      from card_transfers ct
      join cards c on c.id = ct.card_id
      where ct.match_id = p_match_id and ct.from_user_id = p_user_id
    ),

    -- ---- KAZANILAN KARTLAR (bu macta bana gelenler) ----
    'cards_won', (
      select coalesce(json_agg(
        json_build_object(
          'user_card_id', ct.user_card_id,
          'card_id',      c.id,
          'full_name',    c.full_name,
          'position',     c.position,
          'tier',         c.tier,
          'power',        c.power,
          'image_url',    c.image_url,
          'nationality',  c.nationality,
          'league',       c.league,
          'club',         c.club,
          'attributes',   card_attributes_json(
            c.shooting, c.pace, c.physical,
            c.defending, c.dribbling, c.acceleration
          )
        ) order by tier_rank(c.tier) desc, c.power desc
      ), '[]'::json)
      from card_transfers ct
      join cards c on c.id = ct.card_id
      where ct.match_id = p_match_id and ct.to_user_id = p_user_id
    ),

    -- ---- GUNCEL PROFIL (coin/MMR/koruma hakki degisti) ----
    'my_profile', (
      select json_build_object(
        'id', u.id, 'username', u.username, 'email', u.email,
        'avatar_url', u.avatar_url, 'coins', u.coins,
        'protection_slots', u.protection_slots, 'mmr', u.mmr,
        'wins', u.wins, 'losses', u.losses, 'draws', u.draws
      )
      from users u where u.id = p_user_id
    )
  );
end;
$function$;
