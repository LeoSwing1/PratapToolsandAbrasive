begin;
-- Disposable staging only; rolls back all test writes. No orders, payments or provider calls.
do $$
declare a uuid;cid uuid;draft uuid;original uuid;test_code text:='STG_'+upper(substr(replace(gen_random_uuid()::text,'-',''),1,20));rejected boolean:=false;payload jsonb;
begin
 select user_id into a from admins limit 1;if a is null then raise exception 'Create authorized staging Owner';end if;
 if has_table_privilege('anon','public.campaign_revisions','SELECT') or has_table_privilege('authenticated','public.product_relationships','SELECT') or has_function_privilege('authenticated','public.owner_campaign_write(uuid,uuid,bigint,text,jsonb,uuid)','EXECUTE') or has_function_privilege('anon','public.owner_finance_period(uuid,date,date)','EXECUTE') then raise exception 'Private management surface exposed';end if;
 insert into coupons(code,discount_bps,minimum_paise,starts_at,ends_at,enabled) values(test_code,1000,0,now()-interval '1 hour',now()+interval '1 hour',true);
 payload:=jsonb_build_object('title','STAGING only','subtitle','','image_url','','mobile_image_url','','video_url','','category','','product_id',null,'starts_at',null,'ends_at',null,'enabled',true,'priority',1,'offer_coupon_code',test_code);
 cid:=owner_campaign_write(a,null,0,'save',payload,null);
 select id into original from campaign_revisions where campaign_id=cid and action='created';if original is null then raise exception 'Missing initial revision';end if;
 draft:=owner_campaign_write(a,cid,1,'draft',jsonb_build_object('title','STAGING private draft'),null);
 if (select title from storefront_campaigns where id=cid)<>'STAGING only' or (select revision from storefront_campaigns where id=cid)<>1 then raise exception 'Draft changed live campaign';end if;
 if not exists(select 1 from jsonb_array_elements(active_campaign_offers()) x where x->>'campaign_id'=cid::text) then raise exception 'Active coupon not advertised';end if;
 perform owner_campaign_write(a,cid,1,'publish','{}'::jsonb,draft);
 if (select title from storefront_campaigns where id=cid)<>'STAGING private draft' or (select revision from storefront_campaigns where id=cid)<>2 then raise exception 'Draft publication failed';end if;
 begin perform owner_campaign_write(a,cid,2,'publish','{}'::jsonb,draft);exception when others then rejected:=true;end;if not rejected then raise exception 'Stale draft replay accepted';end if;
 perform owner_campaign_write(a,cid,2,'restore','{}'::jsonb,original);
 if (select title from storefront_campaigns where id=cid)<>'STAGING only' or (select revision from storefront_campaigns where id=cid)<>3 then raise exception 'Restore failed';end if;
 update coupons c set enabled=false where c.code=test_code;
 if exists(select 1 from jsonb_array_elements(active_campaign_offers()) x where x->>'campaign_id'=cid::text) then raise exception 'Disabled coupon advertised';end if;
 rejected:=false;begin perform owner_finance_period(gen_random_uuid(),current_date,current_date);exception when others then rejected:=true;end;if not rejected then raise exception 'Non-owner period access accepted';end if;
end $$;
rollback;
