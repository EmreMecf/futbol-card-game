begin;
do $$
declare
 r record; n int; h uuid:=(select id from users where username='dbtest_1'); bot uuid;
begin
 perform setseed(0.135);
 for r in select v.l, p.taktik from (values(-2),(-1),(0),(1)) v(l) cross join lateral _rival_params(v.l::smallint) p loop
   select count(*) into n from generate_series(1,10000)
   where _ranked_tactic(4,5,true,r.taktik)<>'none';
   if abs(n-10000*r.taktik)>250 or _ranked_tactic(4,0,true,1)<>'none' or _ranked_tactic(9,5,false,1)<>'none' then
     raise exception 'Tactic mismatch % %', r.l,n;
   end if;
   raise notice 'Level %: % / 10000 eligible tactic choices',r.l,n;
 end loop;
 create temp table old_ratings as select id,mmr from users where is_bot;
 bot:=_rival_pick(h);
 if not exists(select from old_ratings o join users u using(id) where u.id=bot and o.mmr=u.mmr)
   then raise exception 'Bot rating changed at selection'; end if;
end $$;
rollback;
