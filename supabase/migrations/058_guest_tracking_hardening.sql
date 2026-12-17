begin;
-- Tracking grants no account or document privileges. All lookup attempts share durable limits.
create table public.guest_tracking_limits (
 scope text primary key, window_start timestamptz not null, attempts integer not null check(attempts>0)
);
alter table public.guest_tracking_limits enable row level security;
revoke all on public.guest_tracking_limits from public,anon,authenticated;
grant select on public.guest_tracking_limits to service_role;
create index guest_tracking_limits_window_idx on public.guest_tracking_limits(window_start);
-- Reference and mobile keys are HMACs supplied by the trusted server, never raw identifiers.
create function public.lookup_guest_tracking(ref text, mobile_number text, ref_key text, mobile_key text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare k text; n integer; matched uuid; matches integer; ts timestamptz:=clock_timestamp();
begin
 if ref is null or mobile_number is null or ref_key is null or mobile_key is null or ref !~ '^([0-9a-f]{8}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|[0-9]{8,30})$' or mobile_number !~ '^[6-9][0-9]{9}$' or ref_key !~ '^[a-f0-9]{64}$' or mobile_key !~ '^[a-f0-9]{64}$' then return null; end if;
 -- Stable lock order. Every attempt consumes the global allowance, even if a narrower key is blocked.
 foreach k in array array['global','ref:'||ref_key,'mobile:'||mobile_key] loop
  insert into guest_tracking_limits as l(scope,window_start,attempts) values(k,ts,1)
  on conflict(scope) do update set attempts=case when l.window_start<=ts-interval '15 minutes' then 1 else least(l.attempts+1,1000000) end,window_start=case when l.window_start<=ts-interval '15 minutes' then ts else l.window_start end returning attempts into n;
  if n>(case when k='global' then 300 else 8 end) then return null; end if;
 end loop;
 -- Bounded cleanup of expired counters; never expose raw lookup identifiers.
 delete from guest_tracking_limits where scope in (select scope from guest_tracking_limits where scope<>'global' and window_start<ts-interval '1 day' order by window_start limit 100);
 select count(*),min(id::text)::uuid into matches,matched from (
  select distinct o.id from orders o left join shipments s on s.order_id=o.id
  where (o.id::text=ref or (length(ref)=8 and left(o.id::text,8)=ref) or (ref ~ '^[0-9]{8,30}$' and s.awb=ref))
  and regexp_replace(regexp_replace(coalesce(o.mobile,''),'[^0-9]','','g'),'^(91|0)(?=[6-9][0-9]{9}$)','')=mobile_number limit 2
 ) candidates;
 insert into order_lookup_attempts(reference,matched) values(left(ref_key,40),matches=1);
 return case when matches=1 then matched else null end;
end;$$;
revoke execute on function public.lookup_guest_tracking(text,text,text,text) from public,anon,authenticated;
grant execute on function public.lookup_guest_tracking(text,text,text,text) to service_role;
revoke execute on function public.find_order_by_reference(text,text) from service_role;
-- No buyer identity display without a separate consent system.
revoke execute on function public.marketplace_activity_identity() from service_role;
create function public.claim_guest_tracking_refresh(oid uuid) returns boolean language plpgsql security definer set search_path=public,pg_temp as $$
begin
 update shipments set tracking_checked_at=clock_timestamp() where order_id=oid and awb is not null and tracking_checked_at<clock_timestamp()-interval '2 minutes';
 return found;
end;$$;
revoke execute on function public.claim_guest_tracking_refresh(uuid) from public,anon,authenticated;
grant execute on function public.claim_guest_tracking_refresh(uuid) to service_role;
commit;
