-- =====================================================================
-- 112: KART TAKASI — GEÇMİŞ KORUNUR, İŞLEM TEK SEFERLİK
-- =====================================================================
-- 1) MAÇ GEÇMİŞİ. match_hands, maç başlarken yazılan değişmez kart
--    kaydıdır (kopya kimliği, kart, mevki, sınıf, güç). Envantere bağlı
--    olduğu için kart eritilince satırı siliniyordu (CASCADE); hamledeki
--    kimlik ise 111 ile boşalıyordu. Artık:
--      match_hands  -> user_cards bağı YOK (tarihsel kayıt)
--      match_moves  -> match_hands (hamle, o maçın elindeki bir kart olmalı)
--    Güncel sahiplik yalnız user_cards'tadır. Eski kayıtlar uydurulmaz.
--    Hamle bağı NOT VALID: eski satırlar taranmaz, yeni satırlar denetlenir.
-- 2) KİLİT SIRASI: oyuncu -> görev -> kartlar (kimlik sırasıyla). Bütün
--    denetimler kilit altında yapılır. Görev satırı paylaşımlı kilitlenir;
--    eskiden bütün oyuncular aynı görevde birbirini bekliyordu.
-- 3) TEK SEFERLİK İŞLEM: sbc_submit_once / open_pack_once, istek anahtarını
--    ve cevabı harcama ile AYNI işlemde yazar. API cevaptan önce düşse de
--    aynı anahtarla tekrar ilk sonucu döner.
-- 4) KADRO KAYDI tek işlemde ve oyuncu kilidiyle: takas ile yarışınca
--    yarım kadro kalmaz.
-- Ödüllere, şartlara ve fiyatlara dokunulmaz.
-- =====================================================================

alter table match_hands drop constraint if exists match_hands_user_card_id_fkey;
alter table match_moves drop constraint if exists match_moves_user_card_id_fkey;
alter table match_moves drop constraint if exists match_moves_hand_fkey;
alter table match_moves add constraint match_moves_hand_fkey
  foreign key (match_id, user_card_id) references match_hands (match_id, user_card_id) not valid;
comment on column match_hands.user_card_id is
  '112: maç anındaki kopya kimliği (tarihsel). Kart sonradan eritilmiş olabilir; sahiplik user_cards''tadır.';

-- 015 gövdesi; "112" satırları değişti
create or replace function submit_sbc(p_user_id uuid, p_challenge_id uuid, p_card_ids uuid[])
returns json
language plpgsql as $$
declare
  v_gorev       sbc_challenges%rowtype;
  v_dogrulama   json;
  v_tamamlanan  int;
  v_ozet        jsonb;
  v_oduller     json;
  v_silinen     int;                                                     -- 112
begin
  -- 112: aynı oyuncunun iki cihazı burada sıraya girer
  perform 1 from users where id = p_user_id for update;
  if not found then
    raise exception 'Kullanici bulunamadi.';
  end if;

  select * into v_gorev from sbc_challenges where id = p_challenge_id for share;  -- 112
  if not found then
    raise exception 'Gorev bulunamadi.';
  end if;
  if not v_gorev.is_active then
    raise exception 'Bu gorev artik aktif degil.';
  end if;
  if v_gorev.expires_at is not null and v_gorev.expires_at < now() then
    raise exception 'Bu gorevin suresi dolmus.';
  end if;

  if v_gorev.max_completions is not null then
    select count(*) into v_tamamlanan
    from sbc_completions
    where user_id = p_user_id and challenge_id = p_challenge_id;
    if v_tamamlanan >= v_gorev.max_completions then
      raise exception 'Bu gorevi zaten tamamladiniz.';
    end if;
  end if;

  -- 112: kadro kaydı ve maç başlatma aynı satırları kilitler; sahiplik,
  -- kadro ve maç kilidi bu noktadan sonra değişemez
  perform 1 from user_cards where id = any (p_card_ids) order by id for update;

  -- Istemci de ayni kurallari uyguluyor ama BURASI yetkili.
  v_dogrulama := evaluate_sbc_squad(p_user_id, p_challenge_id, p_card_ids);
  if (v_dogrulama ->> 'blocking_error') is not null then
    raise exception '%', (v_dogrulama ->> 'blocking_error');
  end if;
  if (v_dogrulama ->> 'is_valid')::boolean is not true then
    raise exception 'Kadro gorev sartlarini karsilamiyor.';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'card_id',   c.id,
           'full_name', c.full_name,
           'position',  c.position,
           'tier',      c.tier,
           'power',     c.power
         )), '[]'::jsonb)
  into v_ozet
  from unnest(p_card_ids) x(card_id)
  join user_cards uc on uc.id = x.card_id
  join cards c       on c.id  = uc.card_id;

  delete from user_cards where id = any (p_card_ids) and owner_id = p_user_id;
  get diagnostics v_silinen = row_count;                                 -- 112
  if v_silinen <> squad_size() then
    raise exception 'Secilen kartlardan bazilari size ait degil.';
  end if;

  v_oduller := _grant_sbc_reward(p_user_id, v_gorev.rewards);

  insert into sbc_completions
    (user_id, challenge_id, burned_card_ids, burned_summary, granted_rewards)
  values
    (p_user_id, p_challenge_id, p_card_ids, v_ozet, v_oduller::jsonb);

  return json_build_object(
    'status',        'ok',
    'challenge_slug', v_gorev.slug,
    'challenge_name', v_gorev.name,
    'burned_count',  v_silinen,
    'burned_cards',  v_ozet,
    'rewards',       v_oduller,
    'coins',         (select coins from users where id = p_user_id)
  );
end;
$$;

-- ---------------------------------------------------------------------
-- TEK SEFERLİK İŞLEM (028'in idempotency_keys tablosu)
-- ---------------------------------------------------------------------
-- Oyuncuyu kilitler. Anahtar daha önce tamamlandıysa saklanan cevabı,
-- yoksa null döner. Aynı anahtarın ikinci isteği kilitte bekler.
-- Saklanan cevaptaki bakiye ([p_balance] alanı) güncel altınla değiştirilir:
-- geç gelen bir tekrar oyuncuya eski bakiyeyi göstermez.
create or replace function _operation_replay(p_user uuid, p_key text, p_endpoint text, p_hash text, p_balance text) returns json
language plpgsql as $$
declare
  k idempotency_keys%rowtype;
  v_altin int;
begin
  select coins into v_altin from users where id = p_user for update;
  select * into k from idempotency_keys where user_id = p_user and key = p_key;
  if not found then
    return null;
  end if;
  if k.endpoint <> p_endpoint or k.request_hash <> p_hash or k.status <> 'done' then
    raise exception 'idempotency_mismatch: Bu istek kimligi baska bir istekte kullanildi.';
  end if;
  return jsonb_set(k.response::jsonb, array[p_balance], to_jsonb(v_altin))::json;
end;
$$;

create or replace function _operation_store(p_user uuid, p_key text, p_endpoint text, p_hash text, p_result json) returns json
language sql as $$
  insert into idempotency_keys (user_id, key, endpoint, request_hash, status, status_code, response)
  values (p_user, p_key, p_endpoint, p_hash, 'done', 200, p_result::text);
  select p_result;
$$;

create or replace function sbc_submit_once(p_user uuid, p_challenge uuid, p_cards uuid[], p_key text) returns json
language plpgsql as $$
declare
  v_hash text := md5(p_cards::text);
  v_uc   text := 'sbc:' || p_challenge;
  r      json := _operation_replay(p_user, p_key, v_uc, v_hash, 'coins');
begin
  if r is not null then return r; end if;
  return _operation_store(p_user, p_key, v_uc, v_hash, submit_sbc(p_user, p_challenge, p_cards));
end;
$$;

create or replace function open_pack_once(p_user uuid, p_slug text, p_key text) returns json
language plpgsql as $$
declare
  v_uc text := 'pack:' || p_slug;
  r    json := _operation_replay(p_user, p_key, v_uc, '', 'coins_left');
begin
  if r is not null then return r; end if;
  return _operation_store(p_user, p_key, v_uc, '', open_pack(p_user, p_slug));
end;
$$;

-- ---------------------------------------------------------------------
-- KADRO KAYDI
-- ---------------------------------------------------------------------
create or replace function deck_save_cards(p_user uuid, p_deck uuid, p_cards uuid[], p_activate boolean) returns void
language plpgsql as $$
begin
  perform 1 from users where id = p_user for update;
  if not exists (select 1 from decks where id = p_deck and owner_id = p_user) then
    raise exception 'Deste bulunamadi.';
  end if;
  perform 1 from user_cards where id = any (p_cards) order by id for key share;
  if (select count(*) from user_cards where id = any (p_cards)) <> cardinality(p_cards) then
    raise exception 'Gonderilen kartlardan bazilari bulunamadi.';
  end if;
  if exists (select 1 from user_cards where id = any (p_cards)
             and (owner_id <> p_user or locked_match_id is not null)) then
    raise exception 'Kartlardan bazilari size ait degil veya devam eden bir macta kilitli.';
  end if;
  delete from deck_cards where deck_id = p_deck;
  insert into deck_cards (deck_id, user_card_id, slot_index)
  select p_deck, x.id, (x.ord - 1)::int from unnest(p_cards) with ordinality x(id, ord);
  if p_activate then
    update decks set is_active = (id = p_deck) where owner_id = p_user;
  end if;
end;
$$;
