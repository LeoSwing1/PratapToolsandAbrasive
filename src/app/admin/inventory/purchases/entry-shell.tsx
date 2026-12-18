import {redirect} from 'next/navigation';
import {admin, db, databaseConfigured} from '../../../../lib/db';
import {adminActor} from '../../../../lib/finance-returns';
import PurchaseWorkspace, {type KnownProduct, type KnownSupplier} from './workspace';

/* Shared by "new purchase" and "continue a draft": both render the same workspace, so the entry
   rules exist in exactly one place. */
export default async function PurchaseEntry({purchaseId}: {purchaseId: string | null}) {
  if (!await admin()) redirect('/admin/login');

  if (!databaseConfigured()) return <section className="admin-panel">
    <h1>New purchase</h1>
    <p className="admin-warning">Supabase is not configured, so a purchase cannot be saved.</p>
  </section>;

  const d = db();
  let products: KnownProduct[] = [], suppliers: KnownSupplier[] = [];
  let brands: string[] = [], categories: string[] = [];
  let unavailable = false;
  try {
    const [p, s, b, c] = await Promise.all([
      d.from('products').select('id,sku,name,hsn,hsn_needs_confirmation,gst_bps,price_paise,stock,model_number,category').order('sku').limit(1000),
      d.from('suppliers').select('id,name,gstin,phone,address').eq('active', true).order('name').limit(500),
      d.from('shop_brands').select('name').eq('active', true).order('name').limit(200),
      d.from('shop_categories').select('name').eq('active', true).order('name').limit(200),
    ]);
    if (p.error || s.error) unavailable = true;
    products = (p.data ?? []) as KnownProduct[];
    suppliers = (s.data ?? []) as KnownSupplier[];
    brands = (b.data ?? []).map((x: any) => x.name);
    categories = (c.data ?? []).map((x: any) => x.name);
  } catch {unavailable = true;}

  if (unavailable) return <section className="admin-panel">
    <h1>New purchase</h1>
    <p className="admin-warning">The catalogue is temporarily unavailable, so a purchase cannot be entered safely right now. This is a database problem, not an empty catalogue.</p>
  </section>;

  let initial = {id: null as string | null, supplier: {name: ''}, invoice_number: '', invoice_date: '', notes: '', lines: [] as any[]};
  if (purchaseId) {
    const r = await d.from('supplier_purchases')
      .select('id,invoice_number,invoice_date,notes,status,suppliers(name,gstin,phone,address),supplier_purchase_lines(*)')
      .eq('id', purchaseId).maybeSingle();
    if (r.error || !r.data) redirect('/admin/inventory/purchases?notice=missing');
    if (r.data.status !== 'draft') redirect('/admin/inventory/purchases');
    initial = {
      id: r.data.id,
      // A PostgREST embed returns an array even for a single parent row.
      supplier: (Array.isArray(r.data.suppliers) ? r.data.suppliers[0] : r.data.suppliers) ?? {name: ''},
      invoice_number: r.data.invoice_number,
      invoice_date: r.data.invoice_date,
      notes: r.data.notes ?? '',
      lines: (r.data.supplier_purchase_lines ?? []).map((l: any) => ({...l, gst_bps: l.gst_bps})),
    };
  }

  async function saveAction(payload: string) {
    'use server';
    try {
      const actor = await adminActor();
      const r = await db().rpc('save_supplier_purchase', {who: actor, payload: JSON.parse(payload)});
      if (r.error) return {ok: false, error: r.error.message.includes('duplicate key')
        ? 'This supplier invoice number has already been entered.' : r.error.message};
      return {ok: true, id: r.data as string};
    } catch (error) {
      return {ok: false, error: error instanceof Error ? error.message : 'The purchase could not be saved.'};
    }
  }

  async function submitAction(id: string) {
    'use server';
    try {
      const actor = await adminActor();
      const r = await db().rpc('submit_supplier_purchase', {who: actor, pid: id});
      return r.error ? {ok: false, error: r.error.message} : {ok: true};
    } catch (error) {
      return {ok: false, error: error instanceof Error ? error.message : 'The purchase could not be submitted.'};
    }
  }

  return <>
    <div className="admin-top">
      <div>
        <small>WORKSPACE / INVENTORY</small>
        <h1>{purchaseId ? 'Continue purchase' : 'New supplier purchase'}</h1>
        <p>Supplier invoice to stock to storefront, in one entry.</p>
      </div>
      <a href="/admin/inventory/purchases">All purchases</a>
    </div>
    <PurchaseWorkspace products={products} suppliers={suppliers} brands={brands} categories={categories}
      initial={initial} saveAction={saveAction} submitAction={submitAction}/>
  </>;
}
