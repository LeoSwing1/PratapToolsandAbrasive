begin;
create table public.stock_adjustments(id bigint generated always as identity primary key, product_id uuid not null references public.products(id), delta integer not null check(delta<>0), reason text not null, actor_id uuid not null references auth.users(id), created_at timestamptz not null default now());
alter table public.stock_adjustments enable row level security;
revoke all on public.stock_adjustments from anon,authenticated;
create function public.adjust_product_stock(pid uuid, delta integer, reason text, actor uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=actor) then raise exception 'Unauthorized actor'; end if;
 if delta=0 or abs(delta::bigint)>100000 or length(trim(reason)) not between 3 and 300 then raise exception 'Invalid adjustment'; end if;
 update products set stock=stock+delta where id=pid and stock::bigint+delta between 0 and 1000000;
 if not found then raise exception 'Stock unavailable'; end if;
 insert into stock_adjustments(product_id,delta,reason,actor_id) values(pid,delta,reason,actor);
end $$;
revoke execute on function public.adjust_product_stock(uuid,integer,text,uuid) from public,anon,authenticated;
grant execute on function public.adjust_product_stock(uuid,integer,text,uuid) to service_role;
create table public.product_reviews(id uuid primary key default gen_random_uuid(),product_id uuid not null references public.products(id),customer_user_id uuid not null references auth.users(id),rating integer not null check(rating between 1 and 5),body text not null check(length(body) between 10 and 1000),status text not null default 'pending' check(status in ('pending','published','rejected')),created_at timestamptz not null default now(),unique(product_id,customer_user_id));
create index product_reviews_public_idx on public.product_reviews(product_id,status,created_at desc);
alter table public.product_reviews enable row level security;
revoke all on public.product_reviews from anon,authenticated;
create function public.admin_finance_summary() returns jsonb language sql stable set search_path=public as $$
 select jsonb_build_object('paid_prepaid_paise',coalesce(sum(total_paise) filter(where payment_method='prepaid' and payment_status='paid' and status='confirmed'),0), 'confirmed_cod_paise',coalesce(sum(total_paise) filter(where payment_method='cod' and status='confirmed'),0),'pending_prepaid_paise',coalesce(sum(total_paise) filter(where payment_method='prepaid' and status='pending'),0),'confirmed_count',count(*) filter(where status='confirmed'),'recorded_shipping_paise',coalesce(sum(shipping_paise) filter(where status='confirmed'),0),'recorded_cod_fees_paise',coalesce(sum(cod_paise) filter(where status='confirmed'),0)) from orders;
$$;
revoke execute on function public.admin_finance_summary() from public,anon,authenticated;
grant execute on function public.admin_finance_summary() to service_role;
commit;
