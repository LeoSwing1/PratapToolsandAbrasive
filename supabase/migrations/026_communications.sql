begin;
create table public.cart_reminder_preferences(user_id uuid primary key references auth.users(id) on delete cascade,enabled boolean not null default false,changed_at timestamptz not null default now());
create table public.cart_reminder_jobs(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,cart_id uuid not null references carts(id),revision uuid not null,recipient text not null,status text not null default 'running' check(status in ('running','accepted','review','skipped')),provider_id text,error text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(cart_id,revision));
create index cart_reminders_cooldown on public.cart_reminder_jobs(user_id,created_at desc);
create table public.owner_whatsapp_jobs(id uuid primary key default gen_random_uuid(),order_id uuid not null references orders(id),event_kind text not null,details text not null,status text not null default 'ready' check(status in ('ready','running','accepted','review','expired')),recipient text,provider_id text,error text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),unique(order_id,event_kind));
create index owner_whatsapp_queue on public.owner_whatsapp_jobs(status,created_at);
do $$ declare t text;begin foreach t in array array['cart_reminder_preferences','cart_reminder_jobs','owner_whatsapp_jobs'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.set_cart_reminder(uid uuid,active boolean) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null and email is not null) then raise exception 'Verified customer required'; end if;
 insert into cart_reminder_preferences(user_id,enabled) values(uid,active) on conflict(user_id) do update set enabled=excluded.enabled,changed_at=now();
end $$;
create function public.claim_cart_reminder() returns setof cart_reminder_jobs language plpgsql set search_path=public as $$
declare c record; begin
 if not pg_try_advisory_xact_lock(20261208,26) then return; end if;
 update cart_reminder_jobs set status='review',error='Interrupted send: verify provider acceptance',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 select p.user_id,x.cart_id,k.revision,u.email into c from cart_reminder_preferences p join customer_carts x on x.user_id=p.user_id join carts k on k.id=x.cart_id join auth.users u on u.id=p.user_id
 where p.enabled and u.email_confirmed_at is not null and u.email is not null and k.updated_at>=p.changed_at and k.updated_at between now()-interval '7 days' and now()-interval '24 hours' and jsonb_array_length(k.items)>0
 and not exists(select 1 from orders o where o.checkout_cart_id=k.id and o.checkout_cart_revision=k.revision and o.status<>'cancelled')
 and not exists(select 1 from cart_reminder_jobs j where j.cart_id=k.id and j.revision=k.revision)
 and not exists(select 1 from cart_reminder_jobs j where j.user_id=p.user_id and j.created_at>now()-interval '7 days')
 order by k.updated_at,k.id limit 1 for update of p skip locked;
 if not found then return; end if;
 return query insert into cart_reminder_jobs(user_id,cart_id,revision,recipient) values(c.user_id,c.cart_id,c.revision,c.email) on conflict do nothing returning *;
end $$;
create function public.cart_reminder_valid(jid uuid) returns boolean language sql stable set search_path=public as $$
 select exists(select 1 from cart_reminder_jobs j join cart_reminder_preferences p on p.user_id=j.user_id join carts c on c.id=j.cart_id join auth.users u on u.id=j.user_id where j.id=jid and j.status='running' and p.enabled and p.changed_at<=j.created_at and u.email_confirmed_at is not null and u.email=j.recipient and c.revision=j.revision and jsonb_array_length(c.items)>0 and not exists(select 1 from orders o where o.checkout_cart_id=c.id and o.checkout_cart_revision=c.revision and o.status<>'cancelled'));
$$;
-- Queue new events only, independent of email delivery. No retrospective notification flood.
create function public.queue_owner_whatsapp() returns trigger language plpgsql set search_path=public as $$ begin
 if new.kind='confirmed' then insert into owner_whatsapp_jobs(order_id,event_kind,details) values(new.order_id,new.kind,'INR '||round((new.payload->>'total_paise')::numeric/100,2)::text||' / '||coalesce(new.payload->>'payment_method','')) on conflict do nothing; end if;
 return new;
end $$;
create trigger owner_whatsapp_event after insert on owner_alerts for each row execute function public.queue_owner_whatsapp();
create function public.claim_owner_whatsapp(destination text) returns setof owner_whatsapp_jobs language plpgsql set search_path=public as $$ begin
 if destination !~ '^[1-9][0-9]{7,14}$' then raise exception 'Invalid destination'; end if;
 update owner_whatsapp_jobs set status='review',error='Interrupted send: inspect Meta before retry',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 update owner_whatsapp_jobs set status='expired',updated_at=now() where status='ready' and created_at<now()-interval '24 hours';
 return query update owner_whatsapp_jobs j set status='running',recipient=destination,updated_at=now() where j.id=(select x.id from owner_whatsapp_jobs x where x.status='ready' order by x.created_at,x.id limit 1 for update skip locked) returning j.*;
end $$;
revoke execute on function public.set_cart_reminder(uuid,boolean),public.claim_cart_reminder(),public.cart_reminder_valid(uuid),public.queue_owner_whatsapp(),public.claim_owner_whatsapp(text) from public,anon,authenticated;
grant execute on function public.set_cart_reminder(uuid,boolean),public.claim_cart_reminder(),public.cart_reminder_valid(uuid),public.claim_owner_whatsapp(text) to service_role;
commit;
