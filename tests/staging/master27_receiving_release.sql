-- Dedicated disposable staging only. No provider calls; all writes rolled back.
begin;
do $$
declare owner_id uuid; b uuid; c uuid; p1 uuid; p2 uuid; r1 uuid:=gen_random_uuid(); r2 uuid:=gen_random_uuid(); batch jsonb; ready_batch jsonb; tag text:='stg-m27-'||gen_random_uuid()::text; dt date:=(now() at time zone 'Asia/Kolkata')::date; denied boolean; v text;
begin
 select user_id into owner_id from admins limit 1;
 if owner_id is null then raise exception 'Dedicated staging owner required'; end if;
 insert into shop_brands(name,slug,active) values(tag,tag,true) returning id into b;
 insert into shop_categories(name,slug,active) values(tag,tag,true) returning id into c;
 insert into products(sku,name,brand_id,category_id,model_number,hsn,gst_bps,price_paise,stock,active) values(tag||'-1','Staging test only',b,c,'STG-1','8467',1800,11800,0,false) returning id into p1;
 insert into products(sku,name,brand_id,category_id,model_number,hsn,gst_bps,price_paise,stock,active) values(tag||'-2','Staging test only',b,c,'STG-2','8467',1800,11800,0,false) returning id into p2;
 batch:=jsonb_build_array(jsonb_build_object('pid',p1,'rid',r1,'qty',3),jsonb_build_object('pid',p2,'rid',r2,'qty',4));
 if request_stock_receipts_batch(owner_id,'Staging supplier',tag,dt,batch)<>2 then raise exception 'Receipt batch failed';end if;
 if request_stock_receipts_batch(owner_id,'Staging supplier',tag,dt,batch)<>2 then raise exception 'Exact replay failed';end if;
 if (select count(*) from stock_receipts where id in (r1,r2))<>2 or (select sum(stock) from products where id in (p1,p2))<>0 then raise exception 'Unapproved stock changed';end if;
 denied:=false;begin perform request_stock_receipts_batch(owner_id,'Staging supplier',tag,dt,jsonb_set(batch,'{0,qty}','5'));exception when others then denied:=true;end;if not denied then raise exception 'Mismatched replay accepted';end if;
 perform review_stock_receipt(owner_id,r1,true,6000,1800);perform review_stock_receipt(owner_id,r2,true,6000,1800);
 if (select sum(stock) from products where id in (p1,p2))<>7 then raise exception 'Incorrect approved quantity';end if;
 select revision into v from catalogue_release_candidates() where id=p1;
 denied:=false;begin perform publish_catalogue_release(jsonb_build_array(jsonb_build_object('id',p1,'revision',v)),owner_id);exception when others then denied:=true;end;if not denied then raise exception 'Incomplete product published';end if;
 update products set gallery=array['https://example.invalid/staging-only.png'] where id in (p1,p2);
 insert into fulfillment_rules(product_id,quantity,weight,length,breadth,height,allowed_couriers,max_rate_paise,enabled,approved_by) values(p1,1,1,10,10,10,array[1],10000,true,owner_id),(p2,1,1,10,10,10,array[1],10000,true,owner_id);
 select jsonb_agg(jsonb_build_object('id',id,'revision',revision)) into ready_batch from catalogue_release_candidates() where id in (p1,p2);
 update products set price_paise=11900 where id=p2;
 denied:=false;begin perform publish_catalogue_release(ready_batch,owner_id);exception when others then denied:=true;end;if not denied or exists(select 1 from products where id in (p1,p2) and active) then raise exception 'Stale release did not roll back';end if;
 select jsonb_agg(jsonb_build_object('id',id,'revision',revision)) into ready_batch from catalogue_release_candidates() where id in (p1,p2);
 if publish_catalogue_release(ready_batch,owner_id)<>2 or (select count(*) from products where id in (p1,p2) and active)<>2 then raise exception 'Publication failed';end if;
 if has_function_privilege('authenticated','public.publish_catalogue_release(jsonb,uuid)','EXECUTE') or has_function_privilege('anon','public.request_stock_receipts_batch(uuid,text,text,date,jsonb)','EXECUTE') then raise exception 'Private RPC exposed';end if;
end $$;
rollback;
