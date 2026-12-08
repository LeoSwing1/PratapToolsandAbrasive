-- Dedicated staging database ONLY. Requires one existing verified staging admin and one separate staging Auth user.
-- Rollback-only test, no external provider calls, no real emails, no printing. Never run a worker concurrently.
begin;
do $$
declare a uuid; c uuid; p uuid; o uuid; co uuid; i uuid; r uuid; stock_before int; rejected boolean; j refund_jobs%rowtype; begin
 select user_id into a from admins limit 1;
 select id into c from auth.users where id<>a and not exists(select 1 from admins where user_id=id) limit 1;
 if a is null or c is null then raise exception 'Create a dedicated staging admin and customer first';end if;
 if exists(select 1 from refund_jobs where status in ('ready','retry','pending','running')) then raise exception 'Use empty staging refund queue';end if;
 insert into products(sku,name,price_paise,stock,active) values('STG-'||gen_random_uuid(),'STAGING synthetic item',100000,4,false) returning id into p;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status,customer_user_id,gateway_order_id,gateway_payment_id) values(gen_random_uuid(),'Synthetic customer','test@example.invalid','9999999999','Synthetic test address','999998','Test','Test',200000,'prepaid','paid','confirmed',c,'test_order_'||gen_random_uuid(),'test_payment_'||gen_random_uuid()) returning id into o;
 insert into order_items(order_id,product_id,name,sku,quantity,unit_paise) values(o,p,'STAGING synthetic item','STG',2,100000) returning id into i;
 rejected:=false;begin perform request_return(o,i,1,'Synthetic invalid owner',a);exception when others then rejected:=true;end;if not rejected then raise exception 'Cross-customer return accepted';end if;
 r:=request_return(o,i,1,'Synthetic return',c);
 rejected:=false;begin perform request_return(o,i,2,'Synthetic over-return',c);exception when others then rejected:=true;end;if not rejected then raise exception 'Return quantity exceeded';end if;
 perform manage_return(r,'approve',null,null,a);select stock into stock_before from products where id=p;
 perform manage_return(r,'inspect',1,null,a);if (select stock from products where id=p)<>stock_before+1 then raise exception 'Restock failed';end if;
 rejected:=false;begin perform manage_return(r,'inspect',1,null,a);exception when others then rejected:=true;end;if not rejected then raise exception 'Repeated inspection accepted';end if;
 perform manage_return(r,'refund',null,100000,a);select * into j from claim_refund();if j.return_id is distinct from r then raise exception 'Refund claim failed';end if;
 perform finish_refund(j.id,'rfnd_Synthetic','processed',null);perform manage_return(r,'close',null,null,a);
 insert into orders(request_id,customer_name,email,mobile,address,pincode,total_paise,payment_method,payment_status,status,customer_user_id) values(gen_random_uuid(),'Synthetic COD','test@example.invalid','9999999999','Synthetic test address','999998',106500,'cod','unpaid','confirmed',c) returning id into co;
 perform record_finance(co,'cod_collection',106500,'synthetic-collection-'||co::text,current_date,'STAGING',a);
 perform record_finance(co,'cod_remittance',100000,'synthetic-remit-'||co::text,current_date,'STAGING',a);
 rejected:=false;begin perform record_finance(co,'cod_remittance',10000,'synthetic-extra-'||co::text,current_date,'STAGING',a);exception when others then rejected:=true;end;if not rejected then raise exception 'Remittance exceeds collection';end if;
 if (select payment_status from orders where id=co)<>'unpaid' then raise exception 'COD state incorrectly changed by bookkeeping';end if;
 insert into shipments(order_id,shipment_id,awb,label_url,status) values(co,900000000000000,'STAGING-AWB-'||co::text,'https://example.invalid/staging.pdf','label_ready');
 perform confirm_packing(co,a);if not claim_operation(co,'pickup') then raise exception 'Pickup job missing';end if;
 perform finish_dispatch(co,'pickup','STAGING pickup reference','STAGING date',null);
 if not claim_operation(co,'manifest') then raise exception 'Manifest job missing';end if;
 perform finish_dispatch(co,'manifest',null,null,'https://example.invalid/staging-manifest.pdf');
 perform save_tracking(co,'STAGING-AWB-'||co::text,'delivered',7,'STAGING delivered','{}');
 perform save_tracking(co,'STAGING-AWB-'||co::text,'delivered',7,'STAGING delivered','{}');
 if (select count(*) from shipment_status_events where order_id=co and status='delivered')<>1 or (select count(*) from jobs where order_id=co and kind='tracking_mail_delivered')<>1 or (select count(*) from owner_alerts where order_id=co and kind='delivered')<>1 then raise exception 'Duplicate tracking event';end if;
 perform save_tracking(co,'STAGING-AWB-'||co::text,'in_transit',18,'STAGING stale update','{}');
 if (select delivery_status from shipments where order_id=co)<>'delivered' then raise exception 'Terminal status regressed';end if;
 raise notice 'Finance, return, refund, dispatch and tracking lifecycle checks passed. Rolling back.';
end $$;
rollback;
