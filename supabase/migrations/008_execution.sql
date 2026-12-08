begin;
-- Gross fees already charged at checkout. Never infer GST rates from a product.
alter table billing_settings add column fee_policy_approved boolean not null default false,
 add column shipping_gst_bps integer check(shipping_gst_bps between 0 and 10000),
 add column cod_gst_bps integer check(cod_gst_bps between 0 and 10000),
 add column shipping_sac text check(shipping_sac ~ '^[0-9]{4,8}$'),
 add column cod_sac text check(cod_sac ~ '^[0-9]{4,8}$');
alter table orders add column fee_tax_snapshot jsonb;
alter table billing_settings add constraint approved_fee_policy_complete check(not fee_policy_approved or (approved and shipping_gst_bps is not null and cod_gst_bps is not null and shipping_sac is not null and cod_sac is not null));
create function pause_unapproved_checkout() returns trigger language plpgsql set search_path=public as $$ begin
 if not new.approved or not new.fee_policy_approved then update commerce_settings set enabled=false,pricing_approved=false,prepaid_enabled=false where id; end if; return new;
end $$;
create trigger pause_unapproved_billing after update on billing_settings for each row execute function pause_unapproved_checkout();
create function snapshot_order_fees() returns trigger language plpgsql set search_path=public as $$
declare b billing_settings%rowtype; begin
 if old.shipping_paise is null and old.cod_paise is null and new.shipping_paise is not null and new.cod_paise is not null then
  select * into b from billing_settings where id;
  if b.approved and b.fee_policy_approved then
   new.fee_tax_snapshot:=jsonb_build_object('shipping_bps',b.shipping_gst_bps,'cod_bps',b.cod_gst_bps,'shipping_sac',b.shipping_sac,'cod_sac',b.cod_sac);
  end if;
 end if; return new;
end $$;
create trigger order_fee_snapshot before update of shipping_paise,cod_paise on orders for each row execute function snapshot_order_fees();
create or replace function issue_invoice(oid uuid,destination_code text) returns text language plpgsql set search_path=public as $$
declare o orders%rowtype; b billing_settings%rowtype; n integer; period text; inv text; d date; lines jsonb; fees jsonb:='[]'::jsonb; rate integer; sac text; gross bigint; k text; tax bigint; begin
 select * into o from orders where id=oid for update;
 if not found or o.status<>'confirmed' or (o.payment_method='prepaid' and o.payment_status<>'paid') then raise exception 'Order not confirmed'; end if;
 select number into inv from invoices where order_id=oid; if found then return inv; end if;
 select * into b from billing_settings where id;
 if not b.approved or b.gstin !~ '^[0-9A-Z]{15}$' or b.state_code !~ '^[0-9]{2}$' or left(b.gstin,2)<>b.state_code or b.seller_name='' or b.seller_address='' or b.prefix !~ '^[A-Z0-9]{1,4}$' or destination_code !~ '^[0-9]{2}$' then raise exception 'Billing settings not approved'; end if;
 if o.shipping_paise is null or o.cod_paise is null or o.subtotal_paise is null or o.tax_paise is null then raise exception 'Missing historical totals'; end if;
 if exists(select 1 from order_items where order_id=oid and (hsn is null or hsn !~ '^[0-9]{4,8}$' or gst_bps_snapshot is null or tax_paise<>round(unit_paise::numeric*quantity*gst_bps_snapshot/(10000+gst_bps_snapshot)))) then raise exception 'Missing or inconsistent historical tax data'; end if;
 if (select coalesce(sum(unit_paise*quantity),0) from order_items where order_id=oid)<>o.subtotal_paise or (select coalesce(sum(tax_paise),0) from order_items where order_id=oid)<>o.tax_paise or o.subtotal_paise+o.shipping_paise+o.cod_paise<>o.total_paise then raise exception 'Totals do not reconcile'; end if;
 foreach k in array array['shipping','cod'] loop
  gross:=case when k='shipping' then o.shipping_paise else o.cod_paise end;
  if gross<>0 then
   rate:=(o.fee_tax_snapshot->>(k||'_bps'))::integer; sac:=o.fee_tax_snapshot->>(k||'_sac');
   if rate is null or rate not between 0 and 10000 or sac is null or sac !~ '^[0-9]{4,8}$' then raise exception 'Approved historical fee tax policy missing'; end if;
   tax:=round(gross::numeric*rate/(10000+rate));
   fees:=fees||jsonb_build_array(jsonb_build_object('kind',k,'sac',sac,'gross_paise',gross,'gst_bps',rate,'tax_paise',tax));
  end if;
 end loop;
 select jsonb_agg(to_jsonb(i) order by i.id) into lines from order_items i where order_id=oid; if lines is null then raise exception 'No items'; end if;
 d:=(now() at time zone 'Asia/Kolkata')::date; period:=to_char(case when extract(month from d)<4 then d-interval '1 year' else d::timestamp end,'YY');
 insert into invoice_counters values(period,1) on conflict on constraint invoice_counters_pkey do update set last_number=invoice_counters.last_number+1 returning last_number into n;
 if n>999999 then raise exception 'Invoice series exhausted'; end if;
 inv:=b.prefix||'/'||period||'/'||lpad(n::text,6,'0');
 insert into invoices(order_id,number,snapshot) values(oid,inv,jsonb_build_object('seller',to_jsonb(b),'order',to_jsonb(o),'items',lines,'destination_code',destination_code,'fees',fees));
 insert into print_jobs(order_id,kind) values(oid,'invoice') on conflict do nothing;
 update jobs set status='done',error=null,updated_at=now() where order_id=oid and kind='invoice'; return inv;
end $$;
-- Station claim is atomic; ambiguous submissions require physical inspection, not a retry.
alter table print_jobs add column claim_token uuid, add column station text, add column claimed_at timestamptz, add column acknowledged_at timestamptz, add column error text;
-- Do not automatically print historical backlog when a station is first activated.
alter table print_jobs add column auto_eligible boolean not null default false;
alter table print_jobs alter column auto_eligible set default true;
create index print_ready_idx on print_jobs(created_at,id) where status='ready' and auto_eligible;
create function claim_print_job(station_name text) returns setof print_jobs language plpgsql set search_path=public as $$ begin
 update print_jobs set status='review',error='Station acknowledgement missing; inspect printer before requeue' where status='claimed' and claimed_at<now()-interval '15 minutes';
 return query update print_jobs p set status='claimed',station=station_name,claim_token=gen_random_uuid(),claimed_at=now(),error=null where p.id=(select q.id from print_jobs q where q.status='ready' and q.auto_eligible and (q.kind='invoice' and exists(select 1 from invoices i where i.order_id=q.order_id) or q.kind='label' and exists(select 1 from shipments s where s.order_id=q.order_id and s.awb is not null and s.label_url is not null)) order by q.created_at,q.id for update skip locked limit 1) returning p.*;
end $$;
create function ack_print_job(jid bigint,tok uuid,station_name text,outcome text,reason text) returns boolean language plpgsql set search_path=public as $$ begin
 if outcome not in ('submitted','review') then raise exception 'Invalid outcome'; end if;
 update print_jobs set status=outcome,acknowledged_at=now(),error=case when outcome='review' then left(reason,200) else null end where id=jid and claim_token=tok and station=station_name and status='claimed';
 if found then return true; end if;
 return exists(select 1 from print_jobs where id=jid and claim_token=tok and station=station_name and status=outcome);
end $$;
create function requeue_print_job(jid bigint,actor_id uuid) returns boolean language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=actor_id) then raise exception 'Unauthorized'; end if;
 update print_jobs set status='ready',auto_eligible=true,claim_token=null,station=null,claimed_at=null,acknowledged_at=null,error=null where id=jid and (status='review' or (status='ready' and not auto_eligible));
 if not found then return false; end if;
 insert into automation_audit(actor,action) values(actor_id,'Print queue released after operator inspection: '||jid);return true;
end $$;
-- Customer invoice event: queued only after actual invoice issuance.
create function enqueue_customer_invoice() returns trigger language plpgsql set search_path=public as $$ begin
 insert into jobs(order_id,kind,status) values(new.order_id,'invoice_email','ready') on conflict do nothing; return new;
end $$;
create trigger customer_invoice_email after insert on invoices for each row execute function enqueue_customer_invoice();
revoke execute on function pause_unapproved_checkout(),snapshot_order_fees(),requeue_print_job(bigint,uuid),claim_print_job(text),ack_print_job(bigint,uuid,text,text,text),enqueue_customer_invoice() from public,anon,authenticated;
grant execute on function requeue_print_job(bigint,uuid),claim_print_job(text),ack_print_job(bigint,uuid,text,text,text) to service_role;
commit;
