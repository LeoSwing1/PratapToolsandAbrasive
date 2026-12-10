-- Rollback-only disposable staging, all external workers stopped.
begin;
do $$
declare a uuid; p uuid; r1 uuid:=gen_random_uuid();r2 uuid:=gen_random_uuid();cid uuid:=gen_random_uuid();rid uuid:=gen_random_uuid();rev uuid;oid uuid;outcome jsonb;details jsonb;balance bigint;known bigint;unknown bigint;begin
 select user_id into a from admins limit 1;if a is null then raise exception 'Dedicated staging administrator required';end if;
 if exists(select 1 from delivery_zones where pincode='999997') then raise exception 'Synthetic staging destination occupied';end if;
 update commerce_settings set enabled=true,pricing_approved=true,prepaid_enabled=true,require_billing_destination=false where id;
 insert into delivery_zones(pincode,shipping_paise,cod_paise,cod_enabled,active) values('999997',0,0,true,true);
 insert into products(sku,name,stock,price_paise,gst_bps,hsn,active) values('STG-FIFO-'||gen_random_uuid(),'Staging lot test',2,11800,1800,'8201',true) returning id into p;
 perform request_stock_receipt(a,r1,p,'Staging supplier','receipt-1',(now() at time zone 'Asia/Kolkata')::date,3);perform review_stock_receipt(a,r1,true,6000,1800);
 perform request_stock_receipt(a,r2,p,'Staging supplier','receipt-2',(now() at time zone 'Asia/Kolkata')::date,4);perform review_stock_receipt(a,r2,true,7000,1800);
 if (select stock from products where id=p)<>9 then raise exception 'Receiving quantity mismatch';end if;
 if (select sum(remaining_quantity) from inventory_lots where product_id=p)<>9 or (select count(*) from inventory_lots where product_id=p)<>3 then raise exception 'Opening and receipt lot mismatch';end if;
 details:=jsonb_build_object('name','Staging synthetic customer','email','nobody@example.invalid','mobile','9999999999','address','Synthetic staging address','city','Test City','state','Uttar Pradesh','pincode','999997');
 insert into carts(id,items) values(cid,jsonb_build_array(jsonb_build_object('id',p,'quantity',6))) returning revision into rev;
 outcome:=place_order_v3(rid,cid,rev,repeat('c',64),details,'prepaid',70800,null,null);oid:=(outcome->>'id')::uuid;
 if place_order_v3(rid,cid,rev,repeat('c',64),details,'prepaid',70800,null,null) is distinct from outcome then raise exception 'Checkout replay failed';end if;
 if (select stock from products where id=p)<>3 or (select remaining_quantity from inventory_lots where receipt_id=r1)<>0 or (select remaining_quantity from inventory_lots where receipt_id=r2)<>3 then raise exception 'Wrong FIFO allocation';end if;
 select sum(quantity) filter(where unit_purchase_paise is null),sum(quantity::bigint*unit_purchase_paise) into unknown,known from inventory_lot_movements where order_id=oid and kind='reserve';
 if unknown<>2 or known<>25000 then raise exception 'Historical cost evidence mismatch';end if;
 perform release_unpaid_order(oid);
 if (select stock from products where id=p)<>9 or (select remaining_quantity from inventory_lots where receipt_id=r1)<>3 or (select remaining_quantity from inventory_lots where receipt_id=r2)<>4 or (select count(*) from inventory_lot_movements where order_id=oid and kind='release')<>3 then raise exception 'Reservation release mismatch';end if;
 begin perform release_unpaid_order(oid);raise exception 'Expected cancelled order rejection';exception when others then if sqlerrm='Expected cancelled order rejection' then raise;end if;end;
 perform adjust_product_stock(p,1,'Staging unlinked adjustment',a);
 if (select stock from products where id=p)<>10 or (select count(*) from inventory_lots where product_id=p and origin='unattributed' and unit_purchase_paise is null)<>1 then raise exception 'Unlinked addition was incorrectly priced';end if;
 select sum(remaining_quantity) into balance from inventory_lots where product_id=p;if balance<>10 then raise exception 'Inventory ledger mismatch';end if;
 if has_table_privilege('anon','public.inventory_lots','SELECT') or has_table_privilege('authenticated','public.inventory_lot_movements','SELECT') or has_function_privilege('authenticated','public.inventory_order_costs(uuid,date,date)','EXECUTE') then raise exception 'Cost data exposed';end if;
 raise notice 'FIFO receipt, reservation replay, exact release, unknown cost and authorization checks passed';
end $$;
rollback;
