-- =====================================================================
-- 108: RAKİP BULUNAMAYINCA GELEN BOTLAR (bots_v1, KAPALI gelir)
-- =====================================================================
-- 041'in eşleştirme botu genişletildi; ikinci bir bot sistemi kurulmadı.
--
-- 1) KALICI KADRO: kendi adı ve avatarı olan 72 hesap (bot_rivals).
--    Puanı, galibiyeti ve mağlubiyeti yalnız oynadığı maçlardan oluşur;
--    uydurma istatistik yazılmaz. Antrenman, öğretici ve hafta sonu
--    etkinliği bu hesapları kullanmaz.
-- 2) GERÇEK OYUNCU HER ZAMAN ÖNCE: aramada başka oyuncu yoksa bot 11-18
--    saniyede gelir. Başka biri arıyorsa 32 saniye beklenir; find_match
--    iki oyuncuyu en geç 30 saniyede eşleştirir.
-- 3) ZORLUK oyuncunun son dereceli maçlarına göre seçilir (_rival_level).
--    Üst üste kaybeden daha kolay, üst üste kazanan daha zor rakip görür.
--    Bot hiçbir seviyede oyuncunun elini okumaz; sonuç önceden belli değildir.
--
-- DEĞİŞMEYENLER: find_match, ödüller, puan (+-25), enerji, sıralama
-- (botlar sıralamada görünmez), yönetim panelindeki bot süzgeci.
-- =====================================================================

create table if not exists bot_rivals (
  user_id uuid primary key references users(id) on delete cascade
);

-- Maçın bot seviyesi. Satırı olmayan bot maçları 041 davranışıyla sürer.
create table if not exists match_bot_level (
  match_id uuid primary key references matches(id) on delete cascade,
  level    smallint not null check (level between -2 and 1)
);

-- ---------------------------------------------------------------------
-- 1) HESAPLAR
-- ---------------------------------------------------------------------
do $$
declare
  v_ad text;
  v_id uuid;
  i    int := 0;
begin
  foreach v_ad in array array[
    'mertcan_34','emirhan07','Kerem Y','burakk61','ardaaa10','yusuf.k','efe_demir','onur1905x',
    'kaanozt','tolgahan16','selin_k','eceeyldz','zeynepp35','elif.nur','derya_06','erenn22',
    'umutcan55','cemal_b','hakan.t','serkann','volkan42','AyseGl','defneee','ilker.s',
    'sinan_01','tuna_han','alperen27','batuhan.k','oguz_tr','furkan63','halil.ibo','ismail_c',
    'gokhan.a','muratcan9','nisa_07','melisaaa','beyzanur1','irem.d','berkeyy','dogukan33',
    'yigit_ak','semihh','taylan.b','utku_35','koray1453','levent_m','orhunn','polat.e',
    'ridvan_44','samet.y','tarik_58','ugurcan8','veli.han','yasin_52','zaferr','caner_k',
    'lucas_mrt','diego.r9','marco_b','jonas_w','leo.silva7','mateo_10','noah_k','adam.w23',
    'sara_lind','nina.k','pedro_s8','omar.h','ivan_p','tomas_v','alex.m90','danielr_7'] loop
    i := i + 1;
    insert into users (email, password_hash, username, is_bot, mmr)
    values ('rakip-' || i || '@bot.invalid', '!bot-giris-yok', v_ad, true, 1000 + (i * 37) % 700)
    on conflict do nothing
    returning id into v_id;
    if v_id is not null then
      insert into bot_rivals (user_id) values (v_id);
      perform equip_cosmetic(v_id, 'avatar_0' || 1 + i % 5);
    end if;
    v_id := null;
  end loop;
end $$;

-- Antrenman, öğretici ve hafta sonu botu: 041 ile aynı, yalnız bot_rivals dışarıda
create or replace function _bot_pick(p_user uuid) returns uuid
language plpgsql as $$
declare
  v_bot uuid;
  v_mmr int := (select mmr from users where id = p_user);
begin
  select u.id into v_bot from users u
  where u.is_bot
    and not exists (select 1 from bot_rivals r where r.user_id = u.id)   -- 108
    and get_active_match_id(u.id) is null
    and u.id not in (select mp2.user_id from match_players mp
                     join match_players mp2 on mp2.match_id = mp.match_id and mp2.user_id <> mp.user_id
                     join matches m on m.id = mp.match_id
                     where mp.user_id = p_user order by m.created_at desc limit 5)
  order by random() limit 1
  for update skip locked;

  if v_bot is null then
    insert into users (email, password_hash, username, is_bot)
    values ('bot-' || gen_random_uuid() || '@bot.invalid', '!bot-giris-yok', _bot_random_username(), true)
    returning id into v_bot;
  end if;

  update users set mmr = greatest(v_mmr + (floor(random() * 101) - 50)::int, 0) where id = v_bot;
  return v_bot;
end;
$$;

-- Dereceli maçın rakibi: puanı en yakın sekiz boş hesaptan biri; son sekiz
-- rakip ve engellenenler gelmez. Hepsi doluysa havuz bir hesap büyür.
create or replace function _rival_pick(p_user uuid) returns uuid
language plpgsql as $$
declare
  v_bot uuid;
  v_mmr int := (select mmr from users where id = p_user);
begin
  select x.id into v_bot from (
    select u.id from users u
    join bot_rivals r on r.user_id = u.id
    where get_active_match_id(u.id) is null
      and not u.is_banned
      and not users_blocked(p_user, u.id)
      and u.id not in (select case when m.player1_id = p_user then m.player2_id else m.player1_id end
                       from matches m
                       where p_user in (m.player1_id, m.player2_id) and m.mode = 'ranked'
                       order by m.created_at desc limit 8)
    order by abs(u.mmr - v_mmr), u.id
    limit 8
  ) x
  order by random() limit 1;

  if v_bot is null then
    insert into users (email, password_hash, username, is_bot)
    values ('bot-' || gen_random_uuid() || '@bot.invalid', '!bot-giris-yok', _bot_random_username(), true)
    returning id into v_bot;
    insert into bot_rivals (user_id) values (v_bot);
  end if;

  update users
  set mmr = greatest(v_mmr + (floor(random() * 101) - 50)::int, 0),
      last_seen_at = now()
  where id = v_bot;
  return v_bot;
end;
$$;

-- ---------------------------------------------------------------------
-- 2) ZORLUK
-- ---------------------------------------------------------------------
--  -2 çok kolay : ilk üç dereceli maç ya da üst üste iki ve daha çok yenilgi
--  -1 kolay     : son maç yenilgi ya da son on maçın yarısından azı galibiyet
--   0 denk
--   1 zor       : üst üste üç ve daha çok galibiyet
-- Master ve üstünde (1625+) bir basamak zorlaşır: üst ligler bot yenerek
-- kolayca çıkılmaz.
create or replace function _rival_level(p_user uuid) returns smallint
language sql stable as $$
  with son as (
    select row_number() over (order by m.finished_at desc) as n,
           case when m.is_draw then 0 when m.winner_id = p_user then 1 else -1 end as s
    from matches m
    where p_user in (m.player1_id, m.player2_id) and m.mode = 'ranked' and m.status = 'finished'
    order by m.finished_at desc limit 10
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

-- Seviyenin karşılığı: kadro gücü farkı, en güçlü kartı seçme ve taktik
-- kullanma olasılığı. Güç farkı küçük tutuldu: 2 puandan fazlası maçın
-- sonucunu baştan belli ediyordu (docs/BOT_RAKIP.md, ölçüm).
create or replace function _rival_params(p_level smallint)
returns table (guc int, en_iyi numeric, taktik numeric)
language sql immutable as $$
  select g, e, t from (values
    (-2, -2, 0.30, 0.20),
    (-1, -1, 0.45, 0.40),
    ( 0,  0, 0.50, 0.50),
    ( 1,  1, 0.65, 0.70)) v(l, g, e, t)
  where l = p_level
$$;

-- Bot ne zaman gelsin? Başka arayan varsa gerçek eşleşmeye süre tanınır.
create or replace function _rival_wait_seconds(p_user uuid, p_since timestamptz) returns int
language sql stable as $$
  select case when exists (select 1 from matchmaking_queue q
                           where q.status = 'searching' and q.user_id <> p_user
                             and q.updated_at >= now() - interval '20 seconds'
                             and not users_blocked(p_user, q.user_id))
              then 32
              else 11 + abs(hashtext(p_user::text || p_since::text)) % 8 end
$$;

-- 092 ile aynı; yalnız bekleme, rakip seçimi ve seviye değişti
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

-- ---------------------------------------------------------------------
-- 3) KADRO: aynı kart iki kez seçilmez (042 gövdesi + "108" satırları)
-- ---------------------------------------------------------------------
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
    where c.position = r.position and c.tier = r.tier and abs(c.power - r.etkin) <= 3
      and not (c.id = any (v_kart))                                      -- 108
    order by random() limit 1;
    if v_card is null then
      select c.id into v_card from cards c
      where c.position = r.position and c.tier = r.tier
        and not (c.id = any (v_kart))                                    -- 108
      order by abs(c.power - r.etkin), random() limit 1;
    end if;
    if v_card is null then
      select c.id into v_card from cards c
      where c.position = r.position and c.tier <> 'legend'
        and not (c.id = any (v_kart))                                    -- 108
      order by abs(c.power - r.etkin), random() limit 1;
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

  return v_deck;
end;
$$;

-- ---------------------------------------------------------------------
-- 4) HAMLE: 041 gövdesi; seviyeli maçta kart, taktik ve düşünme süresi
--    seviyeye göre. Bot yalnız kendi elini görür.
-- ---------------------------------------------------------------------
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
  if now() - m.updated_at < make_interval(secs => v_sure) then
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
      select user_card_id into v_card from match_hands
      where match_id = m.id and user_id = v_bot and not is_played and position = m.required_position
      order by (power + coalesce(chemistry, 0)) * case when random() < p.en_iyi then -1 else 0 end, random()
      limit 1;
    end if;
    if v_card is null then
      return false;
    end if;
    perform play_card(v_bot, m.id, v_card,
                      case when random() < p.taktik then _bot_tactic(m.rules_version, v_enerji, v_lead) -- 108
                           when p.guc is not null then 'none'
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

-- ---------------------------------------------------------------------
-- 5) ENGELLEME her rakipte çalışır (088 gövdesi; bot koşulu kalktı)
-- ---------------------------------------------------------------------
create or replace function block_player(p_user uuid, p_target uuid) returns jsonb
language plpgsql as $$
begin
  if p_user = p_target then raise exception 'block_self: Kendini engelleyemezsin.'; end if;
  if not exists (select 1 from users where id = p_target) then
    raise exception 'player_not_found: Oyuncu bulunamadi.';
  end if;
  if (select count(*) from user_blocks where blocker_id = p_user) >= 1000 then
    raise exception 'block_limit: En fazla 1000 oyuncu engellenebilir.';
  end if;
  insert into user_blocks (blocker_id, blocked_id) values (p_user, p_target) on conflict do nothing;
  delete from friendships where user_low = least(p_user, p_target) and user_high = greatest(p_user, p_target);
  update friend_challenges set status = 'cancelled', responded_at = now()
  where status = 'pending' and ((from_id = p_user and to_id = p_target) or (from_id = p_target and to_id = p_user));
  return jsonb_build_object('blocked', true, 'player_id', p_target);
end;
$$;
