begin;
-- Restricted first release: exact full original product line, inspected return, confirmed prepaid refund.
create table public.credit_notes(id uuid primary key default gen_random_uuid(),return_id uuid not null unique references return_requests(id),order_id uuid not null references invoices(order_id),item_id uuid not null unique references order_items(id),refund_job_id uuid not null unique references refund_jobs(id),status text not null default 'draft' check(status in ('draft','issued')),number text unique,issued_at timestamptz,approved_by uuid references auth.users(id),approval_reference text,snapshot jsonb not null,created_at timestamptz not null default now(),check((status='draft' and number is null and issued_at is null) or (status='issued' and number is not null and issued_at is not null and approved_by is not null)));
create table public.credit_note_counters(period text primary key,last_number int not null check(last_number between 1 and 999999));
create index credit_notes_order on public.credit_notes(order_id);
do $$ declare t text;begin foreach t in array array['credit_notes','credit_note_counters'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on public.%I to service_role',t);end loop;end $$;
create function public.prepare_credit_notes() returns integer language plpgsql set search_path=public as $$
declare r record;line jsonb;gross bigint;tax bigint;count_added int:=0;begin
 if not pg_try_advisory_xact_lock(20261208,32) then return 0;end if;
 for r in select rr.id as rid,rr.order_id,rr.item_id,rr.quantity,rr.inspected_at,j.id as jid,j.amount_paise,j.provider_id,iv.number,iv.issued_at,iv.snapshot from return_requests rr join refund_jobs j on j.return_id=rr.id join invoices iv on iv.order_id=rr.order_id join order_items i on i.id=rr.item_id where rr.status in ('inspected','closed') and rr.inspected_at is not null and j.status='processed' and j.provider_id is not null and rr.quantity=i.quantity and j.amount_paise=i.quantity*i.unit_paise and exists(select 1 from jsonb_array_elements(iv.snapshot->'items') x where x->>'id'=rr.item_id::text and x->>'hsn' is not null and x->>'tax_paise' is not null) and not exists(select 1 from credit_notes c where c.item_id=rr.item_id) order by rr.inspected_at,rr.id limit 50 loop
 select x into line from jsonb_array_elements(r.snapshot->'items') x where x->>'id'=r.item_id::text;
 if line is null or line->>'hsn' is null or line->>'tax_paise' is null then continue;end if;
 gross:=(line->>'quantity')::bigint*(line->>'unit_paise')::bigint;tax:=(line->>'tax_paise')::bigint;
 if gross<>r.amount_paise or tax<0 or tax>gross or (line->>'quantity')::int<>r.quantity then continue;end if;
 insert into credit_notes(return_id,order_id,item_id,refund_job_id,snapshot) values(r.rid,r.order_id,r.item_id,r.jid,jsonb_build_object('invoice_number',r.number,'invoice_issued_at',r.issued_at,'seller',r.snapshot->'seller','order',r.snapshot->'order','destination_code',r.snapshot->'destination_code','line',line,'gross_paise',gross,'tax_paise',tax,'refund_reference',r.provider_id,'reason','Returned goods')) on conflict do nothing;
 if found then count_added:=count_added+1;end if;
 end loop;return count_added;end $$;
create function public.issue_credit_note(cid uuid,who uuid,approval text) returns text language plpgsql set search_path=public as $$
declare c credit_notes%rowtype;r refund_jobs%rowtype;day date;invoice_day date;fy int;period text;n int;num text;begin
 if not exists(select 1 from admins where user_id=who) or approval is null or length(trim(approval)) not between 3 and 160 then raise exception 'Tax approval required';end if;
 select * into c from credit_notes where id=cid for update;if not found then raise exception 'Credit note missing';end if;if c.status='issued' then return c.number;end if;
 select * into r from refund_jobs where id=c.refund_job_id for update;
 if not found or r.status<>'processed' or r.provider_id is distinct from (c.snapshot->>'refund_reference') or r.amount_paise<>(c.snapshot->>'gross_paise')::bigint then raise exception 'Refund evidence changed';end if;
 day:=(now() at time zone 'Asia/Kolkata')::date;invoice_day:=((c.snapshot->>'invoice_issued_at')::timestamptz at time zone 'Asia/Kolkata')::date;
 fy:=extract(year from invoice_day)::int-case when extract(month from invoice_day)<4 then 1 else 0 end;
 -- Conservative statutory date gate; approval also attests annual return has not closed and tax treatment is valid.
 if day>make_date(fy+1,11,30) then raise exception 'Tax credit note timing requires separate accounting review';end if;
 period:=to_char(case when extract(month from day)<4 then day-interval '1 year' else day::timestamp end,'YY');
 insert into credit_note_counters values(period,1) on conflict on constraint credit_note_counters_pkey do update set last_number=credit_note_counters.last_number+1 returning last_number into n;
 num:='CN/'||period||'/'||lpad(n::text,6,'0');
 update credit_notes set status='issued',number=num,issued_at=now(),approved_by=who,approval_reference=trim(approval) where id=cid;
 insert into commerce_audit(actor,order_id,action,detail) values(who,c.order_id,'credit_note_issued',jsonb_build_object('id',cid,'number',num,'approval_reference',trim(approval)));return num;
end $$;
revoke execute on function public.prepare_credit_notes(),public.issue_credit_note(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.prepare_credit_notes(),public.issue_credit_note(uuid,uuid,text) to service_role;
commit;
