begin;
-- Additive migration; only server-side service role may edit content.
create table public.storefront_content(id boolean primary key default true check(id), headline text not null default '', message text not null default '', logo_url text not null default '', support_email text not null default '', support_phone text not null default '', business_address text not null default '');
insert into public.storefront_content(id) values(true);
alter table public.storefront_content enable row level security;
revoke all on public.storefront_content from anon, authenticated;
alter table public.products add column gallery text[] not null default '{}';
alter table public.orders add column customer_user_id uuid references auth.users(id) on delete set null;
create index orders_customer_idx on public.orders(customer_user_id,created_at desc);
commit;
