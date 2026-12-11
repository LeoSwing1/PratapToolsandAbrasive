begin;
create table public.auth_recovery_limits(email_key text primary key,requested_at timestamptz not null default now());
create table public.auth_security_events(id bigint generated always as identity primary key,user_id uuid references auth.users(id) on delete set null,event text not null,status text not null,provider_id text,created_at timestamptz not null default now());
alter table public.auth_recovery_limits enable row level security;
alter table public.auth_security_events enable row level security;
revoke all on public.auth_recovery_limits,public.auth_security_events from public,anon,authenticated;
grant select,insert,update,delete on public.auth_recovery_limits to service_role;
grant select,insert on public.auth_security_events to service_role;
grant usage,select on sequence public.auth_security_events_id_seq to service_role;
create function public.auth_recovery_claim(email_key text) returns boolean language plpgsql set search_path=public as $$
begin
 if $1 !~ '^[a-f0-9]{64}$' then return false; end if;
 insert into auth_recovery_limits as l(email_key,requested_at) values($1,now()) on conflict on constraint auth_recovery_limits_pkey do update set requested_at=excluded.requested_at where l.requested_at < now()-interval '2 minutes';
 return found;
end $$;
revoke execute on function public.auth_recovery_claim(text) from public,anon,authenticated;
grant execute on function public.auth_recovery_claim(text) to service_role;
-- Service-only lookup: avoid generating a recovery credential for the wrong role.
create function public.auth_identity_lookup(account_email text) returns table(uid uuid,verified boolean) language sql stable set search_path=public as $$
 select u.id,u.email_confirmed_at is not null from auth.users u where lower(u.email)=lower(account_email) limit 1
$$;
revoke execute on function public.auth_identity_lookup(text) from public,anon,authenticated;
grant execute on function public.auth_identity_lookup(text) to service_role;
create table public.employee_invitations(user_id uuid primary key references auth.users(id) on delete cascade,owner_id uuid not null references auth.users(id),created_at timestamptz not null default now(),expires_at timestamptz not null,status text not null default 'pending' check(status in ('pending','activated','cancelled')),delivery_status text not null default 'queued' check(delivery_status in ('queued','accepted','failed','review')));
alter table public.employee_invitations enable row level security;
revoke all on public.employee_invitations from public,anon,authenticated;
grant select,insert,update on public.employee_invitations to service_role;
create function public.stage_employee_invite(who uuid,uid uuid,employee_name text) returns void language plpgsql set search_path=public as $$
begin
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or not exists(select 1 from auth.users where id=uid and email_confirmed_at is null and invited_at is not null) or employee_name is null or length(trim(employee_name)) not between 2 and 100 then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 if exists(select 1 from staff_access where enabled) or exists(select 1 from employee_invitations where status='pending' and expires_at>now()) then raise exception 'Operations slot occupied';end if;
 insert into staff_access(user_id,department,enabled,display_name) values(uid,'operations',false,trim(employee_name));
 insert into employee_invitations(user_id,owner_id,expires_at) values(uid,who,now()+interval '24 hours');
 insert into commerce_audit(actor,action,detail) values(who,'employee_invited',jsonb_build_object('staff_id',uid));
end $$;
create function public.activate_employee_invite(uid uuid) returns void language plpgsql set search_path=public as $$
declare i employee_invitations%rowtype;
begin
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 select * into i from employee_invitations where user_id=uid and status='pending' and expires_at>now() for update;
 if not found then raise exception 'Invitation unavailable';end if;
 update employee_invitations set status='activated' where user_id=uid;
 perform configure_department(uid,'operations',true,i.owner_id);
 insert into auth_security_events(user_id,event,status) values(uid,'employee_activation','success');
end $$;
revoke execute on function public.stage_employee_invite(uuid,uuid,text),public.activate_employee_invite(uuid) from public,anon,authenticated;
grant execute on function public.stage_employee_invite(uuid,uuid,text),public.activate_employee_invite(uuid) to service_role;
-- Keep the existing single-operations-account policy. Pending invitations cannot be enabled through the legacy assignment screen.
create or replace function public.configure_department(uid uuid,dept text,active boolean,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if dept is distinct from 'operations' or active is null then raise exception 'Invalid operations assignment';end if;
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 if active and exists(select 1 from employee_invitations where user_id=uid and status='pending') then raise exception 'Invitation activation required';end if;
 if active and exists(select 1 from staff_access where enabled and user_id<>uid) then raise exception 'Disable existing operations account first';end if;
 insert into staff_access(user_id,department,enabled) values(uid,'operations',active) on conflict(user_id) do update set department=excluded.department,enabled=excluded.enabled,inventory_read=false,orders_read=false,finance_read=false,updated_at=now();
 insert into commerce_audit(actor,action,detail) values(who,'department_access_updated',jsonb_build_object('staff_id',uid,'department','operations','enabled',active));
end $$;
-- Only the same browser's guest cart and a matching verified account email can claim historical orders.
create table public.guest_cart_merges(guest_cart_id uuid primary key,customer_user_id uuid not null references auth.users(id),merged_at timestamptz not null default now());
alter table public.guest_cart_merges enable row level security;
revoke all on public.guest_cart_merges from public,anon,authenticated;
grant select,insert on public.guest_cart_merges to service_role;
create function public.merge_guest_cart(uid uuid,gid uuid) returns jsonb language plpgsql set search_path=public as $$
declare cid uuid; account_email text; guest_items jsonb; current_items jsonb; combined jsonb; claimed integer;
begin
 select lower(email) into account_email from auth.users where id=uid and email_confirmed_at is not null;
 if account_email is null or gid is null or exists(select 1 from admins where user_id=uid) or exists(select 1 from staff_access where user_id=uid) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtextextended(gid::text,50050));
 if exists(select 1 from customer_carts where cart_id=gid) then raise exception 'Not a guest cart';end if;
 if exists(select 1 from guest_cart_merges where guest_cart_id=gid) then return jsonb_build_object('status','already_merged');end if;
 cid:=account_cart(uid);
 perform 1 from carts where id in (gid,cid) order by id for update;
 select items into guest_items from carts where id=gid;
 select items into current_items from carts where id=cid;
 select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'quantity',x.quantity) order by x.id),'[]'::jsonb) into combined from (select id,max(quantity) quantity from jsonb_to_recordset(coalesce(guest_items,'[]'::jsonb)||coalesce(current_items,'[]'::jsonb)) as i(id uuid,quantity integer) group by id) x;
 if jsonb_array_length(combined)>100 or exists(select 1 from jsonb_to_recordset(combined) as x(id uuid,quantity integer) left join products p on p.id=x.id and p.active where p.id is null or x.quantity not between 1 and 100 or p.stock<x.quantity) then return jsonb_build_object('status','stock_conflict');end if;
 update carts set items=combined,updated_at=now() where id=cid;
 update orders set customer_user_id=uid where customer_user_id is null and checkout_cart_id=gid and lower(email)=account_email;
 get diagnostics claimed=row_count;
 insert into guest_cart_merges(guest_cart_id,customer_user_id) values(gid,uid);
 return jsonb_build_object('status','merged','claimed_orders',claimed);
end $$;
revoke execute on function public.merge_guest_cart(uuid,uuid) from public,anon,authenticated;
grant execute on function public.merge_guest_cart(uuid,uuid) to service_role;
notify pgrst,'reload schema';
commit;
