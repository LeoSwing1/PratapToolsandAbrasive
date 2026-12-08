begin;
-- Staff are deliberately not enrolled in the unrestricted admins table.
create table public.staff_access(user_id uuid primary key references auth.users(id) on delete cascade,inventory_read boolean not null default false,orders_read boolean not null default false,finance_read boolean not null default false,enabled boolean not null default true,updated_at timestamptz not null default now());
alter table public.staff_access enable row level security;
revoke all on public.staff_access from public,anon,authenticated;
grant select,insert,update on public.staff_access to service_role;
create function public.configure_staff(uid uuid,inv boolean,ord boolean,fin boolean,active boolean,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or uid=who or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Staff eligibility or authorization failed'; end if;
 insert into staff_access(user_id,inventory_read,orders_read,finance_read,enabled) values(uid,inv,ord,fin,active) on conflict(user_id) do update set inventory_read=excluded.inventory_read,orders_read=excluded.orders_read,finance_read=excluded.finance_read,enabled=excluded.enabled,updated_at=now();
 insert into commerce_audit(actor,action,detail) values(who,'staff_access_updated',jsonb_build_object('staff_id',uid,'inventory',inv,'orders',ord,'finance',fin,'enabled',active));
end $$;
revoke execute on function public.configure_staff(uuid,boolean,boolean,boolean,boolean,uuid) from public,anon,authenticated;
grant execute on function public.configure_staff(uuid,boolean,boolean,boolean,boolean,uuid) to service_role;
commit;
