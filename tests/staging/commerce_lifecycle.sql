-- STAGING ONLY. SQL Editor / psql as migration owner. All data changes roll back.
-- This tests actual database functions with synthetic identifiers, never provider APIs.
begin;
update print_policy set mode='legacy' where id;
do $$
declare cid uuid:=gen_random_uuid(); rid uuid:=gen_random_uuid(); pid uuid; rev uuid; r jsonb; r2 jsonb; oid uuid; pincode_test text:='999998'; inv text; before_stock integer; claim print_jobs%rowtype; hash text:=repeat('a',64); test_details jsonb; a uuid; prepaid_oid uuid; prepaid_cid uuid:=gen_random_uuid(); prepaid_rev uuid; gid text:='stage_order_'||gen_random_uuid()::text; payid text:='stage_payment_'||gen_random_uuid()::text; begin
 if exists(select 1 from delivery_zones where pincode=pincode_test) or exists(select 1 from billing_destinations where pincode=pincode_test) then raise exception 'Test pincode occupied: use dedicated staging database'; end if;
 if exists(select 1 from print_jobs where status='ready' and auto_eligible) then raise exception 'Existing live print queue: use dedicated staging database'; end if;
 update billing_settings set approved=true,seller_name='STAGING TEST SELLER',seller_address='Synthetic test address',gstin='09ABCDEFGHIJKLM',state_code='09',prefix='TST',fee_policy_approved=true,shipping_gst_bps=1800,cod_gst_bps=1800,shipping_sac='9965',cod_sac='9965' where id;
 update commerce_settings set enabled=true,pricing_approved=true,prepaid_enabled=true where id;
 insert into delivery_zones(pincode,shipping_paise,cod_paise,cod_enabled,active) values(pincode_test,3500,3000,true,true);
 insert into products(sku,name,price_paise,stock,active,hsn,gst_bps) values('STAGE-'||gen_random_uuid()::text,'Synthetic test item',100000,5,true,'8201',1800) returning id into pid;
 test_details:=jsonb_build_object('name','Test customer','email','nobody@example.invalid','mobile','9999999999','address','Synthetic staging address','city','Test City','state','Uttar Pradesh','pincode',pincode_test);
 insert into carts(id,items) values(cid,jsonb_build_array(jsonb_build_object('id',pid,'quantity',1))) returning revision into rev;
 r:=place_order_v2(rid,cid,rev,hash,test_details,'cod',106500,null);oid:=(r->>'id')::uuid;
 r2:=place_order_v2(rid,cid,rev,hash,test_details,'cod',106500,null);
 if r<>r2 or (select stock from products where id=pid)<>4 then raise exception 'Idempotency / inventory failed'; end if;
 if (select payment_status from orders where id=oid)<>'unpaid' or (select items from carts where id=cid)<>'[]'::jsonb then raise exception 'COD/cart invariant failed'; end if;
 if (select count(*) from owner_alerts where order_id=oid and kind='confirmed')<>1 then raise exception 'Owner confirmation event missing'; end if;
 select user_id into a from admins limit 1;
 -- If this staging DB has an admin, test the automatic billing worker as well.
 if a is not null and not exists(select 1 from jobs where kind='invoice' and status in ('ready','blocked','retry') and order_id<>oid) then
  insert into billing_destinations(pincode,state_name,state_code,approved_by) values(pincode_test,'Uttar Pradesh','09',a);
  update automation_settings set enabled=true,auto_invoice=true where id;
  r:=auto_bill_next(); if r->>'status'<>'done' then raise exception 'Automatic invoice failed: %',r; end if;
  inv:=r->>'number';
 else inv:=issue_invoice(oid,'09'); end if;
 if issue_invoice(oid,'09')<>inv or (select count(*) from invoices where order_id=oid)<>1 then raise exception 'Duplicate invoice failed'; end if;
 if (select snapshot->'fees'->0->>'tax_paise' from invoices where order_id=oid)<>'534' or (select snapshot->'fees'->1->>'tax_paise' from invoices where order_id=oid)<>'458' then raise exception 'Fee snapshot failed'; end if;
 if (select count(*) from jobs where order_id=oid and kind='invoice_email')<>1 or (select count(*) from owner_alerts where order_id=oid and kind='invoice')<>1 then raise exception 'Invoice notifications missing'; end if;
 select * into claim from claim_print_job('test-station');if claim.order_id is distinct from oid then raise exception 'Print claim failed'; end if;
 if not ack_print_job(claim.id,claim.claim_token,'test-station','submitted','') or not ack_print_job(claim.id,claim.claim_token,'test-station','submitted','') then raise exception 'Acknowledgement not replayable'; end if;
 if exists(select 1 from claim_print_job('test-station')) then raise exception 'Duplicate print claim'; end if;
 insert into carts(id,items) values(prepaid_cid,jsonb_build_array(jsonb_build_object('id',pid,'quantity',1))) returning revision into prepaid_rev;
 r:=place_order_v2(gen_random_uuid(),prepaid_cid,prepaid_rev,repeat('b',64),test_details,'prepaid',103500,null);prepaid_oid:=(r->>'id')::uuid;
 update orders set gateway_order_id=gid where id=prepaid_oid;
 if not capture_order(gid,payid,103500,'stage_event_'||payid) or not capture_order(gid,payid,103500,'stage_event_'||payid) then raise exception 'Capture replay failed'; end if;
 -- Simulate shopper changing the cart while a payment is pending; never delete newer cart items.
 update carts set items=jsonb_build_array(jsonb_build_object('id',pid,'quantity',2)) where id=prepaid_cid;
 if not clean_paid_cart(prepaid_oid) or (select items from carts where id=prepaid_cid)='[]'::jsonb then raise exception 'Paid cart cleanup erased newer cart'; end if;
 if (select stock from products where id=pid)<>3 then raise exception 'Prepaid stock changed twice'; end if;
 raise notice 'Staging COD, invoice, notifications, print claim, prepaid replay, and cart cleanup assertions passed. Rolling back.';
end $$;
rollback;
