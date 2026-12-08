begin;
alter table public.staff_access add column display_name text check(length(trim(display_name)) between 2 and 100);
-- Employee directory only exposes identities that have an existing staff assignment.
create function public.owner_staff_directory(who uuid) returns table(user_id uuid,email text,display_name text,department text,enabled boolean) language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins a where a.user_id=who) then raise exception 'Forbidden';end if;
 return query select s.user_id,u.email::text,s.display_name,s.department,s.enabled from staff_access s join auth.users u on u.id=s.user_id order by s.updated_at desc limit 200;
end $$;
create function public.owner_assign_employee(who uuid,uid uuid,dept text,employee_name text) returns void language plpgsql set search_path=public as $$ begin
 if employee_name is null or length(trim(employee_name)) not between 2 and 100 then raise exception 'Invalid name';end if;
 perform configure_department(uid,dept,true,who);
 update staff_access set display_name=trim(employee_name) where user_id=uid;
end $$;
-- Synthetic training records are never orders, products, shipments, jobs, or payment records.
create table public.training_runs(id uuid primary key,created_by uuid not null references auth.users(id),state jsonb not null check(jsonb_typeof(state)='object'),revision integer not null default 0 check(revision>=0),closed boolean not null default false,created_at timestamptz not null default now(),updated_at timestamptz not null default now());
create table public.training_events(run_id uuid not null references training_runs(id),revision integer not null,actor_id uuid not null references auth.users(id),actor_role text not null check(actor_role in ('owner','worker','customer','packer','dispatch','stock')),action text not null,created_at timestamptz not null default now(),primary key(run_id,revision));
alter table public.training_runs enable row level security;
alter table public.training_events enable row level security;
revoke all on public.training_runs,public.training_events from public,anon,authenticated;
grant select,insert,update on public.training_runs to service_role;
grant select,insert on public.training_events to service_role;
create index training_active_idx on public.training_runs(closed,created_at desc);
create function public.training_authorize(who uuid,role_name text) returns void language plpgsql set search_path=public as $$ begin
 if role_name in ('owner','worker','customer') then
  if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 elsif role_name in ('packer','dispatch','stock') then perform require_department(who,role_name);
 else raise exception 'Forbidden';end if;
end $$;
create function public.training_read(who uuid,role_name text,rid uuid default null) returns setof public.training_runs language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,role_name);
 return query select * from training_runs t where not t.closed and (rid is null or t.id=rid) order by t.created_at desc limit 20;
end $$;
create function public.training_create(who uuid,rid uuid,initial_state jsonb) returns void language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,'owner');
 -- Serialize scenario creation; bound active training records.
 perform pg_advisory_xact_lock(hashtext('pt-training-create'));
 if (select count(*) from training_runs where not closed)>=20 then raise exception 'Close a training run first';end if;
 insert into training_runs(id,created_by,state) values(rid,who,initial_state);
 insert into training_events(run_id,revision,actor_id,actor_role,action) values(rid,0,who,'owner','create');
end $$;
create function public.training_commit(who uuid,role_name text,rid uuid,expected integer,next_state jsonb,action_name text) returns boolean language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,role_name);
 if not ((role_name='customer' and action_name='order') or (role_name='worker' and action_name in ('payment','automate','pickup','deliver')) or (role_name='packer' and action_name in ('measure','pack')) or (role_name='dispatch' and action_name in ('print','handover')) or (role_name='stock' and action_name='stock-request') or (role_name='owner' and action_name='stock-approve')) then raise exception 'Forbidden action';end if;
 update training_runs set state=next_state,revision=revision+1,updated_at=now() where id=rid and revision=expected and not closed;
 if not found then return false;end if;
 insert into training_events(run_id,revision,actor_id,actor_role,action) values(rid,expected+1,who,role_name,action_name);
 return true;
end $$;
create function public.training_close(who uuid,rid uuid) returns void language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,'owner');update training_runs set closed=true,updated_at=now() where id=rid and not closed;
end $$;
create function public.training_history(who uuid,rid uuid) returns table(revision integer,actor_id uuid,actor_role text,action text,created_at timestamptz) language plpgsql set search_path=public as $$ begin
 perform training_authorize(who,'owner');
 return query select e.revision,e.actor_id,e.actor_role,e.action,e.created_at from training_events e where e.run_id=rid order by e.revision limit 100;
end $$;
revoke execute on function public.owner_staff_directory(uuid),public.owner_assign_employee(uuid,uuid,text,text),public.training_authorize(uuid,text),public.training_read(uuid,text,uuid),public.training_create(uuid,uuid,jsonb),public.training_commit(uuid,text,uuid,integer,jsonb,text),public.training_close(uuid,uuid),public.training_history(uuid,uuid) from public,anon,authenticated;
grant execute on function public.owner_staff_directory(uuid),public.owner_assign_employee(uuid,uuid,text,text),public.training_authorize(uuid,text),public.training_read(uuid,text,uuid),public.training_create(uuid,uuid,jsonb),public.training_commit(uuid,text,uuid,integer,jsonb,text),public.training_close(uuid,uuid),public.training_history(uuid,uuid) to service_role;
notify pgrst,'reload schema';
commit;
