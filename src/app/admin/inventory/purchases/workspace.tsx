'use client';
import {useMemo, useState, useTransition} from 'react';
import {
  purchaseProblems, purchaseTotals, lineMoney, purchasePayload, GST_RATES_BPS,
  type PurchaseLineInput, type Problem,
} from '../../../../lib/purchase-entry-core';

export type KnownProduct = {
  id: string; sku: string; name: string; hsn: string | null; hsn_needs_confirmation:boolean; gst_bps: number | null;
  price_paise: number; stock: number; model_number: string; category: string | null;
};
export type KnownSupplier = {id: string; name: string; gstin: string | null; phone: string; address: string};

const money = (paise: number | null) => paise === null ? '—' : '₹' + (paise / 100).toLocaleString('en-IN', {minimumFractionDigits: 2, maximumFractionDigits: 2});
const rupeeInput = (paise: unknown) => paise === null || paise === undefined || paise === '' ? '' : String(Number(paise) / 100);
const toPaise = (rupees: string) => rupees.trim() === '' ? '' : String(Math.round(Number(rupees) * 100));

const blankLine = (): PurchaseLineInput => ({
  sku: '', name: '', brand: '', category: '', subcategory: '', model_number: '',
  hsn: '', gst_bps: '', lot_reference: '', quantity: '', unit_cost_paise: '', freight_paise: '0',
  mrp_paise: '', selling_price_paise: '', weight_grams: '', warranty_months: '', product_id: null,
});

/* The supplier purchase workspace.

   One screen covers the whole entry: supplier (existing or new), the supplier invoice, and every
   product on it. Picking an existing product fills its saved details, so replenishing stock never
   means recreating a listing. Totals, GST and expected margin update as the owner types, and the
   problems panel names each missing field with the action that fixes it — the same rules the
   server applies, so the screen can never promise something the server will refuse. */
export default function PurchaseWorkspace({
  products, suppliers, brands, categories, initial, saveAction, submitAction,
}: {
  products: KnownProduct[]; suppliers: KnownSupplier[]; brands: string[]; categories: string[];
  initial: {id: string | null; supplier: any; invoice_number: string; invoice_date: string; notes: string; lines: PurchaseLineInput[]};
  saveAction: (payload: string) => Promise<{ok: boolean; id?: string; error?: string}>;
  submitAction: (id: string) => Promise<{ok: boolean; error?: string}>;
}) {
  const [supplier, setSupplier] = useState(initial.supplier);
  const [invoiceNumber, setInvoiceNumber] = useState(initial.invoice_number);
  const [invoiceDate, setInvoiceDate] = useState(initial.invoice_date);
  const [notes, setNotes] = useState(initial.notes);
  const [lines, setLines] = useState<PurchaseLineInput[]>(initial.lines.length ? initial.lines : [blankLine()]);
  const [purchaseId, setPurchaseId] = useState(initial.id);
  const [message, setMessage] = useState<{kind: 'ok' | 'error'; text: string} | null>(null);
  const [showProblems, setShowProblems] = useState(false);
  const [pending, start] = useTransition();

  const input = {id: purchaseId, supplier, invoice_number: invoiceNumber, invoice_date: invoiceDate, notes, lines};
  const problems = useMemo(() => purchaseProblems(input), [supplier, invoiceNumber, invoiceDate, lines]);
  const totals = useMemo(() => purchaseTotals(lines), [lines]);

  const setLine = (index: number, patch: Partial<PurchaseLineInput>) =>
    setLines(current => current.map((line, i) => i === index ? {...line, ...patch} : line));

  /* Choosing an existing product fills what is already known about it, so a replenishment needs
     only a lot number, a quantity and a price. */
  const pickProduct = (index: number, productId: string) => {
    const product = products.find(p => p.id === productId);
    if (!product) {setLine(index, {product_id: null}); return;}
    setLine(index, {
      product_id: product.id, sku: product.sku, name: product.name,
      hsn: product.hsn_needs_confirmation?'':product.hsn??'',
      gst_bps: product.hsn_needs_confirmation?'':product.gst_bps||'',
      model_number: product.model_number ?? '', category: product.category ?? '',
      selling_price_paise: product.price_paise ? String(product.price_paise) : '',
    });
  };

  const pickSupplier = (id: string) => {
    const found = suppliers.find(s => s.id === id);
    setSupplier(found ? {name: found.name, gstin: found.gstin ?? '', phone: found.phone, address: found.address} : {name: ''});
  };

  const save = (then?: 'submit') => start(async () => {
    setMessage(null);
    if (then === 'submit' && problems.length) {setShowProblems(true); return;}
    const result = await saveAction(JSON.stringify(purchasePayload(input)));
    if (!result.ok || !result.id) {setMessage({kind: 'error', text: result.error ?? 'The purchase could not be saved.'}); return;}
    setPurchaseId(result.id);
    if (then !== 'submit') {setMessage({kind: 'ok', text: 'Draft saved. You can come back to it later.'}); return;}
    const submitted = await submitAction(result.id);
    setMessage(submitted.ok
      ? {kind: 'ok', text: 'Submitted for approval. The owner can receive stock and choose whether to publish.'}
      : {kind: 'error', text: submitted.error ?? 'The purchase could not be submitted.'});
  });

  const lineProblems = (n: number) => problems.filter(p => p.line === n);

  return <>
    {message && <p role="status" className={message.kind === 'ok' ? 'admin-notice' : 'admin-warning'}>{message.text}</p>}

    <section className="admin-panel">
      <h2>Supplier and invoice</h2>
      <div className="pt-purchase-grid">
        <label>Existing supplier
          <select value={suppliers.find(s => s.name === supplier?.name)?.id ?? ''} onChange={e => pickSupplier(e.target.value)}>
            <option value="">New supplier…</option>
            {suppliers.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}
          </select>
        </label>
        <label>Supplier name
          <input value={supplier?.name ?? ''} onChange={e => setSupplier({...supplier, name: e.target.value})} placeholder="Delta Power Tools"/>
        </label>
        <label>Supplier GSTIN
          <input value={supplier?.gstin ?? ''} onChange={e => setSupplier({...supplier, gstin: e.target.value.toUpperCase()})} placeholder="Optional" maxLength={15}/>
        </label>
        <label>Supplier phone
          <input value={supplier?.phone ?? ''} onChange={e => setSupplier({...supplier, phone: e.target.value})}/>
        </label>
        <label>Supplier address
          <input value={supplier?.address ?? ''} onChange={e => setSupplier({...supplier, address: e.target.value})}/>
        </label>
        <label>Invoice number
          <input value={invoiceNumber} onChange={e => setInvoiceNumber(e.target.value)} placeholder="DPT/2026/5512"/>
        </label>
        <label>Invoice date
          <input type="date" value={invoiceDate} onChange={e => setInvoiceDate(e.target.value)}/>
        </label>
        <label>Notes
          <input value={notes} onChange={e => setNotes(e.target.value)} placeholder="Optional"/>
        </label>
      </div>
    </section>

    <section className="admin-panel">
      <h2>Products on this invoice <small>{lines.length} line{lines.length === 1 ? '' : 's'}</small></h2>

      {lines.map((line, index) => {
        const n = index + 1;
        const money$ = lineMoney(line);
        const issues = lineProblems(n);
        return <div key={index} className={'pt-purchase-line' + (issues.length ? ' has-problem' : '')}>
          <div className="pt-purchase-line-head">
            <strong>Line {n}</strong>
            {line.product_id && <span className="pt-purchase-tag">Replenishing an existing product</span>}
            {lines.length > 1 && <button type="button" onClick={() => setLines(c => c.filter((_, i) => i !== index))}>Remove</button>}
          </div>

          <div className="pt-purchase-grid">
            <label>Existing product
              <select value={line.product_id ?? ''} onChange={e => pickProduct(index, e.target.value)}>
                <option value="">New product…</option>
                {products.map(p => <option key={p.id} value={p.id}>{p.sku} — {p.name} (stock {p.stock})</option>)}
              </select>
            </label>
            <label>SKU
              <input value={line.sku ?? ''} onChange={e => setLine(index, {sku: e.target.value})} readOnly={!!line.product_id} placeholder="PT-BOSCH-GWS600"/>
            </label>
            <label>Product name
              <input value={line.name ?? ''} onChange={e => setLine(index, {name: e.target.value})}/>
            </label>
            <label>Brand
              <input list="pt-brands" value={line.brand ?? ''} onChange={e => setLine(index, {brand: e.target.value})}/>
            </label>
            <label>Category
              <input list="pt-categories" value={line.category ?? ''} onChange={e => setLine(index, {category: e.target.value})}/>
            </label>
            <label>Model number
              <input value={line.model_number ?? ''} onChange={e => setLine(index, {model_number: e.target.value})}/>
            </label>
            <label>HSN
              {products.find(p=>p.id===line.product_id)?.hsn_needs_confirmation&&<small>Previous lot sold out. Confirm HSN and GST from this invoice.</small>}
              <input value={line.hsn ?? ''} onChange={e => setLine(index, {hsn: e.target.value})} placeholder="84672900"/>
            </label>
            <label>GST rate
              <select value={String(line.gst_bps ?? '')} onChange={e => setLine(index, {gst_bps: e.target.value===''?'':Number(e.target.value)})}>
                <option value="">Select GST</option>
                {GST_RATES_BPS.map(bps => <option key={bps} value={bps}>{bps / 100}%</option>)}
              </select>
            </label>
            <label>Lot number
              <input value={line.lot_reference ?? ''} onChange={e => setLine(index, {lot_reference: e.target.value})} placeholder="LOT-A1"/>
            </label>
            <label>Total pieces
              <input type="number" min={1} value={String(line.quantity ?? '')} onChange={e => setLine(index, {quantity: e.target.value})}/>
            </label>
            <label>Purchase price per piece (₹)
              <input type="number" step="0.01" min={0} value={rupeeInput(line.unit_cost_paise)} onChange={e => setLine(index, {unit_cost_paise: toPaise(e.target.value)})}/>
            </label>
            <label>Freight for this line (₹)
              <input type="number" step="0.01" min={0} value={rupeeInput(line.freight_paise)} onChange={e => setLine(index, {freight_paise: toPaise(e.target.value)})}/>
            </label>
            <label>MRP (₹)
              <input type="number" step="0.01" min={0} value={rupeeInput(line.mrp_paise)} onChange={e => setLine(index, {mrp_paise: toPaise(e.target.value)})}/>
            </label>
            <label>Selling price (₹)
              <input type="number" step="0.01" min={0} value={rupeeInput(line.selling_price_paise)} onChange={e => setLine(index, {selling_price_paise: toPaise(e.target.value)})}/>
            </label>
            <label>Weight (g)
              <input type="number" min={0} value={String(line.weight_grams ?? '')} onChange={e => setLine(index, {weight_grams: e.target.value})}/>
            </label>
            <label>Warranty (months)
              <input type="number" min={0} value={String(line.warranty_months ?? '')} onChange={e => setLine(index, {warranty_months: e.target.value})}/>
            </label>
          </div>

          <div className="pt-purchase-money">
            <span>Landed cost <b>{money(money$.landedUnitPaise)}</b> per piece</span>
            <span>Taxable <b>{money(money$.taxablePaise)}</b></span>
            <span>GST <b>{money(money$.taxPaise)}</b></span>
            <span>Invoice value <b>{money(money$.grossPaise)}</b></span>
            <span className={money$.marginPaise !== null && money$.marginPaise < 0 ? 'is-loss' : ''}>
              Margin <b>{money(money$.marginPaise)}</b>{money$.marginPercent !== null && ` (${money$.marginPercent}%)`}
            </span>
          </div>

          {!!issues.length && <ul className="pt-purchase-issues">
            {issues.map((p, i) => <li key={i}><strong>{p.message}.</strong> {p.fix}</li>)}
          </ul>}
        </div>;
      })}

      <datalist id="pt-brands">{brands.map(b => <option key={b} value={b}/>)}</datalist>
      <datalist id="pt-categories">{categories.map(c => <option key={c} value={c}/>)}</datalist>

      <button type="button" className="pt-purchase-add" onClick={() => setLines(c => [...c, blankLine()])}>
        + Add another product
      </button>
    </section>

    <section className="admin-panel pt-purchase-summary">
      {[
        ['Lines', String(totals.lines)],
        ['Pieces', String(totals.pieces)],
        ['Taxable value', money(totals.taxablePaise)],
        ['GST', money(totals.taxPaise)],
        ['Invoice total', money(totals.grossPaise)],
        ['Landed cost', money(totals.landedPaise)],
        ['Expected revenue', money(totals.expectedRevenuePaise)],
        ['Expected margin', money(totals.expectedMarginPaise)],
      ].map(([label, value]) => <div key={label}><small>{label}</small><strong>{value}</strong></div>)}
    </section>

    <section className="admin-panel pt-purchase-actions">
      <button type="button" onClick={() => save()} disabled={pending}>{pending ? 'Saving…' : 'Save draft'}</button>
      <button type="button" className="pt-purchase-submit" onClick={() => save('submit')} disabled={pending}>
        {pending ? 'Working…' : 'Submit for approval'}
      </button>
      {problems.length > 0 && <button type="button" className="pt-purchase-fix" onClick={() => setShowProblems(true)}>
        {problems.length} item{problems.length === 1 ? '' : 's'} need attention
      </button>}
      <p className="pt-purchase-note">
        Approving a submitted purchase receives stock into FIFO lots. Publish catalogue drafts separately under Products → Commissioning. Previously published listings remain live.
      </p>
    </section>

    {showProblems && <div className="pt-launch-scrim" role="presentation" onClick={e => {if (e.target === e.currentTarget) setShowProblems(false);}}>
      <div className="pt-launch-dialog" role="dialog" aria-modal="true" aria-labelledby="pt-purchase-problems">
        <h3 id="pt-purchase-problems">Before this purchase can be submitted</h3>
        <ul className="pt-purchase-issues">
          {problems.map((p: Problem, i) => <li key={i}>
            <strong>{p.line ? `Line ${p.line}: ` : ''}{p.message}.</strong> {p.fix}
          </li>)}
        </ul>
        <div className="pt-launch-dialog-actions">
          <button type="button" className="pt-launch-go" onClick={() => setShowProblems(false)}>Fix now</button>
        </div>
      </div>
    </div>}
  </>;
}
