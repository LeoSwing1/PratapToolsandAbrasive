begin;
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
commit;
