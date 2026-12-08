begin;
create table automation_settings(id boolean primary key default true check(id), enabled boolean not null default false, auto_invoice boolean not null default false, auto_shipment boolean not null default false, auto_label boolean not null default false, auto_tracking boolean not null default false, updated_at timestamptz not null default now());
insert into automation_settings default values;
create table fulfillment_approvals(order_id uuid primary key references orders(id), destination_code text check(destination_code ~ '^[0-9]{2}$'), courier_id integer check(courier_id>0), approved_by uuid not null, approved_at timestamptz default now(), last_considered_at timestamptz not null default '1970-01-01');
create table automation_runs(id uuid primary key default gen_random_uuid(), started_at timestamptz not null default now(), finished_at timestamptz, status text not null default 'running', summary jsonb not null default '{}'::jsonb);
create unique index automation_one_running on automation_runs ((status)) where status='running';
create table automation_audit(id bigint generated always as identity primary key, actor uuid not null, action text not null, created_at timestamptz default now());
create index jobs_automation_queue on jobs(kind,status,next_attempt_at,created_at);
create function automation_start() returns uuid language plpgsql set search_path=public as $$ declare rid uuid; begin
 update automation_runs set status='interrupted',finished_at=now() where status='running' and started_at<now()-interval '5 minutes';
 insert into automation_runs default values on conflict do nothing returning id into rid; return rid;
end $$;
-- Never replay uncertain external operations automatically.
create function automation_recover() returns void language sql set search_path=public as $$ update jobs set status='review',error='Interrupted processing; verify external provider before retry',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes'; $$;
do $$ declare t text; begin foreach t in array array['automation_settings','fulfillment_approvals','automation_runs','automation_audit'] loop execute format('alter table %I enable row level security',t); execute format('revoke all on %I from anon,authenticated',t); end loop; end $$;
revoke execute on function automation_start(),automation_recover() from public,anon,authenticated;
grant execute on function automation_start(),automation_recover() to service_role;
commit;
