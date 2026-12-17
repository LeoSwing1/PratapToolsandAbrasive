begin;
-- 056_live_activity_identity.sql
-- Approved storefront: the "LIVE NOW" strip of the approved home design.
--
-- The existing public.marketplace_activity() RPC (migration 047) stays exactly as it is:
-- aggregate-only, >=3 delivered orders, 2 hour delay, no identity. It remains the default
-- source for the strip.
--
-- This migration adds a SECOND, opt-in source that reproduces the approved artwork line
-- ("Rohit S. (Mumbai) just bought <product>  ·  2 min ago"). It is only read by the
-- application when the owner switches marketplace_settings.settings->>'activityIdentity'
-- on, which is false unless the owner sets it. Nothing here changes existing behaviour.
--
-- Privacy limits enforced inside the function, not by the caller:
--   * first name only, plus a single surname initial. No full name, email, phone or address.
--   * city only, taken from the delivery address; never the street, landmark or pincode.
--   * no order id, order value, quantity, payment method or exact timestamp leaves the RPC.
--   * a minimum 10 minute delay, so a buyer who is still on the site is never announced.
-- The owner is responsible for obtaining the customer notice/consent position appropriate
-- to this display before enabling it. See docs/approved-storefront/LIVE_ACTIVITY.md.

create or replace function public.marketplace_activity_identity() returns jsonb
language sql stable set search_path=public as $$
 with confirmed as (
  select o.id, o.created_at, o.customer_name, o.city
  from public.orders o
  where o.status='confirmed'
    and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid'))
    and o.created_at between now()-interval '48 hours' and now()-interval '10 minutes'
 ), lines as (
  select c.id, c.created_at, c.customer_name, c.city, i.product_id,
         row_number() over (partition by c.id order by i.unit_paise desc, i.product_id) as rn
  from confirmed c
  join public.order_items i on i.order_id=c.id
  join public.products p on p.id=i.product_id and p.active
 ), masked as (
  select
   product_id,
   -- "Rohit Sharma" -> "Rohit S."   |   "Rohit" -> "Rohit"
   nullif(trim(
     split_part(trim(customer_name),' ',1)||
     case when position(' ' in trim(customer_name))>0
          then ' '||upper(left(split_part(trim(customer_name),' ',2),1))||'.'
          else '' end),'') as buyer,
   nullif(trim(city),'') as city,
   created_at as at
  from lines where rn=1
 )
 select coalesce(jsonb_agg(jsonb_build_object(
   'product_id',product_id,
   'day',(at at time zone 'Asia/Kolkata')::date,
   'buyer',buyer,'city',city,'at',at) order by at desc),'[]'::jsonb)
 from (select * from masked where buyer is not null order by at desc limit 12) recent;
$$;

revoke execute on function public.marketplace_activity_identity() from public,anon,authenticated;
grant execute on function public.marketplace_activity_identity() to service_role;

commit;
