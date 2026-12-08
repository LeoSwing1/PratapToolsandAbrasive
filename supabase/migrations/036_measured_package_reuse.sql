begin;
-- Learn from a real, already measured order. Never estimate a parcel from catalogue artwork.
create function public.learn_mixed_package_from_order(oid uuid,allowed int[],cap int,who uuid) returns uuid language plpgsql set search_path=public as $$
declare p shipment_packages%rowtype; comp jsonb; pid uuid; o orders%rowtype; begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') then raise exception 'Confirmed order required';end if;
 select * into p from shipment_packages where order_id=oid for update;
 if not found then raise exception 'Save physical package measurements first';end if;
 select jsonb_object_agg(product_id::text,qty) into comp from (select product_id,sum(quantity)::int qty from order_items where order_id=oid group by product_id) x;
 if comp is null or (select count(*) from jsonb_object_keys(comp))<2 then raise exception 'Mixed SKU order required';end if;
 pid:=save_mixed_package(comp,p.weight,p.length,p.breadth,p.height,allowed,cap,true,who);
 insert into commerce_audit(actor,order_id,action,detail) values(who,oid,'mixed_package_learned',jsonb_build_object('profile',pid,'composition',comp,'weight',p.weight,'length',p.length,'breadth',p.breadth,'height',p.height));return pid;
end $$;
revoke execute on function public.learn_mixed_package_from_order(uuid,int[],int,uuid) from public,anon,authenticated;
grant execute on function public.learn_mixed_package_from_order(uuid,int[],int,uuid) to service_role;
commit;
