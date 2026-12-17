begin;

-- Master 33: the guided launch control centre has to tell the owner *why* a step is blocked and
-- which field fixes it, not only that something is wrong.
--
-- This is deliberately a second, additive function rather than a rewrite of launch_readiness():
-- the existing checklist keeps working untouched, and a workspace that has not yet applied this
-- migration shows the new rows as "not available" instead of failing.
--
-- plpgsql, not sql, because the migration bookkeeping table is created by scripts/db-migrate.mjs
-- rather than by a migration, so it is absent on a database set up another way. A planner-time
-- reference would make the whole function unusable there; to_regclass keeps it optional.
create function public.launch_readiness_detail() returns jsonb language plpgsql stable
 set search_path = public as $$
declare
 schema_version integer := null;
begin
 if to_regclass('pratap_internal.migrations') is not null then
  execute 'select count(*)::int from pratap_internal.migrations' into schema_version;
 end if;

 return jsonb_build_object(
  -- Business identity, as it appears on the storefront, invoices and emails.
  'seller_name',       (select nullif(trim(seller_name),'')    from billing_settings where id),
  'seller_address',    (select nullif(trim(seller_address),'') from billing_settings where id),
  'seller_gstin',      (select nullif(trim(gstin),'')          from billing_settings where id),
  'seller_state_code', (select nullif(trim(state_code),'')     from billing_settings where id),
  'support_email',     (select nullif(trim(coalesce(support_email,'')),'') from storefront_content where id),
  'support_phone',     (select nullif(trim(coalesce(support_phone,'')),'') from storefront_content where id),

  -- Catalogue completeness, counted over published products only.
  -- gallery is text[]; specifications is jsonb. Both are counted as "present when non-empty".
  'products_with_photo',    (select count(*) from products
      where active and coalesce(array_length(gallery,1),0) > 0),
  'products_missing_photo', (select count(*) from products
      where active and coalesce(array_length(gallery,1),0) = 0),
  'products_missing_specs', (select count(*) from products
      where active and coalesce(jsonb_array_length(coalesce(specifications,'[]'::jsonb)),0) = 0),
  'products_missing_price', (select count(*) from products where active and coalesce(price_paise,0) <= 0),
  'products_out_of_stock',  (select count(*) from products where active and coalesce(stock,0) <= 0),

  -- Reference catalogue: reviewed models, and how many have reached the sellable catalogue.
  'reference_models',     (select count(*) from catalogue_references),
  'reference_reviewed',   (select count(*) from catalogue_references where visible),
  'reference_with_photo', (select count(*) from catalogue_references where image_path is not null),
  'reference_published',  (select count(*) from catalogue_references r
      where exists (select 1 from products p where p.active and upper(p.sku) = upper(r.proposed_sku))),

  -- Who can operate the workspace besides the owner.
  'staff_accounts', (select count(*) from staff_access where enabled),

  -- Applied migrations, so the dashboard can say plainly that the database is behind the code.
  'schema_version', schema_version
 );
end $$;

revoke all on function public.launch_readiness_detail() from public, anon, authenticated;
grant execute on function public.launch_readiness_detail() to service_role;

comment on function public.launch_readiness_detail() is
 'Owner launch control centre detail. Service role only. Contains no customer information.';

commit;
