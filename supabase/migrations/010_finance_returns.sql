begin;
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
commit;
