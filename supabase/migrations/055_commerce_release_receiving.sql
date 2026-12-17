begin;
-- Owner-only release inspection. Readiness is not a promise of live provider availability.
create function public.catalogue_release_candidates() returns table(
 id uuid, sku text, name text, brand text, model text, stock integer,
 price_paise bigint, active boolean, handover_stage text, blockers text[], revision text
) language sql stable set search_path=public as $$
 select p.id,p.sku,p.name,b.name,p.model_number,p.stock,p.price_paise,p.active,r.stage,
 array_remove(array[
  case when p.active then 'Already published' end,
  case when b.id is null or not b.active then 'Active brand required' end,
  case when c.id is null or not c.active or (c.parent_id is not null and (parent.id is null or not parent.active)) then 'Active category required' end,
  case when coalesce(trim(p.model_number),'')='' then 'Exact model required' end,
  case when p.hsn is null or p.hsn !~ '^[0-9]{4,8}$' or p.gst_bps is null then 'HSN / GST required' end,
  case when p.price_paise<=0 or (p.reference_mrp_paise is not null and p.price_paise>p.reference_mrp_paise) then 'Approved price required' end,
  case when p.stock<=0 then 'Receive and approve stock' end,
  case when coalesce(cardinality(p.gallery),0)=0 or exists(select 1 from unnest(p.gallery) g(url) where url is null or url !~ '^https://') then 'Approved HTTPS gallery required' end,
  case when r.product_id is not null and r.stage<>'ready_for_approval' then 'Linked handover approval required' end,
  case when f.product_id is null or not f.enabled then 'Approve a measured one-unit courier profile' end
 ]::text[],null),
 md5(jsonb_build_object('sku',p.sku,'name',p.name,'model',p.model_number,'brand',to_jsonb(b),'category',to_jsonb(c),'parent',to_jsonb(parent),'price',p.price_paise,'mrp',p.reference_mrp_paise,'stock',p.stock,'hsn',p.hsn,'gst',p.gst_bps,'gallery',p.gallery,'active',p.active,'handover',to_jsonb(r),'package',to_jsonb(f))::text)
 from products p left join shop_brands b on b.id=p.brand_id left join shop_categories c on c.id=p.category_id
 left join shop_categories parent on parent.id=c.parent_id left join catalogue_reviews r on r.product_id=p.id
 left join fulfillment_rules f on f.product_id=p.id and f.quantity=1;
$$;
create function public.publish_catalogue_release(batch jsonb, who uuid) returns integer
language plpgsql set search_path=public as $$
declare item jsonb; row_data record; n integer:=0;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(batch) is distinct from 'array' then raise exception 'Invalid batch'; end if;
 if jsonb_array_length(batch) not between 1 and 500 then raise exception 'Invalid batch size'; end if;
 if (select count(distinct value->>'id') from jsonb_array_elements(batch))<>jsonb_array_length(batch) then raise exception 'Duplicate or missing product'; end if;
 -- Hold catalogue classification and package evidence stable while checking and publishing.
 lock table shop_brands,shop_categories,fulfillment_rules in share mode;
 perform 1 from products where id in (select (value->>'id')::uuid from jsonb_array_elements(batch)) order by id for update;
 perform 1 from catalogue_reviews where product_id in (select (value->>'id')::uuid from jsonb_array_elements(batch)) order by candidate_key for update;
 for item in select value from jsonb_array_elements(batch) order by value->>'id' loop
  select * into row_data from catalogue_release_candidates() c where c.id=(item->>'id')::uuid;
  if not found or row_data.revision is distinct from item->>'revision' or cardinality(row_data.blockers)<>0 then raise exception 'Release changed or not ready; refresh and review'; end if;
  update products set active=true where id=row_data.id and not active;
  if not found then raise exception 'Product changed'; end if;
  n:=n+1;
 end loop;
 insert into commerce_audit(actor,action,detail) values(who,'bulk_catalogue_release',jsonb_build_object('count',n,'products',batch));
 return n;
end $$;
-- Submit a delivery containing several distinct SKUs in one transaction. Never approve here.
create function public.request_stock_receipts_batch(who uuid,supplier_name text,lot text,purchased date,batch jsonb) returns integer
language plpgsql set search_path=public as $$
declare item jsonb; existing stock_receipts%rowtype; n integer:=0; rid uuid; pid uuid; qty integer;
begin
 if not exists(select 1 from admins where user_id=who) then perform require_department(who,'stock'); end if;
 if jsonb_typeof(batch) is distinct from 'array' then raise exception 'Invalid batch'; end if;
 if jsonb_array_length(batch) not between 1 and 100 then raise exception 'Invalid batch size'; end if;
 if (select count(distinct value->>'pid') from jsonb_array_elements(batch))<>jsonb_array_length(batch) or (select count(distinct value->>'rid') from jsonb_array_elements(batch))<>jsonb_array_length(batch) then raise exception 'Duplicate SKU or receipt'; end if;
 perform 1 from products where id in (select (value->>'pid')::uuid from jsonb_array_elements(batch)) order by id for update;
 for item in select value from jsonb_array_elements(batch) order by value->>'pid' loop
  rid:=(item->>'rid')::uuid;pid:=(item->>'pid')::uuid;qty:=(item->>'qty')::integer;
  -- Stable receipt IDs make a lost-response replay safe, without changing approval or stock.
  select * into existing from stock_receipts s where s.id=rid;
  if found then
   if existing.requested_by is distinct from who or existing.product_id is distinct from pid or existing.supplier is distinct from trim(supplier_name) or existing.lot_reference is distinct from trim(lot) or existing.purchase_date is distinct from purchased or existing.quantity is distinct from qty then raise exception 'Receipt replay mismatch'; end if;
  else
   perform request_stock_receipt(who,rid,pid,supplier_name,lot,purchased,qty);
  end if;
  n:=n+1;
 end loop;
 return n;
end $$;
-- Signals contain table topics only, not purchase costs, identity or business data.
create trigger stock_receipts_operation_signal after insert or update or delete on public.stock_receipts for each statement execute function public.signal_operation();
create trigger stock_thresholds_operation_signal after insert or update or delete on public.stock_thresholds for each statement execute function public.signal_operation();
create trigger catalogue_reviews_operation_signal after insert or update or delete on public.catalogue_reviews for each statement execute function public.signal_operation();
revoke execute on function public.catalogue_release_candidates(),public.publish_catalogue_release(jsonb,uuid),public.request_stock_receipts_batch(uuid,text,text,date,jsonb) from public,anon,authenticated;
grant execute on function public.catalogue_release_candidates(),public.publish_catalogue_release(jsonb,uuid),public.request_stock_receipts_batch(uuid,text,text,date,jsonb) to service_role;
notify pgrst,'reload schema';
commit;
