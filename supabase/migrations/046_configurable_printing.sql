-- Managed routing is opt-in; existing deployments retain legacy routing until commissioned.
create table public.print_policy(id boolean primary key check(id), mode text not null check(mode in ('legacy','label-only','standard','advanced')), updated_at timestamptz not null default now());
insert into print_policy(id,mode) values(true,'legacy');
create table public.printer_profiles(
 id uuid primary key default gen_random_uuid(), station text not null references print_devices(station), kind text not null check(kind in ('invoice','label')),
 printer_name text not null check(length(printer_name) between 1 and 200), manufacturer text not null check(length(manufacturer)<=100), model text not null check(length(model)<=100), driver text not null check(length(driver)<=150),
 connection text not null check(connection in ('USB','Ethernet','Wi-Fi','Windows shared','Bluetooth','IPP via OS','Other')),
 width_mm numeric(7,2) not null check(width_mm between 30 and 500), height_mm numeric(7,2) not null check(height_mm between 30 and 600), dpi integer not null check(dpi between 72 and 1200),
 priority integer not null check(priority between 1 and 999), enabled boolean not null default false, commissioned_at timestamptz, commissioned_by uuid, created_at timestamptz not null default now(),
 check(kind<>'invoice' or (width_mm=210 and height_mm=297)), check(kind<>'label' or (width_mm between 50 and 210 and height_mm between 50 and 297))
);
create table public.print_submission_attempts(
 claim_token uuid primary key, job_id bigint not null references print_jobs(id), station text not null, profile_id uuid not null references printer_profiles(id), route jsonb not null,
 claimed_at timestamptz not null default now(), outcome text check(outcome in ('submitted','review')), acknowledged_at timestamptz,
 document_sha256 text check(document_sha256 ~ '^[0-9a-f]{64}$'), physical_confirmed_at timestamptz, physical_confirmed_by uuid
);
alter table print_jobs add column route_snapshot jsonb;
alter table print_devices add column agent_version integer not null default 1;
create index printer_profiles_routes on printer_profiles(kind,priority,id) where enabled and commissioned_at is not null;
create index print_attempts_job on print_submission_attempts(job_id,claimed_at desc);
do $$ declare t text;begin foreach t in array array['print_policy','printer_profiles','print_submission_attempts'] loop execute format('alter table %I enable row level security',t);execute format('revoke all on %I from public,anon,authenticated',t);execute format('grant select,insert,update on %I to service_role',t);end loop;end $$;
create function public.set_print_policy(who uuid,new_mode text) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 perform 1 from print_policy where id for update;
 if exists(select 1 from print_jobs where status='claimed') then raise exception 'Resolve active claims first';end if;
 if new_mode='legacy' then raise exception 'Use managed modes; legacy is migration compatibility only';end if;
 update print_policy set mode=new_mode,updated_at=now() where id;
 insert into automation_audit(actor,action) values(who,'Print policy: '||new_mode);
end $$;
create function public.commission_printer_profile(who uuid,pid uuid,physical_ok boolean) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) or physical_ok is distinct from true then raise exception 'Owner physical inspection required';end if;
 perform 1 from print_policy where id for update;
 perform 1 from print_devices d join printer_profiles p on p.station=d.station where p.id=pid for update of d;
 update printer_profiles p set enabled=true,commissioned_at=now(),commissioned_by=who where p.id=pid and exists(select 1 from print_devices d where d.station=p.station and d.enabled and d.agent_version>=2 and d.last_seen>now()-interval '90 seconds' and d.installed_printers ? p.printer_name);
 if not found then raise exception 'Printer not discovered by updated agent';end if;
 insert into automation_audit(actor,action) values(who,'Commissioned printer profile '||pid);
end $$;
create function public.disable_printer_profile(who uuid,pid uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 perform 1 from print_policy where id for update;
 if exists(select 1 from print_jobs where status='claimed' and route_snapshot->>'profile_id'=pid::text) then raise exception 'Resolve active claims first';end if;
 update printer_profiles set enabled=false,commissioned_at=null,commissioned_by=null where id=pid;
 if not found then raise exception 'Profile not found';end if;
 insert into automation_audit(actor,action) values(who,'Disabled printer profile '||pid);
end $$;
-- Old callers must not bypass managed mode. Keep function permissions service-only.
alter function public.claim_print_job(text) rename to claim_print_job_legacy;
alter function public.claim_registered_print_job(text,text) rename to claim_registered_print_job_legacy;
create function public.claim_print_job(station_name text) returns setof print_jobs language plpgsql set search_path=public as $$ declare m text;begin
 select mode into m from print_policy where id for share;
 if m<>'legacy' then return;end if;
 return query select * from claim_print_job_legacy(station_name);
end $$;
create function public.claim_registered_print_job(station_name text,credential_hash text) returns setof print_jobs language plpgsql set search_path=public as $$ declare m text;begin
 select mode into m from print_policy where id for share;
 if m<>'legacy' then return;end if;
 return query select * from claim_registered_print_job_legacy(station_name,credential_hash);
end $$;
create function public.claim_profiled_print_job(station_name text,credential_hash text) returns setof print_jobs language plpgsql set search_path=public as $$
declare m text;device print_devices%rowtype; chosen print_jobs%rowtype; r printer_profiles%rowtype; route jsonb;begin
 -- Serialize route selection and policy changes; no route changes after claim.
 select mode into m from print_policy where id for update;
 if m='legacy' then return query select * from claim_registered_print_job_legacy(station_name,credential_hash);return;end if;
 select * into device from print_devices where station=station_name and enabled and token_hash=credential_hash and agent_version>=2 and last_seen>now()-interval '90 seconds' for update;
 if not found then raise exception 'Unauthorized or stale station';end if;
 update print_jobs set status='review',error='Station acknowledgement missing; inspect printer before requeue' where status='claimed' and claimed_at<now()-interval '15 minutes';
 update print_submission_attempts a set outcome='review',acknowledged_at=now() where a.outcome is null and exists(select 1 from print_jobs q where q.id=a.job_id and q.claim_token=a.claim_token and q.status='review');
 if exists(select 1 from print_jobs where status='claimed' and station=station_name) then return;end if;
 select q.* into chosen from print_jobs q where q.status='ready' and q.auto_eligible
 and (q.kind='label' and exists(select 1 from shipments s where s.order_id=q.order_id and s.awb is not null and s.label_url like 'https://%') or q.kind='invoice' and m in ('standard','advanced') and exists(select 1 from invoices i where i.order_id=q.order_id))
 and station_name=(select p.station from printer_profiles p join print_devices d on d.station=p.station where p.kind=q.kind and p.enabled and p.commissioned_at is not null and d.enabled and d.agent_version>=2 and d.last_seen>now()-interval '90 seconds' and d.installed_printers ? p.printer_name order by p.priority,p.id limit 1)
 order by q.created_at,q.id for update skip locked limit 1;
 if not found then return;end if;
 select p.* into r from printer_profiles p where p.station=station_name and p.kind=chosen.kind and p.enabled and p.commissioned_at is not null and device.installed_printers ? p.printer_name order by p.priority,p.id limit 1;
 if not found then return;end if;
 route:=jsonb_build_object('profile_id',r.id,'printer_name',r.printer_name,'width_mm',r.width_mm,'height_mm',r.height_mm,'dpi',r.dpi,'kind',r.kind);
 update print_jobs set status='claimed',station=station_name,claim_token=gen_random_uuid(),claimed_at=now(),error=null,route_snapshot=route where id=chosen.id returning * into chosen;
 insert into print_submission_attempts(claim_token,job_id,station,profile_id,route) values(chosen.claim_token,chosen.id,station_name,r.id,route);
 return next chosen;
end $$;
create function public.ack_profiled_print_job(jid bigint,tok uuid,station_name text,credential_hash text,outcome text,reason text,sha text) returns boolean language plpgsql set search_path=public as $$ declare ok boolean; a print_submission_attempts%rowtype;begin
 perform 1 from print_devices where station=station_name and enabled and token_hash=credential_hash for update;
 if not found then raise exception 'Unauthorized';end if;
 select * into a from print_submission_attempts where claim_token=tok and job_id=jid and station=station_name for update;
 if not found then return ack_print_job(jid,tok,station_name,outcome,reason);end if;
 if outcome not in ('submitted','review') or (outcome='submitted' and (sha is null or sha !~ '^[0-9a-f]{64}$')) then raise exception 'Invalid acknowledgement';end if;
 if a.outcome is not null then return a.outcome=outcome and a.document_sha256 is not distinct from sha;end if;
 ok:=ack_print_job(jid,tok,station_name,outcome,reason);
 if ok then update print_submission_attempts set outcome=ack_profiled_print_job.outcome,acknowledged_at=now(),document_sha256=sha where claim_token=tok;end if;
 return ok;
end $$;
create function public.confirm_physical_print(who uuid,tok uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update print_submission_attempts set physical_confirmed_at=now(),physical_confirmed_by=who where claim_token=tok and outcome='submitted' and physical_confirmed_at is null;
 if not found then raise exception 'No eligible submission';end if;
 insert into automation_audit(actor,action) values(who,'Physically inspected print submission '||tok);
end $$;
revoke execute on function set_print_policy(uuid,text),commission_printer_profile(uuid,uuid,boolean),disable_printer_profile(uuid,uuid),claim_print_job(text),claim_registered_print_job(text,text),claim_profiled_print_job(text,text),ack_profiled_print_job(bigint,uuid,text,text,text,text,text),confirm_physical_print(uuid,uuid) from public,anon,authenticated;
grant execute on function set_print_policy(uuid,text),commission_printer_profile(uuid,uuid,boolean),disable_printer_profile(uuid,uuid),claim_print_job(text),claim_registered_print_job(text,text),claim_profiled_print_job(text,text),ack_profiled_print_job(bigint,uuid,text,text,text,text,text),confirm_physical_print(uuid,uuid) to service_role;
create function public.create_printer_profile(who uuid,st text,doc_kind text,os_name text,maker text,model_name text,driver_name text,link_type text,w numeric,h numeric,resolution integer,rank integer) returns uuid language plpgsql set search_path=public as $$ declare pid uuid;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 insert into printer_profiles(station,kind,printer_name,manufacturer,model,driver,connection,width_mm,height_mm,dpi,priority) values(st,doc_kind,os_name,maker,model_name,driver_name,link_type,w,h,resolution,rank) returning id into pid;
 insert into automation_audit(actor,action) values(who,'Draft printer profile '||pid);return pid;
end $$;
revoke execute on function create_printer_profile(uuid,text,text,text,text,text,text,text,numeric,numeric,integer,integer) from public,anon,authenticated;
grant execute on function create_printer_profile(uuid,text,text,text,text,text,text,text,numeric,numeric,integer,integer) to service_role;
-- Hourly consolidated health alerts: report evidence, not invented device telemetry.
alter table print_policy add column alerts_enabled boolean not null default false, add column offline_minutes integer not null default 5 check(offline_minutes between 2 and 120), add column queue_threshold integer not null default 10 check(queue_threshold between 1 and 1000);
create table public.print_health_reports(hour_start timestamptz primary key, recipient text not null, sender text not null,snapshot jsonb not null,status text not null check(status in ('running','retry','accepted','review')),attempts integer not null default 1,next_attempt_at timestamptz not null default now(),provider_id text,error text,updated_at timestamptz not null default now());
alter table print_health_reports enable row level security;
revoke all on print_health_reports from public,anon,authenticated;
grant select,insert,update on print_health_reports to service_role;
create function public.configure_print_alerts(who uuid,enable_alerts boolean,offline_after integer,queue_limit integer) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update print_policy set alerts_enabled=enable_alerts,offline_minutes=offline_after,queue_threshold=queue_limit,updated_at=now() where id;
 insert into automation_audit(actor,action) values(who,'Updated print health notification preferences');
end $$;
create function public.claim_print_health_report(to_email text,from_email text) returns setof print_health_reports language plpgsql set search_path=public as $$
declare cfg print_policy%rowtype;hour_key timestamptz:=date_trunc('hour',now(),'Asia/Kolkata'); stale bigint; waiting bigint; reviews bigint; document_reviews bigint; issue_count bigint; previous_count bigint; no_route bigint; snapshot jsonb;begin
 perform pg_advisory_xact_lock(hashtext('pt-print-health-hourly'));
 select * into cfg from print_policy where id;
 if not cfg.alerts_enabled or cfg.mode='legacy' then return;end if;
 update print_health_reports set status='review',error='Interrupted notification; inspect provider',updated_at=now() where status='running' and updated_at<now()-interval '5 minutes';
 if exists(select 1 from print_health_reports where status='running') then return;end if;
 update print_health_reports set status='review',error='Retry window expired',updated_at=now() where status='retry' and hour_start<hour_key;
 return query update print_health_reports r set status='running',attempts=r.attempts+1,updated_at=now() where r.hour_start=hour_key and r.status='retry' and r.next_attempt_at<=now() and r.attempts<3 and r.recipient=to_email and r.sender=from_email returning r.*;
 if found then return;end if;
 if exists(select 1 from print_health_reports where hour_start=hour_key) then return;end if;
 select count(*) into stale from print_devices d where d.enabled and exists(select 1 from printer_profiles p where p.station=d.station and p.enabled) and (d.last_seen is null or d.last_seen<now()-make_interval(mins=>cfg.offline_minutes));
 select count(*) into waiting from print_jobs q where q.status='ready' and q.auto_eligible and (q.kind='label' or cfg.mode in ('standard','advanced'));
 select count(*) into reviews from print_jobs q where q.status='review' or (q.status='claimed' and q.claimed_at<now()-interval '15 minutes');
 select count(*) into document_reviews from jobs where kind in ('invoice','invoice_email','awb','label') and status in ('review','failed');
 select count(*) into no_route from (select distinct q.kind from print_jobs q where q.status='ready' and q.auto_eligible and (q.kind='label' or cfg.mode in ('standard','advanced'))) k where not exists(select 1 from printer_profiles p join print_devices d on d.station=p.station where p.kind=k.kind and p.enabled and p.commissioned_at is not null and d.enabled and d.agent_version>=2 and d.last_seen>now()-interval '90 seconds' and d.installed_printers ? p.printer_name);
 issue_count:=stale+reviews+document_reviews+no_route+case when waiting>=cfg.queue_threshold then 1 else 0 end;
 select coalesce((r.snapshot->>'issue_count')::bigint,0) into previous_count from print_health_reports r where r.status='accepted' and r.recipient=to_email and r.sender=from_email order by hour_start desc limit 1;
 if issue_count=0 and coalesce(previous_count,0)=0 then return;end if;
 snapshot:=jsonb_build_object('issue_count',issue_count,'stale_stations',stale,'waiting',waiting,'queue_threshold',cfg.queue_threshold,'print_reviews',reviews,'document_reviews',document_reviews,'unroutable_document_types',no_route);
 return query insert into print_health_reports(hour_start,recipient,sender,snapshot,status) values(hour_key,to_email,from_email,snapshot,'running') returning *;
end $$;
revoke execute on function configure_print_alerts(uuid,boolean,integer,integer),claim_print_health_report(text,text) from public,anon,authenticated;
grant execute on function configure_print_alerts(uuid,boolean,integer,integer),claim_print_health_report(text,text) to service_role;
alter table operations_lane drop constraint operations_lane_lane_check;
alter table operations_lane add constraint operations_lane_lane_check check(lane between 0 and 22);
create or replace function public.advance_operations_lane() returns int language sql set search_path=public as $$ update operations_lane set lane=(lane+1)%23 where id returning lane $$;

-- Changing credentials, disabling a station or replacing hardware requires recommissioning.
create function public.invalidate_printer_commissioning() returns trigger language plpgsql set search_path=public as $$ begin
 if new.token_hash is distinct from old.token_hash or new.enabled is distinct from old.enabled or new.manufacturer is distinct from old.manufacturer or new.model is distinct from old.model or new.connection is distinct from old.connection or new.invoice_printer is distinct from old.invoice_printer or new.label_printer is distinct from old.label_printer then
  if exists(select 1 from print_jobs where status='claimed' and station=old.station) then raise exception 'Resolve active print claims before changing station';end if;
  update printer_profiles set enabled=false,commissioned_at=null,commissioned_by=null where station=old.station;
  new.last_seen:=null;new.installed_printers:='[]'::jsonb;new.agent_version:=1;
 end if;return new;
end $$;
create trigger print_station_recommission before update of token_hash,enabled,manufacturer,model,connection,invoice_printer,label_printer on print_devices for each row execute function invalidate_printer_commissioning();
revoke execute on function invalidate_printer_commissioning() from public,anon,authenticated;
