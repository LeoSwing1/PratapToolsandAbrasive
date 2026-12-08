-- Dedicated disposable staging database only. No provider calls or worker running.
-- This test changes business settings inside a rollback-only transaction.
begin;
do $$
declare a uuid; product uuid; cart uuid:=gen_random_uuid(); cart2 uuid:=gen_random_uuid(); rev uuid; rev2 uuid; req uuid:=gen_random_uuid(); ord uuid; r jsonb; code_input text:='STG'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,10)); details jsonb; rejected boolean:=false; ref text:='STG-BANK-'||gen_random_uuid()::text; ledger uuid; begin
 select user_id into a from admins limit 1;
 if a is null then raise exception 'Verified staging administrator required'; end if;
 if exists(select 1 from delivery_zones where pincode='999998') then raise exception 'Use disposable staging database'; end if;
 update billing_settings set approved=true,seller_name='STAGING TEST SELLER',seller_address='Synthetic staging address',gstin='09ABCDEFGHIJKLM',state_code='09',prefix='TST',fee_policy_approved=true,shipping_gst_bps=1800,cod_gst_bps=1800,shipping_sac='9965',cod_sac='9965' where id;
 insert into delivery_zones(pincode,shipping_paise,cod_paise,cod_enabled,active) values('999998',3500,3000,true,true);
 insert into billing_destinations(pincode,state_name,state_code,approved_by) values('999998','Uttar Pradesh','09',a);
 update commerce_settings set enabled=true,pricing_approved=true,prepaid_enabled=true where id;
 insert into products(sku,name,price_paise,stock,active,hsn,gst_bps) values('STG-'||gen_random_uuid(),'Synthetic item',100001,5,true,'8201',1800) returning id into product;
 insert into coupons(code,discount_bps,minimum_paise,max_uses,starts_at,ends_at,enabled) values(code_input,1000,100000,1,now()-interval '1 day',now()+interval '1 day',true);
 details:=jsonb_build_object('name','Staging customer','email','test@example.invalid','mobile','9999999999','address','Synthetic staging address','city','Test City','state','Uttar Pradesh','pincode','999998','coupon',code_input);
 insert into carts(id,items) values(cart,jsonb_build_array(jsonb_build_object('id',product,'quantity',1))) returning revision into rev;
 r:=place_order_v2(req,cart,rev,repeat('a',64),details,'cod',96501,null);ord:=(r->>'id')::uuid;
 if r<>place_order_v2(req,cart,rev,repeat('a',64),details,'cod',96501,null) then raise exception 'Replay failed'; end if;
 if (select stock from products where id=product)<>4 or (select discount_paise from orders where id=ord)<>10000 or (select unit_paise from order_items where order_id=ord)<>90001 then raise exception 'Discount or stock mismatch'; end if;
 perform issue_invoice(ord,'09');
 insert into carts(id,items) values(cart2,jsonb_build_array(jsonb_build_object('id',product,'quantity',1))) returning revision into rev2;
 begin perform place_order_v2(gen_random_uuid(),cart2,rev2,repeat('b',64),details,'cod',96501,null);exception when others then rejected:=true; end;
 if not rejected or (select stock from products where id=product)<>4 then raise exception 'Coupon limit or rollback failed';end if;
 ledger:=record_finance(null,'expense',12345,ref,(now() at time zone 'Asia/Kolkata')::date,'STAGING',a);
 perform import_bank_lines(jsonb_build_array(jsonb_build_object('bank_account','STAGING','reference',ref,'booked_on',(now() at time zone 'Asia/Kolkata')::date,'amount_paise',12345,'direction','debit')),a);
 perform match_bank_lines();
 if not exists(select 1 from bank_statement_lines where reference=ref and status='matched' and matched_entry=ledger) then raise exception 'Bank match failed'; end if;
 raise notice 'Coupon limit, discounted invoice and bank match verified; rolling back.';
end $$;
rollback;
