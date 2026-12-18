import Link from 'next/link';
import {redirect} from 'next/navigation';
import {admin, db, databaseConfigured} from '../../../../lib/db';
import {buildRegister, availablePeriods, availableYears} from '../../../../lib/gst-register-core';
import {rupees} from '../../../../lib/invoice-document-core';

export const dynamic = 'force-dynamic';
export const metadata = {title: 'GST bills | NEW PRATAP TOOL & ABRASIVE'};

/* The owner's GST register: every issued tax invoice, with its split, for a filing period.

   Figures are read from each invoice's immutable snapshot, so a historical rate is shown exactly
   as it was charged. An invoice whose snapshot cannot be read is listed as unreadable rather than
   quietly omitted, because a missing row in a tax register is worse than a visible error. */
export default async function GstBills({searchParams}: {searchParams: Promise<{period?: string; fy?: string}>}) {
  if (!await admin()) redirect('/admin/login');
  const {period = '', fy = ''} = await searchParams;

  if (!databaseConfigured()) return <section className="admin-panel">
    <h1>GST bills</h1>
    <p className="admin-warning">Supabase is not configured, so issued invoices cannot be read.</p>
  </section>;

  let invoices: any[] = [];
  let failed = false;
  try {
    const r = await db().from('invoices').select('number,issued_at,order_id,snapshot').order('issued_at', {ascending: false}).limit(2000);
    if (r.error) failed = true; else invoices = r.data ?? [];
  } catch {failed = true;}

  if (failed) return <section className="admin-panel">
    <h1>GST bills</h1>
    <p className="admin-warning">Invoices are temporarily unavailable. This is a database problem, not an empty register.</p>
  </section>;

  const {rows, totals, unreadable} = buildRegister(invoices, {period: period || undefined, financialYear: fy || undefined});
  const periods = availablePeriods(invoices);
  const years = availableYears(invoices);
  const query = new URLSearchParams({...(period ? {period} : {}), ...(fy ? {fy} : {})}).toString();

  return <>
    <div className="admin-top">
      <div>
        <small>WORKSPACE / BILLING</small>
        <h1>GST bills</h1>
        <p>Every tax invoice issued, with its CGST, SGST and IGST split, for GST filing.</p>
      </div>
      <a href={'/api/admin/gst-register' + (query ? '?' + query : '')}>Export CSV</a>
    </div>

    <section className="admin-panel">
      <form className="admin-form pt-gst-filter" method="get">
        <label>Return period
          <select name="period" defaultValue={period}>
            <option value="">All periods</option>
            {periods.map(p => <option key={p} value={p}>{p}</option>)}
          </select>
        </label>
        <label>Financial year
          <select name="fy" defaultValue={fy}>
            <option value="">All years</option>
            {years.map(y => <option key={y} value={y}>{y}</option>)}
          </select>
        </label>
        <button>Apply</button>
      </form>
      {!!unreadable.length && <p className="admin-warning" role="alert">
        {unreadable.length} invoice snapshot(s) could not be read and are excluded from the totals: {unreadable.join(', ')}.
      </p>}
    </section>

    <section className="admin-panel pt-gst-summary">
      {[
        ['Invoices', String(totals.invoices)],
        ['Taxable value', 'INR ' + rupees(totals.taxablePaise)],
        ['CGST', 'INR ' + rupees(totals.cgstPaise)],
        ['SGST', 'INR ' + rupees(totals.sgstPaise)],
        ['IGST', 'INR ' + rupees(totals.igstPaise)],
        ['Total GST', 'INR ' + rupees(totals.taxPaise)],
        ['Invoice total', 'INR ' + rupees(totals.totalPaise)],
      ].map(([label, value]) => <div key={label}><small>{label}</small><strong>{value}</strong></div>)}
    </section>

    <section className="admin-panel admin-table-wrap">
      <h2>Issued invoices</h2>
      {rows.length === 0
        ? <p>No tax invoice has been issued{period || fy ? ' for this selection' : ' yet'}. Invoices are raised automatically at the billing stage of an order.</p>
        : <table>
          <thead><tr>
            <th>Invoice</th><th>Date</th><th>Order</th><th>Customer</th><th>Supply</th>
            <th>Taxable</th><th>CGST</th><th>SGST</th><th>IGST</th><th>Total</th><th>Payment</th><th>Bill</th>
          </tr></thead>
          <tbody>
            {rows.map(row => <tr key={row.number}>
              <td>{row.number}</td>
              <td>{row.issuedAt.slice(0, 10)}</td>
              <td><Link href={'/admin/orders/' + row.orderId}>{row.orderReference}</Link></td>
              <td>{row.customer}{row.gstin ? <><br /><small>{row.gstin}</small></> : null}</td>
              <td>{row.intraState ? 'Intra-state' : 'Inter-state'}<br /><small>{row.placeOfSupply}</small></td>
              <td>{rupees(row.taxablePaise)}</td>
              <td>{rupees(row.cgstPaise)}</td>
              <td>{rupees(row.sgstPaise)}</td>
              <td>{rupees(row.igstPaise)}</td>
              <td><strong>{rupees(row.totalPaise)}</strong></td>
              <td>{row.paymentMethod} · {row.paymentStatus}</td>
              <td><a href={'/api/admin/invoice/' + row.orderId}>Download</a></td>
            </tr>)}
          </tbody>
        </table>}
    </section>
  </>;
}
