begin;
alter table carts add column revision uuid not null default gen_random_uuid();
create function rotate_cart_revision() returns trigger language plpgsql set search_path=public as $$ begin if new.items is distinct from old.items then new.revision:=gen_random_uuid(); else new.revision:=old.revision; end if; return new; end $$;
create trigger cart_revision before update of items on carts for each row execute function rotate_cart_revision();
alter table orders add column checkout_cart_id uuid, add column checkout_cart_revision uuid, add column checkout_intent_hash text;
create unique index checkout_cart_revision_unique on orders(checkout_cart_id,checkout_cart_revision) where checkout_cart_id is not null;
-- One transaction: lock cart, replay existing identical intent, reserve stock, attach user, clear COD cart or queue gateway setup.
create function place_order_v2(rid uuid,cid uuid,rev uuid,ihash text,details jsonb,method text,expected_total bigint,customer_id uuid) returns jsonb language plpgsql set search_path=public as $$
declare c carts%rowtype; old_order orders%rowtype; result jsonb; oid uuid; begin
 if ihash !~ '^[a-f0-9]{64}$' then raise exception 'Invalid intent'; end if;
 select * into c from carts where id=cid for update;
 if not found then raise exception 'Cart unavailable'; end if;
 select * into old_order from orders where request_id=rid;
 if found then
  if old_order.checkout_cart_id is distinct from cid or old_order.checkout_cart_revision is distinct from rev or old_order.checkout_intent_hash is distinct from ihash then raise exception 'Request conflict'; end if;
  return jsonb_build_object('id',old_order.id,'total',old_order.total_paise);
 end if;
 select * into old_order from orders where checkout_cart_id=cid and checkout_cart_revision=rev;
 if found then
  if old_order.checkout_intent_hash is distinct from ihash then raise exception 'Checkout attempt already exists'; end if;
  return jsonb_build_object('id',old_order.id,'total',old_order.total_paise);
 end if;
 if c.revision<>rev then raise exception 'Cart changed'; end if;
 result:=place_order(rid,details,c.items,method,expected_total);oid:=(result->>'id')::uuid;
 update orders set checkout_cart_id=cid,checkout_cart_revision=rev,checkout_intent_hash=ihash,customer_user_id=customer_id where id=oid;
 if method='cod' then update carts set items='[]'::jsonb,updated_at=now() where id=cid and revision=rev;
 else insert into jobs(order_id,kind,status) values(oid,'gateway_setup','ready') on conflict do nothing;
 end if;
 return result;
end $$;
-- Clear only the exact purchased cart revision, not items added while payment was pending.
-- After capture, use a durable job to avoid reversing lock order (checkout holds cart then order).
create function queue_paid_cart_cleanup() returns trigger language plpgsql set search_path=public as $$ begin
 if new.payment_method='prepaid' and new.payment_status='paid' and old.payment_status is distinct from new.payment_status and new.checkout_cart_id is not null then insert into jobs(order_id,kind,status) values(new.id,'cart_cleanup','ready') on conflict do nothing; end if; return new;
end $$;
create trigger paid_cart_cleanup after update of payment_status on orders for each row execute function queue_paid_cart_cleanup();
create function clean_paid_cart(oid uuid) returns boolean language plpgsql set search_path=public as $$
declare o orders%rowtype; begin
 select * into o from orders where id=oid;
 if not found or o.payment_method<>'prepaid' or o.payment_status<>'paid' or o.checkout_cart_id is null then return false; end if;
 update carts set items='[]'::jsonb,updated_at=now() where id=o.checkout_cart_id and revision=o.checkout_cart_revision;
 update jobs set status='done',updated_at=now(),error=null where order_id=oid and kind='cart_cleanup';return true;
end $$;
revoke execute on function rotate_cart_revision(),place_order_v2(uuid,uuid,uuid,text,jsonb,text,bigint,uuid),queue_paid_cart_cleanup(),clean_paid_cart(uuid) from public,anon,authenticated;
grant execute on function place_order_v2(uuid,uuid,uuid,text,jsonb,text,bigint,uuid),clean_paid_cart(uuid) to service_role;
commit;
