begin;
-- Existing campaign rows keep their published state. No prices, stock, or prior migrations change.
alter table public.storefront_campaigns add column revision bigint not null default 1,
 add column mobile_image_url text not null default '' check(length(mobile_image_url)<=1500 and (mobile_image_url='' or mobile_image_url ~ '^https://')),
 add column offer_coupon_code text references public.coupons(code),
 add constraint campaign_coupon_scope check(offer_coupon_code is null or (product_id is null and category=''));
create table public.campaign_revisions(
 id uuid primary key default gen_random_uuid(), campaign_id uuid not null references public.storefront_campaigns(id),
 base_revision bigint not null, snapshot jsonb not null check(jsonb_typeof(snapshot)='object'),
 action text not null check(action in ('created','updated','draft','published','restored','disabled','artwork')),
 actor uuid references auth.users(id) on delete set null, created_at timestamptz not null default clock_timestamp());
create index campaign_revision_history_idx on public.campaign_revisions(campaign_id,created_at desc);
alter table public.campaign_revisions enable row level security;
revoke all on public.campaign_revisions from public,anon,authenticated;
grant select,insert on public.campaign_revisions to service_role;
-- Snapshot the existing configuration without changing it.
insert into public.campaign_revisions(campaign_id,base_revision,snapshot,action)
 select id,revision,to_jsonb(c)-'id'-'revision','created' from public.storefront_campaigns c;
create function public.campaign_revision_trigger() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare a uuid; act text;
begin
 a:=nullif(current_setting('pratap.campaign_actor',true),'')::uuid;
 act:=nullif(current_setting('pratap.campaign_action',true),'');
 if tg_op='UPDATE' then new.revision:=old.revision+1;else new.revision:=1;end if;
 return new;
end $$;
create trigger campaign_revision_counter before insert or update on public.storefront_campaigns for each row execute function public.campaign_revision_trigger();
create function public.campaign_revision_log() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare a uuid; act text;
begin
 a:=nullif(current_setting('pratap.campaign_actor',true),'')::uuid;
 act:=nullif(current_setting('pratap.campaign_action',true),'');
 insert into campaign_revisions(campaign_id,base_revision,snapshot,action,actor) values(new.id,new.revision,to_jsonb(new)-'id'-'revision',coalesce(act,case when tg_op='INSERT' then 'created' else 'updated' end),a);
 return new;
end $$;
create trigger campaign_revision_audit after insert or update on public.storefront_campaigns for each row execute function public.campaign_revision_log();
revoke execute on function public.campaign_revision_trigger(),public.campaign_revision_log() from public,anon,authenticated;
-- Existing campaigns can be drafted, then published against the exact revision, or restored as a new revision.
create function public.owner_campaign_write(who uuid,cid uuid,expected bigint,mode text,patch jsonb,source uuid default null) returns uuid language plpgsql set search_path=public,pg_temp as $$
declare current_row storefront_campaigns%rowtype; next_row storefront_campaigns%rowtype; previous campaign_revisions%rowtype; result uuid; candidate jsonb;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if mode not in ('save','draft','publish','restore','disabled','artwork') then raise exception 'Invalid operation'; end if;
 if cid is null then
  if mode<>'save' or expected<>0 then raise exception 'Create a disabled campaign before drafting';end if;
  candidate:=patch;
 else
  select * into current_row from storefront_campaigns where id=cid for update;
  if not found or current_row.revision is distinct from expected then raise exception 'Campaign changed; reload';end if;
  if mode in ('publish','restore') then
   select * into previous from campaign_revisions where id=source and campaign_id=cid;
   if not found then raise exception 'Revision unavailable';end if;
   if mode='publish' and (previous.action<>'draft' or previous.base_revision<>expected) then raise exception 'Draft is stale';end if;
   if mode='restore' and previous.action='draft' then raise exception 'Publish draft instead';end if;
   candidate:=previous.snapshot;
  else candidate:=(to_jsonb(current_row)-'id'-'revision')||patch;end if;
 end if;
 if candidate is null or jsonb_typeof(candidate)<>'object' or octet_length(candidate::text)>15000 or exists(select 1 from jsonb_object_keys(candidate) k where k not in ('title','subtitle','image_url','mobile_image_url','video_url','category','product_id','starts_at','ends_at','enabled','priority','offer_coupon_code')) then raise exception 'Invalid campaign fields';end if;
 next_row:=jsonb_populate_record(null::storefront_campaigns,candidate);
 if next_row.title is null or length(trim(next_row.title)) not between 1 and 100 or next_row.subtitle is null or length(next_row.subtitle)>240 or next_row.enabled is null or next_row.priority is null or next_row.priority not between 0 and 100 or next_row.category is null or length(next_row.category)>120 or next_row.image_url is null or next_row.mobile_image_url is null or next_row.video_url is null or exists(select 1 from unnest(array[next_row.image_url,next_row.mobile_image_url,next_row.video_url]) u where length(u)>1500 or (u<>'' and u !~ '^https://[^/@ ]+(/|$)')) or (next_row.starts_at is not null and next_row.ends_at is not null and next_row.starts_at>=next_row.ends_at) or (next_row.product_id is not null and next_row.category<>'') then raise exception 'Invalid campaign configuration';end if;
 if next_row.enabled and next_row.product_id is not null and not exists(select 1 from products where id=next_row.product_id and active) then raise exception 'Product not published';end if;
 if next_row.enabled and next_row.category<>'' and not exists(select 1 from products where category=next_row.category and active) then raise exception 'Category not published';end if;
 if next_row.offer_coupon_code is not null and (next_row.product_id is not null or next_row.category<>'' or not exists(select 1 from coupons where code=next_row.offer_coupon_code)) then raise exception 'Only existing cart-wide coupons may be advertised';end if;
 if mode='draft' then
  insert into campaign_revisions(campaign_id,base_revision,snapshot,action,actor) values(cid,expected,candidate,'draft',who) returning id into result;
  return result;
 end if;
 perform set_config('pratap.campaign_actor',who::text,true);
 perform set_config('pratap.campaign_action',case when cid is null then 'created' when mode='save' then 'updated' when mode='publish' then 'published' when mode='restore' then 'restored' else mode end,true);
 if cid is null then
  insert into storefront_campaigns(title,subtitle,image_url,mobile_image_url,video_url,category,product_id,starts_at,ends_at,enabled,priority,offer_coupon_code) values(next_row.title,next_row.subtitle,next_row.image_url,next_row.mobile_image_url,next_row.video_url,next_row.category,next_row.product_id,next_row.starts_at,next_row.ends_at,next_row.enabled,next_row.priority,next_row.offer_coupon_code) returning id into result;
 else
  update storefront_campaigns set title=next_row.title,subtitle=next_row.subtitle,image_url=next_row.image_url,mobile_image_url=next_row.mobile_image_url,video_url=next_row.video_url,category=next_row.category,product_id=next_row.product_id,starts_at=next_row.starts_at,ends_at=next_row.ends_at,enabled=next_row.enabled,priority=next_row.priority,offer_coupon_code=next_row.offer_coupon_code where id=cid returning id into result;
 end if;
 return result;
end $$;
revoke execute on function public.owner_campaign_write(uuid,uuid,bigint,text,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.owner_campaign_write(uuid,uuid,bigint,text,jsonb,uuid) to service_role;
-- Only explicitly advertised, active coupon campaigns can be displayed. Actual eligibility and use are checked again by existing checkout SQL.
create function public.active_campaign_offers() returns jsonb language sql stable set search_path=public,pg_temp as $$
 select coalesce(jsonb_agg(jsonb_build_object('campaign_id',s.id,'code',c.code,'discount_bps',c.discount_bps,'minimum_paise',c.minimum_paise,'ends_at',least(c.ends_at,coalesce(s.ends_at,c.ends_at))) order by s.priority desc,s.id),'[]'::jsonb)
 from storefront_campaigns s join coupons c on c.code=s.offer_coupon_code
 where s.enabled and c.enabled and now()>=c.starts_at and now()<c.ends_at and (s.starts_at is null or s.starts_at<=now()) and (s.ends_at is null or s.ends_at>now()) and (c.max_uses is null or (select count(*) from orders o where o.coupon_code=c.code and o.status<>'cancelled')<c.max_uses);
$$;
revoke execute on function public.active_campaign_offers() from public,anon,authenticated;
grant execute on function public.active_campaign_offers() to service_role;
create trigger coupon_campaign_signal after insert or update or delete on public.coupons for each statement execute function public.signal_catalogue();
-- Technical relationships are explicit Owner-reviewed SKU pairs; no similarity inference is treated as compatibility.
create table public.product_relationships(
 product_id uuid not null references public.products(id), related_id uuid not null references public.products(id),
 kind text not null check(kind in ('accessory','alternative')), evidence text not null check(length(trim(evidence)) between 12 and 1000),
 enabled boolean not null default false, updated_by uuid not null references auth.users(id), updated_at timestamptz not null default clock_timestamp(),
 primary key(product_id,related_id,kind),check(product_id<>related_id));
alter table public.product_relationships enable row level security;
revoke all on public.product_relationships from public,anon,authenticated;
grant select,insert,update on public.product_relationships to service_role;
create function public.owner_save_relationship(who uuid, pid uuid, rid uuid, relation_kind text, evidence_text text, approved boolean) returns void language plpgsql set search_path=public,pg_temp as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if pid=rid or relation_kind not in ('accessory','alternative') or length(trim(evidence_text)) not between 12 and 1000 or approved is null then raise exception 'Invalid relationship';end if;
 if not exists(select 1 from products where id=pid) or not exists(select 1 from products where id=rid) then raise exception 'Unknown SKU';end if;
 insert into product_relationships(product_id,related_id,kind,evidence,enabled,updated_by) values(pid,rid,relation_kind,trim(evidence_text),approved,who)
 on conflict(product_id,related_id,kind) do update set evidence=excluded.evidence,enabled=excluded.enabled,updated_by=who,updated_at=clock_timestamp();
 insert into commerce_audit(actor,action,detail) values(who,'product_relationship_saved',jsonb_build_object('product_id',pid,'related_id',rid,'kind',relation_kind,'enabled',approved));
end $$;
revoke execute on function public.owner_save_relationship(uuid,uuid,uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function public.owner_save_relationship(uuid,uuid,uuid,text,text,boolean) to service_role;
create function public.public_product_relationships(pid uuid) returns table(related_id uuid,kind text) language sql stable set search_path=public,pg_temp as $$
 select r.related_id,r.kind from product_relationships r join products a on a.id=r.product_id and a.active join products b on b.id=r.related_id and b.active and b.stock>0
 where r.product_id=pid and r.enabled order by r.kind,r.updated_at desc,r.related_id limit 24;
$$;
revoke execute on function public.public_product_relationships(uuid) from public,anon,authenticated;
grant execute on function public.public_product_relationships(uuid) to service_role;
create trigger product_relationship_signal after insert or update or delete on public.product_relationships for each statement execute function public.signal_catalogue();
-- Aggregate only actual ledger movements for a date range; never call these totals net profit.
create function public.owner_finance_period(who uuid,from_day date,to_day date) returns table(kind text,entry_count bigint,amount_paise text) language plpgsql stable set search_path=public,pg_temp as $$
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if from_day is null or to_day is null or to_day<from_day or to_day-from_day>365 then raise exception 'Invalid date range';end if;
 return query select f.kind,count(*),sum(f.amount_paise)::text from finance_entries f where f.recorded_on between from_day and to_day group by f.kind order by f.kind;
end $$;
revoke execute on function public.owner_finance_period(uuid,date,date) from public,anon,authenticated;
grant execute on function public.owner_finance_period(uuid,date,date) to service_role;
commit;
