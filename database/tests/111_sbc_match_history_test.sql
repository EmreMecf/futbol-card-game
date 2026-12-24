begin;
do $$
declare
  a uuid; b uuid; m uuid; task uuid; ids uuid[] := '{}'; k uuid; i int; backup uuid;
  old_coins int; payout jsonb; r json;
begin
  insert into users(email,password_hash,username) values('sbc111a@test.local','x','sbc111a') returning id into a;
  insert into users(email,password_hash,username) values('sbc111b@test.local','x','sbc111b') returning id into b;
  insert into matches(player1_id,player2_id,current_turn_id,lead_player_id,status,finished_at,winner_id,loser_id)
    values(a,b,a,a,'finished',now(),a,b) returning id into m;
  for i in 0..10 loop
    insert into user_cards(owner_id,card_id)
      select a,c.id from cards c where c.is_active and c.tier='bronze' and c.position=formation_slot_position(i)
      and not exists (select from user_cards uc where uc.owner_id=a and uc.card_id=c.id)
      order by c.id limit 1 returning id into strict k;
    ids := array_append(ids,k);
    insert into match_hands(match_id,user_id,user_card_id,card_id,position,tier,power,is_played,played_round)
      select m,a,k,c.id,c.position,c.tier,c.power,i=0,case when i=0 then 1 end
      from cards c join user_cards u on u.card_id=c.id where u.id=k;
  end loop;
  insert into match_moves(match_id,user_id,round_number,user_card_id,card_id,position,tier,power,is_lead)
    select m,a,1,h.user_card_id,h.card_id,h.position,h.tier,h.power,true from match_hands h
    where h.match_id=m and h.user_card_id=ids[1];
  insert into user_cards(owner_id,card_id) select a,card_id from user_cards where id=ids[1] returning id into backup;
  select id,rewards into strict task,payout from sbc_challenges where slug='bronz-temizligi';
  select coins into old_coins from users where id=a;
  -- A failure after consumption rolls back all inventory links and payments.
  update sbc_challenges set rewards='[{"type":"coins","amount":"invalid"}]' where id=task;
  begin
    perform submit_sbc(a,task,ids);
    raise exception 'invalid reward accepted';
  exception when invalid_text_representation then null;
  end;
  if (select count(*) from match_hands where match_id=m and inventory_id is not null) <> 11
    or exists(select from sbc_completions where user_id=a) then raise exception 'partial burn'; end if;
  update sbc_challenges set rewards=payout where id=task;
  r := submit_sbc(a,task,ids);
  if r->>'burned_count' <> '11' or (select count(*) from match_hands where match_id=m and inventory_id is null) <> 11
    or not exists(select from match_moves where match_id=m and not is_pass and user_card_id=ids[1])
    or not exists(select from user_cards where id=backup) or exists(select from user_cards where id=any(ids))
    then raise exception 'history or inventory mismatch'; end if;
  begin
    perform submit_sbc(a,task,ids);
    raise exception 'second burn accepted';
  exception when raise_exception then
    if sqlerrm not like 'Secilen kartlardan%' then raise; end if;
  end;
  if (select count(*) from sbc_completions where user_id=a) <> 1 or
    (select coins from users where id=a) <> old_coins + (payout->0->>'amount')::int then raise exception 'wrong payout'; end if;
  delete from matches where id=m;
end $$;
rollback;
