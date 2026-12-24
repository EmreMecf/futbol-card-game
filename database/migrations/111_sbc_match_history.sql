-- Historical instance IDs are stable. Only the optional inventory link expires.
-- Production runner wraps this migration in one transaction.
set local lock_timeout = '5s';
alter table match_hands add column if not exists inventory_id uuid;
update match_hands h set inventory_id = h.user_card_id
 where h.inventory_id is null and exists (select 1 from user_cards c where c.id = h.user_card_id);
create index if not exists idx_hands_inventory on match_hands (inventory_id) where inventory_id is not null;

create or replace function _hand_inventory_link() returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.inventory_id := new.user_card_id;
  elsif new.user_card_id is distinct from old.user_card_id then
    raise exception 'Mac karti degistirilemez.';
  elsif new.inventory_id is null and old.inventory_id is not null
        and exists (select 1 from matches where id = old.match_id and status = 'active') then
    raise exception 'Devam eden bir macta kullanilan kartlar eritilemez.';
  end if;
  return new;
end $$;
drop trigger if exists trg_hand_inventory_link on match_hands;
create trigger trg_hand_inventory_link before insert or update of inventory_id, user_card_id on match_hands
  for each row execute function _hand_inventory_link();

do $$
begin
  if not exists (select 1 from pg_constraint where conrelid='match_hands'::regclass and conname='fk_hand_inventory') then
    alter table match_hands add constraint fk_hand_inventory foreign key (inventory_id) references user_cards(id) on delete set null,
      add constraint chk_hand_inventory check (inventory_id is null or inventory_id = user_card_id);
  end if;
  if not exists (select 1 from pg_constraint where conrelid='match_moves'::regclass and conname='fk_move_hand') then
    -- A real pass has no card. All other moves reference their original hand, even after an SBC.
    alter table match_moves add constraint fk_move_hand foreign key (match_id, user_card_id)
      references match_hands(match_id, user_card_id);
  end if;
end $$;
alter table match_moves drop constraint if exists match_moves_user_card_id_fkey;
alter table match_hands drop constraint if exists match_hands_user_card_id_fkey;

create or replace function submit_sbc(
  p_user_id      uuid,
  p_challenge_id uuid,
  p_card_ids     uuid[]
)
returns json
language plpgsql
as $$
declare
  v_gorev       sbc_challenges%rowtype;
  v_dogrulama   json;
  v_tamamlanan  int;
  v_ozet        jsonb;
  v_oduller     json;
  v_burned      int;
begin
  -- ---- GOREVI KILITLE ----
  -- Ayni oyuncu iki sekmeden ayni anda gonderirse ikisi de gecmesin.
  select * into v_gorev from sbc_challenges
  where id = p_challenge_id for update;

  if not found then
    raise exception 'Gorev bulunamadi.';
  end if;

  if not v_gorev.is_active then
    raise exception 'Bu gorev artik aktif degil.';
  end if;

  if v_gorev.expires_at is not null and v_gorev.expires_at < now() then
    raise exception 'Bu gorevin suresi dolmus.';
  end if;

  -- ---- TEKRAR SINIRI ----
  if v_gorev.max_completions is not null then
    select count(*) into v_tamamlanan
    from sbc_completions
    where user_id = p_user_id and challenge_id = p_challenge_id;

    if v_tamamlanan >= v_gorev.max_completions then
      raise exception 'Bu gorevi zaten tamamladiniz.';
    end if;
  end if;

  -- Serialise competing challenges and concurrent changes to selected cards.
  perform 1 from users where id = p_user_id for update;
  perform 1 from user_cards where owner_id = p_user_id and id = any(p_card_ids)
    order by id for update;
  -- ---- SARTLARI DOGRULA ----
  -- Istemci de ayni kurallari uyguluyor ama BURASI yetkili.
  v_dogrulama := evaluate_sbc_squad(p_user_id, p_challenge_id, p_card_ids);

  if (v_dogrulama ->> 'blocking_error') is not null then
    raise exception '%', (v_dogrulama ->> 'blocking_error');
  end if;

  if not (v_dogrulama ->> 'is_valid')::boolean then
    raise exception 'Kadro gorev sartlarini karsilamiyor.';
  end if;

  -- ---- ERITILECEK KARTLARIN DOKUMUNU AL ----
  -- Kartlar birazdan silinecek; gecmiste okunabilir kalsin diye
  -- ozetini simdi cikariyoruz.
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

  -- ---- KARTLARI ERIT (KALICI SILME) ----
  delete from user_cards uc where uc.id = any (p_card_ids)
    and uc.owner_id = p_user_id and uc.locked_match_id is null
    and not exists (select 1 from deck_cards d where d.user_card_id = uc.id);
  get diagnostics v_burned = row_count;
  if v_burned <> squad_size() then
    raise exception 'Secilen kartlardan bazilari size ait degil.';
  end if;

  -- ---- ODULU VER ----
  v_oduller := _grant_sbc_reward(p_user_id, v_gorev.rewards);

  -- ---- GECMISE YAZ ----
  insert into sbc_completions
    (user_id, challenge_id, burned_card_ids, burned_summary, granted_rewards)
  values
    (p_user_id, p_challenge_id, p_card_ids, v_ozet, v_oduller::jsonb);

  return json_build_object(
    'status',        'ok',
    'challenge_slug', v_gorev.slug,
    'challenge_name', v_gorev.name,
    'burned_count',  array_length(p_card_ids, 1),
    'burned_cards',  v_ozet,
    'rewards',       v_oduller,
    'coins',         (select coins from users where id = p_user_id)
  );
end;
$$;
