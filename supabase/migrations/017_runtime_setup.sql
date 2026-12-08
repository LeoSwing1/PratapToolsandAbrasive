begin;
-- Billing and fulfillment approvals are independent. An invoice destination must not prevent courier automation.
create or replace function public.next_fulfillment_candidate() returns uuid language sql stable set search_path=public as $$
 select o.id from orders o join jobs j on j.order_id=o.id and j.kind='shipment' left join fulfillment_checks c on c.order_id=o.id where o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and j.status in ('ready','blocked','retry') and j.next_attempt_at<=now() and not exists(select 1 from fulfillment_approvals a where a.order_id=o.id and a.courier_id is not null) and not exists(select 1 from shipment_packages p where p.order_id=o.id) and not exists(select 1 from shipments s where s.order_id=o.id) and (c.checked_at is null or c.checked_at<now()-interval '30 minutes') order by c.checked_at nulls first,j.created_at limit 1;
$$;
create or replace function public.auto_approve_fulfillment(oid uuid,rev uuid,courier int,rate int) returns boolean language plpgsql set search_path=public as $$
declare o orders%rowtype; r fulfillment_rules%rowtype; begin
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') or not exists(select 1 from automation_settings where id and enabled and auto_shipment) then return false; end if;
 if exists(select 1 from fulfillment_approvals where order_id=oid and courier_id is not null) or exists(select 1 from shipments where order_id=oid) or exists(select 1 from shipment_packages where order_id=oid) or not exists(select 1 from jobs where order_id=oid and kind='shipment' and status in ('ready','blocked','retry') and next_attempt_at<=now()) or (select count(*) from order_items where order_id=oid)<>1 then return false; end if;
 select f.* into r from fulfillment_rules f join order_items i on i.product_id=f.product_id and i.quantity=f.quantity where i.order_id=oid and f.enabled and f.revision=rev for update of f;
 if not found or rate is null or rate<0 or rate>r.max_rate_paise or courier is null or not courier=any(r.allowed_couriers) then return false; end if;
 insert into shipment_packages(order_id,weight,length,breadth,height) values(oid,r.weight,r.length,r.breadth,r.height) on conflict do nothing;
 if not found then return false; end if;
 insert into fulfillment_approvals(order_id,courier_id,approved_by) values(oid,courier,r.approved_by) on conflict(order_id) do update set courier_id=excluded.courier_id,approved_by=excluded.approved_by,last_considered_at='1970-01-01' where fulfillment_approvals.courier_id is null;
 if not found then raise exception 'Concurrent courier approval'; end if;
 insert into fulfillment_checks(order_id,status,detail,courier_id,rate_paise) values(oid,'approved','Provider quote meets approved package policy',courier,rate) on conflict(order_id) do update set checked_at=now(),status=excluded.status,detail=excluded.detail,courier_id=excluded.courier_id,rate_paise=excluded.rate_paise;
 return true;
end $$;
create function public.commerce_runtime_ready() returns boolean language sql stable set search_path=public as $$ select exists(select 1 from commerce_settings where id) and exists(select 1 from billing_settings where id) and exists(select 1 from automation_settings where id) and exists(select 1 from storefront_content where id) $$;
revoke execute on function public.next_fulfillment_candidate(),public.auto_approve_fulfillment(uuid,uuid,integer,integer),public.commerce_runtime_ready() from public,anon,authenticated;
grant execute on function public.next_fulfillment_candidate(),public.auto_approve_fulfillment(uuid,uuid,integer,integer),public.commerce_runtime_ready() to service_role;
create or replace function public.activate_commerce_workspace(actor uuid, prepaid boolean, fulfillment boolean) returns void language plpgsql set search_path=public as $$
declare b billing_settings%rowtype;
begin
 if actor is null or not exists(select 1 from admins where user_id=actor) or prepaid is null or fulfillment is null then raise exception 'Unauthorized or invalid approval'; end if;
 -- Match billing approval lock order and prevent catalogue/delivery policy edits during checks.
 select * into b from billing_settings where id for update;
 if not found or not b.approved or not b.fee_policy_approved then raise exception 'Billing policy not approved'; end if;
 lock table delivery_zones, billing_destinations, products, fulfillment_rules in share mode;
 if not exists(select 1 from products where active and stock>0 and price_paise>0) or exists(select 1 from products where active and (hsn is null or hsn !~ '^[0-9]{4,8}$')) then raise exception 'Catalogue incomplete'; end if;
 if not exists(select 1 from delivery_zones where active) or exists(select 1 from delivery_zones z where z.active and not exists(select 1 from billing_destinations d where d.pincode=z.pincode)) then raise exception 'Delivery configuration incomplete'; end if;
 if not prepaid and not exists(select 1 from delivery_zones where active and cod_enabled) then raise exception 'No approved payment method'; end if;
 if fulfillment and not exists(select 1 from fulfillment_rules where enabled) then raise exception 'Measured package policy required'; end if;
 update commerce_settings set enabled=true,pricing_approved=true,prepaid_enabled=prepaid,require_billing_destination=true where id;
 update automation_settings set enabled=true,auto_invoice=true,auto_shipment=fulfillment,auto_label=fulfillment,auto_tracking=fulfillment,updated_at=now() where id;
 insert into automation_audit(actor,action) values(actor,'Approved combined checkout and fulfillment activation');
end $$;
commit;
