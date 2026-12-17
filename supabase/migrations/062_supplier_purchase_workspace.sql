begin;

-- Master 35: the unified supplier purchase workspace.
--
-- Until now a stock receipt stood alone: one product, a supplier name typed as free text, and no
-- record of the supplier invoice it came from. A distributor buys a dozen lines on one invoice,
-- so this adds the header that was missing, and drives the whole chain from it:
--
--   Supplier purchase -> stock receipt -> owner approval -> FIFO lot -> inventory -> publication
--
-- Existing receipts, lots and the review RPC are untouched. Approval here creates ordinary
-- stock_receipts rows and approves them through the same path the owner already used, so FIFO
-- costing, auditing and stock movement behave exactly as before.

create table public.suppliers (
 id uuid primary key default gen_random_uuid(),
 name text not null check (length(trim(name)) between 2 and 160),
 gstin text check (gstin is null or gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$'),
 address text not null default '',
 contact_name text not null default '',
 phone text not null default '',
 email text not null default '',
 active boolean not null default true,
 created_by uuid references auth.users(id),
 created_at timestamptz not null default now()
);
-- One supplier per name, however it is capitalised, so inline creation cannot make duplicates.
create unique index suppliers_name_key on public.suppliers(lower(trim(name)));

create table public.supplier_purchases (
 id uuid primary key default gen_random_uuid(),
 supplier_id uuid not null references public.suppliers(id),
 invoice_number text not null check (length(trim(invoice_number)) between 1 and 60),
 invoice_date date not null,
 status text not null default 'draft'
  check (status in ('draft','submitted','approved','rejected')),
 notes text not null default '',
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 submitted_at timestamptz,
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 review_note text not null default ''
);
-- The same supplier invoice cannot be entered twice.
create unique index supplier_purchases_invoice_key
 on public.supplier_purchases(supplier_id, lower(trim(invoice_number)));
create index supplier_purchases_status_idx on public.supplier_purchases(status, created_at desc);

create table public.supplier_purchase_lines (
 id uuid primary key default gen_random_uuid(),
 purchase_id uuid not null references public.supplier_purchases(id) on delete cascade,
 -- Null until the product is created at approval; set for a replenishment of an existing product.
 product_id uuid references public.products(id),
 sku text not null check (sku ~ '^[A-Za-z0-9][A-Za-z0-9._-]{1,63}$'),
 name text not null check (length(trim(name)) between 2 and 200),
 brand text not null default '',
 category text not null default '',
 subcategory text not null default '',
 model_number text not null default '',
 hsn text not null check (hsn ~ '^[0-9]{4,8}$'),
 gst_bps integer not null check (gst_bps between 0 and 5000),
 lot_reference text not null check (length(trim(lot_reference)) between 1 and 60),
 quantity integer not null check (quantity between 1 and 100000),
 unit_cost_paise bigint not null check (unit_cost_paise between 0 and 100000000),
 freight_paise bigint not null default 0 check (freight_paise between 0 and 100000000),
 mrp_paise bigint check (mrp_paise is null or mrp_paise between 0 and 100000000),
 selling_price_paise bigint check (selling_price_paise is null or selling_price_paise between 0 and 100000000),
 weight_grams integer check (weight_grams is null or weight_grams between 0 and 2000000),
 length_mm integer check (length_mm is null or length_mm between 0 and 100000),
 width_mm integer check (width_mm is null or width_mm between 0 and 100000),
 height_mm integer check (height_mm is null or height_mm between 0 and 100000),
 warranty_months integer check (warranty_months is null or warranty_months between 0 and 600),
 receipt_id uuid references public.stock_receipts(id),
 created_at timestamptz not null default now()
);
-- A SKU appears once per purchase; two lots of the same model go on one line or two purchases.
create unique index supplier_purchase_lines_sku_key
 on public.supplier_purchase_lines(purchase_id, lower(sku));
create index supplier_purchase_lines_purchase_idx on public.supplier_purchase_lines(purchase_id);

-- A purchase is only editable while it is a draft. Approval must be final, so that an approved
-- purchase always matches the stock it created.
create function public.guard_purchase_editable() returns trigger language plpgsql
 set search_path = public as $$
declare state text;
begin
 select status into state from supplier_purchases
  where id = coalesce(new.purchase_id, old.purchase_id);
 if state = 'draft' then return coalesce(new, old); end if;

 -- Approval stamps each line with the product and receipt it produced. That is the one change
 -- allowed after a draft closes, and only that: every other column must be identical, so an
 -- approved purchase always matches the stock it created.
 if tg_op = 'UPDATE'
    and new.purchase_id = old.purchase_id
    and (to_jsonb(new) - 'product_id' - 'receipt_id') = (to_jsonb(old) - 'product_id' - 'receipt_id') then
  return new;
 end if;

 raise exception 'Purchase lines can only change while the purchase is a draft (status: %)', state
  using errcode = 'check_violation';
end $$;

create trigger purchase_lines_draft_only
 before insert or update or delete on public.supplier_purchase_lines
 for each row execute function public.guard_purchase_editable();

create function public.guard_purchase_status() returns trigger language plpgsql
 set search_path = public as $$
begin
 if old.status in ('approved','rejected') and new.status is distinct from old.status then
  raise exception 'A purchase that is already % cannot be reopened', old.status using errcode = 'check_violation';
 end if;
 return new;
end $$;

create trigger supplier_purchases_final
 before update on public.supplier_purchases
 for each row execute function public.guard_purchase_status();

alter table public.suppliers enable row level security;
alter table public.supplier_purchases enable row level security;
alter table public.supplier_purchase_lines enable row level security;
revoke all on public.suppliers, public.supplier_purchases, public.supplier_purchase_lines
 from anon, authenticated;
grant select, insert, update, delete
 on public.suppliers, public.supplier_purchases, public.supplier_purchase_lines to service_role;

-- Inline supplier creation, idempotent on the name so a double submit cannot duplicate one.
create function public.upsert_supplier(who uuid, payload jsonb) returns uuid
 language plpgsql set search_path = public as $$
declare sid uuid; supplier_name text;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 supplier_name := trim(coalesce(payload->>'name',''));
 if length(supplier_name) < 2 then raise exception 'Supplier name is required'; end if;

 select id into sid from suppliers where lower(trim(name)) = lower(supplier_name);
 if sid is null then
  insert into suppliers(name, gstin, address, contact_name, phone, email, created_by)
   values (supplier_name, nullif(trim(coalesce(payload->>'gstin','')),''),
    coalesce(payload->>'address',''), coalesce(payload->>'contact_name',''),
    coalesce(payload->>'phone',''), coalesce(payload->>'email',''), who)
   returning id into sid;
  insert into commerce_audit(actor, action, detail)
   values (who, 'supplier_created', jsonb_build_object('supplier', sid, 'name', supplier_name));
 else
  -- Only fill blanks; never overwrite details an owner already recorded.
  update suppliers set
   gstin = coalesce(gstin, nullif(trim(coalesce(payload->>'gstin','')),'')),
   address = case when address = '' then coalesce(payload->>'address','') else address end,
   contact_name = case when contact_name = '' then coalesce(payload->>'contact_name','') else contact_name end,
   phone = case when phone = '' then coalesce(payload->>'phone','') else phone end,
   email = case when email = '' then coalesce(payload->>'email','') else email end
  where id = sid;
 end if;
 return sid;
end $$;

-- Save or replace a draft purchase and its lines in one transaction.
create function public.save_supplier_purchase(who uuid, payload jsonb) returns uuid
 language plpgsql set search_path = public as $$
declare pid uuid; sid uuid; line jsonb; existing text;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 if jsonb_typeof(payload->'lines') is distinct from 'array'
    or jsonb_array_length(payload->'lines') not between 1 and 200 then
  raise exception 'A purchase needs between 1 and 200 lines';
 end if;

 sid := upsert_supplier(who, payload->'supplier');
 pid := nullif(payload->>'id','')::uuid;

 if pid is null then
  insert into supplier_purchases(supplier_id, invoice_number, invoice_date, notes, created_by)
   values (sid, trim(payload->>'invoice_number'), (payload->>'invoice_date')::date,
    coalesce(payload->>'notes',''), who)
   returning id into pid;
 else
  select status into existing from supplier_purchases where id = pid for update;
  if existing is distinct from 'draft' then raise exception 'Only a draft purchase can be edited'; end if;
  update supplier_purchases set supplier_id = sid, invoice_number = trim(payload->>'invoice_number'),
   invoice_date = (payload->>'invoice_date')::date, notes = coalesce(payload->>'notes','')
   where id = pid;
  delete from supplier_purchase_lines where purchase_id = pid;
 end if;

 for line in select * from jsonb_array_elements(payload->'lines') loop
  insert into supplier_purchase_lines(
   purchase_id, product_id, sku, name, brand, category, subcategory, model_number,
   hsn, gst_bps, lot_reference, quantity, unit_cost_paise, freight_paise,
   mrp_paise, selling_price_paise, weight_grams, length_mm, width_mm, height_mm, warranty_months)
  values (pid, nullif(line->>'product_id','')::uuid, trim(line->>'sku'), trim(line->>'name'),
   coalesce(line->>'brand',''), coalesce(line->>'category',''), coalesce(line->>'subcategory',''),
   coalesce(line->>'model_number',''), trim(line->>'hsn'), (line->>'gst_bps')::int,
   trim(line->>'lot_reference'), (line->>'quantity')::int, (line->>'unit_cost_paise')::bigint,
   coalesce((line->>'freight_paise')::bigint, 0),
   nullif(line->>'mrp_paise','')::bigint, nullif(line->>'selling_price_paise','')::bigint,
   nullif(line->>'weight_grams','')::int, nullif(line->>'length_mm','')::int,
   nullif(line->>'width_mm','')::int, nullif(line->>'height_mm','')::int,
   nullif(line->>'warranty_months','')::int);
 end loop;

 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_saved', jsonb_build_object('purchase', pid, 'lines', jsonb_array_length(payload->'lines')));
 return pid;
end $$;

create function public.submit_supplier_purchase(who uuid, pid uuid) returns void
 language plpgsql set search_path = public as $$
declare state text; incomplete int;
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 select status into state from supplier_purchases where id = pid for update;
 if state is distinct from 'draft' then raise exception 'Only a draft purchase can be submitted'; end if;

 -- A line without a selling price cannot become sellable, so it is refused here rather than
 -- producing an unsellable published product later.
 select count(*) into incomplete from supplier_purchase_lines
  where purchase_id = pid and (selling_price_paise is null or selling_price_paise <= 0);
 if incomplete > 0 then
  raise exception 'Every line needs a selling price before submission (% incomplete)', incomplete;
 end if;

 update supplier_purchases set status = 'submitted', submitted_at = now() where id = pid;
 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_submitted', jsonb_build_object('purchase', pid));
end $$;

create function public.reject_supplier_purchase(who uuid, pid uuid, reason text) returns void
 language plpgsql set search_path = public as $$
begin
 if not exists (select 1 from admins where user_id = who) then raise exception 'Forbidden'; end if;
 update supplier_purchases set status = 'rejected', reviewed_by = who, reviewed_at = now(),
  review_note = coalesce(reason,'') where id = pid and status = 'submitted';
 if not found then raise exception 'Only a submitted purchase can be rejected'; end if;
 insert into commerce_audit(actor, action, detail)
  values (who, 'supplier_purchase_rejected', jsonb_build_object('purchase', pid));
end $$;

-- Approval: the whole chain, in one transaction. Either every line receives stock and publishes,
-- or none does.
create function public.approve_supplier_purchase(who uuid, pid uuid, publish boolean default true)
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
    where id = target and stock > 0;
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

revoke all on function public.upsert_supplier(uuid,jsonb), public.save_supplier_purchase(uuid,jsonb),
 public.submit_supplier_purchase(uuid,uuid), public.reject_supplier_purchase(uuid,uuid,text),
 public.approve_supplier_purchase(uuid,uuid,boolean), public.guard_purchase_editable(),
 public.guard_purchase_status()
 from public, anon, authenticated;
grant execute on function public.upsert_supplier(uuid,jsonb), public.save_supplier_purchase(uuid,jsonb),
 public.submit_supplier_purchase(uuid,uuid), public.reject_supplier_purchase(uuid,uuid,text),
 public.approve_supplier_purchase(uuid,uuid,boolean) to service_role;

commit;
