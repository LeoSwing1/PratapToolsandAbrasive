begin;
-- Preserve Auth identities and audit history. Only one staff assignment can be enabled.
-- If multiple old staff accounts exist, do not guess which person should retain access.
alter table public.staff_access drop constraint staff_access_department_check;
alter table public.staff_access add constraint staff_access_department_check check(department in ('packer','dispatch','stock','operations'));
update public.staff_access s set enabled=false,updated_at=now()
where enabled and (exists(select 1 from admins a where a.user_id=s.user_id) or not exists(select 1 from auth.users u where u.id=s.user_id and u.email_confirmed_at is not null));
update public.staff_access set enabled=false,updated_at=now() where enabled and (select count(*) from public.staff_access where enabled)>1;
update public.staff_access set department='operations',inventory_read=false,orders_read=false,finance_read=false,updated_at=now() where enabled;
alter table public.staff_access add constraint staff_enabled_operations_only check(not enabled or (department is not null and department='operations' and not inventory_read and not orders_read and not finance_read));
create unique index staff_single_active_operations_idx on public.staff_access ((true)) where enabled;
create or replace function public.configure_department(uid uuid,dept text,active boolean,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if dept is distinct from 'operations' or active is null then raise exception 'Invalid operations assignment';end if;
 if not exists(select 1 from admins where user_id=who) or exists(select 1 from admins where user_id=uid) or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Forbidden';end if;
 perform pg_advisory_xact_lock(hashtext('pt-single-operations-account'));
 if active and exists(select 1 from staff_access where enabled and user_id<>uid) then raise exception 'Disable existing operations account first';end if;
 insert into staff_access(user_id,department,enabled) values(uid,'operations',active) on conflict(user_id) do update set department=excluded.department,enabled=excluded.enabled,inventory_read=false,orders_read=false,finance_read=false,updated_at=now();
 insert into commerce_audit(actor,action,detail) values(who,'department_access_updated',jsonb_build_object('staff_id',uid,'department','operations','enabled',active));
end $$;
create or replace function public.require_department(who uuid,dept text) returns void language plpgsql set search_path=public as $$ begin
 if dept is null or dept not in ('packer','dispatch','stock') or exists(select 1 from admins where user_id=who) or not exists(select 1 from auth.users where id=who and email_confirmed_at is not null) then raise exception 'Forbidden';end if;
 perform 1 from staff_access where user_id=who and enabled and department='operations' for share;
 if not found then raise exception 'Forbidden';end if;
end $$;
-- Legacy broad read-only grants are superseded. Never grant staff financial access.
revoke execute on function public.configure_staff(uuid,boolean,boolean,boolean,boolean,uuid) from public,anon,authenticated,service_role;
-- Combined workspace may read a synthetic scenario; actual commits still use the
-- specific task actor from the existing action allowlist and audit record.
create or replace function public.training_authorize(who uuid,role_name text) returns void language plpgsql set search_path=public as $$ begin
 if role_name in ('owner','worker','customer') then
  if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 elsif role_name='operations' then perform require_department(who,'packer');
 elsif role_name in ('packer','dispatch','stock') then perform require_department(who,role_name);
 else raise exception 'Forbidden';end if;
end $$;
notify pgrst,'reload schema';
commit;
