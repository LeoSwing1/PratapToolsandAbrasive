begin;
-- Preserve batch identity and immutable audit evidence; replace only unresolved allocations.
create function public.revise_settlement_batch(batch uuid,entry_ids uuid[],evidence text,who uuid) returns void language plpgsql set search_path=public as $$
declare b bank_settlement_batches%rowtype; bank bank_statement_lines%rowtype; n int; total bigint; kinds int; previous jsonb; begin
 if not exists(select 1 from admins where user_id=who) or entry_ids is null or cardinality(entry_ids) not between 2 and 500 or evidence is null or length(trim(evidence)) not between 3 and 160 then raise exception 'Invalid allocation';end if;
 perform pg_advisory_xact_lock(20261208,24);
 select * into b from bank_settlement_batches where id=batch for update;
 if not found or b.status<>'review' then raise exception 'Only unresolved review batches may be corrected';end if;
 select * into bank from bank_statement_lines where id=b.bank_line_id for update;
 if not found or bank.status='matched' or bank.direction<>'credit' then raise exception 'Bank credit unavailable';end if;
 select count(*),coalesce(sum(f.amount_paise),0),count(distinct f.kind) into n,total,kinds from finance_entries f where f.id=any(entry_ids) and f.kind in ('cod_remittance','gateway_settlement') and f.recorded_on<=bank.booked_on and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id) and not exists(select 1 from bank_settlement_allocations x where x.entry_id=f.id and x.batch_id<>batch);
 if n<>cardinality(entry_ids) or total<>bank.amount_paise or kinds<>1 then raise exception 'Allocation must exactly match unused entries of one settlement type';end if;
 select coalesce(jsonb_agg(to_jsonb(a)),'[]'::jsonb) into previous from bank_settlement_allocations a where a.batch_id=batch;
 insert into commerce_audit(actor,action,detail) values(who,'settlement_batch_revised',jsonb_build_object('batch',batch,'previous_evidence',b.evidence_reference,'previous_allocations',previous,'new_evidence',trim(evidence),'new_entries',to_jsonb(entry_ids)));
 delete from bank_settlement_allocations where batch_id=batch;
 insert into bank_settlement_allocations(batch_id,entry_id,amount_paise) select batch,id,amount_paise from finance_entries where id=any(entry_ids);
 update bank_settlement_batches set evidence_reference=trim(evidence),approved_by=who,status='ready',error=null where id=batch;
end $$;
grant delete on public.bank_settlement_allocations to service_role;
revoke execute on function public.revise_settlement_batch(uuid,uuid[],text,uuid) from public,anon,authenticated;
grant execute on function public.revise_settlement_batch(uuid,uuid[],text,uuid) to service_role;
commit;
