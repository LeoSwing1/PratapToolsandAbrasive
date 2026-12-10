-- Disposable staging only. No network requests or actual printing.
begin;
update print_policy set mode='legacy' where id;
do $$
declare a uuid; sid text:='stage-'||substr(gen_random_uuid()::text,1,12); n int; rejected boolean:=false;begin
 select user_id into a from admins limit 1;if a is null then raise exception 'Create staging Owner';end if;
 if has_table_privilege('anon','public.print_devices','SELECT') or has_table_privilege('authenticated','public.inventory_hourly_reports','SELECT') then raise exception 'Private tables exposed';end if;
 if has_function_privilege('authenticated','public.claim_registered_print_job(text,text)','EXECUTE') then raise exception 'Direct station claim exposed';end if;
 insert into print_devices(station,token_hash,enabled,invoice_printer) values(sid,repeat('a',64),true,'STAGING A4');
 begin perform claim_registered_print_job(sid,repeat('b',64));exception when others then rejected:=true;end;if not rejected then raise exception 'Wrong credential accepted';end if;
 update print_devices set enabled=false where station=sid;
 rejected:=false;begin perform claim_registered_print_job(sid,repeat('a',64));exception when others then rejected:=true;end;if not rejected then raise exception 'Disabled device claimed';end if;
 if (select strategy from courier_preference where id) is null then raise exception 'Missing policy';end if;
 -- No positive claim or reprint here: existing staging queues could have real provider references.
 if (select count(*) from inventory_hourly_reports where hour_start=date_trunc('hour',now(),'Asia/Kolkata'))>1 then raise exception 'Duplicate hourly slot';end if;
 raise notice 'Advanced operation authorization/schema checks passed; rolling back.';
end $$;
rollback;
