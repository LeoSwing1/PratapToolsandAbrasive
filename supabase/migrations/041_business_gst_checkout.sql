begin;
alter table public.orders add column gst_recipient jsonb;
create function public.gstin_valid(v text) returns boolean language plpgsql immutable set search_path=public as $$
declare a constant text:='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';i integer;n integer;s integer:=0;begin
 if v is null or v !~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$' then return false;end if;
 for i in 1..14 loop n:=(strpos(a,substr(v,i,1))-1)*(case when i%2=1 then 1 else 2 end);s:=s+n/36+n%36;end loop;return substr(a,(36-s%36)%36+1,1)=right(v,1);end $$;
-- Immutable recipient information attached in the same transaction as stock and order creation.
-- This first implementation supports separate addresses within the same approved state;
-- cross-state bill-to/ship-to requires a separately approved place-of-supply policy.
create function public.place_order_v3(rid uuid,cid uuid,rev uuid,ihash text,details jsonb,method text,expected_total bigint,customer_id uuid,recipient jsonb) returns jsonb language plpgsql set search_path=public as $$
declare r jsonb;oid uuid;old_recipient jsonb;bill billing_destinations%rowtype;ship billing_destinations%rowtype;begin
 if recipient is not null and recipient<>'null'::jsonb then
 if jsonb_typeof(recipient)<>'object' or not gstin_valid(recipient->>'gstin') or length(trim(coalesce(recipient->>'business_name',''))) not between 2 and 200 or length(trim(coalesce(recipient->>'address',''))) not between 8 and 500 or length(trim(coalesce(recipient->>'city',''))) not between 2 and 100 or length(trim(coalesce(recipient->>'state',''))) not between 2 and 100 or coalesce(recipient->>'pincode','') !~ '^[1-9][0-9]{5}$' then raise exception 'Invalid GST recipient';end if;
 if not exists(select 1 from billing_settings where id and approved and fee_policy_approved and gstin_valid(gstin) and left(gstin,2)=state_code) then raise exception 'Billing not approved';end if;
 select * into bill from billing_destinations where pincode=recipient->>'pincode' for share;if not found then raise exception 'Billing destination not approved';end if;
 select * into ship from billing_destinations where pincode=details->>'pincode' for share;if not found then raise exception 'Delivery destination not approved';end if;
 if bill.state_code<>left(recipient->>'gstin',2) or ship.state_code<>bill.state_code or lower(trim(bill.state_name))<>lower(trim(recipient->>'state')) or lower(trim(ship.state_name))<>lower(trim(details->>'state')) then raise exception 'GST destination requires review';end if;
 recipient:=jsonb_build_object('gstin',recipient->>'gstin','business_name',recipient->>'business_name','address',recipient->>'address','city',recipient->>'city','state',recipient->>'state','pincode',recipient->>'pincode','state_code',bill.state_code,'verification','format_and_checksum_only');
 else recipient:=null;end if;
 r:=place_order_v2(rid,cid,rev,ihash,details,method,expected_total,customer_id);oid:=(r->>'id')::uuid;
 select gst_recipient into old_recipient from orders where id=oid for update;
 if old_recipient is not null and old_recipient is distinct from recipient then raise exception 'GST recipient conflict';end if;
 if old_recipient is null and recipient is not null then
 if exists(select 1 from invoices where order_id=oid) then raise exception 'Invoice already issued';end if;
 update orders set gst_recipient=recipient where id=oid;
 end if;return r;end $$;
create function public.guard_gst_recipient() returns trigger language plpgsql set search_path=public as $$ begin if old.gst_recipient is not null and new.gst_recipient is distinct from old.gst_recipient then raise exception 'Historical GST recipient cannot change';end if;return new;end $$;
create trigger gst_recipient_immutable before update of gst_recipient on orders for each row execute function guard_gst_recipient();
-- The existing invoice RPC snapshots the entire order. Prevent manual overrides of a captured business destination.
create function public.guard_gst_invoice() returns trigger language plpgsql set search_path=public as $$ declare r jsonb;begin select gst_recipient into r from orders where id=new.order_id;if r is not null and (new.snapshot->'order'->'gst_recipient' is distinct from r or new.snapshot->>'destination_code' is distinct from r->>'state_code') then raise exception 'Invoice destination differs from approved recipient snapshot';end if;return new;end $$;
create trigger gst_invoice_guard before insert on invoices for each row execute function guard_gst_invoice();
revoke execute on function gstin_valid(text),place_order_v3(uuid,uuid,uuid,text,jsonb,text,bigint,uuid,jsonb),guard_gst_recipient(),guard_gst_invoice() from public,anon,authenticated;
grant execute on function place_order_v3(uuid,uuid,uuid,text,jsonb,text,bigint,uuid,jsonb) to service_role;
commit;
