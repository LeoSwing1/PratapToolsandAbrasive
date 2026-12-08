begin;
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
commit;
