begin;
-- Private merchant profile; billing_settings remains the sole statutory invoice configuration.
create table public.merchant_profile(
 id boolean primary key default true check(id),
 legal_name text not null check(length(trim(legal_name)) between 2 and 200),
 trade_name text not null check(length(trim(trade_name)) between 2 and 200),
 registered_address text not null check(length(trim(registered_address)) between 8 and 500),
 gstin text not null check(public.gstin_valid(gstin)),
 state_code text not null check(state_code ~ '^[0-9]{2}$' and left(gstin,2)=state_code),
 pan_recorded_name text check(pan_recorded_name is null or length(trim(pan_recorded_name)) between 2 and 200),
 consistency_reported boolean not null default false,
 surname_review_acknowledged boolean not null default false,
 updated_by uuid not null references auth.users(id),updated_at timestamptz not null default now()
);
create table public.merchant_provider_review(
 provider text primary key check(provider in ('cashfree','shiprocket')),
 status text not null check(status in ('not_submitted','pending','provider_approval_reported','action_required')),
 evidence_reference text check(evidence_reference is null or length(trim(evidence_reference)) between 3 and 200),
 updated_by uuid not null references auth.users(id),updated_at timestamptz not null default now(),
 check(status <> 'provider_approval_reported' or evidence_reference is not null)
);
create table public.merchant_review_audit(id bigint generated always as identity primary key, actor uuid not null references auth.users(id), event text not null, detail jsonb not null default '{}'::jsonb, created_at timestamptz not null default now());
do $$ declare t text; begin foreach t in array array['merchant_profile','merchant_provider_review','merchant_review_audit'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on table public.%I from public,anon,authenticated',t);execute format('grant select,insert,update on table public.%I to service_role',t);end loop;end $$;
grant usage,select on sequence public.merchant_review_audit_id_seq to service_role;
create function public.save_merchant_profile(who uuid,legal text,trade text,address text,tax_id text,region text,pan_name text,reported boolean,acknowledged boolean,stage_billing boolean) returns text language plpgsql set search_path=public as $$
declare b billing_settings%rowtype; changed boolean; begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Owner required';end if;
 if not gstin_valid(tax_id) or region is null or left(tax_id,2)<>region then raise exception 'Invalid GST identity';end if;
 if stage_billing then
  select * into b from billing_settings where id for update;if not found then raise exception 'Billing settings unavailable';end if;
  changed:=(b.seller_name,b.seller_address,b.gstin,b.state_code) is distinct from (trim(legal),trim(address),tax_id,region);
  if changed and (b.approved or b.fee_policy_approved) then raise exception 'Approved billing differs; use existing owner billing amendment procedure';end if;
  if changed then update billing_settings set seller_name=trim(legal),seller_address=trim(address),gstin=tax_id,state_code=region,approved=false,fee_policy_approved=false where id;end if;
 end if;
 insert into merchant_profile(id,legal_name,trade_name,registered_address,gstin,state_code,pan_recorded_name,consistency_reported,surname_review_acknowledged,updated_by) values(true,trim(legal),trim(trade),trim(address),tax_id,region,nullif(trim(pan_name),''),reported,acknowledged,who)
 on conflict(id) do update set legal_name=excluded.legal_name,trade_name=excluded.trade_name,registered_address=excluded.registered_address,gstin=excluded.gstin,state_code=excluded.state_code,pan_recorded_name=excluded.pan_recorded_name,consistency_reported=excluded.consistency_reported,surname_review_acknowledged=excluded.surname_review_acknowledged,updated_by=who,updated_at=now();
 insert into merchant_review_audit(actor,event,detail) values(who,'profile_saved',jsonb_build_object('billing_stage_requested',stage_billing,'identity_consistency_reported',reported,'surname_review_acknowledged',acknowledged));
 return case when stage_billing then 'billing_staged_or_unchanged' else 'profile_saved' end;
end $$;
create function public.record_merchant_provider_review(who uuid,p text,s text,ref text) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Owner required';end if;
 insert into merchant_provider_review(provider,status,evidence_reference,updated_by) values(p,s,nullif(trim(ref),''),who) on conflict(provider) do update set status=excluded.status,evidence_reference=excluded.evidence_reference,updated_by=who,updated_at=now();
 insert into merchant_review_audit(actor,event,detail) values(who,'provider_review_recorded',jsonb_build_object('provider',p,'status',s));
end $$;
revoke all on function public.save_merchant_profile(uuid,text,text,text,text,text,text,boolean,boolean,boolean), public.record_merchant_provider_review(uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.save_merchant_profile(uuid,text,text,text,text,text,text,boolean,boolean,boolean),public.record_merchant_provider_review(uuid,text,text,text) to service_role;
commit;
