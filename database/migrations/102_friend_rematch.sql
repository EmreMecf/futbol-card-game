-- =====================================================================
-- 102 — DOSTLUK MAÇI RÖVANŞI (V2, özellik 06)
-- =====================================================================
-- Dostluk maçının sonuç ekranından rövanş istenir.
--   * ÇİFT ONAY: biri ister, öteki 60 saniye içinde kabul eder. İkisi aynı
--     anda isterse ikinci istek kabul sayılır; tek maç kurulur.
--   * TEK ODA: rövanş, 047 odasının içinde kurulur (yeni oda ya da kod
--     açılmaz). Odanın `match_id` alanı serinin son maçını gösterir.
--   * SERİ: bir odada en fazla üç maç.
--   * İstek yalnız maç bittikten sonraki 5 dakikada yapılır. Ret, vazgeçme
--     ya da ekrandan ayrılma o maçın rövanşını kapatır. Cevapsız kalan istek
--     süre bitince yeniden gönderilebilir.
--   * BAĞLANTI: sonuç ekranı durumu birkaç saniyede bir sorar. Son 15
--     saniyede sormayan oyuncu "burada değil" sayılır; onun isteği kabul
--     edilemez, böylece kimse boş bir maça düşmez.
--   * Maç her zamanki dostluk maçıdır: puan, altın, sandık, enerji, sezon ve
--     arkadaş daveti ödülü (091) etkilenmez. İki tarafın o anki etkin kadrosu
--     kullanılır.
--
-- Anahtar: friend_rematch_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Ölçüm: feature_counters (097), oyuncu bilgisi içermez.
-- Kullanıcı verisi: yalnız yeni tablo. Tekrar çalıştırılabilir.
-- =====================================================================

create table if not exists friend_rematches (
  match_id       uuid primary key references matches(id) on delete cascade,  -- biten maç
  room_id        uuid not null references friend_rooms(id) on delete cascade,
  status         text not null default 'open' check (status in ('open', 'pending', 'accepted', 'closed')),
  by_host        boolean,              -- son işi yapan (isteyen ya da kapatan) oda sahibi mi
  expires_at     timestamptz,          -- bekleyen isteğin bitişi
  host_seen_at   timestamptz,          -- sonuç ekranında son görülme
  guest_seen_at  timestamptz,
  next_match_id  uuid unique references matches(id) on delete set null,
  created_at     timestamptz not null default now()
);
create index if not exists idx_friend_rematches_room on friend_rematches (room_id);
comment on table friend_rematches is '102: dostluk maçı rövanşı. Süresi dolan istek expires_at ile anlaşılır, satır değişmez.';

-- Durumu döndürür ve soran oyuncuyu "burada" diye işaretler.
-- status: open | pending | expired | closed | timeout | series_over | started
create or replace function friend_rematch_state(p_user uuid, p_match uuid) returns jsonb
language plpgsql as $$
declare
  m        matches%rowtype;
  r        friend_rooms%rowtype;
  x        friend_rematches%rowtype;
  v_host   boolean;
  v_other  uuid;
  v_game   int;
  v_status text;
  v_seri   jsonb;
begin
  select * into m from matches where id = p_match and p_user in (player1_id, player2_id);
  if not found then raise exception 'match_not_found: Maç bulunamadı.'; end if;
  select * into x from friend_rematches where match_id = p_match;
  if x.status = 'accepted' then
    if exists (select 1 from matches where id = x.next_match_id and status = 'active') then
      return jsonb_build_object('open', true, 'status', 'started', 'match_id', x.next_match_id);
    end if;
    return '{"open": false}';
  end if;
  if not economy_flag('friend_rematch_v1') or m.mode <> 'friendly' or m.status <> 'finished' then
    return '{"open": false}';
  end if;
  select * into r from friend_rooms where match_id = p_match and p_user in (host_id, guest_id);
  if not found or r.guest_id is null then return '{"open": false}'; end if;
  v_host := r.host_id = p_user;
  v_other := case when v_host then r.guest_id else r.host_id end;
  if users_blocked(p_user, v_other) or exists (select 1 from users where id = v_other and is_banned) then
    return '{"open": false}';
  end if;

  select 1 + count(*) into v_game from friend_rematches where room_id = r.id and status = 'accepted';
  select jsonb_build_object('wins', count(*) filter (where s.winner_id = p_user),
                            'losses', count(*) filter (where s.winner_id = v_other),
                            'draws', count(*) filter (where s.is_draw)) into v_seri
  from matches s
  where s.id = p_match or s.id in (select match_id from friend_rematches where room_id = r.id and status = 'accepted');

  if v_game >= 3 then
    v_status := 'series_over';
  elsif x.status = 'closed' then
    v_status := 'closed';
  elsif m.finished_at <= now() - interval '5 minutes' and not (coalesce(x.status, '') = 'pending' and x.expires_at > now()) then
    v_status := 'timeout';
  else
    insert into friend_rematches (match_id, room_id) values (p_match, r.id) on conflict do nothing;
    if found then perform feature_count('friend_rematch', 'offered'); end if;
    update friend_rematches set host_seen_at = case when v_host then now() else host_seen_at end,
                                guest_seen_at = case when v_host then guest_seen_at else now() end
    where match_id = p_match returning * into x;
    -- Satır kilidini beklerken öteki oyuncu kabul etmiş olabilir
    if x.status = 'accepted' then
      return jsonb_build_object('open', true, 'status', 'started', 'match_id', x.next_match_id);
    end if;
    v_status := case when x.status = 'pending' and x.expires_at <= now() then 'expired' else x.status end;
  end if;

  return jsonb_build_object(
    'open', true, 'status', v_status, 'game', v_game, 'max_games', 3, 'series', v_seri,
    'opponent', (select username from users where id = v_other),
    'mine', x.by_host is not distinct from v_host,
    'opponent_here', coalesce(case when v_host then x.guest_seen_at else x.host_seen_at end > now() - interval '15 seconds', false),
    'seconds_left', case when v_status = 'pending' then ceil(extract(epoch from x.expires_at - now()))::int end);
end;
$$;

-- RÖVANŞ İSTE / KABUL ET. Karşı tarafın bekleyen isteği varsa kabul sayılır.
create or replace function friend_rematch_request(p_user uuid, p_match uuid) returns jsonb
language plpgsql as $$
declare
  s        jsonb;
  r        friend_rooms%rowtype;
  v_host   boolean;
  v_other  uuid;
  v_deck   uuid;
  v_deck2  uuid;
  v_err    text;
  v_next   uuid;
begin
  -- Eşleştirme, oda ve kupa ile aynı kilit: bir oyuncunun iki maçı olamaz
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  s := friend_rematch_state(p_user, p_match);
  if s ->> 'status' = 'started' or (s ->> 'status' = 'pending' and (s ->> 'mine')::boolean) then
    return s;                                            -- tekrar basıldı
  end if;
  if coalesce(s ->> 'status', '') not in ('open', 'pending', 'expired') then
    raise exception 'rematch_closed: Bu maç için artık rövanş yapılamaz.';
  end if;
  if get_active_match_id(p_user) is not null then
    raise exception 'rematch_busy: Devam eden maçın var.';
  end if;
  select id into v_deck from decks where owner_id = p_user and is_active;
  v_err := case when v_deck is null then 'Etkin kadron yok.' else validate_deck(p_user, v_deck) end;
  if v_err is not null then raise exception 'rematch_deck: Rövanş için önce kadronu tamamla.'; end if;

  select * into r from friend_rooms where match_id = p_match for update;
  v_host := r.host_id = p_user;
  if s ->> 'status' <> 'pending' then
    update friend_rematches set status = 'pending', by_host = v_host, expires_at = now() + interval '60 seconds'
    where match_id = p_match;
    perform feature_count('friend_rematch', 'requested');
    return friend_rematch_state(p_user, p_match);
  end if;

  -- KABUL
  v_other := case when v_host then r.guest_id else r.host_id end;
  if not (s ->> 'opponent_here')::boolean then
    raise exception 'rematch_opponent_away: Rakibinin bağlantısı koptu. Geri dönünce yeniden dene.';
  end if;
  if get_active_match_id(v_other) is not null then
    raise exception 'rematch_opponent_busy: Rakibin başka bir maçta.';
  end if;
  select id into v_deck2 from decks where owner_id = v_other and is_active;
  if v_deck2 is null or validate_deck(v_other, v_deck2) is not null then
    raise exception 'rematch_opponent_deck: Rakibinin kadrosu eksik.';
  end if;
  delete from matchmaking_queue where user_id in (p_user, v_other);
  v_next := _create_match(r.host_id, case when v_host then v_deck else v_deck2 end, '{}',
                          r.guest_id, case when v_host then v_deck2 else v_deck end, '{}');
  update matches set mode = 'friendly' where id = v_next;
  update friend_rooms set match_id = v_next where id = r.id;
  update friend_rematches set status = 'accepted', next_match_id = v_next where match_id = p_match;
  perform feature_count('friend_rematch', 'game' || ((s ->> 'game')::int + 1) || '_started');
  return friend_rematch_state(p_user, p_match);
end;
$$;

-- REDDET / VAZGEÇ / ekrandan ayrıl: o maçın rövanşını kapatır.
create or replace function friend_rematch_close(p_user uuid, p_match uuid) returns jsonb
language plpgsql as $$
declare
  s jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  s := friend_rematch_state(p_user, p_match);
  if coalesce(s ->> 'status', '') not in ('open', 'pending', 'expired') then return s; end if;
  update friend_rematches x set status = 'closed', by_host = (r.host_id = p_user)
  from friend_rooms r where r.id = x.room_id and x.match_id = p_match;
  perform feature_count('friend_rematch', case
    when s ->> 'status' <> 'pending' then 'left'
    when (s ->> 'mine')::boolean then 'cancelled' else 'declined' end);
  return friend_rematch_state(p_user, p_match);
end;
$$;
