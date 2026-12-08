begin;
create table public.customer_wishlist(user_id uuid not null references auth.users(id) on delete cascade,product_id uuid not null references public.products(id) on delete cascade,created_at timestamptz not null default now(),primary key(user_id,product_id));
create table public.customer_addresses(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,label text not null check(length(label) between 1 and 60),name text not null check(length(name) between 2 and 120),mobile text not null check(mobile ~ '^[6-9][0-9]{9}$'),address text not null check(length(address) between 8 and 500),city text not null check(length(city) between 2 and 100),state text not null check(length(state) between 2 and 100),pincode text not null check(pincode ~ '^[1-9][0-9]{5}$'),created_at timestamptz not null default now());
create index customer_addresses_owner on public.customer_addresses(user_id,created_at);
create table public.business_pages(slug text primary key check(slug in ('about','contact','faq','shipping','returns','privacy','terms')),title text not null check(length(title) between 1 and 120),body text not null check(length(body) between 1 and 30000),published boolean not null default false,updated_at timestamptz not null default now());
create table public.newsletter_subscriptions(user_id uuid primary key references auth.users(id) on delete cascade,email text not null check(length(email)<=200),consented_at timestamptz not null default now(),active boolean not null default true);
create table public.customer_content_audit(id bigint generated always as identity primary key,actor_id uuid not null references auth.users(id),action text not null,subject text not null,created_at timestamptz not null default now());
create index customer_orders_email_idx on public.orders(lower(email),created_at desc);
do $$ declare t text; begin foreach t in array array['customer_wishlist','customer_addresses','business_pages','newsletter_subscriptions','customer_content_audit'] loop execute format('alter table public.%I enable row level security',t); execute format('revoke all on public.%I from public,anon,authenticated',t); execute format('grant select,insert,update,delete on public.%I to service_role',t); end loop; end $$;
grant usage,select on sequence public.customer_content_audit_id_seq to service_role;
create function public.signal_customer_preference() returns trigger language plpgsql security definer set search_path=public as $$ begin insert into public.customer_sync_signals(user_id,topic) values(case when TG_OP='DELETE' then old.user_id else new.user_id end,TG_TABLE_NAME);return null;end $$;
revoke execute on function public.signal_customer_preference() from public,anon,authenticated;
create trigger wishlist_sync after insert or delete on public.customer_wishlist for each row execute function public.signal_customer_preference();
create trigger addresses_sync after insert or update or delete on public.customer_addresses for each row execute function public.signal_customer_preference();
create trigger business_pages_sync after insert or update or delete on public.business_pages for each statement execute function public.signal_catalogue();
create function public.save_customer_address(uid uuid,aid uuid,fields jsonb) returns uuid language plpgsql set search_path=public as $$ declare result uuid; begin
 if uid is null then raise exception 'Unauthorized';end if;
 perform pg_advisory_xact_lock(hashtextextended(uid::text,872021));
 if aid is null then
 if (select count(*) from customer_addresses where user_id=uid)>=20 then raise exception 'Address limit reached';end if;
 insert into customer_addresses(user_id,label,name,mobile,address,city,state,pincode) values(uid,fields->>'label',fields->>'name',fields->>'mobile',fields->>'address',fields->>'city',fields->>'state',fields->>'pincode') returning id into result;
 else update customer_addresses set label=fields->>'label',name=fields->>'name',mobile=fields->>'mobile',address=fields->>'address',city=fields->>'city',state=fields->>'state',pincode=fields->>'pincode' where id=aid and user_id=uid returning id into result; if not found then raise exception 'Address unavailable';end if;end if;
 return result;end $$;
revoke execute on function public.save_customer_address(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.save_customer_address(uuid,uuid,jsonb) to service_role;
create function public.save_business_page(actor uuid,pslug text,ptitle text,pbody text,visible boolean) returns void language plpgsql set search_path=public as $$ begin if not exists(select 1 from admins where user_id=actor) then raise exception 'Unauthorized';end if;insert into business_pages(slug,title,body,published) values(pslug,ptitle,pbody,visible) on conflict(slug) do update set title=excluded.title,body=excluded.body,published=excluded.published,updated_at=now();insert into customer_content_audit(actor_id,action,subject) values(actor,'save_business_page',pslug);end $$;
revoke execute on function public.save_business_page(uuid,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.save_business_page(uuid,text,text,text,boolean) to service_role;
create function public.workspace_sales_metrics() returns jsonb language sql stable set search_path=public as $$
 with days as (select generate_series((now() at time zone 'Asia/Kolkata')::date-13,(now() at time zone 'Asia/Kolkata')::date,interval '1 day')::date as day),series as (select d.day,coalesce(sum(o.total_paise) filter(where o.status='confirmed'),0) as value,count(o.id) as orders from days d left join orders o on (o.created_at at time zone 'Asia/Kolkata')::date=d.day group by d.day), delivered as (select distinct order_id from shipments where delivery_status='delivered'), totals as (select count(*) as all_orders,count(*) filter(where status='cancelled') as cancelled,count(*) filter(where status='pending') as pending,coalesce(sum(total_paise) filter(where status='confirmed'),0) as confirmed_value,coalesce(round(avg(total_paise) filter(where status='confirmed')),0) as avg_order,count(distinct coalesce(customer_user_id::text,lower(email))) as customers from orders)
 select to_jsonb(totals)||jsonb_build_object('delivered',(select count(*) from delivered),'series',(select jsonb_agg(to_jsonb(series) order by day) from series)) from totals;
$$;
revoke execute on function public.workspace_sales_metrics() from public,anon,authenticated;
grant execute on function public.workspace_sales_metrics() to service_role;
commit;
