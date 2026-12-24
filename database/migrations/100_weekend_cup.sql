-- =====================================================================
-- 100 — HAFTA SONU ETKİNLİĞİ: BRONZ KUPASI (V2, özellik 04)
-- =====================================================================
-- Cumartesi 00:00 – pazartesi 00:00 (Türkiye saati), üç bölüm.
--   * Kartlar EŞİT ve HAZIRDIR: iki taraf aynı 11 kartla oynar. Bölümler
--     bronz, gümüş ve altın kart kullanır; kadro o hafta sonu herkeste aynı.
--   * Rakip bottur. Yeni canlı eşleşme sırası YOK.
--   * Kazanan bir sonraki bölüme geçer. Kaybeden ya da berabere kalan aynı
--     bölümü dilediği kadar ücretsiz tekrar oynar.
--   * Süre bitmeden BAŞLAYAN maç, süre sonrasında bitse de sayılır.
--   * Yarım kalan maç ve biten bölümler kaydedilir; oyuncu kaldığı yerden sürer.
--   * Ödül yalnız bir kez kazanılan "Bronz Kupası" rozetidir. Altın, elmas,
--     kart, puan, enerji ve sandık YOK (maç 'training' yolundan biter, 041).
--   * Hazır kartlar botun üstünde durur; oyuncunun envanterine, kadrosuna ve
--     kart seviyesine dokunulmaz. Maç kural sürümü 4 ile kurulur: seviye
--     bonusu yoktur, akış ve taktikler dereceli maçla aynıdır.
--
-- Anahtar: weekend_cup_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Ölçüm: feature_counters (097), oyuncu bilgisi içermez.
-- =====================================================================

create table if not exists weekend_cup_runs (
  user_id       uuid not null references users(id) on delete cascade,
  weekend       date not null,                       -- cumartesi günü
  stage_won     smallint not null default 0 check (stage_won between 0 and 3),
  started_at    timestamptz not null default now(),
  completed_at  timestamptz,
  primary key (user_id, weekend)
);
comment on table weekend_cup_runs is '100: hafta sonu kupası ilerlemesi. Rozet = herhangi bir hafta sonunu tamamlamış olmak.';

create table if not exists weekend_cup_matches (
  match_id  uuid primary key references matches(id) on delete cascade,
  user_id   uuid not null,
  weekend   date not null,
  stage     smallint not null check (stage between 1 and 3),
  foreign key (user_id, weekend) references weekend_cup_runs(user_id, weekend) on delete cascade
);
create index if not exists weekend_cup_matches_run_idx on weekend_cup_matches (user_id, weekend);

-- İçinde bulunulan ya da sıradaki hafta sonu
create or replace function weekend_cup_window(p_now timestamptz, out weekend date, out starts_at timestamptz, out ends_at timestamptz)
language sql stable as $$
  select g, g::timestamp at time zone 'Europe/Istanbul', (g + 2)::timestamp at time zone 'Europe/Istanbul'
  from (select d + case extract(isodow from d)::int when 7 then -1 else 6 - extract(isodow from d)::int end as g
        from (select _tr_day(p_now) as d) a) b
$$;

-- Bölümün hazır kadrosu: o hafta sonu herkeste ve iki tarafta aynı 11 kart
create or replace function weekend_cup_cards(p_weekend date, p_stage int)
returns table (card_id uuid, slug text, name text, "position" card_position, tier card_tier, power int)
language sql stable as $$
  with need as (
    select formation_slot_position(s) as pos, count(*) as n from generate_series(0, squad_size() - 1) s group by 1
  ), ranked as (
    select c.*, row_number() over (partition by c.position
      -- Sınıfta yeterli kart yoksa efsane dışı en yakın kartla tamamlanır
      order by (c.tier = (array['bronze', 'silver', 'gold']::card_tier[])[p_stage]) desc,
               md5(c.id::text || p_weekend::text || p_stage::text)) as sira
    from cards c where c.is_active and c.tier <> 'legend'
  )
  select r.id, r.slug, r.full_name, r.position, r.tier, r.power
  from ranked r join need on need.pos = r.position and r.sira <= need.n
  order by r.position, r.power desc
$$;

create or replace function weekend_cup_state(p_user uuid, p_now timestamptz default now()) returns jsonb
language plpgsql stable as $$
declare
  w record;
  r weekend_cup_runs%rowtype;
  v_badge boolean := exists (select 1 from weekend_cup_runs where user_id = p_user and completed_at is not null);
  v_won int;
begin
  -- İlk öğretici dışı maçtan önce görünmez. Kazanılmış rozet kapalıyken de görünür.
  if not economy_flag('weekend_cup_v1')
     or not exists (select 1 from matches m where m.status = 'finished' and m.mode <> 'tutorial'
                    and (m.player1_id = p_user or m.player2_id = p_user)) then
    return jsonb_build_object('open', false, 'badge', v_badge);
  end if;
  select * into w from weekend_cup_window(p_now);
  select * into r from weekend_cup_runs where user_id = p_user and weekend = w.weekend;
  v_won := coalesce(r.stage_won, 0);
  return jsonb_build_object(
    'open', true, 'badge', v_badge,
    'live', p_now >= w.starts_at and p_now < w.ends_at,
    'starts_at', w.starts_at, 'ends_at', w.ends_at, 'server_time', p_now,
    'stage_won', v_won, 'stages', 3,
    -- Yarım kalan kupa maçı (süre bitse de sürdürülür)
    'match_id', (select cm.match_id from weekend_cup_matches cm join matches m on m.id = cm.match_id
                 where cm.user_id = p_user and m.status = 'active' limit 1),
    'cards', case when v_won < 3 then (
      select jsonb_agg(jsonb_build_object('slug', c.slug, 'name', c.name, 'position', c.position, 'tier', c.tier, 'power', c.power))
      from weekend_cup_cards(w.weekend, v_won + 1) c) end);
end;
$$;

-- HAZIR KARTLI MAÇ: iki taraf aynı kartlarla, bota karşı, ödülsüz ('training').
-- Çağıran, eşleştirme kilidini almış ve süren maç olmadığını denetlemiş olmalı.
create or replace function _ready_match(p_user uuid, p_rules int, p_cards uuid[]) returns uuid
language plpgsql as $$
declare
  c        cards%rowtype;
  v_bot    uuid := _bot_pick(p_user);
  v_deck   uuid;
  v_match  uuid;
  v_first  uuid := case when random() < 0.5 then p_user else v_bot end;
  v_uc     uuid;
  v_taraf  uuid;
begin
  delete from matchmaking_queue where user_id = p_user;
  select id into v_deck from decks where owner_id = v_bot and is_active;
  if v_deck is null then
    insert into decks (owner_id, name, is_active) values (v_bot, 'Kadro', true) returning id into v_deck;
  end if;

  perform set_config('futbol.rules_version_override', p_rules::text, true);
  insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, mode)
  values (v_bot, p_user, v_first, v_first, now() + make_interval(secs => turn_timeout_seconds()), 'training')
  returning id into v_match;
  perform set_config('futbol.rules_version_override', '', true);
  -- Oyuncunun kendi kadrosu kullanılmaz: deste sütunu yalnız kayıt içindir
  insert into match_players (match_id, user_id, deck_id) values (v_match, v_bot, v_deck), (v_match, p_user, v_deck);

  for c in select * from cards where id = any (p_cards) order by position, power desc, id loop
    foreach v_taraf in array array[v_bot, p_user] loop
      -- Botun boşta kopyası varsa yeniden kullanılır
      select id into v_uc from user_cards
        where owner_id = v_bot and card_id = c.id and locked_match_id is null limit 1;
      if v_uc is null then
        insert into user_cards (owner_id, card_id) values (v_bot, c.id) returning id into v_uc;
      end if;
      update user_cards set locked_match_id = v_match where id = v_uc;
      insert into match_hands (match_id, user_id, user_card_id, card_id, position, tier, power, chemistry)
        values (v_match, v_taraf, v_uc, c.id, c.position, c.tier, c.power, 0);
      v_uc := null;
    end loop;
  end loop;
  return v_match;
end;
$$;

create or replace function weekend_cup_start(p_user uuid, p_now timestamptz default now()) returns json
language plpgsql as $$
declare
  w record;
  v_active uuid;
  v_stage  int;
  v_match  uuid;
begin
  -- Eşleştirme kilidi: aynı anda canlı maç ya da ikinci kupa maçı kurulmaz
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  v_active := get_active_match_id(p_user);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;
  if (select is_banned from users where id = p_user) then
    raise exception 'Hesabiniz askiya alinmis.';
  end if;
  if not (weekend_cup_state(p_user, p_now) ->> 'open')::boolean then
    raise exception 'cup_closed: Etkinlik şu an kapalı.';
  end if;
  select * into w from weekend_cup_window(p_now);
  if p_now < w.starts_at or p_now >= w.ends_at then
    raise exception 'cup_ended: Etkinlik şu an açık değil.';
  end if;
  insert into weekend_cup_runs (user_id, weekend, started_at) values (p_user, w.weekend, p_now) on conflict do nothing;
  if found then perform feature_count('weekend_cup', 'started'); end if;
  select stage_won + 1 into v_stage from weekend_cup_runs where user_id = p_user and weekend = w.weekend;
  if v_stage > 3 then
    raise exception 'cup_completed: Bu hafta sonunun kupasını tamamladın.';
  end if;

  v_match := _ready_match(p_user, 4, array(select card_id from weekend_cup_cards(w.weekend, v_stage)));
  insert into weekend_cup_matches (match_id, user_id, weekend, stage) values (v_match, p_user, w.weekend, v_stage);
  perform feature_count('weekend_cup', 'stage' || v_stage || '_played');
  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'training');
end;
$$;

create or replace function _weekend_cup_on_finished() returns trigger
language plpgsql as $$
declare
  c weekend_cup_matches%rowtype;
begin
  select * into c from weekend_cup_matches where match_id = new.id;
  if not found then return null; end if;
  begin
    if new.winner_id is distinct from c.user_id then return null; end if;
    update weekend_cup_runs set stage_won = c.stage,
      completed_at = case when c.stage = 3 then now() else completed_at end
    where user_id = c.user_id and weekend = c.weekend and stage_won = c.stage - 1;
    if not found then return null; end if;
    perform feature_count('weekend_cup', 'stage' || c.stage || '_won');
    if c.stage = 3 and (select count(*) from weekend_cup_runs where user_id = c.user_id and completed_at is not null) = 1 then
      perform feature_count('weekend_cup', 'badge_earned');
    end if;
  exception when others then
    -- Maç sonucu bozulmaz; hata panelde görünür
    insert into economy_errors (context, user_id, source_id, error) values ('weekend_cup', c.user_id, new.id::text, sqlerrm);
  end;
  return null;
end;
$$;
drop trigger if exists trg_weekend_cup_finished on matches;
create trigger trg_weekend_cup_finished after update of status on matches
for each row when (new.status = 'finished' and old.status is distinct from 'finished' and new.mode = 'training')
execute function _weekend_cup_on_finished();

-- Hesap silinince kupa kaydı da silinir (098 gövdesi + son satır)
create or replace function _deleted_behaviour() returns trigger
language plpgsql as $$
begin
  perform _forget_behaviour(new.id);
  delete from captain_attempts where user_id = new.id;
  delete from weekend_cup_runs where user_id = new.id;
  return null;
end;
$$;
