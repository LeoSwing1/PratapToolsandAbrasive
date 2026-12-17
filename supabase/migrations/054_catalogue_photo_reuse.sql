begin;
-- Owner-confirmed reuse of an existing reviewed reference photo on its linked commercial SKU.
-- Never publish, change stock, or copy a private source without explicit application confirmation.
create function public.attach_linked_reference_photo(pid uuid,rid uuid,expected_path text,image_url text,who uuid) returns boolean
language plpgsql set search_path=public as $$
declare r catalogue_references%rowtype; p products%rowtype; brand_name text; suffix text;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 select * into p from products where id=pid for update;
 if not found then raise exception 'Product missing'; end if;
 select * into r from catalogue_references where id=rid for update;
 if not found or r.image_path is null or r.image_path is distinct from expected_path or r.reviewed_by is null or coalesce(trim(r.image_source),'')='' then raise exception 'Reference image changed or not reviewed'; end if;
 if not exists(select 1 from catalogue_reviews where candidate_key=r.candidate_key and product_id=pid and stage not in ('archived')) then raise exception 'No approved linked candidate'; end if;
 select name into brand_name from shop_brands where id=p.brand_id and active;
 if brand_name is null or lower(trim(brand_name))<>lower(trim(r.brand)) or regexp_replace(upper(p.model_number),'[^A-Z0-9]','','g')='' or regexp_replace(upper(p.model_number),'[^A-Z0-9]','','g')<>regexp_replace(upper(r.model),'[^A-Z0-9]','','g') then raise exception 'Brand/model mismatch'; end if;
 suffix:='/storage/v1/object/public/catalogue-media/products/'||pid::text||'/reference-'||split_part(expected_path,'/',3);
 if image_url is null or length(image_url)>1500 or image_url !~ '^https://[^/]+/storage/v1/object/public/catalogue-media/products/' or right(image_url,length(suffix))<>suffix then raise exception 'Invalid image destination'; end if;
 if image_url=any(p.gallery) then return true; end if;
 if cardinality(p.gallery)>=8 then raise exception 'Gallery full'; end if;
 update products set gallery=array_append(gallery,image_url) where id=pid;
 insert into commerce_audit(actor,action,detail) values(who,'reference_photo_attached',jsonb_build_object('product',pid,'reference',rid,'source_path',expected_path));
 return true;
end $$;
revoke execute on function public.attach_linked_reference_photo(uuid,uuid,text,text,uuid) from public,anon,authenticated;
grant execute on function public.attach_linked_reference_photo(uuid,uuid,text,text,uuid) to service_role;
notify pgrst,'reload schema';
commit;
