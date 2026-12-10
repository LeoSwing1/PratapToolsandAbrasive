-- Dedicated disposable staging only; no provider calls. Requires a staging Owner.
begin;
do $$
declare a uuid;b uuid;cat uuid;child uuid;pid uuid;cid uuid:=gen_random_uuid();rid uuid:=gen_random_uuid();rev uuid;r jsonb;oid uuid;hash text:=repeat('c',64);gst text;prefix text:='09ABCDE1234F1Z';ch text;details jsonb;recipient jsonb;rejected boolean:=false;key text:='STAGING-'||gen_random_uuid()::text;sku text:='STAGING-'||gen_random_uuid()::text;begin
 select user_id into a from admins limit 1;if a is null then raise exception 'Create authorized staging Owner before this test';end if;
 if exists(select 1 from delivery_zones where pincode in ('999997','999996')) or exists(select 1 from billing_destinations where pincode in ('999997','999996')) then raise exception 'Test pincode already in use';end if;
 for ch in select substr('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ',i,1) from generate_series(1,36) i loop if gstin_valid(prefix||ch) then gst:=prefix||ch;exit;end if;end loop;if gst is null then raise exception 'GSTIN checksum failed';end if;
 insert into shop_brands(name,slug,active) values(key,lower(key),true) returning id into b;
 insert into shop_categories(name,slug,active) values(key,lower(key),true) returning id into cat;
 insert into shop_categories(parent_id,name,slug,active) values(cat,key||'-child',lower(key)||'-child',true) returning id into child;
 begin insert into shop_categories(parent_id,name,slug,active) values(child,key||'-grandchild',lower(key)||'-grandchild',true);exception when others then rejected:=true;end;if not rejected then raise exception 'Hierarchy depth accepted';end if;
 perform review_catalogue_batch(array[key],'client_selected',a,'Staging test');
 pid:=create_handover_product(key,jsonb_build_object('sku',sku,'name','Synthetic tool','description','Test only','category','Synthetic category','hsn','8467','gst_bps',1800,'price_paise',11800,'stock',5),b,child,'STAGE-MODEL',a);
 if (select active from products where id=pid) then raise exception 'Draft automatically published';end if;
 rejected:=false;begin update products set active=true where id=pid;exception when others then rejected:=true;end;if not rejected then raise exception 'Unapproved draft published';end if;
 perform owner_update_prices(jsonb_build_array(jsonb_build_object('id',pid,'expected_price',11800,'expected_gst',1800,'price_paise',23600,'reference_mrp_paise',25000,'purchase_paise',10000,'gateway_paise',100,'shipping_paise',200,'cod_paise',300,'packaging_paise',100)),a,'Staging price test');
 if (select count(*) from pricing_audit where product_id=pid)<>1 or (select stock from products where id=pid)<>5 then raise exception 'Price audit or stock isolation failed';end if;
 perform approve_handover_publication(pid,a);update products set gallery=array['https://example.invalid/staging-only.png'],active=true where id=pid;
 if (select stage from catalogue_reviews where candidate_key=key)<>'published' then raise exception 'Publication state not synchronized';end if;
 update billing_settings set approved=true,seller_name='STAGING TEST SELLER',seller_address='Synthetic staging address',gstin=gst,state_code='09',prefix='TST',fee_policy_approved=true,shipping_gst_bps=1800,cod_gst_bps=1800,shipping_sac='9965',cod_sac='9965' where id;
 update commerce_settings set enabled=true,pricing_approved=true,prepaid_enabled=true where id;
 insert into delivery_zones(pincode,shipping_paise,cod_paise,cod_enabled,active) values('999997',0,0,true,true);
 insert into billing_destinations(pincode,state_name,state_code,approved_by) values('999997','Uttar Pradesh','09',a),('999996','Uttar Pradesh','09',a);
 details:=jsonb_build_object('name','Synthetic recipient','email','nobody@example.invalid','mobile','9999999999','address','Synthetic shipping address','city','Test City','state','Uttar Pradesh','pincode','999997');
 recipient:=jsonb_build_object('gstin',gst,'business_name','Synthetic business','address','Synthetic billing address','city','Test City','state','Uttar Pradesh','pincode','999996');
 insert into carts(id,items) values(cid,jsonb_build_array(jsonb_build_object('id',pid,'quantity',1))) returning revision into rev;
 r:=place_order_v3(rid,cid,rev,hash,details,'cod',23600,null,recipient);oid:=(r->>'id')::uuid;
 if r<>place_order_v3(rid,cid,rev,hash,details,'cod',23600,null,recipient) or (select stock from products where id=pid)<>4 then raise exception 'Replay changed stock';end if;
 rejected:=false;begin perform issue_invoice(oid,'07');exception when others then rejected:=true;end;if not rejected then raise exception 'Wrong GST destination accepted';end if;
 perform issue_invoice(oid,'09');if (select snapshot->'order'->'gst_recipient'->>'gstin' from invoices where order_id=oid) is distinct from gst then raise exception 'GST invoice snapshot missing';end if;
 if has_table_privilege('authenticated','public.product_costs','SELECT') or has_table_privilege('anon','public.product_costs','SELECT') then raise exception 'Confidential price privilege exposed';end if;
 raise notice 'Client catalogue, pricing and GST COD staging assertions passed; rolling back.';
end $$;
rollback;
