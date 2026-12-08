begin;
-- Activate the sales and automation policies together, rather than requiring two separate screens.
-- External credentials are verified separately by the server; this RPC only approves database policy.
create function public.activate_commerce_workspace(actor uuid, prepaid boolean, fulfillment boolean) returns void language plpgsql set search_path=public as $$
declare b billing_settings%rowtype;
begin
 if actor is null or not exists(select 1 from admins where user_id=actor) or prepaid is null or fulfillment is null then raise exception 'Unauthorized or invalid approval'; end if;
 -- Match billing approval lock order and prevent catalogue/delivery policy edits during checks.
 select * into b from billing_settings where id for update;
 if not found or not b.approved or not b.fee_policy_approved then raise exception 'Billing policy not approved'; end if;
 lock table delivery_zones, billing_destinations, products, fulfillment_rules in share mode;
 if not exists(select 1 from products where active and stock>0 and price_paise>0) or exists(select 1 from products where active and (hsn is null or hsn !~ '^[0-9]{4,8}$')) then raise exception 'Catalogue incomplete'; end if;
 if not exists(select 1 from delivery_zones where active) or exists(select 1 from delivery_zones z where z.active and not exists(select 1 from billing_destinations d where d.pincode=z.pincode)) then raise exception 'Delivery configuration incomplete'; end if;
 if fulfillment and not exists(select 1 from fulfillment_rules where enabled) then raise exception 'Measured package policy required'; end if;
 update commerce_settings set enabled=true,pricing_approved=true,prepaid_enabled=prepaid,require_billing_destination=true where id;
 update automation_settings set enabled=true,auto_invoice=true,auto_shipment=fulfillment,auto_label=fulfillment,auto_tracking=fulfillment,updated_at=now() where id;
 insert into automation_audit(actor,action) values(actor,'Approved combined checkout and fulfillment activation');
end $$;
-- Refuse to create an order if approved tax rules have been revoked; keep pending replay intact.
create function public.require_order_billing_policy() returns trigger language plpgsql set search_path=public as $$
begin
 if exists(select 1 from commerce_settings where id and require_billing_destination) then
  perform 1 from billing_settings where id and approved and fee_policy_approved for share;
  if not found then raise exception 'Billing policy unavailable'; end if;
 end if;
 return new;
end $$;
create trigger require_order_billing_policy before insert on public.orders for each row execute function public.require_order_billing_policy();
-- Operational queue reads count the entire database; individual queue previews are bounded.
create function public.workspace_overview() returns jsonb language sql stable set search_path=public as $$
 select jsonb_build_object(
 'orders_today',(select count(*) from orders where created_at>=date_trunc('day',now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata'),
 'confirmed_value_today',(select coalesce(sum(total_paise),0) from orders where status='confirmed' and confirmed_at>=date_trunc('day',now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata'),
 'confirmed_orders',(select count(*) from orders where status='confirmed'),
 'pending_payments',(select count(*) from orders where status='pending' and payment_method='prepaid'),
 'active_products',(select count(*) from products where active),
 'low_stock',(select count(*) from products where active and stock<=5),
 'job_reviews',(select count(*) from jobs where status='review'),
 'owner_reviews',(select count(*) from owner_alerts where status='review'),
 'print_waiting',(select count(*) from print_jobs where status='ready'),
 'fulfillment_attention',(select count(*) from fulfillment_checks c join orders o on o.id=c.order_id where c.status in ('manual','error') and o.status='confirmed' and not exists(select 1 from fulfillment_approvals a where a.order_id=o.id) and not exists(select 1 from shipments s where s.order_id=o.id)),
 'awaiting_packing',(select count(*) from shipments s join orders o on o.id=s.order_id where o.status='confirmed' and s.label_url is not null and s.packed_at is null),
 'worker_finished',(select max(finished_at) from automation_runs),
 'worker_status',(select status from automation_runs order by started_at desc limit 1)
 );
$$;
revoke execute on function public.activate_commerce_workspace(uuid,boolean,boolean),public.require_order_billing_policy(),public.workspace_overview() from public,anon,authenticated;
grant execute on function public.activate_commerce_workspace(uuid,boolean,boolean),public.workspace_overview() to service_role;
create index if not exists jobs_attention_idx on public.jobs(updated_at desc) where status='review';
create index if not exists owner_attention_idx on public.owner_alerts(updated_at desc) where status='review';
create function public.workspace_fulfillment_queue(queue_kind text) returns table(order_id uuid,status text,detail text) language sql stable set search_path=public as $$
 select x.order_id,x.status,x.detail from (
  select c.order_id,c.status,c.detail,c.checked_at as at from fulfillment_checks c join orders o on o.id=c.order_id where queue_kind='fulfillment' and c.status in ('manual','error') and o.status='confirmed' and not exists(select 1 from fulfillment_approvals a where a.order_id=o.id) and not exists(select 1 from shipments s where s.order_id=o.id)
  union all select s.order_id,'ready'::text,'Confirm the physical parcel and attached label'::text,s.updated_at from shipments s join orders o on o.id=s.order_id where queue_kind='packing' and o.status='confirmed' and s.label_url is not null and s.packed_at is null
 ) x order by x.at desc limit 100;
$$;
revoke execute on function public.workspace_fulfillment_queue(text) from public,anon,authenticated;
grant execute on function public.workspace_fulfillment_queue(text) to service_role;
-- Package edits and shipment claims share an order lock. Never mutate booked or uncertain packages.
create function public.save_order_package(oid uuid,w numeric,l numeric,b numeric,h numeric) returns void language plpgsql set search_path=public as $$
declare o orders%rowtype;
begin
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') then raise exception 'Order not eligible'; end if;
 if w is null or l is null or b is null or h is null or w not between 0.01 and 1000 or l not between 0.01 and 1000 or b not between 0.01 and 1000 or h not between 0.01 and 1000 then raise exception 'Invalid measurements'; end if;
 if exists(select 1 from shipments where order_id=oid) or exists(select 1 from jobs where order_id=oid and kind='shipment' and status in ('running','review','done')) or exists(select 1 from fulfillment_approvals where order_id=oid and courier_id is not null) then raise exception 'Package locked by fulfillment approval or shipment'; end if;
 insert into shipment_packages(order_id,weight,length,breadth,height) values(oid,w,l,b,h) on conflict(order_id) do update set weight=excluded.weight,length=excluded.length,breadth=excluded.breadth,height=excluded.height;
end $$;
create or replace function public.claim_operation(oid uuid,k text) returns boolean language plpgsql set search_path=public as $$
begin
 if k='shipment' then perform 1 from orders where id=oid for update; if not found then return false; end if; end if;
 update jobs set status='running',attempts=attempts+1,updated_at=now(),error=null where order_id=oid and kind=k and status in ('blocked','ready','retry') and next_attempt_at<=now(); return found;
end $$;
-- Completed approvals do not consume the worker's limited processing slots.
create function public.pending_fulfillment_approvals() returns setof public.fulfillment_approvals language sql stable set search_path=public as $$
 select a.* from fulfillment_approvals a join orders o on o.id=a.order_id left join shipments s on s.order_id=a.order_id cross join automation_settings c
 where c.id and c.enabled and o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and (
 (c.auto_invoice and a.destination_code is not null and exists(select 1 from jobs j where j.order_id=o.id and j.kind='invoice' and j.status in ('ready','blocked','retry') and j.next_attempt_at<=now())) or
 (c.auto_shipment and a.courier_id is not null and s.shipment_id is null and exists(select 1 from jobs j where j.order_id=o.id and j.kind='shipment' and j.status in ('ready','blocked','retry') and j.next_attempt_at<=now())) or
 (c.auto_shipment and a.courier_id is not null and s.shipment_id is not null and s.awb is null and not exists(select 1 from jobs j where j.order_id=o.id and j.kind='awb' and (j.status not in ('ready','blocked','retry') or j.next_attempt_at>now()))) or
 (c.auto_label and s.awb is not null and s.label_url is null and not exists(select 1 from jobs j where j.order_id=o.id and j.kind='label' and (j.status not in ('ready','blocked','retry') or j.next_attempt_at>now())))
 ) order by a.last_considered_at limit 10;
$$;
revoke execute on function public.save_order_package(uuid,numeric,numeric,numeric,numeric),public.pending_fulfillment_approvals(),public.claim_operation(uuid,text) from public,anon,authenticated;
grant execute on function public.save_order_package(uuid,numeric,numeric,numeric,numeric),public.pending_fulfillment_approvals(),public.claim_operation(uuid,text) to service_role;
commit;
