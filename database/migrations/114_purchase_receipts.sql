-- Both the receipt and the inventory mutation commit together. Keep 1.0.1 compatible.
create or replace function purchase_once(p_user uuid, p_key text, p_item text, p_cards uuid[] default null)
returns jsonb language plpgsql as $$
declare
  endpoint_name text := case when p_cards is null then 'pack/' else 'sbc/' end || p_item;
  signature text := coalesce(array_to_string(p_cards, ','), 'pack');
  saved idempotency_keys%rowtype;
  result jsonb;
begin
  if p_key is not null then
    if length(p_key) not between 8 and 128 then return '{"receipt_error":"invalid"}'::jsonb; end if;
    insert into idempotency_keys(user_id,key,endpoint,request_hash) values(p_user,p_key,endpoint_name,signature)
      on conflict (user_id,key) do nothing;
    if not found then
      select * into strict saved from idempotency_keys where user_id=p_user and key=p_key for update;
      if saved.endpoint<>endpoint_name or saved.request_hash<>signature or saved.status<>'done' then
        return '{"receipt_error":"mismatch"}'::jsonb;
      end if;
      return saved.response::jsonb;
    end if;
  end if;
  if p_cards is null then
    result := open_pack(p_user,p_item)::jsonb;
  else
    result := submit_sbc(p_user,p_item::uuid,p_cards)::jsonb;
  end if;
  if p_key is not null then
    update idempotency_keys set status='done', status_code=200, response=result::text
      where user_id=p_user and key=p_key;
  end if;
  return result;
end $$;
