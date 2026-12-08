begin;
-- Marketing content is administered server-side, never persisted in browser storage.
create table public.storefront_campaigns(
 id uuid primary key default gen_random_uuid(), title text not null check(length(title) between 1 and 100),
 subtitle text not null default '' check(length(subtitle)<=240), image_url text not null default '' check(length(image_url)<=1500 and (image_url='' or image_url ~ '^https://')),
 video_url text not null default '' check(length(video_url)<=1500 and (video_url='' or video_url ~ '^https://')),
 category text not null default '' check(length(category)<=120), product_id uuid references public.products(id),
 starts_at timestamptz, ends_at timestamptz, enabled boolean not null default false, priority integer not null default 0 check(priority between 0 and 100),
 check(starts_at is null or ends_at is null or ends_at>starts_at),check(product_id is null or category='')
);
create table public.category_artwork(category text primary key check(length(category) between 1 and 120), image_url text not null check(length(image_url)<=1500 and image_url ~ '^https://'));
alter table public.storefront_campaigns enable row level security;
alter table public.category_artwork enable row level security;
revoke all on public.storefront_campaigns,public.category_artwork from public,anon,authenticated;
grant select,insert,update,delete on public.storefront_campaigns,public.category_artwork to service_role;
create trigger campaigns_catalogue_signal after insert or update or delete on public.storefront_campaigns for each statement execute function public.signal_catalogue();
create trigger artwork_catalogue_signal after insert or update or delete on public.category_artwork for each statement execute function public.signal_catalogue();
-- Rank gross delivered units, not clicks, pending orders, or fabricated sales. A COD delivery is not proof of remittance.
create index if not exists delivered_event_rank_idx on public.shipment_status_events(order_id,observed_at) where status='delivered';
create function public.storefront_rankings() returns jsonb language sql stable set search_path=public as $$
 with delivered as (select s.order_id,min(e.observed_at) as delivered_at from shipments s join orders o on o.id=s.order_id left join shipment_status_events e on e.order_id=s.order_id and e.status='delivered' where s.delivery_status='delivered' and o.status='confirmed' and (o.payment_method='cod' or (o.payment_method='prepaid' and o.payment_status='paid')) group by s.order_id),
 totals as (select i.product_id,sum(i.quantity) as all_units,coalesce(sum(i.quantity) filter(where d.delivered_at>=now()-interval '7 days'),0) as recent_units from delivered d join order_items i on i.order_id=d.order_id join products p on p.id=i.product_id and p.active and p.stock>0 group by i.product_id),
 best as (select product_id,all_units from totals where all_units>0 order by all_units desc,product_id limit 8),
 recent as (select product_id,recent_units from totals where recent_units>0 order by recent_units desc,product_id limit 8)
 select jsonb_build_object('best',coalesce((select jsonb_agg(product_id order by all_units desc,product_id) from best),'[]'::jsonb),'trending',coalesce((select jsonb_agg(product_id order by recent_units desc,product_id) from recent),'[]'::jsonb));
$$;
revoke execute on function public.storefront_rankings() from public,anon,authenticated;
grant execute on function public.storefront_rankings() to service_role;
-- Delivery changes invalidate public rankings without exposing order information.
create trigger shipment_rank_signal after update of delivery_status on public.shipments for each statement execute function public.signal_catalogue();
commit;
