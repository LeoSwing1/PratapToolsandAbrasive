begin;
create function import_catalogue_drafts(rows jsonb,actor uuid) returns integer language plpgsql set search_path=public as $$
declare r record; pid uuid; n integer:=0; begin
 if not exists(select 1 from admins where user_id=actor) then raise exception 'Unauthorized'; end if;
 if jsonb_typeof(rows)<>'array' or jsonb_array_length(rows) not between 1 and 500 then raise exception 'Invalid batch'; end if;
 -- Serialize bulk imports. A duplicate or invalid row rolls back the whole transaction.
 lock table products in share row exclusive mode;
 for r in select * from jsonb_to_recordset(rows) as x(sku text,name text,description text,category text,hsn text,gst_bps int,price_paise bigint,stock int) loop
 if r.sku is null or length(trim(r.sku)) not between 1 and 100 or r.name is null or length(trim(r.name)) not between 1 and 200 or r.category is null or length(trim(r.category)) not between 1 and 100 or r.description is null or length(r.description)>5000 or r.hsn is null or r.hsn !~ '^[0-9]{4,8}$' or r.gst_bps is null or r.gst_bps not between 0 and 10000 or r.price_paise is null or r.price_paise not between 1 and 100000000 or r.stock is null or r.stock not between 0 and 100000 then raise exception 'Invalid product'; end if;
 if exists(select 1 from products where lower(sku)=lower(trim(r.sku))) then raise exception 'SKU already exists'; end if;
 insert into products(sku,name,description,category,hsn,gst_bps,price_paise,stock,active) values(trim(r.sku),trim(r.name),r.description,trim(r.category),r.hsn,r.gst_bps,r.price_paise,0,false) returning id into pid;
 if r.stock>0 then perform adjust_product_stock(pid,r.stock,'Approved catalogue opening stock',actor); end if;n:=n+1;
 end loop;return n;
end $$;
revoke execute on function import_catalogue_drafts(jsonb,uuid) from public,anon,authenticated;
grant execute on function import_catalogue_drafts(jsonb,uuid) to service_role;
-- Approved single-SKU exact-quantity package profiles. Mixed carts require actual packing details.
create table fulfillment_rules(product_id uuid not null references products(id), quantity int not null check(quantity between 1 and 100), weight numeric not null check(weight>0 and weight<=100), length numeric not null check(length>0 and length<=300), breadth numeric not null check(breadth>0 and breadth<=300), height numeric not null check(height>0 and height<=300), allowed_couriers int[] not null check(cardinality(allowed_couriers) between 1 and 30), max_rate_paise int not null check(max_rate_paise between 1 and 10000000), enabled boolean not null default false, approved_by uuid not null references auth.users(id), revision uuid not null default gen_random_uuid(), primary key(product_id,quantity));
create table fulfillment_checks(order_id uuid primary key references orders(id), checked_at timestamptz not null default now(), status text not null, detail text not null default '', courier_id int, rate_paise int);
alter table fulfillment_rules enable row level security;alter table fulfillment_checks enable row level security;
revoke all on fulfillment_rules,fulfillment_checks from anon,authenticated;grant all on fulfillment_rules,fulfillment_checks to service_role;
create function auto_approve_fulfillment(oid uuid,rev uuid,courier int,rate int) returns boolean language plpgsql set search_path=public as $$
declare o orders%rowtype; r fulfillment_rules%rowtype; begin
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') or not exists(select 1 from automation_settings where id and enabled and auto_shipment) then return false; end if;
 if exists(select 1 from fulfillment_approvals where order_id=oid) or exists(select 1 from shipments where order_id=oid) or exists(select 1 from shipment_packages where order_id=oid) or not exists(select 1 from jobs where order_id=oid and kind='shipment' and status in ('ready','blocked','retry')) or (select count(*) from order_items where order_id=oid)<>1 then return false; end if;
 select f.* into r from fulfillment_rules f join order_items i on i.product_id=f.product_id and i.quantity=f.quantity where i.order_id=oid and f.enabled and f.revision=rev for update of f;
 if not found or rate is null or rate<0 or rate>r.max_rate_paise or courier is null or not courier=any(r.allowed_couriers) then return false; end if;
 insert into shipment_packages(order_id,weight,length,breadth,height) values(oid,r.weight,r.length,r.breadth,r.height) on conflict do nothing;
 if not found then return false; end if;
 insert into fulfillment_approvals(order_id,courier_id,approved_by) values(oid,courier,r.approved_by);
 insert into fulfillment_checks(order_id,status,detail,courier_id,rate_paise) values(oid,'approved','Provider quote meets approved package policy',courier,rate) on conflict(order_id) do update set checked_at=now(),status=excluded.status,detail=excluded.detail,courier_id=excluded.courier_id,rate_paise=excluded.rate_paise;
 return true;
end $$;
revoke execute on function auto_approve_fulfillment(uuid,uuid,integer,integer) from public,anon,authenticated;
grant execute on function auto_approve_fulfillment(uuid,uuid,integer,integer) to service_role;
-- Rotate all eligible pending shipment jobs, not just the latest orders.
create function next_fulfillment_candidate() returns uuid language sql stable set search_path=public as $$
 select o.id from orders o join jobs j on j.order_id=o.id and j.kind='shipment' left join fulfillment_checks c on c.order_id=o.id where o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and j.status in ('ready','blocked','retry') and not exists(select 1 from fulfillment_approvals a where a.order_id=o.id) and not exists(select 1 from shipment_packages p where p.order_id=o.id) and not exists(select 1 from shipments s where s.order_id=o.id) and (c.checked_at is null or c.checked_at<now()-interval '30 minutes') order by c.checked_at nulls first,j.created_at limit 1;
$$;
revoke execute on function next_fulfillment_candidate() from public,anon,authenticated;grant execute on function next_fulfillment_candidate() to service_role;
commit;
