begin;

-- Snapshot warranty terms only when every unit is accounted for by an approved purchase.
-- An older, untracked lot has unknown terms. Never infer those from a newer purchase.
create index if not exists supplier_purchase_receipt_lookup on public.supplier_purchase_lines(receipt_id)
 where receipt_id is not null;

create function public.snapshot_lot_warranty() returns trigger language plpgsql set search_path=public as $$
declare item jsonb; result jsonb := '[]'; terms jsonb; pieces integer; covered integer;
begin
 if jsonb_typeof(new.snapshot->'items') is distinct from 'array' then return new; end if;
 for item in select value from jsonb_array_elements(new.snapshot->'items') loop
  item := item - 'warranty_terms';
  select sum(n),sum(n) filter(where months is not null),
   jsonb_agg(jsonb_build_object('quantity',n,'months',months) order by months)
   into pieces,covered,terms from (
    select pl.warranty_months months, sum(m.quantity) n
    from inventory_lot_movements m join inventory_lots l on l.id=m.lot_id
    left join (supplier_purchase_lines pl join supplier_purchases sp
      on sp.id=pl.purchase_id and sp.status='approved')
     on pl.receipt_id=l.receipt_id and pl.product_id=m.product_id
    where m.order_id=new.order_id and m.kind='reserve' and m.product_id::text=item->>'product_id'
     and not exists(select 1 from inventory_lot_movements r where r.reverses_id=m.id)
    group by pl.warranty_months
   ) groups_by_term;
  if covered=pieces and pieces=(item->>'quantity')::integer then
   item:=item||jsonb_build_object('warranty_terms',terms);
  end if;
  result:=result||jsonb_build_array(item);
 end loop;
 new.snapshot:=jsonb_set(new.snapshot,'{items}',result);
 return new;
end $$;
create trigger invoice_warranty before insert on public.invoices for each row execute function public.snapshot_lot_warranty();

-- Receiving approval already verifies tax classification against the locked product.
create function public.complete_receipt_confirmation() returns trigger language plpgsql set search_path=public as $$
begin
 if old.status='pending' and new.status='approved' and new.hsn ~ '^[0-9]{4,8}$' then
  update products set hsn_needs_confirmation=false,hsn_confirmed_at=now()
   where id=new.product_id and hsn=new.hsn and gst_bps=new.gst_bps and stock>0;
 end if;
 return new;
end $$;
create trigger receipt_confirmation after update of status on public.stock_receipts
 for each row execute function public.complete_receipt_confirmation();
revoke execute on function public.snapshot_lot_warranty(),public.complete_receipt_confirmation() from public,anon,authenticated;

-- Commissioning imports are draft-only. A stale export must not change a published listing.
create or replace function public.bulk_update_product_commercials(who uuid, rows jsonb)
 returns jsonb language plpgsql set search_path = public as $$
-- target_sku, not sku: a variable named after the column makes the lookup ambiguous.
declare updated int := 0; missing int := 0; row jsonb; target uuid; target_sku text;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(rows) is distinct from 'array' then raise exception 'A list of rows is required'; end if;
 if jsonb_array_length(rows) > 1000 then raise exception 'At most 1000 rows at a time'; end if;

 for row in select * from jsonb_array_elements(rows) loop
  target_sku := upper(trim(row->>'sku'));
  select p.id into target from products p where upper(p.sku) = target_sku and not p.active for update;
  if target is null then missing := missing + 1; continue; end if;

  update products set
   name = coalesce(nullif(trim(row->>'name'),''), name),
   description = coalesce(row->>'description', description),
   hsn = coalesce(nullif(trim(row->>'hsn'),''), hsn),
   gst_bps = coalesce((row->>'gst_bps')::int, gst_bps),
   price_paise = coalesce((row->>'price_paise')::bigint, price_paise),
   reference_mrp_paise = coalesce((row->>'mrp_paise')::bigint, reference_mrp_paise),
   model_number = coalesce(nullif(trim(row->>'model_number'),''), model_number),
   category = coalesce(nullif(trim(row->>'category'),''), category),
   subcategory = coalesce(nullif(trim(row->>'subcategory'),''), subcategory)
  where id = target;
  updated := updated + 1;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'bulk_commercial_update', jsonb_build_object('updated', updated, 'unmatched', missing));
 return jsonb_build_object('updated', updated, 'unmatched', missing);
end $$;
-- Bind only owner-selected drafts. The exact SKU, model and active brand must all agree.
create function public.classify_commissioned_drafts(who uuid, selection text[], category_target uuid)
returns integer language plpgsql set search_path=public as $$
declare prod products%rowtype; ref catalogue_references%rowtype; brand_target uuid;
 cat shop_categories%rowtype; parent_name text; changed integer:=0;
begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 if coalesce(cardinality(selection),0) not between 1 and 500 then raise exception 'Choose 1 to 500 drafts';end if;
 select * into cat from shop_categories where id=category_target and active;
 if not found then raise exception 'Choose an active category';end if;
 if cat.parent_id is not null then
  select name into parent_name from shop_categories where id=cat.parent_id and active;
  if not found then raise exception 'Parent category is inactive';end if;
 end if;
 for prod in select * from products where sku=any(selection) and not active and commissioned_from is not null order by id for update loop
  select * into ref from catalogue_references where candidate_key=prod.commissioned_from
   and proposed_sku=prod.sku and lower(trim(model))=lower(trim(prod.model_number)) for share;
  if not found then raise exception 'Check model and SKU for %',prod.sku;end if;
  select id into brand_target from shop_brands where active and lower(trim(name))=lower(trim(ref.brand));
  if not found then raise exception 'Create or activate the brand for %',prod.sku;end if;
  if prod.brand_id is not null and prod.brand_id<>brand_target then raise exception 'Check brand for %',prod.sku;end if;
  insert into catalogue_reviews(candidate_key,product_id,stage,updated_by)
   values(ref.candidate_key,prod.id,'awaiting_tax_shipping',who)
   on conflict(candidate_key) do update set product_id=excluded.product_id,stage=excluded.stage,updated_by=who,updated_at=now()
   where catalogue_reviews.stage not in ('published','archived') and
    (catalogue_reviews.product_id is null or catalogue_reviews.product_id=prod.id);
  if not found then raise exception 'Review link unavailable for %',prod.sku;end if;
  update products set brand_id=brand_target,category_id=cat.id,category=coalesce(parent_name,cat.name),
   subcategory=case when parent_name is null then '' else cat.name end where id=prod.id;
  changed:=changed+1;
 end loop;
 if changed<>cardinality(selection) then raise exception 'Some drafts have changed. Refresh and retry';end if;
 insert into commerce_audit(actor,action,detail) values(who,'commissioned_classification',jsonb_build_object('skus',selection,'category',cat.id));
 return changed;
end $$;
revoke execute on function public.classify_commissioned_drafts(uuid,text[],uuid) from public,anon,authenticated;
grant execute on function public.classify_commissioned_drafts(uuid,text[],uuid) to service_role;

-- Keep all activation paths subject to the existing linked catalogue approval trigger.
create function public.require_commission_link() returns trigger language plpgsql set search_path=public as $$
begin
 if new.active and not old.active and new.commissioned_from is not null and not exists(
  select 1 from catalogue_reviews rv join catalogue_references r on r.candidate_key=rv.candidate_key
   join shop_brands b on b.id=new.brand_id and b.active and lower(trim(b.name))=lower(trim(r.brand))
  where rv.product_id=new.id and r.candidate_key=new.commissioned_from and r.proposed_sku=new.sku
    and lower(trim(new.model_number))=lower(trim(r.model)) and rv.stage in ('ready_for_approval','published')
 ) then raise exception 'Confirm the draft brand, SKU, model and category before publication';end if;
 return new;
end $$;
revoke execute on function public.require_commission_link() from public,anon,authenticated;
create trigger commissioned_link_check before update of active on public.products for each row execute function public.require_commission_link();

create or replace function public.publish_commissioned_products(who uuid, skus text[])
 returns jsonb language plpgsql set search_path = public as $$
declare published int := 0; blocked jsonb := '[]'::jsonb; p products%rowtype; reasons text[];
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if skus is null or array_length(skus, 1) is null then raise exception 'Select at least one product'; end if;

 for p in select * from products where not active and upper(sku) = any (select upper(unnest(skus))) for update loop
  reasons := array[]::text[];
  if coalesce(p.price_paise, 0) <= 0 then reasons := array_append(reasons, 'no selling price'); end if;
  if p.hsn is null or p.hsn !~ '^[0-9]{4,8}$' then reasons := array_append(reasons, 'no valid HSN code'); end if;
  if coalesce(p.gst_bps, 0) <= 0 then reasons := array_append(reasons, 'no GST rate'); end if;
  if coalesce(p.stock, 0) <= 0 then reasons := array_append(reasons, 'no stock received'); end if;

  if p.commissioned_from is not null then
   if not exists(select 1 from catalogue_reviews where candidate_key=p.commissioned_from and product_id=p.id
     and stage in ('awaiting_tax_shipping','ready_for_approval')) then reasons:=array_append(reasons,'review brand and category');end if;
   if coalesce(cardinality(p.gallery),0)=0 then reasons:=array_append(reasons,'no approved product photograph');end if;
  end if;
  if array_length(reasons, 1) is null then
   if p.commissioned_from is not null then perform approve_handover_publication(p.id,who);end if;
   update products set active = true, published_at = coalesce(published_at, now()) where id = p.id;
   published := published + 1;
  else
   blocked := blocked || jsonb_build_object('sku', p.sku, 'reasons', to_jsonb(reasons));
  end if;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'commissioned_publish', jsonb_build_object('published', published, 'blocked', jsonb_array_length(blocked)));
 return jsonb_build_object('published', published, 'blocked', blocked);
end $$;
-- Receiving never skips the dedicated owner publication step for commissioned products.
create or replace function public.approve_supplier_purchase(who uuid, pid uuid, publish boolean default true)
 returns jsonb language plpgsql set search_path = public as $$
declare
 state text; line supplier_purchase_lines%rowtype; target uuid; rid uuid;
 created int := 0; replenished int := 0; published int := 0; landed bigint;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 select status into state from supplier_purchases where id = pid for update;
 if state is distinct from 'submitted' then raise exception 'Only a submitted purchase can be approved'; end if;

 for line in select * from supplier_purchase_lines where purchase_id = pid order by created_at loop
  target := line.product_id;

  if target is null then
   select id into target from products where lower(sku) = lower(line.sku);
  end if;

  if target is null then
   -- A new product starts unpublished with no stock; stock arrives through the receipt below.
   insert into products(sku, name, description, price_paise, stock, active, category, subcategory,
    gst_bps, hsn, model_number, reference_mrp_paise)
   values (line.sku, line.name, '', line.selling_price_paise, 0, false,
    nullif(line.category,''), coalesce(nullif(line.subcategory,''),''),
    line.gst_bps, line.hsn, coalesce(nullif(line.model_number,''),''), line.mrp_paise)
   returning id into target;
   created := created + 1;
  else
   -- Replenishment: keep the listing, refresh price and tax classification from this purchase.
   update products set price_paise = line.selling_price_paise,
    reference_mrp_paise = coalesce(line.mrp_paise, reference_mrp_paise),
    hsn = line.hsn, gst_bps = line.gst_bps
   where id = target;
   replenished := replenished + 1;
  end if;

  update supplier_purchase_lines set product_id = target where id = line.id;

  -- stock_receipts.id carries no default, so it is generated here rather than relied upon.
  insert into stock_receipts(id, product_id, supplier, lot_reference, purchase_date, quantity,
   hsn, gst_bps, requested_by, status)
  select gen_random_uuid(), target, s.name, line.lot_reference, p.invoice_date, line.quantity,
   line.hsn, line.gst_bps, who, 'pending'
  from supplier_purchases p join suppliers s on s.id = p.supplier_id
  where p.id = pid
  returning id into rid;

  update supplier_purchase_lines set receipt_id = rid where id = line.id;

  -- Landed cost per piece: the invoice price plus this line's share of freight.
  landed := line.unit_cost_paise + (line.freight_paise / greatest(line.quantity, 1));
  perform review_stock_receipt(who, rid, true, landed, line.gst_bps);

  if publish and line.selling_price_paise > 0 and line.hsn is not null then
   update products set active = true, published_at = coalesce(published_at, now())
    where id = target and stock > 0 and commissioned_from is null;
   if found then published := published + 1; end if;
  end if;
 end loop;

 update supplier_purchases set status = 'approved', reviewed_by = who, reviewed_at = now() where id = pid;
 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_approved',
   jsonb_build_object('purchase', pid, 'created', created, 'replenished', replenished, 'published', published));

 return jsonb_build_object('purchase', pid, 'products_created', created,
  'products_replenished', replenished, 'products_published', published);
end $$;
notify pgrst,'reload schema';
commit;
