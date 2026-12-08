begin;
-- An order line may have multiple separately inspected returns. Each return/refund is unique.
alter table public.credit_notes drop constraint credit_notes_item_id_key;
create index credit_notes_item_idx on public.credit_notes(item_id);
create or replace function public.prepare_credit_notes() returns integer language plpgsql set search_path=public as $$
declare r record; line jsonb; original_gross bigint; original_tax bigint; gross bigint; tax bigint; prior_gross bigint; prior_tax bigint; prior_qty bigint; prior_cgst bigint; next_tax bigint; cgst bigint; count_added int:=0; same_state boolean; begin
 if not pg_try_advisory_xact_lock(20261208,32) then return 0;end if;
 for r in select rr.id as rid,rr.order_id,rr.item_id,rr.quantity,rr.inspected_at,j.id as jid,j.amount_paise,j.provider_id,iv.number,iv.issued_at,iv.snapshot from return_requests rr join refund_jobs j on j.return_id=rr.id join invoices iv on iv.order_id=rr.order_id join orders o on o.id=rr.order_id join order_items i on i.id=rr.item_id and i.order_id=rr.order_id where rr.status in ('inspected','closed') and rr.inspected_at is not null and o.payment_method='prepaid' and j.status='processed' and j.order_id=rr.order_id and j.provider_id is not null and j.amount_paise=i.unit_paise::bigint*rr.quantity and not exists(select 1 from credit_notes c where c.return_id=rr.id) and exists(select 1 from jsonb_array_elements(iv.snapshot->'items') x where x->>'id'=rr.item_id::text and x->>'hsn' is not null and x->>'tax_paise' is not null) order by rr.inspected_at,rr.id limit 50 loop
 select x into line from jsonb_array_elements(r.snapshot->'items') x where x->>'id'=r.item_id::text;
 if line is null or line->>'hsn' is null or line->>'tax_paise' is null then continue;end if;
 original_gross:=(line->>'quantity')::bigint*(line->>'unit_paise')::bigint; original_tax:=(line->>'tax_paise')::bigint;
 gross:=r.quantity::bigint*(line->>'unit_paise')::bigint;
 if original_gross<=0 or gross<=0 or gross<>r.amount_paise or original_tax<0 or original_tax>original_gross or r.quantity>(line->>'quantity')::int then continue;end if;
 same_state:=r.snapshot->'seller'->>'state_code'=r.snapshot->>'destination_code';
 select coalesce(sum((snapshot->>'gross_paise')::bigint),0),coalesce(sum((snapshot->>'tax_paise')::bigint),0),coalesce(sum((snapshot->'line'->>'quantity')::bigint),0),coalesce(sum(coalesce((snapshot->>'cgst_paise')::bigint,(snapshot->>'tax_paise')::bigint/2)),0) into prior_gross,prior_tax,prior_qty,prior_cgst from credit_notes where item_id=r.item_id;
 if prior_gross+gross>original_gross or prior_qty+r.quantity>(line->>'quantity')::int then continue;end if;
 next_tax:=round(original_tax::numeric*(prior_gross+gross)/original_gross)::bigint;
 tax:=next_tax-prior_tax;
 cgst:=case when same_state then next_tax/2-prior_cgst else 0 end;
 if tax<0 or tax>gross or cgst<0 or cgst>tax then continue;end if;
 insert into credit_notes(return_id,order_id,item_id,refund_job_id,snapshot) values(r.rid,r.order_id,r.item_id,r.jid,jsonb_build_object('invoice_number',r.number,'invoice_issued_at',r.issued_at,'seller',r.snapshot->'seller','order',r.snapshot->'order','destination_code',r.snapshot->'destination_code','line',jsonb_set(line,'{quantity}',to_jsonb(r.quantity)),'gross_paise',gross,'tax_paise',tax,'cgst_paise',cgst,'sgst_paise',case when same_state then tax-cgst else 0 end,'igst_paise',case when same_state then 0 else tax end,'original_quantity',(line->>'quantity')::int,'original_gross_paise',original_gross,'original_tax_paise',original_tax,'refund_reference',r.provider_id,'reason','Returned goods')) on conflict do nothing;
 if found then count_added:=count_added+1;end if;
 end loop;return count_added;end $$;
revoke execute on function public.prepare_credit_notes() from public,anon,authenticated;
grant execute on function public.prepare_credit_notes() to service_role;
commit;
