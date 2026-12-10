begin;
-- Stock remains authoritative in products. These lots shadow every stock mutation atomically.
-- Existing quantities have no reliable historical batch attribution; never assume receipt or current product costs.
lock table public.products in share row exclusive mode;
create table public.inventory_lots(
 id uuid primary key default gen_random_uuid(),product_id uuid not null references products(id),
 receipt_id uuid unique references stock_receipts(id),origin text not null check(origin in ('opening','receipt','unattributed')),
 received_quantity integer not null check(received_quantity>0),remaining_quantity integer not null check(remaining_quantity between 0 and received_quantity),
 unit_purchase_paise bigint check(unit_purchase_paise between 0 and 100000000),purchase_gst_bps integer check(purchase_gst_bps between 0 and 10000),
 hsn text,gst_bps integer,received_at timestamptz not null default clock_timestamp(),
 check((origin='receipt' and receipt_id is not null and unit_purchase_paise is not null and purchase_gst_bps is not null) or (origin<>'receipt' and receipt_id is null and unit_purchase_paise is null and purchase_gst_bps is null)));
create index inventory_lots_fifo_idx on inventory_lots(product_id,received_at,id) where remaining_quantity>0;
create table public.inventory_lot_movements(
 id uuid primary key default gen_random_uuid(),lot_id uuid not null references inventory_lots(id),product_id uuid not null references products(id),
 order_id uuid references orders(id),kind text not null check(kind in ('opening','receipt','unattributed_in','reserve','adjust_out','release')),
 quantity integer not null check(quantity>0),unit_purchase_paise bigint,purchase_gst_bps integer,
 reverses_id uuid unique references inventory_lot_movements(id),created_at timestamptz not null default clock_timestamp(),
 check((kind='release' and reverses_id is not null and order_id is not null) or (kind<>'release' and reverses_id is null)));
create index inventory_lot_order_idx on inventory_lot_movements(order_id,product_id) where order_id is not null;
alter table inventory_lots enable row level security;alter table inventory_lot_movements enable row level security;
revoke all on inventory_lots,inventory_lot_movements from public,anon,authenticated;
grant select,insert,update on inventory_lots to service_role;grant select,insert on inventory_lot_movements to service_role;
with opening as (insert into inventory_lots(product_id,origin,received_quantity,remaining_quantity,hsn,gst_bps) select id,'opening',stock,stock,hsn,gst_bps from products where stock>0 returning *)
insert into inventory_lot_movements(lot_id,product_id,kind,quantity) select id,product_id,'opening',received_quantity from opening;
create function public.track_inventory_lots() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare before_qty integer;delta integer;need integer;take_qty integer;source text:=coalesce(current_setting('pt.lot_source',true),'');ref text:=nullif(current_setting('pt.lot_reference',true),'');ref_id uuid; lot inventory_lots%rowtype; receipt stock_receipts%rowtype; cost stock_receipt_costs%rowtype; mov inventory_lot_movements%rowtype; lotid uuid; tracked bigint; origin_name text;movement_kind text;begin
 before_qty:=case when tg_op='INSERT' then 0 else old.stock end;delta:=new.stock-before_qty;
 if delta=0 then return new;end if;
 select coalesce(sum(remaining_quantity),0) into tracked from inventory_lots where product_id=new.id;
 if tracked<>before_qty then raise exception 'Inventory lot balance mismatch: inspect before stock mutation';end if;
 if source not in ('','receipt','order','release') then raise exception 'Invalid stock context';end if;
 if source<>'' then ref_id:=ref::uuid;if ref_id is null then raise exception 'Missing stock context reference';end if;end if;
 if delta>0 then
  if source='order' then raise exception 'Invalid reservation delta';end if;
  if source='release' and exists(select 1 from inventory_lot_movements where order_id=ref_id and product_id=new.id and kind='reserve') then
   -- A new unpaid reservation is restored to its original lots exactly once.
   need:=delta;
   for mov in select * from inventory_lot_movements where order_id=ref_id and product_id=new.id and kind='reserve' order by id loop
    if exists(select 1 from inventory_lot_movements where reverses_id=mov.id) or mov.quantity>need then raise exception 'Reservation release conflict';end if;
    update inventory_lots set remaining_quantity=remaining_quantity+mov.quantity where id=mov.lot_id and product_id=new.id;
    if not found then raise exception 'Original lot missing';end if;
    insert into inventory_lot_movements(lot_id,product_id,order_id,kind,quantity,unit_purchase_paise,purchase_gst_bps,reverses_id) values(mov.lot_id,new.id,ref_id,'release',mov.quantity,mov.unit_purchase_paise,mov.purchase_gst_bps,mov.id);
    need:=need-mov.quantity;
   end loop;
   if need<>0 then raise exception 'Reservation release quantity mismatch';end if;
  else
   if source='receipt' then
    select * into receipt from stock_receipts where id=ref_id and product_id=new.id and status='pending';if not found or receipt.quantity<>delta then raise exception 'Invalid receipt lot';end if;
    select * into cost from stock_receipt_costs where receipt_id=ref_id;if not found then raise exception 'Receipt cost missing';end if;
    origin_name:='receipt';movement_kind:='receipt';
   else origin_name:='unattributed';movement_kind:='unattributed_in';end if;
   insert into inventory_lots(product_id,receipt_id,origin,received_quantity,remaining_quantity,unit_purchase_paise,purchase_gst_bps,hsn,gst_bps)
   values(new.id,case when source='receipt' then ref_id end,origin_name,delta,delta,cost.unit_purchase_paise,cost.purchase_gst_bps,new.hsn,new.gst_bps) returning id into lotid;
   insert into inventory_lot_movements(lot_id,product_id,order_id,kind,quantity,unit_purchase_paise,purchase_gst_bps) values(lotid,new.id,case when source='release' then ref_id end,movement_kind,delta,cost.unit_purchase_paise,cost.purchase_gst_bps);
  end if;
 else
  if source in ('receipt','release') then raise exception 'Invalid stock decrement';end if;
  if source='order' and not exists(select 1 from orders where id=ref_id and status='pending') then raise exception 'Invalid reservation order';end if;
  need:=-delta;
  for lot in select * from inventory_lots where product_id=new.id and remaining_quantity>0 order by received_at,id for update loop
   exit when need=0;take_qty:=least(need,lot.remaining_quantity);
   update inventory_lots set remaining_quantity=remaining_quantity-take_qty where id=lot.id;
   insert into inventory_lot_movements(lot_id,product_id,order_id,kind,quantity,unit_purchase_paise,purchase_gst_bps) values(lot.id,new.id,case when source='order' then ref_id end,case when source='order' then 'reserve' else 'adjust_out' end,take_qty,lot.unit_purchase_paise,lot.purchase_gst_bps);
   need:=need-take_qty;
  end loop;
  if need<>0 then raise exception 'Insufficient FIFO lot balance';end if;
 end if;
 select coalesce(sum(remaining_quantity),0) into tracked from inventory_lots where product_id=new.id;
 if tracked<>new.stock then raise exception 'Inventory lot balance mismatch after mutation';end if;
 return new;
end $$;
create trigger pt_track_inventory_lots after insert or update of stock on products for each row execute function track_inventory_lots();
revoke execute on function track_inventory_lots() from public,anon,authenticated;
-- Read-only audit; monetary amounts intentionally not written to invoice/customer records.
create function public.inventory_lot_health(who uuid) returns jsonb language plpgsql stable set search_path=public as $$
declare result jsonb;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 with q as (select p.id,p.stock,coalesce(sum(l.remaining_quantity),0) lot_stock,coalesce(sum(l.remaining_quantity) filter(where l.unit_purchase_paise is null),0) unknown_units,coalesce(sum(l.remaining_quantity::bigint*l.unit_purchase_paise),0) known_value from products p left join inventory_lots l on l.product_id=p.id group by p.id,p.stock)
 select jsonb_build_object('skus',count(*),'mismatches',count(*) filter(where stock<>lot_stock),'available_units',coalesce(sum(stock),0),'unknown_cost_units',coalesce(sum(unknown_units),0),'known_value_ex_gst_paise',coalesce(sum(known_value),0)) into result from q;return result;
end $$;
create function public.inventory_order_costs(who uuid,from_day date,to_day date) returns table(order_id uuid,sku text,qty integer,product_net_paise bigint,known_purchase_paise bigint,unpriced_units bigint,product_margin_before_expenses_paise bigint) language plpgsql stable set search_path=public as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if from_day is null or to_day is null or to_day<from_day or to_day-from_day>366 then raise exception 'Invalid date range';end if;
 return query select o.id,i.sku,i.quantity,i.unit_paise*i.quantity-i.tax_paise,coalesce(a.known_cost,0),i.quantity::bigint-coalesce(a.known_qty,0),case when a.known_qty=i.quantity and not exists(select 1 from return_requests r where r.order_id=o.id and r.item_id=i.id) then i.unit_paise*i.quantity-i.tax_paise-a.known_cost end
 from orders o join order_items i on i.order_id=o.id join invoices inv on inv.order_id=o.id
 left join lateral(select sum(m.quantity::bigint*m.unit_purchase_paise)::bigint known_cost,sum(m.quantity) filter(where m.unit_purchase_paise is not null) known_qty from inventory_lot_movements m where m.order_id=o.id and m.product_id=i.product_id and m.kind='reserve' and not exists(select 1 from inventory_lot_movements rev where rev.reverses_id=m.id))a on true
 where o.status='confirmed' and (o.payment_method='cod' or o.payment_status='paid') and (o.confirmed_at at time zone 'Asia/Kolkata')::date between from_day and to_day order by o.confirmed_at desc,i.id limit 500;
end $$;
revoke execute on function inventory_lot_health(uuid),inventory_order_costs(uuid,date,date) from public,anon,authenticated;
grant execute on function inventory_lot_health(uuid),inventory_order_costs(uuid,date,date) to service_role;
create or replace function public.place_order(rid uuid, details jsonb, items jsonb, method text, expected_total bigint) returns jsonb language plpgsql set search_path=public as $$
declare p products%rowtype; z delivery_zones%rowtype; cfg commerce_settings%rowtype; it record; oid uuid; subtotal bigint:=0; taxes bigint:=0; total bigint; fee bigint; existing orders%rowtype; c coupons%rowtype; coupon_input text; unit_net bigint; original_subtotal bigint:=0;
begin
 perform pg_advisory_xact_lock(hashtextextended(rid::text,0));
 select * into existing from orders where request_id=rid; if found then raise exception 'Request already used'; end if;
 select * into cfg from commerce_settings where id; if not cfg.enabled or not cfg.pricing_approved then raise exception 'Checkout disabled'; end if;
 if method not in ('cod','prepaid') or (method='prepaid' and not cfg.prepaid_enabled) then raise exception 'Payment unavailable'; end if;
 select * into z from delivery_zones where pincode=details->>'pincode' and active; if not found or (method='cod' and not z.cod_enabled) then raise exception 'Delivery unavailable'; end if;
 if jsonb_typeof(items)<>'array' or jsonb_array_length(items) not between 1 and 100 then raise exception 'Invalid cart'; end if;
 coupon_input:=upper(trim(coalesce(details->>'coupon','')));
 if coupon_input<>'' then select * into c from coupons where coupons.code=coupon_input for update; if not found then raise exception 'Coupon unavailable'; end if; perform validate_coupon(c.code); end if;
 insert into orders(request_id,customer_name,email,mobile,address,pincode,city,state,total_paise,payment_method,payment_status,status,expires_at) values(rid,details->>'name',details->>'email',details->>'mobile',details->>'address',details->>'pincode',details->>'city',details->>'state',0,method,'unpaid','pending',case when method='prepaid' then now()+interval '30 minutes' end) returning id into oid;
 for it in select * from jsonb_to_recordset(items) as x(id uuid,quantity integer) order by id loop
  select * into p from products where id=it.id and active for update;
  if not found or it.quantity is null or it.quantity not between 1 and 100 or p.stock<it.quantity then raise exception 'Stock unavailable'; end if;
  unit_net:=p.price_paise-case when c.code is not null then (p.price_paise*c.discount_bps)/10000 else 0 end;
  original_subtotal:=original_subtotal+p.price_paise*it.quantity;
  perform set_config('pt.lot_source','order',true);perform set_config('pt.lot_reference',oid::text,true);
  update products set stock=stock-it.quantity where id=p.id;
  perform set_config('pt.lot_source','',true);perform set_config('pt.lot_reference','',true);
  insert into order_items(order_id,product_id,name,sku,quantity,unit_paise,tax_paise,original_unit_paise) values(oid,p.id,p.name,p.sku,it.quantity,unit_net,round(unit_net::numeric*it.quantity*p.gst_bps/(10000+p.gst_bps)),p.price_paise);
  subtotal:=subtotal+unit_net*it.quantity; taxes:=taxes+round(unit_net::numeric*it.quantity*p.gst_bps/(10000+p.gst_bps));
 end loop;
 if c.code is not null and (original_subtotal<c.minimum_paise or original_subtotal=subtotal) then raise exception 'Coupon minimum or discount not met'; end if;
 fee:=case when method='cod' then z.cod_paise else 0 end; total:=subtotal+z.shipping_paise+fee;
 if total<>expected_total or total<=0 then raise exception 'Price changed'; end if;
 update orders set coupon_code=c.code,discount_paise=original_subtotal-subtotal,total_paise=total,subtotal_paise=subtotal,tax_paise=taxes,shipping_paise=z.shipping_paise,cod_paise=fee,status=case when method='cod' then 'confirmed' else 'pending' end,confirmed_at=case when method='cod' then now() end where id=oid;
 if method='cod' then perform confirm_documents(oid); end if;
 return jsonb_build_object('id',oid,'total',total);
end $$;
create or replace function public.review_stock_receipt(who uuid,rid uuid,approve boolean,cost bigint,purchase_tax integer) returns void language plpgsql set search_path=public as $$ declare r stock_receipts%rowtype;p products%rowtype;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into r from stock_receipts where id=rid for update;if not found or r.status<>'pending' then raise exception 'Receipt not pending';end if;
 if approve then
 select * into p from products where id=r.product_id for update;if not found or p.hsn is distinct from r.hsn or p.gst_bps is distinct from r.gst_bps then raise exception 'Product tax classification changed; reject and resubmit';end if;
 insert into stock_receipt_costs values(rid,cost,purchase_tax);
 perform set_config('pt.lot_source','receipt',true);perform set_config('pt.lot_reference',rid::text,true);
 perform adjust_product_stock(r.product_id,r.quantity,'Approved receipt '||rid::text,who);
 perform set_config('pt.lot_source','',true);perform set_config('pt.lot_reference','',true);
 end if;
 update stock_receipts set status=case when approve then 'approved' else 'rejected' end,reviewed_by=who,reviewed_at=now() where id=rid;
 insert into commerce_audit(actor,action,detail) values(who,'stock_receipt_review',jsonb_build_object('receipt',rid,'approved',approve));
end $$;
create or replace function public.release_unpaid_order(oid uuid) returns void language plpgsql set search_path=public as $$
declare o orders%rowtype; i record;
begin select * into o from orders where id=oid for update; if not found or o.status<>'pending' or o.payment_status<>'unpaid' or o.payment_method<>'prepaid' then raise exception 'Not releasable'; end if;
for i in select * from order_items where order_id=oid order by product_id loop
 perform set_config('pt.lot_source','release',true);perform set_config('pt.lot_reference',oid::text,true);
 update products set stock=stock+i.quantity where id=i.product_id;
 perform set_config('pt.lot_source','',true);perform set_config('pt.lot_reference','',true);
 end loop;
update orders set status='cancelled' where id=oid; end $$;

commit;
