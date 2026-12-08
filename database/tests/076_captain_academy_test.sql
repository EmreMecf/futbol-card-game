begin;
do $$
declare a uuid; b uuid; bot uuid;
begin
  insert into users(email,password_hash,username) values ('academy_a@test.local','x','academy_test_a') returning id into a;
  insert into users(email,password_hash,username) values ('academy_b@test.local','x','academy_test_b') returning id into b;
  insert into users(email,password_hash,username,is_bot) values ('academy_bot@test.local','x','academy_test_bot',true) returning id into bot;
  if (select step from user_academy where user_id=a) is distinct from 0 then raise exception 'BASARISIZ enrollment'; end if;
  if exists(select 1 from user_academy where user_id=bot) then raise exception 'BASARISIZ bot enrollment'; end if;
  if academy_save(a,8) is distinct from 8 then raise exception 'BASARISIZ checkpoint'; end if;
  if academy_save(a,2) is distinct from 8 then raise exception 'BASARISIZ regression'; end if;
  if academy_save(a,17) is distinct from 17 then raise exception 'BASARISIZ final checkpoint'; end if;
  if academy_save(a,-1) is distinct from -1 then raise exception 'BASARISIZ completion'; end if;
  if academy_save(a,9) is distinct from -1 then raise exception 'BASARISIZ terminal'; end if;
  if (select step from user_academy where user_id=b) is distinct from 0 then raise exception 'BASARISIZ account isolation'; end if;
  begin
    perform academy_save(b,18);
    raise exception 'BASARISIZ invalid step accepted';
  exception when others then
    if sqlerrm <> 'academy_invalid_step' then raise; end if;
  end;
  delete from user_academy where user_id=b;
  if academy_save(b,1) is not null then raise exception 'BASARISIZ old account enrolled'; end if;
end $$;
rollback;
