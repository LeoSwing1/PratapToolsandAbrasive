begin;
alter table shipments add column packed_at timestamptz,add column packed_by uuid references auth.users(id),add column pickup_reference text,add column pickup_scheduled text,add column manifest_url text;
create function confirm_packing(oid uuid,who uuid) returns void language plpgsql set search_path=public as $$
declare s shipments%rowtype;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into s from shipments where order_id=oid for update;
 if not found or s.awb is null or s.label_url is null or s.delivery_status not in ('unknown','pickup_booked') then raise exception 'Shipment is not ready';end if;
 if s.packed_at is null then
 update shipments set packed_at=now(),packed_by=who where order_id=oid;
 insert into jobs(order_id,kind,status) values(oid,'pickup','ready') on conflict do nothing;
 insert into commerce_audit(actor,order_id,action) values(who,oid,'packing_confirmed');end if;
end $$;
-- Persist provider confirmation and next stage in a single transaction.
create function finish_dispatch(oid uuid,k text,ref text,scheduled text,url text) returns void language plpgsql set search_path=public as $$
declare s shipments%rowtype;begin
 select * into s from shipments where order_id=oid for update;
 if not found or s.packed_at is null or s.awb is null then raise exception 'Packing unconfirmed';end if;
 if not exists(select 1 from jobs where order_id=oid and kind=k and status='running') then raise exception 'Job claim missing';end if;
 if k='pickup' and s.pickup_reference is null and length(trim(ref))>0 then
 update shipments set pickup_reference=ref,pickup_scheduled=scheduled,updated_at=now() where order_id=oid;
 insert into jobs(order_id,kind,status) values(oid,'manifest','ready') on conflict do nothing;
 elsif k='manifest' and s.pickup_reference is not null and s.manifest_url is null and url like 'https://%' then
 update shipments set manifest_url=url,updated_at=now() where order_id=oid;
 else raise exception 'Invalid dispatch transition';end if;
 update jobs set status='done',updated_at=now(),error=null where order_id=oid and kind=k;
end $$;
revoke execute on function confirm_packing(uuid,uuid),finish_dispatch(uuid,text,text,text,text) from public,anon,authenticated;
grant execute on function confirm_packing(uuid,uuid),finish_dispatch(uuid,text,text,text,text) to service_role;
create table operations_lane(id boolean primary key check(id),lane int not null check(lane between 0 and 3));
insert into operations_lane values(true,3);
alter table operations_lane enable row level security;revoke all on operations_lane from public,anon,authenticated;grant all on operations_lane to service_role;
create function advance_operations_lane() returns int language sql set search_path=public as $$ update operations_lane set lane=(lane+1)%4 where id returning lane $$;
revoke execute on function advance_operations_lane() from public,anon,authenticated;grant execute on function advance_operations_lane() to service_role;
commit;
