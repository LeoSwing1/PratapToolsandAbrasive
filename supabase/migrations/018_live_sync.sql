begin;
-- Public invalidation events contain no order, customer, inventory quantity or payment payload.
create table public.catalogue_signals(id uuid primary key default gen_random_uuid(), created_at timestamptz not null default now());
alter table public.catalogue_signals enable row level security;
revoke all on public.catalogue_signals from public,anon,authenticated;
grant select on public.catalogue_signals to anon,authenticated;
grant select,insert,delete on public.catalogue_signals to service_role;
create policy catalogue_signal_read on public.catalogue_signals for select to anon,authenticated using (true);
create index catalogue_signals_age on public.catalogue_signals(created_at);
create function public.signal_catalogue() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into public.catalogue_signals default values; return null; end $$;
revoke execute on function public.signal_catalogue() from public,anon,authenticated;
create trigger catalogue_live_signal after insert or update or delete on public.products for each statement execute function public.signal_catalogue();
create trigger reviews_live_signal after insert or update or delete on public.product_reviews for each statement execute function public.signal_catalogue();
create trigger content_live_signal after insert or update or delete on public.storefront_content for each statement execute function public.signal_catalogue();
alter publication supabase_realtime add table public.catalogue_signals;
-- Expand the existing administrator-only stream, never expose business tables to anonymous clients.
do $$ declare t text; begin foreach t in array array['jobs','invoices','payment_reviews','owner_alerts','payment_reconciliation','finance_entries','refund_jobs','return_requests','product_reviews','storefront_content','automation_settings','fulfillment_approvals','automation_runs','shipment_packages'] loop
 if to_regclass('public.'||t) is not null then execute format('create trigger pt_live_signal after insert or update or delete on public.%I for each statement execute function public.signal_operation()',t); end if;
end loop; end $$;
-- Account cart identity is kept server-side, not in a cookie or browser storage.
create table public.customer_carts(user_id uuid primary key references auth.users(id) on delete cascade,cart_id uuid not null unique references public.carts(id));
alter table public.customer_carts enable row level security;
revoke all on public.customer_carts from public,anon,authenticated;
grant select,insert on public.customer_carts to service_role;
create function public.account_cart(uid uuid) returns uuid language plpgsql set search_path=public as $$
declare cid uuid; begin
 if uid is null then raise exception 'Missing customer'; end if;
 perform pg_advisory_xact_lock(hashtextextended(uid::text,872018));
 select cart_id into cid from public.customer_carts where user_id=uid;
 if found then return cid; end if;
 cid:=gen_random_uuid(); insert into public.carts(id) values(cid);
 insert into public.customer_carts(user_id,cart_id) values(uid,cid); return cid;
end $$;
revoke execute on function public.account_cart(uuid) from public,anon,authenticated;
grant execute on function public.account_cart(uuid) to service_role;
-- Authenticated customer invalidation stream: only the owning user can read their signals.
create table public.customer_sync_signals(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,topic text not null,created_at timestamptz not null default now());
alter table public.customer_sync_signals enable row level security;
revoke all on public.customer_sync_signals from public,anon,authenticated;
grant select on public.customer_sync_signals to authenticated;
grant select,insert,delete on public.customer_sync_signals to service_role;
create policy customer_signal_read on public.customer_sync_signals for select to authenticated using (user_id=(select auth.uid()));
create index customer_signal_owner on public.customer_sync_signals(user_id,created_at);
create index customer_signal_age on public.customer_sync_signals(created_at);
alter publication supabase_realtime add table public.customer_sync_signals;
create function public.signal_customer() returns trigger language plpgsql security definer set search_path=public as $$
declare uid uuid; begin
 if TG_TABLE_NAME='carts' then
  if new.items is not distinct from old.items then return new; end if;
  select user_id into uid from public.customer_carts where cart_id=new.id;
 elsif TG_TABLE_NAME='orders' then uid:=new.customer_user_id;
 else select customer_user_id into uid from public.orders where id=new.order_id;
 end if;
 if uid is not null then insert into public.customer_sync_signals(user_id,topic) values(uid,TG_TABLE_NAME); end if; return new;
end $$;
revoke execute on function public.signal_customer() from public,anon,authenticated;
create trigger cart_customer_signal after update of items on public.carts for each row execute function public.signal_customer();
create trigger order_customer_signal after insert or update on public.orders for each row execute function public.signal_customer();
create trigger shipment_customer_signal after insert or update on public.shipments for each row execute function public.signal_customer();
create trigger invoice_customer_signal after insert on public.invoices for each row execute function public.signal_customer();
-- Atomic compare-and-swap. The existing revision trigger generates a new revision on change.
create function public.save_cart_revision(cid uuid, expected uuid, next_items jsonb) returns jsonb language plpgsql set search_path=public as $$
declare c public.carts%rowtype; i record; available integer; begin
 if cid is null or expected is null or next_items is null or jsonb_typeof(next_items)<>'array' or jsonb_array_length(next_items)>100 then raise exception 'Invalid cart'; end if;
 if exists(select 1 from jsonb_to_recordset(next_items) as x(id uuid,quantity integer) where id is null or quantity is null or quantity not between 1 and 100) or (select count(distinct id) from jsonb_to_recordset(next_items) as x(id uuid,quantity integer))<>jsonb_array_length(next_items) then raise exception 'Invalid cart items'; end if;
 -- Ensure first concurrent mutations serialize even before a cart row exists.
 insert into public.carts(id) values(cid) on conflict do nothing;
 select * into c from public.carts where id=cid for update;
 if c.revision<>expected then return jsonb_build_object('conflict',true,'items',c.items,'revision',c.revision); end if;
 for i in select x.id,x.quantity from jsonb_to_recordset(next_items) as x(id uuid,quantity integer) where x.quantity>coalesce((select old.quantity from jsonb_to_recordset(c.items) as old(id uuid,quantity integer) where old.id=x.id),0) loop
  select stock into available from public.products where id=i.id and active;
  if not found or available<i.quantity then return jsonb_build_object('conflict',true,'items',c.items,'revision',c.revision,'reason','Stock changed'); end if;
 end loop;
 update public.carts set items=next_items,updated_at=now() where id=cid returning * into c;
 return jsonb_build_object('conflict',false,'items',c.items,'revision',c.revision);
end $$;
revoke execute on function public.save_cart_revision(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.save_cart_revision(uuid,uuid,jsonb) to service_role;
-- Bounded retention for invalidation signals only, no business data deletion.
create function public.prune_live_signals() returns void language sql set search_path=public as $$
 delete from public.customer_sync_signals where created_at<now()-interval '2 days';
 delete from public.catalogue_signals where created_at<now()-interval '2 days';
 delete from public.operation_signals where created_at<now()-interval '2 days';
$$;
revoke execute on function public.prune_live_signals() from public,anon,authenticated;
grant execute on function public.prune_live_signals() to service_role;
commit;
