begin;
create table public.mixed_package_profiles(id uuid primary key default gen_random_uuid(),composition jsonb not null unique check(jsonb_typeof(composition)='object'),weight numeric not null check(weight>0 and weight<=100),length numeric not null check(length>0 and length<=300),breadth numeric not null check(breadth>0 and breadth<=300),height numeric not null check(height>0 and height<=300),allowed_couriers int[] not null check(cardinality(allowed_couriers) between 1 and 30),max_rate_paise int not null check(max_rate_paise between 1 and 10000000),approved_by uuid not null references auth.users(id),enabled boolean not null default false,revision uuid not null default gen_random_uuid());
alter table public.mixed_package_profiles enable row level security;
revoke all on public.mixed_package_profiles from public,anon,authenticated;
grant select,insert,update on public.mixed_package_profiles to service_role;
create function public.save_mixed_package(comp jsonb,w numeric,l numeric,b numeric,h numeric,allowed int[],cap int,active boolean,who uuid) returns uuid language plpgsql set search_path=public as $$
declare r record;pid uuid;ct int:=0;begin
 if not exists(select 1 from admins where user_id=who) or jsonb_typeof(comp)<>'object' then raise exception 'Invalid profile';end if;
 for r in select * from jsonb_each_text(comp) loop
 ct:=ct+1;if ct>30 or r.value !~ '^[1-9][0-9]{0,2}$' or r.value::int>100 or not exists(select 1 from products where id=r.key::uuid and active) then raise exception 'Invalid product composition';end if;
 end loop;
 if ct<2 or allowed is null or exists(select 1 from unnest(allowed) x where x is null or x<=0) then raise exception 'Invalid mixed package';end if;
 insert into mixed_package_profiles(composition,weight,length,breadth,height,allowed_couriers,max_rate_paise,enabled,approved_by) values(comp,w,l,b,h,allowed,cap,active,who)
 on conflict(composition) do update set weight=excluded.weight,length=excluded.length,breadth=excluded.breadth,height=excluded.height,allowed_couriers=excluded.allowed_couriers,max_rate_paise=excluded.max_rate_paise,enabled=excluded.enabled,approved_by=excluded.approved_by,revision=gen_random_uuid() returning id into pid;
 insert into commerce_audit(actor,action,detail) values(who,'mixed_package_approved',jsonb_build_object('id',pid,'enabled',active));return pid;
end $$;
create function public.pause_mixed_package(pid uuid,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update mixed_package_profiles set enabled=false,revision=gen_random_uuid() where id=pid;if not found then raise exception 'Profile missing';end if;
 insert into commerce_audit(actor,action,detail) values(who,'mixed_package_paused',jsonb_build_object('id',pid));end $$;
create function public.find_mixed_package(comp jsonb) returns setof mixed_package_profiles language sql stable set search_path=public as $$ select * from mixed_package_profiles where composition=comp and enabled $$;
create function public.auto_approve_mixed_fulfillment(oid uuid,rev uuid,courier int,rate int) returns boolean language plpgsql set search_path=public as $$
declare o orders%rowtype;r mixed_package_profiles%rowtype;comp jsonb;begin
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') or not exists(select 1 from automation_settings where id and enabled and auto_shipment) then return false;end if;
 if exists(select 1 from fulfillment_approvals where order_id=oid and courier_id is not null) or exists(select 1 from shipments where order_id=oid) or exists(select 1 from shipment_packages where order_id=oid) or not exists(select 1 from jobs where order_id=oid and kind='shipment' and status in ('ready','blocked','retry') and next_attempt_at<=now()) then return false;end if;
 select jsonb_object_agg(product_id::text,quantity) into comp from order_items where order_id=oid;
 select * into r from mixed_package_profiles where enabled and revision=rev and composition=comp for update;
 if not found or rate is null or rate<0 or rate>r.max_rate_paise or courier is null or not courier=any(r.allowed_couriers) then return false;end if;
 insert into shipment_packages(order_id,weight,length,breadth,height) values(oid,r.weight,r.length,r.breadth,r.height) on conflict do nothing;if not found then return false;end if;
 insert into fulfillment_approvals(order_id,courier_id,approved_by) values(oid,courier,r.approved_by) on conflict(order_id) do update set courier_id=excluded.courier_id,approved_by=excluded.approved_by,last_considered_at='1970-01-01' where fulfillment_approvals.courier_id is null;
 if not found then raise exception 'Concurrent approval';end if;
 insert into fulfillment_checks(order_id,status,detail,courier_id,rate_paise) values(oid,'approved','Provider quote meets measured mixed-package profile',courier,rate) on conflict(order_id) do update set checked_at=now(),status=excluded.status,detail=excluded.detail,courier_id=excluded.courier_id,rate_paise=excluded.rate_paise;
 return true;end $$;
revoke execute on function public.save_mixed_package(jsonb,numeric,numeric,numeric,numeric,int[],int,boolean,uuid),public.pause_mixed_package(uuid,uuid),public.find_mixed_package(jsonb),public.auto_approve_mixed_fulfillment(uuid,uuid,int,int) from public,anon,authenticated;
grant execute on function public.save_mixed_package(jsonb,numeric,numeric,numeric,numeric,int[],int,boolean,uuid),public.pause_mixed_package(uuid,uuid),public.find_mixed_package(jsonb),public.auto_approve_mixed_fulfillment(uuid,uuid,int,int) to service_role;
commit;
