begin;
do $$
declare u uuid:=(select id from users where username='dbtest_1'); a jsonb; b jsonb; n int;
begin
 update users set coins=100000 where id=u;
 select count(*) into n from pack_openings where user_id=u;
 a:=purchase_once(u,'pack-test-001','standard');
 b:=purchase_once(u,'pack-test-001','standard');
 if a is distinct from b or (select count(*) from pack_openings where user_id=u)<>n+1 or
  (select coins from users where id=u)<>100000-(a->>'coins_spent')::int then raise exception 'duplicate pack'; end if;
 if purchase_once(u,'pack-test-001','different')->>'receipt_error' is distinct from 'mismatch'
   or purchase_once(u,'pack-test-001','standard','{}')->>'receipt_error' is distinct from 'mismatch' then
   raise exception 'payload mismatch'; end if;
 perform purchase_once(u,'pack-test-002','standard');
 perform purchase_once(u,null,'standard');
 if (select count(*) from pack_openings where user_id=u)<>n+3 then raise exception 'new intent or legacy'; end if;
end $$;
rollback;
