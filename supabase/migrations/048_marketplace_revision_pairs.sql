begin;
-- Published settings remain authoritative in the existing singleton. Revisions are private evidence.
create table public.marketplace_revisions(
 id uuid primary key default gen_random_uuid(), settings jsonb not null check(jsonb_typeof(settings)='object' and octet_length(settings::text)<=4096),
 base_settings jsonb not null check(jsonb_typeof(base_settings)='object' and octet_length(base_settings::text)<=4096),
 action text not null check(action in ('baseline','draft','published','restored')),
 actor uuid references auth.users(id) on delete set null, source_id uuid references public.marketplace_revisions(id),
 created_at timestamptz not null default clock_timestamp());
alter table public.marketplace_revisions enable row level security;
revoke all on public.marketplace_revisions from public,anon,authenticated;
grant select,insert on public.marketplace_revisions to service_role;
insert into public.marketplace_revisions(settings,base_settings,action) select settings,settings,'baseline' from public.marketplace_settings where id;
create function public.marketplace_revision_write(who uuid, action_name text, proposed jsonb, expected jsonb, source uuid default null) returns uuid language plpgsql set search_path=public,pg_temp as $$
declare current_settings jsonb; candidate jsonb; previous marketplace_revisions%rowtype; new_id uuid;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if action_name not in ('draft','published','restored','publish_draft') or action_name is null then raise exception 'Invalid revision action'; end if;
 select settings into current_settings from marketplace_settings where id for update;
 if not found or current_settings is distinct from expected then raise exception 'Published settings changed; reload the studio'; end if;
 if action_name in ('restored','publish_draft') then
  select * into previous from marketplace_revisions where id=source;
  if not found or (action_name='publish_draft' and previous.action<>'draft') or (action_name='restored' and previous.action='draft') then raise exception 'Invalid source revision'; end if;
  if action_name='publish_draft' and previous.base_settings is distinct from current_settings then raise exception 'Draft is stale; review settings and save a new draft'; end if;
  candidate:=previous.settings;
 else candidate:=proposed; end if;
 if candidate is null or jsonb_typeof(candidate)<>'object' or octet_length(candidate::text)>4096 then raise exception 'Invalid settings'; end if;
 if action_name<>'draft' then update marketplace_settings set settings=candidate where id; end if;
 insert into marketplace_revisions(settings,base_settings,action,actor,source_id) values(candidate,current_settings,case when action_name='publish_draft' then 'published' else action_name end,who,source) returning id into new_id;
 return new_id;
end $$;
revoke execute on function public.marketplace_revision_write(uuid,text,jsonb,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.marketplace_revision_write(uuid,text,jsonb,jsonb,uuid) to service_role;
-- Co-purchase evidence, not compatibility. Only delivered, eligible, non-returned product pairs.
-- Keep scans bounded to recent eligible orders and suppress pairs observed in fewer than three orders.
create function public.marketplace_pairs() returns jsonb language sql stable set search_path=public as $$
 with eligible as (
  select o.id from orders o join shipments s on s.order_id=o.id
  where o.status='confirmed' and s.delivery_status='delivered' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid'))
  and exists(select 1 from shipment_status_events e where e.order_id=o.id and e.status='delivered' and e.observed_at between now()-interval '90 days' and now()-interval '2 hours')
  group by o.id,o.created_at order by o.created_at desc,o.id limit 5000
 ), lines as (
  select distinct i.order_id,i.product_id from eligible e join order_items i on i.order_id=e.id join products p on p.id=i.product_id and p.active and p.stock>0
  where not exists(select 1 from return_requests r where r.item_id=i.id and r.status in ('approved','inspected','closed'))
 ), pairs as (
  select a.product_id first_id,b.product_id second_id,count(distinct a.order_id) n from lines a join lines b on a.order_id=b.order_id and a.product_id<b.product_id group by a.product_id,b.product_id having count(distinct a.order_id)>=3 order by n desc,first_id,second_id limit 200
 ) select coalesce(jsonb_agg(jsonb_build_object('first',first_id,'second',second_id,'count',n) order by n desc,first_id,second_id),'[]'::jsonb) from pairs;
$$;
revoke execute on function public.marketplace_pairs() from public,anon,authenticated;
grant execute on function public.marketplace_pairs() to service_role;
-- A combo is an approved selection of ordinary SKUs. It has no independent stock, tax or synthetic SKU.
create table public.shop_combos(
 id uuid primary key default gen_random_uuid(),name text not null check(length(trim(name)) between 1 and 120),description text not null default '' check(length(description)<=500),
 items jsonb not null check(jsonb_typeof(items)='array' and jsonb_array_length(items) between 2 and 12 and octet_length(items::text)<=4096),
 enabled boolean not null default false,compatibility_approved boolean not null default false,
 starts_at timestamptz,ends_at timestamptz,updated_at timestamptz not null default clock_timestamp(),updated_by uuid references auth.users(id) on delete set null,
 check(ends_at is null or starts_at is null or ends_at>starts_at),check(not enabled or compatibility_approved));
alter table public.shop_combos enable row level security;
revoke all on public.shop_combos from public,anon,authenticated;
grant select,insert,update on public.shop_combos to service_role;
create function public.owner_save_combo(who uuid,combo_id uuid,expected timestamptz,new_name text,new_description text,new_items jsonb,new_enabled boolean,approved boolean,starts timestamptz,ends timestamptz) returns uuid language plpgsql set search_path=public,pg_temp as $$
declare result uuid;current_version timestamptz;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if new_items is null or jsonb_typeof(new_items)<>'array' or jsonb_array_length(new_items) not between 2 and 12 then raise exception 'Choose 2–12 different SKUs';end if;
 if (select count(distinct id) from jsonb_to_recordset(new_items) as x(id uuid,quantity integer))<>jsonb_array_length(new_items) or exists(select 1 from jsonb_to_recordset(new_items) as x(id uuid,quantity integer) left join products p on p.id=x.id where p.id is null or x.quantity is null or x.quantity not between 1 and 100 or (new_enabled and not p.active)) then raise exception 'Invalid or unpublished component';end if;
 if combo_id is null then
  insert into shop_combos(name,description,items,enabled,compatibility_approved,starts_at,ends_at,updated_by) values(new_name,new_description,new_items,new_enabled,approved,starts,ends,who) returning id into result;
 else
  select updated_at into current_version from shop_combos where id=combo_id for update;
  if not found or current_version is distinct from expected then raise exception 'Combo changed; reload';end if;
  update shop_combos set name=new_name,description=new_description,items=new_items,enabled=new_enabled,compatibility_approved=approved,starts_at=starts,ends_at=ends,updated_at=clock_timestamp(),updated_by=who where id=combo_id returning id into result;
 end if;
 return result;
end $$;
revoke execute on function public.owner_save_combo(uuid,uuid,timestamptz,text,text,jsonb,boolean,boolean,timestamptz,timestamptz) from public,anon,authenticated;
grant execute on function public.owner_save_combo(uuid,uuid,timestamptz,text,text,jsonb,boolean,boolean,timestamptz,timestamptz) to service_role;
create trigger shop_combo_catalogue_signal after insert or update or delete on public.shop_combos for each statement execute function public.signal_catalogue();
commit;
