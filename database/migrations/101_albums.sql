-- =====================================================================
-- 101 — KOLEKSİYON ALBÜMLERİ VE PROFİL VİTRİNİ (V2, özellik 05)
-- =====================================================================
-- Üç set: kaleci, orta saha, forvet. Her sette 6 belirli oyuncu (4 bronz,
-- 2 gümüş). Efsane, elmas ve altın kart istenmez: set ulaşılabilir kalsın.
--   * Kimlik cards.id'dir. Kopya, seviye ve görünüm ilerlemeyi artırmaz.
--   * İlerleme ayrı tabloda TUTULMAZ; var olan kayıtlardan hesaplanır:
--     eldeki kartlar, oyuncu ilerlemesi (030), kart devirleri ve görevde
--     eritilen kartlar (015). Böylece bu göçten önce toplanan kartlar da
--     sayılır ve bir kez alınan oyuncu albümden düşmez.
--   * Ödül YOK. Vitrin isteğe bağlıdır, en fazla 3 farklı oyuncu gösterir;
--     yalnız oyuncunun ŞU AN sahip olduğu kartlar görünür.
--
-- Anahtar: albums_v1 (tanımsız = KAPALI; bu göç açmaz).
-- Ölçüm: feature_counters (097), oyuncu bilgisi içermez.
-- =====================================================================

create table if not exists user_showcase (
  user_id  uuid not null references users(id) on delete cascade,
  slot     smallint not null check (slot between 1 and 3),
  card_id  uuid not null references cards(id) on delete cascade,
  primary key (user_id, slot),
  unique (user_id, card_id)
);
create index if not exists user_showcase_card_idx on user_showcase (card_id);
comment on table user_showcase is '101: profil vitrini. Sahiplik okurken de denetlenir (profile_showcase).';

create or replace function album_catalog() returns table (set_no int, slug text)
language sql immutable as $$
  values
    (1, 'bronz-kaleci-emre-yilmaz'), (1, 'bronz-kaleci-rafael-costa'), (1, 'bronz-kaleci-sergio-marin'),
    (1, 'bronz-kaleci-lukas-vogel'), (1, 'gumus-kaleci-harry-wright'), (1, 'gumus-kaleci-daan-visser'),
    (2, 'bronz-orta-lucas-silva'), (2, 'bronz-orta-karl-fischer'), (2, 'bronz-orta-andrea-rossi'),
    (2, 'bronz-orta-sora-suzuki'), (2, 'gumus-orta-jack-hughes'), (2, 'gumus-orta-serkan-aslan'),
    (3, 'bronz-forvet-ibrahima-ndiaye'), (3, 'bronz-forvet-kerem-kaya'), (3, 'bronz-forvet-pablo-iglesias'),
    (3, 'bronz-forvet-matteo-greco'), (3, 'gumus-forvet-felix-braun'), (3, 'gumus-forvet-nuno-mendes')
$$;

-- Oyuncunun şimdiye kadar sahip olduğu farklı oyuncular
create or replace function album_collected(p_user_id uuid) returns table (card_id uuid)
language sql stable as $$
  select uc.card_id from user_cards uc where uc.owner_id = p_user_id
  union
  select pp.card_id from player_progress pp where pp.user_id = p_user_id
  union
  select t.card_id from card_transfers t where t.from_user_id = p_user_id
  union
  select (b ->> 'card_id')::uuid
  from sbc_completions s, jsonb_array_elements(s.burned_summary) b
  where s.user_id = p_user_id and b ->> 'card_id' is not null
$$;

-- Bir kart sınıfının şu an çıkabildiği yerler (canlı ayarlardan okunur)
create or replace function album_sources(p_user_id uuid, p_tier card_tier) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'chests', case when economy_flag('economy_v2_enabled') then coalesce((
      select jsonb_agg(s.key order by (k.v -> 'types' -> s.key ->> 'sort')::int)
      from (select economy_config('chest_rules') as v) k, jsonb_each(k.v -> 'slot_odds') s
      where exists (select 1 from jsonb_array_elements(s.value) y where coalesce((y ->> p_tier::text)::numeric, 0) > 0)
    ), '[]'::jsonb) else '[]'::jsonb end,
    'packs', coalesce((
      select jsonb_agg(p.name order by p.sort_order) from pack_types p
      where p.is_active and p.is_purchasable and coalesce((p.tier_weights ->> p_tier::text)::numeric, 0) > 0
    ), '[]'::jsonb),
    'sbc', exists (
      select 1
      from sbc_challenges c, jsonb_array_elements(c.rewards) r
      join pack_types p on p.slug = r ->> 'pack_slug'
      where c.is_active and (c.expires_at is null or c.expires_at > now())
        and coalesce((p.tier_weights ->> p_tier::text)::numeric, 0) > 0
        and (c.max_completions is null or c.max_completions >
             (select count(*) from sbc_completions x where x.user_id = p_user_id and x.challenge_id = c.id))))
$$;

create or replace function profile_showcase(p_user_id uuid) returns jsonb
language sql stable as $$
  select case when economy_flag('albums_v1') then coalesce(jsonb_agg(jsonb_build_object(
           'card_id', c.id, 'slug', c.slug, 'full_name', c.full_name,
           'position', c.position, 'tier', c.tier, 'power', c.power) order by s.slot), '[]'::jsonb)
         else '[]'::jsonb end
  from user_showcase s join cards c on c.id = s.card_id
  where s.user_id = p_user_id
    and exists (select 1 from user_cards uc where uc.owner_id = p_user_id and uc.card_id = s.card_id)
$$;

create or replace function album_state(p_user_id uuid) returns jsonb
language plpgsql stable as $$
declare
  v_sets jsonb;
begin
  if not economy_flag('albums_v1') then
    return jsonb_build_object('open', false);
  end if;
  with alinan as materialized (       -- oyuncu başına değil, bir kez okunur
    select card_id from album_collected(p_user_id)
  ), kart as (
    select a.set_no, c.*, c.id in (select card_id from alinan) as collected
    from album_catalog() a join cards c on c.slug = a.slug
  )
  select jsonb_agg(s.j order by s.set_no) into v_sets
  from (
    select set_no, jsonb_build_object(
      'position', min(position::text),
      'done', count(*) filter (where collected),
      'total', count(*),
      'cards', jsonb_agg(jsonb_build_object(
        'card_id', id, 'slug', slug, 'full_name', full_name, 'position', position,
        'tier', tier, 'power', power, 'collected', collected) order by power, slug)) as j
    from kart
    where is_active or collected      -- katalogdan kaldırılan, alınmamış kart istenmez
    group by set_no
  ) s;
  return jsonb_build_object(
    'open', true,
    'sets', coalesce(v_sets, '[]'::jsonb),
    'sources', (select jsonb_object_agg(t, album_sources(p_user_id, t)) from unnest(array['bronze', 'silver']::card_tier[]) t),
    'showcase', profile_showcase(p_user_id));
end;
$$;

-- Albüm ekranı açıldı: durum + sayaç (tamamlanan set sayısına göre)
create or replace function album_open(p_user_id uuid) returns jsonb
language plpgsql as $$
declare
  v jsonb := album_state(p_user_id);
begin
  if (v ->> 'open')::boolean then
    perform feature_count('albums', 'opened_sets_' ||
      (select count(*) from jsonb_array_elements(v -> 'sets') s where s -> 'done' = s -> 'total'));
  end if;
  return v;
end;
$$;

-- Vitrini bütünüyle değiştirir; boş liste vitrini kaldırır.
create or replace function showcase_save(p_user_id uuid, p_card_ids uuid[]) returns jsonb
language plpgsql as $$
declare
  v_ids uuid[] := coalesce(p_card_ids, '{}');
begin
  if not economy_flag('albums_v1') then
    raise exception 'album_closed: Albümler şu an kapalı.';
  end if;
  if cardinality(v_ids) > 3 then
    raise exception 'showcase_too_many: Vitrine en fazla 3 kart koyabilirsin.';
  end if;
  if (select count(distinct x) from unnest(v_ids) x) <> cardinality(v_ids) then
    raise exception 'showcase_duplicate: Aynı oyuncu vitrinde iki kez olamaz.';
  end if;
  perform pg_advisory_xact_lock(hashtext('showcase:' || p_user_id::text));
  if exists (select 1 from unnest(v_ids) x
             where not exists (select 1 from user_cards uc where uc.owner_id = p_user_id and uc.card_id = x)) then
    raise exception 'card_not_owned: Bu oyuncu koleksiyonunda yok.';
  end if;
  delete from user_showcase where user_id = p_user_id;
  insert into user_showcase (user_id, slot, card_id)
  select p_user_id, o, x from unnest(v_ids) with ordinality u(x, o);
  perform feature_count('albums', case when cardinality(v_ids) = 0 then 'showcase_cleared' else 'showcase_saved' end);
  return album_state(p_user_id);
end;
$$;

-- Hesap silme (072): vitrin de silinir
create or replace function _deleted_behaviour() returns trigger
language plpgsql as $$
begin
  perform _forget_behaviour(new.id);
  delete from captain_attempts where user_id = new.id;
  delete from weekend_cup_runs where user_id = new.id;
  delete from user_showcase where user_id = new.id;
  return null;
end;
$$;
