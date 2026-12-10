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
