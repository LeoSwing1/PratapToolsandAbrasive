-- Disposable local database only. The transaction rolls back every test record.
begin;
do $$
declare who uuid:=gen_random_uuid(); pid uuid; product uuid; oid uuid; response jsonb; step int;
begin
 insert into auth.users(id) values(who);
 insert into admins(user_id) values(who);
 insert into catalogue_references(candidate_key,brand,model,name,category,proposed_sku)
 values('QA|UNIT','QA','UNIT','QA fixture','Tools','PT-QA-UNIT');
 perform commission_catalogue_references(who,array['QA|UNIT']);
 select id into product from products where sku='PT-QA-UNIT';
 perform bulk_update_product_commercials(who,'[{"sku":"PT-QA-UNIT","hsn":"123456","gst_bps":1800,"price_paise":19000}]'::jsonb);
 for step in 1..2 loop
  pid:=save_supplier_purchase(who,jsonb_build_object('supplier',jsonb_build_object('name','QA supplier'),
   'invoice_number','QA-'||step,'invoice_date',current_date,'lines',jsonb_build_array(jsonb_build_object(
    'product_id',product,'sku','PT-QA-UNIT','name','QA fixture','hsn','123456','gst_bps',1800,'lot_reference','LOT-'||step,
    'quantity',2,'unit_cost_paise',10000,'selling_price_paise',19000,'warranty_months',step*12))));
  perform submit_supplier_purchase(who,pid);
  perform approve_supplier_purchase(who,pid,false);
 end loop;
 if not exists(select 1 from products where id=product and stock=4 and not active and hsn_confirmed_at is not null) then raise exception 'Receiving failed';end if;
 response:=publish_commissioned_products(who,array['PT-QA-UNIT']);
 if (response->>'published')::int<>0 then raise exception 'Unreviewed product published'; end if;
 insert into shop_brands(name,slug,active) values('QA','qa',true);
 insert into shop_categories(name,slug,active) values('QA','qa',true);
 perform classify_commissioned_drafts(who,array['PT-QA-UNIT'],(select id from shop_categories where slug='qa'));
 response:=publish_commissioned_products(who,array['PT-QA-UNIT']);
 if (response->>'published')::int<>0 then raise exception 'Missing photo passed';end if;
 update products set gallery=array['https://example.invalid/qa.jpg'] where id=product;
 perform publish_commissioned_products(who,array['PT-QA-UNIT']);
 if not exists(select 1 from catalogue_reviews where product_id=product and stage='published') then raise exception 'Review link failed';end if;
 response:=bulk_update_product_commercials(who,'[{"sku":"PT-QA-UNIT","price_paise":100}]'::jsonb);
 if (response->>'updated')::int<>0 or not exists(select 1 from products where id=product and active and price_paise=19000) then raise exception 'Draft protection failed';end if;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,total_paise,payment_method)
 values(gen_random_uuid(),'QA','qa@example.invalid','9876543210','QA','110001',76000,'cod') returning id into oid;
 perform set_config('pt.lot_source','order',true);
 perform set_config('pt.lot_reference',oid::text,true);
 update products set stock=0 where id=product;
 if not exists(select 1 from products where id=product and hsn_needs_confirmation) then raise exception 'HSN flag missing';end if;
 insert into invoices(order_id,number,snapshot) values(oid,'QA-TEST',jsonb_build_object('items',jsonb_build_array(jsonb_build_object('product_id',product,'quantity',4))));
 if (select snapshot#>'{items,0,warranty_terms}' from invoices where order_id=oid) is distinct from '[{"months":12,"quantity":2},{"months":24,"quantity":2}]'::jsonb then raise exception 'Mixed warranty snapshot failed';end if;
 perform record_invoice_email(oid,'qa@example.invalid','retry');
 perform record_invoice_email(oid,'qa@example.invalid',null);
 perform record_invoice_download(oid);
 if not exists(select 1 from invoice_deliveries where order_id=oid and email_attempts=2 and download_count=1 and emailed_at is not null and last_email_error is null) then raise exception 'Delivery evidence failed';end if;
end $$;
rollback;
