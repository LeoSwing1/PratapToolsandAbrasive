begin;
alter table products add column category text not null default '', add column gst_bps integer not null default 0 check(gst_bps between 0 and 10000);
alter table orders add column city text, add column state text, add column subtotal_paise bigint, add column tax_paise bigint, add column shipping_paise bigint, add column cod_paise bigint, add column gateway_order_id text unique, add column gateway_payment_id text unique, add column expires_at timestamptz, add column confirmed_at timestamptz;
alter table order_items add column tax_paise bigint not null default 0;
create table delivery_zones(pincode text primary key check(pincode ~ '^[1-9][0-9]{5}$'), shipping_paise integer not null check(shipping_paise>=0), cod_paise integer not null check(cod_paise>=0), cod_enabled boolean not null default false, active boolean not null default false);
create table carts(id uuid primary key, items jsonb not null default '[]', updated_at timestamptz not null default now());
create table order_documents(id bigint generated always as identity primary key, order_id uuid not null references orders(id), kind text not null check(kind in ('order_confirmation','packing_slip','address_label')), created_at timestamptz not null default now(), unique(order_id,kind));
create table payment_events(event_id text primary key, received_at timestamptz not null default now());
create table commerce_settings(id boolean primary key default true check(id), enabled boolean not null default false, prepaid_enabled boolean not null default false, pricing_approved boolean not null default false);
insert into commerce_settings default values;
alter table carts enable row level security; alter table delivery_zones enable row level security; alter table order_documents enable row level security; alter table payment_events enable row level security; alter table commerce_settings enable row level security;
revoke all on carts,delivery_zones,order_documents,payment_events,commerce_settings from anon,authenticated;
create function public.confirm_documents(oid uuid) returns void language sql set search_path=public as $$
 insert into order_documents(order_id,kind) select oid,k from unnest(array['order_confirmation','packing_slip','address_label']) k on conflict do nothing;
 insert into jobs(order_id,kind,status) values(oid,'shipment','blocked'),(oid,'notification','blocked') on conflict do nothing;
$$;
create function public.place_order(rid uuid, details jsonb, items jsonb, method text, expected_total bigint) returns jsonb language plpgsql set search_path=public as $$
declare p products%rowtype; z delivery_zones%rowtype; cfg commerce_settings%rowtype; it record; oid uuid; subtotal bigint:=0; taxes bigint:=0; total bigint; fee bigint; existing orders%rowtype;
begin
 perform pg_advisory_xact_lock(hashtextextended(rid::text,0));
 select * into existing from orders where request_id=rid; if found then raise exception 'Request already used'; end if;
 select * into cfg from commerce_settings where id; if not cfg.enabled or not cfg.pricing_approved then raise exception 'Checkout disabled'; end if;
 if method not in ('cod','prepaid') or (method='prepaid' and not cfg.prepaid_enabled) then raise exception 'Payment unavailable'; end if;
 select * into z from delivery_zones where pincode=details->>'pincode' and active; if not found or (method='cod' and not z.cod_enabled) then raise exception 'Delivery unavailable'; end if;
 if jsonb_typeof(items)<>'array' or jsonb_array_length(items) not between 1 and 100 then raise exception 'Invalid cart'; end if;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status,expires_at) values(rid,details->>'name',details->>'email',details->>'mobile',details->>'address',details->>'pincode',details->>'city',details->>'state',0,method,'unpaid','pending',case when method='prepaid' then now()+interval '30 minutes' end) returning id into oid;
 for it in select * from jsonb_to_recordset(items) as x(id uuid,quantity integer) order by id loop
  select * into p from products where id=it.id and active for update;
  if not found or it.quantity is null or it.quantity not between 1 and 100 or p.stock<it.quantity then raise exception 'Stock unavailable'; end if;
  update products set stock=stock-it.quantity where id=p.id;
  insert into order_items(order_id,product_id,name,sku,quantity,unit_paise,tax_paise) values(oid,p.id,p.name,p.sku,it.quantity,p.price_paise,round(p.price_paise::numeric*it.quantity*p.gst_bps/(10000+p.gst_bps)));
  subtotal:=subtotal+p.price_paise*it.quantity; taxes:=taxes+round(p.price_paise::numeric*it.quantity*p.gst_bps/(10000+p.gst_bps));
 end loop;
 fee:=case when method='cod' then z.cod_paise else 0 end; total:=subtotal+z.shipping_paise+fee;
 if total<>expected_total or total<=0 then raise exception 'Price changed'; end if;
 update orders set total_paise=total,subtotal_paise=subtotal,tax_paise=taxes,shipping_paise=z.shipping_paise,cod_paise=fee,status=case when method='cod' then 'confirmed' else 'pending' end,confirmed_at=case when method='cod' then now() end where id=oid;
 if method='cod' then perform confirm_documents(oid); end if;
 return jsonb_build_object('id',oid,'total',total);
end $$;
create function public.capture_order(gid text,pid text,amount bigint,eid text) returns boolean language plpgsql set search_path=public as $$
declare o orders%rowtype;
begin
 select * into o from orders where gateway_order_id=gid for update;
 if not found or o.payment_method<>'prepaid' or o.total_paise<>amount then raise exception 'Payment mismatch'; end if;
 if o.payment_status='paid' and o.gateway_payment_id=pid then return true; end if;
 if o.status<>'pending' or o.payment_status<>'unpaid' then raise exception 'Manual payment review required'; end if;
 insert into payment_events values(eid,now()) on conflict do nothing; if not found then return false; end if;
 update orders set payment_status='paid',status='confirmed',gateway_payment_id=pid,confirmed_at=now() where id=o.id;
 perform confirm_documents(o.id); return true;
end $$;
-- Release only after an operator verifies no captured or capturable gateway payment exists.
create function public.release_unpaid_order(oid uuid) returns void language plpgsql set search_path=public as $$
declare o orders%rowtype; i record;
begin select * into o from orders where id=oid for update; if not found or o.status<>'pending' or o.payment_status<>'unpaid' or o.payment_method<>'prepaid' then raise exception 'Not releasable'; end if;
for i in select * from order_items where order_id=oid order by product_id loop update products set stock=stock+i.quantity where id=i.product_id; end loop;
update orders set status='cancelled' where id=oid; end $$;
revoke execute on function confirm_documents(uuid),place_order(uuid,jsonb,jsonb,text,bigint),capture_order(text,text,bigint,text),release_unpaid_order(uuid) from public,anon,authenticated;
grant execute on function confirm_documents(uuid),place_order(uuid,jsonb,jsonb,text,bigint),capture_order(text,text,bigint,text),release_unpaid_order(uuid) to service_role;
commit;
