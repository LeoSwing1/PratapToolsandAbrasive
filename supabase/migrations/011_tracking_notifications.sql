begin;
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
commit;
