begin;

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

commit;
