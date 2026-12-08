-- Disposable staging only; all changes roll back. Requires verified owner and employee identities.
begin;
do $$ declare a uuid; p uuid; rid uuid:=gen_random_uuid(); refused boolean; ok boolean; begin
 select user_id into a from admins limit 1;
 select u.id into p from auth.users u where u.email_confirmed_at is not null and not exists(select 1 from admins where user_id=u.id) limit 1;
 if a is null or p is null then raise exception 'Staging owner and employee required';end if;
 update staff_access set enabled=false where enabled;
 perform owner_assign_employee(a,p,'operations','Synthetic employee');
 perform training_create(a,rid,'{"method":"cod"}'::jsonb);
 if not exists(select 1 from training_read(p,'packer',rid)) then raise exception 'Training read failed';end if;
 if not exists(select 1 from training_read(p,'operations',rid)) or not exists(select 1 from training_read(p,'dispatch',rid)) then raise exception 'Combined training read failed';end if;
 refused:=false;begin perform training_read(p,'owner',rid);exception when others then refused:=true;end;if not refused then raise exception 'Owner access leak';end if;
 refused:=false;begin perform training_commit(p,'packer',rid,0,'{}','handover');exception when others then refused:=true;end;if not refused then raise exception 'Unauthorized transition';end if;
 ok:=training_commit(a,'customer',rid,0,'{"ordered":true}','order');if not ok then raise exception 'Commit failed';end if;
 ok:=training_commit(a,'customer',rid,0,'{}','order');if ok then raise exception 'Stale write accepted';end if;
 if (select count(*) from training_events where run_id=rid)<>2 then raise exception 'Audit mismatch';end if;
 perform configure_department(p,'operations',false,a);
 refused:=false;begin perform training_read(p,'packer',rid);exception when others then refused:=true;end;if not refused then raise exception 'Disabled staff access';end if;
 perform training_close(a,rid);
 if exists(select 1 from training_read(a,'owner',rid)) then raise exception 'Closed run visible';end if;
 if has_function_privilege('authenticated','public.training_commit(uuid,text,uuid,integer,jsonb,text)','EXECUTE') then raise exception 'Direct RPC privilege';end if;
end $$;
rollback;
