begin;
-- Never backdate unknown publication dates. Existing published products are excluded from new-arrival claims until a real later publication.
alter table public.products add column published_at timestamptz;
create function public.record_product_publication() returns trigger language plpgsql set search_path=public as $$
begin
 if tg_op='INSERT' then new.published_at:=case when new.active then now() else null end;
 elsif new.active and not old.active then new.published_at:=now();
 else new.published_at:=old.published_at; end if;
 return new;
end $$;
create trigger product_publication_date before insert or update on public.products for each row execute function public.record_product_publication();
create table public.marketplace_settings(id boolean primary key default true check(id),settings jsonb not null default '{}'::jsonb check(jsonb_typeof(settings)='object' and octet_length(settings::text)<=4096));
insert into public.marketplace_settings(id) values(true);
alter table public.marketplace_settings enable row level security;
revoke all on public.marketplace_settings from public,anon,authenticated;
grant select,update on public.marketplace_settings to service_role;
create trigger marketplace_settings_signal after update on public.marketplace_settings for each statement execute function public.signal_catalogue();
-- Aggregate delayed delivered transactions only. No customer identity, addresses, order identifiers, exact timestamps or payment data leave this RPC.
create function public.marketplace_activity() returns jsonb language sql stable set search_path=public as $$
 with eligible as (
 select i.product_id, (min(e.observed_at) at time zone 'Asia/Kolkata')::date as day,o.id
 from public.orders o join public.shipments s on s.order_id=o.id join public.shipment_status_events e on e.order_id=o.id and e.status='delivered'
 join public.order_items i on i.order_id=o.id join public.products p on p.id=i.product_id and p.active
 where s.delivery_status='delivered' and o.status='confirmed' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid'))
 and not exists(select 1 from public.return_requests r where r.item_id=i.id and r.status in ('approved','inspected','closed'))
 group by i.product_id,o.id having min(e.observed_at) between now()-interval '7 days' and now()-interval '2 hours'
 ), grouped as (select product_id,day from eligible group by product_id,day having count(distinct id)>=3 order by day desc,product_id limit 12)
 select coalesce(jsonb_agg(jsonb_build_object('product_id',product_id,'day',day) order by day desc,product_id),'[]'::jsonb) from grouped;
$$;
revoke execute on function public.marketplace_activity() from public,anon,authenticated;
grant execute on function public.marketplace_activity() to service_role;
-- Count only published review records. This aggregation exposes no reviewer identity or review text.
create function public.marketplace_ratings() returns jsonb language sql stable set search_path=public as $$
 select coalesce(jsonb_agg(jsonb_build_object('product_id',product_id,'rating',rating,'count',n)),'[]'::jsonb) from (select r.product_id,round(avg(r.rating)::numeric,1) rating,count(*) n from public.product_reviews r join public.products p on p.id=r.product_id and p.active where r.status='published' group by r.product_id) a;
$$;
revoke execute on function public.marketplace_ratings() from public,anon,authenticated;
grant execute on function public.marketplace_ratings() to service_role;
-- Refine the existing ranking RPC without changing the historical migration: subtract inspected/closed returns from delivered line quantities.
create or replace function public.storefront_rankings() returns jsonb language sql stable set search_path=public as $$
 with delivered as (select s.order_id,min(e.observed_at) as delivered_at from public.shipments s join public.orders o on o.id=s.order_id left join public.shipment_status_events e on e.order_id=s.order_id and e.status='delivered' where s.delivery_status='delivered' and o.status='confirmed' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid')) group by s.order_id),
 returned as (select item_id,sum(quantity) units from public.return_requests where status in ('inspected','closed') group by item_id),
 lines as (select i.product_id,d.delivered_at,greatest(0,i.quantity-coalesce(r.units,0)) units from delivered d join public.order_items i on i.order_id=d.order_id join public.products p on p.id=i.product_id and p.active and p.stock>0 left join returned r on r.item_id=i.id),
 totals as (select product_id,sum(units) all_units,coalesce(sum(units) filter(where delivered_at>=now()-interval '7 days'),0) recent_units from lines group by product_id),
 best as (select product_id,all_units from totals where all_units>0 order by all_units desc,product_id limit 8), recent as (select product_id,recent_units from totals where recent_units>0 order by recent_units desc,product_id limit 8)
 select jsonb_build_object('best',coalesce((select jsonb_agg(product_id order by all_units desc,product_id) from best),'[]'::jsonb),'trending',coalesce((select jsonb_agg(product_id order by recent_units desc,product_id) from recent),'[]'::jsonb));
$$;
create trigger marketplace_return_signal after insert or update or delete on public.return_requests for each statement execute function public.signal_catalogue();
commit;
