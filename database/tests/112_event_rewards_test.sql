begin;
create function pg_temp.block_event() returns trigger language plpgsql as $$
begin
 if new.entry_type in ('daily_match','match_series') then raise exception 'simulated outage'; end if;
 return new;
end $$;
create trigger fail_event before insert on economy_ledger for each row execute function pg_temp.block_event();
do $$
declare a uuid:=(select id from users where username='dbtest_1');
 b uuid:=(select id from users where username='dbtest_2');
 m uuid; s uuid; bal int; t timestamptz:='2027-01-05 10:00+03';
begin
 insert into matches(player1_id,player2_id,current_turn_id,lead_player_id,status,finished_at)
   values(a,b,a,a,'finished',now());
 select coins into bal from users where id=a;
 m:=(daily_match_start(a,t)->>'match_id')::uuid;
 if (select count(*) from match_players where match_id=m and initial_energy=5)<>2 then raise exception 'start energy'; end if;
 update matches set status='finished',winner_id=a,loser_id=player1_id,finished_at=now() where id=m;
 update user_cards set locked_match_id=null where locked_match_id=m;
 insert into match_series_plays(user_id,week,slot,points) select a,club_week(t),i,0 from generate_series(1,9)i;
 s:=(match_series_start(a,t)->>'match_id')::uuid;
 update matches set status='finished',winner_id=a,loser_id=player1_id,finished_at=now() where id=s;
 if (select count(*) from event_reward_pending where user_id=a)<>2
    or not (daily_match_state(a,t)->>'won_today')::boolean or (daily_match_state(a,t)->>'reward_paid')::boolean
    or (match_series_state(a,t)->>'reward_paid')::boolean
    or (select points from match_series_plays where match_id=s)<>100 then raise exception 'pending reward state'; end if;
 drop trigger fail_event on economy_ledger;
 update event_reward_pending set due_at=now();
 perform repair_event_rewards();
 perform repair_event_rewards();
 if (select coins from users where id=a)<>bal+150 or exists(select from event_reward_pending)
   or (daily_match_state(a,t)->>'reward_paid') is distinct from 'true'
   or (match_series_state(a,t)->>'reward_paid') is distinct from 'true' then raise exception 'event repair'; end if;
end $$;
rollback;
