-- Dedicated staging only. Requires one admin and two existing verified non-admin test users.
-- Never call real providers. All rows and changes roll back.
begin;
do $$ declare a uuid; users uuid[]; packer uuid; dispatcher uuid; stocker uuid; pid uuid; oid uuid; rid uuid:=gen_random_uuid(); q jsonb; refused boolean; awb_code text:='STAGE-AWB-'||gen_random_uuid(); begin
 select user_id into a from admins limit 1;
 select array_agg(id) into users from (select u.id from auth.users u where u.email_confirmed_at is not null and not exists(select 1 from admins x where x.user_id=u.id) limit 2) t;
 if a is null or coalesce(cardinality(users),0)<>2 then raise exception 'Create verified staging owner and two verified non-admin identities (one operator and one denied identity) before running department tests';end if;
 packer:=users[1];dispatcher:=packer;stocker:=packer;
 update staff_access set enabled=false where enabled;
 perform configure_department(packer,'operations',true,a);
 perform department_queue(packer,'dispatch',null);perform department_queue(packer,'stock',null);
 refused:=false;begin perform configure_department(users[2],'operations',true,a);exception when others then refused:=true;end;if not refused then raise exception 'Second active operator allowed';end if;
 refused:=false;begin perform department_queue(users[2],'dispatch',null);exception when others then refused:=true;end;if not refused then raise exception 'Unassigned user read allowed';end if;
 if has_function_privilege('authenticated','public.department_queue(uuid,text,uuid)','EXECUTE') then raise exception 'Direct RPC accessible';end if;
 insert into products(sku,name,stock,price_paise,active) values('STG-ROLE-'||gen_random_uuid(),'Synthetic fixture',10,10000,false) returning id into pid;
 perform staff_request_stock(stocker,rid,pid,10,2,'Synthetic receiving evidence');
 refused:=false;begin perform owner_review_stock(stocker,rid,true);exception when others then refused:=true;end;if not refused then raise exception 'Employee self-approval accepted';end if;
 perform owner_review_stock(a,rid,true);if (select stock from products where id=pid)<>12 then raise exception 'Stock approval failed';end if;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status) values(gen_random_uuid(),'Synthetic test','test@example.invalid','0000000000','Synthetic not deliverable','999998','Test','Test',10000,'cod','unpaid','confirmed') returning id into oid;
 insert into order_items(order_id,product_id,name,sku,quantity,unit_paise) values(oid,pid,'Synthetic fixture','STG-SKU',1,10000);
 perform staff_measure_package(packer,oid,1,20,10,10);
 q:=department_queue(packer,'packer',oid);if jsonb_array_length(q)<>1 or q->0 ? 'customer_name' or q->0 ? 'total_paise' then raise exception 'Packing data leak';end if;
 refused:=false;begin perform staff_confirm_packing(packer,oid,awb_code);exception when others then refused:=true;end;if not refused then raise exception 'Packing accepted before provider evidence';end if;
 insert into shipments(order_id,shipment_id,awb,label_url) values(oid,987654321,awb_code,'https://example.invalid/test-label.pdf');
 insert into invoices(order_id,number,snapshot) values(oid,'STAGE-'||gen_random_uuid(),'{}'::jsonb);
 refused:=false;begin perform staff_confirm_packing(packer,oid,'WRONG');exception when others then refused:=true;end;if not refused then raise exception 'Wrong scan accepted';end if;
 perform staff_confirm_packing(packer,oid,awb_code);perform staff_confirm_packing(packer,oid,awb_code);
 if (select count(*) from jobs where order_id=oid and kind='pickup')<>1 then raise exception 'Duplicate pickup';end if;
 refused:=false;begin perform staff_handover(dispatcher,oid,awb_code);exception when others then refused:=true;end;if not refused then raise exception 'Handover accepted before pickup';end if;
 update shipments set pickup_reference='STAGING-PICKUP',manifest_url='https://example.invalid/manifest.pdf' where order_id=oid;
 perform staff_handover(dispatcher,oid,awb_code);if (select handed_over_by from shipments where order_id=oid) is distinct from dispatcher or (select payment_status from orders where id=oid)<>'unpaid' then raise exception 'Handover or payment invariant failed';end if;
 perform configure_department(packer,'operations',false,a);refused:=false;begin perform department_queue(packer,'packer',null);exception when others then refused:=true;end;if not refused then raise exception 'Disabled employee still has access';end if;
end $$;
rollback;
