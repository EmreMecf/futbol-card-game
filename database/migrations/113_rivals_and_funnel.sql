-- 113: Ranked rivals. Effective tactic rates stay unchanged. Other modes keep 041.
create or replace function _rival_pick(p_user uuid) returns uuid
language plpgsql as $$
declare
  v_bot uuid;
  v_mmr int := (select mmr from users where id = p_user);
begin
  select x.id into v_bot from (
    select u.id from users u
    join bot_rivals r on r.user_id = u.id
    where u.is_bot and u.deleted_at is null and get_active_match_id(u.id) is null
      and not u.is_banned
      and not users_blocked(p_user, u.id)
      and u.id not in (select case when m.player1_id = p_user then m.player2_id else m.player1_id end
                       from matches m
                       where p_user in (m.player1_id, m.player2_id) and m.mode = 'ranked'
                       order by m.created_at desc, m.id desc limit 8)
    order by abs(u.mmr - v_mmr), u.id
    limit 8
  ) x
  order by random() limit 1;

  if v_bot is null then
    insert into users (email, password_hash, username, is_bot, mmr)
    values ('bot-' || gen_random_uuid() || '@bot.invalid', '!bot-giris-yok', _bot_random_username(), true, v_mmr)
    returning id into v_bot;
    insert into bot_rivals (user_id) values (v_bot);
    perform equip_cosmetic(v_bot, 'avatar_0' || (1+floor(random()*5)::int));
  end if;

  update users
  set last_seen_at = now()
  where id = v_bot;
  return v_bot;
end;
$$;

create or replace function _rival_level(p_user uuid) returns smallint
language sql stable as $$
  with son as (
    select row_number() over (order by m.finished_at desc, m.id desc) as n,
           case when m.is_draw then 0 when m.winner_id = p_user then 1 else -1 end as s
    from matches m
    where p_user in (m.player1_id, m.player2_id) and m.mode = 'ranked' and m.status = 'finished'
    order by m.finished_at desc, m.id desc limit 10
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

create or replace function _rival_wait_seconds(p_user uuid, p_since timestamptz) returns int
language sql stable as $$
  select case when exists (select 1 from matchmaking_queue q
                           where q.status = 'searching' and q.user_id <> p_user
                             and q.updated_at >= now() - interval '20 seconds'
                             and not users_blocked(p_user, q.user_id))
              then 32
              else 11 + (abs(hashtext(p_user::text || p_since::text)::bigint) % 8)::int end
$$;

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
    where c.is_active and c.position = r.position and c.tier = r.tier and abs(c.power - r.etkin) <= 3
      and not (c.id = any (v_kart))                                      -- 108
    order by random() limit 1;
    if v_card is null then
      select c.id into v_card from cards c
      where c.is_active and c.position = r.position and c.tier = r.tier
        and not (c.id = any (v_kart))                                    -- 108
      order by abs(c.power - r.etkin), random() limit 1;
    end if;
    if v_card is null then
      select c.id into v_card from cards c
      where c.is_active and c.position = r.position and c.tier <> 'legend'
        and not (c.id = any (v_kart))                                    -- 108
      order by abs(c.power - r.etkin), random() limit 1;
    end if;
    if v_card is null then
      raise exception 'Bu mevki icin uygun aktif kart bulunamadi.';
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

create or replace function _ranked_tactic(p_version int, p_energy int, p_lead boolean, p_rate numeric) returns text
language plpgsql volatile as $$
declare
  v_secenek text[];
  t text;
begin
  if not rules_tactics_enabled(p_version) or random() >= p_rate then
    return 'none';
  end if;
  foreach t in array case when p_lead
                          then array['high_press', 'counter_attack', 'high_press', 'defensive_wall']
                          else array['defensive_wall', 'counter_attack', 'defensive_wall', 'high_press'] end loop
    if tactic_cost_for(p_version, t) <= coalesce(p_energy, 0) then
      v_secenek := v_secenek || t;
    end if;
  end loop;
  if v_secenek is null then
    return 'none';
  end if;
  return v_secenek[1 + floor(random() * array_length(v_secenek, 1))::int];
end;
$$;

create or replace function _rival_params(p_level smallint)
returns table (guc int, en_iyi numeric, taktik numeric)
language sql immutable as $$
  select g, e, t from (values
    (-2, -2, 0.30, 0.12),
    (-1, -1, 0.45, 0.24),
    ( 0,  0, 0.50, 0.30),
    ( 1,  1, 0.65, 0.42)) v(l, g, e, t)
  where l = p_level
$$;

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
  v_best boolean;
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
  -- Leave two scheduler ticks for simultaneous position/pick deadlines.
  if now() - m.updated_at < make_interval(secs => v_sure)
     and (p.guc is null or not rules_simultaneous(m.rules_version)
          or m.turn_deadline > now() + interval '2 seconds') then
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
      v_best := random() < p.en_iyi;
      select h.position into v_pos from match_hands h
      where h.match_id = m.id and h.user_id = v_bot and not h.is_played
        and exists (select 1 from match_hands o where o.match_id = m.id and o.user_id <> v_bot
                    and not o.is_played and o.position = h.position)
      order by case when coalesce(v_best, random() < 0.75)
                    then -(h.power + coalesce(h.chemistry, 0)) else random() * 100 end, random()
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
      v_best := random() < p.en_iyi;
      select user_card_id into v_card from match_hands
      where match_id = m.id and user_id = v_bot and not is_played and position = m.required_position
      order by case when v_best then -(power + coalesce(chemistry, 0)) else 0 end, random()
      limit 1;
    end if;
    if v_card is null then
      return false;
    end if;
    perform play_card(v_bot, m.id, v_card,
                      case when p.guc is not null then _ranked_tactic(m.rules_version, v_enerji, v_lead, p.taktik)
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
      exists (select 1 from pack_openings p where p.user_id = k.id and p.coins_spent > 0) as paket,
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
      jsonb_build_object('key', 'first_pack', 'label', 'Altınla paket açtı'),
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

