begin;
-- Read-only assertions; no mock customer, transaction or SKU is inserted.
do $$ begin
 if has_table_privilege('anon','public.marketplace_settings','SELECT') or has_table_privilege('authenticated','public.marketplace_settings','UPDATE') then raise exception 'Marketplace settings exposed'; end if;
 if has_function_privilege('anon','public.marketplace_activity()','EXECUTE') or has_function_privilege('authenticated','public.marketplace_ratings()','EXECUTE') then raise exception 'Marketplace aggregate RPC exposed'; end if;
 if not exists(select 1 from pg_trigger where tgname='product_publication_date' and not tgisinternal) then raise exception 'Missing publication trigger';end if;
 if jsonb_typeof(public.marketplace_activity()) is distinct from 'array' or jsonb_typeof(public.marketplace_ratings()) is distinct from 'array' then raise exception 'Invalid aggregate format'; end if;
 if not exists(select 1 from public.marketplace_settings where id=true) then raise exception 'Missing configuration row';end if;
end $$;
rollback;
