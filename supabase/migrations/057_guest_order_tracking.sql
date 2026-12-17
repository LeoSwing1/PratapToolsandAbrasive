begin;
-- 057_guest_order_tracking.sql
-- Guest order tracking lookup for the approved storefront, where customers purchase without
-- creating a store account.
--
-- The function returns ONE order id and nothing else, and only when BOTH the printed order
-- reference (the first characters of the order id, as shown on every customer document) AND the
-- mobile number recorded on that order are supplied. A reference alone returns nothing, so the
-- function cannot be used to enumerate orders. No name, address, email, amount or payment detail
-- leaves this function.
--
-- A lookup is also recorded so repeated failed attempts from the application can be rate limited
-- by the owner from the existing audit views.

create table if not exists public.order_lookup_attempts(
 id bigint generated always as identity primary key,
 reference text not null check(length(reference)<=40),
 matched boolean not null,
 created_at timestamptz not null default now()
);
alter table public.order_lookup_attempts enable row level security;
revoke all on public.order_lookup_attempts from anon,authenticated;
grant select,insert on public.order_lookup_attempts to service_role;
create index if not exists order_lookup_attempts_created_idx on public.order_lookup_attempts(created_at desc);

create or replace function public.find_order_by_reference(reference text, customer_mobile text)
returns uuid language plpgsql volatile security definer set search_path=public as $$
declare found uuid;
begin
 if reference is null or customer_mobile is null
    or length(trim(reference))<6 or customer_mobile !~ '^[6-9][0-9]{9}$' then
  return null;
 end if;

 select o.id into found
 from public.orders o
 where o.id::text like lower(trim(reference))||'%'
   and right(regexp_replace(coalesce(o.mobile,''),'\D','','g'),10)=customer_mobile
 limit 2;

 -- A prefix that matches more than one order is treated as no match rather than guessing.
 if (select count(*) from public.orders o
     where o.id::text like lower(trim(reference))||'%'
       and right(regexp_replace(coalesce(o.mobile,''),'\D','','g'),10)=customer_mobile) <> 1 then
  insert into public.order_lookup_attempts(reference,matched) values(left(trim(reference),40),false);
  return null;
 end if;

 insert into public.order_lookup_attempts(reference,matched) values(left(trim(reference),40),found is not null);
 return found;
end;
$$;

revoke execute on function public.find_order_by_reference(text,text) from public,anon,authenticated;
grant execute on function public.find_order_by_reference(text,text) to service_role;

commit;
