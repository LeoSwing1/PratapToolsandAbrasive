begin;
create table public.bank_statement_lines(id uuid primary key default gen_random_uuid(),bank_account text not null check(length(bank_account) between 1 and 80),reference text not null check(length(reference) between 3 and 160),booked_on date not null,amount_paise bigint not null check(amount_paise between 1 and 100000000000),direction text not null check(direction in ('credit','debit')),matched_entry uuid unique references public.finance_entries(id),status text not null default 'unmatched' check(status in ('unmatched','ambiguous','matched')),created_at timestamptz not null default now(),last_checked_at timestamptz not null default '1970-01-01',unique(bank_account,reference));
alter table public.bank_statement_lines enable row level security;
revoke all on public.bank_statement_lines from public,anon,authenticated;
grant select,insert,update on public.bank_statement_lines to service_role;
create function public.import_bank_lines(lines jsonb,who uuid) returns integer language plpgsql set search_path=public as $$
declare r record; existing bank_statement_lines%rowtype; count_added integer:=0; begin
 if not exists(select 1 from admins where user_id=who) or jsonb_typeof(lines)<>'array' or jsonb_array_length(lines) not between 1 and 500 then raise exception 'Invalid import'; end if;
 for r in select * from jsonb_to_recordset(lines) as x(bank_account text,reference text,booked_on date,amount_paise bigint,direction text) order by bank_account,reference loop
  if r.booked_on>(now() at time zone 'Asia/Kolkata')::date then raise exception 'Future bank entry'; end if;
  insert into bank_statement_lines(bank_account,reference,booked_on,amount_paise,direction) values(r.bank_account,r.reference,r.booked_on,r.amount_paise,r.direction) on conflict(bank_account,reference) do nothing;
  if found then count_added:=count_added+1; else
   select * into existing from bank_statement_lines where bank_account=r.bank_account and reference=r.reference;
   if (existing.booked_on,existing.amount_paise,existing.direction) is distinct from (r.booked_on,r.amount_paise,r.direction) then raise exception 'Statement reference conflict'; end if;
  end if;
 end loop;
 insert into commerce_audit(actor,action,detail) values(who,'bank_statement_import',jsonb_build_object('new_rows',count_added)); return count_added;
end $$;
-- Exact one-to-one reconciliation only. Neither a bank line nor a matched ledger entry can be reused.
-- Keep aggregate payouts and ambiguous references in review. No new sales, remittances or expenses are inferred.
create function public.match_bank_lines() returns integer language plpgsql set search_path=public as $$
declare b bank_statement_lines%rowtype; candidate uuid; candidates integer; matched integer:=0; begin
 if not pg_try_advisory_xact_lock(20261208,24) then return 0; end if;
 for b in select * from bank_statement_lines where status<>'matched' order by last_checked_at,booked_on,id limit 200 for update skip locked loop
  select count(*),min(f.id::text)::uuid into candidates,candidate from finance_entries f
   where f.reference=b.reference and f.amount_paise=b.amount_paise and f.recorded_on=b.booked_on
   and ((b.direction='credit' and f.kind in ('cod_remittance','gateway_settlement')) or (b.direction='debit' and f.kind in ('freight','cod_fee','rto_fee','expense','cod_refund')))
   and not exists(select 1 from bank_statement_lines x where x.matched_entry=f.id);
  if candidates=1 and not exists(select 1 from bank_statement_lines x where x.id<>b.id and x.reference=b.reference and x.amount_paise=b.amount_paise and x.booked_on=b.booked_on and x.direction=b.direction) then
   update bank_statement_lines set matched_entry=candidate,status='matched',last_checked_at=now() where id=b.id; matched:=matched+1;
  else update bank_statement_lines set last_checked_at=now(),status=case when candidates>0 then 'ambiguous' else 'unmatched' end where id=b.id; end if;
 end loop; return matched;
end $$;
revoke execute on function public.import_bank_lines(jsonb,uuid),public.match_bank_lines() from public,anon,authenticated;
grant execute on function public.import_bank_lines(jsonb,uuid),public.match_bank_lines() to service_role;
commit;
