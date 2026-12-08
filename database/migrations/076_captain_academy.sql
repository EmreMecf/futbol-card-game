-- 076: FTUE progress independent from actual match reward eligibility.
create table if not exists user_academy (
  user_id uuid primary key references users(id) on delete cascade,
  step int not null default 0 check (step between -1 and 17),
  updated_at timestamptz not null default now()
);
create or replace function _academy_enroll_user() returns trigger
language plpgsql as $$
begin
  if not new.is_bot then
    insert into user_academy(user_id) values (new.id) on conflict do nothing;
  end if;
  return new;
end;
$$;
drop trigger if exists trg_academy_enroll on users;
create trigger trg_academy_enroll after insert on users
for each row execute function _academy_enroll_user();

-- Existing accounts deliberately not backfilled. Completion is terminal;
-- repeated/late requests cannot regress progress or grant a reward.
create or replace function academy_save(p_user uuid, p_step int) returns int
language plpgsql as $$
declare v_step int;
begin
  if p_step is null or p_step < -1 or p_step > 17 then
    raise exception 'academy_invalid_step';
  end if;
  update user_academy
  set step = case when step = -1 or p_step = -1 then -1 else greatest(step,p_step) end,
      updated_at = now()
  where user_id = p_user returning step into v_step;
  return v_step;
end;
$$;

-- Only the isolated staging database is eligible for enabling the existing
-- tutorial flag; do not silently change the ranked rules version.
do $$
begin
  if current_database() = 'futbol_card_staging'
    and exists (select 1 from app_environment where stage = 'staging')
    and rules_simultaneous(current_rules_version())
    and not economy_flag('tutorial_v1') then
    insert into economy_config_versions(kind, version, payload, note)
      select 'feature_flags', version + 1, payload || '{"tutorial_v1":true}'::jsonb,
             '076: isolated staging academy tutorial'
      from economy_config_versions where kind = 'feature_flags'
      order by version desc limit 1;
  end if;
end $$;
