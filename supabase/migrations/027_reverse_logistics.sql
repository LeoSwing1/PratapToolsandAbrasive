begin;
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
commit;
