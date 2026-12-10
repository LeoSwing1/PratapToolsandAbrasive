-- Disposable staging only, all workers stopped. Synthetic rows are rolled back; no document download or external call.
begin;
do $$
declare a uuid; primary_id text:='stage-print-primary-'||substr(gen_random_uuid()::text,1,8); fallback_id text:='stage-print-backup-'||substr(gen_random_uuid()::text,1,8); p uuid; f uuid; oid uuid; j print_jobs%rowtype; rejected boolean:=false; sha text:=repeat('c',64);begin
 select user_id into a from admins limit 1;if a is null then raise exception 'Dedicated staging owner required';end if;
 if exists(select 1 from print_jobs where status='claimed' or (status='ready' and auto_eligible)) then raise exception 'Use empty dedicated staging print queue';end if;
 if has_table_privilege('authenticated','printer_profiles','SELECT') or has_function_privilege('authenticated','claim_profiled_print_job(text,text)','EXECUTE') then raise exception 'Print configuration exposed';end if;
 update print_devices set enabled=false where enabled;
 update print_policy set mode='label-only' where id;
 insert into print_devices(station,token_hash,enabled,last_seen,installed_printers,agent_version) values(primary_id,repeat('a',64),true,now(),'["STAGING LABEL A"]',2),(fallback_id,repeat('b',64),true,now(),'["STAGING LABEL B"]',2);
 p:=create_printer_profile(a,primary_id,'label','STAGING LABEL A','Generic','Stage','Test','USB',101.6,152.4,203,1);
 f:=create_printer_profile(a,fallback_id,'label','STAGING LABEL B','Generic','Stage','Test','USB',101.6,152.4,203,2);
 perform commission_printer_profile(a,p,true);perform commission_printer_profile(a,f,true);
 update print_devices set last_seen=now()-interval '10 minutes' where station=primary_id;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status) values(gen_random_uuid(),'Synthetic staging','test@example.invalid','9999999999','Synthetic staging','999998','Test','Test',10000,'cod','unpaid','confirmed') returning id into oid;
 insert into shipments(order_id,awb,label_url) values(oid,'STAGING-ONLY-'||oid::text,'https://example.invalid/label.pdf');
 insert into invoices(order_id,number,snapshot) values(oid,'STAGING-ONLY-'||oid::text,'{}');
 insert into print_jobs(order_id,kind) values(oid,'invoice'),(oid,'label') on conflict do nothing;
 if exists(select 1 from claim_print_job('legacy-staging')) then raise exception 'Legacy claim bypassed managed routing';end if;
 begin perform claim_profiled_print_job(fallback_id,repeat('a',64));exception when others then rejected:=true;end;if not rejected then raise exception 'Wrong device credential accepted';end if;
 select * into j from claim_profiled_print_job(fallback_id,repeat('b',64));
 if j.kind is distinct from 'label' or j.order_id is distinct from oid or j.route_snapshot->>'profile_id' is distinct from f::text then raise exception 'Incorrect fallback or invoice policy';end if;
 if exists(select 1 from claim_profiled_print_job(fallback_id,repeat('b',64))) then raise exception 'Duplicate claim';end if;
 if not ack_profiled_print_job(j.id,j.claim_token,fallback_id,repeat('b',64),'submitted','',sha) or not ack_profiled_print_job(j.id,j.claim_token,fallback_id,repeat('b',64),'submitted','',sha) then raise exception 'Acknowledgement replay failed';end if;
 if ack_profiled_print_job(j.id,j.claim_token,fallback_id,repeat('b',64),'submitted','',repeat('d',64)) then raise exception 'Changed checksum accepted on replay';end if;
 perform confirm_physical_print(a,j.claim_token);
 if not exists(select 1 from print_submission_attempts where claim_token=j.claim_token and document_sha256=sha and physical_confirmed_at is not null) then raise exception 'Missing print evidence';end if;
 if exists(select 1 from claim_profiled_print_job(fallback_id,repeat('b',64))) then raise exception 'Digital invoice was claimed';end if;
 update print_devices set token_hash=repeat('e',64) where station=fallback_id;
 if exists(select 1 from printer_profiles where id=f and enabled) then raise exception 'Replacement credential failed to invalidate calibration';end if;
end $$;
rollback;
