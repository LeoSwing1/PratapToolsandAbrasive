begin;
create table public.customer_whatsapp_preferences(user_id uuid primary key references auth.users(id) on delete cascade,recipient text not null check(recipient ~ '^91[6-9][0-9]{9}$'),enabled boolean not null default false,changed_at timestamptz not null default now());
create table public.customer_whatsapp_jobs(id uuid primary key default gen_random_uuid(),order_id uuid not null references orders(id),user_id uuid not null references auth.users(id),recipient text not null,event_kind text not null check(event_kind in ('confirmed','shipped','out_for_delivery','delivered','rto_initiated','rto_delivered')),details text not null,status text not null default 'ready' check(status in ('ready','running','accepted','review','expired','skipped')),provider_id text,error text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(order_id,event_kind));
create index customer_whatsapp_queue on customer_whatsapp_jobs(status,created_at);
do $$ declare t text;begin foreach t in array array['customer_whatsapp_preferences','customer_whatsapp_jobs'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.set_customer_whatsapp(uid uuid,active boolean) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare phone_number text;begin
 if not active then update customer_whatsapp_preferences set enabled=false,changed_at=now() where user_id=uid;return;end if;
 select regexp_replace(phone,'^\+','') into phone_number from auth.users where id=uid and phone_confirmed_at is not null and email_confirmed_at is not null;
 if phone_number is null or phone_number !~ '^91[6-9][0-9]{9}$' then raise exception 'Verified Indian mobile required';end if;
 insert into customer_whatsapp_preferences(user_id,recipient,enabled) values(uid,phone_number,true) on conflict(user_id) do update set recipient=excluded.recipient,enabled=true,changed_at=now();
end $$;
create function public.queue_customer_whatsapp() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$ begin
 if new.kind in ('confirmed','shipped','out_for_delivery','delivered','rto_initiated','rto_delivered') then
 insert into customer_whatsapp_jobs(order_id,user_id,recipient,event_kind,details)
 select o.id,p.user_id,p.recipient,new.kind,case new.kind when 'confirmed' then 'Order confirmed' when 'shipped' then 'Order shipped' when 'out_for_delivery' then 'Out for delivery' when 'delivered' then 'Delivered' when 'rto_initiated' then 'Returning to sender' else 'Returned to sender' end
 from orders o join customer_whatsapp_preferences p on p.user_id=o.customer_user_id join auth.users u on u.id=p.user_id
 where o.id=new.order_id and p.enabled and u.phone_confirmed_at is not null and regexp_replace(u.phone,'^\+','')=p.recipient and '91'||o.mobile=p.recipient on conflict do nothing;
 end if;return new;
end $$;
create trigger customer_whatsapp_event after insert on owner_alerts for each row execute function public.queue_customer_whatsapp();
create function public.customer_whatsapp_valid(jid uuid) returns boolean language sql stable security definer set search_path=public,pg_temp as $$ select exists(select 1 from customer_whatsapp_jobs j join customer_whatsapp_preferences p on p.user_id=j.user_id join auth.users u on u.id=p.user_id join orders o on o.id=j.order_id where j.id=jid and j.status='running' and p.enabled and p.changed_at<=j.created_at and p.recipient=j.recipient and u.phone_confirmed_at is not null and regexp_replace(u.phone,'^\+','')=j.recipient and o.customer_user_id=j.user_id and '91'||o.mobile=j.recipient and o.status='confirmed') $$;
create function public.claim_customer_whatsapp() returns setof customer_whatsapp_jobs language plpgsql security definer set search_path=public,pg_temp as $$ begin
 update customer_whatsapp_jobs set status='review',error='Interrupted send; inspect Meta before retry',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 update customer_whatsapp_jobs set status='expired',updated_at=now() where status='ready' and created_at<now()-interval '24 hours';
 return query update customer_whatsapp_jobs j set status='running',updated_at=now() where j.id=(select x.id from customer_whatsapp_jobs x where x.status='ready' order by x.created_at,x.id limit 1 for update skip locked) returning j.*;
end $$;
revoke execute on function public.set_customer_whatsapp(uuid,boolean),public.queue_customer_whatsapp(),public.customer_whatsapp_valid(uuid),public.claim_customer_whatsapp() from public,anon,authenticated;
grant execute on function public.set_customer_whatsapp(uuid,boolean),public.customer_whatsapp_valid(uuid),public.claim_customer_whatsapp() to service_role;
-- COD ownership is attached after order creation, in the same transaction.
create function public.queue_customer_whatsapp_on_link() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$ begin
 if new.status='confirmed' and new.customer_user_id is not null and old.customer_user_id is distinct from new.customer_user_id then
 insert into customer_whatsapp_jobs(order_id,user_id,recipient,event_kind,details)
 select new.id,p.user_id,p.recipient,'confirmed','Order confirmed' from customer_whatsapp_preferences p join auth.users u on u.id=p.user_id where p.user_id=new.customer_user_id and p.enabled and u.phone_confirmed_at is not null and regexp_replace(u.phone,'^\+','')=p.recipient and '91'||new.mobile=p.recipient on conflict do nothing;
 end if;return new;end $$;
create trigger customer_whatsapp_link after update of customer_user_id on orders for each row execute function public.queue_customer_whatsapp_on_link();
revoke execute on function public.queue_customer_whatsapp_on_link() from public,anon,authenticated;
commit;
