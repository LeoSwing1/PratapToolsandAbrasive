begin;

-- Master 35: commercial commissioning.
--
-- A connected workspace can hold 169 reviewed catalogue references and still have zero sellable
-- products, because every product had to be created by hand. This converts selected references
-- into product drafts in bulk, so the owner fills in commercial detail rather than retyping a
-- catalogue.
--
-- A draft is an ordinary product row with active = false and no stock. It is not sellable and
-- does not appear on the storefront. It becomes sellable only when it has a price, an HSN code
-- and received stock, and only when the owner publishes it.

-- Where a product came from, so commissioning is traceable and repeatable.
alter table public.products add column if not exists commissioned_from text;
comment on column public.products.commissioned_from is
 'candidate_key of the catalogue reference this draft was commissioned from, when applicable.';
create index if not exists products_commissioned_idx on public.products(commissioned_from)
 where commissioned_from is not null;

-- Create drafts from reviewed references. Existing SKUs are skipped, never overwritten, so the
-- action is safe to repeat and cannot damage a product the owner has already configured.
create or replace function public.commission_catalogue_references(who uuid, keys text[])
 returns jsonb language plpgsql set search_path = public as $$
declare created int := 0; skipped int := 0; r record;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if keys is null or array_length(keys, 1) is null then raise exception 'Select at least one model'; end if;
 if array_length(keys, 1) > 500 then raise exception 'Select at most 500 models at a time'; end if;

 for r in
  select c.candidate_key, c.proposed_sku, c.name, c.brand, c.model, c.category
  from catalogue_references c
  where c.candidate_key = any(keys)
  order by c.brand, c.model
 loop
  if exists (select 1 from products p where lower(p.sku) = lower(r.proposed_sku)) then
   skipped := skipped + 1;
   continue;
  end if;

  -- price 0, stock 0, inactive: a draft, deliberately not sellable.
  insert into products(sku, name, description, price_paise, stock, active, category,
   subcategory, gst_bps, hsn, model_number, commissioned_from)
  values (r.proposed_sku, r.name, '', 0, 0, false, coalesce(r.category, 'Tools'), '',
   0, null, coalesce(r.model, ''), r.candidate_key);
  created := created + 1;
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'catalogue_commissioned',
   jsonb_build_object('requested', array_length(keys, 1), 'created', created, 'skipped', skipped));

 return jsonb_build_object('requested', array_length(keys, 1), 'created', created, 'skipped', skipped);
end $$;

-- Apply commercial detail to drafts in bulk, from the workspace or an imported spreadsheet.
-- Only the keys actually supplied are written: a blank cell leaves the stored value alone rather
-- than clearing it, so a partially filled sheet cannot wipe work already done.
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
  select p.id into target from products p where upper(p.sku) = target_sku;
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

-- Publish drafts the owner has approved. A product is refused unless it is genuinely sellable:
-- a price, a valid HSN code, a GST rate and stock on hand. Nothing is published on its behalf.
create or replace function public.publish_commissioned_products(who uuid, skus text[])
 returns jsonb language plpgsql set search_path = public as $$
declare published int := 0; blocked jsonb := '[]'::jsonb; p products%rowtype; reasons text[];
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if skus is null or array_length(skus, 1) is null then raise exception 'Select at least one product'; end if;

 for p in select * from products where upper(sku) = any (select upper(unnest(skus))) for update loop
  reasons := array[]::text[];
  if coalesce(p.price_paise, 0) <= 0 then reasons := array_append(reasons, 'no selling price'); end if;
  if p.hsn is null or p.hsn !~ '^[0-9]{4,8}$' then reasons := array_append(reasons, 'no valid HSN code'); end if;
  if coalesce(p.gst_bps, 0) <= 0 then reasons := array_append(reasons, 'no GST rate'); end if;
  if coalesce(p.stock, 0) <= 0 then reasons := array_append(reasons, 'no stock received'); end if;

  if array_length(reasons, 1) is null then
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

-- One read for the commissioning dashboard.
create or replace function public.commissioning_status() returns jsonb language sql stable
 set search_path = public as $$
 select jsonb_build_object(
  'references_total',   (select count(*) from catalogue_references),
  'references_reviewed',(select count(*) from catalogue_references where visible),
  'references_pending', (select count(*) from catalogue_references c
     where not exists (select 1 from products p where lower(p.sku) = lower(c.proposed_sku))),
  'drafts',             (select count(*) from products where not active),
  'drafts_priced',      (select count(*) from products where not active and coalesce(price_paise,0) > 0),
  'drafts_with_hsn',    (select count(*) from products where not active and hsn ~ '^[0-9]{4,8}$'),
  'drafts_with_stock',  (select count(*) from products where not active and coalesce(stock,0) > 0),
  'drafts_ready',       (select count(*) from products where not active and coalesce(price_paise,0) > 0
     and hsn ~ '^[0-9]{4,8}$' and coalesce(gst_bps,0) > 0 and coalesce(stock,0) > 0),
  'published',          (select count(*) from products where active),
  'sellable',           (select count(*) from products where active and coalesce(stock,0) > 0 and coalesce(price_paise,0) > 0),
  'delivery_zones',     (select count(*) from delivery_zones where active),
  'billing_approved',   coalesce((select approved and fee_policy_approved from billing_settings where id), false)
 )
$$;

revoke all on function public.commission_catalogue_references(uuid,text[]),
 public.bulk_update_product_commercials(uuid,jsonb),
 public.publish_commissioned_products(uuid,text[]),
 public.commissioning_status()
 from public, anon, authenticated;
grant execute on function public.commission_catalogue_references(uuid,text[]),
 public.bulk_update_product_commercials(uuid,jsonb),
 public.publish_commissioned_products(uuid,text[]),
 public.commissioning_status() to service_role;

commit;
