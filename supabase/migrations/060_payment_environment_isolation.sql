begin;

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

commit;
