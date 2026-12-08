-- DISPOSABLE staging database, all workers stopped. No provider calls. Rollback only.
begin;
do $$
declare actor uuid; a uuid; b uuid; profile uuid; rev uuid; oid uuid; e1 uuid; e2 uuid; bl uuid; batch uuid; denied boolean:=false; comp jsonb; stamp date:=(now() at time zone 'Asia/Kolkata')::date; begin
 select user_id into actor from admins limit 1;if actor is null then raise exception 'Staging admin required';end if;
 insert into products(sku,name,price_paise,stock,active,hsn,gst_bps) values('STG-'||gen_random_uuid(),'Staging test A',10000,5,true,'8201',1800) returning id into a;
 insert into products(sku,name,price_paise,stock,active,hsn,gst_bps) values('STG-'||gen_random_uuid(),'Staging test B',20000,5,true,'8201',1800) returning id into b;
 comp:=jsonb_build_object(a::text,1,b::text,2);
 profile:=save_mixed_package(comp,1.5,20,15,10,array[1,2],10000,true,actor);
 select revision into rev from find_mixed_package(comp);if rev is null then raise exception 'Mixed profile missing';end if;
 if exists(select 1 from find_mixed_package(jsonb_build_object(a::text,1,b::text,3))) then raise exception 'Wrong quantity matched';end if;
 update commerce_settings set require_billing_destination=false where id;
 update automation_settings set enabled=true,auto_shipment=true where id;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status) values(gen_random_uuid(),'Staging','test@example.invalid','9999999999','Staging address','999998','Test','Test',50000,'cod','unpaid','confirmed') returning id into oid;
 insert into order_items(order_id,product_id,name,sku,quantity,unit_paise) values(oid,a,'Staging A','STG-A',1,10000),(oid,b,'Staging B','STG-B',2,20000);
 insert into jobs(order_id,kind,status) values(oid,'shipment','ready') on conflict(order_id,kind) do update set status='ready';
 if auto_approve_mixed_fulfillment(oid,rev,3,1000) then raise exception 'Disallowed courier accepted';end if;
 if auto_approve_mixed_fulfillment(oid,rev,1,10001) then raise exception 'Over-cap courier accepted';end if;
 if not auto_approve_mixed_fulfillment(oid,rev,1,1000) then raise exception 'Approved package not applied';end if;
 if auto_approve_mixed_fulfillment(oid,rev,1,1000) then raise exception 'Duplicate package accepted';end if;
 perform pause_mixed_package(profile,actor);if exists(select 1 from find_mixed_package(comp)) then raise exception 'Paused profile still active';end if;
 if learn_mixed_package_from_order(oid,array[1,2],10000,actor)<>profile then raise exception 'Measured profile was not reused';end if;
 if not exists(select 1 from find_mixed_package(comp) where weight=1.5 and length=20 and breadth=15 and height=10) then raise exception 'Measured profile dimensions changed';end if;
 -- Synthetic settlement evidence; inserted directly for test only.
 insert into finance_entries(order_id,kind,amount_paise,reference,recorded_on,actor) values(oid,'cod_remittance',1000,'STG-'||gen_random_uuid(),stamp,actor) returning id into e1;
 insert into finance_entries(order_id,kind,amount_paise,reference,recorded_on,actor) values(oid,'cod_remittance',2000,'STG-'||gen_random_uuid(),stamp,actor) returning id into e2;
 insert into bank_statement_lines(bank_account,reference,booked_on,amount_paise,direction) values('STG','STG-'||gen_random_uuid(),stamp,3000,'credit') returning id into bl;
 begin perform approve_settlement_batch(bl,array[e1,e1],'STG-TEST',actor);exception when others then denied:=true;end;
 if not denied then raise exception 'Duplicate allocation accepted';end if;
 batch:=approve_settlement_batch(bl,array[e1,e2],'STG-TEST',actor);
 update bank_settlement_batches set status='review',error='Staging correction test' where id=batch;
 denied:=false;begin perform revise_settlement_batch(batch,array[e1,e1],'STG-CORRECTION',actor);exception when others then denied:=true;end;
 if not denied then raise exception 'Duplicate entry accepted during correction';end if;
 perform revise_settlement_batch(batch,array[e1,e2],'STG-CORRECTION',actor);perform match_settlement_batches();
 denied:=false;begin perform revise_settlement_batch(batch,array[e1,e2],'STG-SECOND',actor);exception when others then denied:=true;end;
 if not denied then raise exception 'Matched settlement was editable';end if;
 if not exists(select 1 from bank_settlement_batches where id=batch and status='matched') or not exists(select 1 from bank_statement_lines where id=bl and status='matched' and matched_entry is null) then raise exception 'Aggregate match incomplete';end if;
 raise notice 'Mixed-package approvals and aggregate settlement match verified; rolling back.';
end $$;
rollback;
