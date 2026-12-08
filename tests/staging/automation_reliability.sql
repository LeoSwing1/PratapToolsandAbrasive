-- Dedicated staging only, worker stopped. Rollback-only; no real provider calls.
begin;
do $$
declare oid uuid; refused boolean:=false; old_policy boolean; begin
 select require_billing_destination into old_policy from commerce_settings where id;
 update commerce_settings set require_billing_destination=false where id;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status) values(gen_random_uuid(),'Synthetic staging','test@example.invalid','9999999999','Synthetic staging','999998','Test','Test',10000,'cod','unpaid','confirmed') returning id into oid;
 insert into jobs(order_id,kind,status) values(oid,'shipment','running') on conflict(order_id,kind) do update set status='running';
 perform finish_shipping_stage(oid,'shipment',987650001,987650002);
 if not exists(select 1 from shipments where order_id=oid and shipment_id=987650002) or not exists(select 1 from jobs where order_id=oid and kind='shipment' and status='done') then raise exception 'Shipment commit incomplete';end if;
 begin perform finish_shipping_stage(oid,'shipment',987650003,987650004);exception when others then refused:=true;end;if not refused then raise exception 'Duplicate claim accepted';end if;
 insert into jobs(order_id,kind,status) values(oid,'awb','running') on conflict(order_id,kind) do update set status='running';
 perform finish_shipping_stage(oid,'awb',null,null,'STAGING-AWB','Synthetic');
 insert into jobs(order_id,kind,status) values(oid,'label','running') on conflict(order_id,kind) do update set status='running';
 perform finish_shipping_stage(oid,'label',null,null,null,null,'https://example.invalid/label.pdf');
 if not exists(select 1 from print_jobs where order_id=oid and kind='label' and auto_eligible) or not exists(select 1 from jobs where order_id=oid and kind='label' and status='done') then raise exception 'Label and print queue not atomic';end if;
 delete from print_jobs where order_id=oid and kind='label';
 update jobs set status='review' where order_id=oid and kind='label';
 perform repair_local_automation();
 if not exists(select 1 from print_jobs where order_id=oid and kind='label' and not auto_eligible) or not exists(select 1 from jobs where order_id=oid and kind='label' and status='done') then raise exception 'Legacy recovery missing or unsafe';end if;
end $$;
rollback;
