-- PRATAP TOOLS: FRESH SUPABASE PROJECT ONLY. All migrations in a single transaction.
-- Run once. No business data, products, admin accounts, approved prices or credentials are invented.
begin;
set local search_path=public;
do $$ declare t text; begin foreach t in array array['admins','products','orders','order_items','jobs','delivery_zones','carts','order_documents','payment_events','commerce_settings','shipments','shipment_packages','billing_settings','invoice_counters','invoices','print_jobs','payment_reviews','operation_signals','storefront_content','stock_adjustments','product_reviews','automation_settings','fulfillment_approvals','automation_runs','automation_audit','billing_destinations','owner_alerts','payment_reconciliation','finance_entries','return_requests','refund_jobs','commerce_audit','shipment_status_events','operations_lane','fulfillment_rules','fulfillment_checks','catalogue_signals','customer_carts','customer_sync_signals','storefront_campaigns','category_artwork','customer_wishlist','customer_addresses','business_pages','newsletter_subscriptions','customer_content_audit','coupons','bank_statement_lines','staff_access','cart_reminder_preferences','cart_reminder_jobs','owner_whatsapp_jobs','reverse_shipments','owner_daily_reports','customer_whatsapp_preferences','customer_whatsapp_jobs','mixed_package_profiles','bank_settlement_batches','bank_settlement_allocations','credit_notes','credit_note_counters','staff_stock_requests','training_runs','training_events'] loop if to_regclass('public.'||t) is not null then raise exception 'Pratap Tools table already exists: %. Use incremental migrations instead.',t; end if; end loop; end $$;

-- ===== 001_foundation.sql =====
create table public.admins(user_id uuid primary key references auth.users(id) on delete cascade);
create table public.products(id uuid primary key default gen_random_uuid(), sku text unique not null, name text not null, description text not null default '', price_paise bigint not null check(price_paise>=0 and price_paise<=100000000), stock integer not null default 0 check(stock>=0), active boolean not null default false, created_at timestamptz not null default now());
create table public.orders(id uuid primary key default gen_random_uuid(), request_id uuid unique not null, customer_name text not null, email text not null, mobile text not null, address text not null, pincode text not null check(pincode ~ '^[0-9]{6}$'), total_paise bigint not null check(total_paise>=0), payment_method text not null check(payment_method in ('cod','prepaid')), payment_status text not null default 'unpaid', status text not null default 'pending', created_at timestamptz not null default now());
create table public.order_items(id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id), product_id uuid not null references public.products(id), name text not null, sku text not null, quantity integer not null check(quantity between 1 and 100), unit_paise bigint not null check(unit_paise>=0), unique(order_id,product_id));
create table public.jobs(id uuid primary key default gen_random_uuid(), order_id uuid references public.orders(id), kind text not null, status text not null default 'blocked', attempts int not null default 0, error text, created_at timestamptz not null default now(), unique(order_id,kind));
create index orders_created_idx on public.orders(created_at desc);
create index items_order_idx on public.order_items(order_id);
alter table public.admins enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.jobs enable row level security;
create policy public_active_products on public.products for select to anon,authenticated using(active);
grant select on public.products to anon,authenticated;
revoke all on public.orders,public.order_items,public.jobs,public.admins from anon,authenticated;

-- ===== 002_commerce.sql =====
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

-- ===== 003_operations.sql =====
alter table jobs add column updated_at timestamptz not null default now(), add column next_attempt_at timestamptz not null default now();
create table shipments(order_id uuid primary key references orders(id), provider_order_id bigint unique, shipment_id bigint unique, awb text unique, courier text, label_url text, tracking jsonb, status text not null default 'draft', updated_at timestamptz default now());
create table shipment_packages(order_id uuid primary key references orders(id), weight numeric not null check(weight>0), length numeric not null check(length>0), breadth numeric not null check(breadth>0), height numeric not null check(height>0));
create table billing_settings(id boolean primary key default true check(id), approved boolean not null default false, seller_name text not null default '', seller_address text not null default '', gstin text not null default '', state_code text not null default '', prefix text not null default 'PT');
insert into billing_settings default values;
create table invoice_counters(period text primary key, last_number integer not null);
create table invoices(order_id uuid primary key references orders(id), number text unique not null, issued_at timestamptz not null default now(), snapshot jsonb not null);
create table print_jobs(id bigint generated always as identity primary key, order_id uuid not null references orders(id), kind text not null check(kind in ('invoice','label')), status text not null default 'ready', created_at timestamptz default now(), unique(order_id,kind));
create table payment_reviews(order_id uuid primary key references orders(id), reason text not null, updated_at timestamptz default now());
create table operation_signals(id bigint generated always as identity primary key, topic text not null, created_at timestamptz default now());
create function signal_operation() returns trigger language plpgsql security definer set search_path=public as $$ begin insert into operation_signals(topic) values(TG_TABLE_NAME); return null; end $$;
create trigger order_signal after insert or update on orders for each statement execute function signal_operation();
create trigger stock_signal after insert or update on products for each statement execute function signal_operation();
create trigger shipment_signal after insert or update on shipments for each statement execute function signal_operation();
create trigger print_signal after insert or update on print_jobs for each statement execute function signal_operation();
alter table operation_signals enable row level security;
create function is_operations_admin() returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from admins where user_id=auth.uid()) $$;
revoke execute on function is_operations_admin() from public; grant execute on function is_operations_admin() to authenticated;
create policy operations_signals_admin on operation_signals for select to authenticated using (is_operations_admin());
grant select on operation_signals to authenticated;
alter publication supabase_realtime add table operation_signals;
do $$ declare t text; begin foreach t in array array['shipments','shipment_packages','billing_settings','invoice_counters','invoices','print_jobs','payment_reviews'] loop execute format('alter table %I enable row level security',t); execute format('revoke all on %I from anon, authenticated',t); end loop; end $$;
create function claim_operation(oid uuid, k text) returns boolean language plpgsql set search_path=public as $$ begin update jobs set status='running',attempts=attempts+1,updated_at=now(),error=null where order_id=oid and kind=k and status in ('blocked','ready','retry') and next_attempt_at<=now(); return found; end $$;
create or replace function confirm_documents(oid uuid) returns void language sql set search_path=public as $$
 insert into order_documents(order_id,kind) select oid,k from unnest(array['order_confirmation','packing_slip','address_label']) k on conflict do nothing;
 insert into jobs(order_id,kind,status) values(oid,'shipment','blocked'),(oid,'notification','ready'),(oid,'invoice','blocked') on conflict do nothing;
$$;
insert into jobs(order_id,kind,status) select id,'invoice','blocked' from orders where status='confirmed' on conflict do nothing;
update jobs set status='ready' where kind='notification' and status='blocked';
-- Only issue this restricted invoice format after accounting approval; nonzero fees need separate tax treatment.
alter table products add column hsn text;
alter table order_items add column hsn text, add column gst_bps_snapshot integer;
create function snapshot_tax() returns trigger language plpgsql set search_path=public as $$ begin select hsn,gst_bps into new.hsn,new.gst_bps_snapshot from products where id=new.product_id; return new; end $$;
create trigger item_tax_snapshot before insert on order_items for each row execute function snapshot_tax();
create function issue_invoice(oid uuid, destination_code text) returns text language plpgsql set search_path=public as $$
declare o orders%rowtype; b billing_settings%rowtype; n integer; period text; inv text; d date; lines jsonb; begin
 select * into o from orders where id=oid for update; if not found or o.status<>'confirmed' then raise exception 'Order not confirmed'; end if;
 select number into inv from invoices where order_id=oid; if found then return inv; end if;
 select * into b from billing_settings where id; if not b.approved or b.gstin !~ '^[0-9A-Z]{15}$' or b.state_code !~ '^[0-9]{2}$' or left(b.gstin,2)<>b.state_code or b.seller_name='' or b.seller_address='' or b.prefix !~ '^[A-Z0-9]{1,4}$' or destination_code !~ '^[0-9]{2}$' then raise exception 'Billing settings not approved'; end if;
 if o.shipping_paise is distinct from 0 or o.cod_paise is distinct from 0 then raise exception 'Fee tax policy not supported'; end if;
 if exists(select 1 from order_items where order_id=oid and (hsn is null or hsn !~ '^[0-9]{4,8}$' or gst_bps_snapshot is null)) then raise exception 'Missing historical tax data'; end if;
 select jsonb_agg(to_jsonb(i) order by i.id) into lines from order_items i where order_id=oid; if lines is null then raise exception 'No items'; end if;
 d:=(now() at time zone 'Asia/Kolkata')::date; period:=to_char(case when extract(month from d)<4 then d-interval '1 year' else d::timestamp end,'YY');
 insert into invoice_counters values(period,1) on conflict(period) do update set last_number=invoice_counters.last_number+1 returning last_number into n;
 if n>999999 then raise exception 'Invoice series exhausted'; end if;
 inv:=b.prefix||'/'||period||'/'||lpad(n::text,6,'0');
 insert into invoices(order_id,number,snapshot) values(oid,inv,jsonb_build_object('seller',to_jsonb(b),'order',to_jsonb(o),'items',lines,'destination_code',destination_code));
 insert into print_jobs(order_id,kind) values(oid,'invoice') on conflict do nothing;
 update jobs set status='done',updated_at=now() where order_id=oid and kind='invoice'; return inv;
end $$;
revoke execute on function claim_operation(uuid,text),issue_invoice(uuid,text),signal_operation(),snapshot_tax() from public,anon,authenticated;
grant execute on function claim_operation(uuid,text),issue_invoice(uuid,text) to service_role;

-- ===== 004_storefront.sql =====
-- Additive migration; only server-side service role may edit content.
create table public.storefront_content(id boolean primary key default true check(id), headline text not null default '', message text not null default '', logo_url text not null default '', support_email text not null default '', support_phone text not null default '', business_address text not null default '');
insert into public.storefront_content(id) values(true);
alter table public.storefront_content enable row level security;
revoke all on public.storefront_content from anon, authenticated;
alter table public.products add column gallery text[] not null default '{}';
alter table public.orders add column customer_user_id uuid references auth.users(id) on delete set null;
create index orders_customer_idx on public.orders(customer_user_id,created_at desc);

-- ===== 005_admin_reviews.sql =====
create table public.stock_adjustments(id bigint generated always as identity primary key, product_id uuid not null references public.products(id), delta integer not null check(delta<>0), reason text not null, actor_id uuid not null references auth.users(id), created_at timestamptz not null default now());
alter table public.stock_adjustments enable row level security;
revoke all on public.stock_adjustments from anon,authenticated;
create function public.adjust_product_stock(pid uuid, delta integer, reason text, actor uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=actor) then raise exception 'Unauthorized actor'; end if;
 if delta=0 or abs(delta::bigint)>100000 or length(trim(reason)) not between 3 and 300 then raise exception 'Invalid adjustment'; end if;
 update products set stock=stock+delta where id=pid and stock::bigint+delta between 0 and 1000000;
 if not found then raise exception 'Stock unavailable'; end if;
 insert into stock_adjustments(product_id,delta,reason,actor_id) values(pid,delta,reason,actor);
end $$;
revoke execute on function public.adjust_product_stock(uuid,integer,text,uuid) from public,anon,authenticated;
grant execute on function public.adjust_product_stock(uuid,integer,text,uuid) to service_role;
create table public.product_reviews(id uuid primary key default gen_random_uuid(),product_id uuid not null references public.products(id),customer_user_id uuid not null references auth.users(id),rating integer not null check(rating between 1 and 5),body text not null check(length(body) between 10 and 1000),status text not null default 'pending' check(status in ('pending','published','rejected')),created_at timestamptz not null default now(),unique(product_id,customer_user_id));
create index product_reviews_public_idx on public.product_reviews(product_id,status,created_at desc);
alter table public.product_reviews enable row level security;
revoke all on public.product_reviews from anon,authenticated;
create function public.admin_finance_summary() returns jsonb language sql stable set search_path=public as $$
 select jsonb_build_object('paid_prepaid_paise',coalesce(sum(total_paise) filter(where payment_method='prepaid' and payment_status='paid' and status='confirmed'),0), 'confirmed_cod_paise',coalesce(sum(total_paise) filter(where payment_method='cod' and status='confirmed'),0),'pending_prepaid_paise',coalesce(sum(total_paise) filter(where payment_method='prepaid' and status='pending'),0),'confirmed_count',count(*) filter(where status='confirmed'),'recorded_shipping_paise',coalesce(sum(shipping_paise) filter(where status='confirmed'),0),'recorded_cod_fees_paise',coalesce(sum(cod_paise) filter(where status='confirmed'),0)) from orders;
$$;
revoke execute on function public.admin_finance_summary() from public,anon,authenticated;
grant execute on function public.admin_finance_summary() to service_role;

-- ===== 006_automation.sql =====
create table automation_settings(id boolean primary key default true check(id), enabled boolean not null default false, auto_invoice boolean not null default false, auto_shipment boolean not null default false, auto_label boolean not null default false, auto_tracking boolean not null default false, updated_at timestamptz not null default now());
insert into automation_settings default values;
create table fulfillment_approvals(order_id uuid primary key references orders(id), destination_code text check(destination_code ~ '^[0-9]{2}$'), courier_id integer check(courier_id>0), approved_by uuid not null, approved_at timestamptz default now(), last_considered_at timestamptz not null default '1970-01-01');
create table automation_runs(id uuid primary key default gen_random_uuid(), started_at timestamptz not null default now(), finished_at timestamptz, status text not null default 'running', summary jsonb not null default '{}'::jsonb);
create unique index automation_one_running on automation_runs ((status)) where status='running';
create table automation_audit(id bigint generated always as identity primary key, actor uuid not null, action text not null, created_at timestamptz default now());
create index jobs_automation_queue on jobs(kind,status,next_attempt_at,created_at);
create function automation_start() returns uuid language plpgsql set search_path=public as $$ declare rid uuid; begin
 update automation_runs set status='interrupted',finished_at=now() where status='running' and started_at<now()-interval '5 minutes';
 insert into automation_runs default values on conflict do nothing returning id into rid; return rid;
end $$;
-- Never replay uncertain external operations automatically.
create function automation_recover() returns void language sql set search_path=public as $$ update jobs set status='review',error='Interrupted processing; verify external provider before retry',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes'; $$;
do $$ declare t text; begin foreach t in array array['automation_settings','fulfillment_approvals','automation_runs','automation_audit'] loop execute format('alter table %I enable row level security',t); execute format('revoke all on %I from anon,authenticated',t); end loop; end $$;
revoke execute on function automation_start(),automation_recover() from public,anon,authenticated;
grant execute on function automation_start(),automation_recover() to service_role;

-- ===== 007_owner_automation.sql =====
-- Approved pincode/state pairs only; no inferred tax jurisdiction.
create table billing_destinations(pincode text primary key check(pincode ~ '^[1-9][0-9]{5}$'), state_name text not null check(length(trim(state_name))>0), state_code text not null check(state_code ~ '^[0-9]{2}$'), approved_by uuid not null references auth.users(id), approved_at timestamptz not null default now());
create table owner_alerts(id uuid primary key default gen_random_uuid(), order_id uuid not null references orders(id), kind text not null check(kind in ('confirmed','invoice','awb','label')), payload jsonb not null, status text not null default 'ready' check(status in ('ready','running','retry','accepted','review')), attempts integer not null default 0, next_attempt_at timestamptz not null default now(), updated_at timestamptz not null default now(), provider_id text, recipient text, sender text, error text, unique(order_id,kind));
create index owner_alert_queue on owner_alerts(status,next_attempt_at);
alter table orders add column recovery_checked_at timestamptz not null default '1970-01-01';
create index orders_recovery_rotation on orders(recovery_checked_at,expires_at) where status='pending' and payment_method='prepaid';
alter table billing_destinations enable row level security;
alter table owner_alerts enable row level security;
revoke all on billing_destinations,owner_alerts from anon,authenticated;
grant all on billing_destinations,owner_alerts to service_role;
create function enqueue_owner_alert() returns trigger language plpgsql set search_path=public as $$
begin
 if TG_TABLE_NAME='orders' then
  if new.status='confirmed' and (new.payment_method='cod' or new.payment_status='paid') then
   insert into owner_alerts(order_id,kind,payload) values(new.id,'confirmed',jsonb_build_object('total_paise',new.total_paise,'payment_method',new.payment_method,'payment_status',new.payment_status)) on conflict do nothing;
  end if;
 elsif TG_TABLE_NAME='invoices' then
  insert into owner_alerts(order_id,kind,payload) values(new.order_id,'invoice',jsonb_build_object('number',new.number)) on conflict do nothing;
 elsif TG_TABLE_NAME='shipments' then
  if new.awb is not null then insert into owner_alerts(order_id,kind,payload) values(new.order_id,'awb',jsonb_build_object('awb',new.awb,'courier',new.courier)) on conflict do nothing; end if;
  if new.awb is not null and new.label_url is not null then insert into owner_alerts(order_id,kind,payload) values(new.order_id,'label','{}') on conflict do nothing; end if;
 end if;
 return new;
end $$;
-- Only new state transitions after migration: no unsolicited historical email flood.
create trigger owner_order_alert after update of status,payment_status on orders for each row when (old.status is distinct from new.status or old.payment_status is distinct from new.payment_status) execute function enqueue_owner_alert();
create trigger owner_invoice_alert after insert on invoices for each row execute function enqueue_owner_alert();
create trigger owner_shipping_alert after insert or update of awb,label_url on shipments for each row execute function enqueue_owner_alert();
create function claim_owner_alert(to_email text,from_email text) returns setof owner_alerts language plpgsql set search_path=public as $$
begin
 update owner_alerts set status='review',error='Interrupted send; inspect provider before retry',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 return query update owner_alerts a set status='running',attempts=a.attempts+1,updated_at=now(),recipient=coalesce(a.recipient,to_email),sender=coalesce(a.sender,from_email),error=null where a.id=(select x.id from owner_alerts x where x.status in ('ready','retry') and x.attempts<3 and x.next_attempt_at<=now() order by x.next_attempt_at,x.id for update skip locked limit 1) returning a.*;
end $$;
-- Atomic invoice + print job via existing issue_invoice function. Skip unsupported fees and ambiguous destinations.
create function auto_bill_next() returns jsonb language plpgsql set search_path=public as $$
declare oid uuid; dest text; inv text; begin
 if not exists(select 1 from automation_settings where id and enabled and auto_invoice) or not exists(select 1 from billing_settings where id and approved) then return jsonb_build_object('status','disabled'); end if;
 select o.id,b.state_code into oid,dest from jobs j join orders o on o.id=j.order_id join billing_destinations b on b.pincode=o.pincode and lower(trim(b.state_name))=lower(trim(o.state)) where j.kind='invoice' and j.status in ('ready','blocked','retry') and j.next_attempt_at<=now() and o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') order by j.created_at,j.id for update of o skip locked limit 1;
 if oid is null then return jsonb_build_object('status','idle'); end if;
 if not claim_operation(oid,'invoice') then return jsonb_build_object('status','busy'); end if;
 begin
  inv:=issue_invoice(oid,dest);
  update jobs set status='done',error=null,updated_at=now() where order_id=oid and kind='invoice';
  return jsonb_build_object('status','done','number',inv);
 exception when others then
  update jobs set status='review',error='Automatic billing prerequisites failed; inspect tax and historical data',updated_at=now() where order_id=oid and kind='invoice';
  return jsonb_build_object('status','review');
 end;
end $$;
revoke execute on function enqueue_owner_alert(),claim_owner_alert(text,text),auto_bill_next() from public,anon,authenticated;
grant execute on function claim_owner_alert(text,text),auto_bill_next() to service_role;

-- ===== 008_execution.sql =====
-- Gross fees already charged at checkout. Never infer GST rates from a product.
alter table billing_settings add column fee_policy_approved boolean not null default false,
 add column shipping_gst_bps integer check(shipping_gst_bps between 0 and 10000),
 add column cod_gst_bps integer check(cod_gst_bps between 0 and 10000),
 add column shipping_sac text check(shipping_sac ~ '^[0-9]{4,8}$'),
 add column cod_sac text check(cod_sac ~ '^[0-9]{4,8}$');
alter table orders add column fee_tax_snapshot jsonb;
alter table billing_settings add constraint approved_fee_policy_complete check(not fee_policy_approved or (approved and shipping_gst_bps is not null and cod_gst_bps is not null and shipping_sac is not null and cod_sac is not null));
create function pause_unapproved_checkout() returns trigger language plpgsql set search_path=public as $$ begin
 if not new.approved or not new.fee_policy_approved then update commerce_settings set enabled=false,pricing_approved=false,prepaid_enabled=false where id; end if; return new;
end $$;
create trigger pause_unapproved_billing after update on billing_settings for each row execute function pause_unapproved_checkout();
create function snapshot_order_fees() returns trigger language plpgsql set search_path=public as $$
declare b billing_settings%rowtype; begin
 if old.shipping_paise is null and old.cod_paise is null and new.shipping_paise is not null and new.cod_paise is not null then
  select * into b from billing_settings where id;
  if b.approved and b.fee_policy_approved then
   new.fee_tax_snapshot:=jsonb_build_object('shipping_bps',b.shipping_gst_bps,'cod_bps',b.cod_gst_bps,'shipping_sac',b.shipping_sac,'cod_sac',b.cod_sac);
  end if;
 end if; return new;
end $$;
create trigger order_fee_snapshot before update of shipping_paise,cod_paise on orders for each row execute function snapshot_order_fees();
create or replace function issue_invoice(oid uuid,destination_code text) returns text language plpgsql set search_path=public as $$
declare o orders%rowtype; b billing_settings%rowtype; n integer; period text; inv text; d date; lines jsonb; fees jsonb:='[]'::jsonb; rate integer; sac text; gross bigint; k text; tax bigint; begin
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') then raise exception 'Order not confirmed'; end if;
 select number into inv from invoices where order_id=oid; if found then return inv; end if;
 select * into b from billing_settings where id;
 if not b.approved or b.gstin !~ '^[0-9A-Z]{15}$' or b.state_code !~ '^[0-9]{2}$' or left(b.gstin,2)<>b.state_code or b.seller_name='' or b.seller_address='' or b.prefix !~ '^[A-Z0-9]{1,4}$' or destination_code !~ '^[0-9]{2}$' then raise exception 'Billing settings not approved'; end if;
 if o.shipping_paise is null or o.cod_paise is null or o.subtotal_paise is null or o.tax_paise is null then raise exception 'Missing historical totals'; end if;
 if exists(select 1 from order_items where order_id=oid and (hsn is null or hsn !~ '^[0-9]{4,8}$' or gst_bps_snapshot is null or tax_paise<>round(unit_paise::numeric*quantity*gst_bps_snapshot/(10000+gst_bps_snapshot)))) then raise exception 'Missing or inconsistent historical tax data'; end if;
 if (select coalesce(sum(unit_paise*quantity),0) from order_items where order_id=oid)<>o.subtotal_paise or (select coalesce(sum(tax_paise),0) from order_items where order_id=oid)<>o.tax_paise or o.subtotal_paise+o.shipping_paise+o.cod_paise<>o.total_paise then raise exception 'Totals do not reconcile'; end if;
 foreach k in array array['shipping','cod'] loop
  gross:=case when k='shipping' then o.shipping_paise else o.cod_paise end;
  if gross<>0 then
   rate:=(o.fee_tax_snapshot->>(k||'_bps'))::integer; sac:=o.fee_tax_snapshot->>(k||'_sac');
   if rate is null or rate not between 0 and 10000 or sac is null or sac !~ '^[0-9]{4,8}$' then raise exception 'Approved historical fee tax policy missing'; end if;
   tax:=round(gross::numeric*rate/(10000+rate));
   fees:=fees||jsonb_build_array(jsonb_build_object('kind',k,'sac',sac,'gross_paise',gross,'gst_bps',rate,'tax_paise',tax));
  end if;
 end loop;
 select jsonb_agg(to_jsonb(i) order by i.id) into lines from order_items i where order_id=oid; if lines is null then raise exception 'No items'; end if;
 d:=(now() at time zone 'Asia/Kolkata')::date; period:=to_char(case when extract(month from d)<4 then d-interval '1 year' else d::timestamp end,'YY');
 insert into invoice_counters values(period,1) on conflict on constraint invoice_counters_pkey do update set last_number=invoice_counters.last_number+1 returning last_number into n;
 if n>999999 then raise exception 'Invoice series exhausted'; end if;
 inv:=b.prefix||'/'||period||'/'||lpad(n::text,6,'0');
 insert into invoices(order_id,number,snapshot) values(oid,inv,jsonb_build_object('seller',to_jsonb(b),'order',to_jsonb(o),'items',lines,'destination_code',destination_code,'fees',fees));
 insert into print_jobs(order_id,kind) values(oid,'invoice') on conflict do nothing;
 update jobs set status='done',error=null,updated_at=now() where order_id=oid and kind='invoice'; return inv;
end $$;
-- Station claim is atomic; ambiguous submissions require physical inspection, not a retry.
alter table print_jobs add column claim_token uuid, add column station text, add column claimed_at timestamptz, add column acknowledged_at timestamptz, add column error text;
-- Do not automatically print historical backlog when a station is first activated.
alter table print_jobs add column auto_eligible boolean not null default false;
alter table print_jobs alter column auto_eligible set default true;
create index print_ready_idx on print_jobs(created_at,id) where status='ready' and auto_eligible;
create function claim_print_job(station_name text) returns setof print_jobs language plpgsql set search_path=public as $$ begin
 update print_jobs set status='review',error='Station acknowledgement missing; inspect printer before requeue' where status='claimed' and claimed_at<now()-interval '15 minutes';
 return query update print_jobs p set status='claimed',station=station_name,claim_token=gen_random_uuid(),claimed_at=now(),error=null where p.id=(select q.id from print_jobs q where q.status='ready' and q.auto_eligible and (q.kind='invoice' and exists(select 1 from invoices i where i.order_id=q.order_id) or q.kind='label' and exists(select 1 from shipments s where s.order_id=q.order_id and s.awb is not null and s.label_url is not null)) order by q.created_at,q.id for update skip locked limit 1) returning p.*;
end $$;
create function ack_print_job(jid bigint,tok uuid,station_name text,outcome text,reason text) returns boolean language plpgsql set search_path=public as $$ begin
 if outcome not in ('submitted','review') then raise exception 'Invalid outcome'; end if;
 update print_jobs set status=outcome,acknowledged_at=now(),error=case when outcome='review' then left(reason,200) else null end where id=jid and claim_token=tok and station=station_name and status='claimed';
 if found then return true; end if;
 return exists(select 1 from print_jobs where id=jid and claim_token=tok and station=station_name and status=outcome);
end $$;
create function requeue_print_job(jid bigint,actor_id uuid) returns boolean language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=actor_id) then raise exception 'Unauthorized'; end if;
 update print_jobs set status='ready',auto_eligible=true,claim_token=null,station=null,claimed_at=null,acknowledged_at=null,error=null where id=jid and (status='review' or (status='ready' and not auto_eligible));
 if not found then return false; end if;
 insert into automation_audit(actor,action) values(actor_id,'Print queue released after operator inspection: '||jid);return true;
end $$;
-- Customer invoice event: queued only after actual invoice issuance.
create function enqueue_customer_invoice() returns trigger language plpgsql set search_path=public as $$ begin
 insert into jobs(order_id,kind,status) values(new.order_id,'invoice_email','ready') on conflict do nothing; return new;
end $$;
create trigger customer_invoice_email after insert on invoices for each row execute function enqueue_customer_invoice();
revoke execute on function pause_unapproved_checkout(),snapshot_order_fees(),requeue_print_job(bigint,uuid),claim_print_job(text),ack_print_job(bigint,uuid,text,text,text),enqueue_customer_invoice() from public,anon,authenticated;
grant execute on function requeue_print_job(bigint,uuid),claim_print_job(text),ack_print_job(bigint,uuid,text,text,text) to service_role;

-- ===== 009_checkout_recovery.sql =====
alter table carts add column revision uuid not null default gen_random_uuid();
create function rotate_cart_revision() returns trigger language plpgsql set search_path=public as $$ begin if new.items is distinct from old.items then new.revision:=gen_random_uuid(); else new.revision:=old.revision; end if; return new; end $$;
create trigger cart_revision before update of items on carts for each row execute function rotate_cart_revision();
alter table orders add column checkout_cart_id uuid, add column checkout_cart_revision uuid, add column checkout_intent_hash text;
create unique index checkout_cart_revision_unique on orders(checkout_cart_id,checkout_cart_revision) where checkout_cart_id is not null;
-- One transaction: lock cart, replay existing identical intent, reserve stock, attach user, clear COD cart or queue gateway setup.
create function place_order_v2(rid uuid,cid uuid,rev uuid,ihash text,details jsonb,method text,expected_total bigint,customer_id uuid) returns jsonb language plpgsql set search_path=public as $$
declare c carts%rowtype; old_order orders%rowtype; result jsonb; oid uuid; begin
 if ihash !~ '^[a-f0-9]{64}$' then raise exception 'Invalid intent'; end if;
 select * into c from carts where id=cid for update;
 if not found then raise exception 'Cart unavailable'; end if;
 select * into old_order from orders where request_id=rid;
 if found then
  if old_order.checkout_cart_id is distinct from cid or old_order.checkout_cart_revision is distinct from rev or old_order.checkout_intent_hash is distinct from ihash then raise exception 'Request conflict'; end if;
  return jsonb_build_object('id',old_order.id,'total',old_order.total_paise);
 end if;
 select * into old_order from orders where checkout_cart_id=cid and checkout_cart_revision=rev;
 if found then
  if old_order.checkout_intent_hash is distinct from ihash then raise exception 'Checkout attempt already exists'; end if;
  return jsonb_build_object('id',old_order.id,'total',old_order.total_paise);
 end if;
 if c.revision<>rev then raise exception 'Cart changed'; end if;
 result:=place_order(rid,details,c.items,method,expected_total);oid:=(result->>'id')::uuid;
 update orders set checkout_cart_id=cid,checkout_cart_revision=rev,checkout_intent_hash=ihash,customer_user_id=customer_id where id=oid;
 if method='cod' then update carts set items='[]'::jsonb,updated_at=now() where id=cid and revision=rev;
 else insert into jobs(order_id,kind,status) values(oid,'gateway_setup','ready') on conflict do nothing;
 end if;
 return result;
end $$;
-- Clear only the exact purchased cart revision, not items added while payment was pending.
-- After capture, use a durable job to avoid reversing lock order (checkout holds cart then order).
create function queue_paid_cart_cleanup() returns trigger language plpgsql set search_path=public as $$ begin
 if new.payment_method='prepaid' and new.payment_status='paid' and old.payment_status is distinct from new.payment_status and new.checkout_cart_id is not null then insert into jobs(order_id,kind,status) values(new.id,'cart_cleanup','ready') on conflict do nothing; end if; return new;
end $$;
create trigger paid_cart_cleanup after update of payment_status on orders for each row execute function queue_paid_cart_cleanup();
create function clean_paid_cart(oid uuid) returns boolean language plpgsql set search_path=public as $$
declare o orders%rowtype; begin
 select * into o from orders where id=oid;
 if not found or o.payment_method<>'prepaid' or o.payment_status<>'paid' or o.checkout_cart_id is null then return false; end if;
 update carts set items='[]'::jsonb,updated_at=now() where id=o.checkout_cart_id and revision=o.checkout_cart_revision;
 update jobs set status='done',updated_at=now(),error=null where order_id=oid and kind='cart_cleanup';return true;
end $$;
revoke execute on function rotate_cart_revision(),place_order_v2(uuid,uuid,uuid,text,jsonb,text,bigint,uuid),queue_paid_cart_cleanup(),clean_paid_cart(uuid) from public,anon,authenticated;
grant execute on function place_order_v2(uuid,uuid,uuid,text,jsonb,text,bigint,uuid),clean_paid_cart(uuid) to service_role;

-- ===== 010_finance_returns.sql =====
create table payment_reconciliation(order_id uuid primary key references orders(id), payment_id text unique not null, captured_paise bigint not null check(captured_paise>=0), refunded_paise bigint not null check(refunded_paise>=0 and refunded_paise<=captured_paise), fee_paise bigint check(fee_paise>=0), tax_paise bigint check(tax_paise>=0), provider_status text not null, synced_at timestamptz not null default now());
create table finance_entries(id uuid primary key default gen_random_uuid(), order_id uuid references orders(id), kind text not null check(kind in ('cod_collection','cod_remittance','gateway_settlement','freight','cod_fee','rto_fee','expense','cod_refund')), amount_paise bigint not null check(amount_paise>0 and amount_paise<=100000000000), reference text not null check(length(reference) between 3 and 160), recorded_on date not null, note text not null default '', actor uuid not null references auth.users(id), created_at timestamptz not null default now(), unique(kind,reference));
create index finance_order_idx on finance_entries(order_id,kind);
create table return_requests(id uuid primary key default gen_random_uuid(), order_id uuid not null references orders(id), item_id uuid not null references order_items(id), quantity int not null check(quantity>0), reason text not null check(length(reason) between 3 and 1000), status text not null default 'requested' check(status in ('requested','approved','rejected','inspected','closed')), restocked_qty int not null default 0 check(restocked_qty>=0 and restocked_qty<=quantity), refund_paise bigint not null default 0 check(refund_paise>=0), requested_by uuid not null references auth.users(id), inspected_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index return_order_idx on return_requests(order_id,item_id);
create table refund_jobs(id uuid primary key default gen_random_uuid(), return_id uuid unique not null references return_requests(id), order_id uuid not null references orders(id), payment_id text not null, amount_paise bigint not null check(amount_paise>=100), status text not null default 'ready' check(status in ('ready','running','retry','pending','processed','review','failed')), provider_id text unique, attempts int not null default 0, next_attempt_at timestamptz not null default now(), updated_at timestamptz not null default now(), error text);
create index refund_queue_idx on refund_jobs(status,next_attempt_at);
create table commerce_audit(id bigint generated always as identity primary key, actor uuid references auth.users(id), order_id uuid references orders(id), action text not null, detail jsonb not null default '{}', created_at timestamptz not null default now());
alter table orders add column finance_checked_at timestamptz not null default '1970-01-01';
create index finance_rotation_idx on orders(finance_checked_at) where payment_method='prepaid' and gateway_payment_id is not null;
create function record_finance(oid uuid,k text,paise bigint,ref text,day date,memo text,who uuid) returns uuid language plpgsql set search_path=public as $$
declare o orders%rowtype; collected bigint; remitted bigint; refunded bigint; rid uuid; begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if day>(now() at time zone 'Asia/Kolkata')::date then raise exception 'Future record'; end if;
 if oid is not null then select * into o from orders where id=oid for update; if not found then raise exception 'Order missing'; end if; end if;
 if k<>'expense' and oid is null then raise exception 'Order required'; end if;
 if k in ('cod_collection','cod_remittance','cod_refund') then
  if o.payment_method<>'cod' or o.status<>'confirmed' then raise exception 'Not a confirmed COD order'; end if;
  select coalesce(sum(amount_paise) filter(where kind='cod_collection'),0),coalesce(sum(amount_paise) filter(where kind='cod_remittance'),0),coalesce(sum(amount_paise) filter(where kind='cod_refund'),0) into collected,remitted,refunded from finance_entries where order_id=oid;
  if (k='cod_collection' and collected+paise>o.total_paise) or (k='cod_remittance' and remitted+paise>collected) or (k='cod_refund' and refunded+paise>collected) then raise exception 'Amount exceeds recorded balance'; end if;
 elsif k='gateway_settlement' then
  if o.payment_method<>'prepaid' or o.payment_status<>'paid' then raise exception 'Not a captured payment'; end if;
  if paise+(select coalesce(sum(amount_paise),0) from finance_entries where order_id=oid and kind=k)>o.total_paise then raise exception 'Settlement exceeds order value'; end if;
 end if;
 insert into finance_entries(order_id,kind,amount_paise,reference,recorded_on,note,actor) values(oid,k,paise,trim(ref),day,left(memo,1000),who) returning id into rid;
 insert into commerce_audit(actor,order_id,action,detail) values(who,oid,'finance_recorded',jsonb_build_object('id',rid,'kind',k,'paise',paise));return rid;
end $$;
create function request_return(oid uuid,iid uuid,qty int,why text,who uuid) returns uuid language plpgsql set search_path=public as $$
declare o orders%rowtype; i order_items%rowtype; used int; rid uuid; begin
 select * into o from orders where id=oid for update;
 if not found or o.customer_user_id is distinct from who or who is null or o.status<>'confirmed' then raise exception 'Order not eligible';end if;
 select * into i from order_items where id=iid and order_id=oid;if not found then raise exception 'Item missing';end if;
 select coalesce(sum(quantity),0) into used from return_requests where item_id=iid and status<>'rejected';
 if qty<1 or qty>i.quantity-used then raise exception 'Quantity exceeds purchase';end if;
 insert into return_requests(order_id,item_id,quantity,reason,requested_by) values(oid,iid,qty,trim(why),who) returning id into rid;
 insert into commerce_audit(actor,order_id,action,detail) values(who,oid,'return_requested',jsonb_build_object('return_id',rid));return rid;
end $$;
create function manage_return(rid uuid,act text,restock int,refund bigint,who uuid) returns void language plpgsql set search_path=public as $$
declare r return_requests%rowtype; o orders%rowtype; i order_items%rowtype; begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into r from return_requests where id=rid for update;if not found then raise exception 'Return missing';end if;
 select * into o from orders where id=r.order_id for update;
 select * into i from order_items where id=r.item_id;
 if act in ('approve','reject') and r.status='requested' then
  update return_requests set status=case when act='approve' then 'approved' else 'rejected' end,updated_at=now() where id=rid;
 elsif act='inspect' and r.status='approved' then
  if restock is null or restock<0 or restock>r.quantity then raise exception 'Invalid stock quantity';end if;
  if restock>0 then update products set stock=stock+restock where id=i.product_id;end if;
  update return_requests set status='inspected',restocked_qty=restock,inspected_at=now(),updated_at=now() where id=rid;
 elsif act='refund' and r.status='inspected' then
  if o.payment_method<>'prepaid' or o.payment_status<>'paid' or o.gateway_payment_id is null then raise exception 'Use verified manual COD refund reconciliation';end if;
  if refund is null or refund<100 or refund>i.unit_paise*r.quantity or refund+(select coalesce(sum(amount_paise),0) from refund_jobs where order_id=o.id)>o.total_paise then raise exception 'Refund exceeds eligible amount';end if;
  insert into refund_jobs(return_id,order_id,payment_id,amount_paise) values(rid,o.id,o.gateway_payment_id,refund);
  update return_requests set refund_paise=refund,updated_at=now() where id=rid;
 elsif act='close' and r.status='inspected' then
  if exists(select 1 from refund_jobs where return_id=rid and status<>'processed') then raise exception 'Refund unresolved';end if;
  update return_requests set status='closed',updated_at=now() where id=rid;
 else raise exception 'Invalid transition';end if;
 insert into commerce_audit(actor,order_id,action,detail) values(who,o.id,'return_'||act,jsonb_build_object('return_id',rid,'restock',restock,'refund_paise',refund));
end $$;
create function claim_refund() returns setof refund_jobs language plpgsql set search_path=public as $$ begin
 update refund_jobs set status='review',error='Interrupted request: verify provider before replay',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 update refund_jobs set status='review',error='Automatic polling limit reached; verify provider refund',updated_at=now() where status in ('ready','retry','pending') and attempts>=12;
 return query update refund_jobs j set status='running',attempts=j.attempts+1,updated_at=now() where j.id=(select x.id from refund_jobs x where x.status in ('ready','retry','pending') and x.next_attempt_at<=now() and x.attempts<12 order by x.next_attempt_at,x.id for update skip locked limit 1) returning j.*;
end $$;
create function finish_refund(rid uuid,pid text,st text,err text) returns void language plpgsql set search_path=public as $$ begin
 if st not in ('pending','processed','review','failed','retry') then raise exception 'Invalid status';end if;
 update refund_jobs set status=st,provider_id=coalesce(pid,provider_id),error=err,updated_at=now(),next_attempt_at=now()+interval '5 minutes' where id=rid and status='running';
 if not found then raise exception 'Claim lost';end if;
end $$;
create function finance_totals() returns jsonb language sql stable set search_path=public as $$ select jsonb_build_object('cod_collection',coalesce(sum(amount_paise) filter(where kind='cod_collection'),0),'cod_remittance',coalesce(sum(amount_paise) filter(where kind='cod_remittance'),0),'gateway_settlement',coalesce(sum(amount_paise) filter(where kind='gateway_settlement'),0),'expenses',coalesce(sum(amount_paise) filter(where kind in ('freight','cod_fee','rto_fee','expense')),0),'cod_refund',coalesce(sum(amount_paise) filter(where kind='cod_refund'),0)) from finance_entries $$;
do $$ declare t text;begin foreach t in array array['payment_reconciliation','finance_entries','return_requests','refund_jobs','commerce_audit'] loop execute format('alter table %I enable row level security',t);execute format('revoke all on %I from public,anon,authenticated',t);execute format('grant all on %I to service_role',t);end loop;end $$;
grant usage,select on sequence commerce_audit_id_seq to service_role;
revoke execute on function record_finance(uuid,text,bigint,text,date,text,uuid),request_return(uuid,uuid,int,text,uuid),manage_return(uuid,text,int,bigint,uuid),claim_refund(),finish_refund(uuid,text,text,text),finance_totals() from public,anon,authenticated;
grant execute on function record_finance(uuid,text,bigint,text,date,text,uuid),request_return(uuid,uuid,int,text,uuid),manage_return(uuid,text,int,bigint,uuid),claim_refund(),finish_refund(uuid,text,text,text),finance_totals() to service_role;
create function recover_refund(rid uuid,pid text,st text,who uuid) returns void language plpgsql set search_path=public as $$
declare oid uuid;begin
 if not exists(select 1 from admins where user_id=who) or st not in ('pending','processed','failed') or pid !~ '^rfnd_[A-Za-z0-9]+$' then raise exception 'Invalid recovery';end if;
 update refund_jobs set provider_id=pid,status=st,attempts=0,error=case when st='failed' then 'Provider reported failure' end,updated_at=now(),next_attempt_at=now() where id=rid and status='review' and (provider_id is null or provider_id=pid) returning order_id into oid;
 if not found then raise exception 'Claim lost';end if;
 insert into commerce_audit(actor,order_id,action,detail) values(who,oid,'refund_reconciled',jsonb_build_object('job',rid,'provider_id',pid,'status',st));
end $$;
revoke execute on function recover_refund(uuid,text,text,uuid) from public,anon,authenticated;grant execute on function recover_refund(uuid,text,text,uuid) to service_role;

-- ===== 011_tracking_notifications.sql =====
alter table shipments add column delivery_status text not null default 'unknown',add column delivery_code int,add column delivery_description text,add column tracking_checked_at timestamptz not null default '1970-01-01';
create index shipments_tracking_due on shipments(tracking_checked_at) where awb is not null;
create table shipment_status_events(id bigint generated always as identity primary key,order_id uuid not null references shipments(order_id),status text not null,code int,description text,observed_at timestamptz not null default now());
alter table shipment_status_events enable row level security;revoke all on shipment_status_events from public,anon,authenticated;grant all on shipment_status_events to service_role;grant usage,select on sequence shipment_status_events_id_seq to service_role;
alter table owner_alerts drop constraint owner_alerts_kind_check;
alter table owner_alerts add constraint owner_alerts_kind_check check(kind in ('confirmed','invoice','awb','label','shipped','out_for_delivery','delivered','rto_initiated','rto_delivered','delivery_exception'));
-- Atomic change history and persistent first-occurrence notifications. No COD collection or stock movement is inferred from tracking.
create function save_tracking(oid uuid,expected_awb text,st text,code int,description text,raw jsonb) returns void language plpgsql set search_path=public as $$
declare s shipments%rowtype; o orders%rowtype; event_kind text;begin
 select * into s from shipments where order_id=oid for update;if not found or s.awb is distinct from expected_awb then raise exception 'Shipment mismatch';end if;
 if st not in ('unknown','shipped','delivered','cancelled','rto_initiated','rto_delivered','lost','pickup_exception','pickup_rescheduled','cancellation_requested','out_for_delivery','in_transit','out_for_pickup','undelivered','delayed','partial_delivery','destroyed','damaged','pickup_booked','misrouted','rto_exception','picked_up','rto_in_transit','qc_failed') then raise exception 'Invalid tracking status';end if;
 -- Never overwrite a recognized status with an unknown response. Terminal statuses are retained for manual review on conflict.
 if st='unknown' or (s.delivery_status in ('delivered','rto_delivered','cancelled','lost','destroyed') and s.delivery_status<>st) then
  update shipments set tracking=raw,tracking_checked_at=now(),updated_at=now() where order_id=oid;
  if st<>'unknown' and s.delivery_status<>st then insert into shipment_status_events(order_id,status,code,description) values(oid,'conflict',code,left(description,180));end if;
  return;
 end if;
 update shipments set delivery_status=st,delivery_code=code,delivery_description=left(description,180),tracking=raw,tracking_checked_at=now(),updated_at=now() where order_id=oid;
 if s.delivery_status=st then return;end if;
 insert into shipment_status_events(order_id,status,code,description) values(oid,st,code,left(description,180));
 select * into o from orders where id=oid;
 event_kind:=case when st in ('shipped','picked_up','in_transit') then 'shipped' when st in ('out_for_delivery','delivered','rto_initiated','rto_delivered') then st when st in ('lost','damaged','destroyed','undelivered','pickup_exception','misrouted','rto_exception','partial_delivery','qc_failed') then 'delivery_exception' end;
 if event_kind is not null then
  insert into owner_alerts(order_id,kind,payload) values(oid,event_kind,jsonb_build_object('awb',s.awb,'courier',s.courier,'status',st,'description',left(description,180))) on conflict do nothing;
  if event_kind in ('shipped','out_for_delivery','delivered','rto_initiated','rto_delivered') and o.status='confirmed' then insert into jobs(order_id,kind,status) values(oid,'tracking_mail_'||event_kind,'ready') on conflict do nothing;end if;
 end if;
end $$;
create function claim_tracking_mail() returns setof jobs language plpgsql set search_path=public as $$ begin
 update jobs set status='review',error='Interrupted tracking notification; verify provider before retry',updated_at=now() where kind like 'tracking_mail_%' and status='running' and updated_at<now()-interval '5 minutes';
 return query update jobs j set status='running',attempts=j.attempts+1,updated_at=now() where j.id=(select x.id from jobs x where x.kind in ('tracking_mail_shipped','tracking_mail_out_for_delivery','tracking_mail_delivered','tracking_mail_rto_initiated','tracking_mail_rto_delivered') and x.status in ('ready','retry') and x.next_attempt_at<=now() and x.attempts<3 order by x.next_attempt_at,x.id for update skip locked limit 1) returning j.*;
end $$;
revoke execute on function save_tracking(uuid,text,text,int,text,jsonb),claim_tracking_mail() from public,anon,authenticated;
grant execute on function save_tracking(uuid,text,text,int,text,jsonb),claim_tracking_mail() to service_role;

-- ===== 012_pickup_manifest.sql =====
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

-- ===== 013_catalogue_fulfillment.sql =====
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

-- ===== 014_live_customer_media.sql =====
-- Public read is intentionally limited to catalogue media, not invoices or customer uploads.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('catalogue-media','catalogue-media',true,4194304,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
-- No public write policies. All uploads pass through the server's administrator check.
create or replace function public.append_product_image(pid uuid,image_url text) returns boolean language plpgsql set search_path=public as $$
begin
 if length(image_url)>1500 or image_url !~ '^https://[^/]+/storage/v1/object/public/catalogue-media/products/' then raise exception 'Invalid image URL'; end if;
 update products set gallery=array_append(coalesce(gallery,array[]::text[]),image_url) where id=pid and cardinality(coalesce(gallery,array[]::text[]))<8;
 return found;
end $$;
revoke execute on function public.append_product_image(uuid,text) from public,anon,authenticated;
grant execute on function public.append_product_image(uuid,text) to service_role;
create index if not exists orders_guest_lookup_idx on public.orders(checkout_cart_id,created_at desc) where customer_user_id is null;

-- ===== 015_launch_readiness.sql =====
-- Explicit grants: new projects may not automatically expose public tables to service_role.
grant select, insert, update, delete on table public.admins, public.products, public.orders, public.order_items, public.jobs, public.delivery_zones, public.carts, public.order_documents, public.payment_events, public.commerce_settings, public.shipments, public.shipment_packages, public.billing_settings, public.invoice_counters, public.invoices, public.print_jobs, public.payment_reviews, public.operation_signals, public.storefront_content, public.stock_adjustments, public.product_reviews, public.automation_settings, public.fulfillment_approvals, public.automation_runs, public.automation_audit, public.billing_destinations, public.owner_alerts, public.payment_reconciliation, public.finance_entries, public.return_requests, public.refund_jobs, public.commerce_audit, public.shipment_status_events, public.operations_lane, public.fulfillment_rules, public.fulfillment_checks to service_role;
grant usage, select on sequence public.order_documents_id_seq, public.print_jobs_id_seq, public.operation_signals_id_seq, public.stock_adjustments_id_seq, public.automation_audit_id_seq, public.commerce_audit_id_seq, public.shipment_status_events_id_seq to service_role;
-- Keep browser access strictly to the public catalogue, storefront content and admin-only signals.
revoke insert, update, delete, truncate, references, trigger on public.products, public.storefront_content, public.operation_signals from anon, authenticated;
grant select on public.products to anon, authenticated;
grant select on public.operation_signals to authenticated;

alter table public.commerce_settings add column require_billing_destination boolean not null default false;
create function public.guard_order_destination() returns trigger language plpgsql set search_path=public as $$
begin
 if exists(select 1 from commerce_settings where id and require_billing_destination) and not exists(select 1 from billing_destinations b where b.pincode=new.pincode and lower(trim(b.state_name))=lower(trim(new.state))) then
   raise exception 'Approved billing destination required';
 end if;
 return new;
end $$;
create trigger enforce_order_destination before insert on public.orders for each row execute function public.guard_order_destination();

-- Insert-only, all-or-nothing import of approved shipping zones and matching GST state maps.
create function public.import_delivery_policy(rows jsonb, actor uuid) returns integer language plpgsql set search_path=public as $$
declare r record; n integer:=0;
begin
 if not exists(select 1 from admins where user_id=actor) then raise exception 'Unauthorized'; end if;
 if jsonb_typeof(rows) is distinct from 'array' or jsonb_array_length(rows) not between 1 and 500 then raise exception 'Invalid batch'; end if;
 lock table delivery_zones, billing_destinations in share row exclusive mode;
 for r in select * from jsonb_to_recordset(rows) as x(pincode text,state_name text,state_code text,shipping_paise integer,cod_paise integer,cod_enabled boolean) loop
  if r.pincode is null or r.pincode !~ '^[1-9][0-9]{5}$' or r.state_name is null or length(trim(r.state_name)) not between 2 and 100 or r.state_code is null or r.state_code !~ '^[0-9]{2}$' or r.shipping_paise is null or r.shipping_paise not between 0 and 10000000 or r.cod_paise is null or r.cod_paise not between 0 and 10000000 or r.cod_enabled is null then raise exception 'Invalid delivery row'; end if;
  if exists(select 1 from delivery_zones where pincode=r.pincode) or exists(select 1 from billing_destinations where pincode=r.pincode) then raise exception 'Existing pincode; review individually'; end if;
  insert into delivery_zones(pincode,shipping_paise,cod_paise,cod_enabled,active) values(r.pincode,r.shipping_paise,r.cod_paise,r.cod_enabled,true);
  insert into billing_destinations(pincode,state_name,state_code,approved_by) values(r.pincode,trim(r.state_name),r.state_code,actor);
  n:=n+1;
 end loop;
 insert into automation_audit(actor,action) values(actor,'Approved delivery and billing policy import: '||n::text||' rows');
 return n;
end $$;
-- One database read for a consistent launch checklist, with no customer information.
create function public.launch_readiness() returns jsonb language sql stable set search_path=public as $$
 select jsonb_build_object(
  'administrators',(select count(*) from admins),
  'published_products',(select count(*) from products where active),
  'sellable_products',(select count(*) from products where active and stock>0 and price_paise>0),
  'products_missing_hsn',(select count(*) from products where active and (hsn is null or hsn !~ '^[0-9]{4,8}$')),
  'active_zones',(select count(*) from delivery_zones where active),
  'cod_zones',(select count(*) from delivery_zones where active and cod_enabled),
  'unmapped_zones',(select count(*) from delivery_zones z where z.active and not exists(select 1 from billing_destinations b where b.pincode=z.pincode)),
  'checkout_enabled',coalesce((select enabled and pricing_approved from commerce_settings where id),false),
  'prepaid_enabled',coalesce((select prepaid_enabled from commerce_settings where id),false),
  'destination_guard',coalesce((select require_billing_destination from commerce_settings where id),false),
  'billing_approved',coalesce((select approved and fee_policy_approved from billing_settings where id),false),
  'automation_enabled',coalesce((select enabled from automation_settings where id),false),
  'auto_invoice',coalesce((select enabled and auto_invoice from automation_settings where id),false),
  'auto_shipment',coalesce((select enabled and auto_shipment from automation_settings where id),false),
  'package_profiles',(select count(*) from fulfillment_rules where enabled),
  'last_worker_finished',(select max(finished_at) from automation_runs where status in ('done','attention')),
  'last_worker_status',(select status from automation_runs order by started_at desc limit 1),
  'jobs_review',(select count(*) from jobs where status='review'),
  'owner_alerts_review',(select count(*) from owner_alerts where status='review'),
  'print_jobs_waiting',(select count(*) from print_jobs where status='ready'),
  'media_bucket',(select exists(select 1 from storage.buckets where id='catalogue-media' and public))
 );
$$;
-- storage lookup is performed by the service role; keep the function invoker-security.
revoke execute on function public.guard_order_destination(),public.import_delivery_policy(jsonb,uuid),public.launch_readiness() from public,anon,authenticated;
grant execute on function public.import_delivery_policy(jsonb,uuid),public.launch_readiness() to service_role;

-- ===== 016_control_centre.sql =====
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

-- ===== 017_runtime_setup.sql =====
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

-- ===== 018_live_sync.sql =====
-- Public invalidation events contain no order, customer, inventory quantity or payment payload.
create table public.catalogue_signals(id uuid primary key default gen_random_uuid(), created_at timestamptz not null default now());
alter table public.catalogue_signals enable row level security;
revoke all on public.catalogue_signals from public,anon,authenticated;
grant select on public.catalogue_signals to anon,authenticated;
grant select,insert,delete on public.catalogue_signals to service_role;
create policy catalogue_signal_read on public.catalogue_signals for select to anon,authenticated using (true);
create index catalogue_signals_age on public.catalogue_signals(created_at);
create function public.signal_catalogue() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into public.catalogue_signals default values; return null; end $$;
revoke execute on function public.signal_catalogue() from public,anon,authenticated;
create trigger catalogue_live_signal after insert or update or delete on public.products for each statement execute function public.signal_catalogue();
create trigger reviews_live_signal after insert or update or delete on public.product_reviews for each statement execute function public.signal_catalogue();
create trigger content_live_signal after insert or update or delete on public.storefront_content for each statement execute function public.signal_catalogue();
alter publication supabase_realtime add table public.catalogue_signals;
-- Expand the existing administrator-only stream, never expose business tables to anonymous clients.
do $$ declare t text; begin foreach t in array array['jobs','invoices','payment_reviews','owner_alerts','payment_reconciliation','finance_entries','refund_jobs','return_requests','product_reviews','storefront_content','automation_settings','fulfillment_approvals','automation_runs','shipment_packages'] loop
 if to_regclass('public.'||t) is not null then execute format('create trigger pt_live_signal after insert or update or delete on public.%I for each statement execute function public.signal_operation()',t); end if;
end loop; end $$;
-- Account cart identity is kept server-side, not in a cookie or browser storage.
create table public.customer_carts(user_id uuid primary key references auth.users(id) on delete cascade,cart_id uuid not null unique references public.carts(id));
alter table public.customer_carts enable row level security;
revoke all on public.customer_carts from public,anon,authenticated;
grant select,insert on public.customer_carts to service_role;
create function public.account_cart(uid uuid) returns uuid language plpgsql set search_path=public as $$
declare cid uuid; begin
 if uid is null then raise exception 'Missing customer'; end if;
 perform pg_advisory_xact_lock(hashtextextended(uid::text,872018));
 select cart_id into cid from public.customer_carts where user_id=uid;
 if found then return cid; end if;
 cid:=gen_random_uuid(); insert into public.carts(id) values(cid);
 insert into public.customer_carts(user_id,cart_id) values(uid,cid); return cid;
end $$;
revoke execute on function public.account_cart(uuid) from public,anon,authenticated;
grant execute on function public.account_cart(uuid) to service_role;
-- Authenticated customer invalidation stream: only the owning user can read their signals.
create table public.customer_sync_signals(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,topic text not null,created_at timestamptz not null default now());
alter table public.customer_sync_signals enable row level security;
revoke all on public.customer_sync_signals from public,anon,authenticated;
grant select on public.customer_sync_signals to authenticated;
grant select,insert,delete on public.customer_sync_signals to service_role;
create policy customer_signal_read on public.customer_sync_signals for select to authenticated using (user_id=(select auth.uid()));
create index customer_signal_owner on public.customer_sync_signals(user_id,created_at);
create index customer_signal_age on public.customer_sync_signals(created_at);
alter publication supabase_realtime add table public.customer_sync_signals;
create function public.signal_customer() returns trigger language plpgsql security definer set search_path=public as $$
declare uid uuid; begin
 if TG_TABLE_NAME='carts' then
  if new.items is not distinct from old.items then return new; end if;
  select user_id into uid from public.customer_carts where cart_id=new.id;
 elsif TG_TABLE_NAME='orders' then uid:=new.customer_user_id;
 else select customer_user_id into uid from public.orders where id=new.order_id;
 end if;
 if uid is not null then insert into public.customer_sync_signals(user_id,topic) values(uid,TG_TABLE_NAME); end if; return new;
end $$;
revoke execute on function public.signal_customer() from public,anon,authenticated;
create trigger cart_customer_signal after update of items on public.carts for each row execute function public.signal_customer();
create trigger order_customer_signal after insert or update on public.orders for each row execute function public.signal_customer();
create trigger shipment_customer_signal after insert or update on public.shipments for each row execute function public.signal_customer();
create trigger invoice_customer_signal after insert on public.invoices for each row execute function public.signal_customer();
-- Atomic compare-and-swap. The existing revision trigger generates a new revision on change.
create function public.save_cart_revision(cid uuid, expected uuid, next_items jsonb) returns jsonb language plpgsql set search_path=public as $$
declare c public.carts%rowtype; i record; available integer; begin
 if cid is null or expected is null or next_items is null or jsonb_typeof(next_items)<>'array' or jsonb_array_length(next_items)>100 then raise exception 'Invalid cart'; end if;
 if exists(select 1 from jsonb_to_recordset(next_items) as x(id uuid,quantity integer) where id is null or quantity is null or quantity not between 1 and 100) or (select count(distinct id) from jsonb_to_recordset(next_items) as x(id uuid,quantity integer))<>jsonb_array_length(next_items) then raise exception 'Invalid cart items'; end if;
 -- Ensure first concurrent mutations serialize even before a cart row exists.
 insert into public.carts(id) values(cid) on conflict do nothing;
 select * into c from public.carts where id=cid for update;
 if c.revision<>expected then return jsonb_build_object('conflict',true,'items',c.items,'revision',c.revision); end if;
 for i in select x.id,x.quantity from jsonb_to_recordset(next_items) as x(id uuid,quantity integer) where x.quantity>coalesce((select old.quantity from jsonb_to_recordset(c.items) as old(id uuid,quantity integer) where old.id=x.id),0) loop
  select stock into available from public.products where id=i.id and active;
  if not found or available<i.quantity then return jsonb_build_object('conflict',true,'items',c.items,'revision',c.revision,'reason','Stock changed'); end if;
 end loop;
 update public.carts set items=next_items,updated_at=now() where id=cid returning * into c;
 return jsonb_build_object('conflict',false,'items',c.items,'revision',c.revision);
end $$;
revoke execute on function public.save_cart_revision(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.save_cart_revision(uuid,uuid,jsonb) to service_role;
-- Bounded retention for invalidation signals only, no business data deletion.
create function public.prune_live_signals() returns void language sql set search_path=public as $$
 delete from public.customer_sync_signals where created_at<now()-interval '2 days';
 delete from public.catalogue_signals where created_at<now()-interval '2 days';
 delete from public.operation_signals where created_at<now()-interval '2 days';
$$;
revoke execute on function public.prune_live_signals() from public,anon,authenticated;
grant execute on function public.prune_live_signals() to service_role;

-- ===== 019_brand_motion.sql =====
-- Approved public marketing media only. Existing RLS and catalogue invalidation apply.
alter table public.storefront_content add column hero_video_url text not null default '' check (char_length(hero_video_url)<=1500 and (hero_video_url='' or hero_video_url ~ '^https://'));
alter table public.storefront_content add column hero_poster_url text not null default '' check (char_length(hero_poster_url)<=1500 and (hero_poster_url='' or hero_poster_url ~ '^https://'));

-- ===== 020_campaigns_rankings.sql =====
-- Marketing content is administered server-side, never persisted in browser storage.
create table public.storefront_campaigns(
 id uuid primary key default gen_random_uuid(), title text not null check(length(title) between 1 and 100),
 subtitle text not null default '' check(length(subtitle)<=240), image_url text not null default '' check(length(image_url)<=1500 and (image_url='' or image_url ~ '^https://')),
 video_url text not null default '' check(length(video_url)<=1500 and (video_url='' or video_url ~ '^https://')),
 category text not null default '' check(length(category)<=120), product_id uuid references public.products(id),
 starts_at timestamptz, ends_at timestamptz, enabled boolean not null default false, priority integer not null default 0 check(priority between 0 and 100),
 check(starts_at is null or ends_at is null or ends_at>starts_at),check(product_id is null or category='')
);
create table public.category_artwork(category text primary key check(length(category) between 1 and 120), image_url text not null check(length(image_url)<=1500 and image_url ~ '^https://'));
alter table public.storefront_campaigns enable row level security;
alter table public.category_artwork enable row level security;
revoke all on public.storefront_campaigns,public.category_artwork from public,anon,authenticated;
grant select,insert,update,delete on public.storefront_campaigns,public.category_artwork to service_role;
create trigger campaigns_catalogue_signal after insert or update or delete on public.storefront_campaigns for each statement execute function public.signal_catalogue();
create trigger artwork_catalogue_signal after insert or update or delete on public.category_artwork for each statement execute function public.signal_catalogue();
-- Rank gross delivered units, not clicks, pending orders, or fabricated sales. A COD delivery is not proof of remittance.
create index if not exists delivered_event_rank_idx on public.shipment_status_events(order_id,observed_at) where status='delivered';
create function public.storefront_rankings() returns jsonb language sql stable set search_path=public as $$
 with delivered as (select s.order_id,min(e.observed_at) as delivered_at from shipments s join orders o on o.id=s.order_id left join shipment_status_events e on e.order_id=s.order_id and e.status='delivered' where s.delivery_status='delivered' and o.status='confirmed' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid')) group by s.order_id),
 totals as (select i.product_id,sum(i.quantity) as all_units,coalesce(sum(i.quantity) filter(where d.delivered_at>=now()-interval '7 days'),0) as recent_units from delivered d join order_items i on i.order_id=d.order_id join products p on p.id=i.product_id and p.active and p.stock>0 group by i.product_id),
 best as (select product_id,all_units from totals where all_units>0 order by all_units desc,product_id limit 8),
 recent as (select product_id,recent_units from totals where recent_units>0 order by recent_units desc,product_id limit 8)
 select jsonb_build_object('best',coalesce((select jsonb_agg(product_id order by all_units desc,product_id) from best),'[]'::jsonb),'trending',coalesce((select jsonb_agg(product_id order by recent_units desc,product_id) from recent),'[]'::jsonb));
$$;
revoke execute on function public.storefront_rankings() from public,anon,authenticated;
grant execute on function public.storefront_rankings() to service_role;
-- Delivery changes invalidate public rankings without exposing order information.
create trigger shipment_rank_signal after update of delivery_status on public.shipments for each statement execute function public.signal_catalogue();

-- ===== 021_customer_content.sql =====
create table public.customer_wishlist(user_id uuid not null references auth.users(id) on delete cascade,product_id uuid not null references public.products(id) on delete cascade,created_at timestamptz not null default now(),primary key(user_id,product_id));
create table public.customer_addresses(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,label text not null check(length(label) between 1 and 60),name text not null check(length(name) between 2 and 120),mobile text not null check(mobile ~ '^[6-9][0-9]{9}$'),address text not null check(length(address) between 8 and 500),city text not null check(length(city) between 2 and 100),state text not null check(length(state) between 2 and 100),pincode text not null check(pincode ~ '^[1-9][0-9]{5}$'),created_at timestamptz not null default now());
create index customer_addresses_owner on public.customer_addresses(user_id,created_at);
create table public.business_pages(slug text primary key check(slug in ('about','contact','faq','shipping','returns','privacy','terms')),title text not null check(length(title) between 1 and 120),body text not null check(length(body) between 1 and 30000),published boolean not null default false,updated_at timestamptz not null default now());
create table public.newsletter_subscriptions(user_id uuid primary key references auth.users(id) on delete cascade,email text not null check(length(email)<=200),consented_at timestamptz not null default now(),active boolean not null default true);
create table public.customer_content_audit(id bigint generated always as identity primary key,actor_id uuid not null references auth.users(id),action text not null,subject text not null,created_at timestamptz not null default now());
create index customer_orders_email_idx on public.orders(lower(email),created_at desc);
do $$ declare t text; begin foreach t in array array['customer_wishlist','customer_addresses','business_pages','newsletter_subscriptions','customer_content_audit'] loop execute format('alter table public.%I enable row level security',t); execute format('revoke all on public.%I from public,anon,authenticated',t); execute format('grant select,insert,update,delete on public.%I to service_role',t); end loop; end $$;
grant usage,select on sequence public.customer_content_audit_id_seq to service_role;
create function public.signal_customer_preference() returns trigger language plpgsql security definer set search_path=public as $$ begin insert into public.customer_sync_signals(user_id,topic) values(case when TG_OP='DELETE' then old.user_id else new.user_id end,TG_TABLE_NAME);return null;end $$;
revoke execute on function public.signal_customer_preference() from public,anon,authenticated;
create trigger wishlist_sync after insert or delete on public.customer_wishlist for each row execute function public.signal_customer_preference();
create trigger addresses_sync after insert or update or delete on public.customer_addresses for each row execute function public.signal_customer_preference();
create trigger business_pages_sync after insert or update or delete on public.business_pages for each statement execute function public.signal_catalogue();
create function public.save_customer_address(uid uuid,aid uuid,fields jsonb) returns uuid language plpgsql set search_path=public as $$ declare result uuid; begin
 if uid is null then raise exception 'Unauthorized';end if;
 perform pg_advisory_xact_lock(hashtextextended(uid::text,872021));
 if aid is null then
 if (select count(*) from customer_addresses where user_id=uid)>=20 then raise exception 'Address limit reached';end if;
 insert into customer_addresses(user_id,label,name,mobile,address,city,state,pincode) values(uid,fields->>'label',fields->>'name',fields->>'mobile',fields->>'address',fields->>'city',fields->>'state',fields->>'pincode') returning id into result;
 else update customer_addresses set label=fields->>'label',name=fields->>'name',mobile=fields->>'mobile',address=fields->>'address',city=fields->>'city',state=fields->>'state',pincode=fields->>'pincode' where id=aid and user_id=uid returning id into result; if not found then raise exception 'Address unavailable';end if;end if;
 return result;end $$;
revoke execute on function public.save_customer_address(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.save_customer_address(uuid,uuid,jsonb) to service_role;
create function public.save_business_page(actor uuid,pslug text,ptitle text,pbody text,visible boolean) returns void language plpgsql set search_path=public as $$ begin if not exists(select 1 from admins where user_id=actor) then raise exception 'Unauthorized';end if;insert into business_pages(slug,title,body,published) values(pslug,ptitle,pbody,visible) on conflict(slug) do update set title=excluded.title,body=excluded.body,published=excluded.published,updated_at=now();insert into customer_content_audit(actor_id,action,subject) values(actor,'save_business_page',pslug);end $$;
revoke execute on function public.save_business_page(uuid,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.save_business_page(uuid,text,text,text,boolean) to service_role;
create function public.workspace_sales_metrics() returns jsonb language sql stable set search_path=public as $$
 with days as (select generate_series((now() at time zone 'Asia/Kolkata')::date-13,(now() at time zone 'Asia/Kolkata')::date,interval '1 day')::date as day),series as (select d.day,coalesce(sum(o.total_paise) filter(where o.status='confirmed'),0) as value,count(o.id) as orders from days d left join orders o on (o.created_at at time zone 'Asia/Kolkata')::date=d.day group by d.day), delivered as (select distinct order_id from shipments where delivery_status='delivered'), totals as (select count(*) as all_orders,count(*) filter(where status='cancelled') as cancelled,count(*) filter(where status='pending') as pending,coalesce(sum(total_paise) filter(where status='confirmed'),0) as confirmed_value,coalesce(round(avg(total_paise) filter(where status='confirmed')),0) as avg_order,count(distinct coalesce(customer_user_id::text,lower(email))) as customers from orders)
 select to_jsonb(totals)||jsonb_build_object('delivered',(select count(*) from delivered),'series',(select jsonb_agg(to_jsonb(series) order by day) from series)) from totals;
$$;
revoke execute on function public.workspace_sales_metrics() from public,anon,authenticated;
grant execute on function public.workspace_sales_metrics() to service_role;

-- ===== 022_product_experience.sql =====
alter table public.products add column reference_mrp_paise bigint check(reference_mrp_paise between 1 and 100000000), add column subcategory text not null default '' check(length(subcategory)<=100), add column specifications jsonb not null default '[]'::jsonb check(jsonb_typeof(specifications)='array' and jsonb_array_length(specifications)<=30), add column variant_group text not null default '' check(length(variant_group)<=100), add column variant_label text not null default '' check(length(variant_label)<=100), add column product_video_url text not null default '' check(length(product_video_url)<=2048 and (product_video_url='' or product_video_url ~ '^https://'));
alter table public.products add constraint product_variant_pair check((variant_group='' and variant_label='') or (variant_group<>'' and variant_label<>''));
create unique index product_variant_unique on public.products(lower(variant_group),lower(variant_label)) where variant_group<>'';

-- ===== 023_transactional_coupons.sql =====
create table public.coupons(code text primary key check(code ~ '^[A-Z0-9][A-Z0-9_-]{2,31}$'), discount_bps integer not null check(discount_bps between 100 and 9000), minimum_paise bigint not null default 0 check(minimum_paise>=0), max_uses integer check(max_uses>0), starts_at timestamptz not null, ends_at timestamptz not null, enabled boolean not null default false, check(ends_at>starts_at));
alter table public.orders add column coupon_code text references public.coupons(code), add column discount_paise bigint not null default 0 check(discount_paise>=0);
alter table public.order_items add column original_unit_paise bigint check(original_unit_paise>=unit_paise);
create index coupon_uses_idx on public.orders(coupon_code) where status<>'cancelled';
alter table public.coupons enable row level security;
revoke all on public.coupons from public,anon,authenticated;
grant select,insert,update on public.coupons to service_role;
create function public.validate_coupon(coupon_input text) returns integer language plpgsql set search_path=public as $$
declare c coupons%rowtype; begin
 select * into c from coupons where code=coupon_input;
 if not found or not c.enabled or now()<c.starts_at or now()>=c.ends_at or (c.max_uses is not null and (select count(*) from orders where coupon_code=c.code and status<>'cancelled')>=c.max_uses) then raise exception 'Coupon unavailable'; end if;
 return c.discount_bps;
end $$;
create or replace function public.place_order(rid uuid, details jsonb, items jsonb, method text, expected_total bigint) returns jsonb language plpgsql set search_path=public as $$
declare p products%rowtype; z delivery_zones%rowtype; cfg commerce_settings%rowtype; it record; oid uuid; subtotal bigint:=0; taxes bigint:=0; total bigint; fee bigint; existing orders%rowtype; c coupons%rowtype; coupon_input text; unit_net bigint; original_subtotal bigint:=0;
begin
 perform pg_advisory_xact_lock(hashtextextended(rid::text,0));
 select * into existing from orders where request_id=rid; if found then raise exception 'Request already used'; end if;
 select * into cfg from commerce_settings where id; if not cfg.enabled or not cfg.pricing_approved then raise exception 'Checkout disabled'; end if;
 if method not in ('cod','prepaid') or (method='prepaid' and not cfg.prepaid_enabled) then raise exception 'Payment unavailable'; end if;
 select * into z from delivery_zones where pincode=details->>'pincode' and active; if not found or (method='cod' and not z.cod_enabled) then raise exception 'Delivery unavailable'; end if;
 if jsonb_typeof(items)<>'array' or jsonb_array_length(items) not between 1 and 100 then raise exception 'Invalid cart'; end if;
 coupon_input:=upper(trim(coalesce(details->>'coupon','')));
 if coupon_input<>'' then select * into c from coupons where coupons.code=coupon_input for update; if not found then raise exception 'Coupon unavailable'; end if; perform validate_coupon(c.code); end if;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status,expires_at) values(rid,details->>'name',details->>'email',details->>'mobile',details->>'address',details->>'pincode',details->>'city',details->>'state',0,method,'unpaid','pending',case when method='prepaid' then now()+interval '30 minutes' end) returning id into oid;
 for it in select * from jsonb_to_recordset(items) as x(id uuid,quantity integer) order by id loop
  select * into p from products where id=it.id and active for update;
  if not found or it.quantity is null or it.quantity not between 1 and 100 or p.stock<it.quantity then raise exception 'Stock unavailable'; end if;
  unit_net:=p.price_paise-case when c.code is not null then (p.price_paise*c.discount_bps)/10000 else 0 end;
  original_subtotal:=original_subtotal+p.price_paise*it.quantity;
  update products set stock=stock-it.quantity where id=p.id;
  insert into order_items(order_id,product_id,name,sku,quantity,unit_paise,tax_paise,original_unit_paise) values(oid,p.id,p.name,p.sku,it.quantity,unit_net,round(unit_net::numeric*it.quantity*p.gst_bps/(10000+p.gst_bps)),p.price_paise);
  subtotal:=subtotal+unit_net*it.quantity; taxes:=taxes+round(unit_net::numeric*it.quantity*p.gst_bps/(10000+p.gst_bps));
 end loop;
 if c.code is not null and (original_subtotal<c.minimum_paise or original_subtotal=subtotal) then raise exception 'Coupon minimum or discount not met'; end if;
 fee:=case when method='cod' then z.cod_paise else 0 end; total:=subtotal+z.shipping_paise+fee;
 if total<>expected_total or total<=0 then raise exception 'Price changed'; end if;
 update orders set coupon_code=c.code,discount_paise=original_subtotal-subtotal,total_paise=total,subtotal_paise=subtotal,tax_paise=taxes,shipping_paise=z.shipping_paise,cod_paise=fee,status=case when method='cod' then 'confirmed' else 'pending' end,confirmed_at=case when method='cod' then now() end where id=oid;
 if method='cod' then perform confirm_documents(oid); end if;
 return jsonb_build_object('id',oid,'total',total);
end $$;
revoke execute on function public.validate_coupon(text),public.place_order(uuid,jsonb,jsonb,text,bigint) from public,anon,authenticated;
grant execute on function public.validate_coupon(text),public.place_order(uuid,jsonb,jsonb,text,bigint) to service_role;

-- ===== 024_bank_matching.sql =====
create table public.bank_statement_lines(id uuid primary key default gen_random_uuid(),bank_account text not null check(length(bank_account) between 1 and 80),reference text not null check(length(reference) between 3 and 160),booked_on date not null,amount_paise bigint not null check(amount_paise between 1 and 100000000000),direction text not null check(direction in ('credit','debit')),matched_entry uuid unique references public.finance_entries(id),status text not null default 'unmatched' check(status in ('unmatched','ambiguous','matched')),created_at timestamptz not null default now(),last_checked_at timestamptz not null default '1970-01-01',unique(bank_account,reference));
alter table public.bank_statement_lines enable row level security;
revoke all on public.bank_statement_lines from public,anon,authenticated;
grant select,insert,update on public.bank_statement_lines to service_role;
create function public.import_bank_lines(lines jsonb,who uuid) returns integer language plpgsql set search_path=public as $$
declare r record; existing bank_statement_lines%rowtype; count_added integer:=0; begin
 if not exists(select 1 from admins where user_id=who) or jsonb_typeof(lines)<>'array' or jsonb_array_length(lines) not between 1 and 500 then raise exception 'Invalid import'; end if;
 for r in select * from jsonb_to_recordset(lines) as x(bank_account text,reference text,booked_on date,amount_paise bigint,direction text) order by bank_account,reference loop
  if r.booked_on>(now() at time zone 'Asia/Kolkata')::date then raise exception 'Future bank entry'; end if;
  insert into bank_statement_lines(bank_account,reference,booked_on,amount_paise,direction) values(r.bank_account,r.reference,r.booked_on,r.amount_paise,r.direction) on conflict(bank_account,reference) do nothing;
  if found then count_added:=count_added+1; else
   select * into existing from bank_statement_lines where bank_account=r.bank_account and reference=r.reference;
   if (existing.booked_on,existing.amount_paise,existing.direction) is distinct from (r.booked_on,r.amount_paise,r.direction) then raise exception 'Statement reference conflict'; end if;
  end if;
 end loop;
 insert into commerce_audit(actor,action,detail) values(who,'bank_statement_import',jsonb_build_object('new_rows',count_added)); return count_added;
end $$;
-- Exact one-to-one reconciliation only. Neither a bank line nor a matched ledger entry can be reused.
-- Keep aggregate payouts and ambiguous references in review. No new sales, remittances or expenses are inferred.
create function public.match_bank_lines() returns integer language plpgsql set search_path=public as $$
declare b bank_statement_lines%rowtype; candidate uuid; candidates integer; matched integer:=0; begin
 if not pg_try_advisory_xact_lock(20261208,24) then return 0; end if;
 for b in select * from bank_statement_lines where status<>'matched' order by last_checked_at,booked_on,id limit 200 for update skip locked loop
  select count(*),min(f.id::text)::uuid into candidates,candidate from finance_entries f
   where f.reference=b.reference and f.amount_paise=b.amount_paise and f.recorded_on=b.booked_on
   and ((b.direction='credit' and f.kind in ('cod_remittance','gateway_settlement')) or (b.direction='debit' and f.kind in ('freight','cod_fee','rto_fee','expense','cod_refund')))
   and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id);
  if candidates=1 and not exists(select 1 from bank_statement_lines x where x.id<>b.id and x.reference=b.reference and x.amount_paise=b.amount_paise and x.booked_on=b.booked_on and x.direction=b.direction) then
   update bank_statement_lines set matched_entry=candidate,status='matched',last_checked_at=now() where id=b.id; matched:=matched+1;
  else update bank_statement_lines set last_checked_at=now(),status=case when candidates>0 then 'ambiguous' else 'unmatched' end where id=b.id; end if;
 end loop; return matched;
end $$;
revoke execute on function public.import_bank_lines(jsonb,uuid),public.match_bank_lines() from public,anon,authenticated;
grant execute on function public.import_bank_lines(jsonb,uuid),public.match_bank_lines() to service_role;

-- ===== 025_staff_access.sql =====
-- Staff are deliberately not enrolled in the unrestricted admins table.
create table public.staff_access(user_id uuid primary key references auth.users(id) on delete cascade,inventory_read boolean not null default false,orders_read boolean not null default false,finance_read boolean not null default false,enabled boolean not null default true,updated_at timestamptz not null default now());
alter table public.staff_access enable row level security;
revoke all on public.staff_access from public,anon,authenticated;
grant select,insert,update on public.staff_access to service_role;
create function public.configure_staff(uid uuid,inv boolean,ord boolean,fin boolean,active boolean,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or uid=who or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Staff eligibility or authorization failed'; end if;
 insert into staff_access(user_id,inventory_read,orders_read,finance_read,enabled) values(uid,inv,ord,fin,active) on conflict(user_id) do update set inventory_read=excluded.inventory_read,orders_read=excluded.orders_read,finance_read=excluded.finance_read,enabled=excluded.enabled,updated_at=now();
 insert into commerce_audit(actor,action,detail) values(who,'staff_access_updated',jsonb_build_object('staff_id',uid,'inventory',inv,'orders',ord,'finance',fin,'enabled',active));
end $$;
revoke execute on function public.configure_staff(uuid,boolean,boolean,boolean,boolean,uuid) from public,anon,authenticated;
grant execute on function public.configure_staff(uuid,boolean,boolean,boolean,boolean,uuid) to service_role;

-- ===== 026_communications.sql =====
create table public.cart_reminder_preferences(user_id uuid primary key references auth.users(id) on delete cascade,enabled boolean not null default false,changed_at timestamptz not null default now());
create table public.cart_reminder_jobs(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,cart_id uuid not null references carts(id),revision uuid not null,recipient text not null,status text not null default 'running' check(status in ('running','accepted','review','skipped')),provider_id text,error text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(cart_id,revision));
create index cart_reminders_cooldown on public.cart_reminder_jobs(user_id,created_at desc);
create table public.owner_whatsapp_jobs(id uuid primary key default gen_random_uuid(),order_id uuid not null references orders(id),event_kind text not null,details text not null,status text not null default 'ready' check(status in ('ready','running','accepted','review','expired')),recipient text,provider_id text,error text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(order_id,event_kind));
create index owner_whatsapp_queue on public.owner_whatsapp_jobs(status,created_at);
do $$ declare t text;begin foreach t in array array['cart_reminder_preferences','cart_reminder_jobs','owner_whatsapp_jobs'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.set_cart_reminder(uid uuid,active boolean) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null and email is not null) then raise exception 'Verified customer required'; end if;
 insert into cart_reminder_preferences(user_id,enabled) values(uid,active) on conflict(user_id) do update set enabled=excluded.enabled,changed_at=now();
end $$;
create function public.claim_cart_reminder() returns setof cart_reminder_jobs language plpgsql set search_path=public as $$
declare c record; begin
 if not pg_try_advisory_xact_lock(20261208,26) then return; end if;
 update cart_reminder_jobs set status='review',error='Interrupted send: verify provider acceptance',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 select p.user_id,x.cart_id,k.revision,u.email into c from cart_reminder_preferences p join customer_carts x on x.user_id=p.user_id join carts k on k.id=x.cart_id join auth.users u on u.id=p.user_id
 where p.enabled and u.email_confirmed_at is not null and u.email is not null and k.updated_at>=p.changed_at and k.updated_at between now()-interval '7 days' and now()-interval '24 hours' and jsonb_array_length(k.items)>0
 and not exists(select 1 from orders o where o.checkout_cart_id=k.id and o.checkout_cart_revision=k.revision and o.status<>'cancelled')
 and not exists(select 1 from cart_reminder_jobs j where j.cart_id=k.id and j.revision=k.revision)
 and not exists(select 1 from cart_reminder_jobs j where j.user_id=p.user_id and j.created_at>now()-interval '7 days')
 order by k.updated_at,k.id limit 1 for update of p skip locked;
 if not found then return; end if;
 return query insert into cart_reminder_jobs(user_id,cart_id,revision,recipient) values(c.user_id,c.cart_id,c.revision,c.email) on conflict do nothing returning *;
end $$;
create function public.cart_reminder_valid(jid uuid) returns boolean language sql stable set search_path=public as $$
 select exists(select 1 from cart_reminder_jobs j join cart_reminder_preferences p on p.user_id=j.user_id join carts c on c.id=j.cart_id join auth.users u on u.id=j.user_id where j.id=jid and j.status='running' and p.enabled and p.changed_at<=j.created_at and u.email_confirmed_at is not null and u.email=j.recipient and c.revision=j.revision and jsonb_array_length(c.items)>0 and not exists(select 1 from orders o where o.checkout_cart_id=c.id and o.checkout_cart_revision=c.revision and o.status<>'cancelled'));
$$;
-- Queue new events only, independent of email delivery. No retrospective notification flood.
create function public.queue_owner_whatsapp() returns trigger language plpgsql set search_path=public as $$ begin
 if new.kind='confirmed' then insert into owner_whatsapp_jobs(order_id,event_kind,details) values(new.order_id,new.kind,'INR '||round((new.payload->>'total_paise')::numeric/100,2)::text||' / '||coalesce(new.payload->>'payment_method','')) on conflict do nothing; end if;
 return new;
end $$;
create trigger owner_whatsapp_event after insert on owner_alerts for each row execute function public.queue_owner_whatsapp();
create function public.claim_owner_whatsapp(destination text) returns setof owner_whatsapp_jobs language plpgsql set search_path=public as $$ begin
 if destination !~ '^[1-9][0-9]{7,14}$' then raise exception 'Invalid destination'; end if;
 update owner_whatsapp_jobs set status='review',error='Interrupted send: inspect Meta before retry',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 update owner_whatsapp_jobs set status='expired',updated_at=now() where status='ready' and created_at<now()-interval '24 hours';
 return query update owner_whatsapp_jobs j set status='running',recipient=destination,updated_at=now() where j.id=(select x.id from owner_whatsapp_jobs x where x.status='ready' order by x.created_at,x.id limit 1 for update skip locked) returning j.*;
end $$;
revoke execute on function public.set_cart_reminder(uuid,boolean),public.claim_cart_reminder(),public.cart_reminder_valid(uuid),public.queue_owner_whatsapp(),public.claim_owner_whatsapp(text) from public,anon,authenticated;
grant execute on function public.set_cart_reminder(uuid,boolean),public.claim_cart_reminder(),public.cart_reminder_valid(uuid),public.claim_owner_whatsapp(text) to service_role;

-- ===== 027_reverse_logistics.sql =====
create table public.reverse_shipments(return_id uuid primary key references return_requests(id),status text not null default 'ready' check(status in ('ready','running','booked','review','delivered','exception')),weight numeric not null check(weight>0 and weight<=100),length numeric not null check(length>0.5 and length<=500),breadth numeric not null check(breadth>0.5 and breadth<=500),height numeric not null check(height>0.5 and height<=500),provider_order_id bigint unique,shipment_id bigint unique,awb text unique,courier text,pickup_scheduled text,tracking_status text,tracking_checked_at timestamptz not null default '1970-01-01',error text,approved_by uuid not null references auth.users(id),created_at timestamptz not null default now(),updated_at timestamptz not null default now());
alter table public.reverse_shipments enable row level security;
revoke all on public.reverse_shipments from public,anon,authenticated;
grant select,insert,update on public.reverse_shipments to service_role;
create function public.queue_reverse_shipment(rid uuid,w numeric,l numeric,b numeric,h numeric,who uuid) returns void language plpgsql set search_path=public as $$
declare r return_requests%rowtype; begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 select * into r from return_requests where id=rid for update;
 if not found or r.status<>'approved' or not exists(select 1 from shipments where order_id=r.order_id and delivery_status='delivered') then raise exception 'Return must be approved after verified delivery'; end if;
 insert into reverse_shipments(return_id,weight,length,breadth,height,approved_by) values(rid,w,l,b,h,who);
 insert into commerce_audit(actor,order_id,action,detail) values(who,r.order_id,'reverse_shipment_queued',jsonb_build_object('return_id',rid));
end $$;
create function public.claim_reverse_shipment() returns setof reverse_shipments language plpgsql set search_path=public as $$ begin
 update reverse_shipments set status='review',error='Interrupted booking: inspect Shiprocket before further action',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 return query update reverse_shipments s set status='running',updated_at=now() where s.return_id=(select x.return_id from reverse_shipments x join return_requests r on r.id=x.return_id where x.status='ready' and r.status='approved' order by x.created_at,x.return_id limit 1 for update of x skip locked) returning s.*;
end $$;
-- Never restore stock while a booked reverse collection is still outstanding.
create function public.guard_reverse_inspection() returns trigger language plpgsql set search_path=public as $$ begin
 if new.status='inspected' and old.status='approved' and exists(select 1 from reverse_shipments where return_id=new.id and status<>'delivered') then raise exception 'Reverse shipment is not verified delivered'; end if;
 return new;
end $$;
create trigger reverse_inspection_guard before update of status on public.return_requests for each row execute function public.guard_reverse_inspection();
create trigger reverse_admin_signal after insert or update on public.reverse_shipments for each statement execute function public.signal_operation();
revoke execute on function public.queue_reverse_shipment(uuid,numeric,numeric,numeric,numeric,uuid),public.claim_reverse_shipment(),public.guard_reverse_inspection() from public,anon,authenticated;
grant execute on function public.queue_reverse_shipment(uuid,numeric,numeric,numeric,numeric,uuid),public.claim_reverse_shipment() to service_role;

-- ===== 028_automation_reliability.sql =====
alter table public.jobs add column provider_id text;
-- Commit provider evidence, downstream print work and completion together.
create function public.finish_shipping_stage(oid uuid,k text,provider_order bigint default null,provider_shipment bigint default null,provider_awb text default null,provider_courier text default null,provider_label text default null) returns void language plpgsql set search_path=public as $$
declare s shipments%rowtype; begin
 perform 1 from orders where id=oid for update;
 if not found then raise exception 'Order missing'; end if;
 perform 1 from jobs where order_id=oid and kind=k and status='running' for update;
 if not found then raise exception 'Shipping claim lost'; end if;
 select * into s from shipments where order_id=oid for update;
 if k='shipment' then
  if provider_order is null or provider_order<=0 or provider_shipment is null or provider_shipment<=0 or s.shipment_id is not null then raise exception 'Invalid shipment confirmation'; end if;
  insert into shipments(order_id,provider_order_id,shipment_id,status,updated_at) values(oid,provider_order,provider_shipment,'created',now()) on conflict(order_id) do update set provider_order_id=excluded.provider_order_id,shipment_id=excluded.shipment_id,status=excluded.status,updated_at=now() where shipments.shipment_id is null and (shipments.provider_order_id is null or shipments.provider_order_id=excluded.provider_order_id);
  if not found then raise exception 'Shipment identity conflict'; end if;
 elsif k='awb' then
  if s.shipment_id is null or s.awb is not null or provider_awb is null or length(trim(provider_awb)) not between 1 and 100 then raise exception 'Invalid AWB confirmation'; end if;
  update shipments set awb=provider_awb,courier=provider_courier,status='awb_assigned',updated_at=now() where order_id=oid;
 elsif k='label' then
  if s.shipment_id is null or s.awb is null or s.label_url is not null or provider_label is null or provider_label not like 'https://%' then raise exception 'Invalid label confirmation'; end if;
  update shipments set label_url=provider_label,status='label_ready',updated_at=now() where order_id=oid;
  insert into print_jobs(order_id,kind) values(oid,'label') on conflict do nothing;
 else raise exception 'Unknown shipping stage'; end if;
 update jobs set status='done',updated_at=now(),error=null where order_id=oid and kind=k and status='running';
 if not found then raise exception 'Shipping claim lost'; end if;
end $$;
-- Repair only local records when existing database evidence is conclusive. Never call a provider or reprint automatically.
create function public.repair_local_automation() returns integer language plpgsql set search_path=public as $$
declare total int:=0; n int; begin
 with evidence as (
 select j.id from jobs j join orders o on o.id=j.order_id left join invoices i on i.order_id=o.id left join shipments s on s.order_id=o.id
 where j.status in ('ready','retry','blocked','review') and ((j.kind='invoice' and i.number is not null) or (j.kind='shipment' and s.shipment_id is not null and s.provider_order_id is not null) or (j.kind='awb' and s.awb is not null and s.shipment_id is not null) or (j.kind='label' and s.label_url like 'https://%' and s.awb is not null) or (j.kind='pickup' and s.pickup_reference is not null) or (j.kind='manifest' and s.manifest_url like 'https://%' and s.pickup_reference is not null)) order by j.updated_at,j.id limit 50 for update of j skip locked
 ) update jobs j set status='done',error=null,updated_at=now() from evidence e where j.id=e.id;
 get diagnostics n=row_count; total:=total+n;
 insert into print_jobs(order_id,kind,auto_eligible,error) select s.order_id,'label',false,'Recovered legacy label: inspect existing physical documents before releasing' from shipments s join orders o on o.id=s.order_id where s.label_url like 'https://%' and s.awb is not null and o.status='confirmed' and not exists(select 1 from print_jobs p where p.order_id=s.order_id and p.kind='label') order by s.order_id limit 50 on conflict do nothing;
 get diagnostics n=row_count; total:=total+n;
 insert into print_jobs(order_id,kind,auto_eligible,error) select i.order_id,'invoice',false,'Recovered legacy invoice: inspect existing physical documents before releasing' from invoices i join orders o on o.id=i.order_id where o.status='confirmed' and not exists(select 1 from print_jobs p where p.order_id=i.order_id and p.kind='invoice') order by i.order_id limit 50 on conflict do nothing;
 get diagnostics n=row_count; total:=total+n;
 -- Exhausted rate-limit retries are visible instead of sitting forever in retry.
 update jobs set status='review',error='Notification retry limit reached; inspect provider',updated_at=now() where (kind in ('notification','invoice_email') or kind like 'tracking_mail_%') and status='retry' and attempts>=3;
 get diagnostics n=row_count; total:=total+n;
 -- Recover interrupted side-effect jobs even when a provider is disabled.
 update owner_alerts set status='review',error='Interrupted send; verify provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 get diagnostics n=row_count; total:=total+n;
 update owner_whatsapp_jobs set status='review',error='Interrupted send; verify provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 get diagnostics n=row_count; total:=total+n;
 update cart_reminder_jobs set status='review',error='Interrupted send; verify provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 get diagnostics n=row_count; total:=total+n;
 update reverse_shipments set status='review',error='Interrupted booking; verify provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 get diagnostics n=row_count; total:=total+n;
 update refund_jobs set status='review',error='Interrupted refund; verify provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 get diagnostics n=row_count; total:=total+n;
 update print_jobs set status='review',error='Station acknowledgement missing; inspect printer before requeue' where status='claimed' and claimed_at<now()-interval '15 minutes';
 get diagnostics n=row_count; return total+n;
end $$;
-- A stale or cancelled dispatch cannot block the rest of the queue.
create function public.next_dispatch_job() returns table(order_id uuid,kind text) language sql stable set search_path=public as $$
 select j.order_id,j.kind from jobs j join orders o on o.id=j.order_id join shipments s on s.order_id=o.id where j.kind in ('pickup','manifest') and j.status in ('ready','retry') and j.next_attempt_at<=now() and o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and s.packed_at is not null and s.awb is not null and s.shipment_id is not null and s.label_url is not null and ((j.kind='pickup' and s.pickup_reference is null) or (j.kind='manifest' and s.pickup_reference is not null and s.manifest_url is null)) and s.delivery_status not in ('cancelled','delivered','rto_delivered','lost','destroyed','rto_initiated','rto_in_transit') order by j.next_attempt_at,j.created_at,j.id limit 1;
$$;
-- Daily owner summary is independent of per-order notifications. One report per IST date, no historical backfill.
create table public.owner_daily_reports(report_day date primary key,recipient text not null,sender text not null,snapshot jsonb not null,status text not null default 'ready' check(status in ('ready','running','retry','accepted','review')),attempts int not null default 0,next_attempt_at timestamptz not null default now(),updated_at timestamptz not null default now(),provider_id text,error text);
alter table public.owner_daily_reports enable row level security;
revoke all on public.owner_daily_reports from public,anon,authenticated;
grant select,insert,update on public.owner_daily_reports to service_role;
create function public.claim_owner_daily_report(to_email text,from_email text) returns setof owner_daily_reports language plpgsql set search_path=public as $$
declare localnow timestamp:=now() at time zone 'Asia/Kolkata'; day date:=(now() at time zone 'Asia/Kolkata')::date; prev_start timestamptz; prev_end timestamptz; begin
 if not pg_try_advisory_xact_lock(20261208,28) then return; end if;
 update owner_daily_reports set status='review',error='Interrupted or expired report; verify provider before replay',updated_at=now() where (status='running' and updated_at<now()-interval '5 minutes') or (status in ('ready','retry') and (report_day<day or attempts>=3));
 if localnow::time<time '09:00' then return; end if;
 prev_start:=(day-1)::timestamp at time zone 'Asia/Kolkata'; prev_end:=day::timestamp at time zone 'Asia/Kolkata';
 insert into owner_daily_reports(report_day,recipient,sender,snapshot) values(day,to_email,from_email,jsonb_build_object('sales_day',day-1,'confirmed_orders',(select count(*) from orders where confirmed_at>=prev_start and confirmed_at<prev_end and status='confirmed'),'confirmed_value_paise',(select coalesce(sum(total_paise),0) from orders where confirmed_at>=prev_start and confirmed_at<prev_end and status='confirmed'),'pending_payments',(select count(*) from orders where status='pending' and payment_method='prepaid'),'awaiting_packing',(select count(*) from shipments s join orders o on o.id=s.order_id where o.status='confirmed' and s.label_url is not null and s.packed_at is null),'low_stock',(select count(*) from products where active and stock<=5),'low_stock_items',(select coalesce(jsonb_agg(to_jsonb(p)),'[]'::jsonb) from (select sku,name,stock from products where active and stock<=5 order by stock,sku limit 10) p),'job_reviews',(select count(*) from jobs where status='review'),'payment_reviews',(select count(*) from payment_reviews),'refund_reviews',(select count(*) from refund_jobs where status='review'),'reverse_reviews',(select count(*) from reverse_shipments where status in ('review','exception')),'print_reviews',(select count(*) from print_jobs where status='review' or (status='ready' and not auto_eligible)),'notification_reviews',(select count(*) from owner_alerts where status='review')+(select count(*) from owner_whatsapp_jobs where status='review')+(select count(*) from cart_reminder_jobs where status='review'))) on conflict do nothing;
 return query update owner_daily_reports r set status='running',attempts=r.attempts+1,updated_at=now(),error=null where r.report_day=day and r.status in ('ready','retry') and r.attempts<3 and r.next_attempt_at<=now() returning r.*;
end $$;
revoke execute on function public.finish_shipping_stage(uuid,text,bigint,bigint,text,text,text),public.repair_local_automation(),public.next_dispatch_job(),public.claim_owner_daily_report(text,text) from public,anon,authenticated;
grant execute on function public.finish_shipping_stage(uuid,text,bigint,bigint,text,text,text),public.repair_local_automation(),public.next_dispatch_job(),public.claim_owner_daily_report(text,text) to service_role;
-- Rotate starting priority across every worker lane; no permanently last queue.
alter table public.operations_lane drop constraint operations_lane_lane_check;
alter table public.operations_lane add constraint operations_lane_lane_check check(lane between 0 and 17);
create or replace function public.advance_operations_lane() returns int language sql set search_path=public as $$ update operations_lane set lane=(lane+1)%18 where id returning lane $$;

-- ===== 029_customer_whatsapp.sql =====
create table public.customer_whatsapp_preferences(user_id uuid primary key references auth.users(id) on delete cascade,recipient text not null check(recipient ~ '^91[6-9][0-9]{9}$'),enabled boolean not null default false,changed_at timestamptz not null default now());
create table public.customer_whatsapp_jobs(id uuid primary key default gen_random_uuid(),order_id uuid not null references orders(id),user_id uuid not null references auth.users(id),recipient text not null,event_kind text not null check(event_kind in ('confirmed','shipped','out_for_delivery','delivered','rto_initiated','rto_delivered')),details text not null,status text not null default 'ready' check(status in ('ready','running','accepted','review','expired','skipped')),provider_id text,error text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(order_id,event_kind));
create index customer_whatsapp_queue on customer_whatsapp_jobs(status,created_at);
do $$ declare t text;begin foreach t in array array['customer_whatsapp_preferences','customer_whatsapp_jobs'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.set_customer_whatsapp(uid uuid,active boolean) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare phone_number text;begin
 if not active then update customer_whatsapp_preferences set enabled=false,changed_at=now() where user_id=uid;return;end if;
 select regexp_replace(phone,'^\+','') into phone_number from auth.users where id=uid and phone_confirmed_at is not null and email_confirmed_at is not null;
 if phone_number is null or phone_number !~ '^91[6-9][0-9]{9}$' then raise exception 'Verified Indian mobile required';end if;
 insert into customer_whatsapp_preferences(user_id,recipient,enabled) values(uid,phone_number,true) on conflict(user_id) do update set recipient=excluded.recipient,enabled=true,changed_at=now();
end $$;
create function public.queue_customer_whatsapp() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$ begin
 if new.kind in ('confirmed','shipped','out_for_delivery','delivered','rto_initiated','rto_delivered') then
 insert into customer_whatsapp_jobs(order_id,user_id,recipient,event_kind,details)
 select o.id,p.user_id,p.recipient,new.kind,case new.kind when 'confirmed' then 'Order confirmed' when 'shipped' then 'Order shipped' when 'out_for_delivery' then 'Out for delivery' when 'delivered' then 'Delivered' when 'rto_initiated' then 'Returning to sender' else 'Returned to sender' end
 from orders o join customer_whatsapp_preferences p on p.user_id=o.customer_user_id join auth.users u on u.id=p.user_id
 where o.id=new.order_id and p.enabled and u.phone_confirmed_at is not null and regexp_replace(u.phone,'^\+','')=p.recipient and '91'||o.mobile=p.recipient on conflict do nothing;
 end if;return new;
end $$;
create trigger customer_whatsapp_event after insert on owner_alerts for each row execute function public.queue_customer_whatsapp();
create function public.customer_whatsapp_valid(jid uuid) returns boolean language sql stable security definer set search_path=public,pg_temp as $$ select exists(select 1 from customer_whatsapp_jobs j join customer_whatsapp_preferences p on p.user_id=j.user_id join auth.users u on u.id=p.user_id join orders o on o.id=j.order_id where j.id=jid and j.status='running' and p.enabled and p.changed_at<=j.created_at and p.recipient=j.recipient and u.phone_confirmed_at is not null and regexp_replace(u.phone,'^\+','')=j.recipient and o.customer_user_id=j.user_id and '91'||o.mobile=j.recipient and o.status='confirmed') $$;
create function public.claim_customer_whatsapp() returns setof customer_whatsapp_jobs language plpgsql security definer set search_path=public,pg_temp as $$ begin
 update customer_whatsapp_jobs set status='review',error='Interrupted send; inspect Meta before retry',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 update customer_whatsapp_jobs set status='expired',updated_at=now() where status='ready' and created_at<now()-interval '24 hours';
 return query update customer_whatsapp_jobs j set status='running',updated_at=now() where j.id=(select x.id from customer_whatsapp_jobs x where x.status='ready' order by x.created_at,x.id limit 1 for update skip locked) returning j.*;
end $$;
revoke execute on function public.set_customer_whatsapp(uuid,boolean),public.queue_customer_whatsapp(),public.customer_whatsapp_valid(uuid),public.claim_customer_whatsapp() from public,anon,authenticated;
grant execute on function public.set_customer_whatsapp(uuid,boolean),public.customer_whatsapp_valid(uuid),public.claim_customer_whatsapp() to service_role;
-- COD ownership is attached after order creation, in the same transaction.
create function public.queue_customer_whatsapp_on_link() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$ begin
 if new.status='confirmed' and new.customer_user_id is not null and old.customer_user_id is distinct from new.customer_user_id then
 insert into customer_whatsapp_jobs(order_id,user_id,recipient,event_kind,details)
 select new.id,p.user_id,p.recipient,'confirmed','Order confirmed' from customer_whatsapp_preferences p join auth.users u on u.id=p.user_id where p.user_id=new.customer_user_id and p.enabled and u.phone_confirmed_at is not null and regexp_replace(u.phone,'^\+','')=p.recipient and '91'||new.mobile=p.recipient on conflict do nothing;
 end if;return new;end $$;
create trigger customer_whatsapp_link after update of customer_user_id on orders for each row execute function public.queue_customer_whatsapp_on_link();
revoke execute on function public.queue_customer_whatsapp_on_link() from public,anon,authenticated;

-- ===== 030_mixed_packages.sql =====
create table public.mixed_package_profiles(id uuid primary key default gen_random_uuid(),composition jsonb not null unique check(jsonb_typeof(composition)='object'),weight numeric not null check(weight>0 and weight<=100),length numeric not null check(length>0 and length<=300),breadth numeric not null check(breadth>0 and breadth<=300),height numeric not null check(height>0 and height<=300),allowed_couriers int[] not null check(cardinality(allowed_couriers) between 1 and 30),max_rate_paise int not null check(max_rate_paise between 1 and 10000000),approved_by uuid not null references auth.users(id),enabled boolean not null default false,revision uuid not null default gen_random_uuid());
alter table public.mixed_package_profiles enable row level security;
revoke all on public.mixed_package_profiles from public,anon,authenticated;
grant select,insert,update on public.mixed_package_profiles to service_role;
create function public.save_mixed_package(comp jsonb,w numeric,l numeric,b numeric,h numeric,allowed int[],cap int,active boolean,who uuid) returns uuid language plpgsql set search_path=public as $$
declare r record;pid uuid;ct int:=0;begin
 if not exists(select 1 from admins where user_id=who) or jsonb_typeof(comp)<>'object' then raise exception 'Invalid profile';end if;
 for r in select * from jsonb_each_text(comp) loop
 ct:=ct+1;if ct>30 or r.value !~ '^[1-9][0-9]{0,2}$' or r.value::int>100 or not exists(select 1 from products where id=r.key::uuid and active) then raise exception 'Invalid product composition';end if;
 end loop;
 if ct<2 or allowed is null or exists(select 1 from unnest(allowed) x where x is null or x<=0) then raise exception 'Invalid mixed package';end if;
 insert into mixed_package_profiles(composition,weight,length,breadth,height,allowed_couriers,max_rate_paise,enabled,approved_by) values(comp,w,l,b,h,allowed,cap,active,who)
 on conflict(composition) do update set weight=excluded.weight,length=excluded.length,breadth=excluded.breadth,height=excluded.height,allowed_couriers=excluded.allowed_couriers,max_rate_paise=excluded.max_rate_paise,enabled=excluded.enabled,approved_by=excluded.approved_by,revision=gen_random_uuid() returning id into pid;
 insert into commerce_audit(actor,action,detail) values(who,'mixed_package_approved',jsonb_build_object('id',pid,'enabled',active));return pid;
end $$;
create function public.pause_mixed_package(pid uuid,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update mixed_package_profiles set enabled=false,revision=gen_random_uuid() where id=pid;if not found then raise exception 'Profile missing';end if;
 insert into commerce_audit(actor,action,detail) values(who,'mixed_package_paused',jsonb_build_object('id',pid));end $$;
create function public.find_mixed_package(comp jsonb) returns setof mixed_package_profiles language sql stable set search_path=public as $$ select * from mixed_package_profiles where composition=comp and enabled $$;
create function public.auto_approve_mixed_fulfillment(oid uuid,rev uuid,courier int,rate int) returns boolean language plpgsql set search_path=public as $$
declare o orders%rowtype;r mixed_package_profiles%rowtype;comp jsonb;begin
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') or not exists(select 1 from automation_settings where id and enabled and auto_shipment) then return false;end if;
 if exists(select 1 from fulfillment_approvals where order_id=oid and courier_id is not null) or exists(select 1 from shipments where order_id=oid) or exists(select 1 from shipment_packages where order_id=oid) or not exists(select 1 from jobs where order_id=oid and kind='shipment' and status in ('ready','blocked','retry') and next_attempt_at<=now()) then return false;end if;
 select jsonb_object_agg(product_id::text,quantity) into comp from order_items where order_id=oid;
 select * into r from mixed_package_profiles where enabled and revision=rev and composition=comp for update;
 if not found or rate is null or rate<0 or rate>r.max_rate_paise or courier is null or not courier=any(r.allowed_couriers) then return false;end if;
 insert into shipment_packages(order_id,weight,length,breadth,height) values(oid,r.weight,r.length,r.breadth,r.height) on conflict do nothing;if not found then return false;end if;
 insert into fulfillment_approvals(order_id,courier_id,approved_by) values(oid,courier,r.approved_by) on conflict(order_id) do update set courier_id=excluded.courier_id,approved_by=excluded.approved_by,last_considered_at='1970-01-01' where fulfillment_approvals.courier_id is null;
 if not found then raise exception 'Concurrent approval';end if;
 insert into fulfillment_checks(order_id,status,detail,courier_id,rate_paise) values(oid,'approved','Provider quote meets measured mixed-package profile',courier,rate) on conflict(order_id) do update set checked_at=now(),status=excluded.status,detail=excluded.detail,courier_id=excluded.courier_id,rate_paise=excluded.rate_paise;
 return true;end $$;
revoke execute on function public.save_mixed_package(jsonb,numeric,numeric,numeric,numeric,int[],int,boolean,uuid),public.pause_mixed_package(uuid,uuid),public.find_mixed_package(jsonb),public.auto_approve_mixed_fulfillment(uuid,uuid,int,int) from public,anon,authenticated;
grant execute on function public.save_mixed_package(jsonb,numeric,numeric,numeric,numeric,int[],int,boolean,uuid),public.pause_mixed_package(uuid,uuid),public.find_mixed_package(jsonb),public.auto_approve_mixed_fulfillment(uuid,uuid,int,int) to service_role;

-- ===== 031_settlement_allocation.sql =====
-- Allocations link actual ledger evidence to one bank credit; no new sales or money movements.
create table public.bank_settlement_batches(id uuid primary key default gen_random_uuid(),bank_line_id uuid not null unique references bank_statement_lines(id),evidence_reference text not null check(length(evidence_reference) between 3 and 160),approved_by uuid not null references auth.users(id),status text not null default 'ready' check(status in ('ready','matched','review')),error text,created_at timestamptz not null default now(),matched_at timestamptz);
create table public.bank_settlement_allocations(batch_id uuid not null references bank_settlement_batches(id),entry_id uuid not null unique references finance_entries(id),amount_paise bigint not null check(amount_paise>0),primary key(batch_id,entry_id));
do $$ declare t text;begin foreach t in array array['bank_settlement_batches','bank_settlement_allocations'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.approve_settlement_batch(bid uuid,entry_ids uuid[],evidence text,who uuid) returns uuid language plpgsql set search_path=public as $$
declare bank bank_statement_lines%rowtype; n int;total bigint; kinds int; batch uuid;begin
 if not exists(select 1 from admins where user_id=who) or cardinality(entry_ids) not between 2 and 500 or evidence is null or length(trim(evidence)) not between 3 and 160 then raise exception 'Invalid allocation';end if;
 perform pg_advisory_xact_lock(20261208,24);
 select * into bank from bank_statement_lines where id=bid for update;
 if not found or bank.direction<>'credit' or bank.status='matched' or exists(select 1 from bank_settlement_batches where bank_line_id=bid) then raise exception 'Bank credit unavailable';end if;
 select count(*),coalesce(sum(f.amount_paise),0),count(distinct f.kind) into n,total,kinds from finance_entries f where f.id=any(entry_ids) and f.kind in ('cod_remittance','gateway_settlement') and f.recorded_on<=bank.booked_on and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id) and not exists(select 1 from bank_settlement_allocations x where x.entry_id=f.id);
 if n<>cardinality(entry_ids) or total<>bank.amount_paise or kinds<>1 then raise exception 'Allocation must exactly match unused entries of one settlement type';end if;
 insert into bank_settlement_batches(bank_line_id,evidence_reference,approved_by) values(bid,trim(evidence),who) returning id into batch;
 insert into bank_settlement_allocations(batch_id,entry_id,amount_paise) select batch,id,amount_paise from finance_entries where id=any(entry_ids);
 insert into commerce_audit(actor,action,detail) values(who,'settlement_batch_approved',jsonb_build_object('batch',batch,'entry_count',n,'amount_paise',total));return batch;
end $$;
create function public.match_settlement_batches() returns integer language plpgsql set search_path=public as $$
declare b bank_settlement_batches%rowtype;bank bank_statement_lines%rowtype;n int;total bigint;invalid int;done int:=0;begin
 if not pg_try_advisory_xact_lock(20261208,24) then return 0;end if;
 for b in select * from bank_settlement_batches where status='ready' order by created_at,id limit 25 for update skip locked loop
 select * into bank from bank_statement_lines where id=b.bank_line_id for update;
 select count(*),coalesce(sum(a.amount_paise),0),count(*) filter(where f.amount_paise<>a.amount_paise or f.recorded_on>bank.booked_on or f.kind not in ('cod_remittance','gateway_settlement') or exists(select 1 from bank_statement_lines x where x.matched_entry=a.entry_id)) into n,total,invalid from bank_settlement_allocations a join finance_entries f on f.id=a.entry_id where a.batch_id=b.id;
 if bank.status='matched' or bank.direction<>'credit' or n<2 or invalid>0 or total<>bank.amount_paise then update bank_settlement_batches set status='review',error='Allocation evidence changed; inspect before proceeding' where id=b.id;continue;end if;
 update bank_statement_lines set status='matched',last_checked_at=now() where id=bank.id;
 update bank_settlement_batches set status='matched',matched_at=now() where id=b.id;
 insert into commerce_audit(actor,action,detail) values(b.approved_by,'settlement_batch_matched',jsonb_build_object('batch',b.id,'amount_paise',total));done:=done+1;
 end loop;return done;end $$;
-- Keep one-to-one matcher and aggregate matcher mutually exclusive, including reserved evidence.
create or replace function public.match_bank_lines() returns integer language plpgsql set search_path=public as $$
declare b bank_statement_lines%rowtype;candidate uuid;candidates int;matched int:=0;begin
 if not pg_try_advisory_xact_lock(20261208,24) then return 0;end if;
 for b in select * from bank_statement_lines x where x.status<>'matched' and not exists(select 1 from bank_settlement_batches y where y.bank_line_id=x.id) order by last_checked_at,booked_on,id limit 200 for update skip locked loop
 select count(*),min(f.id::text)::uuid into candidates,candidate from finance_entries f where f.reference=b.reference and f.amount_paise=b.amount_paise and f.recorded_on=b.booked_on and ((b.direction='credit' and f.kind in ('cod_remittance','gateway_settlement')) or (b.direction='debit' and f.kind in ('freight','cod_fee','rto_fee','expense','cod_refund'))) and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id) and not exists(select 1 from bank_settlement_allocations x where x.entry_id=f.id);
 if candidates=1 and not exists(select 1 from bank_statement_lines x where x.id<>b.id and x.reference=b.reference and x.amount_paise=b.amount_paise and x.booked_on=b.booked_on and x.direction=b.direction) then update bank_statement_lines set matched_entry=candidate,status='matched',last_checked_at=now() where id=b.id;matched:=matched+1;else update bank_statement_lines set last_checked_at=now(),status=case when candidates>0 then 'ambiguous' else 'unmatched' end where id=b.id;end if;
 end loop;return matched;end $$;
revoke execute on function public.approve_settlement_batch(uuid,uuid[],text,uuid),public.match_settlement_batches() from public,anon,authenticated;
grant execute on function public.approve_settlement_batch(uuid,uuid[],text,uuid),public.match_settlement_batches() to service_role;

-- ===== 032_credit_notes.sql =====
-- Restricted first release: exact full original product line, inspected return, confirmed prepaid refund.
create table public.credit_notes(id uuid primary key default gen_random_uuid(),return_id uuid not null unique references return_requests(id),order_id uuid not null references invoices(order_id),item_id uuid not null unique references order_items(id),refund_job_id uuid not null unique references refund_jobs(id),status text not null default 'draft' check(status in ('draft','issued')),number text unique,issued_at timestamptz,approved_by uuid references auth.users(id),approval_reference text,snapshot jsonb not null,created_at timestamptz not null default now(),check((status='draft' and number is null and issued_at is null) or (status='issued' and number is not null and issued_at is not null and approved_by is not null)));
create table public.credit_note_counters(period text primary key,last_number int not null check(last_number between 1 and 999999));
create index credit_notes_order on public.credit_notes(order_id);
do $$ declare t text;begin foreach t in array array['credit_notes','credit_note_counters'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.prepare_credit_notes() returns integer language plpgsql set search_path=public as $$
declare r record;line jsonb;gross bigint;tax bigint;count_added int:=0;begin
 if not pg_try_advisory_xact_lock(20261208,32) then return 0;end if;
 for r in select rr.id as rid,rr.order_id,rr.item_id,rr.quantity,rr.inspected_at,j.id as jid,j.amount_paise,j.provider_id,iv.number,iv.issued_at,iv.snapshot from return_requests rr join refund_jobs j on j.return_id=rr.id join invoices iv on iv.order_id=rr.order_id join order_items i on i.id=rr.item_id where rr.status in ('inspected','closed') and rr.inspected_at is not null and j.status='processed' and j.provider_id is not null and rr.quantity=i.quantity and j.amount_paise=i.quantity*i.unit_paise and exists(select 1 from jsonb_array_elements(iv.snapshot->'items') x where x->>'id'=rr.item_id::text and x->>'hsn' is not null and x->>'tax_paise' is not null) and not exists(select 1 from credit_notes c where c.item_id=rr.item_id) order by rr.inspected_at,rr.id limit 50 loop
 select x into line from jsonb_array_elements(r.snapshot->'items') x where x->>'id'=r.item_id::text;
 if line is null or line->>'hsn' is null or line->>'tax_paise' is null then continue;end if;
 gross:=(line->>'quantity')::bigint*(line->>'unit_paise')::bigint;tax:=(line->>'tax_paise')::bigint;
 if gross<>r.amount_paise or tax<0 or tax>gross or (line->>'quantity')::int<>r.quantity then continue;end if;
 insert into credit_notes(return_id,order_id,item_id,refund_job_id,snapshot) values(r.rid,r.order_id,r.item_id,r.jid,jsonb_build_object('invoice_number',r.number,'invoice_issued_at',r.issued_at,'seller',r.snapshot->'seller','order',r.snapshot->'order','destination_code',r.snapshot->'destination_code','line',line,'gross_paise',gross,'tax_paise',tax,'refund_reference',r.provider_id,'reason','Returned goods')) on conflict do nothing;
 if found then count_added:=count_added+1;end if;
 end loop;return count_added;end $$;
create function public.issue_credit_note(cid uuid,who uuid,approval text) returns text language plpgsql set search_path=public as $$
declare c credit_notes%rowtype;r refund_jobs%rowtype;day date;invoice_day date;fy int;period text;n int;num text;begin
 if not exists(select 1 from admins where user_id=who) or approval is null or length(trim(approval)) not between 3 and 160 then raise exception 'Tax approval required';end if;
 select * into c from credit_notes where id=cid for update;if not found then raise exception 'Credit note missing';end if;if c.status='issued' then return c.number;end if;
 select * into r from refund_jobs where id=c.refund_job_id for update;
 if not found or r.status<>'processed' or r.provider_id is distinct from (c.snapshot->>'refund_reference') or r.amount_paise<>(c.snapshot->>'gross_paise')::bigint then raise exception 'Refund evidence changed';end if;
 day:=(now() at time zone 'Asia/Kolkata')::date;invoice_day:=((c.snapshot->>'invoice_issued_at')::timestamptz at time zone 'Asia/Kolkata')::date;
 fy:=extract(year from invoice_day)::int-case when extract(month from invoice_day)<4 then 1 else 0 end;
 -- Conservative statutory date gate; approval also attests annual return has not closed and tax treatment is valid.
 if day>make_date(fy+1,11,30) then raise exception 'Tax credit note timing requires separate accounting review';end if;
 period:=to_char(case when extract(month from day)<4 then day-interval '1 year' else day::timestamp end,'YY');
 insert into credit_note_counters values(period,1) on conflict on constraint credit_note_counters_pkey do update set last_number=credit_note_counters.last_number+1 returning last_number into n;
 num:='CN/'||period||'/'||lpad(n::text,6,'0');
 update credit_notes set status='issued',number=num,issued_at=now(),approved_by=who,approval_reference=trim(approval) where id=cid;
 insert into commerce_audit(actor,order_id,action,detail) values(who,c.order_id,'credit_note_issued',jsonb_build_object('id',cid,'number',num,'approval_reference',trim(approval)));return num;
end $$;
revoke execute on function public.prepare_credit_notes(),public.issue_credit_note(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.prepare_credit_notes(),public.issue_credit_note(uuid,uuid,text) to service_role;

-- ===== 033_extended_automation.sql =====
alter table public.operations_lane drop constraint operations_lane_lane_check;
alter table public.operations_lane add constraint operations_lane_lane_check check(lane between 0 and 20);
create or replace function public.advance_operations_lane() returns int language sql set search_path=public as $$ update operations_lane set lane=(lane+1)%21 where id returning lane $$;
create or replace function public.claim_owner_daily_report(to_email text,from_email text) returns setof owner_daily_reports language plpgsql set search_path=public as $$
declare localnow timestamp:=now() at time zone 'Asia/Kolkata'; day date:=(now() at time zone 'Asia/Kolkata')::date; prev_start timestamptz; prev_end timestamptz; begin
 if not pg_try_advisory_xact_lock(20261208,28) then return; end if;
 update owner_daily_reports set status='review',error='Interrupted or expired report; verify provider before replay',updated_at=now() where (status='running' and updated_at<now()-interval '5 minutes') or (status in ('ready','retry') and (report_day<day or attempts>=3));
 if localnow::time<time '09:00' then return; end if;
 prev_start:=(day-1)::timestamp at time zone 'Asia/Kolkata'; prev_end:=day::timestamp at time zone 'Asia/Kolkata';
 insert into owner_daily_reports(report_day,recipient,sender,snapshot) values(day,to_email,from_email,jsonb_build_object('sales_day',day-1,'confirmed_orders',(select count(*) from orders where confirmed_at>=prev_start and confirmed_at<prev_end and status='confirmed'),'confirmed_value_paise',(select coalesce(sum(total_paise),0) from orders where confirmed_at>=prev_start and confirmed_at<prev_end and status='confirmed'),'pending_payments',(select count(*) from orders where status='pending' and payment_method='prepaid'),'awaiting_packing',(select count(*) from shipments s join orders o on o.id=s.order_id where o.status='confirmed' and s.label_url is not null and s.packed_at is null),'low_stock',(select count(*) from products where active and stock<=5),'low_stock_items',(select coalesce(jsonb_agg(to_jsonb(p)),'[]'::jsonb) from (select sku,name,stock from products where active and stock<=5 order by stock,sku limit 10) p),'job_reviews',(select count(*) from jobs where status='review'),'payment_reviews',(select count(*) from payment_reviews),'refund_reviews',(select count(*) from refund_jobs where status='review'),'reverse_reviews',(select count(*) from reverse_shipments where status in ('review','exception')),'print_reviews',(select count(*) from print_jobs where status='review' or (status='ready' and not auto_eligible)),'notification_reviews',(select count(*) from owner_alerts where status='review')+(select count(*) from owner_whatsapp_jobs where status='review')+(select count(*) from cart_reminder_jobs where status='review')+(select count(*) from customer_whatsapp_jobs where status='review'),'settlement_reviews',(select count(*) from bank_settlement_batches where status='review'),'credit_note_drafts',(select count(*) from credit_notes where status='draft'))) on conflict do nothing;
 return query update owner_daily_reports r set status='running',attempts=r.attempts+1,updated_at=now(),error=null where r.report_day=day and r.status in ('ready','retry') and r.attempts<3 and r.next_attempt_at<=now() returning r.*;
end $$;

-- ===== 034_partial_credit_notes.sql =====
-- An order line may have multiple separately inspected returns. Each return/refund is unique.
alter table public.credit_notes drop constraint credit_notes_item_id_key;
create index credit_notes_item_idx on public.credit_notes(item_id);
create or replace function public.prepare_credit_notes() returns integer language plpgsql set search_path=public as $$
declare r record; line jsonb; original_gross bigint; original_tax bigint; gross bigint; tax bigint; prior_gross bigint; prior_tax bigint; prior_qty bigint; prior_cgst bigint; next_tax bigint; cgst bigint; count_added int:=0; same_state boolean; begin
 if not pg_try_advisory_xact_lock(20261208,32) then return 0;end if;
 for r in select rr.id as rid,rr.order_id,rr.item_id,rr.quantity,rr.inspected_at,j.id as jid,j.amount_paise,j.provider_id,iv.number,iv.issued_at,iv.snapshot from return_requests rr join refund_jobs j on j.return_id=rr.id join invoices iv on iv.order_id=rr.order_id join orders o on o.id=rr.order_id join order_items i on i.id=rr.item_id and i.order_id=rr.order_id where rr.status in ('inspected','closed') and rr.inspected_at is not null and o.payment_method='prepaid' and j.status='processed' and j.order_id=rr.order_id and j.provider_id is not null and j.amount_paise=i.unit_paise::bigint*rr.quantity and not exists(select 1 from credit_notes c where c.return_id=rr.id) and exists(select 1 from jsonb_array_elements(iv.snapshot->'items') x where x->>'id'=rr.item_id::text and x->>'hsn' is not null and x->>'tax_paise' is not null) order by rr.inspected_at,rr.id limit 50 loop
 select x into line from jsonb_array_elements(r.snapshot->'items') x where x->>'id'=r.item_id::text;
 if line is null or line->>'hsn' is null or line->>'tax_paise' is null then continue;end if;
 original_gross:=(line->>'quantity')::bigint*(line->>'unit_paise')::bigint; original_tax:=(line->>'tax_paise')::bigint;
 gross:=r.quantity::bigint*(line->>'unit_paise')::bigint;
 if original_gross<=0 or gross<=0 or gross<>r.amount_paise or original_tax<0 or original_tax>original_gross or r.quantity>(line->>'quantity')::int then continue;end if;
 same_state:=r.snapshot->'seller'->>'state_code'=r.snapshot->>'destination_code';
 select coalesce(sum((snapshot->>'gross_paise')::bigint),0),coalesce(sum((snapshot->>'tax_paise')::bigint),0),coalesce(sum((snapshot->'line'->>'quantity')::bigint),0),coalesce(sum(coalesce((snapshot->>'cgst_paise')::bigint,(snapshot->>'tax_paise')::bigint/2)),0) into prior_gross,prior_tax,prior_qty,prior_cgst from credit_notes where item_id=r.item_id;
 if prior_gross+gross>original_gross or prior_qty+r.quantity>(line->>'quantity')::int then continue;end if;
 next_tax:=round(original_tax::numeric*(prior_gross+gross)/original_gross)::bigint;
 tax:=next_tax-prior_tax;
 cgst:=case when same_state then next_tax/2-prior_cgst else 0 end;
 if tax<0 or tax>gross or cgst<0 or cgst>tax then continue;end if;
 insert into credit_notes(return_id,order_id,item_id,refund_job_id,snapshot) values(r.rid,r.order_id,r.item_id,r.jid,jsonb_build_object('invoice_number',r.number,'invoice_issued_at',r.issued_at,'seller',r.snapshot->'seller','order',r.snapshot->'order','destination_code',r.snapshot->'destination_code','line',jsonb_set(line,'{quantity}',to_jsonb(r.quantity)),'gross_paise',gross,'tax_paise',tax,'cgst_paise',cgst,'sgst_paise',case when same_state then tax-cgst else 0 end,'igst_paise',case when same_state then 0 else tax end,'original_quantity',(line->>'quantity')::int,'original_gross_paise',original_gross,'original_tax_paise',original_tax,'refund_reference',r.provider_id,'reason','Returned goods')) on conflict do nothing;
 if found then count_added:=count_added+1;end if;
 end loop;return count_added;end $$;
revoke execute on function public.prepare_credit_notes() from public,anon,authenticated;
grant execute on function public.prepare_credit_notes() to service_role;

-- ===== 035_settlement_repair.sql =====
-- Preserve batch identity and immutable audit evidence; replace only unresolved allocations.
create function public.revise_settlement_batch(batch uuid,entry_ids uuid[],evidence text,who uuid) returns void language plpgsql set search_path=public as $$
declare b bank_settlement_batches%rowtype; bank bank_statement_lines%rowtype; n int; total bigint; kinds int; previous jsonb; begin
 if not exists(select 1 from admins where user_id=who) or entry_ids is null or cardinality(entry_ids) not between 2 and 500 or evidence is null or length(trim(evidence)) not between 3 and 160 then raise exception 'Invalid allocation';end if;
 perform pg_advisory_xact_lock(20261208,24);
 select * into b from bank_settlement_batches where id=batch for update;
 if not found or b.status<>'review' then raise exception 'Only unresolved review batches may be corrected';end if;
 select * into bank from bank_statement_lines where id=b.bank_line_id for update;
 if not found or bank.status='matched' or bank.direction<>'credit' then raise exception 'Bank credit unavailable';end if;
 select count(*),coalesce(sum(f.amount_paise),0),count(distinct f.kind) into n,total,kinds from finance_entries f where f.id=any(entry_ids) and f.kind in ('cod_remittance','gateway_settlement') and f.recorded_on<=bank.booked_on and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id) and not exists(select 1 from bank_settlement_allocations x where x.entry_id=f.id and x.batch_id<>batch);
 if n<>cardinality(entry_ids) or total<>bank.amount_paise or kinds<>1 then raise exception 'Allocation must exactly match unused entries of one settlement type';end if;
 select coalesce(jsonb_agg(to_jsonb(a)),'[]'::jsonb) into previous from bank_settlement_allocations a where a.batch_id=batch;
 insert into commerce_audit(actor,action,detail) values(who,'settlement_batch_revised',jsonb_build_object('batch',batch,'previous_evidence',b.evidence_reference,'previous_allocations',previous,'new_evidence',trim(evidence),'new_entries',to_jsonb(entry_ids)));
 delete from bank_settlement_allocations where batch_id=batch;
 insert into bank_settlement_allocations(batch_id,entry_id,amount_paise) select batch,id,amount_paise from finance_entries where id=any(entry_ids);
 update bank_settlement_batches set evidence_reference=trim(evidence),approved_by=who,status='ready',error=null where id=batch;
end $$;
grant delete on public.bank_settlement_allocations to service_role;
revoke execute on function public.revise_settlement_batch(uuid,uuid[],text,uuid) from public,anon,authenticated;
grant execute on function public.revise_settlement_batch(uuid,uuid[],text,uuid) to service_role;

-- ===== 036_measured_package_reuse.sql =====
-- Learn from a real, already measured order. Never estimate a parcel from catalogue artwork.
create function public.learn_mixed_package_from_order(oid uuid,allowed int[],cap int,who uuid) returns uuid language plpgsql set search_path=public as $$
declare p shipment_packages%rowtype; comp jsonb; pid uuid; o orders%rowtype; begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') then raise exception 'Confirmed order required';end if;
 select * into p from shipment_packages where order_id=oid for update;
 if not found then raise exception 'Save physical package measurements first';end if;
 select jsonb_object_agg(product_id::text,qty) into comp from (select product_id,sum(quantity)::int qty from order_items where order_id=oid group by product_id) x;
 if comp is null or (select count(*) from jsonb_object_keys(comp))<2 then raise exception 'Mixed SKU order required';end if;
 pid:=save_mixed_package(comp,p.weight,p.length,p.breadth,p.height,allowed,cap,true,who);
 insert into commerce_audit(actor,order_id,action,detail) values(who,oid,'mixed_package_learned',jsonb_build_object('profile',pid,'composition',comp,'weight',p.weight,'length',p.length,'breadth',p.breadth,'height',p.height));return pid;
end $$;
revoke execute on function public.learn_mixed_package_from_order(uuid,int[],int,uuid) from public,anon,authenticated;
grant execute on function public.learn_mixed_package_from_order(uuid,int[],int,uuid) to service_role;

-- ===== 037_department_workspaces.sql =====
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

-- ===== 038_employee_training.sql =====
alter table public.staff_access add column display_name text check(length(trim(display_name)) between 2 and 100);
-- Employee directory only exposes identities that have an existing staff assignment.
create function public.owner_staff_directory(who uuid) returns table(user_id uuid,email text,display_name text,department text,enabled boolean) language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins a where a.user_id=who) then raise exception 'Forbidden';end if;
 return query select s.user_id,u.email::text,s.display_name,s.department,s.enabled from staff_access s join auth.users u on u.id=s.user_id order by s.updated_at desc limit 200;
end $$;
create function public.owner_assign_employee(who uuid,uid uuid,dept text,employee_name text) returns void language plpgsql set search_path=public as $$ begin
 if employee_name is null or length(trim(employee_name)) not between 2 and 100 then raise exception 'Invalid name';end if;
 perform configure_department(uid,dept,true,who);
 update staff_access set display_name=trim(employee_name) where user_id=uid;
end $$;
-- Synthetic training records are never orders, products, shipments, jobs, or payment records.
create table public.training_runs(id uuid primary key,created_by uuid not null references auth.users(id),state jsonb not null check(jsonb_typeof(state)='object'),revision integer not null default 0 check(revision>=0),closed boolean not null default false,created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.training_events(run_id uuid not null references training_runs(id),revision integer not null,actor_id uuid not null references auth.users(id),actor_role text not null check(actor_role in ('owner','worker','customer','packer','dispatch','stock')),action text not null,created_at timestamptz not null default now(),primary key(run_id,revision));
alter table public.training_runs enable row level security;
alter table public.training_events enable row level security;
revoke all on public.training_runs,public.training_events from public,anon,authenticated;
grant select,insert,update on public.training_runs to service_role;
grant select,insert on public.training_events to service_role;
create index training_active_idx on public.training_runs(closed,created_at desc);
create function public.training_authorize(who uuid,role_name text) returns void language plpgsql set search_path=public as $$ begin
 if role_name in ('owner','worker','customer') then
  if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 elsif role_name in ('packer','dispatch','stock') then perform require_department(who,role_name);
 else raise exception 'Forbidden';end if;
end $$;
create function public.training_read(who uuid,role_name text,rid uuid default null) returns setof public.training_runs language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,role_name);
 return query select * from training_runs t where not t.closed and (rid is null or t.id=rid) order by t.created_at desc limit 20;
end $$;
create function public.training_create(who uuid,rid uuid,initial_state jsonb) returns void language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,'owner');
 -- Serialize scenario creation; bound active training records.
 perform pg_advisory_xact_lock(hashtext('pt-training-create'));
 if (select count(*) from training_runs where not closed)>=20 then raise exception 'Close a training run first';end if;
 insert into training_runs(id,created_by,state) values(rid,who,initial_state);
 insert into training_events(run_id,revision,actor_id,actor_role,action) values(rid,0,who,'owner','create');
end $$;
create function public.training_commit(who uuid,role_name text,rid uuid,expected integer,next_state jsonb,action_name text) returns boolean language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,role_name);
 if not ((role_name='customer' and action_name='order') or (role_name='worker' and action_name in ('payment','automate','pickup','deliver')) or (role_name='packer' and action_name in ('measure','pack')) or (role_name='dispatch' and action_name in ('print','handover')) or (role_name='stock' and action_name='stock-request') or (role_name='owner' and action_name='stock-approve')) then raise exception 'Forbidden action';end if;
 update training_runs set state=next_state,revision=revision+1,updated_at=now() where id=rid and revision=expected and not closed;
 if not found then return false;end if;
 insert into training_events(run_id,revision,actor_id,actor_role,action) values(rid,expected+1,who,role_name,action_name);
 return true;
end $$;
create function public.training_close(who uuid,rid uuid) returns void language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,'owner');update training_runs set closed=true,updated_at=now() where id=rid and not closed;
end $$;
create function public.training_history(who uuid,rid uuid) returns table(revision integer,actor_id uuid,actor_role text,action text,created_at timestamptz) language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,'owner');
 return query select e.revision,e.actor_id,e.actor_role,e.action,e.created_at from training_events e where e.run_id=rid order by e.revision limit 100;
end $$;
revoke execute on function public.owner_staff_directory(uuid),public.owner_assign_employee(uuid,uuid,text,text),public.training_authorize(uuid,text),public.training_read(uuid,text,uuid),public.training_create(uuid,uuid,jsonb),public.training_commit(uuid,text,uuid,integer,jsonb,text),public.training_close(uuid,uuid),public.training_history(uuid,uuid) from public,anon,authenticated;
grant execute on function public.owner_staff_directory(uuid),public.owner_assign_employee(uuid,uuid,text,text),public.training_authorize(uuid,text),public.training_read(uuid,text,uuid),public.training_create(uuid,uuid,jsonb),public.training_commit(uuid,text,uuid,integer,jsonb,text),public.training_close(uuid,uuid),public.training_history(uuid,uuid) to service_role;
notify pgrst,'reload schema';

-- ===== 039_single_operations_account.sql =====
-- Preserve Auth identities and audit history. Only one staff assignment can be enabled.
-- If multiple old staff accounts exist, do not guess which person should retain access.
alter table public.staff_access drop constraint staff_access_department_check;
alter table public.staff_access add constraint staff_access_department_check check(department in ('packer','dispatch','stock','operations'));
update public.staff_access s set enabled=false,updated_at=now()
where enabled and (exists(select 1 from admins a where a.user_id=s.user_id) or not exists(select 1 from auth.users u where u.id=s.user_id and u.email_confirmed_at is not null));
update public.staff_access set enabled=false,updated_at=now() where enabled and (select count(*) from public.staff_access where enabled)>1;
update public.staff_access set department='operations',inventory_read=false,orders_read=false,finance_read=false,updated_at=now() where enabled;
alter table public.staff_access add constraint staff_enabled_operations_only check(not enabled or (department is not null and department='operations' and not inventory_read and not orders_read and not finance_read));
create unique index staff_single_active_operations_idx on public.staff_access ((true)) where enabled;
create or replace function public.configure_department(uid uuid,dept text,active boolean,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if dept is distinct from 'operations' or active is null then raise exception 'Invalid operations assignment';end if;
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 if active and exists(select 1 from staff_access where enabled and user_id<>uid) then raise exception 'Disable existing operations account first';end if;
 insert into staff_access(user_id,department,enabled) values(uid,'operations',active) on conflict(user_id) do update set department=excluded.department,enabled=excluded.enabled,inventory_read=false,orders_read=false,finance_read=false,updated_at=now();
 insert into commerce_audit(actor,action,detail) values(who,'department_access_updated',jsonb_build_object('staff_id',uid,'department','operations','enabled',active));
end $$;
create or replace function public.require_department(who uuid,dept text) returns void language plpgsql set search_path=public as $$ begin
 if dept is null or dept not in ('packer','dispatch','stock') or exists(select 1 from admins where user_id=who) or not exists(select 1 from auth.users where id=who and email_confirmed_at is not null) then raise exception 'Forbidden';end if;
 perform 1 from staff_access where user_id=who and enabled and department='operations' for share;
 if not found then raise exception 'Forbidden';end if;
end $$;
-- Legacy broad read-only grants are superseded. Never grant staff financial access.
revoke execute on function public.configure_staff(uuid,boolean,boolean,boolean,boolean,uuid) from public,anon,authenticated,service_role;
-- Combined workspace may read a synthetic scenario; actual commits still use the
-- specific task actor from the existing action allowlist and audit record.
create or replace function public.training_authorize(who uuid,role_name text) returns void language plpgsql set search_path=public as $$ begin
 if role_name in ('owner','worker','customer') then
  if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 elsif role_name='operations' then perform require_department(who,'packer');
 elsif role_name in ('packer','dispatch','stock') then perform require_department(who,role_name);
 else raise exception 'Forbidden';end if;
end $$;
notify pgrst,'reload schema';

commit;
