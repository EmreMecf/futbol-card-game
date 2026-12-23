-- =====================================================================
-- 097 — MAÇIN KIRILMA ANI (V2, özellik 02)
-- =====================================================================
-- Biten maçtan TEK bir tur seçilir ve aynı açık kartlarla, o anki enerjiyle
-- başka hamlelerin sonucu hesaplanır.
--   * Yalnız okur: puan, kayıt, kart, ödül değişmez.
--   * Rakibin yalnız o turda AÇTIĞI kart ve taktik döner; eli dönmez.
--   * Sonuçlar maçın kendi kural işlevleriyle hesaplanır (tactic_bonus,
--     compare_cards, tactic_cost_for).
--   * Kayıt eksik ya da tutarsızsa null döner; tahmin üretilmez.
-- Tur seçimi: önce başka hamleyle kazanılabilecek turlar, sonra masadaki
-- kart sayısı, sonra maçın sonuna yakınlık.
--
-- Anahtar: turning_point_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Ölçüm: feature_counters, oyuncu bilgisi içermeyen günlük sayaç.
-- =====================================================================

create table if not exists feature_counters (
  day     date not null,
  feature text not null,
  event   text not null,
  n       bigint not null default 0,
  primary key (day, feature, event)
);
comment on table feature_counters is '097: özellik kullanımının günlük toplamı; oyuncu bilgisi yok.';

create or replace function feature_count(p_feature text, p_event text) returns void
language sql as $$
  insert into feature_counters (day, feature, event, n) values (_tr_day(now()), p_feature, p_event, 1)
  on conflict (day, feature, event) do update set n = feature_counters.n + 1;
$$;

create or replace function match_turning_point(p_user uuid, p_match uuid) returns jsonb
language plpgsql stable as $$
declare
  m        matches%rowtype;
  t        record;
  v_energy int := tactic_start_energy();
  v_pot    int := 0;
  v_stake  int;
  v_next   int := 1;
  v_cmp    int;
  v_opts   jsonb;
  v_can    boolean;
  v_rank   int[];
  v_best   int[];
  v_out    jsonb;
begin
  select * into m from matches where id = p_match;
  if not found or (p_user in (m.player1_id, m.player2_id)) is not true then
    raise exception 'Bu macin oyuncusu degilsiniz.';
  end if;
  if not economy_flag('turning_point_v1') or m.status <> 'finished' or not rules_tactics_enabled(m.rules_version) then
    return null;
  end if;

  for t in
    select r.round_number as no, r.winner_id, r.is_draw, cardinality(r.cards_won) as won,
           a.user_card_id as my_card, a.is_pass as my_pass, a.tactic as my_tactic, a.tactic_bonus as my_bonus,
           a.is_lead, a.position, a.tier as my_tier, a.power + coalesce(a.chemistry, 0) as my_power,
           b.id as opp_move, b.is_pass as opp_pass, b.tactic as opp_tactic, b.tactic_bonus as opp_bonus,
           b.is_lead as opp_lead, b.tier as opp_tier, b.power + coalesce(b.chemistry, 0) as opp_power,
           c.full_name as opp_name, c.slug as opp_slug
    from match_rounds r
    left join match_moves a on a.match_id = r.match_id and a.round_number = r.round_number and a.user_id = p_user
    left join match_moves b on b.match_id = r.match_id and b.round_number = r.round_number and b.user_id <> p_user
    left join cards c on c.id = b.card_id
    where r.match_id = p_match order by r.round_number
  loop
    -- Zincir kopuksa o anki enerji ve masadaki kart bilinemez
    if t.no <> v_next or t.my_tactic is null or t.opp_move is null
       or tactic_cost_for(m.rules_version, t.my_tactic) > v_energy then
      return null;
    end if;
    v_next := v_next + 1;
    v_stake := v_pot + (not t.my_pass)::int + (not t.opp_pass)::int;
    if not t.is_draw and t.won <> v_stake then return null; end if;
    v_pot := case when t.is_draw then v_stake else 0 end;

    if not t.my_pass and not t.opp_pass then
      if t.my_power is null or t.opp_power is null or t.my_tier is null or t.opp_tier is null then return null; end if;
      v_cmp := compare_cards(t.my_tier, t.my_power + tactic_bonus(t.my_tactic, t.opp_tactic, t.is_lead),
                             t.opp_tier, t.opp_power + tactic_bonus(t.opp_tactic, t.my_tactic, t.opp_lead));
      if v_cmp <> (case when t.is_draw then 0 when t.winner_id = p_user then 1 else -1 end) then return null; end if;

      select jsonb_agg(jsonb_build_object('card', o.user_card_id, 'tactic', o.kod, 'my_total', o.benim,
                                          'opponent_total', o.onun, 'result', o.sonuc) order by o.guc desc, o.user_card_id, o.sira),
             coalesce(bool_or(o.sonuc = 1), false)
      into v_opts, v_can
      from (
        select h.user_card_id, x.kod, x.sira, h.power + coalesce(h.chemistry, 0) as guc,
               h.power + coalesce(h.chemistry, 0) + tactic_bonus(x.kod, t.opp_tactic, t.is_lead) as benim,
               t.opp_power + tactic_bonus(t.opp_tactic, x.kod, t.opp_lead) as onun,
               compare_cards(h.tier, h.power + coalesce(h.chemistry, 0) + tactic_bonus(x.kod, t.opp_tactic, t.is_lead),
                             t.opp_tier, t.opp_power + tactic_bonus(t.opp_tactic, x.kod, t.opp_lead)) as sonuc
        from match_hands h
        cross join (values ('none', 0), ('high_press', 1), ('counter_attack', 2), ('defensive_wall', 3)) x(kod, sira)
        where h.match_id = p_match and h.user_id = p_user and h.position = t.position
          and (h.played_round is null or h.played_round >= t.no)
          and tactic_cost_for(m.rules_version, x.kod) <= v_energy
      ) o;

      -- Oynanan kart elde yoksa (kart sonradan silinmiş) karşılaştırma eksiktir
      if v_opts @> jsonb_build_array(jsonb_build_object('card', t.my_card, 'tactic', t.my_tactic)) then
        v_rank := array[(v_cmp < 1 and v_can)::int, v_stake, t.no];
        if v_best is null or v_rank > v_best then
          v_best := v_rank;
          v_out := jsonb_build_object(
            'round', t.no, 'at_stake', v_stake, 'result', v_cmp, 'am_lead', t.is_lead,
            'position', t.position, 'energy', v_energy, 'can_win', v_can,
            'mine', jsonb_build_object('card', t.my_card, 'tactic', t.my_tactic,
              'bonus', t.my_bonus, 'total', t.my_power + t.my_bonus),
            'opponent', jsonb_build_object('name', t.opp_name, 'slug', t.opp_slug, 'tier', t.opp_tier,
              'power', t.opp_power, 'tactic', t.opp_tactic, 'bonus', t.opp_bonus, 'total', t.opp_power + t.opp_bonus),
            'options', v_opts);
        end if;
      end if;
    end if;

    v_energy := least(tactic_max_energy(), v_energy - tactic_cost_for(m.rules_version, t.my_tactic) + tactic_energy_per_round());
  end loop;

  if v_out is null then return null; end if;
  return v_out || jsonb_build_object('cards', (
    select jsonb_agg(jsonb_build_object('id', h.user_card_id, 'name', c.full_name, 'slug', c.slug, 'tier', h.tier,
                                        'power', h.power + coalesce(h.chemistry, 0)) order by h.power + coalesce(h.chemistry, 0) desc, h.user_card_id)
    from match_hands h join cards c on c.id = h.card_id
    where h.match_id = p_match
      and h.user_card_id::text in (select x ->> 'card' from jsonb_array_elements(v_out -> 'options') x)));
end;
$$;
