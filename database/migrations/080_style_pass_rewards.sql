-- 080: style points earned from rewarded ads and Battle Pass.
-- No real-money packs, conversion, or changes to existing balances.
-- Existing season tiers remain frozen; each newly created season gets
-- 30 bonus style points on free tiers 10/20/30/40/50 (150 total).
create or replace function _season_style_bonus_tier() returns trigger
language plpgsql as $$
begin
  if new.track='free' and new.tier in (10,20,30,40,50) then
    new.reward:=new.reward||jsonb_build_object('bonus_style_points',30);
  end if;
  return new;
end;
$$;
drop trigger if exists trg_season_tier_zzzz_style_bonus on season_tiers;
create trigger trg_season_tier_zzzz_style_bonus before insert on season_tiers
for each row execute function _season_style_bonus_tier();

create or replace function _season_grant(p_user_id uuid, p_season uuid, p_tier int, p_track text,
                                         p_auto boolean)
returns jsonb
language plpgsql as $$
declare
  r       jsonb;
  v_src   text := p_season || ':' || p_tier || ':' || p_track;
  v_key   text := 'season:' || p_season || ':' || p_tier || ':' || p_track || ':' || p_user_id;
  v_sonuc jsonb;
  v_eski  season_claims%rowtype;
  v_chest uuid;
begin
  select reward into r from season_tiers where season_id = p_season and tier = p_tier and track = p_track;
  if r is null then
    raise exception 'tier_not_found: Kademe bulunamadi.';
  end if;

  insert into season_claims (user_id, season_id, tier, track, reward, auto)
  values (p_user_id, p_season, p_tier, p_track, r, p_auto)
  on conflict do nothing;
  if not found then
    select * into v_eski from season_claims
    where user_id = p_user_id and season_id = p_season and tier = p_tier and track = p_track;
    return v_eski.result || jsonb_build_object('replay', true);
  end if;

  -- Sahip olunan kozmetik bos odul olmasin: guc vermeyen telafi
  if p_track = 'premium' and r ->> 'type' = 'item'
     and exists (select 1 from item_definitions where slug = r ->> 'slug' and kind = 'cosmetic' and overflow_coins = 0)
     and _item_qty(p_user_id, r ->> 'slug') > 0 then
    r := jsonb_build_object('type', 'style_points', 'amount', 100, 'instead_of', r ->> 'slug');
    update season_claims set reward = r
    where user_id = p_user_id and season_id = p_season and tier = p_tier and track = p_track;
  end if;

  case r ->> 'type'
  when 'coins' then
    perform _ledger_add(p_user_id, 'season_reward', (r ->> 'amount')::int,
                        jsonb_build_object('tier', p_tier, 'track', p_track),
                        'season_tier', v_src, v_key);
    v_sonuc := jsonb_build_object('coins', (r ->> 'amount')::int);
  when 'chest' then
    v_chest := _grant_chest(p_user_id, r ->> 'chest_type', 'season_tier', replace(v_src, ':', '_'));
    perform _ledger_add(p_user_id, 'season_reward', 0,
                        jsonb_build_object('tier', p_tier, 'track', p_track, 'chest_id', v_chest),
                        'season_tier', v_src, v_key);
    v_sonuc := jsonb_build_object('chest_id', v_chest, 'chest_type', r ->> 'chest_type');
  when 'item' then
    v_sonuc := grant_item(p_user_id, r ->> 'slug', (r ->> 'qty')::int, 'season_tier', v_src, v_key);
  when 'paid_gems' then
    perform _paid_gem_add(p_user_id, (r ->> 'amount')::int, 'season_reward', v_src, v_key);
    v_sonuc := jsonb_build_object('paid_gems', (r ->> 'amount')::int);
  when 'style_points' then
    perform _style_add(p_user_id, (r ->> 'amount')::int, 'season_reward', v_src, v_key);
    v_sonuc := jsonb_build_object('style_points', (r ->> 'amount')::int);
  else
    raise exception 'tier_not_found: Bilinmeyen odul turu.';
  end case;

  -- 080: additional free-track style reward; the base reward remains intact.
  if p_track='free' and r ? 'bonus_style_points' then
    if (r->>'bonus_style_points')::int not between 1 and 1000 then
      raise exception 'invalid_reward: Gecersiz stil puani.';
    end if;
    perform _style_add(p_user_id,(r->>'bonus_style_points')::int,'season_reward',v_src,v_key||':style_bonus');
    v_sonuc := v_sonuc || jsonb_build_object('bonus_style_points',(r->>'bonus_style_points')::int);
  end if;
  v_sonuc := jsonb_build_object('tier', p_tier, 'track', p_track, 'reward', r) || v_sonuc;
  update season_claims set result = v_sonuc
  where user_id = p_user_id and season_id = p_season and tier = p_tier and track = p_track;
  return v_sonuc;
end;
$$;

-- Additional spending options; preserve existing gem prices and ownership.
update cosmetic_offers set price_style=case when item_slug in
  ('avatar_06','avatar_07','avatar_08','avatar_09','avatar_10') then 200 else 400 end
where item_slug in ('avatar_06','avatar_07','avatar_08','avatar_09','avatar_10',
                    'avatar_11','avatar_12','avatar_13','avatar_14','avatar_15')
  and price_style is null;
comment on column users.style_points is
  '080: reklam ve sezon yolu ile kazanilan hesaba bagli puan; yalniz kozmetik harcamasi.';
