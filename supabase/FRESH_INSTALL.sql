-- PRATAP TOOLS: FRESH SUPABASE PROJECT ONLY. All migrations in a single transaction.
-- Run once. No business data, products, admin accounts, approved prices or credentials are invented.
begin;
set local search_path=public;
do $$ declare t text; begin foreach t in array array['admins','products','orders','order_items','jobs','delivery_zones','carts','order_documents','payment_events','commerce_settings','shipments','shipment_packages','billing_settings','invoice_counters','invoices','print_jobs','payment_reviews','operation_signals','storefront_content','stock_adjustments','product_reviews','automation_settings','fulfillment_approvals','automation_runs','automation_audit','billing_destinations','owner_alerts','payment_reconciliation','finance_entries','return_requests','refund_jobs','commerce_audit','shipment_status_events','operations_lane','fulfillment_rules','fulfillment_checks','catalogue_signals','customer_carts','customer_sync_signals','storefront_campaigns','category_artwork','customer_wishlist','customer_addresses','business_pages','newsletter_subscriptions','customer_content_audit','coupons','bank_statement_lines','staff_access','cart_reminder_preferences','cart_reminder_jobs','owner_whatsapp_jobs','reverse_shipments','owner_daily_reports','customer_whatsapp_preferences','customer_whatsapp_jobs','mixed_package_profiles','bank_settlement_batches','bank_settlement_allocations','credit_notes','credit_note_counters','staff_stock_requests','training_runs','training_events','shop_brands','shop_categories','catalogue_reviews','product_costs','pricing_audit','print_devices','inventory_hourly_reports','courier_preference','stock_receipts','stock_receipt_costs','stock_thresholds','offline_prices','merchant_profile','merchant_provider_review','merchant_review_audit','inventory_lots','inventory_lot_movements','print_policy','printer_profiles','print_submission_attempts','print_health_reports','marketplace_settings','marketplace_revisions','shop_combos','campaign_revisions','product_relationships','auth_recovery_limits','auth_security_events','employee_invitations','guest_cart_merges','catalogue_references','cashfree_sandbox_runs','shiprocket_cod_remittance_evidence','guest_tracking_limits','suppliers','supplier_purchases','supplier_purchase_lines','invoice_deliveries'] loop if to_regclass('public.'||t) is not null then raise exception 'Pratap Tools table already exists: %. Use incremental migrations instead.',t; end if; end loop; end $$;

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

-- ===== 040_client_catalogue_controls.sql =====
-- Explicit owner-approved taxonomy. No inferred brands or product rows.
create table public.shop_brands(id uuid primary key default gen_random_uuid(),name text not null check(length(trim(name)) between 1 and 100),slug text not null unique check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),logo_url text not null default '' check(logo_url='' or logo_url ~ '^https://'),active boolean not null default false,display_order integer not null default 0);
create unique index shop_brands_name_idx on shop_brands(lower(trim(name)));
create table public.shop_categories(id uuid primary key default gen_random_uuid(),parent_id uuid references shop_categories(id),name text not null check(length(trim(name)) between 1 and 100),slug text not null unique check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),active boolean not null default false,display_order integer not null default 0,check(parent_id is distinct from id));
create function public.validate_shop_category() returns trigger language plpgsql set search_path=public as $$
declare ancestor uuid:=new.parent_id; depth integer:=0; begin
 perform pg_advisory_xact_lock(hashtext('shop_category_tree'));
 -- Keep two levels, preventing cycles and orphaned grandchildren.
 if ancestor is not null then
 if exists(select 1 from shop_categories where parent_id=new.id) then raise exception 'Parent has children';end if;
 if not exists(select 1 from shop_categories where id=ancestor and parent_id is null) then raise exception 'Choose a root category';end if;
 end if;return new;end $$;
create trigger shop_category_tree before insert or update on shop_categories for each row execute function validate_shop_category();
alter table public.products add column brand_id uuid references shop_brands(id),add column category_id uuid references shop_categories(id),add column model_number text not null default '' check(length(model_number)<=150),add column owner_featured boolean not null default false,add column specification_images text[] not null default '{}' check(cardinality(specification_images)<=8);
create index products_brand_idx on products(brand_id) where active;
create index products_shop_category_idx on products(category_id) where active;
create table public.catalogue_reviews(candidate_key text primary key check(length(candidate_key) between 1 and 250),stage text not null check(stage in ('catalogue_reference','awaiting_selection','client_selected','awaiting_pricing','awaiting_inventory','awaiting_tax_shipping','ready_for_approval','published','archived')),product_id uuid unique references products(id),notes text not null default '' check(length(notes)<=2000),updated_by uuid not null,updated_at timestamptz not null default now());
create table public.product_costs(product_id uuid primary key references products(id),purchase_paise bigint not null check(purchase_paise>=0),gateway_paise bigint not null check(gateway_paise>=0),shipping_paise bigint not null check(shipping_paise>=0),cod_paise bigint not null check(cod_paise>=0),packaging_paise bigint not null check(packaging_paise>=0),updated_at timestamptz not null default now());
create table public.pricing_audit(id uuid primary key default gen_random_uuid(),product_id uuid not null references products(id),actor uuid not null,before_values jsonb not null,after_values jsonb not null,reason text not null,created_at timestamptz not null default now());
do $$ declare t text;begin foreach t in array array['shop_brands','shop_categories','catalogue_reviews','product_costs','pricing_audit'] loop execute format('alter table %I enable row level security',t);execute format('revoke all on %I from public,anon,authenticated',t);execute format('grant select,insert,update,delete on %I to service_role',t);end loop;end $$;
create trigger shop_brand_signal after insert or update or delete on shop_brands for each statement execute function signal_catalogue();
create trigger shop_category_signal after insert or update or delete on shop_categories for each statement execute function signal_catalogue();
-- One audited pricing transaction. Never import or overwrite inventory through pricing.
create function public.owner_update_prices(rows jsonb,who uuid,why text) returns integer language plpgsql set search_path=public as $$
declare r jsonb;p products%rowtype;old_cost jsonb;new_cost jsonb;pid uuid;n integer:=0;price bigint;mrp bigint;begin
 if not exists(select 1 from admins where user_id=who) or length(trim(coalesce(why,''))) not between 3 and 300 then raise exception 'Forbidden or missing reason';end if;
 if jsonb_typeof(rows)<>'array' or jsonb_array_length(rows) not between 1 and 500 then raise exception 'Invalid price batch';end if;
 if (select count(distinct x->>'id') from jsonb_array_elements(rows) x)<>jsonb_array_length(rows) then raise exception 'Duplicate product';end if;
 for r in select value from jsonb_array_elements(rows) order by value->>'id' loop
 pid:=(r->>'id')::uuid;select * into p from products where id=pid for update;if not found then raise exception 'Product missing';end if;
 if p.price_paise is distinct from (r->>'expected_price')::bigint or p.gst_bps is distinct from (r->>'expected_gst')::integer then raise exception 'Price changed; refresh preview';end if;
 price:=(r->>'price_paise')::bigint;mrp:=(r->>'reference_mrp_paise')::bigint;
 if price is null or price not between 1 and 100000000 or (mrp is not null and (mrp<price or mrp>100000000)) then raise exception 'Invalid selling price or MRP';end if;
 select to_jsonb(c) into old_cost from product_costs c where product_id=pid;
 insert into product_costs(product_id,purchase_paise,gateway_paise,shipping_paise,cod_paise,packaging_paise) values(pid,(r->>'purchase_paise')::bigint,(r->>'gateway_paise')::bigint,(r->>'shipping_paise')::bigint,(r->>'cod_paise')::bigint,(r->>'packaging_paise')::bigint) on conflict(product_id) do update set purchase_paise=excluded.purchase_paise,gateway_paise=excluded.gateway_paise,shipping_paise=excluded.shipping_paise,cod_paise=excluded.cod_paise,packaging_paise=excluded.packaging_paise,updated_at=now() returning to_jsonb(product_costs) into new_cost;
 update products set price_paise=price,reference_mrp_paise=mrp where id=pid;
 insert into pricing_audit(product_id,actor,before_values,after_values,reason) values(pid,who,jsonb_build_object('price',p.price_paise,'mrp',p.reference_mrp_paise,'costs',old_cost),jsonb_build_object('price',price,'mrp',mrp,'costs',new_cost),why);n:=n+1;
 end loop;return n;end $$;
revoke execute on function validate_shop_category(),owner_update_prices(jsonb,uuid,text) from public,anon,authenticated;
grant execute on function owner_update_prices(jsonb,uuid,text) to service_role;

-- Confirmed brand names are navigation metadata only, not stock or commercial records.
insert into shop_brands(name,slug,active,display_order) values ('Bosch','bosch',true,10),('Makita','makita',true,20),('INGCO','ingco',true,30),('ENDICO','endico',false,40);
-- General tools navigation headings are confirmed in the brief, not inventory claims. Other proposed categories start inactive.
insert into shop_categories(name,slug,display_order) values ('Drills','drills',10),('Hammers','hammers',20),('Grinders','grinders',30),('Cutters','cutters',40),('Saws','saws',50),('Woodworking tools','woodworking-tools',60),('Welding equipment','welding-equipment',70),('Cleaning equipment','cleaning-equipment',80),('Automotive tools','automotive-tools',90),('Painting equipment','painting-equipment',100),('Accessories','accessories',110),('Spare parts','spare-parts',120);
insert into shop_categories(parent_id,name,slug,display_order) select id,'Rotary hammers','rotary-hammers',10 from shop_categories where slug='hammers';
insert into shop_categories(parent_id,name,slug,display_order) select id,'Demolition hammers','demolition-hammers',20 from shop_categories where slug='hammers';
update shop_categories set active=true where slug in ('drills','hammers','grinders','cutters','saws','rotary-hammers','demolition-hammers');
create function public.review_catalogue_batch(keys text[],next_stage text,who uuid,note text) returns integer language plpgsql set search_path=public as $$
declare k text;n integer:=0;begin
 if not exists(select 1 from admins where user_id=who) or cardinality(keys) not between 1 and 500 or next_stage not in ('catalogue_reference','awaiting_selection','client_selected','awaiting_pricing','awaiting_inventory','awaiting_tax_shipping','ready_for_approval','archived') then raise exception 'Invalid review action';end if;
 for k in select distinct unnest(keys) order by 1 loop
 insert into catalogue_reviews(candidate_key,stage,updated_by,notes) values(k,next_stage,who,coalesce(note,'')) on conflict(candidate_key) do update set stage=excluded.stage,updated_by=who,notes=excluded.notes,updated_at=now() where catalogue_reviews.product_id is null;
 if not found then raise exception 'Linked products must be managed in the product catalogue';end if;n:=n+1;
 end loop;return n;end $$;
create function public.create_handover_product(candidate text,row_data jsonb,brand uuid,cat uuid,model text,who uuid) returns uuid language plpgsql set search_path=public as $$
declare rv catalogue_reviews%rowtype;pid uuid;ca shop_categories%rowtype;parent_name text;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into rv from catalogue_reviews where candidate_key=candidate for update;
 if not found or rv.product_id is not null or rv.stage not in ('client_selected','awaiting_pricing','awaiting_inventory','awaiting_tax_shipping','ready_for_approval') then raise exception 'Select this candidate first';end if;
 if not exists(select 1 from shop_brands where id=brand) or length(trim(coalesce(model,''))) not between 1 and 150 then raise exception 'Confirmed brand/model required';end if;
 select * into ca from shop_categories where id=cat;if not found then raise exception 'Approved category required';end if;
 select name into parent_name from shop_categories where id=ca.parent_id;
 lock table products in share row exclusive mode;
 if exists(select 1 from products where brand_id=brand and regexp_replace(upper(model_number),'[^A-Z0-9]','','g')=regexp_replace(upper(model),'[^A-Z0-9]','','g')) then raise exception 'Existing model requires variant review';end if;
 perform import_catalogue_drafts(jsonb_build_array(row_data||jsonb_build_object('category',coalesce(parent_name,ca.name))),who);
 select id into pid from products where lower(sku)=lower(trim(row_data->>'sku'));
 update products set brand_id=brand,category_id=cat,model_number=model,subcategory=case when ca.parent_id is null then '' else ca.name end where id=pid;
 update catalogue_reviews set product_id=pid,stage='awaiting_tax_shipping',updated_by=who,updated_at=now() where candidate_key=candidate;return pid;end $$;
-- Publication is explicit. Linked source candidates must have separately confirmed photo and shipping readiness.
create function public.approve_handover_publication(pid uuid,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update catalogue_reviews set stage='ready_for_approval',updated_by=who,updated_at=now() where product_id=pid and stage in ('awaiting_tax_shipping','ready_for_approval','archived');if not found then raise exception 'No pending linked candidate';end if;end $$;
create function public.guard_handover_publish() returns trigger language plpgsql set search_path=public as $$ declare rv catalogue_reviews%rowtype;begin
 if new.active and not old.active then
 select * into rv from catalogue_reviews where product_id=new.id for update;
 if found then
 if rv.stage<>'ready_for_approval' or new.price_paise<=0 or new.hsn is null or new.hsn !~ '^[0-9]{4,8}$' or coalesce(cardinality(new.gallery),0)=0 or not exists(select 1 from shop_brands where id=new.brand_id and active) or not exists(select 1 from shop_categories c where c.id=new.category_id and c.active and (c.parent_id is null or exists(select 1 from shop_categories p where p.id=c.parent_id and p.active))) then raise exception 'Catalogue approval, active taxonomy, tax, price and matched photographs required';end if;
 update catalogue_reviews set stage='published',updated_at=now() where product_id=new.id;
 end if;
 elsif old.active and not new.active then update catalogue_reviews set stage='ready_for_approval',updated_at=now() where product_id=new.id and stage='published';end if;return new;end $$;
create trigger handover_publication_guard before update of active on products for each row execute function guard_handover_publish();
revoke execute on function review_catalogue_batch(text[],text,uuid,text),create_handover_product(text,jsonb,uuid,uuid,text,uuid),approve_handover_publication(uuid,uuid),guard_handover_publish() from public,anon,authenticated;
grant execute on function review_catalogue_batch(text[],text,uuid,text),create_handover_product(text,jsonb,uuid,uuid,text,uuid),approve_handover_publication(uuid,uuid) to service_role;

create function public.archive_handover_product(pid uuid,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) or not exists(select 1 from catalogue_reviews where product_id=pid) then raise exception 'Forbidden or unlinked product';end if;
 update products set active=false where id=pid;
 update catalogue_reviews set stage='archived',updated_by=who,updated_at=now() where product_id=pid;
 end $$;
create function public.append_specification_image(pid uuid,image_url text) returns boolean language plpgsql set search_path=public as $$ begin
 if image_url is null or length(image_url)>2048 or image_url !~ '^https://' then raise exception 'Invalid specification image';end if;
 update products set specification_images=array_append(specification_images,image_url) where id=pid and cardinality(specification_images)<8;return found;end $$;
revoke execute on function archive_handover_product(uuid,uuid),append_specification_image(uuid,text) from public,anon,authenticated;
grant execute on function archive_handover_product(uuid,uuid),append_specification_image(uuid,text) to service_role;

-- ===== 041_business_gst_checkout.sql =====
alter table public.orders add column gst_recipient jsonb;
create function public.gstin_valid(v text) returns boolean language plpgsql immutable set search_path=public as $$
declare a constant text:='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';i integer;n integer;s integer:=0;begin
 if v is null or v !~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$' then return false;end if;
 for i in 1..14 loop n:=(strpos(a,substr(v,i,1))-1)*(case when i%2=1 then 1 else 2 end);s:=s+n/36+n%36;end loop;return substr(a,(36-s%36)%36+1,1)=right(v,1);end $$;
-- Immutable recipient information attached in the same transaction as stock and order creation.
-- This first implementation supports separate addresses within the same approved state;
-- cross-state bill-to/ship-to requires a separately approved place-of-supply policy.
create function public.place_order_v3(rid uuid,cid uuid,rev uuid,ihash text,details jsonb,method text,expected_total bigint,customer_id uuid,recipient jsonb) returns jsonb language plpgsql set search_path=public as $$
declare r jsonb;oid uuid;old_recipient jsonb;bill billing_destinations%rowtype;ship billing_destinations%rowtype;begin
 if recipient is not null and recipient<>'null'::jsonb then
 if jsonb_typeof(recipient)<>'object' or not gstin_valid(recipient->>'gstin') or length(trim(coalesce(recipient->>'business_name',''))) not between 2 and 200 or length(trim(coalesce(recipient->>'address',''))) not between 8 and 500 or length(trim(coalesce(recipient->>'city',''))) not between 2 and 100 or length(trim(coalesce(recipient->>'state',''))) not between 2 and 100 or coalesce(recipient->>'pincode','') !~ '^[1-9][0-9]{5}$' then raise exception 'Invalid GST recipient';end if;
 if not exists(select 1 from billing_settings where id and approved and fee_policy_approved and gstin_valid(gstin) and left(gstin,2)=state_code) then raise exception 'Billing not approved';end if;
 select * into bill from billing_destinations where pincode=recipient->>'pincode' for share;if not found then raise exception 'Billing destination not approved';end if;
 select * into ship from billing_destinations where pincode=details->>'pincode' for share;if not found then raise exception 'Delivery destination not approved';end if;
 if bill.state_code<>left(recipient->>'gstin',2) or ship.state_code<>bill.state_code or lower(trim(bill.state_name))<>lower(trim(recipient->>'state')) or lower(trim(ship.state_name))<>lower(trim(details->>'state')) then raise exception 'GST destination requires review';end if;
 recipient:=jsonb_build_object('gstin',recipient->>'gstin','business_name',recipient->>'business_name','address',recipient->>'address','city',recipient->>'city','state',recipient->>'state','pincode',recipient->>'pincode','state_code',bill.state_code,'verification','format_and_checksum_only');
 else recipient:=null;end if;
 r:=place_order_v2(rid,cid,rev,ihash,details,method,expected_total,customer_id);oid:=(r->>'id')::uuid;
 select gst_recipient into old_recipient from orders where id=oid for update;
 if old_recipient is not null and old_recipient is distinct from recipient then raise exception 'GST recipient conflict';end if;
 if old_recipient is null and recipient is not null then
 if exists(select 1 from invoices where order_id=oid) then raise exception 'Invoice already issued';end if;
 update orders set gst_recipient=recipient where id=oid;
 end if;return r;end $$;
create function public.guard_gst_recipient() returns trigger language plpgsql set search_path=public as $$ begin if old.gst_recipient is not null and new.gst_recipient is distinct from old.gst_recipient then raise exception 'Historical GST recipient cannot change';end if;return new;end $$;
create trigger gst_recipient_immutable before update of gst_recipient on orders for each row execute function guard_gst_recipient();
-- The existing invoice RPC snapshots the entire order. Prevent manual overrides of a captured business destination.
create function public.guard_gst_invoice() returns trigger language plpgsql set search_path=public as $$ declare r jsonb;begin select gst_recipient into r from orders where id=new.order_id;if r is not null and (new.snapshot->'order'->'gst_recipient' is distinct from r or new.snapshot->>'destination_code' is distinct from r->>'state_code') then raise exception 'Invoice destination differs from approved recipient snapshot';end if;return new;end $$;
create trigger gst_invoice_guard before insert on invoices for each row execute function guard_gst_invoice();
revoke execute on function gstin_valid(text),place_order_v3(uuid,uuid,uuid,text,jsonb,text,bigint,uuid,jsonb),guard_gst_recipient(),guard_gst_invoice() from public,anon,authenticated;
grant execute on function place_order_v3(uuid,uuid,uuid,text,jsonb,text,bigint,uuid,jsonb) to service_role;

-- ===== 042_print_devices_inventory_reminders.sql =====
-- Additive commissioning controls. Existing invoice and label jobs are retained.
create table public.print_devices (
 station text primary key check(station ~ '^[a-zA-Z0-9_-]{1,64}$'),
 token_hash text not null check(token_hash ~ '^[0-9a-f]{64}$'), enabled boolean not null default false,
 manufacturer text not null default '', model text not null default '', connection text not null default 'USB' check(connection in ('USB','Ethernet','Wi-Fi','Bluetooth','Other')),
 invoice_printer text not null default '', label_printer text not null default '',
 last_seen timestamptz, installed_printers jsonb not null default '[]',
 updated_at timestamptz not null default now()
);
create table public.inventory_hourly_reports (
 hour_start timestamptz primary key, recipient text not null, sender text not null, snapshot jsonb not null,
 status text not null check(status in ('running','accepted','review','retry')), attempts integer not null default 1,
 next_attempt_at timestamptz not null default now(), provider_id text, error text, updated_at timestamptz not null default now()
);
create table public.courier_preference (id boolean primary key check(id), strategy text not null check(strategy in ('cheapest','fastest','balanced')), extra_paise_per_day integer not null check(extra_paise_per_day between 0 and 100000), updated_at timestamptz not null default now());
insert into courier_preference values(true,'cheapest',0,now());
do $$ declare t text;begin foreach t in array array['print_devices','inventory_hourly_reports','courier_preference'] loop execute format('alter table %I enable row level security',t);execute format('revoke all on %I from public,anon,authenticated',t);execute format('grant select,insert,update,delete on %I to service_role',t);end loop;end $$;
-- Keep one statutory record/job per sale and document; reprints release the existing job only after explicit inspection.
create function public.authorize_document_reprint(jid bigint,who uuid,why text) returns boolean language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) or length(trim(coalesce(why,''))) not between 5 and 300 then raise exception 'Forbidden or missing reason';end if;
 update print_jobs set status='ready',auto_eligible=true,claim_token=null,station=null,claimed_at=null,acknowledged_at=null,error=null where id=jid and status in ('submitted','review');
 if not found then return false;end if;
 insert into automation_audit(actor,action) values(who,'Authorized document reprint '||jid||': '||why);return true;
end $$;
-- Registered agents claim only documents assigned to a configured OS printer. No automatic reprint of expired claims.
create function public.claim_registered_print_job(station_name text,credential_hash text) returns setof print_jobs language plpgsql set search_path=public as $$
declare device print_devices%rowtype;begin
 select * into device from print_devices where station=station_name and enabled and token_hash=credential_hash for update;
 if not found then raise exception 'Unauthorized station';end if;
 update print_jobs set status='review',error='Station acknowledgement missing; inspect printer before requeue' where status='claimed' and claimed_at<now()-interval '15 minutes';
 return query update print_jobs p set status='claimed',station=station_name,claim_token=gen_random_uuid(),claimed_at=now(),error=null where p.id=(select q.id from print_jobs q where q.status='ready' and q.auto_eligible and (q.kind='invoice' and device.invoice_printer<>'' and exists(select 1 from invoices i where i.order_id=q.order_id) or q.kind='label' and device.label_printer<>'' and exists(select 1 from shipments s where s.order_id=q.order_id and s.awb is not null and s.label_url is not null)) order by q.created_at,q.id for update skip locked limit 1) returning p.*;
end $$;
create function public.claim_inventory_hourly_report(to_email text,from_email text) returns setof inventory_hourly_reports language plpgsql set search_path=public as $$
declare h timestamptz:=date_trunc('hour',now(),'Asia/Kolkata'); s jsonb; previous_count bigint; issue_count bigint;begin
 perform pg_advisory_xact_lock(hashtext('pt-inventory-hourly-report'));
 update inventory_hourly_reports set status='review',error='Interrupted email; inspect provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 if exists(select 1 from inventory_hourly_reports where status='running') then return;end if;
 update inventory_hourly_reports set status='review',error='Retry window ended',updated_at=now() where status='retry' and hour_start<h;
 return query update inventory_hourly_reports r set status='running',attempts=r.attempts+1,updated_at=now() where r.hour_start=h and r.status='retry' and r.next_attempt_at<=now() and r.attempts<3 and r.recipient=to_email and r.sender=from_email returning r.*;
 if found then return;end if;
 if exists(select 1 from inventory_hourly_reports where hour_start=h) then return;end if;
 select coalesce((snapshot->>'issue_count')::bigint,0) into previous_count from inventory_hourly_reports where status='accepted' and recipient=to_email and sender=from_email order by hour_start desc limit 1;
 select jsonb_build_object('issue_count',count(*) filter(where stock<=5 or hsn is null or hsn !~ '^[0-9]{4,8}$'),'low_stock',count(*) filter(where stock between 1 and 5),'out_of_stock',count(*) filter(where stock=0),'missing_hsn',count(*) filter(where hsn is null or hsn !~ '^[0-9]{4,8}$'),'items',(select coalesce(jsonb_agg(to_jsonb(i)),'[]'::jsonb) from (select sku,name,stock,(hsn is null or hsn !~ '^[0-9]{4,8}$') as missing_hsn from products where active and (stock<=5 or hsn is null or hsn !~ '^[0-9]{4,8}$') order by stock,sku limit 25)i)) into s from products where active;
 issue_count:=(s->>'issue_count')::bigint;if issue_count=0 and coalesce(previous_count,0)=0 then return;end if;
 return query insert into inventory_hourly_reports(hour_start,recipient,sender,snapshot,status) values(h,to_email,from_email,s,'running') returning *;
end $$;
alter table operations_lane drop constraint operations_lane_lane_check;
alter table operations_lane add constraint operations_lane_lane_check check(lane between 0 and 21);
create or replace function public.advance_operations_lane() returns int language sql set search_path=public as $$ update operations_lane set lane=(lane+1)%22 where id returning lane $$;
revoke execute on function authorize_document_reprint(bigint,uuid,text),claim_registered_print_job(text,text),claim_inventory_hourly_report(text,text) from public,anon,authenticated;
grant execute on function authorize_document_reprint(bigint,uuid,text),claim_registered_print_job(text,text),claim_inventory_hourly_report(text,text) to service_role;

-- ===== 043_receiving_pricing_thresholds.sql =====
-- Navigation metadata only. Do not change existing active flags or approved product classifications.
insert into shop_brands(name,slug,active,display_order) values ('Eastman','eastman',true,50),('Turtle','turtle',true,60),('Eibenstock','eibenstock',true,70),('Stellar','stellar',true,80) on conflict do nothing;
-- Receiving journal, NOT a FIFO remaining-quantity ledger. Existing products.stock stays authoritative.
create table public.stock_receipts(id uuid primary key,product_id uuid not null references products(id),supplier text not null check(length(trim(supplier)) between 1 and 160),lot_reference text not null check(length(trim(lot_reference)) between 1 and 100),purchase_date date not null,quantity integer not null check(quantity between 1 and 100000),hsn text not null check(hsn ~ '^[0-9]{4,8}$'),gst_bps integer not null check(gst_bps between 0 and 10000),requested_by uuid not null references auth.users(id),status text not null default 'pending' check(status in ('pending','approved','rejected')),reviewed_by uuid references auth.users(id),reviewed_at timestamptz,created_at timestamptz not null default now(),unique(product_id,supplier,lot_reference));
create table public.stock_receipt_costs(receipt_id uuid primary key references stock_receipts(id),unit_purchase_paise bigint not null check(unit_purchase_paise between 0 and 100000000),purchase_gst_bps integer not null check(purchase_gst_bps between 0 and 10000));
create table public.stock_thresholds(product_id uuid primary key references products(id),low integer not null check(low between 1 and 1000000),critical integer not null check(critical between 0 and low),updated_by uuid not null references auth.users(id),updated_at timestamptz not null default now());
create table public.offline_prices(product_id uuid primary key references products(id),price_paise bigint not null check(price_paise between 1 and 100000000),gst_bps integer not null check(gst_bps between 0 and 10000),updated_by uuid not null references auth.users(id),updated_at timestamptz not null default now());
do $$ declare t text;begin foreach t in array array['stock_receipts','stock_receipt_costs','stock_thresholds','offline_prices'] loop execute format('alter table %I enable row level security',t);execute format('revoke all on %I from public,anon,authenticated',t);execute format('grant select,insert,update,delete on %I to service_role',t);end loop;end $$;
create function public.request_stock_receipt(who uuid,rid uuid,pid uuid,supplier_name text,lot text,purchased date,qty integer) returns void language plpgsql set search_path=public as $$ declare p products%rowtype;begin
 if not exists(select 1 from admins where user_id=who) then perform require_department(who,'stock');end if;
 select * into p from products where id=pid for update;if not found or p.hsn is null or p.hsn !~ '^[0-9]{4,8}$' or purchased is null or purchased>(now() at time zone 'Asia/Kolkata')::date then raise exception 'Confirm product HSN and receipt date';end if;
 insert into stock_receipts(id,product_id,supplier,lot_reference,purchase_date,quantity,hsn,gst_bps,requested_by) values(rid,pid,trim(supplier_name),trim(lot),purchased,qty,p.hsn,p.gst_bps,who);
end $$;
create function public.review_stock_receipt(who uuid,rid uuid,approve boolean,cost bigint,purchase_tax integer) returns void language plpgsql set search_path=public as $$ declare r stock_receipts%rowtype;p products%rowtype;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into r from stock_receipts where id=rid for update;if not found or r.status<>'pending' then raise exception 'Receipt not pending';end if;
 if approve then
 select * into p from products where id=r.product_id for update;if not found or p.hsn is distinct from r.hsn or p.gst_bps is distinct from r.gst_bps then raise exception 'Product tax classification changed; reject and resubmit';end if;
 insert into stock_receipt_costs values(rid,cost,purchase_tax);
 perform adjust_product_stock(r.product_id,r.quantity,'Approved receipt '||rid::text,who);
 end if;
 update stock_receipts set status=case when approve then 'approved' else 'rejected' end,reviewed_by=who,reviewed_at=now() where id=rid;
 insert into commerce_audit(actor,action,detail) values(who,'stock_receipt_review',jsonb_build_object('receipt',rid,'approved',approve));
end $$;
create function public.save_stock_threshold(who uuid,pid uuid,low_qty integer,critical_qty integer) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 insert into stock_thresholds(product_id,low,critical,updated_by) values(pid,low_qty,critical_qty,who) on conflict(product_id) do update set low=excluded.low,critical=excluded.critical,updated_by=who,updated_at=now();end $$;
create function public.save_offline_price(who uuid,pid uuid,expected_online bigint,expected_gst integer,offline_gross bigint,why text) returns void language plpgsql set search_path=public as $$ declare p products%rowtype; prior jsonb; after_row jsonb;begin
 if not exists(select 1 from admins where user_id=who) or length(trim(coalesce(why,''))) not between 3 and 300 then raise exception 'Forbidden';end if;
 select * into p from products where id=pid for update;if not found or p.price_paise is distinct from expected_online or p.gst_bps is distinct from expected_gst or (p.reference_mrp_paise is not null and offline_gross>p.reference_mrp_paise) then raise exception 'Price changed or exceeds MRP';end if;
 select to_jsonb(o) into prior from offline_prices o where product_id=pid;
 insert into offline_prices(product_id,price_paise,gst_bps,updated_by) values(pid,offline_gross,p.gst_bps,who) on conflict(product_id) do update set price_paise=excluded.price_paise,gst_bps=excluded.gst_bps,updated_by=who,updated_at=now() returning to_jsonb(offline_prices) into after_row;
 insert into pricing_audit(product_id,actor,before_values,after_values,reason) values(pid,who,coalesce(prior,'{}'::jsonb),after_row,'Offline price: '||trim(why));end $$;
revoke execute on function request_stock_receipt(uuid,uuid,uuid,text,text,date,integer),review_stock_receipt(uuid,uuid,boolean,bigint,integer),save_stock_threshold(uuid,uuid,integer,integer),save_offline_price(uuid,uuid,bigint,integer,bigint,text) from public,anon,authenticated;
grant execute on function request_stock_receipt(uuid,uuid,uuid,text,text,date,integer),review_stock_receipt(uuid,uuid,boolean,bigint,integer),save_stock_threshold(uuid,uuid,integer,integer),save_offline_price(uuid,uuid,bigint,integer,bigint,text) to service_role;
create or replace function public.claim_inventory_hourly_report(to_email text,from_email text) returns setof inventory_hourly_reports language plpgsql set search_path=public as $$
declare h timestamptz:=date_trunc('hour',now(),'Asia/Kolkata'); s jsonb; previous_count bigint; issue_count bigint;begin
 perform pg_advisory_xact_lock(hashtext('pt-inventory-hourly-report'));
 update inventory_hourly_reports set status='review',error='Interrupted email; inspect provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 if exists(select 1 from inventory_hourly_reports where status='running') then return;end if;
 update inventory_hourly_reports set status='review',error='Retry window ended',updated_at=now() where status='retry' and hour_start<h;
 return query update inventory_hourly_reports r set status='running',attempts=r.attempts+1,updated_at=now() where r.hour_start=h and r.status='retry' and r.next_attempt_at<=now() and r.attempts<3 and r.recipient=to_email and r.sender=from_email returning r.*;
 if found then return;end if;
 if exists(select 1 from inventory_hourly_reports where hour_start=h) then return;end if;
 select coalesce((snapshot->>'issue_count')::bigint,0) into previous_count from inventory_hourly_reports where status='accepted' and recipient=to_email and sender=from_email order by hour_start desc limit 1;
 with severity as (select p.sku,p.name,p.stock,(p.hsn is null or p.hsn !~ '^[0-9]{4,8}$') missing_hsn,case when p.stock=0 then 'out' when p.stock<=coalesce(t.critical,0) then 'critical' when p.stock<=coalesce(t.low,5) then 'low' else 'normal' end severity from products p left join stock_thresholds t on t.product_id=p.id where p.active)
 select jsonb_build_object('issue_count',count(*) filter(where severity<>'normal' or missing_hsn),'low_stock',count(*) filter(where severity='low'),'critical_stock',count(*) filter(where severity='critical'),'out_of_stock',count(*) filter(where severity='out'),'missing_hsn',count(*) filter(where missing_hsn),'items',(select coalesce(jsonb_agg(to_jsonb(i)),'[]'::jsonb) from (select * from severity where severity<>'normal' or missing_hsn order by stock,sku limit 25)i)) into s from severity;
 issue_count:=(s->>'issue_count')::bigint;if issue_count=0 and coalesce(previous_count,0)=0 then return;end if;
 return query insert into inventory_hourly_reports(hour_start,recipient,sender,snapshot,status) values(h,to_email,from_email,s,'running') returning *;
end $$;
-- Private source files may be commissioned explicitly for a staging or authorized deployment.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('private-catalogue-source','private-catalogue-source',false,20971520,array['application/json','application/pdf','image/jpeg','image/png']) on conflict(id) do nothing;
do $$ begin if exists(select 1 from storage.buckets where id='private-catalogue-source' and public) then raise exception 'Private source bucket must not be public'; end if;end $$;
create policy pt_private_source_no_customer_access on storage.objects as restrictive for all to anon,authenticated using (bucket_id<>'private-catalogue-source') with check (bucket_id<>'private-catalogue-source');

-- ===== 044_merchant_profile.sql =====
-- Private merchant profile; billing_settings remains the sole statutory invoice configuration.
create table public.merchant_profile(
 id boolean primary key default true check(id),
 legal_name text not null check(length(trim(legal_name)) between 2 and 200),
 trade_name text not null check(length(trim(trade_name)) between 2 and 200),
 registered_address text not null check(length(trim(registered_address)) between 8 and 500),
 gstin text not null check(public.gstin_valid(gstin)),
 state_code text not null check(state_code ~ '^[0-9]{2}$' and left(gstin,2)=state_code),
 pan_recorded_name text check(pan_recorded_name is null or length(trim(pan_recorded_name)) between 2 and 200),
 consistency_reported boolean not null default false,
 surname_review_acknowledged boolean not null default false,
 updated_by uuid not null references auth.users(id),updated_at timestamptz not null default now()
);
create table public.merchant_provider_review(
 provider text primary key check(provider in ('cashfree','shiprocket')),
 status text not null check(status in ('not_submitted','pending','provider_approval_reported','action_required')),
 evidence_reference text check(evidence_reference is null or length(trim(evidence_reference)) between 3 and 200),
 updated_by uuid not null references auth.users(id),updated_at timestamptz not null default now(),
 check(status <> 'provider_approval_reported' or evidence_reference is not null)
);
create table public.merchant_review_audit(id bigint generated always as identity primary key, actor uuid not null references auth.users(id), event text not null, detail jsonb not null default '{}'::jsonb, created_at timestamptz not null default now());
do $$ declare t text; begin foreach t in array array['merchant_profile','merchant_provider_review','merchant_review_audit'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on table public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on table public.%I to service_role',t);end loop;end $$;
grant usage,select on sequence public.merchant_review_audit_id_seq to service_role;
create function public.save_merchant_profile(who uuid,legal text,trade text,address text,tax_id text,region text,pan_name text,reported boolean,acknowledged boolean,stage_billing boolean) returns text language plpgsql set search_path=public as $$
declare b billing_settings%rowtype; changed boolean; begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Owner required';end if;
 if not gstin_valid(tax_id) or region is null or left(tax_id,2)<>region then raise exception 'Invalid GST identity';end if;
 if stage_billing then
  select * into b from billing_settings where id for update;if not found then raise exception 'Billing settings unavailable';end if;
  changed:=(b.seller_name,b.seller_address,b.gstin,b.state_code) is distinct from (trim(legal),trim(address),tax_id,region);
  if changed and (b.approved or b.fee_policy_approved) then raise exception 'Approved billing differs; use existing owner billing amendment procedure';end if;
  if changed then update billing_settings set seller_name=trim(legal),seller_address=trim(address),gstin=tax_id,state_code=region,approved=false,fee_policy_approved=false where id;end if;
 end if;
 insert into merchant_profile(id,legal_name,trade_name,registered_address,gstin,state_code,pan_recorded_name,consistency_reported,surname_review_acknowledged,updated_by) values(true,trim(legal),trim(trade),trim(address),tax_id,region,nullif(trim(pan_name),''),reported,acknowledged,who)
 on conflict(id) do update set legal_name=excluded.legal_name,trade_name=excluded.trade_name,registered_address=excluded.registered_address,gstin=excluded.gstin,state_code=excluded.state_code,pan_recorded_name=excluded.pan_recorded_name,consistency_reported=excluded.consistency_reported,surname_review_acknowledged=excluded.surname_review_acknowledged,updated_by=who,updated_at=now();
 insert into merchant_review_audit(actor,event,detail) values(who,'profile_saved',jsonb_build_object('billing_stage_requested',stage_billing,'identity_consistency_reported',reported,'surname_review_acknowledged',acknowledged));
 return case when stage_billing then 'billing_staged_or_unchanged' else 'profile_saved' end;
end $$;
create function public.record_merchant_provider_review(who uuid,p text,s text,ref text) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Owner required';end if;
 insert into merchant_provider_review(provider,status,evidence_reference,updated_by) values(p,s,nullif(trim(ref),''),who) on conflict(provider) do update set status=excluded.status,evidence_reference=excluded.evidence_reference,updated_by=who,updated_at=now();
 insert into merchant_review_audit(actor,event,detail) values(who,'provider_review_recorded',jsonb_build_object('provider',p,'status',s));
end $$;
revoke all on function public.save_merchant_profile(uuid,text,text,text,text,text,text,boolean,boolean,boolean), public.record_merchant_provider_review(uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.save_merchant_profile(uuid,text,text,text,text,text,text,boolean,boolean,boolean),public.record_merchant_provider_review(uuid,text,text,text) to service_role;

-- ===== 045_fifo_stock_lots.sql =====
-- Stock remains authoritative in products. These lots shadow every stock mutation atomically.
-- Existing quantities have no reliable historical batch attribution; never assume receipt or current product costs.
lock table public.products in share row exclusive mode;
create table public.inventory_lots(
 id uuid primary key default gen_random_uuid(),product_id uuid not null references products(id),
 receipt_id uuid unique references stock_receipts(id),origin text not null check(origin in ('opening','receipt','unattributed')),
 received_quantity integer not null check(received_quantity>0),remaining_quantity integer not null check(remaining_quantity between 0 and received_quantity),
 unit_purchase_paise bigint check(unit_purchase_paise between 0 and 100000000),purchase_gst_bps integer check(purchase_gst_bps between 0 and 10000),
 hsn text,gst_bps integer,received_at timestamptz not null default clock_timestamp(),
 check((origin='receipt' and receipt_id is not null and unit_purchase_paise is not null and purchase_gst_bps is not null) or (origin<>'receipt' and receipt_id is null and unit_purchase_paise is null and purchase_gst_bps is null)));
create index inventory_lots_fifo_idx on inventory_lots(product_id,received_at,id) where remaining_quantity>0;
create table public.inventory_lot_movements(
 id uuid primary key default gen_random_uuid(),lot_id uuid not null references inventory_lots(id),product_id uuid not null references products(id),
 order_id uuid references orders(id),kind text not null check(kind in ('opening','receipt','unattributed_in','reserve','adjust_out','release')),
 quantity integer not null check(quantity>0),unit_purchase_paise bigint,purchase_gst_bps integer,
 reverses_id uuid unique references inventory_lot_movements(id),created_at timestamptz not null default clock_timestamp(),
 check((kind='release' and reverses_id is not null and order_id is not null) or (kind<>'release' and reverses_id is null)));
create index inventory_lot_order_idx on inventory_lot_movements(order_id,product_id) where order_id is not null;
alter table inventory_lots enable row level security;alter table inventory_lot_movements enable row level security;
revoke all on inventory_lots,inventory_lot_movements from public,anon,authenticated;
grant select,insert,update on inventory_lots to service_role;grant select,insert on inventory_lot_movements to service_role;
with opening as (insert into inventory_lots(product_id,origin,received_quantity,remaining_quantity,hsn,gst_bps) select id,'opening',stock,stock,hsn,gst_bps from products where stock>0 returning *)
insert into inventory_lot_movements(lot_id,product_id,kind,quantity) select id,product_id,'opening',received_quantity from opening;
create function public.track_inventory_lots() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare before_qty integer;delta integer;need integer;take_qty integer;source text:=coalesce(current_setting('pt.lot_source',true),'');ref text:=nullif(current_setting('pt.lot_reference',true),'');ref_id uuid; lot inventory_lots%rowtype; receipt stock_receipts%rowtype; cost stock_receipt_costs%rowtype; mov inventory_lot_movements%rowtype; lotid uuid; tracked bigint; origin_name text;movement_kind text;begin
 before_qty:=case when tg_op='INSERT' then 0 else old.stock end;delta:=new.stock-before_qty;
 if delta=0 then return new;end if;
 select coalesce(sum(remaining_quantity),0) into tracked from inventory_lots where product_id=new.id;
 if tracked<>before_qty then raise exception 'Inventory lot balance mismatch: inspect before stock mutation';end if;
 if source not in ('','receipt','order','release') then raise exception 'Invalid stock context';end if;
 if source<>'' then ref_id:=ref::uuid;if ref_id is null then raise exception 'Missing stock context reference';end if;end if;
 if delta>0 then
  if source='order' then raise exception 'Invalid reservation delta';end if;
  if source='release' and exists(select 1 from inventory_lot_movements where order_id=ref_id and product_id=new.id and kind='reserve') then
   -- A new unpaid reservation is restored to its original lots exactly once.
   need:=delta;
   for mov in select * from inventory_lot_movements where order_id=ref_id and product_id=new.id and kind='reserve' order by id loop
    if exists(select 1 from inventory_lot_movements where reverses_id=mov.id) or mov.quantity>need then raise exception 'Reservation release conflict';end if;
    update inventory_lots set remaining_quantity=remaining_quantity+mov.quantity where id=mov.lot_id and product_id=new.id;
    if not found then raise exception 'Original lot missing';end if;
    insert into inventory_lot_movements(lot_id,product_id,order_id,kind,quantity,unit_purchase_paise,purchase_gst_bps,reverses_id) values(mov.lot_id,new.id,ref_id,'release',mov.quantity,mov.unit_purchase_paise,mov.purchase_gst_bps,mov.id);
    need:=need-mov.quantity;
   end loop;
   if need<>0 then raise exception 'Reservation release quantity mismatch';end if;
  else
   if source='receipt' then
    select * into receipt from stock_receipts where id=ref_id and product_id=new.id and status='pending';if not found or receipt.quantity<>delta then raise exception 'Invalid receipt lot';end if;
    select * into cost from stock_receipt_costs where receipt_id=ref_id;if not found then raise exception 'Receipt cost missing';end if;
    origin_name:='receipt';movement_kind:='receipt';
   else origin_name:='unattributed';movement_kind:='unattributed_in';end if;
   insert into inventory_lots(product_id,receipt_id,origin,received_quantity,remaining_quantity,unit_purchase_paise,purchase_gst_bps,hsn,gst_bps)
   values(new.id,case when source='receipt' then ref_id end,origin_name,delta,delta,cost.unit_purchase_paise,cost.purchase_gst_bps,new.hsn,new.gst_bps) returning id into lotid;
   insert into inventory_lot_movements(lot_id,product_id,order_id,kind,quantity,unit_purchase_paise,purchase_gst_bps) values(lotid,new.id,case when source='release' then ref_id end,movement_kind,delta,cost.unit_purchase_paise,cost.purchase_gst_bps);
  end if;
 else
  if source in ('receipt','release') then raise exception 'Invalid stock decrement';end if;
  if source='order' and not exists(select 1 from orders where id=ref_id and status='pending') then raise exception 'Invalid reservation order';end if;
  need:=-delta;
  for lot in select * from inventory_lots where product_id=new.id and remaining_quantity>0 order by received_at,id for update loop
   exit when need=0;take_qty:=least(need,lot.remaining_quantity);
   update inventory_lots set remaining_quantity=remaining_quantity-take_qty where id=lot.id;
   insert into inventory_lot_movements(lot_id,product_id,order_id,kind,quantity,unit_purchase_paise,purchase_gst_bps) values(lot.id,new.id,case when source='order' then ref_id end,case when source='order' then 'reserve' else 'adjust_out' end,take_qty,lot.unit_purchase_paise,lot.purchase_gst_bps);
   need:=need-take_qty;
  end loop;
  if need<>0 then raise exception 'Insufficient FIFO lot balance';end if;
 end if;
 select coalesce(sum(remaining_quantity),0) into tracked from inventory_lots where product_id=new.id;
 if tracked<>new.stock then raise exception 'Inventory lot balance mismatch after mutation';end if;
 return new;
end $$;
create trigger pt_track_inventory_lots after insert or update of stock on products for each row execute function track_inventory_lots();
revoke execute on function track_inventory_lots() from public,anon,authenticated;
-- Read-only audit; monetary amounts intentionally not written to invoice/customer records.
create function public.inventory_lot_health(who uuid) returns jsonb language plpgsql stable set search_path=public as $$
declare result jsonb;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 with q as (select p.id,p.stock,coalesce(sum(l.remaining_quantity),0) lot_stock,coalesce(sum(l.remaining_quantity) filter(where l.unit_purchase_paise is null),0) unknown_units,coalesce(sum(l.remaining_quantity::bigint*l.unit_purchase_paise),0) known_value from products p left join inventory_lots l on l.product_id=p.id group by p.id,p.stock)
 select jsonb_build_object('skus',count(*),'mismatches',count(*) filter(where stock<>lot_stock),'available_units',coalesce(sum(stock),0),'unknown_cost_units',coalesce(sum(unknown_units),0),'known_value_ex_gst_paise',coalesce(sum(known_value),0)) into result from q;return result;
end $$;
create function public.inventory_order_costs(who uuid,from_day date,to_day date) returns table(order_id uuid,sku text,qty integer,product_net_paise bigint,known_purchase_paise bigint,unpriced_units bigint,product_margin_before_expenses_paise bigint) language plpgsql stable set search_path=public as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if from_day is null or to_day is null or to_day<from_day or to_day-from_day>366 then raise exception 'Invalid date range';end if;
 return query select o.id,i.sku,i.quantity,i.unit_paise*i.quantity-i.tax_paise,coalesce(a.known_cost,0),i.quantity::bigint-coalesce(a.known_qty,0),case when a.known_qty=i.quantity and not exists(select 1 from return_requests r where r.order_id=o.id and r.item_id=i.id) then i.unit_paise*i.quantity-i.tax_paise-a.known_cost end
 from orders o join order_items i on i.order_id=o.id join invoices inv on inv.order_id=o.id
 left join lateral(select sum(m.quantity::bigint*m.unit_purchase_paise)::bigint known_cost,sum(m.quantity) filter(where m.unit_purchase_paise is not null) known_qty from inventory_lot_movements m where m.order_id=o.id and m.product_id=i.product_id and m.kind='reserve' and not exists(select 1 from inventory_lot_movements rev where rev.reverses_id=m.id))a on true
 where o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and (o.confirmed_at at time zone 'Asia/Kolkata')::date between from_day and to_day order by o.confirmed_at desc,i.id limit 500;
end $$;
revoke execute on function inventory_lot_health(uuid),inventory_order_costs(uuid,date,date) from public,anon,authenticated;
grant execute on function inventory_lot_health(uuid),inventory_order_costs(uuid,date,date) to service_role;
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
  perform set_config('pt.lot_source','order',true);perform set_config('pt.lot_reference',oid::text,true);
  update products set stock=stock-it.quantity where id=p.id;
  perform set_config('pt.lot_source','',true);perform set_config('pt.lot_reference','',true);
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
create or replace function public.review_stock_receipt(who uuid,rid uuid,approve boolean,cost bigint,purchase_tax integer) returns void language plpgsql set search_path=public as $$ declare r stock_receipts%rowtype;p products%rowtype;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into r from stock_receipts where id=rid for update;if not found or r.status<>'pending' then raise exception 'Receipt not pending';end if;
 if approve then
 select * into p from products where id=r.product_id for update;if not found or p.hsn is distinct from r.hsn or p.gst_bps is distinct from r.gst_bps then raise exception 'Product tax classification changed; reject and resubmit';end if;
 insert into stock_receipt_costs values(rid,cost,purchase_tax);
 perform set_config('pt.lot_source','receipt',true);perform set_config('pt.lot_reference',rid::text,true);
 perform adjust_product_stock(r.product_id,r.quantity,'Approved receipt '||rid::text,who);
 perform set_config('pt.lot_source','',true);perform set_config('pt.lot_reference','',true);
 end if;
 update stock_receipts set status=case when approve then 'approved' else 'rejected' end,reviewed_by=who,reviewed_at=now() where id=rid;
 insert into commerce_audit(actor,action,detail) values(who,'stock_receipt_review',jsonb_build_object('receipt',rid,'approved',approve));
end $$;
create or replace function public.release_unpaid_order(oid uuid) returns void language plpgsql set search_path=public as $$
declare o orders%rowtype; i record;
begin select * into o from orders where id=oid for update; if not found or o.status<>'pending' or o.payment_status<>'unpaid' or o.payment_method<>'prepaid' then raise exception 'Not releasable'; end if;
for i in select * from order_items where order_id=oid order by product_id loop
 perform set_config('pt.lot_source','release',true);perform set_config('pt.lot_reference',oid::text,true);
 update products set stock=stock+i.quantity where id=i.product_id;
 perform set_config('pt.lot_source','',true);perform set_config('pt.lot_reference','',true);
 end loop;
update orders set status='cancelled' where id=oid; end $$;

-- ===== 046_configurable_printing.sql =====
-- Managed routing is opt-in; existing deployments retain legacy routing until commissioned.
create table public.print_policy(id boolean primary key check(id), mode text not null check(mode in ('legacy','label-only','standard','advanced')), updated_at timestamptz not null default now());
insert into print_policy(id,mode) values(true,'legacy');
create table public.printer_profiles(
 id uuid primary key default gen_random_uuid(), station text not null references print_devices(station), kind text not null check(kind in ('invoice','label')),
 printer_name text not null check(length(printer_name) between 1 and 200), manufacturer text not null check(length(manufacturer)<=100), model text not null check(length(model)<=100), driver text not null check(length(driver)<=150),
 connection text not null check(connection in ('USB','Ethernet','Wi-Fi','Windows shared','Bluetooth','IPP via OS','Other')),
 width_mm numeric(7,2) not null check(width_mm between 30 and 500), height_mm numeric(7,2) not null check(height_mm between 30 and 600), dpi integer not null check(dpi between 72 and 1200),
 priority integer not null check(priority between 1 and 999), enabled boolean not null default false, commissioned_at timestamptz, commissioned_by uuid, created_at timestamptz not null default now(),
 check(kind<>'invoice' or (width_mm=210 and height_mm=297)), check(kind<>'label' or (width_mm between 50 and 210 and height_mm between 50 and 297))
);
create table public.print_submission_attempts(
 claim_token uuid primary key, job_id bigint not null references print_jobs(id), station text not null, profile_id uuid not null references printer_profiles(id), route jsonb not null,
 claimed_at timestamptz not null default now(), outcome text check(outcome in ('submitted','review')), acknowledged_at timestamptz,
 document_sha256 text check(document_sha256 ~ '^[0-9a-f]{64}$'), physical_confirmed_at timestamptz, physical_confirmed_by uuid
);
alter table print_jobs add column route_snapshot jsonb;
alter table print_devices add column agent_version integer not null default 1;
create index printer_profiles_routes on printer_profiles(kind,priority,id) where enabled and commissioned_at is not null;
create index print_attempts_job on print_submission_attempts(job_id,claimed_at desc);
do $$ declare t text;begin foreach t in array array['print_policy','printer_profiles','print_submission_attempts'] loop execute format('alter table %I enable row level security',t);execute format('revoke all on %I from public,anon,authenticated',t);execute format('grant select,insert,update on %I to service_role',t);end loop;end $$;
create function public.set_print_policy(who uuid,new_mode text) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 perform 1 from print_policy where id for update;
 if exists(select 1 from print_jobs where status='claimed') then raise exception 'Resolve active claims first';end if;
 if new_mode='legacy' then raise exception 'Use managed modes; legacy is migration compatibility only';end if;
 update print_policy set mode=new_mode,updated_at=now() where id;
 insert into automation_audit(actor,action) values(who,'Print policy: '||new_mode);
end $$;
create function public.commission_printer_profile(who uuid,pid uuid,physical_ok boolean) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) or physical_ok is distinct from true then raise exception 'Owner physical inspection required';end if;
 perform 1 from print_policy where id for update;
 perform 1 from print_devices d join printer_profiles p on p.station=d.station where p.id=pid for update of d;
 update printer_profiles p set enabled=true,commissioned_at=now(),commissioned_by=who where p.id=pid and exists(select 1 from print_devices d where d.station=p.station and d.enabled and d.agent_version>=2 and d.last_seen>now()-interval '90 seconds' and d.installed_printers ? p.printer_name);
 if not found then raise exception 'Printer not discovered by updated agent';end if;
 insert into automation_audit(actor,action) values(who,'Commissioned printer profile '||pid);
end $$;
create function public.disable_printer_profile(who uuid,pid uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 perform 1 from print_policy where id for update;
 if exists(select 1 from print_jobs where status='claimed' and route_snapshot->>'profile_id'=pid::text) then raise exception 'Resolve active claims first';end if;
 update printer_profiles set enabled=false,commissioned_at=null,commissioned_by=null where id=pid;
 if not found then raise exception 'Profile not found';end if;
 insert into automation_audit(actor,action) values(who,'Disabled printer profile '||pid);
end $$;
-- Old callers must not bypass managed mode. Keep function permissions service-only.
alter function public.claim_print_job(text) rename to claim_print_job_legacy;
alter function public.claim_registered_print_job(text,text) rename to claim_registered_print_job_legacy;
create function public.claim_print_job(station_name text) returns setof print_jobs language plpgsql set search_path=public as $$ declare m text;begin
 select mode into m from print_policy where id for share;
 if m<>'legacy' then return;end if;
 return query select * from claim_print_job_legacy(station_name);
end $$;
create function public.claim_registered_print_job(station_name text,credential_hash text) returns setof print_jobs language plpgsql set search_path=public as $$ declare m text;begin
 select mode into m from print_policy where id for share;
 if m<>'legacy' then return;end if;
 return query select * from claim_registered_print_job_legacy(station_name,credential_hash);
end $$;
create function public.claim_profiled_print_job(station_name text,credential_hash text) returns setof print_jobs language plpgsql set search_path=public as $$
declare m text;device print_devices%rowtype; chosen print_jobs%rowtype; r printer_profiles%rowtype; route jsonb;begin
 -- Serialize route selection and policy changes; no route changes after claim.
 select mode into m from print_policy where id for update;
 if m='legacy' then return query select * from claim_registered_print_job_legacy(station_name,credential_hash);return;end if;
 select * into device from print_devices where station=station_name and enabled and token_hash=credential_hash and agent_version>=2 and last_seen>now()-interval '90 seconds' for update;
 if not found then raise exception 'Unauthorized or stale station';end if;
 update print_jobs set status='review',error='Station acknowledgement missing; inspect printer before requeue' where status='claimed' and claimed_at<now()-interval '15 minutes';
 update print_submission_attempts a set outcome='review',acknowledged_at=now() where a.outcome is null and exists(select 1 from print_jobs q where q.id=a.job_id and q.claim_token=a.claim_token and q.status='review');
 if exists(select 1 from print_jobs where status='claimed' and station=station_name) then return;end if;
 select q.* into chosen from print_jobs q where q.status='ready' and q.auto_eligible
 and (q.kind='label' and exists(select 1 from shipments s where s.order_id=q.order_id and s.awb is not null and s.label_url like 'https://%') or q.kind='invoice' and m in ('standard','advanced') and exists(select 1 from invoices i where i.order_id=q.order_id))
 and station_name=(select p.station from printer_profiles p join print_devices d on d.station=p.station where p.kind=q.kind and p.enabled and p.commissioned_at is not null and d.enabled and d.agent_version>=2 and d.last_seen>now()-interval '90 seconds' and d.installed_printers ? p.printer_name order by p.priority,p.id limit 1)
 order by q.created_at,q.id for update skip locked limit 1;
 if not found then return;end if;
 select p.* into r from printer_profiles p where p.station=station_name and p.kind=chosen.kind and p.enabled and p.commissioned_at is not null and device.installed_printers ? p.printer_name order by p.priority,p.id limit 1;
 if not found then return;end if;
 route:=jsonb_build_object('profile_id',r.id,'printer_name',r.printer_name,'width_mm',r.width_mm,'height_mm',r.height_mm,'dpi',r.dpi,'kind',r.kind);
 update print_jobs set status='claimed',station=station_name,claim_token=gen_random_uuid(),claimed_at=now(),error=null,route_snapshot=route where id=chosen.id returning * into chosen;
 insert into print_submission_attempts(claim_token,job_id,station,profile_id,route) values(chosen.claim_token,chosen.id,station_name,r.id,route);
 return next chosen;
end $$;
create function public.ack_profiled_print_job(jid bigint,tok uuid,station_name text,credential_hash text,outcome text,reason text,sha text) returns boolean language plpgsql set search_path=public as $$ declare ok boolean; a print_submission_attempts%rowtype;begin
 perform 1 from print_devices where station=station_name and enabled and token_hash=credential_hash for update;
 if not found then raise exception 'Unauthorized';end if;
 select * into a from print_submission_attempts where claim_token=tok and job_id=jid and station=station_name for update;
 if not found then return ack_print_job(jid,tok,station_name,outcome,reason);end if;
 if outcome not in ('submitted','review') or (outcome='submitted' and (sha is null or sha !~ '^[0-9a-f]{64}$')) then raise exception 'Invalid acknowledgement';end if;
 if a.outcome is not null then return a.outcome=outcome and a.document_sha256 is not distinct from sha;end if;
 ok:=ack_print_job(jid,tok,station_name,outcome,reason);
 if ok then update print_submission_attempts set outcome=ack_profiled_print_job.outcome,acknowledged_at=now(),document_sha256=sha where claim_token=tok;end if;
 return ok;
end $$;
create function public.confirm_physical_print(who uuid,tok uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update print_submission_attempts set physical_confirmed_at=now(),physical_confirmed_by=who where claim_token=tok and outcome='submitted' and physical_confirmed_at is null;
 if not found then raise exception 'No eligible submission';end if;
 insert into automation_audit(actor,action) values(who,'Physically inspected print submission '||tok);
end $$;
revoke execute on function set_print_policy(uuid,text),commission_printer_profile(uuid,uuid,boolean),disable_printer_profile(uuid,uuid),claim_print_job(text),claim_registered_print_job(text,text),claim_profiled_print_job(text,text),ack_profiled_print_job(bigint,uuid,text,text,text,text,text),confirm_physical_print(uuid,uuid) from public,anon,authenticated;
grant execute on function set_print_policy(uuid,text),commission_printer_profile(uuid,uuid,boolean),disable_printer_profile(uuid,uuid),claim_print_job(text),claim_registered_print_job(text,text),claim_profiled_print_job(text,text),ack_profiled_print_job(bigint,uuid,text,text,text,text,text),confirm_physical_print(uuid,uuid) to service_role;
create function public.create_printer_profile(who uuid,st text,doc_kind text,os_name text,maker text,model_name text,driver_name text,link_type text,w numeric,h numeric,resolution integer,rank integer) returns uuid language plpgsql set search_path=public as $$ declare pid uuid;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 insert into printer_profiles(station,kind,printer_name,manufacturer,model,driver,connection,width_mm,height_mm,dpi,priority) values(st,doc_kind,os_name,maker,model_name,driver_name,link_type,w,h,resolution,rank) returning id into pid;
 insert into automation_audit(actor,action) values(who,'Draft printer profile '||pid);return pid;
end $$;
revoke execute on function create_printer_profile(uuid,text,text,text,text,text,text,text,numeric,numeric,integer,integer) from public,anon,authenticated;
grant execute on function create_printer_profile(uuid,text,text,text,text,text,text,text,numeric,numeric,integer,integer) to service_role;
-- Hourly consolidated health alerts: report evidence, not invented device telemetry.
alter table print_policy add column alerts_enabled boolean not null default false, add column offline_minutes integer not null default 5 check(offline_minutes between 2 and 120), add column queue_threshold integer not null default 10 check(queue_threshold between 1 and 1000);
create table public.print_health_reports(hour_start timestamptz primary key, recipient text not null, sender text not null,snapshot jsonb not null,status text not null check(status in ('running','retry','accepted','review')),attempts integer not null default 1,next_attempt_at timestamptz not null default now(),provider_id text,error text,updated_at timestamptz not null default now());
alter table print_health_reports enable row level security;
revoke all on print_health_reports from public,anon,authenticated;
grant select,insert,update on print_health_reports to service_role;
create function public.configure_print_alerts(who uuid,enable_alerts boolean,offline_after integer,queue_limit integer) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update print_policy set alerts_enabled=enable_alerts,offline_minutes=offline_after,queue_threshold=queue_limit,updated_at=now() where id;
 insert into automation_audit(actor,action) values(who,'Updated print health notification preferences');
end $$;
create function public.claim_print_health_report(to_email text,from_email text) returns setof print_health_reports language plpgsql set search_path=public as $$
declare cfg print_policy%rowtype;hour_key timestamptz:=date_trunc('hour',now(),'Asia/Kolkata'); stale bigint; waiting bigint; reviews bigint; document_reviews bigint; issue_count bigint; previous_count bigint; no_route bigint; snapshot jsonb;begin
 perform pg_advisory_xact_lock(hashtext('pt-print-health-hourly'));
 select * into cfg from print_policy where id;
 if not cfg.alerts_enabled or cfg.mode='legacy' then return;end if;
 update print_health_reports set status='review',error='Interrupted notification; inspect provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 if exists(select 1 from print_health_reports where status='running') then return;end if;
 update print_health_reports set status='review',error='Retry window expired',updated_at=now() where status='retry' and hour_start<hour_key;
 return query update print_health_reports r set status='running',attempts=r.attempts+1,updated_at=now() where r.hour_start=hour_key and r.status='retry' and r.next_attempt_at<=now() and r.attempts<3 and r.recipient=to_email and r.sender=from_email returning r.*;
 if found then return;end if;
 if exists(select 1 from print_health_reports where hour_start=hour_key) then return;end if;
 select count(*) into stale from print_devices d where d.enabled and exists(select 1 from printer_profiles p where p.station=d.station and p.enabled) and (d.last_seen is null or d.last_seen<now()-make_interval(mins=>cfg.offline_minutes));
 select count(*) into waiting from print_jobs q where q.status='ready' and q.auto_eligible and (q.kind='label' or cfg.mode in ('standard','advanced'));
 select count(*) into reviews from print_jobs q where q.status='review' or (q.status='claimed' and q.claimed_at<now()-interval '15 minutes');
 select count(*) into document_reviews from jobs where kind in ('invoice','invoice_email','awb','label') and status in ('review','failed');
 select count(*) into no_route from (select distinct q.kind from print_jobs q where q.status='ready' and q.auto_eligible and (q.kind='label' or cfg.mode in ('standard','advanced'))) k where not exists(select 1 from printer_profiles p join print_devices d on d.station=p.station where p.kind=k.kind and p.enabled and p.commissioned_at is not null and d.enabled and d.agent_version>=2 and d.last_seen>now()-interval '90 seconds' and d.installed_printers ? p.printer_name);
 issue_count:=stale+reviews+document_reviews+no_route+case when waiting>=cfg.queue_threshold then 1 else 0 end;
 select coalesce((r.snapshot->>'issue_count')::bigint,0) into previous_count from print_health_reports r where r.status='accepted' and r.recipient=to_email and r.sender=from_email order by hour_start desc limit 1;
 if issue_count=0 and coalesce(previous_count,0)=0 then return;end if;
 snapshot:=jsonb_build_object('issue_count',issue_count,'stale_stations',stale,'waiting',waiting,'queue_threshold',cfg.queue_threshold,'print_reviews',reviews,'document_reviews',document_reviews,'unroutable_document_types',no_route);
 return query insert into print_health_reports(hour_start,recipient,sender,snapshot,status) values(hour_key,to_email,from_email,snapshot,'running') returning *;
end $$;
revoke execute on function configure_print_alerts(uuid,boolean,integer,integer),claim_print_health_report(text,text) from public,anon,authenticated;
grant execute on function configure_print_alerts(uuid,boolean,integer,integer),claim_print_health_report(text,text) to service_role;
alter table operations_lane drop constraint operations_lane_lane_check;
alter table operations_lane add constraint operations_lane_lane_check check(lane between 0 and 22);
create or replace function public.advance_operations_lane() returns int language sql set search_path=public as $$ update operations_lane set lane=(lane+1)%23 where id returning lane $$;

-- Changing credentials, disabling a station or replacing hardware requires recommissioning.
create function public.invalidate_printer_commissioning() returns trigger language plpgsql set search_path=public as $$ begin
 if new.token_hash is distinct from old.token_hash or new.enabled is distinct from old.enabled or new.manufacturer is distinct from old.manufacturer or new.model is distinct from old.model or new.connection is distinct from old.connection or new.invoice_printer is distinct from old.invoice_printer or new.label_printer is distinct from old.label_printer then
  if exists(select 1 from print_jobs where status='claimed' and station=old.station) then raise exception 'Resolve active print claims before changing station';end if;
  update printer_profiles set enabled=false,commissioned_at=null,commissioned_by=null where station=old.station;
  new.last_seen:=null;new.installed_printers:='[]'::jsonb;new.agent_version:=1;
 end if;return new;
end $$;
create trigger print_station_recommission before update of token_hash,enabled,manufacturer,model,connection,invoice_printer,label_printer on print_devices for each row execute function invalidate_printer_commissioning();
revoke execute on function invalidate_printer_commissioning() from public,anon,authenticated;

-- ===== 047_marketplace_merchandising.sql =====
-- Never backdate unknown publication dates. Existing published products are excluded from new-arrival claims until a real later publication.
alter table public.products add column published_at timestamptz;
create function public.record_product_publication() returns trigger language plpgsql set search_path=public as $$
begin
 if tg_op='INSERT' then new.published_at:=case when new.active then now() else null end;
 elsif new.active and not old.active then new.published_at:=now();
 else new.published_at:=old.published_at; end if;
 return new;
end $$;
create trigger product_publication_date before insert or update on public.products for each row execute function public.record_product_publication();
create table public.marketplace_settings(id boolean primary key default true check(id),settings jsonb not null default '{}'::jsonb check(jsonb_typeof(settings)='object' and octet_length(settings::text)<=4096));
insert into public.marketplace_settings(id) values(true);
alter table public.marketplace_settings enable row level security;
revoke all on public.marketplace_settings from public,anon,authenticated;
grant select,update on public.marketplace_settings to service_role;
create trigger marketplace_settings_signal after update on public.marketplace_settings for each statement execute function public.signal_catalogue();
-- Aggregate delayed delivered transactions only. No customer identity, addresses, order identifiers, exact timestamps or payment data leave this RPC.
create function public.marketplace_activity() returns jsonb language sql stable set search_path=public as $$
 with eligible as (
 select i.product_id, (min(e.observed_at) at time zone 'Asia/Kolkata')::date as day,o.id
 from public.orders o join public.shipments s on s.order_id=o.id join public.shipment_status_events e on e.order_id=o.id and e.status='delivered'
 join public.order_items i on i.order_id=o.id join public.products p on p.id=i.product_id and p.active
 where s.delivery_status='delivered' and o.status='confirmed' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid'))
 and not exists(select 1 from public.return_requests r where r.item_id=i.id and r.status in ('approved','inspected','closed'))
 group by i.product_id,o.id having min(e.observed_at) between now()-interval '7 days' and now()-interval '2 hours'
 ), grouped as (select product_id,day from eligible group by product_id,day having count(distinct id)>=3 order by day desc,product_id limit 12)
 select coalesce(jsonb_agg(jsonb_build_object('product_id',product_id,'day',day) order by day desc,product_id),'[]'::jsonb) from grouped;
$$;
revoke execute on function public.marketplace_activity() from public,anon,authenticated;
grant execute on function public.marketplace_activity() to service_role;
-- Count only published review records. This aggregation exposes no reviewer identity or review text.
create function public.marketplace_ratings() returns jsonb language sql stable set search_path=public as $$
 select coalesce(jsonb_agg(jsonb_build_object('product_id',product_id,'rating',rating,'count',n)),'[]'::jsonb) from (select r.product_id,round(avg(r.rating)::numeric,1) rating,count(*) n from public.product_reviews r join public.products p on p.id=r.product_id and p.active where r.status='published' group by r.product_id) a;
$$;
revoke execute on function public.marketplace_ratings() from public,anon,authenticated;
grant execute on function public.marketplace_ratings() to service_role;
-- Refine the existing ranking RPC without changing the historical migration: subtract inspected/closed returns from delivered line quantities.
create or replace function public.storefront_rankings() returns jsonb language sql stable set search_path=public as $$
 with delivered as (select s.order_id,min(e.observed_at) as delivered_at from public.shipments s join public.orders o on o.id=s.order_id left join public.shipment_status_events e on e.order_id=s.order_id and e.status='delivered' where s.delivery_status='delivered' and o.status='confirmed' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid')) group by s.order_id),
 returned as (select item_id,sum(quantity) units from public.return_requests where status in ('inspected','closed') group by item_id),
 lines as (select i.product_id,d.delivered_at,greatest(0,i.quantity-coalesce(r.units,0)) units from delivered d join public.order_items i on i.order_id=d.order_id join public.products p on p.id=i.product_id and p.active and p.stock>0 left join returned r on r.item_id=i.id),
 totals as (select product_id,sum(units) all_units,coalesce(sum(units) filter(where delivered_at>=now()-interval '7 days'),0) recent_units from lines group by product_id),
 best as (select product_id,all_units from totals where all_units>0 order by all_units desc,product_id limit 8), recent as (select product_id,recent_units from totals where recent_units>0 order by recent_units desc,product_id limit 8)
 select jsonb_build_object('best',coalesce((select jsonb_agg(product_id order by all_units desc,product_id) from best),'[]'::jsonb),'trending',coalesce((select jsonb_agg(product_id order by recent_units desc,product_id) from recent),'[]'::jsonb));
$$;
create trigger marketplace_return_signal after insert or update or delete on public.return_requests for each statement execute function public.signal_catalogue();

-- ===== 048_marketplace_revision_pairs.sql =====
-- Published settings remain authoritative in the existing singleton. Revisions are private evidence.
create table public.marketplace_revisions(
 id uuid primary key default gen_random_uuid(), settings jsonb not null check(jsonb_typeof(settings)='object' and octet_length(settings::text)<=4096),
 base_settings jsonb not null check(jsonb_typeof(base_settings)='object' and octet_length(base_settings::text)<=4096),
 action text not null check(action in ('baseline','draft','published','restored')),
 actor uuid references auth.users(id) on delete set null, source_id uuid references public.marketplace_revisions(id),
 created_at timestamptz not null default clock_timestamp());
alter table public.marketplace_revisions enable row level security;
revoke all on public.marketplace_revisions from public,anon,authenticated;
grant select,insert on public.marketplace_revisions to service_role;
insert into public.marketplace_revisions(settings,base_settings,action) select settings,settings,'baseline' from public.marketplace_settings where id;
create function public.marketplace_revision_write(who uuid, action_name text, proposed jsonb, expected jsonb, source uuid default null) returns uuid language plpgsql set search_path=public,pg_temp as $$
declare current_settings jsonb; candidate jsonb; previous marketplace_revisions%rowtype; new_id uuid;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if action_name not in ('draft','published','restored','publish_draft') or action_name is null then raise exception 'Invalid revision action'; end if;
 select settings into current_settings from marketplace_settings where id for update;
 if not found or current_settings is distinct from expected then raise exception 'Published settings changed; reload the studio'; end if;
 if action_name in ('restored','publish_draft') then
  select * into previous from marketplace_revisions where id=source;
  if not found or (action_name='publish_draft' and previous.action<>'draft') or (action_name='restored' and previous.action='draft') then raise exception 'Invalid source revision'; end if;
  if action_name='publish_draft' and previous.base_settings is distinct from current_settings then raise exception 'Draft is stale; review settings and save a new draft'; end if;
  candidate:=previous.settings;
 else candidate:=proposed; end if;
 if candidate is null or jsonb_typeof(candidate)<>'object' or octet_length(candidate::text)>4096 then raise exception 'Invalid settings'; end if;
 if action_name<>'draft' then update marketplace_settings set settings=candidate where id; end if;
 insert into marketplace_revisions(settings,base_settings,action,actor,source_id) values(candidate,current_settings,case when action_name='publish_draft' then 'published' else action_name end,who,source) returning id into new_id;
 return new_id;
end $$;
revoke execute on function public.marketplace_revision_write(uuid,text,jsonb,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.marketplace_revision_write(uuid,text,jsonb,jsonb,uuid) to service_role;
-- Co-purchase evidence, not compatibility. Only delivered, eligible, non-returned product pairs.
-- Keep scans bounded to recent eligible orders and suppress pairs observed in fewer than three orders.
create function public.marketplace_pairs() returns jsonb language sql stable set search_path=public as $$
 with eligible as (
  select o.id from orders o join shipments s on s.order_id=o.id
  where o.status='confirmed' and s.delivery_status='delivered' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid'))
  and exists(select 1 from shipment_status_events e where e.order_id=o.id and e.status='delivered' and e.observed_at between now()-interval '90 days' and now()-interval '2 hours')
  group by o.id,o.created_at order by o.created_at desc,o.id limit 5000
 ), lines as (
  select distinct i.order_id,i.product_id from eligible e join order_items i on i.order_id=e.id join products p on p.id=i.product_id and p.active and p.stock>0
  where not exists(select 1 from return_requests r where r.item_id=i.id and r.status in ('approved','inspected','closed'))
 ), pairs as (
  select a.product_id first_id,b.product_id second_id,count(distinct a.order_id) n from lines a join lines b on a.order_id=b.order_id and a.product_id<b.product_id group by a.product_id,b.product_id having count(distinct a.order_id)>=3 order by n desc,first_id,second_id limit 200
 ) select coalesce(jsonb_agg(jsonb_build_object('first',first_id,'second',second_id,'count',n) order by n desc,first_id,second_id),'[]'::jsonb) from pairs;
$$;
revoke execute on function public.marketplace_pairs() from public,anon,authenticated;
grant execute on function public.marketplace_pairs() to service_role;
-- A combo is an approved selection of ordinary SKUs. It has no independent stock, tax or synthetic SKU.
create table public.shop_combos(
 id uuid primary key default gen_random_uuid(),name text not null check(length(trim(name)) between 1 and 120),description text not null default '' check(length(description)<=500),
 items jsonb not null check(jsonb_typeof(items)='array' and jsonb_array_length(items) between 2 and 12 and octet_length(items::text)<=4096),
 enabled boolean not null default false,compatibility_approved boolean not null default false,
 starts_at timestamptz,ends_at timestamptz,updated_at timestamptz not null default clock_timestamp(),updated_by uuid references auth.users(id) on delete set null,
 check(ends_at is null or starts_at is null or ends_at>starts_at),check(not enabled or compatibility_approved));
alter table public.shop_combos enable row level security;
revoke all on public.shop_combos from public,anon,authenticated;
grant select,insert,update on public.shop_combos to service_role;
create function public.owner_save_combo(who uuid,combo_id uuid,expected timestamptz,new_name text,new_description text,new_items jsonb,new_enabled boolean,approved boolean,starts timestamptz,ends timestamptz) returns uuid language plpgsql set search_path=public,pg_temp as $$
declare result uuid;current_version timestamptz;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if new_items is null or jsonb_typeof(new_items)<>'array' or jsonb_array_length(new_items) not between 2 and 12 then raise exception 'Choose 2–12 different SKUs';end if;
 if (select count(distinct id) from jsonb_to_recordset(new_items) as x(id uuid,quantity integer))<>jsonb_array_length(new_items) or exists(select 1 from jsonb_to_recordset(new_items) as x(id uuid,quantity integer) left join products p on p.id=x.id where p.id is null or x.quantity is null or x.quantity not between 1 and 100 or (new_enabled and not p.active)) then raise exception 'Invalid or unpublished component';end if;
 if combo_id is null then
  insert into shop_combos(name,description,items,enabled,compatibility_approved,starts_at,ends_at,updated_by) values(new_name,new_description,new_items,new_enabled,approved,starts,ends,who) returning id into result;
 else
  select updated_at into current_version from shop_combos where id=combo_id for update;
  if not found or current_version is distinct from expected then raise exception 'Combo changed; reload';end if;
  update shop_combos set name=new_name,description=new_description,items=new_items,enabled=new_enabled,compatibility_approved=approved,starts_at=starts,ends_at=ends,updated_at=clock_timestamp(),updated_by=who where id=combo_id returning id into result;
 end if;
 return result;
end $$;
revoke execute on function public.owner_save_combo(uuid,uuid,timestamptz,text,text,jsonb,boolean,boolean,timestamptz,timestamptz) from public,anon,authenticated;
grant execute on function public.owner_save_combo(uuid,uuid,timestamptz,text,text,jsonb,boolean,boolean,timestamptz,timestamptz) to service_role;
create trigger shop_combo_catalogue_signal after insert or update or delete on public.shop_combos for each statement execute function public.signal_catalogue();

-- ===== 049_campaign_revisions_offers.sql =====
-- Existing campaign rows keep their published state. No prices, stock, or prior migrations change.
alter table public.storefront_campaigns add column revision bigint not null default 1,
 add column mobile_image_url text not null default '' check(length(mobile_image_url)<=1500 and (mobile_image_url='' or mobile_image_url ~ '^https://')),
 add column offer_coupon_code text references public.coupons(code),
 add constraint campaign_coupon_scope check(offer_coupon_code is null or (product_id is null and category=''));
create table public.campaign_revisions(
 id uuid primary key default gen_random_uuid(), campaign_id uuid not null references public.storefront_campaigns(id),
 base_revision bigint not null, snapshot jsonb not null check(jsonb_typeof(snapshot)='object'),
 action text not null check(action in ('created','updated','draft','published','restored','disabled','artwork')),
 actor uuid references auth.users(id) on delete set null, created_at timestamptz not null default clock_timestamp());
create index campaign_revision_history_idx on public.campaign_revisions(campaign_id,created_at desc);
alter table public.campaign_revisions enable row level security;
revoke all on public.campaign_revisions from public,anon,authenticated;
grant select,insert on public.campaign_revisions to service_role;
-- Snapshot the existing configuration without changing it.
insert into public.campaign_revisions(campaign_id,base_revision,snapshot,action)
 select id,revision,to_jsonb(c)-'id'-'revision','created' from public.storefront_campaigns c;
create function public.campaign_revision_trigger() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare a uuid; act text;
begin
 a:=nullif(current_setting('pratap.campaign_actor',true),'')::uuid;
 act:=nullif(current_setting('pratap.campaign_action',true),'');
 if tg_op='UPDATE' then new.revision:=old.revision+1;else new.revision:=1;end if;
 return new;
end $$;
create trigger campaign_revision_counter before insert or update on public.storefront_campaigns for each row execute function public.campaign_revision_trigger();
create function public.campaign_revision_log() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare a uuid; act text;
begin
 a:=nullif(current_setting('pratap.campaign_actor',true),'')::uuid;
 act:=nullif(current_setting('pratap.campaign_action',true),'');
 insert into campaign_revisions(campaign_id,base_revision,snapshot,action,actor) values(new.id,new.revision,to_jsonb(new)-'id'-'revision',coalesce(act,case when tg_op='INSERT' then 'created' else 'updated' end),a);
 return new;
end $$;
create trigger campaign_revision_audit after insert or update on public.storefront_campaigns for each row execute function public.campaign_revision_log();
revoke execute on function public.campaign_revision_trigger(),public.campaign_revision_log() from public,anon,authenticated;
-- Existing campaigns can be drafted, then published against the exact revision, or restored as a new revision.
create function public.owner_campaign_write(who uuid,cid uuid,expected bigint,mode text,patch jsonb,source uuid default null) returns uuid language plpgsql set search_path=public,pg_temp as $$
declare current_row storefront_campaigns%rowtype; next_row storefront_campaigns%rowtype; previous campaign_revisions%rowtype; result uuid; candidate jsonb;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if mode not in ('save','draft','publish','restore','disabled','artwork') then raise exception 'Invalid operation'; end if;
 if cid is null then
  if mode<>'save' or expected<>0 then raise exception 'Create a disabled campaign before drafting';end if;
  candidate:=patch;
 else
  select * into current_row from storefront_campaigns where id=cid for update;
  if not found or current_row.revision is distinct from expected then raise exception 'Campaign changed; reload';end if;
  if mode in ('publish','restore') then
   select * into previous from campaign_revisions where id=source and campaign_id=cid;
   if not found then raise exception 'Revision unavailable';end if;
   if mode='publish' and (previous.action<>'draft' or previous.base_revision<>expected) then raise exception 'Draft is stale';end if;
   if mode='restore' and previous.action='draft' then raise exception 'Publish draft instead';end if;
   candidate:=previous.snapshot;
  else candidate:=(to_jsonb(current_row)-'id'-'revision')||patch;end if;
 end if;
 if candidate is null or jsonb_typeof(candidate)<>'object' or octet_length(candidate::text)>15000 or exists(select 1 from jsonb_object_keys(candidate) k where k not in ('title','subtitle','image_url','mobile_image_url','video_url','category','product_id','starts_at','ends_at','enabled','priority','offer_coupon_code')) then raise exception 'Invalid campaign fields';end if;
 next_row:=jsonb_populate_record(null::storefront_campaigns,candidate);
 if next_row.title is null or length(trim(next_row.title)) not between 1 and 100 or next_row.subtitle is null or length(next_row.subtitle)>240 or next_row.enabled is null or next_row.priority is null or next_row.priority not between 0 and 100 or next_row.category is null or length(next_row.category)>120 or next_row.image_url is null or next_row.mobile_image_url is null or next_row.video_url is null or exists(select 1 from unnest(array[next_row.image_url,next_row.mobile_image_url,next_row.video_url]) u where length(u)>1500 or (u<>'' and u !~ '^https://[^/@ ]+(/|$)')) or (next_row.starts_at is not null and next_row.ends_at is not null and next_row.starts_at>=next_row.ends_at) or (next_row.product_id is not null and next_row.category<>'') then raise exception 'Invalid campaign configuration';end if;
 if next_row.enabled and next_row.product_id is not null and not exists(select 1 from products where id=next_row.product_id and active) then raise exception 'Product not published';end if;
 if next_row.enabled and next_row.category<>'' and not exists(select 1 from products where category=next_row.category and active) then raise exception 'Category not published';end if;
 if next_row.offer_coupon_code is not null and (next_row.product_id is not null or next_row.category<>'' or not exists(select 1 from coupons where code=next_row.offer_coupon_code)) then raise exception 'Only existing cart-wide coupons may be advertised';end if;
 if mode='draft' then
  insert into campaign_revisions(campaign_id,base_revision,snapshot,action,actor) values(cid,expected,candidate,'draft',who) returning id into result;
  return result;
 end if;
 perform set_config('pratap.campaign_actor',who::text,true);
 perform set_config('pratap.campaign_action',case when cid is null then 'created' when mode='save' then 'updated' when mode='publish' then 'published' when mode='restore' then 'restored' else mode end,true);
 if cid is null then
  insert into storefront_campaigns(title,subtitle,image_url,mobile_image_url,video_url,category,product_id,starts_at,ends_at,enabled,priority,offer_coupon_code) values(next_row.title,next_row.subtitle,next_row.image_url,next_row.mobile_image_url,next_row.video_url,next_row.category,next_row.product_id,next_row.starts_at,next_row.ends_at,next_row.enabled,next_row.priority,next_row.offer_coupon_code) returning id into result;
 else
  update storefront_campaigns set title=next_row.title,subtitle=next_row.subtitle,image_url=next_row.image_url,mobile_image_url=next_row.mobile_image_url,video_url=next_row.video_url,category=next_row.category,product_id=next_row.product_id,starts_at=next_row.starts_at,ends_at=next_row.ends_at,enabled=next_row.enabled,priority=next_row.priority,offer_coupon_code=next_row.offer_coupon_code where id=cid returning id into result;
 end if;
 return result;
end $$;
revoke execute on function public.owner_campaign_write(uuid,uuid,bigint,text,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.owner_campaign_write(uuid,uuid,bigint,text,jsonb,uuid) to service_role;
-- Only explicitly advertised, active coupon campaigns can be displayed. Actual eligibility and use are checked again by existing checkout SQL.
create function public.active_campaign_offers() returns jsonb language sql stable set search_path=public,pg_temp as $$
 select coalesce(jsonb_agg(jsonb_build_object('campaign_id',s.id,'code',c.code,'discount_bps',c.discount_bps,'minimum_paise',c.minimum_paise,'ends_at',least(c.ends_at,coalesce(s.ends_at,c.ends_at))) order by s.priority desc,s.id),'[]'::jsonb)
 from storefront_campaigns s join coupons c on c.code=s.offer_coupon_code
 where s.enabled and c.enabled and now()>=c.starts_at and now()<c.ends_at and (s.starts_at is null or s.starts_at<=now()) and (s.ends_at is null or s.ends_at>now()) and (c.max_uses is null or (select count(*) from orders o where o.coupon_code=c.code and o.status<>'cancelled')<c.max_uses);
$$;
revoke execute on function public.active_campaign_offers() from public,anon,authenticated;
grant execute on function public.active_campaign_offers() to service_role;
create trigger coupon_campaign_signal after insert or update or delete on public.coupons for each statement execute function public.signal_catalogue();
-- Technical relationships are explicit Owner-reviewed SKU pairs; no similarity inference is treated as compatibility.
create table public.product_relationships(
 product_id uuid not null references public.products(id), related_id uuid not null references public.products(id),
 kind text not null check(kind in ('accessory','alternative')), evidence text not null check(length(trim(evidence)) between 12 and 1000),
 enabled boolean not null default false, updated_by uuid not null references auth.users(id), updated_at timestamptz not null default clock_timestamp(),
 primary key(product_id,related_id,kind),check(product_id<>related_id));
alter table public.product_relationships enable row level security;
revoke all on public.product_relationships from public,anon,authenticated;
grant select,insert,update on public.product_relationships to service_role;
create function public.owner_save_relationship(who uuid, pid uuid, rid uuid, relation_kind text, evidence_text text, approved boolean) returns void language plpgsql set search_path=public,pg_temp as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if pid=rid or relation_kind not in ('accessory','alternative') or length(trim(evidence_text)) not between 12 and 1000 or approved is null then raise exception 'Invalid relationship';end if;
 if not exists(select 1 from products where id=pid) or not exists(select 1 from products where id=rid) then raise exception 'Unknown SKU';end if;
 insert into product_relationships(product_id,related_id,kind,evidence,enabled,updated_by) values(pid,rid,relation_kind,trim(evidence_text),approved,who)
 on conflict(product_id,related_id,kind) do update set evidence=excluded.evidence,enabled=excluded.enabled,updated_by=who,updated_at=clock_timestamp();
 insert into commerce_audit(actor,action,detail) values(who,'product_relationship_saved',jsonb_build_object('product_id',pid,'related_id',rid,'kind',relation_kind,'enabled',approved));
end $$;
revoke execute on function public.owner_save_relationship(uuid,uuid,uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function public.owner_save_relationship(uuid,uuid,uuid,text,text,boolean) to service_role;
create function public.public_product_relationships(pid uuid) returns table(related_id uuid,kind text) language sql stable set search_path=public,pg_temp as $$
 select r.related_id,r.kind from product_relationships r join products a on a.id=r.product_id and a.active join products b on b.id=r.related_id and b.active and b.stock>0
 where r.product_id=pid and r.enabled order by r.kind,r.updated_at desc,r.related_id limit 24;
$$;
revoke execute on function public.public_product_relationships(uuid) from public,anon,authenticated;
grant execute on function public.public_product_relationships(uuid) to service_role;
create trigger product_relationship_signal after insert or update or delete on public.product_relationships for each statement execute function public.signal_catalogue();
-- Aggregate only actual ledger movements for a date range; never call these totals net profit.
create function public.owner_finance_period(who uuid,from_day date,to_day date) returns table(kind text,entry_count bigint,amount_paise text) language plpgsql stable set search_path=public,pg_temp as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if from_day is null or to_day is null or to_day<from_day or to_day-from_day>365 then raise exception 'Invalid date range';end if;
 return query select f.kind,count(*),sum(f.amount_paise)::text from finance_entries f where f.recorded_on between from_day and to_day group by f.kind order by f.kind;
end $$;
revoke execute on function public.owner_finance_period(uuid,date,date) from public,anon,authenticated;
grant execute on function public.owner_finance_period(uuid,date,date) to service_role;

-- ===== 050_auth_recovery.sql =====
create table public.auth_recovery_limits(email_key text primary key,requested_at timestamptz not null default now());
create table public.auth_security_events(id bigint generated always as identity primary key,user_id uuid references auth.users(id) on delete set null,event text not null,status text not null,provider_id text,created_at timestamptz not null default now());
alter table public.auth_recovery_limits enable row level security;
alter table public.auth_security_events enable row level security;
revoke all on public.auth_recovery_limits,public.auth_security_events from public,anon,authenticated;
grant select,insert,update,delete on public.auth_recovery_limits to service_role;
grant select,insert on public.auth_security_events to service_role;
grant usage,select on sequence public.auth_security_events_id_seq to service_role;
create function public.auth_recovery_claim(email_key text) returns boolean language plpgsql set search_path=public as $$
begin
 if $1 !~ '^[a-f0-9]{64}$' then return false; end if;
 insert into auth_recovery_limits as l(email_key,requested_at) values($1,now()) on conflict on constraint auth_recovery_limits_pkey do update set requested_at=excluded.requested_at where l.requested_at < now()-interval '2 minutes';
 return found;
end $$;
revoke execute on function public.auth_recovery_claim(text) from public,anon,authenticated;
grant execute on function public.auth_recovery_claim(text) to service_role;
-- Service-only lookup: avoid generating a recovery credential for the wrong role.
create function public.auth_identity_lookup(account_email text) returns table(uid uuid,verified boolean) language sql stable set search_path=public as $$
 select u.id,u.email_confirmed_at is not null from auth.users u where lower(u.email)=lower(account_email) limit 1
$$;
revoke execute on function public.auth_identity_lookup(text) from public,anon,authenticated;
grant execute on function public.auth_identity_lookup(text) to service_role;
create table public.employee_invitations(user_id uuid primary key references auth.users(id) on delete cascade,owner_id uuid not null references auth.users(id),created_at timestamptz not null default now(),expires_at timestamptz not null,status text not null default 'pending' check(status in ('pending','activated','cancelled')),delivery_status text not null default 'queued' check(delivery_status in ('queued','accepted','failed','review')));
alter table public.employee_invitations enable row level security;
revoke all on public.employee_invitations from public,anon,authenticated;
grant select,insert,update on public.employee_invitations to service_role;
create function public.stage_employee_invite(who uuid,uid uuid,employee_name text) returns void language plpgsql set search_path=public as $$
begin
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or not exists(select 1 from auth.users where id=uid and email_confirmed_at is null and invited_at is not null) or employee_name is null or length(trim(employee_name)) not between 2 and 100 then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 if exists(select 1 from staff_access where enabled) or exists(select 1 from employee_invitations where status='pending' and expires_at>now()) then raise exception 'Operations slot occupied';end if;
 insert into staff_access(user_id,department,enabled,display_name) values(uid,'operations',false,trim(employee_name));
 insert into employee_invitations(user_id,owner_id,expires_at) values(uid,who,now()+interval '24 hours');
 insert into commerce_audit(actor,action,detail) values(who,'employee_invited',jsonb_build_object('staff_id',uid));
end $$;
create function public.activate_employee_invite(uid uuid) returns void language plpgsql set search_path=public as $$
declare i employee_invitations%rowtype;
begin
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 select * into i from employee_invitations where user_id=uid and status='pending' and expires_at>now() for update;
 if not found then raise exception 'Invitation unavailable';end if;
 update employee_invitations set status='activated' where user_id=uid;
 perform configure_department(uid,'operations',true,i.owner_id);
 insert into auth_security_events(user_id,event,status) values(uid,'employee_activation','success');
end $$;
revoke execute on function public.stage_employee_invite(uuid,uuid,text),public.activate_employee_invite(uuid) from public,anon,authenticated;
grant execute on function public.stage_employee_invite(uuid,uuid,text),public.activate_employee_invite(uuid) to service_role;
-- Keep the existing single-operations-account policy. Pending invitations cannot be enabled through the legacy assignment screen.
create or replace function public.configure_department(uid uuid,dept text,active boolean,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if dept is distinct from 'operations' or active is null then raise exception 'Invalid operations assignment';end if;
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 if active and exists(select 1 from employee_invitations where user_id=uid and status='pending') then raise exception 'Invitation activation required';end if;
 if active and exists(select 1 from staff_access where enabled and user_id<>uid) then raise exception 'Disable existing operations account first';end if;
 insert into staff_access(user_id,department,enabled) values(uid,'operations',active) on conflict(user_id) do update set department=excluded.department,enabled=excluded.enabled,inventory_read=false,orders_read=false,finance_read=false,updated_at=now();
 insert into commerce_audit(actor,action,detail) values(who,'department_access_updated',jsonb_build_object('staff_id',uid,'department','operations','enabled',active));
end $$;
-- Only the same browser's guest cart and a matching verified account email can claim historical orders.
create table public.guest_cart_merges(guest_cart_id uuid primary key,customer_user_id uuid not null references auth.users(id),merged_at timestamptz not null default now());
alter table public.guest_cart_merges enable row level security;
revoke all on public.guest_cart_merges from public,anon,authenticated;
grant select,insert on public.guest_cart_merges to service_role;
create function public.merge_guest_cart(uid uuid,gid uuid) returns jsonb language plpgsql set search_path=public as $$
declare cid uuid; account_email text; guest_items jsonb; current_items jsonb; combined jsonb; claimed integer;
begin
 select lower(email) into account_email from auth.users where id=uid and email_confirmed_at is not null;
 if account_email is null or gid is null or exists(select 1 from admins where user_id=uid) or exists(select 1 from staff_access where user_id=uid) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtextextended(gid::text,50050));
 if exists(select 1 from customer_carts where cart_id=gid) then raise exception 'Not a guest cart';end if;
 if exists(select 1 from guest_cart_merges where guest_cart_id=gid) then return jsonb_build_object('status','already_merged');end if;
 cid:=account_cart(uid);
 perform 1 from carts where id in (gid,cid) order by id for update;
 select items into guest_items from carts where id=gid;
 select items into current_items from carts where id=cid;
 select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'quantity',x.quantity) order by x.id),'[]'::jsonb) into combined from (select id,max(quantity) quantity from jsonb_to_recordset(coalesce(guest_items,'[]'::jsonb)||coalesce(current_items,'[]'::jsonb)) as i(id uuid,quantity integer) group by id) x;
 if jsonb_array_length(combined)>100 or exists(select 1 from jsonb_to_recordset(combined) as x(id uuid,quantity integer) left join products p on p.id=x.id and p.active where p.id is null or x.quantity not between 1 and 100 or p.stock<x.quantity) then return jsonb_build_object('status','stock_conflict');end if;
 update carts set items=combined,updated_at=now() where id=cid;
 update orders set customer_user_id=uid where customer_user_id is null and checkout_cart_id=gid and lower(email)=account_email;
 get diagnostics claimed=row_count;
 insert into guest_cart_merges(guest_cart_id,customer_user_id) values(gid,uid);
 return jsonb_build_object('status','merged','claimed_orders',claimed);
end $$;
revoke execute on function public.merge_guest_cart(uuid,uuid) from public,anon,authenticated;
grant execute on function public.merge_guest_cart(uuid,uuid) to service_role;
notify pgrst,'reload schema';

-- ===== 051_reference_catalogue.sql =====
-- Non-sellable catalogue references. No existing product or commercial record is changed.
create table public.catalogue_references (
 id uuid primary key default gen_random_uuid(), candidate_key text not null unique,
 brand text not null, model text not null, name text not null, category text not null,
 proposed_sku text not null, visible boolean not null default false,
 image_path text, image_source text, reviewed_by uuid references auth.users(id),
 updated_at timestamptz not null default now(),
 check (not visible or reviewed_by is not null),
 check (image_path is null or image_path ~ '^references/[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$')
);
alter table public.catalogue_references enable row level security;
revoke all on public.catalogue_references from public, anon, authenticated;
grant select,insert,update on public.catalogue_references to service_role;
create index catalogue_references_visible on public.catalogue_references(visible,brand,model);
create trigger reference_catalogue_signal after insert or update on public.catalogue_references for each statement execute function public.signal_catalogue();
create trigger reference_operation_signal after insert or update on public.catalogue_references for each statement execute function public.signal_operation();
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('reference-catalogue-media','reference-catalogue-media',false,4194304,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

-- ===== 052_sandbox_evidence_staff_sync.sql =====
-- Sandbox evidence is not a sale, invoice, payment ledger, shipment or stock movement.
create table public.cashfree_sandbox_runs (
 id uuid primary key,
 owner_id uuid not null references auth.users(id),
 amount_paise integer not null check(amount_paise between 100 and 1000000),
 status text not null default 'reserved' check(status in ('reserved','ACTIVE','PAID','EXPIRED','TERMINATED','TERMINATION_REQUESTED','review')),
 verified_payment_id text check(verified_payment_id is null or verified_payment_id ~ '^[0-9]{1,40}$'),
 refund_status text check(refund_status is null or refund_status in ('SUCCESS','PENDING','CANCELLED','ONHOLD','FAILED','review')),
 refund_provider_id text,
 last_webhook_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.cashfree_sandbox_runs enable row level security;
revoke all on public.cashfree_sandbox_runs from public,anon,authenticated;
grant select,insert,update on public.cashfree_sandbox_runs to service_role;
create index cashfree_sandbox_owner_created on public.cashfree_sandbox_runs(owner_id,created_at desc);
-- Only non-sensitive operational invalidation topics are visible to enabled staff.
create function public.is_enabled_operations_staff() returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.staff_access s join auth.users u on u.id=s.user_id where s.user_id=auth.uid() and s.enabled and s.department='operations' and u.email_confirmed_at is not null) and not exists(select 1 from public.admins a where a.user_id=auth.uid())
$$;
revoke all on function public.is_enabled_operations_staff() from public,anon,authenticated;
grant execute on function public.is_enabled_operations_staff() to authenticated;
create policy operations_signals_staff on public.operation_signals for select to authenticated using (topic in ('orders','products','shipments','print_jobs','stock_adjustments','stock_receipts','shipment_packages','return_requests') and public.is_enabled_operations_staff());
-- Remittance report evidence is distinct from a bank deposit. Import verified provider lines only.
create table public.shiprocket_cod_remittance_evidence(
 awb text not null, utr text not null, order_id uuid not null references public.orders(id),
 finance_entry_id uuid not null unique references public.finance_entries(id),
 amount_paise bigint not null check(amount_paise>0), recorded_on date not null,
 imported_by uuid not null references auth.users(id), imported_at timestamptz not null default now(),
 primary key(awb,utr)
);
alter table public.shiprocket_cod_remittance_evidence enable row level security;
revoke all on public.shiprocket_cod_remittance_evidence from public,anon,authenticated;
grant select,insert on public.shiprocket_cod_remittance_evidence to service_role;
create function public.import_shiprocket_cod_remittances(rows jsonb,who uuid) returns jsonb language plpgsql set search_path=public as $$
declare r record; o orders%rowtype; existing shiprocket_cod_remittance_evidence%rowtype; oid uuid; fid uuid; added integer:=0; skipped integer:=0;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if jsonb_typeof(rows) is distinct from 'array' or jsonb_array_length(rows) not between 1 and 500 then raise exception 'Invalid batch';end if;
 -- All import batches lock in the same order; record_finance also locks the target order and enforces collection balance.
 perform pg_advisory_xact_lock(hashtext('pt-shiprocket-cod-remittance'));
 for r in select * from jsonb_to_recordset(rows) as x(awb text,utr text,recorded_on date,amount_paise bigint) order by awb,utr loop
  if r.awb is null or r.awb !~ '^[-A-Za-z0-9]{3,50}$' or r.utr is null or r.utr !~ '^[-A-Za-z0-9]{3,80}$' or r.recorded_on is null or r.recorded_on>(now() at time zone 'Asia/Kolkata')::date or r.amount_paise is null or r.amount_paise not between 1 and 100000000000 then raise exception 'Invalid report evidence';end if;
  select s.order_id into oid from shipments s where s.awb=r.awb and s.delivery_status='delivered';
  if not found then raise exception 'AWB not matched to a delivered shipment';end if;
  select * into o from orders where id=oid for update;
  if not found or o.status<>'confirmed' or o.payment_method<>'cod' then raise exception 'Not a confirmed COD order';end if;
  select * into existing from shiprocket_cod_remittance_evidence e where e.awb=r.awb and e.utr=r.utr;
  if found then
   if existing.order_id<>oid or existing.amount_paise<>r.amount_paise or existing.recorded_on<>r.recorded_on then raise exception 'Conflicting previously imported remittance';end if;
   skipped:=skipped+1;continue;
  end if;
  -- Require genuine recorded collection; never infer bank deposits or actual cash from delivery.
  fid:=record_finance(oid,'cod_remittance',r.amount_paise,'SR-COD:'||r.awb||':'||r.utr,r.recorded_on,'Shiprocket remittance report; UTR '||r.utr||'; bank matching remains separate',who);
  insert into shiprocket_cod_remittance_evidence(awb,utr,order_id,finance_entry_id,amount_paise,recorded_on,imported_by) values(r.awb,r.utr,oid,fid,r.amount_paise,r.recorded_on,who);
  added:=added+1;
 end loop;
 return jsonb_build_object('imported',added,'already_present',skipped);
end $$;
revoke all on function public.import_shiprocket_cod_remittances(jsonb,uuid) from public,anon,authenticated;
grant execute on function public.import_shiprocket_cod_remittances(jsonb,uuid) to service_role;
create trigger shiprocket_remittance_operation_signal after insert on public.shiprocket_cod_remittance_evidence for each statement execute function public.signal_operation();
-- A renewed one-time link is a temporary credential, never a stored password.
alter table public.employee_invitations add column last_email_requested_at timestamptz not null default now();
create function public.claim_employee_invitation_renewal(who uuid,uid uuid) returns boolean language plpgsql set search_path=public as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 if exists(select 1 from staff_access where enabled) or exists(select 1 from employee_invitations where status='pending' and expires_at>now() and user_id<>uid) then return false;end if;
 update employee_invitations set last_email_requested_at=now(),expires_at=now()+interval '24 hours',delivery_status='queued' where user_id=uid and status='pending' and last_email_requested_at<=now()-interval '2 minutes' and exists(select 1 from staff_access s where s.user_id=uid and not s.enabled and s.department='operations');
 return found;
end $$;
create function public.cancel_employee_invitation(who uuid,uid uuid) returns boolean language plpgsql set search_path=public as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 update employee_invitations set status='cancelled' where user_id=uid and status='pending';
 if not found then return false;end if;
 insert into auth_security_events(user_id,event,status) values(uid,'employee_invitation_cancelled','success');return true;
end $$;
revoke all on function public.claim_employee_invitation_renewal(uuid,uuid),public.cancel_employee_invitation(uuid,uuid) from public,anon,authenticated;
grant execute on function public.claim_employee_invitation_renewal(uuid,uuid),public.cancel_employee_invitation(uuid,uuid) to service_role;
notify pgrst,'reload schema';

-- ===== 053_bulk_handover_drafts.sql =====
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

-- ===== 054_catalogue_photo_reuse.sql =====
-- Owner-confirmed reuse of an existing reviewed reference photo on its linked commercial SKU.
-- Never publish, change stock, or copy a private source without explicit application confirmation.
create function public.attach_linked_reference_photo(pid uuid,rid uuid,expected_path text,image_url text,who uuid) returns boolean
language plpgsql set search_path=public as $$
declare r catalogue_references%rowtype; p products%rowtype; brand_name text; suffix text;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 select * into p from products where id=pid for update;
 if not found then raise exception 'Product missing'; end if;
 select * into r from catalogue_references where id=rid for update;
 if not found or r.image_path is null or r.image_path is distinct from expected_path or r.reviewed_by is null or coalesce(trim(r.image_source),'')='' then raise exception 'Reference image changed or not reviewed'; end if;
 if not exists(select 1 from catalogue_reviews where candidate_key=r.candidate_key and product_id=pid and stage not in ('archived')) then raise exception 'No approved linked candidate'; end if;
 select name into brand_name from shop_brands where id=p.brand_id and active;
 if brand_name is null or lower(trim(brand_name))<>lower(trim(r.brand)) or regexp_replace(upper(p.model_number),'[^A-Z0-9]','','g')='' or regexp_replace(upper(p.model_number),'[^A-Z0-9]','','g')<>regexp_replace(upper(r.model),'[^A-Z0-9]','','g') then raise exception 'Brand/model mismatch'; end if;
 suffix:='/storage/v1/object/public/catalogue-media/products/'||pid::text||'/reference-'||split_part(expected_path,'/',3);
 if image_url is null or length(image_url)>1500 or image_url !~ '^https://[^/]+/storage/v1/object/public/catalogue-media/products/' or right(image_url,length(suffix))<>suffix then raise exception 'Invalid image destination'; end if;
 if image_url=any(p.gallery) then return true; end if;
 if cardinality(p.gallery)>=8 then raise exception 'Gallery full'; end if;
 update products set gallery=array_append(gallery,image_url) where id=pid;
 insert into commerce_audit(actor,action,detail) values(who,'reference_photo_attached',jsonb_build_object('product',pid,'reference',rid,'source_path',expected_path));
 return true;
end $$;
revoke execute on function public.attach_linked_reference_photo(uuid,uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.attach_linked_reference_photo(uuid,uuid,text,text,uuid) to service_role;
notify pgrst,'reload schema';

-- ===== 055_commerce_release_receiving.sql =====
-- Owner-only release inspection. Readiness is not a promise of live provider availability.
create function public.catalogue_release_candidates() returns table(
 id uuid, sku text, name text, brand text, model text, stock integer,
 price_paise bigint, active boolean, handover_stage text, blockers text[], revision text
) language sql stable set search_path=public as $$
 select p.id,p.sku,p.name,b.name,p.model_number,p.stock,p.price_paise,p.active,r.stage,
 array_remove(array[
  case when p.active then 'Already published' end,
  case when b.id is null or not b.active then 'Active brand required' end,
  case when c.id is null or not c.active or (c.parent_id is not null and (parent.id is null or not parent.active)) then 'Active category required' end,
  case when coalesce(trim(p.model_number),'')='' then 'Exact model required' end,
  case when p.hsn is null or p.hsn !~ '^[0-9]{4,8}$' or p.gst_bps is null then 'HSN / GST required' end,
  case when p.price_paise<=0 or (p.reference_mrp_paise is not null and p.price_paise>p.reference_mrp_paise) then 'Approved price required' end,
  case when p.stock<=0 then 'Receive and approve stock' end,
  case when coalesce(cardinality(p.gallery),0)=0 or exists(select 1 from unnest(p.gallery) g(url) where url is null or url !~ '^https://') then 'Approved HTTPS gallery required' end,
  case when r.product_id is not null and r.stage<>'ready_for_approval' then 'Linked handover approval required' end,
  case when f.product_id is null or not f.enabled then 'Approve a measured one-unit courier profile' end
 ]::text[],null),
 md5(jsonb_build_object('sku',p.sku,'name',p.name,'model',p.model_number,'brand',to_jsonb(b),'category',to_jsonb(c),'parent',to_jsonb(parent),'price',p.price_paise,'mrp',p.reference_mrp_paise,'stock',p.stock,'hsn',p.hsn,'gst',p.gst_bps,'gallery',p.gallery,'active',p.active,'handover',to_jsonb(r),'package',to_jsonb(f))::text)
 from products p left join shop_brands b on b.id=p.brand_id left join shop_categories c on c.id=p.category_id
 left join shop_categories parent on parent.id=c.parent_id left join catalogue_reviews r on r.product_id=p.id
 left join fulfillment_rules f on f.product_id=p.id and f.quantity=1;
$$;
create function public.publish_catalogue_release(batch jsonb, who uuid) returns integer
language plpgsql set search_path=public as $$
declare item jsonb; row_data record; n integer:=0;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(batch) is distinct from 'array' then raise exception 'Invalid batch'; end if;
 if jsonb_array_length(batch) not between 1 and 500 then raise exception 'Invalid batch size'; end if;
 if (select count(distinct value->>'id') from jsonb_array_elements(batch))<>jsonb_array_length(batch) then raise exception 'Duplicate or missing product'; end if;
 -- Hold catalogue classification and package evidence stable while checking and publishing.
 lock table shop_brands,shop_categories,fulfillment_rules in share mode;
 perform 1 from products where id in (select (value->>'id')::uuid from jsonb_array_elements(batch)) order by id for update;
 perform 1 from catalogue_reviews where product_id in (select (value->>'id')::uuid from jsonb_array_elements(batch)) order by candidate_key for update;
 for item in select value from jsonb_array_elements(batch) order by value->>'id' loop
  select * into row_data from catalogue_release_candidates() c where c.id=(item->>'id')::uuid;
  if not found or row_data.revision is distinct from item->>'revision' or cardinality(row_data.blockers)<>0 then raise exception 'Release changed or not ready; refresh and review'; end if;
  update products set active=true where id=row_data.id and not active;
  if not found then raise exception 'Product changed'; end if;
  n:=n+1;
 end loop;
 insert into commerce_audit(actor,action,detail) values(who,'bulk_catalogue_release',jsonb_build_object('count',n,'products',batch));
 return n;
end $$;
-- Submit a delivery containing several distinct SKUs in one transaction. Never approve here.
create function public.request_stock_receipts_batch(who uuid,supplier_name text,lot text,purchased date,batch jsonb) returns integer
language plpgsql set search_path=public as $$
declare item jsonb; existing stock_receipts%rowtype; n integer:=0; rid uuid; pid uuid; qty integer;
begin
 if not exists(select 1 from admins where user_id=who) then perform require_department(who,'stock'); end if;
 if jsonb_typeof(batch) is distinct from 'array' then raise exception 'Invalid batch'; end if;
 if jsonb_array_length(batch) not between 1 and 100 then raise exception 'Invalid batch size'; end if;
 if (select count(distinct value->>'pid') from jsonb_array_elements(batch))<>jsonb_array_length(batch) or (select count(distinct value->>'rid') from jsonb_array_elements(batch))<>jsonb_array_length(batch) then raise exception 'Duplicate SKU or receipt'; end if;
 perform 1 from products where id in (select (value->>'pid')::uuid from jsonb_array_elements(batch)) order by id for update;
 for item in select value from jsonb_array_elements(batch) order by value->>'pid' loop
  rid:=(item->>'rid')::uuid;pid:=(item->>'pid')::uuid;qty:=(item->>'qty')::integer;
  -- Stable receipt IDs make a lost-response replay safe, without changing approval or stock.
  select * into existing from stock_receipts s where s.id=rid;
  if found then
   if existing.requested_by is distinct from who or existing.product_id is distinct from pid or existing.supplier is distinct from trim(supplier_name) or existing.lot_reference is distinct from trim(lot) or existing.purchase_date is distinct from purchased or existing.quantity is distinct from qty then raise exception 'Receipt replay mismatch'; end if;
  else
   perform request_stock_receipt(who,rid,pid,supplier_name,lot,purchased,qty);
  end if;
  n:=n+1;
 end loop;
 return n;
end $$;
-- Signals contain table topics only, not purchase costs, identity or business data.
create trigger stock_receipts_operation_signal after insert or update or delete on public.stock_receipts for each statement execute function public.signal_operation();
create trigger stock_thresholds_operation_signal after insert or update or delete on public.stock_thresholds for each statement execute function public.signal_operation();
create trigger catalogue_reviews_operation_signal after insert or update or delete on public.catalogue_reviews for each statement execute function public.signal_operation();
revoke execute on function public.catalogue_release_candidates(),public.publish_catalogue_release(jsonb,uuid),public.request_stock_receipts_batch(uuid,text,text,date,jsonb) from public,anon,authenticated;
grant execute on function public.catalogue_release_candidates(),public.publish_catalogue_release(jsonb,uuid),public.request_stock_receipts_batch(uuid,text,text,date,jsonb) to service_role;
notify pgrst,'reload schema';

-- ===== 056_live_activity_identity.sql =====
-- 056_live_activity_identity.sql
-- Approved storefront: the "LIVE NOW" strip of the approved home design.
--
-- The existing public.marketplace_activity() RPC (migration 047) stays exactly as it is:
-- aggregate-only, >=3 delivered orders, 2 hour delay, no identity. It remains the default
-- source for the strip.
--
-- This migration adds a SECOND, opt-in source that reproduces the approved artwork line
-- ("Rohit S. (Mumbai) just bought <product>  ·  2 min ago"). It is only read by the
-- application when the owner switches marketplace_settings.settings->>'activityIdentity'
-- on, which is false unless the owner sets it. Nothing here changes existing behaviour.
--
-- Privacy limits enforced inside the function, not by the caller:
--   * first name only, plus a single surname initial. No full name, email, phone or address.
--   * city only, taken from the delivery address; never the street, landmark or pincode.
--   * no order id, order value, quantity, payment method or exact timestamp leaves the RPC.
--   * a minimum 10 minute delay, so a buyer who is still on the site is never announced.
-- The owner is responsible for obtaining the customer notice/consent position appropriate
-- to this display before enabling it. See docs/approved-storefront/LIVE_ACTIVITY.md.

create or replace function public.marketplace_activity_identity() returns jsonb
language sql stable set search_path=public as $$
 with confirmed as (
  select o.id, o.created_at, o.customer_name, o.city
  from public.orders o
  where o.status='confirmed'
    and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid'))
    and o.created_at between now()-interval '48 hours' and now()-interval '10 minutes'
 ), lines as (
  select c.id, c.created_at, c.customer_name, c.city, i.product_id,
         row_number() over (partition by c.id order by i.unit_paise desc, i.product_id) as rn
  from confirmed c
  join public.order_items i on i.order_id=c.id
  join public.products p on p.id=i.product_id and p.active
 ), masked as (
  select
   product_id,
   -- "Rohit Sharma" -> "Rohit S."   |   "Rohit" -> "Rohit"
   nullif(trim(
     split_part(trim(customer_name),' ',1)||
     case when position(' ' in trim(customer_name))>0
          then ' '||upper(left(split_part(trim(customer_name),' ',2),1))||'.'
          else '' end),'') as buyer,
   nullif(trim(city),'') as city,
   created_at as at
  from lines where rn=1
 )
 select coalesce(jsonb_agg(jsonb_build_object(
   'product_id',product_id,
   'day',(at at time zone 'Asia/Kolkata')::date,
   'buyer',buyer,'city',city,'at',at) order by at desc),'[]'::jsonb)
 from (select * from masked where buyer is not null order by at desc limit 12) recent;
$$;

revoke execute on function public.marketplace_activity_identity() from public,anon,authenticated;
grant execute on function public.marketplace_activity_identity() to service_role;

-- ===== 057_guest_order_tracking.sql =====
-- 057_guest_order_tracking.sql
-- Guest order tracking lookup for the approved storefront, where customers purchase without
-- creating a store account.
--
-- The function returns ONE order id and nothing else, and only when BOTH the printed order
-- reference (the first characters of the order id, as shown on every customer document) AND the
-- mobile number recorded on that order are supplied. A reference alone returns nothing, so the
-- function cannot be used to enumerate orders. No name, address, email, amount or payment detail
-- leaves this function.
--
-- A lookup is also recorded so repeated failed attempts from the application can be rate limited
-- by the owner from the existing audit views.

create table if not exists public.order_lookup_attempts(
 id bigint generated always as identity primary key,
 reference text not null check(length(reference)<=40),
 matched boolean not null,
 created_at timestamptz not null default now()
);
alter table public.order_lookup_attempts enable row level security;
revoke all on public.order_lookup_attempts from anon,authenticated;
grant select,insert on public.order_lookup_attempts to service_role;
create index if not exists order_lookup_attempts_created_idx on public.order_lookup_attempts(created_at desc);

create or replace function public.find_order_by_reference(reference text, customer_mobile text)
returns uuid language plpgsql volatile security definer set search_path=public as $$
declare found uuid;
begin
 if reference is null or customer_mobile is null
    or length(trim(reference))<6 or customer_mobile !~ '^[6-9][0-9]{9}$' then
  return null;
 end if;

 select o.id into found
 from public.orders o
 where o.id::text like lower(trim(reference))||'%'
   and right(regexp_replace(coalesce(o.mobile,''),'\D','','g'),10)=customer_mobile
 limit 2;

 -- A prefix that matches more than one order is treated as no match rather than guessing.
 if (select count(*) from public.orders o
     where o.id::text like lower(trim(reference))||'%'
       and right(regexp_replace(coalesce(o.mobile,''),'\D','','g'),10)=customer_mobile) <> 1 then
  insert into public.order_lookup_attempts(reference,matched) values(left(trim(reference),40),false);
  return null;
 end if;

 insert into public.order_lookup_attempts(reference,matched) values(left(trim(reference),40),found is not null);
 return found;
end;
$$;

revoke execute on function public.find_order_by_reference(text,text) from public,anon,authenticated;
grant execute on function public.find_order_by_reference(text,text) to service_role;

-- ===== 058_guest_tracking_hardening.sql =====
-- Tracking grants no account or document privileges. All lookup attempts share durable limits.
create table public.guest_tracking_limits (
 scope text primary key, window_start timestamptz not null, attempts integer not null check(attempts>0)
);
alter table public.guest_tracking_limits enable row level security;
revoke all on public.guest_tracking_limits from public,anon,authenticated;
grant select on public.guest_tracking_limits to service_role;
create index guest_tracking_limits_window_idx on public.guest_tracking_limits(window_start);
-- Reference and mobile keys are HMACs supplied by the trusted server, never raw identifiers.
create function public.lookup_guest_tracking(ref text, mobile_number text, ref_key text, mobile_key text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare k text; n integer; matched uuid; matches integer; ts timestamptz:=clock_timestamp();
begin
 if ref is null or mobile_number is null or ref_key is null or mobile_key is null or ref !~ '^([0-9a-f]{8}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|[0-9]{8,30})$' or mobile_number !~ '^[6-9][0-9]{9}$' or ref_key !~ '^[a-f0-9]{64}$' or mobile_key !~ '^[a-f0-9]{64}$' then return null; end if;
 -- Stable lock order. Every attempt consumes the global allowance, even if a narrower key is blocked.
 foreach k in array array['global','ref:'||ref_key,'mobile:'||mobile_key] loop
  insert into guest_tracking_limits as l(scope,window_start,attempts) values(k,ts,1)
  on conflict(scope) do update set attempts=case when l.window_start<=ts-interval '15 minutes' then 1 else least(l.attempts+1,1000000) end,window_start=case when l.window_start<=ts-interval '15 minutes' then ts else l.window_start end returning attempts into n;
  if n>(case when k='global' then 300 else 8 end) then return null; end if;
 end loop;
 -- Bounded cleanup of expired counters; never expose raw lookup identifiers.
 delete from guest_tracking_limits where scope in (select scope from guest_tracking_limits where scope<>'global' and window_start<ts-interval '1 day' order by window_start limit 100);
 select count(*),min(id::text)::uuid into matches,matched from (
  select distinct o.id from orders o left join shipments s on s.order_id=o.id
  where (o.id::text=ref or (length(ref)=8 and left(o.id::text,8)=ref) or (ref ~ '^[0-9]{8,30}$' and s.awb=ref))
  and regexp_replace(regexp_replace(coalesce(o.mobile,''),'[^0-9]','','g'),'^(91|0)(?=[6-9][0-9]{9}$)','')=mobile_number limit 2
 ) candidates;
 insert into order_lookup_attempts(reference,matched) values(left(ref_key,40),matches=1);
 return case when matches=1 then matched else null end;
end;$$;
revoke execute on function public.lookup_guest_tracking(text,text,text,text) from public,anon,authenticated;
grant execute on function public.lookup_guest_tracking(text,text,text,text) to service_role;
revoke execute on function public.find_order_by_reference(text,text) from service_role;
-- No buyer identity display without a separate consent system.
revoke execute on function public.marketplace_activity_identity() from service_role;
create function public.claim_guest_tracking_refresh(oid uuid) returns boolean language plpgsql security definer set search_path=public,pg_temp as $$
begin
 update shipments set tracking_checked_at=clock_timestamp() where order_id=oid and awb is not null and tracking_checked_at<clock_timestamp()-interval '2 minutes';
 return found;
end;$$;
revoke execute on function public.claim_guest_tracking_refresh(uuid) from public,anon,authenticated;
grant execute on function public.claim_guest_tracking_refresh(uuid) to service_role;

-- ===== 059_launch_readiness_detail.sql =====
-- Master 33: the guided launch control centre has to tell the owner *why* a step is blocked and
-- which field fixes it, not only that something is wrong.
--
-- This is deliberately a second, additive function rather than a rewrite of launch_readiness():
-- the existing checklist keeps working untouched, and a workspace that has not yet applied this
-- migration shows the new rows as "not available" instead of failing.
--
-- plpgsql, not sql, because the migration bookkeeping table is created by scripts/db-migrate.mjs
-- rather than by a migration, so it is absent on a database set up another way. A planner-time
-- reference would make the whole function unusable there; to_regclass keeps it optional.
create function public.launch_readiness_detail() returns jsonb language plpgsql stable
 set search_path = public as $$
declare
 schema_version integer := null;
begin
 if to_regclass('pratap_internal.migrations') is not null then
  execute 'select count(*)::int from pratap_internal.migrations' into schema_version;
 end if;

 return jsonb_build_object(
  -- Business identity, as it appears on the storefront, invoices and emails.
  'seller_name',       (select nullif(trim(seller_name),'')    from billing_settings where id),
  'seller_address',    (select nullif(trim(seller_address),'') from billing_settings where id),
  'seller_gstin',      (select nullif(trim(gstin),'')          from billing_settings where id),
  'seller_state_code', (select nullif(trim(state_code),'')     from billing_settings where id),
  'support_email',     (select nullif(trim(coalesce(support_email,'')),'') from storefront_content where id),
  'support_phone',     (select nullif(trim(coalesce(support_phone,'')),'') from storefront_content where id),

  -- Catalogue completeness, counted over published products only.
  -- gallery is text[]; specifications is jsonb. Both are counted as "present when non-empty".
  'products_with_photo',    (select count(*) from products
      where active and coalesce(array_length(gallery,1),0) > 0),
  'products_missing_photo', (select count(*) from products
      where active and coalesce(array_length(gallery,1),0) = 0),
  'products_missing_specs', (select count(*) from products
      where active and coalesce(jsonb_array_length(coalesce(specifications,'[]'::jsonb)),0) = 0),
  'products_missing_price', (select count(*) from products where active and coalesce(price_paise,0) <= 0),
  'products_out_of_stock',  (select count(*) from products where active and coalesce(stock,0) <= 0),

  -- Reference catalogue: reviewed models, and how many have reached the sellable catalogue.
  'reference_models',     (select count(*) from catalogue_references),
  'reference_reviewed',   (select count(*) from catalogue_references where visible),
  'reference_with_photo', (select count(*) from catalogue_references where image_path is not null),
  'reference_published',  (select count(*) from catalogue_references r
      where exists (select 1 from products p where p.active and upper(p.sku) = upper(r.proposed_sku))),

  -- Who can operate the workspace besides the owner.
  'staff_accounts', (select count(*) from staff_access where enabled),

  -- Applied migrations, so the dashboard can say plainly that the database is behind the code.
  'schema_version', schema_version
 );
end $$;

revoke all on function public.launch_readiness_detail() from public, anon, authenticated;
grant execute on function public.launch_readiness_detail() to service_role;

comment on function public.launch_readiness_detail() is
 'Owner launch control centre detail. Service role only. Contains no customer information.';

-- ===== 060_payment_environment_isolation.sql =====
-- Master 33, audit finding: an order recorded which gateway reference it used, but not which
-- provider or which environment produced it. Without that, a sandbox payment is indistinguishable
-- from a real one once it is stored, and nothing stops a test order from generating a GST invoice,
-- a shipment, a finance entry or a printed label.
--
-- Two parts:
--   1. Persist provider, environment and the verified evidence against every order.
--   2. Enforce the isolation in the database, not in application code, so no route, job or script
--      can produce commercial records for a sandbox order even by mistake.

alter table public.orders
 add column payment_provider text
  check (payment_provider is null or payment_provider in ('cod','cashfree','razorpay')),
 add column payment_environment text not null default 'none'
  check (payment_environment in ('none','sandbox','production')),
 add column payment_evidence jsonb;

comment on column public.orders.payment_environment is
 'none for COD, otherwise the environment that produced the payment. Sandbox orders are barred from commercial records.';
comment on column public.orders.payment_evidence is
 'Provider-verified evidence as read back from the provider, never the webhook body alone.';

create index orders_environment_idx on public.orders(payment_environment)
 where payment_environment = 'sandbox';

-- A sandbox order must never reach billing, fulfilment, finance or printing.
create function public.guard_sandbox_isolation() returns trigger language plpgsql
 set search_path = public as $$
declare env text;
begin
 if new.order_id is null then return new; end if;
 select payment_environment into env from orders where id = new.order_id;
 if env = 'sandbox' then
  raise exception 'Sandbox order % cannot generate commercial % records', new.order_id, tg_table_name
   using errcode = 'check_violation';
 end if;
 return new;
end $$;

comment on function public.guard_sandbox_isolation() is
 'Blocks sandbox-environment orders from producing invoices, shipments, finance entries or print jobs.';

create trigger invoices_no_sandbox       before insert on public.invoices
 for each row execute function public.guard_sandbox_isolation();
create trigger shipments_no_sandbox      before insert on public.shipments
 for each row execute function public.guard_sandbox_isolation();
create trigger finance_entries_no_sandbox before insert on public.finance_entries
 for each row execute function public.guard_sandbox_isolation();
create trigger print_jobs_no_sandbox     before insert on public.print_jobs
 for each row execute function public.guard_sandbox_isolation();

-- An order's environment is decided when the payment is created and must not drift afterwards:
-- flipping a sandbox order to production would walk it straight past the triggers above.
create function public.guard_environment_immutable() returns trigger language plpgsql
 set search_path = public as $$
begin
 if old.payment_environment is distinct from new.payment_environment
    and old.payment_environment <> 'none' then
  raise exception 'Payment environment cannot change from % to %', old.payment_environment, new.payment_environment
   using errcode = 'check_violation';
 end if;
 return new;
end $$;

create trigger orders_environment_immutable before update on public.orders
 for each row execute function public.guard_environment_immutable();

-- Existing orders predate this column and keep 'none', which the triggers ignore. Nothing is
-- reclassified: the environment of a historical payment is not inferred from its reference.

-- ===== 061_sandbox_pre_order_isolation.sql =====
-- Master 34, critical audit finding.
--
-- Migration 060 barred a sandbox order from producing invoices, shipments, finance entries and
-- print jobs — but only after the order already existed. The order itself was still created and
-- its FIFO stock already allocated, because the checkout route resolved the payment environment
-- *after* calling place_order_v3.
--
-- The correction is to make a sandbox payment incapable of becoming a commercial order at all.
-- Sandbox payments belong to the owner's isolated lab, which has its own tables and never writes
-- to orders. This is enforced here rather than only in the route, so no code path, job or script
-- can produce one.

create function public.guard_no_sandbox_order() returns trigger language plpgsql
 set search_path = public as $$
begin
 if new.payment_environment = 'sandbox' then
  raise exception 'A sandbox payment cannot create a commercial order. Sandbox runs belong to the owner payment lab.'
   using errcode = 'check_violation';
 end if;
 return new;
end $$;

comment on function public.guard_no_sandbox_order() is
 'Sandbox payments never become commercial orders; inventory is therefore never allocated to one.';

create trigger orders_no_sandbox_insert before insert on public.orders
 for each row execute function public.guard_no_sandbox_order();

-- Defence in depth. If an order were ever marked sandbox by some future path, it must still be
-- unable to move stock or raise operational work. 060 already covers invoices, shipments,
-- finance entries and print jobs; these are the remaining commercial effects.
create trigger lot_movements_no_sandbox before insert on public.inventory_lot_movements
 for each row execute function public.guard_sandbox_isolation();
create trigger owner_alerts_no_sandbox before insert on public.owner_alerts
 for each row execute function public.guard_sandbox_isolation();

-- Verified payment evidence is stamped when it is read back from the provider, so a later reader
-- can tell a verified capture from one that was merely recorded.
alter table public.orders add column payment_verified_at timestamptz;

comment on column public.orders.payment_verified_at is
 'Set when provider evidence was read back and validated, not when a webhook arrived.';

-- ===== 062_supplier_purchase_workspace.sql =====
-- Master 35: the unified supplier purchase workspace.
--
-- Until now a stock receipt stood alone: one product, a supplier name typed as free text, and no
-- record of the supplier invoice it came from. A distributor buys a dozen lines on one invoice,
-- so this adds the header that was missing, and drives the whole chain from it:
--
--   Supplier purchase -> stock receipt -> owner approval -> FIFO lot -> inventory -> publication
--
-- Existing receipts, lots and the review RPC are untouched. Approval here creates ordinary
-- stock_receipts rows and approves them through the same path the owner already used, so FIFO
-- costing, auditing and stock movement behave exactly as before.

create table public.suppliers (
 id uuid primary key default gen_random_uuid(),
 name text not null check (length(trim(name)) between 2 and 160),
 gstin text check (gstin is null or gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$'),
 address text not null default '',
 contact_name text not null default '',
 phone text not null default '',
 email text not null default '',
 active boolean not null default true,
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now()
);
-- One supplier per name, however it is capitalised, so inline creation cannot make duplicates.
create unique index suppliers_name_key on public.suppliers(lower(trim(name)));

create table public.supplier_purchases (
 id uuid primary key default gen_random_uuid(),
 supplier_id uuid not null references public.suppliers(id),
 invoice_number text not null check (length(trim(invoice_number)) between 1 and 60),
 invoice_date date not null,
 status text not null default 'draft'
  check (status in ('draft','submitted','approved','rejected')),
 notes text not null default '',
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 submitted_at timestamptz,
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 review_note text not null default ''
);
-- The same supplier invoice cannot be entered twice.
create unique index supplier_purchases_invoice_key
 on public.supplier_purchases(supplier_id, lower(trim(invoice_number)));
create index supplier_purchases_status_idx on public.supplier_purchases(status, created_at desc);

create table public.supplier_purchase_lines (
 id uuid primary key default gen_random_uuid(),
 purchase_id uuid not null references public.supplier_purchases(id) on delete cascade,
 -- Null until the product is created at approval; set for a replenishment of an existing product.
 product_id uuid references public.products(id),
 sku text not null check (sku ~ '^[A-Za-z0-9][A-Za-z0-9._-]{1,63}$'),
 name text not null check (length(trim(name)) between 2 and 200),
 brand text not null default '',
 category text not null default '',
 subcategory text not null default '',
 model_number text not null default '',
 hsn text not null check (hsn ~ '^[0-9]{4,8}$'),
 gst_bps integer not null check (gst_bps between 0 and 5000),
 lot_reference text not null check (length(trim(lot_reference)) between 1 and 60),
 quantity integer not null check (quantity between 1 and 100000),
 unit_cost_paise bigint not null check (unit_cost_paise between 0 and 100000000),
 freight_paise bigint not null default 0 check (freight_paise between 0 and 100000000),
 mrp_paise bigint check (mrp_paise is null or mrp_paise between 0 and 100000000),
 selling_price_paise bigint check (selling_price_paise is null or selling_price_paise between 0 and 100000000),
 weight_grams integer check (weight_grams is null or weight_grams between 0 and 2000000),
 length_mm integer check (length_mm is null or length_mm between 0 and 100000),
 width_mm integer check (width_mm is null or width_mm between 0 and 100000),
 height_mm integer check (height_mm is null or height_mm between 0 and 100000),
 warranty_months integer check (warranty_months is null or warranty_months between 0 and 600),
 receipt_id uuid references public.stock_receipts(id),
 created_at timestamptz not null default now()
);
-- A SKU appears once per purchase; two lots of the same model go on one line or two purchases.
create unique index supplier_purchase_lines_sku_key
 on public.supplier_purchase_lines(purchase_id, lower(sku));
create index supplier_purchase_lines_purchase_idx on public.supplier_purchase_lines(purchase_id);

-- A purchase is only editable while it is a draft. Approval must be final, so that an approved
-- purchase always matches the stock it created.
create function public.guard_purchase_editable() returns trigger language plpgsql
 set search_path = public as $$
declare state text;
begin
 select status into state from supplier_purchases
  where id = coalesce(new.purchase_id, old.purchase_id);
 if state = 'draft' then return coalesce(new, old); end if;

 -- Approval stamps each line with the product and receipt it produced. That is the one change
 -- allowed after a draft closes, and only that: every other column must be identical, so an
 -- approved purchase always matches the stock it created.
 if tg_op = 'UPDATE'
    and new.purchase_id = old.purchase_id
    and (to_jsonb(new) - 'product_id' - 'receipt_id') = (to_jsonb(old) - 'product_id' - 'receipt_id') then
  return new;
 end if;

 raise exception 'Purchase lines can only change while the purchase is a draft (status: %)', state
  using errcode = 'check_violation';
end $$;

create trigger purchase_lines_draft_only
 before insert or update or delete on public.supplier_purchase_lines
 for each row execute function public.guard_purchase_editable();

create function public.guard_purchase_status() returns trigger language plpgsql
 set search_path = public as $$
begin
 if old.status in ('approved','rejected') and new.status is distinct from old.status then
  raise exception 'A purchase that is already % cannot be reopened', old.status using errcode = 'check_violation';
 end if;
 return new;
end $$;

create trigger supplier_purchases_final
 before update on public.supplier_purchases
 for each row execute function public.guard_purchase_status();

alter table public.suppliers enable row level security;
alter table public.supplier_purchases enable row level security;
alter table public.supplier_purchase_lines enable row level security;
revoke all on public.suppliers, public.supplier_purchases, public.supplier_purchase_lines
 from anon, authenticated;
grant select, insert, update, delete
 on public.suppliers, public.supplier_purchases, public.supplier_purchase_lines to service_role;

-- Inline supplier creation, idempotent on the name so a double submit cannot duplicate one.
create function public.upsert_supplier(who uuid, payload jsonb) returns uuid
 language plpgsql set search_path = public as $$
declare sid uuid; supplier_name text;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 supplier_name := trim(coalesce(payload->>'name',''));
 if length(supplier_name) < 2 then raise exception 'Supplier name is required'; end if;

 select id into sid from suppliers where lower(trim(name)) = lower(supplier_name);
 if sid is null then
  insert into suppliers(name, gstin, address, contact_name, phone, email, created_by)
   values (supplier_name, nullif(trim(coalesce(payload->>'gstin','')),''),
    coalesce(payload->>'address',''), coalesce(payload->>'contact_name',''),
    coalesce(payload->>'phone',''), coalesce(payload->>'email',''), who)
   returning id into sid;
  insert into commerce_audit(actor, action, detail)
   values (who, 'supplier_created', jsonb_build_object('supplier', sid, 'name', supplier_name));
 else
  -- Only fill blanks; never overwrite details an owner already recorded.
  update suppliers set
   gstin = coalesce(gstin, nullif(trim(coalesce(payload->>'gstin','')),'')),
   address = case when address = '' then coalesce(payload->>'address','') else address end,
   contact_name = case when contact_name = '' then coalesce(payload->>'contact_name','') else contact_name end,
   phone = case when phone = '' then coalesce(payload->>'phone','') else phone end,
   email = case when email = '' then coalesce(payload->>'email','') else email end
  where id = sid;
 end if;
 return sid;
end $$;

-- Save or replace a draft purchase and its lines in one transaction.
create function public.save_supplier_purchase(who uuid, payload jsonb) returns uuid
 language plpgsql set search_path = public as $$
declare pid uuid; sid uuid; line jsonb; existing text;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(payload->'lines') is distinct from 'array'
    or jsonb_array_length(payload->'lines') not between 1 and 200 then
  raise exception 'A purchase needs between 1 and 200 lines';
 end if;

 sid := upsert_supplier(who, payload->'supplier');
 pid := nullif(payload->>'id','')::uuid;

 if pid is null then
  insert into supplier_purchases(supplier_id, invoice_number, invoice_date, notes, created_by)
   values (sid, trim(payload->>'invoice_number'), (payload->>'invoice_date')::date,
    coalesce(payload->>'notes',''), who)
   returning id into pid;
 else
  select status into existing from supplier_purchases where id = pid for update;
  if existing is distinct from 'draft' then raise exception 'Only a draft purchase can be edited'; end if;
  update supplier_purchases set supplier_id = sid, invoice_number = trim(payload->>'invoice_number'),
   invoice_date = (payload->>'invoice_date')::date, notes = coalesce(payload->>'notes','')
   where id = pid;
  delete from supplier_purchase_lines where purchase_id = pid;
 end if;

 for line in select * from jsonb_array_elements(payload->'lines') loop
  insert into supplier_purchase_lines(
   purchase_id, product_id, sku, name, brand, category, subcategory, model_number,
   hsn, gst_bps, lot_reference, quantity, unit_cost_paise, freight_paise,
   mrp_paise, selling_price_paise, weight_grams, length_mm, width_mm, height_mm, warranty_months)
  values (pid, nullif(line->>'product_id','')::uuid, trim(line->>'sku'), trim(line->>'name'),
   coalesce(line->>'brand',''), coalesce(line->>'category',''), coalesce(line->>'subcategory',''),
   coalesce(line->>'model_number',''), trim(line->>'hsn'), (line->>'gst_bps')::int,
   trim(line->>'lot_reference'), (line->>'quantity')::int, (line->>'unit_cost_paise')::bigint,
   coalesce((line->>'freight_paise')::bigint, 0),
   nullif(line->>'mrp_paise','')::bigint, nullif(line->>'selling_price_paise','')::bigint,
   nullif(line->>'weight_grams','')::int, nullif(line->>'length_mm','')::int,
   nullif(line->>'width_mm','')::int, nullif(line->>'height_mm','')::int,
   nullif(line->>'warranty_months','')::int);
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_saved', jsonb_build_object('purchase', pid, 'lines', jsonb_array_length(payload->'lines')));
 return pid;
end $$;

create function public.submit_supplier_purchase(who uuid, pid uuid) returns void
 language plpgsql set search_path = public as $$
declare state text; incomplete int;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 select status into state from supplier_purchases where id = pid for update;
 if state is distinct from 'draft' then raise exception 'Only a draft purchase can be submitted'; end if;

 -- A line without a selling price cannot become sellable, so it is refused here rather than
 -- producing an unsellable published product later.
 select count(*) into incomplete from supplier_purchase_lines
  where purchase_id = pid and (selling_price_paise is null or selling_price_paise <= 0);
 if incomplete > 0 then
  raise exception 'Every line needs a selling price before submission (% incomplete)', incomplete;
 end if;

 update supplier_purchases set status = 'submitted', submitted_at = now() where id = pid;
 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_submitted', jsonb_build_object('purchase', pid));
end $$;

create function public.reject_supplier_purchase(who uuid, pid uuid, reason text) returns void
 language plpgsql set search_path = public as $$
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 update supplier_purchases set status = 'rejected', reviewed_by = who, reviewed_at = now(),
  review_note = coalesce(reason,'') where id = pid and status = 'submitted';
 if not found then raise exception 'Only a submitted purchase can be rejected'; end if;
 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_rejected', jsonb_build_object('purchase', pid));
end $$;

-- Approval: the whole chain, in one transaction. Either every line receives stock and publishes,
-- or none does.
create function public.approve_supplier_purchase(who uuid, pid uuid, publish boolean default true)
 returns jsonb language plpgsql set search_path = public as $$
declare
 state text; line supplier_purchase_lines%rowtype; target uuid; rid uuid;
 created int := 0; replenished int := 0; published int := 0; landed bigint;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 select status into state from supplier_purchases where id = pid for update;
 if state is distinct from 'submitted' then raise exception 'Only a submitted purchase can be approved'; end if;

 for line in select * from supplier_purchase_lines where purchase_id = pid order by created_at loop
  target := line.product_id;

  if target is null then
   select id into target from products where lower(sku) = lower(line.sku);
  end if;

  if target is null then
   -- A new product starts unpublished with no stock; stock arrives through the receipt below.
   insert into products(sku, name, description, price_paise, stock, active, category, subcategory,
    gst_bps, hsn, model_number, reference_mrp_paise)
   values (line.sku, line.name, '', line.selling_price_paise, 0, false,
    nullif(line.category,''), coalesce(nullif(line.subcategory,''),''),
    line.gst_bps, line.hsn, coalesce(nullif(line.model_number,''),''), line.mrp_paise)
   returning id into target;
   created := created + 1;
  else
   -- Replenishment: keep the listing, refresh price and tax classification from this purchase.
   update products set price_paise = line.selling_price_paise,
    reference_mrp_paise = coalesce(line.mrp_paise, reference_mrp_paise),
    hsn = line.hsn, gst_bps = line.gst_bps
   where id = target;
   replenished := replenished + 1;
  end if;

  update supplier_purchase_lines set product_id = target where id = line.id;

  -- stock_receipts.id carries no default, so it is generated here rather than relied upon.
  insert into stock_receipts(id, product_id, supplier, lot_reference, purchase_date, quantity,
   hsn, gst_bps, requested_by, status)
  select gen_random_uuid(), target, s.name, line.lot_reference, p.invoice_date, line.quantity,
   line.hsn, line.gst_bps, who, 'pending'
  from supplier_purchases p join suppliers s on s.id = p.supplier_id
  where p.id = pid
  returning id into rid;

  update supplier_purchase_lines set receipt_id = rid where id = line.id;

  -- Landed cost per piece: the invoice price plus this line's share of freight.
  landed := line.unit_cost_paise + (line.freight_paise / greatest(line.quantity, 1));
  perform review_stock_receipt(who, rid, true, landed, line.gst_bps);

  if publish and line.selling_price_paise > 0 and line.hsn is not null then
   update products set active = true, published_at = coalesce(published_at, now())
    where id = target and stock > 0;
   if found then published := published + 1; end if;
  end if;
 end loop;

 update supplier_purchases set status = 'approved', reviewed_by = who, reviewed_at = now() where id = pid;
 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_approved',
   jsonb_build_object('purchase', pid, 'created', created, 'replenished', replenished, 'published', published));

 return jsonb_build_object('purchase', pid, 'products_created', created,
  'products_replenished', replenished, 'products_published', published);
end $$;

revoke all on function public.upsert_supplier(uuid,jsonb), public.save_supplier_purchase(uuid,jsonb),
 public.submit_supplier_purchase(uuid,uuid), public.reject_supplier_purchase(uuid,uuid,text),
 public.approve_supplier_purchase(uuid,uuid,boolean), public.guard_purchase_editable(),
 public.guard_purchase_status()
 from public, anon, authenticated;
grant execute on function public.upsert_supplier(uuid,jsonb), public.save_supplier_purchase(uuid,jsonb),
 public.submit_supplier_purchase(uuid,uuid), public.reject_supplier_purchase(uuid,uuid,text),
 public.approve_supplier_purchase(uuid,uuid,boolean) to service_role;

-- ===== 063_commercial_commissioning.sql =====
-- Master 35: commercial commissioning.
--
-- A connected workspace can hold 169 reviewed catalogue references and still have zero sellable
-- products, because every product had to be created by hand. This converts selected references
-- into product drafts in bulk, so the owner fills in commercial detail rather than retyping a
-- catalogue.
--
-- A draft is an ordinary product row with active = false and no stock. It is not sellable and
-- does not appear on the storefront. It becomes sellable only when it has a price, an HSN code
-- and received stock, and only when the owner publishes it.

-- Where a product came from, so commissioning is traceable and repeatable.
alter table public.products add column commissioned_from text;
comment on column public.products.commissioned_from is
 'candidate_key of the catalogue reference this draft was commissioned from, when applicable.';
create index products_commissioned_idx on public.products(commissioned_from)
 where commissioned_from is not null;

-- Create drafts from reviewed references. Existing SKUs are skipped, never overwritten, so the
-- action is safe to repeat and cannot damage a product the owner has already configured.
create function public.commission_catalogue_references(who uuid, keys text[])
 returns jsonb language plpgsql set search_path = public as $$
declare created int := 0; skipped int := 0; r record;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if keys is null or array_length(keys, 1) is null then raise exception 'Select at least one model'; end if;
 if array_length(keys, 1) > 500 then raise exception 'Select at most 500 models at a time'; end if;

 for r in
  select c.candidate_key, c.proposed_sku, c.name, c.brand, c.model, c.category
  from catalogue_references c
  where c.candidate_key = any(keys)
  order by c.brand, c.model
 loop
  if exists (select 1 from products p where lower(p.sku) = lower(r.proposed_sku)) then
   skipped := skipped + 1;
   continue;
  end if;

  -- price 0, stock 0, inactive: a draft, deliberately not sellable.
  insert into products(sku, name, description, price_paise, stock, active, category,
   subcategory, gst_bps, hsn, model_number, commissioned_from)
  values (r.proposed_sku, r.name, '', 0, 0, false, coalesce(r.category, 'Tools'), '',
   0, null, coalesce(r.model, ''), r.candidate_key);
  created := created + 1;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'catalogue_commissioned',
   jsonb_build_object('requested', array_length(keys, 1), 'created', created, 'skipped', skipped));

 return jsonb_build_object('requested', array_length(keys, 1), 'created', created, 'skipped', skipped);
end $$;

-- Apply commercial detail to drafts in bulk, from the workspace or an imported spreadsheet.
-- Only the keys actually supplied are written: a blank cell leaves the stored value alone rather
-- than clearing it, so a partially filled sheet cannot wipe work already done.
create function public.bulk_update_product_commercials(who uuid, rows jsonb)
 returns jsonb language plpgsql set search_path = public as $$
-- target_sku, not sku: a variable named after the column makes the lookup ambiguous.
declare updated int := 0; missing int := 0; row jsonb; target uuid; target_sku text;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(rows) is distinct from 'array' then raise exception 'A list of rows is required'; end if;
 if jsonb_array_length(rows) > 1000 then raise exception 'At most 1000 rows at a time'; end if;

 for row in select * from jsonb_array_elements(rows) loop
  target_sku := upper(trim(row->>'sku'));
  select p.id into target from products p where upper(p.sku) = target_sku;
  if target is null then missing := missing + 1; continue; end if;

  update products set
   name = coalesce(nullif(trim(row->>'name'),''), name),
   description = coalesce(row->>'description', description),
   hsn = coalesce(nullif(trim(row->>'hsn'),''), hsn),
   gst_bps = coalesce((row->>'gst_bps')::int, gst_bps),
   price_paise = coalesce((row->>'price_paise')::bigint, price_paise),
   reference_mrp_paise = coalesce((row->>'mrp_paise')::bigint, reference_mrp_paise),
   model_number = coalesce(nullif(trim(row->>'model_number'),''), model_number),
   category = coalesce(nullif(trim(row->>'category'),''), category),
   subcategory = coalesce(nullif(trim(row->>'subcategory'),''), subcategory)
  where id = target;
  updated := updated + 1;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'bulk_commercial_update', jsonb_build_object('updated', updated, 'unmatched', missing));
 return jsonb_build_object('updated', updated, 'unmatched', missing);
end $$;

-- Publish drafts the owner has approved. A product is refused unless it is genuinely sellable:
-- a price, a valid HSN code, a GST rate and stock on hand. Nothing is published on its behalf.
create function public.publish_commissioned_products(who uuid, skus text[])
 returns jsonb language plpgsql set search_path = public as $$
declare published int := 0; blocked jsonb := '[]'::jsonb; p products%rowtype; reasons text[];
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if skus is null or array_length(skus, 1) is null then raise exception 'Select at least one product'; end if;

 for p in select * from products where upper(sku) = any (select upper(unnest(skus))) for update loop
  reasons := array[]::text[];
  if coalesce(p.price_paise, 0) <= 0 then reasons := array_append(reasons, 'no selling price'); end if;
  if p.hsn is null or p.hsn !~ '^[0-9]{4,8}$' then reasons := array_append(reasons, 'no valid HSN code'); end if;
  if coalesce(p.gst_bps, 0) <= 0 then reasons := array_append(reasons, 'no GST rate'); end if;
  if coalesce(p.stock, 0) <= 0 then reasons := array_append(reasons, 'no stock received'); end if;

  if array_length(reasons, 1) is null then
   update products set active = true, published_at = coalesce(published_at, now()) where id = p.id;
   published := published + 1;
  else
   blocked := blocked || jsonb_build_object('sku', p.sku, 'reasons', to_jsonb(reasons));
  end if;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'commissioned_publish', jsonb_build_object('published', published, 'blocked', jsonb_array_length(blocked)));
 return jsonb_build_object('published', published, 'blocked', blocked);
end $$;

-- One read for the commissioning dashboard.
create function public.commissioning_status() returns jsonb language sql stable
 set search_path = public as $$
 select jsonb_build_object(
  'references_total',   (select count(*) from catalogue_references),
  'references_reviewed',(select count(*) from catalogue_references where visible),
  'references_pending', (select count(*) from catalogue_references c
     where not exists (select 1 from products p where lower(p.sku) = lower(c.proposed_sku))),
  'drafts',             (select count(*) from products where not active),
  'drafts_priced',      (select count(*) from products where not active and coalesce(price_paise,0) > 0),
  'drafts_with_hsn',    (select count(*) from products where not active and hsn ~ '^[0-9]{4,8}$'),
  'drafts_with_stock',  (select count(*) from products where not active and coalesce(stock,0) > 0),
  'drafts_ready',       (select count(*) from products where not active and coalesce(price_paise,0) > 0
     and hsn ~ '^[0-9]{4,8}$' and coalesce(gst_bps,0) > 0 and coalesce(stock,0) > 0),
  'published',          (select count(*) from products where active),
  'sellable',           (select count(*) from products where active and coalesce(stock,0) > 0 and coalesce(price_paise,0) > 0),
  'delivery_zones',     (select count(*) from delivery_zones where active),
  'billing_approved',   coalesce((select approved and fee_policy_approved from billing_settings where id), false)
 )
$$;

revoke all on function public.commission_catalogue_references(uuid,text[]),
 public.bulk_update_product_commercials(uuid,jsonb),
 public.publish_commissioned_products(uuid,text[]),
 public.commissioning_status()
 from public, anon, authenticated;
grant execute on function public.commission_catalogue_references(uuid,text[]),
 public.bulk_update_product_commercials(uuid,jsonb),
 public.publish_commissioned_products(uuid,text[]),
 public.commissioning_status() to service_role;

-- ===== 064_lot_hsn_and_invoice_delivery.sql =====
-- Master 36, two business rules the owner described.
--
-- 1. HSN belongs to a lot, not permanently to a product.
--    Every piece in one lot shares an HSN. The next lot of the same drill can be classified
--    differently, so once a product sells out, the HSN must be confirmed again before the next
--    lot is received rather than silently inherited from the lot that just ended.
--
-- 2. A customer's GST invoice can be downloaded or emailed, and the business needs to know which
--    happened. "Was it sent?" and "did they open it?" are different questions and are recorded
--    separately.

-- ── 1. Per-lot HSN ──────────────────────────────────────────────────────────
alter table public.products
 add column hsn_needs_confirmation boolean not null default false,
 add column hsn_confirmed_at timestamptz,
 add column last_sold_out_at timestamptz;

comment on column public.products.hsn_needs_confirmation is
 'Set when the product sells out. The next lot must confirm its own HSN before it is received.';

create index products_hsn_confirmation_idx on public.products(hsn_needs_confirmation)
 where hsn_needs_confirmation;

/* Stock reaching zero ends a lot. The next lot is a new classification decision, so the flag is
   raised here rather than in application code: every path that moves stock goes through this
   table, so none of them can forget. */
create function public.flag_hsn_on_stock_out() returns trigger language plpgsql
 set search_path = public as $$
begin
 if coalesce(old.stock, 0) > 0 and coalesce(new.stock, 0) <= 0 then
  new.hsn_needs_confirmation := true;
  new.last_sold_out_at := now();
 end if;
 return new;
end $$;

create trigger products_hsn_on_stock_out before update of stock on public.products
 for each row execute function public.flag_hsn_on_stock_out();

/* Confirming the HSN for an incoming lot. Supplying the same code as last time is a legitimate
   answer — the point is that someone decided, not that the value changed. */
create function public.confirm_lot_hsn(who uuid, target uuid, code text, rate_bps integer)
 returns void language plpgsql set search_path = public as $$
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if code !~ '^[0-9]{4,8}$' then raise exception 'An HSN code is 4 to 8 digits'; end if;
 if rate_bps is null or rate_bps < 0 or rate_bps > 5000 then raise exception 'GST rate is out of range'; end if;

 update products set hsn = code, gst_bps = rate_bps,
  hsn_needs_confirmation = false, hsn_confirmed_at = now()
 where id = target;
 if not found then raise exception 'Product not found'; end if;

 insert into commerce_audit(actor, action, detail)
  values (who, 'lot_hsn_confirmed', jsonb_build_object('product', target, 'hsn', code, 'gst_bps', rate_bps));
end $$;

-- ── 2. Invoice delivery and download ────────────────────────────────────────
create table public.invoice_deliveries (
 order_id uuid primary key references public.orders(id) on delete cascade,
 emailed_at timestamptz,
 email_to text,
 email_attempts integer not null default 0,
 last_email_error text,
 first_downloaded_at timestamptz,
 last_downloaded_at timestamptz,
 download_count integer not null default 0,
 updated_at timestamptz not null default now()
);

comment on table public.invoice_deliveries is
 'Whether a customer GST invoice was emailed and whether the customer actually downloaded it.';

alter table public.invoice_deliveries enable row level security;
revoke all on public.invoice_deliveries from anon, authenticated;
grant select, insert, update on public.invoice_deliveries to service_role;

/* Called when the customer actually fetches the PDF. Counting downloads separately from sends is
   the point: an email that was delivered but never opened is not the same as a collected
   invoice. */
create function public.record_invoice_download(oid uuid) returns void
 language plpgsql set search_path = public as $$
begin
 insert into invoice_deliveries(order_id, first_downloaded_at, last_downloaded_at, download_count)
  values (oid, now(), now(), 1)
 on conflict (order_id) do update set
  first_downloaded_at = coalesce(invoice_deliveries.first_downloaded_at, now()),
  last_downloaded_at = now(),
  download_count = invoice_deliveries.download_count + 1,
  updated_at = now();
end $$;

create function public.record_invoice_email(oid uuid, recipient text, failure text default null)
 returns void language plpgsql set search_path = public as $$
begin
 insert into invoice_deliveries(order_id, emailed_at, email_to, email_attempts, last_email_error)
  values (oid, case when failure is null then now() end, recipient, 1, failure)
 on conflict (order_id) do update set
  emailed_at = case when failure is null then now() else invoice_deliveries.emailed_at end,
  email_to = coalesce(recipient, invoice_deliveries.email_to),
  email_attempts = invoice_deliveries.email_attempts + 1,
  last_email_error = failure,
  updated_at = now();
end $$;

revoke all on function public.confirm_lot_hsn(uuid,uuid,text,integer),
 public.record_invoice_download(uuid), public.record_invoice_email(uuid,text,text),
 public.flag_hsn_on_stock_out()
 from public, anon, authenticated;
grant execute on function public.confirm_lot_hsn(uuid,uuid,text,integer),
 public.record_invoice_download(uuid), public.record_invoice_email(uuid,text,text) to service_role;

-- ===== 065_invoice_warranty_and_drafts.sql =====
-- Snapshot warranty terms only when every unit is accounted for by an approved purchase.
-- An older, untracked lot has unknown terms. Never infer those from a newer purchase.
create index if not exists supplier_purchase_receipt_lookup on public.supplier_purchase_lines(receipt_id)
 where receipt_id is not null;

create function public.snapshot_lot_warranty() returns trigger language plpgsql set search_path=public as $$
declare item jsonb; result jsonb := '[]'; terms jsonb; pieces integer; covered integer;
begin
 if jsonb_typeof(new.snapshot->'items') is distinct from 'array' then return new; end if;
 for item in select value from jsonb_array_elements(new.snapshot->'items') loop
  item := item - 'warranty_terms';
  select sum(n),sum(n) filter(where months is not null),
   jsonb_agg(jsonb_build_object('quantity',n,'months',months) order by months)
   into pieces,covered,terms from (
    select pl.warranty_months months, sum(m.quantity) n
    from inventory_lot_movements m join inventory_lots l on l.id=m.lot_id
    left join (supplier_purchase_lines pl join supplier_purchases sp
      on sp.id=pl.purchase_id and sp.status='approved')
     on pl.receipt_id=l.receipt_id and pl.product_id=m.product_id
    where m.order_id=new.order_id and m.kind='reserve' and m.product_id::text=item->>'product_id'
     and not exists(select 1 from inventory_lot_movements r where r.reverses_id=m.id)
    group by pl.warranty_months
   ) groups_by_term;
  if covered=pieces and pieces=(item->>'quantity')::integer then
   item:=item||jsonb_build_object('warranty_terms',terms);
  end if;
  result:=result||jsonb_build_array(item);
 end loop;
 new.snapshot:=jsonb_set(new.snapshot,'{items}',result);
 return new;
end $$;
create trigger invoice_warranty before insert on public.invoices for each row execute function public.snapshot_lot_warranty();

-- Receiving approval already verifies tax classification against the locked product.
create function public.complete_receipt_confirmation() returns trigger language plpgsql set search_path=public as $$
begin
 if old.status='pending' and new.status='approved' and new.hsn ~ '^[0-9]{4,8}$' then
  update products set hsn_needs_confirmation=false,hsn_confirmed_at=now()
   where id=new.product_id and hsn=new.hsn and gst_bps=new.gst_bps and stock>0;
 end if;
 return new;
end $$;
create trigger receipt_confirmation after update of status on public.stock_receipts
 for each row execute function public.complete_receipt_confirmation();
revoke execute on function public.snapshot_lot_warranty(),public.complete_receipt_confirmation() from public,anon,authenticated;

-- Commissioning imports are draft-only. A stale export must not change a published listing.
create or replace function public.bulk_update_product_commercials(who uuid, rows jsonb)
 returns jsonb language plpgsql set search_path = public as $$
-- target_sku, not sku: a variable named after the column makes the lookup ambiguous.
declare updated int := 0; missing int := 0; row jsonb; target uuid; target_sku text;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(rows) is distinct from 'array' then raise exception 'A list of rows is required'; end if;
 if jsonb_array_length(rows) > 1000 then raise exception 'At most 1000 rows at a time'; end if;

 for row in select * from jsonb_array_elements(rows) loop
  target_sku := upper(trim(row->>'sku'));
  select p.id into target from products p where upper(p.sku) = target_sku and not p.active for update;
  if target is null then missing := missing + 1; continue; end if;

  update products set
   name = coalesce(nullif(trim(row->>'name'),''), name),
   description = coalesce(row->>'description', description),
   hsn = coalesce(nullif(trim(row->>'hsn'),''), hsn),
   gst_bps = coalesce((row->>'gst_bps')::int, gst_bps),
   price_paise = coalesce((row->>'price_paise')::bigint, price_paise),
   reference_mrp_paise = coalesce((row->>'mrp_paise')::bigint, reference_mrp_paise),
   model_number = coalesce(nullif(trim(row->>'model_number'),''), model_number),
   category = coalesce(nullif(trim(row->>'category'),''), category),
   subcategory = coalesce(nullif(trim(row->>'subcategory'),''), subcategory)
  where id = target;
  updated := updated + 1;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'bulk_commercial_update', jsonb_build_object('updated', updated, 'unmatched', missing));
 return jsonb_build_object('updated', updated, 'unmatched', missing);
end $$;
-- Bind only owner-selected drafts. The exact SKU, model and active brand must all agree.
create function public.classify_commissioned_drafts(who uuid, selection text[], category_target uuid)
returns integer language plpgsql set search_path=public as $$
declare prod products%rowtype; ref catalogue_references%rowtype; brand_target uuid;
 cat shop_categories%rowtype; parent_name text; changed integer:=0;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if coalesce(cardinality(selection),0) not between 1 and 500 then raise exception 'Choose 1 to 500 drafts';end if;
 select * into cat from shop_categories where id=category_target and active;
 if not found then raise exception 'Choose an active category';end if;
 if cat.parent_id is not null then
  select name into parent_name from shop_categories where id=cat.parent_id and active;
  if not found then raise exception 'Parent category is inactive';end if;
 end if;
 for prod in select * from products where sku=any(selection) and not active and commissioned_from is not null order by id for update loop
  select * into ref from catalogue_references where candidate_key=prod.commissioned_from
   and proposed_sku=prod.sku and lower(trim(model))=lower(trim(prod.model_number)) for share;
  if not found then raise exception 'Check model and SKU for %',prod.sku;end if;
  select id into brand_target from shop_brands where active and lower(trim(name))=lower(trim(ref.brand));
  if not found then raise exception 'Create or activate the brand for %',prod.sku;end if;
  if prod.brand_id is not null and prod.brand_id<>brand_target then raise exception 'Check brand for %',prod.sku;end if;
  insert into catalogue_reviews(candidate_key,product_id,stage,updated_by)
   values(ref.candidate_key,prod.id,'awaiting_tax_shipping',who)
   on conflict(candidate_key) do update set product_id=excluded.product_id,stage=excluded.stage,updated_by=who,updated_at=now()
   where catalogue_reviews.stage not in ('published','archived') and
    (catalogue_reviews.product_id is null or catalogue_reviews.product_id=prod.id);
  if not found then raise exception 'Review link unavailable for %',prod.sku;end if;
  update products set brand_id=brand_target,category_id=cat.id,category=coalesce(parent_name,cat.name),
   subcategory=case when parent_name is null then '' else cat.name end where id=prod.id;
  changed:=changed+1;
 end loop;
 if changed<>cardinality(selection) then raise exception 'Some drafts have changed. Refresh and retry';end if;
 insert into commerce_audit(actor,action,detail) values(who,'commissioned_classification',jsonb_build_object('skus',selection,'category',cat.id));
 return changed;
end $$;
revoke execute on function public.classify_commissioned_drafts(uuid,text[],uuid) from public,anon,authenticated;
grant execute on function public.classify_commissioned_drafts(uuid,text[],uuid) to service_role;

-- Keep all activation paths subject to the existing linked catalogue approval trigger.
create function public.require_commission_link() returns trigger language plpgsql set search_path=public as $$
begin
 if new.active and not old.active and new.commissioned_from is not null and not exists(
  select 1 from catalogue_reviews rv join catalogue_references r on r.candidate_key=rv.candidate_key
   join shop_brands b on b.id=new.brand_id and b.active and lower(trim(b.name))=lower(trim(r.brand))
  where rv.product_id=new.id and r.candidate_key=new.commissioned_from and r.proposed_sku=new.sku
    and lower(trim(new.model_number))=lower(trim(r.model)) and rv.stage in ('ready_for_approval','published')
 ) then raise exception 'Confirm the draft brand, SKU, model and category before publication';end if;
 return new;
end $$;
revoke execute on function public.require_commission_link() from public,anon,authenticated;
create trigger commissioned_link_check before update of active on public.products for each row execute function public.require_commission_link();

create or replace function public.publish_commissioned_products(who uuid, skus text[])
 returns jsonb language plpgsql set search_path = public as $$
declare published int := 0; blocked jsonb := '[]'::jsonb; p products%rowtype; reasons text[];
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if skus is null or array_length(skus, 1) is null then raise exception 'Select at least one product'; end if;

 for p in select * from products where not active and upper(sku) = any (select upper(unnest(skus))) for update loop
  reasons := array[]::text[];
  if coalesce(p.price_paise, 0) <= 0 then reasons := array_append(reasons, 'no selling price'); end if;
  if p.hsn is null or p.hsn !~ '^[0-9]{4,8}$' then reasons := array_append(reasons, 'no valid HSN code'); end if;
  if coalesce(p.gst_bps, 0) <= 0 then reasons := array_append(reasons, 'no GST rate'); end if;
  if coalesce(p.stock, 0) <= 0 then reasons := array_append(reasons, 'no stock received'); end if;

  if p.commissioned_from is not null then
   if not exists(select 1 from catalogue_reviews where candidate_key=p.commissioned_from and product_id=p.id
     and stage in ('awaiting_tax_shipping','ready_for_approval')) then reasons:=array_append(reasons,'review brand and category');end if;
   if coalesce(cardinality(p.gallery),0)=0 then reasons:=array_append(reasons,'no approved product photograph');end if;
  end if;
  if array_length(reasons, 1) is null then
   if p.commissioned_from is not null then perform approve_handover_publication(p.id,who);end if;
   update products set active = true, published_at = coalesce(published_at, now()) where id = p.id;
   published := published + 1;
  else
   blocked := blocked || jsonb_build_object('sku', p.sku, 'reasons', to_jsonb(reasons));
  end if;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'commissioned_publish', jsonb_build_object('published', published, 'blocked', jsonb_array_length(blocked)));
 return jsonb_build_object('published', published, 'blocked', blocked);
end $$;
-- Receiving never skips the dedicated owner publication step for commissioned products.
create or replace function public.approve_supplier_purchase(who uuid, pid uuid, publish boolean default true)
 returns jsonb language plpgsql set search_path = public as $$
declare
 state text; line supplier_purchase_lines%rowtype; target uuid; rid uuid;
 created int := 0; replenished int := 0; published int := 0; landed bigint;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 select status into state from supplier_purchases where id = pid for update;
 if state is distinct from 'submitted' then raise exception 'Only a submitted purchase can be approved'; end if;

 for line in select * from supplier_purchase_lines where purchase_id = pid order by created_at loop
  target := line.product_id;

  if target is null then
   select id into target from products where lower(sku) = lower(line.sku);
  end if;

  if target is null then
   -- A new product starts unpublished with no stock; stock arrives through the receipt below.
   insert into products(sku, name, description, price_paise, stock, active, category, subcategory,
    gst_bps, hsn, model_number, reference_mrp_paise)
   values (line.sku, line.name, '', line.selling_price_paise, 0, false,
    nullif(line.category,''), coalesce(nullif(line.subcategory,''),''),
    line.gst_bps, line.hsn, coalesce(nullif(line.model_number,''),''), line.mrp_paise)
   returning id into target;
   created := created + 1;
  else
   -- Replenishment: keep the listing, refresh price and tax classification from this purchase.
   update products set price_paise = line.selling_price_paise,
    reference_mrp_paise = coalesce(line.mrp_paise, reference_mrp_paise),
    hsn = line.hsn, gst_bps = line.gst_bps
   where id = target;
   replenished := replenished + 1;
  end if;

  update supplier_purchase_lines set product_id = target where id = line.id;

  -- stock_receipts.id carries no default, so it is generated here rather than relied upon.
  insert into stock_receipts(id, product_id, supplier, lot_reference, purchase_date, quantity,
   hsn, gst_bps, requested_by, status)
  select gen_random_uuid(), target, s.name, line.lot_reference, p.invoice_date, line.quantity,
   line.hsn, line.gst_bps, who, 'pending'
  from supplier_purchases p join suppliers s on s.id = p.supplier_id
  where p.id = pid
  returning id into rid;

  update supplier_purchase_lines set receipt_id = rid where id = line.id;

  -- Landed cost per piece: the invoice price plus this line's share of freight.
  landed := line.unit_cost_paise + (line.freight_paise / greatest(line.quantity, 1));
  perform review_stock_receipt(who, rid, true, landed, line.gst_bps);

  if publish and line.selling_price_paise > 0 and line.hsn is not null then
   update products set active = true, published_at = coalesce(published_at, now())
    where id = target and stock > 0 and commissioned_from is null;
   if found then published := published + 1; end if;
  end if;
 end loop;

 update supplier_purchases set status = 'approved', reviewed_by = who, reviewed_at = now() where id = pid;
 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_approved',
   jsonb_build_object('purchase', pid, 'created', created, 'replenished', replenished, 'published', published));

 return jsonb_build_object('purchase', pid, 'products_created', created,
  'products_replenished', replenished, 'products_published', published);
end $$;
notify pgrst,'reload schema';

commit;
