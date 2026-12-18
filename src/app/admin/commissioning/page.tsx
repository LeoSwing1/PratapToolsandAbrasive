import Link from 'next/link';
import {redirect} from 'next/navigation';
import {admin, db, databaseConfigured} from '../../../lib/db';
import {adminActor} from '../../../lib/finance-returns';
import {draftStatus} from '../../../lib/commissioning-sheet-core';
import CommissioningPicker from './picker';

export const dynamic = 'force-dynamic';
export const metadata = {title: 'Commissioning | NEW PRATAP TOOL & ABRASIVE'};

/* The guided commissioning wizard.

   A connected workspace can hold 169 reviewed catalogue references and still have nothing to
   sell, because every product had to be created by hand. This converts them into drafts in bulk,
   then shows exactly what each draft still needs before it can be published.

   Nothing here invents commercial data. A draft carries no price, no tax rate and no stock until
   the owner supplies them, and publication is refused until it is genuinely sellable. */

async function commission(form: FormData) {
  'use server';
  const actor = await adminActor();
  const keys = String(form.get('keys') ?? '').split('\n').map(k => k.trim()).filter(Boolean);
  if (!keys.length) redirect('/admin/commissioning?notice=none-selected');
  const r = await db().rpc('commission_catalogue_references', {who: actor, keys});
  if (r.error) redirect('/admin/commissioning?notice=failed');
  const {created = 0, skipped = 0} = (r.data ?? {}) as any;
  redirect(`/admin/commissioning?notice=commissioned&created=${created}&skipped=${skipped}`);
}

async function publish(form: FormData) {
  'use server';
  const actor = await adminActor();
  const skus = String(form.get('skus') ?? '').split('\n').map(s => s.trim()).filter(Boolean);
  if (!skus.length) redirect('/admin/commissioning?notice=none-selected');
  const r = await db().rpc('publish_commissioned_products', {who: actor, skus});
  if (r.error) redirect('/admin/commissioning?notice=failed');
  const data = (r.data ?? {}) as any;
  redirect(`/admin/commissioning?notice=published&published=${data.published ?? 0}&blocked=${(data.blocked ?? []).length}`);
}

export default async function Commissioning({searchParams}: {searchParams: Promise<Record<string, string>>}) {
  if (!await admin()) redirect('/admin/login');
  const params = await searchParams;

  if (!databaseConfigured()) return <section className="admin-panel">
    <h1>Commissioning</h1>
    <p className="admin-warning">Supabase is not configured, so the catalogue cannot be read.</p>
  </section>;

  const d = db();
  let status: any = null, pending: any[] = [], drafts: any[] = [];
  let unavailable = false;
  try {
    const [s, p, dr] = await Promise.all([
      d.rpc('commissioning_status'),
      d.from('catalogue_references').select('candidate_key,brand,model,name,category,proposed_sku').order('brand').order('model').limit(1000),
      d.from('products').select('sku,name,hsn,gst_bps,price_paise,stock,reference_mrp_paise').eq('active', false).order('sku').limit(1000),
    ]);
    if (s.error || p.error || dr.error) unavailable = true;
    status = s.data; pending = p.data ?? []; drafts = dr.data ?? [];
  } catch {unavailable = true;}

  if (unavailable) return <section className="admin-panel">
    <h1>Commissioning</h1>
    <p className="admin-warning">The catalogue is temporarily unavailable. This is a database problem, not an empty catalogue. If you have not run <code>npm run db:migrate</code> since upgrading, apply migration 063 first.</p>
  </section>;

  const draftSkus = new Set(drafts.map(x => String(x.sku).toUpperCase()));
  const uncommissioned = pending.filter(r => !draftSkus.has(String(r.proposed_sku).toUpperCase()));
  const ready = drafts.filter(x => draftStatus(x) === 'Ready to publish');

  const notices: Record<string, string> = {
    commissioned: `${params.created ?? 0} draft(s) created, ${params.skipped ?? 0} already existed.`,
    published: `${params.published ?? 0} product(s) published. ${params.blocked ?? 0} were not yet sellable.`,
    'none-selected': 'Nothing was selected.',
    failed: 'The action failed. Nothing was changed.',
  };

  const steps: [string, string, boolean][] = [
    ['1. Create drafts', `${status?.drafts ?? 0} of ${status?.references_total ?? 0} references`, (status?.references_pending ?? 1) === 0],
    ['2. Prices, HSN and GST', `${status?.drafts_priced ?? 0} priced, ${status?.drafts_with_hsn ?? 0} with HSN`, (status?.drafts ?? 0) > 0 && (status?.drafts_priced ?? 0) >= (status?.drafts ?? 0)],
    ['3. Receive stock', `${status?.drafts_with_stock ?? 0} drafts have stock`, (status?.drafts_with_stock ?? 0) > 0],
    ['4. Delivery and billing', `${status?.delivery_zones ?? 0} zones, billing ${status?.billing_approved ? 'approved' : 'not approved'}`, (status?.delivery_zones ?? 0) > 0 && !!status?.billing_approved],
    ['5. Publish', `${status?.sellable ?? 0} sellable products`, (status?.sellable ?? 0) > 0],
  ];

  return <>
    <div className="admin-top">
      <div>
        <small>WORKSPACE / COMMISSIONING</small>
        <h1>Commercial commissioning</h1>
        <p>Turn the reviewed catalogue into sellable products, without retyping it.</p>
      </div>
      <Link href="/admin/launch">Launch readiness</Link>
    </div>

    {params.notice && <p role="status" className={params.notice === 'failed' ? 'admin-warning' : 'admin-notice'}>{notices[params.notice] ?? ''}</p>}

    <section className="admin-panel pt-commission-steps">
      {steps.map(([title, detail, done]) => <div key={title} className={done ? 'is-done' : ''}>
        <span aria-hidden="true">{done ? '✓' : '•'}</span>
        <strong>{title}</strong><small>{detail}</small>
      </div>)}
    </section>

    <section className="admin-panel">
      <h2>Step 1 — Create product drafts</h2>
      <p>
        {uncommissioned.length
          ? `${uncommissioned.length} reviewed model${uncommissioned.length === 1 ? '' : 's'} have no product yet. Select them and create drafts in one action. A draft carries no price and no stock, and is not sellable until you publish it.`
          : 'Every reviewed model already has a product. Nothing to create.'}
      </p>
      {!!uncommissioned.length && <CommissioningPicker
        items={uncommissioned.map(r => ({value: r.candidate_key, label: `${r.brand} ${r.model}`, note: r.name, group: r.brand}))}
        name="keys" action={commission} submitLabel="Create drafts"/>}
    </section>

    <section className="admin-panel">
      <h2>Step 2 — Supply prices, HSN and GST</h2>
      <p>
        Export the drafts, fill in the commercial columns in Excel, and import the same file back.
        Blank cells are left alone, so you can send the sheet out and import it in stages. Nothing
        is filled in for you.
      </p>
      <div className="pt-commission-sheet">
        <a className="pt-commission-export" href="/api/admin/commissioning-sheet">Export sheet ({drafts.length} drafts)</a>
        <form action="/api/admin/commissioning-sheet" method="post" encType="multipart/form-data">
          <input type="file" name="sheet" accept=".csv,text/csv" required aria-label="Filled commissioning sheet"/>
          <button>Import filled sheet</button>
        </form>
      </div>
      <p className="pt-commission-note">
        Prices are in rupees. GST is a percentage: 0, 0.5, 3, 5, 12, 18 or 28. A row whose SKU is
        not already a draft is reported back rather than created.
      </p>
    </section>

    <section className="admin-panel">
      <h2>Step 3 — Receive stock</h2>
      <p>Stock arrives through a supplier purchase, which records the invoice, the lot and the landed cost, and feeds FIFO costing.</p>
      <p><Link href="/admin/inventory/purchases/new">Enter a supplier purchase</Link></p>
    </section>

    <section className="admin-panel admin-table-wrap">
      <h2>Step 4 — What each draft still needs</h2>
      {drafts.length === 0
        ? <p>No drafts yet. Create them in step 1.</p>
        : <table>
          <thead><tr><th>SKU</th><th>Name</th><th>Price</th><th>HSN</th><th>GST</th><th>Stock</th><th>Status</th></tr></thead>
          <tbody>
            {drafts.slice(0, 300).map(x => {
              const state = draftStatus(x);
              return <tr key={x.sku}>
                <td>{x.sku}</td>
                <td>{x.name}</td>
                <td>{Number(x.price_paise) > 0 ? '₹' + (x.price_paise / 100).toFixed(2) : <em>not set</em>}</td>
                <td>{x.hsn || <em>not set</em>}</td>
                <td>{Number(x.gst_bps) > 0 ? x.gst_bps / 100 + '%' : <em>not set</em>}</td>
                <td>{x.stock ?? 0}</td>
                <td><span className={state === 'Ready to publish' ? 'pt-purchase-status is-approved' : 'pt-purchase-status is-draft'}>{state}</span></td>
              </tr>;
            })}
          </tbody>
        </table>}
      {drafts.length > 300 && <p>Showing the first 300 of {drafts.length}. Use the sheet export for the full list.</p>}
    </section>

    <section className="admin-panel">
      <h2>Step 5 — Publish</h2>
      <p>
        {ready.length
          ? `${ready.length} draft${ready.length === 1 ? ' is' : 's are'} complete and can be published. Publishing is refused for anything without a price, a valid HSN code, a GST rate and stock.`
          : 'No draft is complete yet. A product needs a price, a valid HSN code, a GST rate and received stock before it can be published.'}
      </p>
      {!!ready.length && <CommissioningPicker
        items={ready.map(x => ({value: x.sku, label: x.sku, note: x.name, group: 'Ready'}))}
        name="skus" action={publish} submitLabel="Publish selected"/>}
    </section>
  </>;
}
