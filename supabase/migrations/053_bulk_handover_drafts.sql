-- Atomic bulk conversion through the existing guarded draft creation function.
create function public.create_handover_products_batch(batch jsonb,who uuid) returns integer language plpgsql set search_path=public as $$
declare item jsonb; n integer:=0;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(batch) is distinct from 'array' then raise exception 'Invalid batch'; end if;
 if jsonb_array_length(batch) not between 1 and 500 then raise exception 'Invalid batch size'; end if;
 -- Lock candidates in the same order as the existing review RPC, before product writes.
 perform 1 from catalogue_reviews where candidate_key in (select value->>'candidate' from jsonb_array_elements(batch)) order by candidate_key for update;
 for item in select value from jsonb_array_elements(batch) order by value->>'candidate' loop
  perform create_handover_product(item->>'candidate',item->'row_data',(item->>'brand')::uuid,(item->>'cat')::uuid,item->>'model',who);
  n:=n+1;
 end loop;
 return n;
end $$;
revoke execute on function public.create_handover_products_batch(jsonb,uuid) from public,anon,authenticated;
grant execute on function public.create_handover_products_batch(jsonb,uuid) to service_role;
