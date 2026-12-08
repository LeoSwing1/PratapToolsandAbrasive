begin;
create table public.coupons(code text primary key check(code ~ '^[A-Z0-9][A-Z0-9_-]{2,31}$'), discount_bps integer not null check(discount_bps between 100 and 9000), minimum_paise bigint not null default 0 check(minimum_paise>=0), max_uses integer check(max_uses>0), starts_at timestamptz not null, ends_at timestamptz not null, enabled boolean not null default false, check(ends_at>starts_at));
alter table public.orders add column coupon_code text references public.coupons(code), add column discount_paise bigint not null default 0 check(discount_paise>=0);
alter table public.order_items add column original_unit_paise bigint check(original_unit_paise>=unit_paise);
create index coupon_uses_idx on public.orders(coupon_code) where status<>'cancelled';
alter table public.coupons enable row level security;
revoke all on public.coupons from public,anon,authenticated;
grant select,insert,update on public.coupons to service_role;
create function public.validate_coupon(coupon_input text) returns integer language plpgsql set search_path=public as $$
declare c coupons%rowtype; begin
 select * into c from coupons where code=coupon_input;
 if not found or not c.enabled or now()<c.starts_at or now()>=c.ends_at or (c.max_uses is not null and (select count(*) from orders where coupon_code=c.code and status<>'cancelled')>=c.max_uses) then raise exception 'Coupon unavailable'; end if;
 return c.discount_bps;
end $$;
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
  update products set stock=stock-it.quantity where id=p.id;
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
revoke execute on function public.validate_coupon(text),public.place_order(uuid,jsonb,jsonb,text,bigint) from public,anon,authenticated;
grant execute on function public.validate_coupon(text),public.place_order(uuid,jsonb,jsonb,text,bigint) to service_role;
commit;
