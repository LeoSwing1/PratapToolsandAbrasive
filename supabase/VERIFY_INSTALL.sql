-- Read-only; run after successful fresh installation or incremental migrations 015–016.
select public.launch_readiness() as launch_readiness;
select tablename,rowsecurity as rls_enabled,
  has_table_privilege('service_role',format('public.%I',tablename),'SELECT') as server_can_read,
  has_table_privilege('anon',format('public.%I',tablename),'SELECT') as anonymous_grant
from pg_tables where schemaname='public' and tablename in ('admins','products','orders','order_items','jobs','carts','delivery_zones','invoices','owner_alerts','print_jobs','shipment_packages','shipments','finance_entries','return_requests','refund_jobs','billing_destinations','fulfillment_rules','operation_signals') order by tablename;
select has_function_privilege('anon','public.launch_readiness()','EXECUTE') as anonymous_launch_rpc,
       has_function_privilege('authenticated','public.import_delivery_policy(jsonb,uuid)','EXECUTE') as customer_import_rpc,
       has_function_privilege('service_role','public.launch_readiness()','EXECUTE') as server_launch_rpc;
-- Expect false, false, true. Checkout should remain disabled until approved setup is completed.

select public.workspace_overview() as operational_overview;
select has_function_privilege('authenticated','public.activate_commerce_workspace(uuid,boolean,boolean)','EXECUTE') as customer_activation_rpc, has_function_privilege('service_role','public.activate_commerce_workspace(uuid,boolean,boolean)','EXECUTE') as server_activation_rpc;

-- RC3 runtime seed and required singleton configuration checks.
select public.commerce_runtime_ready() as required_runtime_rows_present;
select has_function_privilege('anon','public.commerce_runtime_ready()','EXECUTE') as anonymous_runtime_rpc, has_function_privilege('service_role','public.commerce_runtime_ready()','EXECUTE') as server_runtime_rpc;

-- RC4 synchronization permissions and publication membership.
select tablename from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename in ('catalogue_signals','operation_signals','customer_sync_signals') order by tablename;
select has_table_privilege('anon','public.customer_carts','SELECT') as public_account_carts,has_table_privilege('anon','public.customer_sync_signals','SELECT') as public_customer_events,has_function_privilege('authenticated','public.save_cart_revision(uuid,uuid,jsonb)','EXECUTE') as direct_customer_cart_write,has_function_privilege('service_role','public.save_cart_revision(uuid,uuid,jsonb)','EXECUTE') as server_cart_write;
-- Expect false,false,false,true and three publication rows.

-- RC9 product merchandising: expect six presentation columns.
select column_name from information_schema.columns where table_schema='public' and table_name='products' and column_name in ('reference_mrp_paise','subcategory','specifications','variant_group','variant_label','product_video_url') order by column_name;

-- RC11: private owner reports and recovery RPC.
select to_regclass('public.owner_daily_reports') as report_table,has_function_privilege('anon','public.repair_local_automation()','EXECUTE') as anonymous_recovery,has_function_privilege('service_role','public.repair_local_automation()','EXECUTE') as server_recovery;

-- RC13: partial credits, settlement correction, measured packing profile reuse. Read-only.
select to_regclass('public.credit_notes_item_idx') as credit_note_line_index,
 has_function_privilege('anon','public.revise_settlement_batch(uuid,uuid[],text,uuid)','EXECUTE') as public_settlement_revision,
 has_function_privilege('service_role','public.revise_settlement_batch(uuid,uuid[],text,uuid)','EXECUTE') as server_settlement_revision,
 has_function_privilege('authenticated','public.learn_mixed_package_from_order(uuid,integer[],integer,uuid)','EXECUTE') as customer_package_approval,
 has_function_privilege('service_role','public.learn_mixed_package_from_order(uuid,integer[],integer,uuid)','EXECUTE') as server_package_approval;
-- Expect index present, false, true, false, true.

-- Department access is server-only.
select to_regclass('public.staff_stock_requests') as stock_requests,
 has_function_privilege('authenticated','public.department_queue(uuid,text,uuid)','EXECUTE') as direct_customer_queue,
 has_function_privilege('service_role','public.department_queue(uuid,text,uuid)','EXECUTE') as server_queue;

select to_regclass('public.training_runs') as training_runs,to_regclass('public.training_events') as training_events,to_regprocedure('public.owner_staff_directory(uuid)') as employee_directory;

-- Merchant profile: expect table present, direct access false, service role true.
select to_regclass('public.merchant_profile') as merchant_profile, has_table_privilege('authenticated','public.merchant_profile','SELECT') as direct_customer_profile, has_function_privilege('service_role','public.save_merchant_profile(uuid,text,text,text,text,text,text,boolean,boolean,boolean)','EXECUTE') as server_profile_write;

-- FIFO inventory: tables present, client cost reads denied, service-role reporting available.
select to_regclass('public.inventory_lots') as fifo_lots,to_regclass('public.inventory_lot_movements') as fifo_movements,
 has_table_privilege('anon','public.inventory_lots','SELECT') as anonymous_cost_read,
 has_table_privilege('authenticated','public.inventory_lot_movements','SELECT') as customer_cost_read,
 has_function_privilege('service_role','public.inventory_order_costs(uuid,date,date)','EXECUTE') as server_cost_report;
