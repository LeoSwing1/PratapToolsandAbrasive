begin;
-- Explicit grants: new projects may not automatically expose public tables to service_role.
grant select, insert, update, delete on table public.admins, public.products, public.orders, public.order_items, public.jobs, public.delivery_zones, public.carts, public.order_documents, public.payment_events, public.commerce_settings, public.shipments, public.shipment_packages, public.billing_settings, public.invoice_counters, public.invoices, public.print_jobs, public.payment_reviews, public.operation_signals, public.storefront_content, public.stock_adjustments, public.product_reviews, public.automation_settings, public.fulfillment_approvals, public.automation_runs, public.automation_audit, public.billing_destinations, public.owner_alerts, public.payment_reconciliation, public.finance_entries, public.return_requests, public.refund_jobs, public.commerce_audit, public.shipment_status_events, public.operations_lane, public.fulfillment_rules, public.fulfillment_checks to service_role;
grant usage, select on sequence public.order_documents_id_seq, public.print_jobs_id_seq, public.operation_signals_id_seq, public.stock_adjustments_id_seq, public.automation_audit_id_seq, public.commerce_audit_id_seq, public.shipment_status_events_id_seq to service_role;
-- Keep browser access strictly to the public catalogue, storefront content and admin-only signals.
revoke insert, update, delete, truncate, references, trigger on public.products, public.storefront_content, public.operation_signals from anon, authenticated;
grant select on public.products to anon, authenticated;
grant select on public.operation_signals to authenticated;

alter table public.commerce_settings add column require_billing_destination boolean not null default false;
create function public.guard_order_destination() returns trigger language plpgsql set search_path=public as $$
begin
 if exists(select 1 from commerce_settings where id and require_billing_destination) and not exists(select 1 from billing_destinations b where b.pincode=new.pincode and lower(trim(b.state_name))=lower(trim(new.state))) then
   raise exception 'Approved billing destination required';
 end if;
 return new;
end $$;
create trigger enforce_order_destination before insert on public.orders for each row execute function public.guard_order_destination();

-- Insert-only, all-or-nothing import of approved shipping zones and matching GST state maps.
create function public.import_delivery_policy(rows jsonb, actor uuid) returns integer language plpgsql set search_path=public as $$
declare r record; n integer:=0;
begin
 if not exists(select 1 from admins where user_id=actor) then raise exception 'Unauthorized'; end if;
 if jsonb_typeof(rows) is distinct from 'array' or jsonb_array_length(rows) not between 1 and 500 then raise exception 'Invalid batch'; end if;
 lock table delivery_zones, billing_destinations in share row exclusive mode;
 for r in select * from jsonb_to_recordset(rows) as x(pincode text,state_name text,state_code text,shipping_paise integer,cod_paise integer,cod_enabled boolean) loop
  if r.pincode is null or r.pincode !~ '^[1-9][0-9]{5}$' or r.state_name is null or length(trim(r.state_name)) not between 2 and 100 or r.state_code is null or r.state_code !~ '^[0-9]{2}$' or r.shipping_paise is null or r.shipping_paise not between 0 and 10000000 or r.cod_paise is null or r.cod_paise not between 0 and 10000000 or r.cod_enabled is null then raise exception 'Invalid delivery row'; end if;
  if exists(select 1 from delivery_zones where pincode=r.pincode) or exists(select 1 from billing_destinations where pincode=r.pincode) then raise exception 'Existing pincode; review individually'; end if;
  insert into delivery_zones(pincode,shipping_paise,cod_paise,cod_enabled,active) values(r.pincode,r.shipping_paise,r.cod_paise,r.cod_enabled,true);
  insert into billing_destinations(pincode,state_name,state_code,approved_by) values(r.pincode,trim(r.state_name),r.state_code,actor);
  n:=n+1;
 end loop;
 insert into automation_audit(actor,action) values(actor,'Approved delivery and billing policy import: '||n::text||' rows');
 return n;
end $$;
-- One database read for a consistent launch checklist, with no customer information.
create function public.launch_readiness() returns jsonb language sql stable set search_path=public as $$
 select jsonb_build_object(
  'administrators',(select count(*) from admins),
  'published_products',(select count(*) from products where active),
  'sellable_products',(select count(*) from products where active and stock>0 and price_paise>0),
  'products_missing_hsn',(select count(*) from products where active and (hsn is null or hsn !~ '^[0-9]{4,8}$')),
  'active_zones',(select count(*) from delivery_zones where active),
  'cod_zones',(select count(*) from delivery_zones where active and cod_enabled),
  'unmapped_zones',(select count(*) from delivery_zones z where z.active and not exists(select 1 from billing_destinations b where b.pincode=z.pincode)),
  'checkout_enabled',coalesce((select enabled and pricing_approved from commerce_settings where id),false),
  'prepaid_enabled',coalesce((select prepaid_enabled from commerce_settings where id),false),
  'destination_guard',coalesce((select require_billing_destination from commerce_settings where id),false),
  'billing_approved',coalesce((select approved and fee_policy_approved from billing_settings where id),false),
  'automation_enabled',coalesce((select enabled from automation_settings where id),false),
  'auto_invoice',coalesce((select enabled and auto_invoice from automation_settings where id),false),
  'auto_shipment',coalesce((select enabled and auto_shipment from automation_settings where id),false),
  'package_profiles',(select count(*) from fulfillment_rules where enabled),
  'last_worker_finished',(select max(finished_at) from automation_runs where status in ('done','attention')),
  'last_worker_status',(select status from automation_runs order by started_at desc limit 1),
  'jobs_review',(select count(*) from jobs where status='review'),
  'owner_alerts_review',(select count(*) from owner_alerts where status='review'),
  'print_jobs_waiting',(select count(*) from print_jobs where status='ready'),
  'media_bucket',(select exists(select 1 from storage.buckets where id='catalogue-media' and public))
 );
$$;
-- storage lookup is performed by the service role; keep the function invoker-security.
revoke execute on function public.guard_order_destination(),public.import_delivery_policy(jsonb,uuid),public.launch_readiness() from public,anon,authenticated;
grant execute on function public.import_delivery_policy(jsonb,uuid),public.launch_readiness() to service_role;
commit;
