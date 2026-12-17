begin;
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
commit;
