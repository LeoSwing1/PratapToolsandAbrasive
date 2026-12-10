begin;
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
commit;
