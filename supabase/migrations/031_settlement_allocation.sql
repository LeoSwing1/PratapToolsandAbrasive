begin;
-- Allocations link actual ledger evidence to one bank credit; no new sales or money movements.
create table public.bank_settlement_batches(id uuid primary key default gen_random_uuid(),bank_line_id uuid not null unique references bank_statement_lines(id),evidence_reference text not null check(length(evidence_reference) between 3 and 160),approved_by uuid not null references auth.users(id),status text not null default 'ready' check(status in ('ready','matched','review')),error text,created_at timestamptz not null default now(),matched_at timestamptz);
create table public.bank_settlement_allocations(batch_id uuid not null references bank_settlement_batches(id),entry_id uuid not null unique references finance_entries(id),amount_paise bigint not null check(amount_paise>0),primary key(batch_id,entry_id));
do $$ declare t text;begin foreach t in array array['bank_settlement_batches','bank_settlement_allocations'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.approve_settlement_batch(bid uuid,entry_ids uuid[],evidence text,who uuid) returns uuid language plpgsql set search_path=public as $$
declare bank bank_statement_lines%rowtype; n int;total bigint; kinds int; batch uuid;begin
 if not exists(select 1 from admins where user_id=who) or cardinality(entry_ids) not between 2 and 500 or evidence is null or length(trim(evidence)) not between 3 and 160 then raise exception 'Invalid allocation';end if;
 perform pg_advisory_xact_lock(20261208,24);
 select * into bank from bank_statement_lines where id=bid for update;
 if not found or bank.direction<>'credit' or bank.status='matched' or exists(select 1 from bank_settlement_batches where bank_line_id=bid) then raise exception 'Bank credit unavailable';end if;
 select count(*),coalesce(sum(f.amount_paise),0),count(distinct f.kind) into n,total,kinds from finance_entries f where f.id=any(entry_ids) and f.kind in ('cod_remittance','gateway_settlement') and f.recorded_on<=bank.booked_on and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id) and not exists(select 1 from bank_settlement_allocations x where x.entry_id=f.id);
 if n<>cardinality(entry_ids) or total<>bank.amount_paise or kinds<>1 then raise exception 'Allocation must exactly match unused entries of one settlement type';end if;
 insert into bank_settlement_batches(bank_line_id,evidence_reference,approved_by) values(bid,trim(evidence),who) returning id into batch;
 insert into bank_settlement_allocations(batch_id,entry_id,amount_paise) select batch,id,amount_paise from finance_entries where id=any(entry_ids);
 insert into commerce_audit(actor,action,detail) values(who,'settlement_batch_approved',jsonb_build_object('batch',batch,'entry_count',n,'amount_paise',total));return batch;
end $$;
create function public.match_settlement_batches() returns integer language plpgsql set search_path=public as $$
declare b bank_settlement_batches%rowtype;bank bank_statement_lines%rowtype;n int;total bigint;invalid int;done int:=0;begin
 if not pg_try_advisory_xact_lock(20261208,24) then return 0;end if;
 for b in select * from bank_settlement_batches where status='ready' order by created_at,id limit 25 for update skip locked loop
 select * into bank from bank_statement_lines where id=b.bank_line_id for update;
 select count(*),coalesce(sum(a.amount_paise),0),count(*) filter(where f.amount_paise<>a.amount_paise or f.recorded_on>bank.booked_on or f.kind not in ('cod_remittance','gateway_settlement') or exists(select 1 from bank_statement_lines x where x.matched_entry=a.entry_id)) into n,total,invalid from bank_settlement_allocations a join finance_entries f on f.id=a.entry_id where a.batch_id=b.id;
 if bank.status='matched' or bank.direction<>'credit' or n<2 or invalid>0 or total<>bank.amount_paise then update bank_settlement_batches set status='review',error='Allocation evidence changed; inspect before proceeding' where id=b.id;continue;end if;
 update bank_statement_lines set status='matched',last_checked_at=now() where id=bank.id;
 update bank_settlement_batches set status='matched',matched_at=now() where id=b.id;
 insert into commerce_audit(actor,action,detail) values(b.approved_by,'settlement_batch_matched',jsonb_build_object('batch',b.id,'amount_paise',total));done:=done+1;
 end loop;return done;end $$;
-- Keep one-to-one matcher and aggregate matcher mutually exclusive, including reserved evidence.
create or replace function public.match_bank_lines() returns integer language plpgsql set search_path=public as $$
declare b bank_statement_lines%rowtype;candidate uuid;candidates int;matched int:=0;begin
 if not pg_try_advisory_xact_lock(20261208,24) then return 0;end if;
 for b in select * from bank_statement_lines x where x.status<>'matched' and not exists(select 1 from bank_settlement_batches y where y.bank_line_id=x.id) order by last_checked_at,booked_on,id limit 200 for update skip locked loop
 select count(*),min(f.id::text)::uuid into candidates,candidate from finance_entries f where f.reference=b.reference and f.amount_paise=b.amount_paise and f.recorded_on=b.booked_on and ((b.direction='credit' and f.kind in ('cod_remittance','gateway_settlement')) or (b.direction='debit' and f.kind in ('freight','cod_fee','rto_fee','expense','cod_refund'))) and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id) and not exists(select 1 from bank_settlement_allocations x where x.entry_id=f.id);
 if candidates=1 and not exists(select 1 from bank_statement_lines x where x.id<>b.id and x.reference=b.reference and x.amount_paise=b.amount_paise and x.booked_on=b.booked_on and x.direction=b.direction) then update bank_statement_lines set matched_entry=candidate,status='matched',last_checked_at=now() where id=b.id;matched:=matched+1;else update bank_statement_lines set last_checked_at=now(),status=case when candidates>0 then 'ambiguous' else 'unmatched' end where id=b.id;end if;
 end loop;return matched;end $$;
revoke execute on function public.approve_settlement_batch(uuid,uuid[],text,uuid),public.match_settlement_batches() from public,anon,authenticated;
grant execute on function public.approve_settlement_batch(uuid,uuid[],text,uuid),public.match_settlement_batches() to service_role;
commit;
