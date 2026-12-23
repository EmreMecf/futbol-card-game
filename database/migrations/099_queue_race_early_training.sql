-- =====================================================================
-- 099 — KUYRUK YARIŞLARI VE ERKEN ANTRENMAN ÖNERİSİ (V2, A2)
-- =====================================================================
-- 1) DÜZELTME (anahtarsız): eşleşme ile aynı anda gelen istekler
--    * cancel_matchmaking: kilitsiz okuyup "matched" satırını silebiliyor,
--      maç sürerken "cancelled" dönüyordu.
--    * start_training_match / start_tutorial_match: kilidi beklerken kurulan
--      maçı görmüyor, oyuncuya İKİNCİ bir maç açıyordu.
--    Üçü de artık eşleştirme kilidini alır ve süren maçı kilitten sonra
--    yeniden sorar. Süren maç varsa oyuncu o maça gider; canlı rakip botla
--    değiştirilmez.
-- 2) DENEY: early_training_v1 (tanımsız = KAPALI). Açılınca oyuncuların
--    sabit yarısı aramada "Botla antrenman" düğmesini 20 yerine 8. saniyede görür.
--    Kuyruktan ancak oyuncu düğmeye basınca çıkılır.
--    Ölçüm: kuyruğa giren HER arama grubuyla sayılır (feature_counters).
-- =====================================================================

-- Oyuncunun deney grubu; kimliğe bağlıdır, hiç değişmez
create or replace function early_training_arm(p_user uuid) returns text
language sql immutable as $$
  select case when get_byte(decode(md5(p_user::text || ':early_training_v1'), 'hex'), 0) % 2 = 0 then 'early' else 'control' end
$$;

create or replace function _early_training_count(p_user uuid, p_event text) returns void
language plpgsql as $$
begin
  if economy_flag('early_training_v1') and not exists (select 1 from users where id = p_user and is_bot)
     and not exists (select 1 from metric_exclusions x where x.user_id = p_user) then
    perform feature_count('early_training', early_training_arm(p_user) || '_' || p_event);
  end if;
exception when others then
  null; -- sayaç, eşleşmeyi bozmaz
end;
$$;

create or replace function _early_training_queue() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    if new.status = 'searching' then perform _early_training_count(new.user_id, 'search'); end if;
  elsif new.status = 'matched' and old.status = 'searching' then
    perform _early_training_count(new.user_id, 'matched');
  end if;
  return null;
end;
$$;
drop trigger if exists trg_early_training_queue on matchmaking_queue;
create trigger trg_early_training_queue after insert or update of status on matchmaking_queue
for each row execute function _early_training_queue();

create or replace function cancel_matchmaking(p_user_id uuid) returns json
language plpgsql as $$
declare
  v_row    matchmaking_queue%rowtype;
  v_active uuid;
begin
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  -- Bu arada eşleşme olduysa iptal edilemez, maça yönlendir
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'matched', 'match_id', v_active);
  end if;
  select * into v_row from matchmaking_queue where user_id = p_user_id;
  if not found then
    return json_build_object('status', 'not_in_queue');
  end if;
  if v_row.status = 'searching' then perform _early_training_count(p_user_id, 'left'); end if;
  delete from matchmaking_queue where user_id = p_user_id;
  return json_build_object('status', 'cancelled');
end;
$$;

-- 041 ile aynı; kilitten sonra süren maç yeniden sorulur
create or replace function start_training_match(p_user_id uuid, p_deck_id uuid)
returns json
language plpgsql as $$
declare
  v_err    text;
  v_active uuid;
  v_bot    uuid;
  v_deck   uuid;
  v_match  uuid;
begin
  if not economy_flag('training_mode') then
    raise exception 'training_disabled: Antrenman modu kapali.';
  end if;
  if (select is_banned from users where id = p_user_id) then
    raise exception 'Hesabiniz askiya alinmis.';
  end if;
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;
  v_err := validate_deck(p_user_id, p_deck_id);
  if v_err is not null then
    raise exception '%', v_err;
  end if;

  -- kuyrukta bekliyorsa cikar (ayni anda iki mac olmasin)
  delete from matchmaking_queue where user_id = p_user_id and status = 'searching';
  if found then perform _early_training_count(p_user_id, 'training'); end if;
  delete from matchmaking_queue where user_id = p_user_id;

  v_bot   := _bot_pick(p_user_id);
  v_deck  := _bot_build_deck(v_bot, p_deck_id, p_user_id);
  v_match := _create_match(v_bot, v_deck, '{}', p_user_id, p_deck_id, '{}');
  update matches set mode = 'training' where id = v_match;

  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'training');
end;
$$;

-- 042 ile aynı; kilit ve süren maç sorgusu yer değiştirdi
create or replace function start_tutorial_match(p_user_id uuid, p_deck_id uuid)
returns json
language plpgsql as $$
declare
  v_err    text;
  v_active uuid;
  v_adim   int;
  v_bot    uuid;
  v_deck   uuid;
  v_match  uuid;
begin
  if not economy_flag('tutorial_v1') then
    raise exception 'tutorial_disabled: Ogretici kapali.';
  end if;
  if not rules_simultaneous(current_rules_version()) then
    raise exception 'tutorial_disabled: Ogretici yalniz es zamanli kurallarla acilir.';
  end if;
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'in_match', 'match_id', v_active);
  end if;
  v_adim := coalesce((select step from user_tutorial where user_id = p_user_id), 0) + 1;
  if v_adim > 3 then
    raise exception 'tutorial_done: Ogretici zaten tamamlandi.';
  end if;
  v_err := validate_deck(p_user_id, p_deck_id);
  if v_err is not null then
    raise exception '%', v_err;
  end if;

  delete from matchmaking_queue where user_id = p_user_id;

  v_bot  := _bot_pick(p_user_id);
  v_deck := _bot_build_deck2(v_bot, p_deck_id, p_user_id, -6);   -- ogretici botu zayif

  -- Ogretici surumu yalniz BU mac kurulurken (ayni islem, hemen sifirlanir)
  perform set_config('futbol.rules_version_override', case when v_adim < 3 then '6' else '7' end, true);
  v_match := _create_match(v_bot, v_deck, '{}', p_user_id, p_deck_id, '{}');
  perform set_config('futbol.rules_version_override', '', true);

  update matches set mode = 'tutorial', tutorial_step = v_adim where id = v_match;
  -- Adim 1 mevki dersi: ilk mevkiyi oyuncu secer
  if v_adim = 1 then
    update matches set lead_player_id = p_user_id, current_turn_id = p_user_id where id = v_match;
  end if;

  insert into user_tutorial (user_id) values (p_user_id) on conflict (user_id) do nothing;
  return json_build_object('status', 'matched', 'match_id', v_match, 'mode', 'tutorial', 'tutorial_step', v_adim);
end;
$$;
