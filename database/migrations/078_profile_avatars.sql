-- 078: cosmetic profile avatars; no changes to existing card identities, balances or seasons.
insert into item_definitions(slug,kind,category,name,description,cosmetic_slot,overflow_coins,params,sort_order)
values
  ('avatar_01', 'cosmetic', 'profile_avatar', 'Tribün Yıldızı', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"free":true,"rarity":"common"}'::jsonb, 600),
  ('avatar_02', 'cosmetic', 'profile_avatar', 'Saha Ruhu', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"free":true,"rarity":"common"}'::jsonb, 601),
  ('avatar_03', 'cosmetic', 'profile_avatar', 'Genç Yetenek', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"free":true,"rarity":"common"}'::jsonb, 602),
  ('avatar_04', 'cosmetic', 'profile_avatar', 'Kaleci Ruhu', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"free":true,"rarity":"common"}'::jsonb, 603),
  ('avatar_05', 'cosmetic', 'profile_avatar', 'Sporcu', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"free":true,"rarity":"common"}'::jsonb, 604),
  ('avatar_06', 'cosmetic', 'profile_avatar', 'Altın Kaptan', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"rare"}'::jsonb, 605),
  ('avatar_07', 'cosmetic', 'profile_avatar', 'Sokak Yıldızı', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"rare"}'::jsonb, 606),
  ('avatar_08', 'cosmetic', 'profile_avatar', 'Neon Forvet', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"rare"}'::jsonb, 607),
  ('avatar_09', 'cosmetic', 'profile_avatar', 'Şampiyon Kaleci', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"rare"}'::jsonb, 608),
  ('avatar_10', 'cosmetic', 'profile_avatar', 'Tribün Kahramanı', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"rare"}'::jsonb, 609),
  ('avatar_11', 'cosmetic', 'profile_avatar', 'Taktik Ustası', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"epic"}'::jsonb, 610),
  ('avatar_12', 'cosmetic', 'profile_avatar', 'Kraliyet Şampiyonu', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"epic"}'::jsonb, 611),
  ('avatar_13', 'cosmetic', 'profile_avatar', 'Gizemli Forvet', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"epic"}'::jsonb, 612),
  ('avatar_14', 'cosmetic', 'profile_avatar', 'Alev Hızı', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"epic"}'::jsonb, 613),
  ('avatar_15', 'cosmetic', 'profile_avatar', 'Kıdemli Efsane', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"shop":true,"rarity":"epic"}'::jsonb, 614),
  ('avatar_16', 'cosmetic', 'profile_avatar', 'Neon Süperstar', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"pass":true,"rarity":"legendary"}'::jsonb, 615),
  ('avatar_17', 'cosmetic', 'profile_avatar', 'Buz Şampiyonu', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"pass":true,"rarity":"legendary"}'::jsonb, 616),
  ('avatar_18', 'cosmetic', 'profile_avatar', 'Sokak Kaptanı', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"pass":true,"rarity":"legendary"}'::jsonb, 617),
  ('avatar_19', 'cosmetic', 'profile_avatar', 'Altın Zafer', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"pass":true,"rarity":"legendary"}'::jsonb, 618),
  ('avatar_20', 'cosmetic', 'profile_avatar', 'Geleceğin Forveti', 'Profil avatarı; maç gücü vermez.', 'avatar', 0, '{"pass":true,"rarity":"legendary"}'::jsonb, 619)
on conflict (slug) do nothing;

insert into app_assets(slug,cosmetic_slot,category)
select slug,cosmetic_slot,category from item_definitions where category='profile_avatar'
on conflict (slug) do nothing;

insert into cosmetic_offers(id,item_slug,price_gems,sort_order)
select 'offer_'||slug,slug,case when sort_order<610 then 100 else 250 end,sort_order
from item_definitions where category='profile_avatar' and params->>'shop'='true'
on conflict (id) do nothing;

-- Free avatars are available to every account; materialize ownership on selection.
-- Premium avatars must be genuinely owned. Other cosmetic rules remain unchanged.
create or replace function equip_cosmetic(p_user_id uuid,p_slug text)
returns jsonb language plpgsql as $$
declare d item_definitions%rowtype;
begin
  select * into d from item_definitions where slug=p_slug and is_active;
  if not found or d.kind<>'cosmetic' or d.cosmetic_slot='emote' then
    raise exception 'item_not_applicable: Bu item giyilemez.';
  end if;
  if d.cosmetic_slot='avatar' and d.params->>'free'='true' and _item_qty(p_user_id,p_slug)<1 then
    perform grant_item(p_user_id,p_slug,1,'avatar_free',p_slug,'avatar_free:'||p_user_id||':'||p_slug);
  end if;
  if _item_qty(p_user_id,p_slug)<1 then
    raise exception 'not_enough_items: Bu kozmetige sahip degilsin.';
  end if;
  insert into user_equipped(user_id,slot,item_slug) values(p_user_id,d.cosmetic_slot,p_slug)
  on conflict(user_id,slot) do update set item_slug=excluded.item_slug,equipped_at=now();
  return jsonb_build_object('slot',d.cosmetic_slot,'item_slug',p_slug);
end;
$$;

create or replace function equipped_avatars(p_ids uuid[])
returns jsonb language sql stable as $$
  select coalesce(jsonb_object_agg(e.user_id,e.item_slug),'{}'::jsonb)
  from user_equipped e join item_definitions d on d.slug=e.item_slug
  where e.slot='avatar' and e.user_id=any(p_ids[1:100])
    and d.is_active and d.cosmetic_slot='avatar'
    and _item_qty(e.user_id,e.item_slug)>0;
$$;

-- Preserve the base reward, including the existing elmas economy.
-- Only future season tiers receive the bonus, never existing seasons.
create table if not exists season_avatar_bonuses (
  season_number int not null check (season_number between 1 and 1000),
  tier int not null check (tier between 1 and 100),
  item_slug text not null references item_definitions(slug),
  primary key(season_number,tier)
);
do $$
declare v_next int;
begin
  perform pg_advisory_xact_lock(hashtext('seasons:create'));
  select coalesce(max(number),0)+1 into v_next from seasons;
  if v_next<=1000 then
    insert into season_avatar_bonuses(season_number,tier,item_slug)
    values (v_next,5,'avatar_16'),(v_next,15,'avatar_17'),(v_next,25,'avatar_18'),
           (v_next,35,'avatar_19'),(v_next,45,'avatar_20')
    on conflict(season_number,tier) do nothing;
  end if;
end;
$$;

create index if not exists idx_season_avatar_bonuses_item on season_avatar_bonuses(item_slug);

create or replace function _season_avatar_bonus_tier() returns trigger
language plpgsql as $$
declare d item_definitions%rowtype;
begin
  if new.track <> 'premium' then return new; end if;
  select i.* into d from season_avatar_bonuses b
  join seasons s on s.number=b.season_number and s.id=new.season_id
  join item_definitions i on i.slug=b.item_slug and i.is_active
  where b.tier=new.tier and i.cosmetic_slot='avatar' and i.params->>'pass'='true';
  if found then
    new.reward := new.reward || jsonb_build_object('bonus_avatar',d.slug,'bonus_avatar_name',d.name);
  end if;
  return new;
end;
$$;
create trigger trg_season_tier_zzz_avatar_bonus before insert on season_tiers
for each row execute function _season_avatar_bonus_tier();

-- The claim insert succeeds only once. Record provenance for refund handling.
create table if not exists season_avatar_grants (
  user_id uuid not null references users(id) on delete cascade,
  season_id uuid not null references seasons(id) on delete cascade,
  tier int not null,
  item_slug text not null references item_definitions(slug),
  primary key(user_id,season_id,tier)
);
create index if not exists idx_season_avatar_grants_season on season_avatar_grants(season_id);
create index if not exists idx_season_avatar_grants_item on season_avatar_grants(item_slug);

create or replace function _season_avatar_bonus_claim() returns trigger
language plpgsql as $$
declare v_slug text := new.reward->>'bonus_avatar';
begin
  if new.track <> 'premium' or v_slug is null then return new; end if;
  if not exists(select 1 from item_definitions where slug=v_slug and cosmetic_slot='avatar'
    and kind='cosmetic' and overflow_coins=0 and params->>'pass'='true') then
    raise exception 'invalid_reward: invalid avatar bonus';
  end if;
  if _item_qty(new.user_id,v_slug)=0 then
    insert into season_avatar_grants(user_id,season_id,tier,item_slug)
    values(new.user_id,new.season_id,new.tier,v_slug);
    perform grant_item(new.user_id,v_slug,1,'season_tier',new.season_id::text,
      'avatar_bonus:'||new.user_id||':'||new.season_id||':'||new.tier);
  end if;
  return new;
end;
$$;
create trigger trg_season_avatar_bonus_claim after insert on season_claims
for each row execute function _season_avatar_bonus_claim();

create or replace function _season_avatar_bonus_reversal() returns trigger
language plpgsql as $$
declare r record;
begin
  if not (new.contents ? 'season_id') then return new; end if;
  if new.status in ('refunded','revoked') and old.status in ('granted','acknowledged') then
    for r in select * from season_avatar_grants where user_id=new.user_id
      and season_id=(new.contents->>'season_id')::uuid loop
      if _item_qty(new.user_id,r.item_slug)>0 then
        perform _item_take(new.user_id,r.item_slug,1);
        delete from user_equipped where user_id=new.user_id and item_slug=r.item_slug;
      end if;
    end loop;
  elsif new.status='granted' and old.status in ('refunded','revoked') then
    for r in select * from season_avatar_grants where user_id=new.user_id
      and season_id=(new.contents->>'season_id')::uuid loop
      if _item_qty(new.user_id,r.item_slug)=0 then
        perform grant_item(new.user_id,r.item_slug,1,'purchase',new.id::text,
          'avatar_reinstate:'||new.id||':'||r.tier||':'||new.reinstated_count);
      end if;
    end loop;
  end if;
  return new;
end;
$$;
create trigger trg_season_avatar_bonus_reversal after update of status on purchase_transactions
for each row execute function _season_avatar_bonus_reversal();
