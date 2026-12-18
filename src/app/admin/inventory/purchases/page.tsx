import Link from 'next/link';
import {redirect} from 'next/navigation';
import {admin, db, databaseConfigured} from '../../../../lib/db';
import {adminActor} from '../../../../lib/finance-returns';
import {purchaseTotals} from '../../../../lib/purchase-entry-core';

export const dynamic = 'force-dynamic';
export const metadata = {title: 'Supplier purchases | NEW PRATAP TOOL & ABRASIVE'};

const money = (paise: number) => '₹' + (paise / 100).toLocaleString('en-IN', {minimumFractionDigits: 2, maximumFractionDigits: 2});

async function approve(form: FormData) {
  'use server';
  const actor = await adminActor();
  const id = String(form.get('id') ?? '');
  const r = await db().rpc('approve_supplier_purchase', {who: actor, pid: id, publish: form.get('publish')==='yes'});
  redirect('/admin/inventory/purchases?notice=' + (r.error ? 'approve-failed' : 'approved'));
}

async function reject(form: FormData) {
  'use server';
  const actor = await adminActor();
  const id = String(form.get('id') ?? '');
  const r = await db().rpc('reject_supplier_purchase', {who: actor, pid: id, reason: String(form.get('reason') ?? '')});
  redirect('/admin/inventory/purchases?notice=' + (r.error ? 'reject-failed' : 'rejected'));
}

/* The purchase register: every supplier invoice entered, and what it did to the catalogue. */
export default async function Purchases({searchParams}: {searchParams: Promise<{notice?: string}>}) {
  if (!await admin()) redirect('/admin/login');
  const {notice} = await searchParams;

  if (!databaseConfigured()) return <section className="admin-panel">
    <h1>Supplier purchases</h1>
    <p className="admin-warning">Supabase is not configured, so purchases cannot be read.</p>
  </section>;

  let purchases: any[] = [];
  let unavailable = false;
  try {
    const r = await db().from('supplier_purchases')
      .select('id,invoice_number,invoice_date,status,created_at,reviewed_at,review_note,suppliers(name,gstin),supplier_purchase_lines(quantity,unit_cost_paise,freight_paise,gst_bps,selling_price_paise,sku,product_id)')
      .order('created_at', {ascending: false}).limit(200);
    if (r.error) unavailable = true; else purchases = r.data ?? [];
  } catch {unavailable = true;}

  if (unavailable) return <section className="admin-panel">
    <h1>Supplier purchases</h1>
    <p className="admin-warning">Purchases are temporarily unavailable. This is a database problem, not an empty register. Apply migration 062 if you have not yet run <code>npm run db:migrate</code>.</p>
  </section>;

  const notices: Record<string, string> = {
    approved: 'Purchase approved. Stock received into FIFO lots. Review commissioned drafts in Products before publication.',
    rejected: 'Purchase rejected. No stock was received.',
    'approve-failed': 'Approval failed. The purchase was left untouched and no stock was received.',
    'reject-failed': 'Rejection failed. The purchase is unchanged.',
  };

  return <>
    <div className="admin-top">
      <div>
        <small>WORKSPACE / INVENTORY</small>
        <h1>Supplier purchases</h1>
        <p>Enter a supplier invoice once. Approving it receives the stock and publishes the products.</p>
      </div>
      <Link href="/admin/inventory/purchases/new">New purchase</Link>
    </div>

    {notice && <p role="status" className={notice.endsWith('failed') ? 'admin-warning' : 'admin-notice'}>{notices[notice] ?? ''}</p>}

    <section className="admin-panel admin-table-wrap">
      {purchases.length === 0
        ? <p>No supplier purchase has been entered yet. <Link href="/admin/inventory/purchases/new">Enter the first one</Link>.</p>
        : <table>
          <thead><tr>
            <th>Invoice</th><th>Supplier</th><th>Date</th><th>Lines</th><th>Pieces</th>
            <th>Invoice value</th><th>Status</th><th>Action</th>
          </tr></thead>
          <tbody>
            {purchases.map(p => {
              const lines = (p.supplier_purchase_lines ?? []).map((l: any) => ({
                quantity: l.quantity, unit_cost_paise: l.unit_cost_paise,
                freight_paise: l.freight_paise, gst_bps: l.gst_bps, selling_price_paise: l.selling_price_paise,
              }));
              const totals = purchaseTotals(lines);
              const sup = Array.isArray(p.suppliers) ? p.suppliers[0] : p.suppliers;
              return <tr key={p.id}>
                <td>{p.invoice_number}</td>
                <td>{sup?.name ?? '—'}{sup?.gstin ? <><br /><small>{sup.gstin}</small></> : null}</td>
                <td>{p.invoice_date}</td>
                <td>{totals.lines}</td>
                <td>{totals.pieces}</td>
                <td>{money(totals.grossPaise)}</td>
                <td><span className={'pt-purchase-status is-' + p.status}>{p.status}</span>
                  {p.review_note ? <><br /><small>{p.review_note}</small></> : null}</td>
                <td>
                  {p.status === 'draft' && <Link href={'/admin/inventory/purchases/' + p.id}>Continue</Link>}
                  {p.status === 'submitted' && <div className="pt-purchase-review">
                    <form action={approve}><input type="hidden" name="id" value={p.id}/>
                      <label><input type="checkbox" name="publish" value="yes"/> Also publish eligible non-commissioned products</label>
                      <button className="pt-purchase-approve">Approve and receive</button></form>
                    <form action={reject}><input type="hidden" name="id" value={p.id}/>
                      <input name="reason" placeholder="Reason" aria-label="Rejection reason"/>
                      <button>Reject</button></form>
                  </div>}
                  {p.status === 'approved' && <small>Received {p.reviewed_at?.slice(0, 10)}</small>}
                  {p.status === 'rejected' && <small>Rejected</small>}
                </td>
              </tr>;
            })}
          </tbody>
        </table>}
    </section>
  </>;
}
