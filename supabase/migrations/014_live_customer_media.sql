begin;
-- Public read is intentionally limited to catalogue media, not invoices or customer uploads.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('catalogue-media','catalogue-media',true,4194304,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
-- No public write policies. All uploads pass through the server's administrator check.
create or replace function public.append_product_image(pid uuid,image_url text) returns boolean language plpgsql set search_path=public as $$
begin
 if length(image_url)>1500 or image_url !~ '^https://[^/]+/storage/v1/object/public/catalogue-media/products/' then raise exception 'Invalid image URL'; end if;
 update products set gallery=array_append(coalesce(gallery,array[]::text[]),image_url) where id=pid and cardinality(coalesce(gallery,array[]::text[]))<8;
 return found;
end $$;
revoke execute on function public.append_product_image(uuid,text) from public,anon,authenticated;
grant execute on function public.append_product_image(uuid,text) to service_role;
create index if not exists orders_guest_lookup_idx on public.orders(checkout_cart_id,created_at desc) where customer_user_id is null;
commit;
