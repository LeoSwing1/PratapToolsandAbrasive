begin;
alter table public.staff_access add column department text check(department in ('packer','dispatch','stock'));
alter table public.shipments add column handed_over_at timestamptz, add column handed_over_by uuid references auth.users(id);
create table public.staff_stock_requests(id uuid primary key, product_id uuid not null references products(id), requested_by uuid not null references auth.users(id), expected_stock integer not null, delta integer not null check(delta<>0 and delta between -100000 and 100000), reason text not null check(length(trim(reason)) between 3 and 240), status text not null default 'pending' check(status in ('pending','approved','rejected')), reviewed_by uuid references auth.users(id), created_at timestamptz not null default now(), reviewed_at timestamptz);
alter table public.staff_stock_requests enable row level security;
revoke all on public.staff_stock_requests from public,anon,authenticated;
grant select,insert,update on public.staff_stock_requests to service_role;
create index staff_stock_pending_idx on public.staff_stock_requests(status,created_at);
create function public.configure_department(uid uuid,dept text,active boolean,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if dept is null or dept not in ('packer','dispatch','stock') then raise exception 'Invalid department'; end if;
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Forbidden'; end if;
 insert into staff_access(user_id,department,enabled) values(uid,dept,active) on conflict(user_id) do update set department=excluded.department,enabled=excluded.enabled,inventory_read=false,orders_read=false,finance_read=false,updated_at=now();
 insert into commerce_audit(actor,action,detail) values(who,'department_access_updated',jsonb_build_object('staff_id',uid,'department',dept,'enabled',active));
end $$;
create function public.require_department(who uuid,dept text) returns void language plpgsql set search_path=public as $$ begin
 if exists(select 1 from admins where user_id=who) or not exists(select 1 from auth.users where id=who and email_confirmed_at is not null) then raise exception 'Forbidden';end if;
 perform 1 from staff_access where user_id=who and enabled and department=dept for share;
 if not found then raise exception 'Forbidden'; end if;
end $$;
-- The department read model deliberately excludes payment amounts/customer identity from packing, and all orders from stock.
create function public.department_queue(who uuid,dept text,only_order uuid default null) returns jsonb language plpgsql set search_path=public as $$ declare result jsonb;begin
 perform require_department(who,dept);
 if dept='stock' then
  if only_order is not null then raise exception 'Forbidden'; end if;
  return jsonb_build_object('products',coalesce((select jsonb_agg(to_jsonb(p)) from (select id,sku,name,stock from products order by stock,sku limit 200) p),'[]'::jsonb),'requests',coalesce((select jsonb_agg(to_jsonb(r)) from (select id,product_id,delta,reason,status,created_at from staff_stock_requests where requested_by=who order by created_at desc limit 50) r),'[]'::jsonb));
 elsif dept='packer' then
  select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) into result from (
   select o.id,o.created_at,s.awb,s.packed_at,exists(select 1 from invoices i where i.order_id=o.id) as invoice_ready,(s.label_url is not null) as label_ready,p.weight,p.length,p.breadth,p.height,
   (s.order_id is null and not exists(select 1 from fulfillment_approvals a where a.order_id=o.id and a.courier_id is not null) and not exists(select 1 from jobs j where j.order_id=o.id and j.kind='shipment' and j.status in ('running','review','done'))) as measurement_editable,
   coalesce((select jsonb_agg(jsonb_build_object('sku',i.sku,'name',i.name,'quantity',i.quantity) order by i.sku) from order_items i where i.order_id=o.id),'[]'::jsonb) as items
   from orders o left join shipments s on s.order_id=o.id left join shipment_packages p on p.order_id=o.id where o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and s.packed_at is null and (s.delivery_status is null or s.delivery_status in ('unknown','pickup_booked')) and (only_order is null or o.id=only_order) order by o.created_at limit 100) q;
 elsif dept='dispatch' then
  select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) into result from (
   select o.id,o.created_at,o.customer_name,o.address,o.city,o.state,o.pincode,o.mobile,o.payment_method,case when o.payment_method='cod' then o.total_paise else 0 end as collect_paise,s.awb,s.courier,s.packed_at,s.pickup_reference,s.pickup_scheduled,s.manifest_url,s.label_url,i.number as invoice_number,
   coalesce((select jsonb_agg(jsonb_build_object('sku',x.sku,'name',x.name,'quantity',x.quantity) order by x.sku) from order_items x where x.order_id=o.id),'[]'::jsonb) as items
   from orders o join shipments s on s.order_id=o.id left join invoices i on i.order_id=o.id where o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and s.awb is not null and s.handed_over_at is null and s.delivery_status in ('unknown','pickup_booked') and (only_order is null or o.id=only_order) order by s.packed_at nulls first,o.created_at limit 100) q;
 else raise exception 'Forbidden';end if;
 return result;
end $$;
create function public.staff_measure_package(who uuid,oid uuid,w numeric,l numeric,b numeric,h numeric) returns void language plpgsql set search_path=public as $$ begin
 perform require_department(who,'packer');perform save_order_package(oid,w,l,b,h);
 insert into commerce_audit(actor,order_id,action,detail) values(who,oid,'staff_package_measured',jsonb_build_object('weight',w,'length',l,'breadth',b,'height',h));
end $$;
create function public.staff_confirm_packing(who uuid,oid uuid,scanned_awb text) returns void language plpgsql set search_path=public as $$ declare o orders%rowtype;s shipments%rowtype;begin
 perform require_department(who,'packer');select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') then raise exception 'Order not eligible';end if;
 select * into s from shipments where order_id=oid for update;
 if not found or s.awb is null or s.awb is distinct from trim(scanned_awb) or s.label_url is null or s.shipment_id is null or s.delivery_status not in ('unknown','pickup_booked') or not exists(select 1 from invoices where order_id=oid) then raise exception 'Invoice, AWB or label not ready';end if;
 if s.packed_at is null then
 update shipments set packed_at=now(),packed_by=who,updated_at=now() where order_id=oid;
 insert into jobs(order_id,kind,status) values(oid,'pickup','ready') on conflict do nothing;
 insert into commerce_audit(actor,order_id,action) values(who,oid,'staff_packing_confirmed');end if;
end $$;
create function public.staff_handover(who uuid,oid uuid,scanned_awb text) returns void language plpgsql set search_path=public as $$ declare o orders%rowtype;s shipments%rowtype;begin
 perform require_department(who,'dispatch');select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') then raise exception 'Order not eligible';end if;
 select * into s from shipments where order_id=oid for update;
 if not found or s.awb is null or s.awb is distinct from trim(scanned_awb) or s.packed_at is null or s.pickup_reference is null or s.manifest_url is null or s.delivery_status not in ('unknown','pickup_booked') then raise exception 'Pickup or manifest unavailable';end if;
 if s.handed_over_at is null then update shipments set handed_over_at=now(),handed_over_by=who,updated_at=now() where order_id=oid;insert into commerce_audit(actor,order_id,action) values(who,oid,'physical_courier_handover');end if;
 -- Handover never asserts provider delivery or cash collection.
end $$;
create function public.staff_request_stock(who uuid,rid uuid,pid uuid,expected integer,change_qty integer,note text) returns void language plpgsql set search_path=public as $$ declare current_qty integer;begin
 perform require_department(who,'stock');select stock into current_qty from products where id=pid for update;
 if not found or current_qty<>expected or change_qty is null or change_qty=0 or abs(change_qty::bigint)>100000 or current_qty::bigint+change_qty not between 0 and 1000000 or length(trim(note)) not between 3 and 240 then raise exception 'Invalid or stale stock request';end if;
 insert into staff_stock_requests(id,product_id,requested_by,expected_stock,delta,reason) values(rid,pid,who,expected,change_qty,trim(note)) on conflict(id) do nothing;
end $$;
create function public.owner_review_stock(who uuid,rid uuid,approve boolean) returns void language plpgsql set search_path=public as $$ declare r staff_stock_requests%rowtype;qty integer;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into r from staff_stock_requests where id=rid for update;if not found or r.status<>'pending' then raise exception 'Request not pending';end if;
 if approve then select stock into qty from products where id=r.product_id for update;if not found or qty<>r.expected_stock then raise exception 'Stock changed; reject and request fresh count';end if;
 perform adjust_product_stock(r.product_id,r.delta,'Staff request: '||r.reason,who);end if;
 update staff_stock_requests set status=case when approve then 'approved' else 'rejected' end,reviewed_by=who,reviewed_at=now() where id=rid;
 insert into commerce_audit(actor,action,detail) values(who,'staff_stock_review',jsonb_build_object('request',rid,'approved',approve,'staff',r.requested_by));
end $$;
revoke execute on function public.configure_department(uuid,text,boolean,uuid),public.require_department(uuid,text),public.department_queue(uuid,text,uuid),public.staff_measure_package(uuid,uuid,numeric,numeric,numeric,numeric),public.staff_confirm_packing(uuid,uuid,text),public.staff_handover(uuid,uuid,text),public.staff_request_stock(uuid,uuid,uuid,integer,integer,text),public.owner_review_stock(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function public.configure_department(uuid,text,boolean,uuid),public.require_department(uuid,text),public.department_queue(uuid,text,uuid),public.staff_measure_package(uuid,uuid,numeric,numeric,numeric,numeric),public.staff_confirm_packing(uuid,uuid,text),public.staff_handover(uuid,uuid,text),public.staff_request_stock(uuid,uuid,uuid,integer,integer,text),public.owner_review_stock(uuid,uuid,boolean) to service_role;
commit;
