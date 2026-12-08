begin;
alter table public.products add column reference_mrp_paise bigint check(reference_mrp_paise between 1 and 100000000), add column subcategory text not null default '' check(length(subcategory)<=100), add column specifications jsonb not null default '[]'::jsonb check(jsonb_typeof(specifications)='array' and jsonb_array_length(specifications)<=30), add column variant_group text not null default '' check(length(variant_group)<=100), add column variant_label text not null default '' check(length(variant_label)<=100), add column product_video_url text not null default '' check(length(product_video_url)<=2048 and (product_video_url='' or product_video_url ~ '^https://'));
alter table public.products add constraint product_variant_pair check((variant_group='' and variant_label='') or (variant_group<>'' and variant_label<>''));
create unique index product_variant_unique on public.products(lower(variant_group),lower(variant_label)) where variant_group<>'';
commit;
