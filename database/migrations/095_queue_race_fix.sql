-- =====================================================================
-- 095 — KUYRUK YARIŞI DÜZELTMESİ
-- =====================================================================
-- Eşleşme ile aynı anda gelen istekler yanlış sonuç veriyordu:
--   * cancel_matchmaking: maç kurulmuşken "cancelled" dönüyordu; oyuncu
--     çıktığını sanıyor, maç sürüyordu.
--   * start_training_match / start_tutorial_match: kilidi beklerken kurulan
--     maçı görmüyor, oyuncuya İKİNCİ bir maç açıyordu.
-- Üçü de artık eşleştirme kilidini alır ve süren maçı kilitten sonra sorar.
-- Süren maç varsa oyuncu o maça gider. Tablo ve veri değişmez.
-- =====================================================================

create or replace function cancel_matchmaking(p_user_id uuid) returns json
language plpgsql as $$
declare
  v_active uuid;
begin
  perform pg_advisory_xact_lock(hashtext('futbol_card_matchmaking'));
  -- Bu arada eşleşme olduysa iptal edilemez, maça yönlendir
  v_active := get_active_match_id(p_user_id);
  if v_active is not null then
    return json_build_object('status', 'matched', 'match_id', v_active);
  end if;
  delete from matchmaking_queue where user_id = p_user_id;
  if not found then
    return json_build_object('status', 'not_in_queue');
  end if;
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
