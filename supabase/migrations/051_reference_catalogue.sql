begin;
-- Non-sellable catalogue references. No existing product or commercial record is changed.
create table public.catalogue_references (
 id uuid primary key default gen_random_uuid(), candidate_key text not null unique,
 brand text not null, model text not null, name text not null, category text not null,
 proposed_sku text not null, visible boolean not null default false,
 image_path text, image_source text, reviewed_by uuid references auth.users(id),
 updated_at timestamptz not null default now(),
 check (not visible or reviewed_by is not null),
 check (image_path is null or image_path ~ '^references/[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$')
);
alter table public.catalogue_references enable row level security;
revoke all on public.catalogue_references from public, anon, authenticated;
grant select,insert,update on public.catalogue_references to service_role;
create index catalogue_references_visible on public.catalogue_references(visible,brand,model);
create trigger reference_catalogue_signal after insert or update on public.catalogue_references for each statement execute function public.signal_catalogue();
create trigger reference_operation_signal after insert or update on public.catalogue_references for each statement execute function public.signal_operation();
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('reference-catalogue-media','reference-catalogue-media',false,4194304,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
commit;
