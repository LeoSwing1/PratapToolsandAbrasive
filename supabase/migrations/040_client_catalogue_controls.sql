begin;
-- Explicit owner-approved taxonomy. No inferred brands or product rows.
create table public.shop_brands(id uuid primary key default gen_random_uuid(),name text not null check(length(trim(name)) between 1 and 100),slug text not null unique check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),logo_url text not null default '' check(logo_url='' or logo_url ~ '^https://'),active boolean not null default false,display_order integer not null default 0);
create unique index shop_brands_name_idx on shop_brands(lower(trim(name)));
create table public.shop_categories(id uuid primary key default gen_random_uuid(),parent_id uuid references shop_categories(id),name text not null check(length(trim(name)) between 1 and 100),slug text not null unique check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),active boolean not null default false,display_order integer not null default 0,check(parent_id is distinct from id));
create function public.validate_shop_category() returns trigger language plpgsql set search_path=public as $$
declare ancestor uuid:=new.parent_id; depth integer:=0; begin
 perform pg_advisory_xact_lock(hashtext('shop_category_tree'));
 -- Keep two levels, preventing cycles and orphaned grandchildren.
 if ancestor is not null then
 if exists(select 1 from shop_categories where parent_id=new.id) then raise exception 'Parent has children';end if;
 if not exists(select 1 from shop_categories where id=ancestor and parent_id is null) then raise exception 'Choose a root category';end if;
 end if;return new;end $$;
create trigger shop_category_tree before insert or update on shop_categories for each row execute function validate_shop_category();
alter table public.products add column brand_id uuid references shop_brands(id),add column category_id uuid references shop_categories(id),add column model_number text not null default '' check(length(model_number)<=150),add column owner_featured boolean not null default false,add column specification_images text[] not null default '{}' check(cardinality(specification_images)<=8);
create index products_brand_idx on products(brand_id) where active;
create index products_shop_category_idx on products(category_id) where active;
create table public.catalogue_reviews(candidate_key text primary key check(length(candidate_key) between 1 and 250),stage text not null check(stage in ('catalogue_reference','awaiting_selection','client_selected','awaiting_pricing','awaiting_inventory','awaiting_tax_shipping','ready_for_approval','published','archived')),product_id uuid unique references products(id),notes text not null default '' check(length(notes)<=2000),updated_by uuid not null,updated_at timestamptz not null default now());
create table public.product_costs(product_id uuid primary key references products(id),purchase_paise bigint not null check(purchase_paise>=0),gateway_paise bigint not null check(gateway_paise>=0),shipping_paise bigint not null check(shipping_paise>=0),cod_paise bigint not null check(cod_paise>=0),packaging_paise bigint not null check(packaging_paise>=0),updated_at timestamptz not null default now());
create table public.pricing_audit(id uuid primary key default gen_random_uuid(),product_id uuid not null references products(id),actor uuid not null,before_values jsonb not null,after_values jsonb not null,reason text not null,created_at timestamptz not null default now());
do $$ declare t text;begin foreach t in array array['shop_brands','shop_categories','catalogue_reviews','product_costs','pricing_audit'] loop execute format('alter table %I enable row level security',t);execute format('revoke all on %I from public,anon,authenticated',t);execute format('grant select,insert,update,delete on %I to service_role',t);end loop;end $$;
create trigger shop_brand_signal after insert or update or delete on shop_brands for each statement execute function signal_catalogue();
create trigger shop_category_signal after insert or update or delete on shop_categories for each statement execute function signal_catalogue();
-- One audited pricing transaction. Never import or overwrite inventory through pricing.
create function public.owner_update_prices(rows jsonb,who uuid,why text) returns integer language plpgsql set search_path=public as $$
declare r jsonb;p products%rowtype;old_cost jsonb;new_cost jsonb;pid uuid;n integer:=0;price bigint;mrp bigint;begin
 if not exists(select 1 from admins where user_id=who) or length(trim(coalesce(why,''))) not between 3 and 300 then raise exception 'Forbidden or missing reason';end if;
 if jsonb_typeof(rows)<>'array' or jsonb_array_length(rows) not between 1 and 500 then raise exception 'Invalid price batch';end if;
 if (select count(distinct x->>'id') from jsonb_array_elements(rows) x)<>jsonb_array_length(rows) then raise exception 'Duplicate product';end if;
 for r in select value from jsonb_array_elements(rows) order by value->>'id' loop
 pid:=(r->>'id')::uuid;select * into p from products where id=pid for update;if not found then raise exception 'Product missing';end if;
 if p.price_paise is distinct from (r->>'expected_price')::bigint or p.gst_bps is distinct from (r->>'expected_gst')::integer then raise exception 'Price changed; refresh preview';end if;
 price:=(r->>'price_paise')::bigint;mrp:=(r->>'reference_mrp_paise')::bigint;
 if price is null or price not between 1 and 100000000 or (mrp is not null and (mrp<price or mrp>100000000)) then raise exception 'Invalid selling price or MRP';end if;
 select to_jsonb(c) into old_cost from product_costs c where product_id=pid;
 insert into product_costs(product_id,purchase_paise,gateway_paise,shipping_paise,cod_paise,packaging_paise) values(pid,(r->>'purchase_paise')::bigint,(r->>'gateway_paise')::bigint,(r->>'shipping_paise')::bigint,(r->>'cod_paise')::bigint,(r->>'packaging_paise')::bigint) on conflict(product_id) do update set purchase_paise=excluded.purchase_paise,gateway_paise=excluded.gateway_paise,shipping_paise=excluded.shipping_paise,cod_paise=excluded.cod_paise,packaging_paise=excluded.packaging_paise,updated_at=now() returning to_jsonb(product_costs) into new_cost;
 update products set price_paise=price,reference_mrp_paise=mrp where id=pid;
 insert into pricing_audit(product_id,actor,before_values,after_values,reason) values(pid,who,jsonb_build_object('price',p.price_paise,'mrp',p.reference_mrp_paise,'costs',old_cost),jsonb_build_object('price',price,'mrp',mrp,'costs',new_cost),why);n:=n+1;
 end loop;return n;end $$;
revoke execute on function validate_shop_category(),owner_update_prices(jsonb,uuid,text) from public,anon,authenticated;
grant execute on function owner_update_prices(jsonb,uuid,text) to service_role;

-- Confirmed brand names are navigation metadata only, not stock or commercial records.
insert into shop_brands(name,slug,active,display_order) values ('Bosch','bosch',true,10),('Makita','makita',true,20),('INGCO','ingco',true,30),('ENDICO','endico',false,40);
-- General tools navigation headings are confirmed in the brief, not inventory claims. Other proposed categories start inactive.
insert into shop_categories(name,slug,display_order) values ('Drills','drills',10),('Hammers','hammers',20),('Grinders','grinders',30),('Cutters','cutters',40),('Saws','saws',50),('Woodworking tools','woodworking-tools',60),('Welding equipment','welding-equipment',70),('Cleaning equipment','cleaning-equipment',80),('Automotive tools','automotive-tools',90),('Painting equipment','painting-equipment',100),('Accessories','accessories',110),('Spare parts','spare-parts',120);
insert into shop_categories(parent_id,name,slug,display_order) select id,'Rotary hammers','rotary-hammers',10 from shop_categories where slug='hammers';
insert into shop_categories(parent_id,name,slug,display_order) select id,'Demolition hammers','demolition-hammers',20 from shop_categories where slug='hammers';
update shop_categories set active=true where slug in ('drills','hammers','grinders','cutters','saws','rotary-hammers','demolition-hammers');
create function public.review_catalogue_batch(keys text[],next_stage text,who uuid,note text) returns integer language plpgsql set search_path=public as $$
declare k text;n integer:=0;begin
 if not exists(select 1 from admins where user_id=who) or cardinality(keys) not between 1 and 500 or next_stage not in ('catalogue_reference','awaiting_selection','client_selected','awaiting_pricing','awaiting_inventory','awaiting_tax_shipping','ready_for_approval','archived') then raise exception 'Invalid review action';end if;
 for k in select distinct unnest(keys) order by 1 loop
 insert into catalogue_reviews(candidate_key,stage,updated_by,notes) values(k,next_stage,who,coalesce(note,'')) on conflict(candidate_key) do update set stage=excluded.stage,updated_by=who,notes=excluded.notes,updated_at=now() where catalogue_reviews.product_id is null;
 if not found then raise exception 'Linked products must be managed in the product catalogue';end if;n:=n+1;
 end loop;return n;end $$;
create function public.create_handover_product(candidate text,row_data jsonb,brand uuid,cat uuid,model text,who uuid) returns uuid language plpgsql set search_path=public as $$
declare rv catalogue_reviews%rowtype;pid uuid;ca shop_categories%rowtype;parent_name text;begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 select * into rv from catalogue_reviews where candidate_key=candidate for update;
 if not found or rv.product_id is not null or rv.stage not in ('client_selected','awaiting_pricing','awaiting_inventory','awaiting_tax_shipping','ready_for_approval') then raise exception 'Select this candidate first';end if;
 if not exists(select 1 from shop_brands where id=brand) or length(trim(coalesce(model,''))) not between 1 and 150 then raise exception 'Confirmed brand/model required';end if;
 select * into ca from shop_categories where id=cat;if not found then raise exception 'Approved category required';end if;
 select name into parent_name from shop_categories where id=ca.parent_id;
 lock table products in share row exclusive mode;
 if exists(select 1 from products where brand_id=brand and regexp_replace(upper(model_number),'[^A-Z0-9]','','g')=regexp_replace(upper(model),'[^A-Z0-9]','','g')) then raise exception 'Existing model requires variant review';end if;
 perform import_catalogue_drafts(jsonb_build_array(row_data||jsonb_build_object('category',coalesce(parent_name,ca.name))),who);
 select id into pid from products where lower(sku)=lower(trim(row_data->>'sku'));
 update products set brand_id=brand,category_id=cat,model_number=model,subcategory=case when ca.parent_id is null then '' else ca.name end where id=pid;
 update catalogue_reviews set product_id=pid,stage='awaiting_tax_shipping',updated_by=who,updated_at=now() where candidate_key=candidate;return pid;end $$;
-- Publication is explicit. Linked source candidates must have separately confirmed photo and shipping readiness.
create function public.approve_handover_publication(pid uuid,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) then raise exception 'Forbidden';end if;
 update catalogue_reviews set stage='ready_for_approval',updated_by=who,updated_at=now() where product_id=pid and stage in ('awaiting_tax_shipping','ready_for_approval','archived');if not found then raise exception 'No pending linked candidate';end if;end $$;
create function public.guard_handover_publish() returns trigger language plpgsql set search_path=public as $$ declare rv catalogue_reviews%rowtype;begin
 if new.active and not old.active then
 select * into rv from catalogue_reviews where product_id=new.id for update;
 if found then
 if rv.stage<>'ready_for_approval' or new.price_paise<=0 or new.hsn is null or new.hsn !~ '^[0-9]{4,8}$' or coalesce(cardinality(new.gallery),0)=0 or not exists(select 1 from shop_brands where id=new.brand_id and active) or not exists(select 1 from shop_categories c where c.id=new.category_id and c.active and (c.parent_id is null or exists(select 1 from shop_categories p where p.id=c.parent_id and p.active))) then raise exception 'Catalogue approval, active taxonomy, tax, price and matched photographs required';end if;
 update catalogue_reviews set stage='published',updated_at=now() where product_id=new.id;
 end if;
 elsif old.active and not new.active then update catalogue_reviews set stage='ready_for_approval',updated_at=now() where product_id=new.id and stage='published';end if;return new;end $$;
create trigger handover_publication_guard before update of active on products for each row execute function guard_handover_publish();
revoke execute on function review_catalogue_batch(text[],text,uuid,text),create_handover_product(text,jsonb,uuid,uuid,text,uuid),approve_handover_publication(uuid,uuid),guard_handover_publish() from public,anon,authenticated;
grant execute on function review_catalogue_batch(text[],text,uuid,text),create_handover_product(text,jsonb,uuid,uuid,text,uuid),approve_handover_publication(uuid,uuid) to service_role;

create function public.archive_handover_product(pid uuid,who uuid) returns void language plpgsql set search_path=public as $$ begin
 if not exists(select 1 from admins where user_id=who) or not exists(select 1 from catalogue_reviews where product_id=pid) then raise exception 'Forbidden or unlinked product';end if;
 update products set active=false where id=pid;
 update catalogue_reviews set stage='archived',updated_by=who,updated_at=now() where product_id=pid;
 end $$;
create function public.append_specification_image(pid uuid,image_url text) returns boolean language plpgsql set search_path=public as $$ begin
 if image_url is null or length(image_url)>2048 or image_url !~ '^https://' then raise exception 'Invalid specification image';end if;
 update products set specification_images=array_append(specification_images,image_url) where id=pid and cardinality(specification_images)<8;return found;end $$;
revoke execute on function archive_handover_product(uuid,uuid),append_specification_image(uuid,text) from public,anon,authenticated;
grant execute on function archive_handover_product(uuid,uuid),append_specification_image(uuid,text) to service_role;
commit;
