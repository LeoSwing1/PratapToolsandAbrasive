-- Daily business summary at 8:00 PM IST.
--
-- The report built in 028 fired after 09:00 IST and summarised YESTERDAY, with an operational
-- snapshot: what needs packing, what is in review. The owner asked for an evening summary of
-- TODAY'S trading: sales, operations, money and stock, with a product-wise stock file attached.
--
-- Forward-only. Nothing is dropped but the report function itself, which is replaced in the same
-- transaction; no table, column or row is removed, and 001-065 are untouched.

-- A per-product low-stock threshold. 5 was hardcoded in 028's snapshot; it stays the default, so
-- every existing product behaves exactly as before until the owner changes one.
alter table public.products add column if not exists low_stock_threshold integer not null default 5;
alter table public.products drop constraint if exists products_low_stock_threshold_sane;
alter table public.products add constraint products_low_stock_threshold_sane check (low_stock_threshold between 0 and 100000);

-- Product-wise stock, for the CSV attached to the summary. Opening stock is closing stock plus
-- what sold today minus what was received today, derived from the movements rather than stored,
-- so it cannot drift from the ledger.
create or replace function public.daily_stock_report(for_day date default (now() at time zone 'Asia/Kolkata')::date)
returns table(sku text, name text, category text, model_number text, opening integer, sold integer,
              received integer, closing integer, low_stock boolean, available integer)
language sql stable security definer set search_path=public as $$
 with span as (select (for_day::timestamp at time zone 'Asia/Kolkata') as s,
                      ((for_day+1)::timestamp at time zone 'Asia/Kolkata') as e),
 sold as (select i.product_id, sum(i.quantity)::int q from order_items i join orders o on o.id=i.order_id, span
          where o.created_at>=span.s and o.created_at<span.e and o.status<>'cancelled' group by i.product_id),
 recv as (select m.product_id, sum(m.quantity)::int q from inventory_lot_movements m, span
          where m.created_at>=span.s and m.created_at<span.e and m.quantity>0 group by m.product_id)
 select p.sku, p.name, p.category, p.model_number,
        (p.stock + coalesce(sold.q,0) - coalesce(recv.q,0))::int,
        coalesce(sold.q,0), coalesce(recv.q,0), p.stock,
        p.stock <= p.low_stock_threshold, p.stock
 from products p left join sold on sold.product_id=p.id left join recv on recv.product_id=p.id
 where p.active order by p.stock <= p.low_stock_threshold desc, p.stock, p.sku;
$$;
revoke all on function public.daily_stock_report(date) from public, anon, authenticated;
grant execute on function public.daily_stock_report(date) to service_role;

-- The claim. Same idempotency as before: one row per report_day, an advisory lock, stale running
-- rows swept into review. What changed is the hour it will fire and the day it describes.
-- The 028 function took two arguments; this one takes three, so the old signature is dropped and
-- the new one uses CREATE OR REPLACE. A plain CREATE would fail on any re-run, because by then
-- the three-argument function exists and the two-argument drop no longer matches anything.
drop function if exists public.claim_owner_daily_report(text,text);
create or replace function public.claim_owner_daily_report(to_email text, from_email text, after_hour integer default 20)
returns setof owner_daily_reports language plpgsql set search_path=public as $$
declare
  localnow timestamp := now() at time zone 'Asia/Kolkata';
  day date := (now() at time zone 'Asia/Kolkata')::date;
  day_start timestamptz := day::timestamp at time zone 'Asia/Kolkata';
  day_end timestamptz := (day+1)::timestamp at time zone 'Asia/Kolkata';
begin
  if not pg_try_advisory_xact_lock(20261218, 66) then return; end if;
  if after_hour < 0 or after_hour > 23 then raise exception 'Report hour must be 0-23'; end if;

  update owner_daily_reports set status='review',
    error='Interrupted or expired report; verify provider before replay', updated_at=now()
  where (status='running' and updated_at < now()-interval '5 minutes')
     or (status in ('ready','retry') and (report_day < day or attempts >= 3));

  -- Nothing is claimed before the configured hour, so a worker that runs every few minutes all
  -- day sends exactly one report, in the evening.
  if localnow::time < make_time(after_hour,0,0) then return; end if;

  insert into owner_daily_reports(report_day, recipient, sender, snapshot)
  values (day, to_email, from_email, jsonb_build_object(
    'sales_day', day,
    'generated_at_ist', to_char(localnow,'YYYY-MM-DD HH24:MI'),

    -- Sales. Cancelled orders are excluded from value but counted, so the two reconcile.
    'orders_received',      (select count(*) from orders where created_at>=day_start and created_at<day_end),
    'confirmed_orders',     (select count(*) from orders where created_at>=day_start and created_at<day_end and status='confirmed'),
    'cancelled_orders',     (select count(*) from orders where created_at>=day_start and created_at<day_end and status='cancelled'),
    'total_sales_paise',    (select coalesce(sum(total_paise),0) from orders where created_at>=day_start and created_at<day_end and status<>'cancelled'),
    'prepaid_orders',       (select count(*) from orders where created_at>=day_start and created_at<day_end and payment_method='prepaid' and status<>'cancelled'),
    'prepaid_value_paise',  (select coalesce(sum(total_paise),0) from orders where created_at>=day_start and created_at<day_end and payment_method='prepaid' and status<>'cancelled'),
    'cod_orders',           (select count(*) from orders where created_at>=day_start and created_at<day_end and payment_method='cod' and status<>'cancelled'),
    'cod_value_paise',      (select coalesce(sum(total_paise),0) from orders where created_at>=day_start and created_at<day_end and payment_method='cod' and status<>'cancelled'),
    'discount_paise',       (select coalesce(sum(discount_paise),0) from orders where created_at>=day_start and created_at<day_end and status<>'cancelled'),
    'gst_collected_paise',  (select coalesce(sum(tax_paise),0) from orders where created_at>=day_start and created_at<day_end and status<>'cancelled'),

    -- Money. Only a verified capture counts as received. An uncollected COD order is NOT cash,
    -- and is reported on its own line so it can never be read as revenue in hand.
    'online_received_paise',   (select coalesce(sum(total_paise),0) from orders where created_at>=day_start and created_at<day_end and payment_method='prepaid' and payment_status='paid'),
    'cod_pending_paise',       (select coalesce(sum(total_paise),0) from orders where payment_method='cod' and payment_status<>'paid' and status not in ('cancelled','returned')),
    'cod_collected_paise',     (select coalesce(sum(total_paise),0) from orders where created_at>=day_start and created_at<day_end and payment_method='cod' and payment_status='paid'),
    'refunded_paise',          (select coalesce(sum(refunded_paise),0) from payment_reconciliation where synced_at>=day_start and synced_at<day_end),
    'gateway_fee_paise',       (select coalesce(sum(coalesce(fee_paise,0)+coalesce(tax_paise,0)),0) from payment_reconciliation where synced_at>=day_start and synced_at<day_end),

    -- Operations.
    'awaiting_packing',   (select count(*) from shipments where packed_at is null and status in ('ready','running')),
    'packed_today',       (select count(*) from shipments where packed_at>=day_start and packed_at<day_end),
    'dispatched_today',   (select count(*) from shipments where handed_over_at>=day_start and handed_over_at<day_end),
    'delivered_today',    (select count(*) from shipments where status='delivered' and updated_at>=day_start and updated_at<day_end),
    'shipment_exceptions',(select count(*) from shipments where status='exception'),
    'needs_attention',    (select count(*) from jobs where status='review')
                        + (select count(*) from payment_reviews)
                        + (select count(*) from refund_jobs where status='review')
                        + (select count(*) from print_jobs where status='review'),

    -- Stock.
    'active_products',    (select count(*) from products where active),
    'units_sold',         (select coalesce(sum(i.quantity),0) from order_items i join orders o on o.id=i.order_id where o.created_at>=day_start and o.created_at<day_end and o.status<>'cancelled'),
    'low_stock',          (select count(*) from products where active and stock <= low_stock_threshold and stock > 0),
    'out_of_stock',       (select count(*) from products where active and stock = 0),
    'low_stock_items',    (select coalesce(jsonb_agg(to_jsonb(p)),'[]'::jsonb) from (select sku,name,stock from products where active and stock <= low_stock_threshold order by stock, sku limit 10) p)
  ))
  on conflict do nothing;

  return query update owner_daily_reports r set status='running', attempts=r.attempts+1,
    updated_at=now(), error=null
  where r.report_day=day and r.status in ('ready','retry') and r.attempts<3 and r.next_attempt_at<=now()
  returning r.*;
end $$;
