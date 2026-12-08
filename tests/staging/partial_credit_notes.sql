-- Dedicated disposable staging only; all workers stopped. Test rows are rolled back.
begin;
do $$
declare actor uuid; p uuid; oid uuid; iid uuid; r1 uuid; r2 uuid; n int; gross bigint; tax bigint; cgst bigint; sgst bigint; stamp timestamptz:=now(); begin
 select user_id into actor from admins limit 1;if actor is null then raise exception 'Staging administrator required';end if;
 insert into products(sku,name,price_paise,stock,active,hsn,gst_bps) values('STG-'||gen_random_uuid(),'Verification only',5000,3,true,'8201',1800) returning id into p;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status,gateway_payment_id) values(gen_random_uuid(),'Verification','test@example.invalid','9999999999','Verification address','999998','Test','Test',15000,'prepaid','paid','confirmed','pay_'||replace(gen_random_uuid()::text,'-','')) returning id into oid;
 insert into order_items(order_id,product_id,name,sku,quantity,unit_paise) values(oid,p,'Verification','STG',3,5000) returning id into iid;
 insert into invoices(order_id,number,snapshot) values(oid,'STG-'||gen_random_uuid(),jsonb_build_object('seller',jsonb_build_object('state_code','09'),'order',jsonb_build_object('id',oid),'destination_code','09','items',jsonb_build_array(jsonb_build_object('id',iid,'quantity',3,'unit_paise',5000,'tax_paise',2288,'hsn','8201','gst_bps_snapshot',1800))));
 insert into return_requests(order_id,item_id,quantity,reason,status,requested_by,inspected_at) values(oid,iid,1,'Test return','inspected',actor,stamp) returning id into r1;
 insert into return_requests(order_id,item_id,quantity,reason,status,requested_by,inspected_at) values(oid,iid,2,'Test return','inspected',actor,stamp+interval '1 second') returning id into r2;
 insert into refund_jobs(return_id,order_id,payment_id,amount_paise,status,provider_id) select r1,oid,gateway_payment_id,5000,'processed','rfnd_'||replace(gen_random_uuid()::text,'-','') from orders where id=oid;
 insert into refund_jobs(return_id,order_id,payment_id,amount_paise,status,provider_id) select r2,oid,gateway_payment_id,10000,'processed','rfnd_'||replace(gen_random_uuid()::text,'-','') from orders where id=oid;
 perform prepare_credit_notes();perform prepare_credit_notes();
 select count(*),sum((snapshot->>'gross_paise')::bigint),sum((snapshot->>'tax_paise')::bigint),sum((snapshot->>'cgst_paise')::bigint),sum((snapshot->>'sgst_paise')::bigint) into n,gross,tax,cgst,sgst from credit_notes where item_id=iid;
 if n<>2 or gross<>15000 or tax<>2288 or cgst<>1144 or sgst<>1144 then raise exception 'Partial note totals do not reconcile';end if;
 raise notice 'Partial-quantity credit drafts reconcile to invoice totals.';
end $$;
rollback;
