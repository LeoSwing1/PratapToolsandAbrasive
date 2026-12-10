begin;
do $$ declare who uuid; gst text; candidate text; suffix text; result text; b billing_settings%rowtype; begin
 select user_id into who from admins limit 1;if who is null then raise exception 'Staging administrator required';end if;
 candidate:='09ABCDE1234F1Z';for suffix in select substr('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ',n,1) from generate_series(1,36) n loop if gstin_valid(candidate||suffix) then gst:=candidate||suffix;exit;end if;end loop;
 if gst is null then raise exception 'Test GSTIN generation failed';end if;
 if has_table_privilege('authenticated','public.merchant_profile','SELECT') or has_function_privilege('authenticated','public.save_merchant_profile(uuid,text,text,text,text,text,text,boolean,boolean,boolean)','EXECUTE') then raise exception 'Private merchant data exposed';end if;
 result:=save_merchant_profile(who,'Synthetic Legal','Synthetic Trade','Synthetic registered address',gst,'09','Different PAN Name',true,true,false);
 if result<>'profile_saved' or not exists(select 1 from merchant_profile where legal_name='Synthetic Legal' and pan_recorded_name='Different PAN Name') then raise exception 'Profile test failed';end if;
 perform record_merchant_provider_review(who,'cashfree','pending',null);
 begin perform record_merchant_provider_review(who,'cashfree','provider_approval_reported',null);raise exception 'Approval accepted without evidence';exception when check_violation then null;end;
 select * into b from billing_settings where id;
 if b.approved or b.fee_policy_approved then
   begin perform save_merchant_profile(who,'Synthetic Legal','Synthetic Trade','Synthetic registered address',gst,'09',null,true,true,true);raise exception 'Approved profile overwritten';exception when raise_exception then if sqlerrm<>'Approved billing differs; use existing owner billing amendment procedure' then raise;end if;end;
 end if;
end $$;
rollback;
