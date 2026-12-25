-- 119 • Yalnız eski üç maçlık öğretici (tutorial_v1), 099 kilit sırası korunur.
-- 114 aynı sınıfta yakın kart yoksa daha güçlü bir kart seçebiliyor.
-- 042'deki en az üç puanlık ortalama farkı katalog izin verdiği ölçüde sağla.
-- Maç kurulmadan yalnızca botun kadrosu değişir. Normal antrenman, dereceli
-- eşleştirme, V2 Akademi, oyuncu kartları, ödüller ve bayraklar değişmez.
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
  v_excess int;
  v_swap   record;
  v_copy   uuid;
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
  -- 6 ve 7'de seviye bonusu yok. Rakibi de aynı kuralla oluştur.
  perform set_config('futbol.rules_version_override', case when v_adim < 3 then '6' else '7' end, true);
  v_deck := _bot_build_deck2(v_bot, p_deck_id, p_user_id, -6);

  -- Önce alışılmış rastgele kadroyu koru. Yalnız toplam fark yetersizse,
  -- aynı mevkide henüz seçilmemiş daha zayıf bir futbolcu al.
  select sum(case when dc.deck_id = v_deck then c.power else -c.power end) + 3 * squad_size()
    into v_excess
    from deck_cards dc join user_cards uc on uc.id = dc.user_card_id
    join cards c on c.id = uc.card_id
   where dc.deck_id in (v_deck, p_deck_id);

  while v_excess > 0 loop
    with squad as (
      select dc.user_card_id, c.id, c.position, c.power
      from deck_cards dc join user_cards uc on uc.id = dc.user_card_id
      join cards c on c.id = uc.card_id where dc.deck_id = v_deck
    )
    select s.user_card_id, c.id as card_id, s.power - c.power as reduction
      into v_swap
      from squad s join cards c on c.position = s.position and c.power < s.power
     where c.is_active and c.tier <> 'legend'
       and not exists (select 1 from squad used where used.id = c.id)
     -- Önce hedefe tek değişimle ulaşan en küçük fark, yoksa en büyük düşüş.
     order by (s.power - c.power >= v_excess) desc,
              abs(s.power - c.power - v_excess), s.user_card_id, c.id
     limit 1;
    -- Oyuncu da en düşük güçteki kartları seçmiş olabilir. Katalog sınırında dur.
    exit when not found;

    select uc.id into v_copy from user_cards uc
     where uc.owner_id = v_bot and uc.card_id = v_swap.card_id
       and uc.locked_match_id is null
       and not exists (select 1 from deck_cards dc where dc.user_card_id = uc.id)
     limit 1;
    if v_copy is null then
      insert into user_cards (owner_id, card_id) values (v_bot, v_swap.card_id) returning id into v_copy;
    end if;
    update deck_cards set user_card_id = v_copy
     where deck_id = v_deck and user_card_id = v_swap.user_card_id;
    v_excess := v_excess - v_swap.reduction;
  end loop;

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
